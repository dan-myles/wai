import type { Agent, OnUpdate } from "./agent"
import type { Memory } from "./context"
import type { Cursors, Peer } from "./link"
import type { Live, View } from "./sync"

// wai bridge. Receives messages over the live link (link.ts) or from the SavedVariables outbox (on
// reload), asks the agent (Claude or Codex), and streams replies back over the link (live) and
// Data.lua (on reload). Every chat is keyed "Name-Realm#tab": each character has its own tabs,
// each with its own agent session.
import { watch } from "node:fs"
import { mkdir, readdir, readFile, stat, writeFile } from "node:fs/promises"
import { dirname, join } from "node:path"

import {
  NAMES,
  agentPath,
  currentAgent,
  INSTALL_HINTS,
  isAgent,
  setGameUrl,
} from "./agent"
import { runClaude } from "./claude"
import { runCodex } from "./codex"
import { gameBlock, remember } from "./context"
import { install } from "./curseforge"
import {
  ACCOUNTS_DIR,
  DATA_FILE,
  DEV_FILE,
  MODULES_DIR,
  MODULES_FILE,
  MOD_SLOT_COUNT,
  STATE_FILE,
  VID_SLOT_COUNT,
  WOW_DIR,
  ensureStubs,
  modSlotFile,
  vidSlotFile,
  writeAtomic,
  writeConfig,
} from "./files"
import { Link } from "./link"
import { parseSavedVariables, toLua, toLuaCompact } from "./lua"
import { GAME_FIELDS } from "./mcp"
import { relaunchSelf } from "./service"
import { diff, viewFromDigest } from "./sync"
import { record, setClient, setConsent } from "./telemetry"
import { availableUpdate, currentTrack, isTrack, update } from "./update"
import { check } from "./verify"
import { CHUNK_FRAMES, chunkLua, fetchVideo } from "./video"

interface Message {
  id: number
  role: "user" | "assistant" | "system" | "status"
  text: string
  at: number
  done?: boolean
  reset?: boolean
}
interface Chat {
  lastSeq: number
  sessionId?: string
  // Which agent the session belongs to; chats from before Codex support are Claude's.
  agent?: Agent
  // How many completed quests this session has been shown (context.ts gameBlock).
  doneShown?: number
  messages: Message[]
  activity?: string
  // What the Wowhead check found in the last reply, handed to the agent with the next message.
  unverified?: string[]
}
interface Module {
  version: number
  hash: string
}
interface State {
  nextId: number
  chats: Record<string, Chat>
  modules: Record<string, Module>
  // Remembered game context per character (context.ts); a new epoch tells the addon to resend it.
  memory: Record<string, Memory>
  ctxEpoch: string
  // How far each AddOns.txt's up lane has been read, and this run's number on the link (link.ts).
  links: Cursors
  gen: number
}
interface Item {
  seq: number
  kind: string
  who: string
  tab: string
  text?: string
  ctx?: string | Record<string, unknown>
  current?: [string, string][] // this message's own context fields, once remembered
  id?: number // the player's message, once it's in the chat
}

const KEEP = 200
const DATA_MESSAGES = 50
const LIVE_MESSAGES = 6
const STREAM_THROTTLE_MS = 500
const HEARTBEAT_MS = 2000
const now = () => Math.floor(Date.now() / 1000)
const chatKey = (who: string, tab: string) => `${who}#${tab || "main"}`

const loaded = await readFile(STATE_FILE, "utf-8")
  .then((s) => JSON.parse(s))
  .catch(() => {})
const state: State = {
  chats: loaded?.chats ?? {},
  ctxEpoch: loaded?.ctxEpoch ?? crypto.randomUUID().slice(0, 8),
  gen: ((loaded?.gen ?? 0) % 255) + 1,
  links: loaded?.links ?? {},
  memory: loaded?.memory ?? {},
  modules: loaded?.modules ?? {},
  nextId: loaded?.nextId ?? 1,
}
// Per-character conversations from before tabs become each character's "main" tab.
for (const [who, chat] of Object.entries<Chat>(loaded?.chars ?? {})) {
  state.chats[chatKey(who, "main")] ??= chat
}
// Replies cut off by a bridge restart can't resume; close them out so the addon stops waiting.
for (const chat of Object.values(state.chats)) {
  chat.activity = undefined
  for (const m of chat.messages) {
    if (m.done !== false) {
      continue
    }
    m.done = true
    if (m.text) {
      m.text +=
        "\n\n(Interrupted: the bridge restarted. Ask again to continue.)"
    } else {
      Object.assign(m, {
        role: "system",
        text: "Error: the bridge restarted before replying. Ask again.",
      })
    }
  }
}

const queue: Item[] = []
let inFlight: string | undefined // chat key
let updateAvailable: string | undefined // newer release version, if any
let draining = false
let beat = 0 // bumps on every publish so the addon can tell a live bridge from a stalled one

// Opt-in error reports; `who` lets the scrubber strip the character's name and realm.
const reportError = (event: string, error: unknown, who = "") => {
  const detail = error instanceof Error ? error.message : String(error)
  record(event, detail, [who, ...who.split("-")]).catch(() => null)
}

const chat = (key: string) =>
  (state.chats[key] ??= { lastSeq: 0, messages: [] })
const busy = (key: string) =>
  inFlight === key || queue.some((i) => chatKey(i.who, i.tab) === key)

function say(
  key: string,
  role: Message["role"],
  text: string,
  extra: Partial<Message> = {},
) {
  const m: Message = { at: now(), id: state.nextId++, role, text, ...extra }
  chat(key).messages.push(m)
  return m
}

function snapshot(key: string, limit: number) {
  const c = chat(key)
  return {
    ackSeq: c.lastSeq,
    busy: busy(key),
    activity: c.activity?.replaceAll("|", "||"),
    // "|" starts a WoW escape sequence; "||" renders a literal pipe.
    messages: c.messages
      .slice(-limit)
      .map((m) => ({ ...m, text: m.text.replaceAll("|", "||") })),
  }
}

// --- UI modules ------------------------------------------------------------------------------

const moduleCode = new Map<string, string>()
// Module slots used since the addon last reloaded; each change takes a fresh one.
let modSlotsUsed = 0
const moduleSlots = new Map<string, number>()

function modulesSnapshot() {
  return Object.fromEntries(
    Object.entries(state.modules).map(([name, m]) => [
      name,
      { slot: moduleSlots.get(name), version: m.version },
    ]),
  )
}

async function scanModules(force = false) {
  const files = (await readdir(MODULES_DIR).catch(() => [])).filter((f) =>
    /^[\w-]+\.lua$/.test(f),
  )
  const seen = new Set<string>()
  let changed = false
  for (const file of files) {
    const name = file.slice(0, -4)
    seen.add(name)
    const code = await readFile(join(MODULES_DIR, file), "utf-8")
    moduleCode.set(name, code)
    const hash = String(Bun.hash(code))
    if (state.modules[name]?.hash === hash) {
      continue
    }
    const version = (state.modules[name]?.version ?? 0) + 1
    state.modules[name] = { hash, version }
    changed = true
    if (modSlotsUsed < MOD_SLOT_COUNT) {
      const slot = ++modSlotsUsed
      moduleSlots.set(name, slot)
      await writeAtomic(
        modSlotFile(slot),
        `WaiModuleDefs = WaiModuleDefs or {}\nWaiModuleDefs[${toLua(name)}] = ${toLua({ code, version })}\n`,
      )
    } else {
      moduleSlots.delete(name) // the addon will ask for a reload to pick it up
    }
    console.log(`wai: module ${name} v${version}`)
  }
  for (const name of Object.keys(state.modules)) {
    if (seen.has(name)) {
      continue
    }
    Reflect.deleteProperty(state.modules, name)
    moduleSlots.delete(name)
    moduleCode.delete(name)
    changed = true
  }
  if (!changed && !force) {
    return
  }
  // ModuleDefs.lua carries every module for the next reload or login.
  const defs = Object.fromEntries(
    [...moduleCode].map(([name, code]) => [
      name,
      { code, version: state.modules[name]!.version },
    ]),
  )
  await writeAtomic(
    MODULES_FILE,
    `-- Generated by the wai bridge from ui/*.lua. Do not edit.\nWaiModuleDefs = ${toLua(defs)}\n`,
  )
  await publish()
}

// --- Video ------------------------------------------------------------------------------------

interface VideoState {
  id: string
  title: string
  status: "loading" | "ready" | "error"
  loop: boolean
  w?: number
  h?: number
  fps?: number
  base?: number
  chunks?: number
  error?: string
}
const videos = new Map<string, VideoState>() // who -> what they're watching
let vidSlotsUsed = 0
let videosLoading = 0

// [[video:query or URL]] plays a landscape video; [[clip:query]] a looping vertical clip (TikTok mode).
async function playVideo(who: string, kind: string, query: string) {
  const id = String(Date.now())
  const entry: VideoState = {
    id,
    loop: kind === "clip",
    status: "loading",
    title: query,
  }
  videos.set(who, entry)
  videosLoading++
  await publish()
  try {
    const video = await fetchVideo(
      query,
      kind === "clip" ? "portrait" : "landscape",
    )
    const free = VID_SLOT_COUNT - vidSlotsUsed
    if (free <= 0) {
      throw new Error(
        "Out of video slots for this session. Reload to free them.",
      )
    }
    const chunks = Math.min(free, Math.ceil(video.frames.length / CHUNK_FRAMES))
    const base = vidSlotsUsed + 1
    for (let i = 0; i < chunks; i++) {
      const frames = video.frames.slice(
        i * CHUNK_FRAMES,
        (i + 1) * CHUNK_FRAMES,
      )
      await writeAtomic(vidSlotFile(base + i), chunkLua(id, i + 1, frames))
    }
    vidSlotsUsed += chunks
    Object.assign(entry, {
      base,
      chunks,
      fps: video.fps,
      h: video.h,
      status: "ready",
      title: video.title,
      w: video.w,
    })
    console.log(
      `wai: video "${video.title}" in slots ${base}-${base + chunks - 1}`,
    )
  } catch (error) {
    Object.assign(entry, {
      status: "error",
      error: (error instanceof Error ? error.message : String(error)).slice(
        0,
        200,
      ),
    })
    console.error("wai: video failed", error)
    reportError("video_error", error, who)
  } finally {
    videosLoading--
  }
}

// --- Publishing ------------------------------------------------------------------------------

// Everything one character's addon shows live: its chats' latest messages and the bridge's state.
function live(who: string): Live {
  const prefix = `${who}#`
  return {
    chats: Object.fromEntries(
      Object.keys(state.chats)
        .filter((k) => k.startsWith(prefix))
        .map((k) => [k.slice(prefix.length), snapshot(k, LIVE_MESSAGES)]),
    ),
    top: {
      agent: currentAgent(),
      beat,
      ctxEpoch: state.ctxEpoch,
      modules: modulesSnapshot(),
      track: currentTrack(),
      update: updateAvailable ? { version: updateAvailable } : undefined,
      video: videos.get(who),
    },
  }
}

// Each running addon on the link: whose it is, and what it already has once it said hello.
interface Entry {
  peer: Peer
  who?: string
  view?: View
  asked?: boolean
}
const peers = new Map<string, Entry>()

const sendLua = (peer: Peer, value: unknown) =>
  link.send(peer, Buffer.from(toLuaCompact(value)))

// Sends each addon what changed since its last message, once the link has delivered that one.
function push(entry: { peer: Peer; who?: string; view?: View } | undefined) {
  if (!entry?.who || !entry.view || !link.idle(entry.peer)) {
    return
  }
  const changes = diff(entry.view, live(entry.who))
  if (changes) {
    sendLua(entry.peer, changes)
  }
}

// Writes are chained so concurrent callers never interleave on the same tmp files.
let writing = Promise.resolve()
function publish() {
  const write = async () => {
    beat++
    for (const c of Object.values(state.chats)) {
      c.messages = c.messages.slice(-KEEP)
    }
    state.links = link.cursors
    await writeAtomic(STATE_FILE, JSON.stringify(state, null, 2))
    const chats = Object.fromEntries(
      Object.keys(state.chats).map((k) => [k, snapshot(k, DATA_MESSAGES)]),
    )
    const newer = updateAvailable ? { version: updateAvailable } : undefined
    await writeAtomic(
      DATA_FILE,
      `-- Generated by the wai bridge. Do not edit.\nWaiData = ${toLua({ agent: currentAgent(), beat, chats, ctxEpoch: state.ctxEpoch, track: currentTrack(), update: newer })}\n`,
    )
    for (const entry of peers.values()) {
      push(entry)
    }
  }
  return (writing = writing.then(write, write).catch((error) => {
    console.error("wai: publish failed", error)
    reportError("publish_error", error)
  }))
}

let streamTimer: Timer | undefined
function publishSoon() {
  streamTimer ??= setTimeout(() => {
    streamTimer = undefined
    void publish()
  }, STREAM_THROTTLE_MS)
}

// While Claude works (even silently, e.g. a long tool call), keep the addon's view fresh.
setInterval(() => {
  if (inFlight || videosLoading) {
    void publish()
  }
}, HEARTBEAT_MS)

// --- Conversation ----------------------------------------------------------------------------

async function receive(items: Item[]) {
  const fresh = items
    .filter((i) => i.seq > chat(chatKey(i.who, i.tab)).lastSeq)
    .sort((a, b) => a.seq - b.seq)
  if (!fresh.length) {
    return
  }
  for (const item of fresh) {
    const key = chatKey(item.who, item.tab)
    const c = chat(key)
    c.lastSeq = item.seq
    if (item.kind === "reset") {
      c.sessionId = undefined
      c.messages = []
      for (let i = queue.length - 1; i >= 0; i--) {
        if (chatKey(queue[i]!.who, queue[i]!.tab) === key) {
          queue.splice(i, 1)
        }
      }
      say(key, "system", "Started a new conversation.", { reset: true })
    } else if (item.text) {
      // Remember context in send order, before the reply is drafted.
      if (typeof item.ctx === "string") {
        state.memory[item.who] ??= { done: [], fields: {} }
        item.current = remember(state.memory[item.who]!, item.ctx)
      }
      item.text = item.text.replaceAll("||", "|")
      item.id = say(key, "user", item.text).id
      queue.push(item)
    }
  }
  const last = fresh.at(-1)!
  console.log(
    `wai: ${chatKey(last.who, last.tab)} sent through seq ${last.seq}`,
  )
  await publish()
  void drain()
}

// The message with its [game] block: this message's context plus what's remembered for the
// character. A fresh session (new chat, agent switch) sees the full completed-quest list again.
function prompt(item: Item, c: Chat) {
  const memory = state.memory[item.who] ?? { done: [], fields: {} }
  const current =
    item.current ??
    // Messages queued by an older addon carry a table.
    Object.entries(typeof item.ctx === "object" ? item.ctx : {}).map(
      ([k, v]): [string, string] => [
        k,
        Array.isArray(v) ? v.join("; ") : String(v),
      ],
    )
  const block = gameBlock(memory, current, c.sessionId ? (c.doneShown ?? 0) : 0)
  c.doneShown = memory.done.length
  const flagged = c.unverified?.length
    ? `[wai check] Wowhead's Forever database disagrees with your last reply: ${c.unverified.join("; ")}. Correct it if it still matters.\n\n`
    : ""
  c.unverified = undefined
  return `${flagged}[game]\n${block}\n[/game]\n\n${item.text}`
}

const RUNNERS: Record<Agent, typeof runClaude> = {
  claude: runClaude,
  codex: runCodex,
}

async function ask(
  agent: Agent,
  text: string,
  sessionId: string | undefined,
  onUpdate: OnUpdate,
) {
  const run = RUNNERS[agent]
  try {
    return await run(text, sessionId, onUpdate)
  } catch (error) {
    // A stale or missing session shouldn't wedge the chat; start a fresh one.
    if (!sessionId) {
      throw error
    }
    return run(text, undefined, onUpdate)
  }
}

// Sessions can't move between agents. After a switch the chat starts a new session that gets the
// recent conversation, so the new agent picks up where the other left off.
const RECAP_MESSAGES = 12
const RECAP_CHARS = 500
function recap(c: Chat, from: Agent, before = Infinity) {
  const lines = c.messages
    .filter(
      (m) =>
        (m.role === "user" || m.role === "assistant") &&
        m.text &&
        m.done !== false &&
        m.id < before,
    )
    .slice(-RECAP_MESSAGES)
    .map(
      (m) =>
        `${m.role === "user" ? "player" : "wai"}: ${m.text.slice(0, RECAP_CHARS)}`,
    )
  return lines.length
    ? `[earlier in this chat, answered by ${NAMES[from]}]\n${lines.join("\n")}\n[/earlier]\n\n`
    : ""
}

// The player picked an agent in /settings. Returns a note for the chat they picked it from.
function chooseAgent(name: string) {
  if (!isAgent(name)) {
    return `wai doesn't know an agent called "${name}".`
  }
  if (!agentPath(name)) {
    return `${NAMES[name]} isn't installed: ${INSTALL_HINTS[name]}, then run wai install. Still using ${NAMES[currentAgent()]}.`
  }
  if (name === currentAgent()) {
    return `${NAMES[name]} is already answering.`
  }
  writeConfig({ agent: name })
  console.log(`wai: switched to ${name}`)
  return `${NAMES[name]} answers from now on. Each chat continues in a new ${NAMES[name]} session with its recent messages.`
}

// The player picked an update track in /settings; the update notice follows right away.
function chooseTrack(name: string) {
  if (!isTrack(name)) {
    return `wai doesn't know an update track called "${name}".`
  }
  if (name === currentTrack()) {
    return
  }
  writeConfig({ track: name })
  console.log(`wai: update track ${name}`)
  checkForUpdate().catch(logUpdateError)
  return name === "nightly"
    ? "You're on nightly builds: new features first, and sometimes rough edges. Updates still wait for you to say so."
    : "You're back on stable releases. A nightly you already have stays until the next stable release passes it."
}

async function drain() {
  if (draining) {
    return
  }
  draining = true
  while (queue.length) {
    const item = queue.shift()!
    const key = chatKey(item.who, item.tab)
    const c = chat(key)
    inFlight = key
    c.activity = "Thinking"
    const reply = say(key, "assistant", "", { done: false })
    const agent = currentAgent()
    let earlier = ""
    if (c.sessionId && (c.agent ?? "claude") !== agent) {
      earlier = recap(c, c.agent ?? "claude", item.id)
      c.sessionId = undefined
    }
    const input = earlier + prompt(item, c)
    c.agent = agent
    try {
      const res = await ask(agent, input, c.sessionId, (text, activity) => {
        reply.text = text
        c.activity = activity
        publishSoon()
      })
      c.sessionId = res.sessionId
      reply.text = res.text
      console.log(`wai: answered seq ${item.seq}`)
      c.activity = "Checking Wowhead"
      publishSoon()
      const problems = await check(res.text)
      if (problems.length) {
        c.unverified = problems
        say(
          key,
          "status",
          `Not confirmed on Wowhead Forever: ${problems.join("; ")}.`,
          { done: true },
        )
      }
      // Fetch any video the reply asked for before finishing, so the addon is still watching.
      const video = res.text.match(/\[\[(video|clip):([^\]]+)\]\]/)
      if (video) {
        c.activity = "Loading video"
        await playVideo(item.who, video[1]!, video[2]!.trim())
      }
    } catch (error) {
      reply.role = "system"
      reply.text = `Error: ${error instanceof Error ? error.message : String(error)}`
      console.error(`wai: seq ${item.seq} failed`, error)
      reportError(`${agent}_error`, error, item.who)
    }
    reply.done = true
    c.activity = undefined
    inFlight = undefined
    clearTimeout(streamTimer)
    streamTimer = undefined
    await scanModules() // catch module writes the watcher hasn't reported yet
    await publish()
  }
  draining = false
}

// --- Inbound: the live link ------------------------------------------------------------------

const KINDS: Record<number, string> = {
  1: "chat",
  2: "reset",
  3: "ping",
  4: "video",
  5: "update",
  6: "hello",
  7: "answer",
}

async function installAddon(who: string, tab: string, project: number) {
  const key = chatKey(who, tab)
  const c = chat(key)
  c.activity = "Installing from CurseForge"
  await publish()
  try {
    const { file, folders, updated } = await install(project)
    say(
      key,
      "status",
      `${updated ? "Updated" : "Installed"} ${folders.join(", ")} (${file.displayName}) from CurseForge. Restart WoW to load it.`,
      { done: true },
    )
  } catch (error) {
    say(
      key,
      "status",
      `Couldn't install that addon: ${error instanceof Error ? error.message : String(error)}`,
      { done: true },
    )
    reportError("install_error", error, who)
  }
  c.activity = undefined
}

// In-game /update: progress shows up as status lines in the chat that asked.
async function runUpdate(who: string, tab: string) {
  const key = chatKey(who, tab)
  const c = chat(key)
  inFlight = key
  c.activity = "Updating wai"
  const report = async (text: string) => {
    say(key, "status", text, { done: true })
    await publish()
  }
  try {
    const result = await update(async (msg) => {
      await report(msg)
    })
    await report(result.message)
    if (result.updated) {
      updateAvailable = undefined
      inFlight = undefined
      c.activity = undefined
      await report("Restarting the bridge…")
      await writing
      await relaunchSelf()
    }
  } catch (error) {
    await report(
      `Update failed: ${error instanceof Error ? error.message : String(error)}`,
    )
    reportError("update_error", error, who)
  }
  inFlight = undefined
  c.activity = undefined
  await publish()
}
// Every message carries the player's telemetry choice ("t=1"/"t=0"), the client build ("c=…")
// and, if they opted in, the addon's own error reports, one "event<TAB>detail" per line. A switch
// in /settings adds the agent ("a=codex") or the update track ("u=nightly"); the returned note
// goes to the chat it came from.
function applyFlags(flags: string, who: string, reports: string) {
  const values = new Map(
    flags.split(";").map((kv) => kv.split("=") as [string, string]),
  )
  if (values.get("t") === "1" || values.get("t") === "0") {
    setConsent(values.get("t") === "1")
  }
  if (values.get("c")) {
    setClient(values.get("c")!)
  }
  for (const line of reports.split("\n").filter(Boolean)) {
    const [event = "lua_error", ...rest] = line.split("\t")
    record(event, rest.join(" "), [who, ...who.split("-")]).catch(() => null)
  }
  const agent = values.get("a")
  const track = values.get("u")
  return (
    (agent ? chooseAgent(agent) : undefined) ??
    (track ? chooseTrack(track) : undefined)
  )
}

// One message from an addon: kind, seq(2), then text \0 context \0 who \0 tab \0 flags \0 reports.
async function handle(peer: Peer, body: Buffer) {
  const entry = peers.get(peer.file)
  if (!entry || entry.peer.session !== peer.session || body.length < 3) {
    return
  }
  const kind = KINDS[body[0]!] ?? "chat"
  const seq = (body[1]! << 8) | body[2]!
  const [text = "", ctx, who = "", tab = "main", flags = "", reports = ""] =
    body.subarray(3).toString("utf8").split("\0")
  entry.who = who
  const note = applyFlags(flags, who, reports)
  if (note) {
    say(chatKey(who, tab), "status", note, { done: true })
  }
  if (kind === "answer") {
    answers.get(Number(text))?.(ctx ?? "")
    return
  }
  if (kind === "hello") {
    entry.view = viewFromDigest(text, live(who))
    for (const waiter of helloWaiters) {
      waiter(who)
    }
    console.log(`wai: ${who} is online`)
    await publish()
    return
  }
  // This bridge started after the addon did: ask what it has, so it gets only what's new.
  if (!entry.view && !entry.asked) {
    entry.asked = true
    sendLua(peer, { hello: true })
  }
  if (kind === "update") {
    await runUpdate(who, tab)
    return
  }
  if (kind === "ping" || kind === "video") {
    // An Install link the player clicked: "i=<CurseForge project ID>".
    const project = Number(/(?:^|;)i=(\d+)/.exec(flags)?.[1])
    if (project) {
      await installAddon(who, tab, project)
    }
    // A direct video request from the Fun menu: "clip:query" or "video:query", no Claude involved.
    const request = kind === "video" && text.match(/^(video|clip):(.+)$/)
    if (request) {
      await playVideo(who, request[1]!, request[2]!)
    }
    await publish()
    return
  }
  await receive([{ ctx, kind, seq, tab, text, who }])
}

// --- Game questions ----------------------------------------------------------------------------

// The agent's `game` tool (mcp.ts) posts here. The question goes down the link to the addon of the
// character whose message is being answered (query.lua there), and the answer comes back up as kind 7.
const GAME_TIMEOUT_MS = 20_000
const answers = new Map<number, (text: string) => void>()
let questions = 0

// Sends a question down the link and resolves with the addon's answer (kind 7, keyed by id).
function inquire(
  entry: { peer: Peer },
  fields: Record<string, unknown>,
  timeoutMs: number,
  late: string,
): Promise<string> {
  questions += 1
  const id = questions
  return new Promise((resolve) => {
    const timer = setTimeout(() => {
      answers.delete(id)
      resolve(late)
    }, timeoutMs)
    answers.set(id, (text) => {
      clearTimeout(timer)
      answers.delete(id)
      resolve(text)
    })
    sendLua(entry.peer, { ...fields, askId: id })
  })
}

function askGame(question: Record<string, unknown>): Promise<string> {
  const who = inFlight?.slice(0, inFlight.lastIndexOf("#"))
  const entry = [...peers.values()].find((e) => e.who === who)
  if (!entry) {
    return Promise.resolve(
      "The game isn't connected right now (wai's live link is down), so it can't answer.",
    )
  }
  const fields = Object.fromEntries(
    GAME_FIELDS.flatMap((k) => {
      const v = question[k]
      return typeof v === "string" || typeof v === "number" ? [[k, v]] : []
    }),
  )
  return inquire(
    entry,
    { ask: fields },
    GAME_TIMEOUT_MS,
    "The game didn't answer in time.",
  )
}

// --- Dev mode (dev.ts) ---------------------------------------------------------------------------

// `wai dev` asks the game to screenshot, reload or open a Blizzard window. The addon refuses unless
// the player turned dev mode on, and in combat; it answers "ok", "off", "combat" or why not.
const DEV_TIMEOUT_MS = 10_000
const RELOAD_TIMEOUT_MS = 90_000
const MAX_HELLO_WAIT_MS = 10 * 60_000
const helloWaiters = new Set<(who: string) => void>()

// Resolves true when `who` (anyone, if unset) says hello: the UI is back after a reload.
function nextHello(who: string | undefined, timeoutMs: number) {
  return new Promise<boolean>((resolve) => {
    const done = (ok: boolean) => {
      clearTimeout(timer)
      helloWaiters.delete(waiter)
      resolve(ok)
    }
    const waiter = (from: string) => {
      if (!who || from === who) {
        done(true)
      }
    }
    const timer = setTimeout(() => done(false), timeoutMs)
    helloWaiters.add(waiter)
  })
}

async function devAction(body: Record<string, unknown>): Promise<string> {
  const { action } = body
  if (action === "hello") {
    const wait = Math.min(Number(body.timeout) || 0, MAX_HELLO_WAIT_MS)
    return (await nextHello(undefined, wait)) ? "ok" : "timeout"
  }
  // The character most recently on the link.
  let entry: Entry | undefined
  for (const e of peers.values()) {
    entry = e.who ? e : entry
  }
  if (!entry?.who) {
    return "offline"
  }
  if (action === "reload") {
    const back = nextHello(entry.who, RELOAD_TIMEOUT_MS)
    // The answer can be lost to the reload itself; the hello is what counts.
    const status = await Promise.race([
      inquire(entry, { dev: "reload" }, DEV_TIMEOUT_MS, "ok"),
      back.then((ok) => (ok ? "ok" : "timeout")),
    ])
    return status === "ok" ? ((await back) ? "ok" : "timeout") : status
  }
  if (action !== "shot" && action !== "open" && action !== "close") {
    return `unknown action ${String(action)}`
  }
  const window =
    typeof body.window === "string" && /^[a-z]+$/.test(body.window)
      ? body.window
      : undefined
  return inquire(entry, { dev: action, window }, DEV_TIMEOUT_MS, "timeout")
}

// Local only, and each path is a secret: the game one goes to agent runs this bridge starts, the
// dev one only into DEV_FILE for `wai dev` on this machine.
const gameToken = crypto.randomUUID()
const devToken = crypto.randomUUID()
const gameServer = Bun.serve({
  fetch: async (req) => {
    const path = new URL(req.url).pathname
    if (
      req.method !== "POST" ||
      (path !== `/${gameToken}` && path !== `/${devToken}`)
    ) {
      return new Response("not found", { status: 404 })
    }
    const body = (await req.json().catch(() => ({}))) as Record<string, unknown>
    return new Response(
      path === `/${devToken}` ? await devAction(body) : await askGame(body),
    )
  },
  hostname: "127.0.0.1",
  idleTimeout: 0, // a dev reload waits for the game to come back
  port: 0,
})
await mkdir(dirname(DEV_FILE), { recursive: true })
await writeFile(
  DEV_FILE,
  JSON.stringify({
    url: `http://127.0.0.1:${gameServer.port}/${devToken}`,
    wowDir: WOW_DIR,
  }),
  { mode: 0o600 },
)
setGameUrl(`http://127.0.0.1:${gameServer.port}/${gameToken}`)

const link = new Link(ACCOUNTS_DIR, state.gen, state.links, {
  drained: (peer) => push(peers.get(peer.file)),
  message: (peer, body) => {
    handle(peer, body).catch((error) => {
      console.error("wai: message failed", error)
      reportError("message_error", error)
    })
  },
  session: (peer) => peers.set(peer.file, { peer }),
})

// --- Inbound: SavedVariables outbox (on reload) -----------------------------------------------

async function latestSavedVariables() {
  let best: { path: string; mtime: number } | undefined
  for (const account of await readdir(ACCOUNTS_DIR).catch(() => [])) {
    const path = join(ACCOUNTS_DIR, account, "SavedVariables", "wai.lua")
    const s = await stat(path).catch(() => {})
    if (s && (!best || s.mtimeMs > best.mtime)) {
      best = { path, mtime: s.mtimeMs }
    }
  }
  return best
}

async function scan() {
  const sv = await latestSavedVariables()
  if (!sv) {
    return
  }
  const db = parseSavedVariables(await readFile(sv.path, "utf-8")).WaiDB as
    | { outbox?: unknown; who?: unknown }
    | undefined
  // SavedVariables are written on reload/logout: every module is now in ModuleDefs.lua, so the
  // module and video slots start over.
  modSlotsUsed = 0
  moduleSlots.clear()
  vidSlotsUsed = 0
  videos.clear()
  const outbox = (Array.isArray(db?.outbox) ? db.outbox : []) as Item[]
  await receive(
    outbox
      .filter((i) => typeof i?.seq === "number")
      .map((i) => ({
        ...i,
        kind: i.kind ?? "chat",
        tab: typeof i.tab === "string" ? i.tab : "main",
        who: typeof i.who === "string" ? i.who : "",
      })),
  )
  if (inFlight) {
    await publish()
  }
}

let scanning = Promise.resolve()
const rescan = () =>
  (scanning = scanning.then(scan).catch((error) => {
    console.error("wai: scan failed", error)
    reportError("scan_error", error)
  }))

let debounce: Timer | undefined
watch(ACCOUNTS_DIR, { recursive: true }, (_, filename) => {
  if (!filename?.toString().endsWith(join("SavedVariables", "wai.lua"))) {
    return
  }
  clearTimeout(debounce)
  debounce = setTimeout(rescan, 250)
})

await ensureStubs()
let moduleDebounce: Timer | undefined
watch(MODULES_DIR, () => {
  clearTimeout(moduleDebounce)
  moduleDebounce = setTimeout(() => {
    scanModules().catch((error) =>
      console.error("wai: module scan failed", error),
    )
  }, 300)
})

await scanModules(true)
await publish()
await link.start()

const logUpdateError = (error: unknown) =>
  console.error("wai: update check failed", error)

async function checkForUpdate() {
  // Never throws: no network or no access just means no update notice.
  const found = await availableUpdate()
  const changed = found !== updateAvailable // e.g. a track switch can also take a notice away
  updateAvailable = found
  if (found) {
    console.log(`wai: ${found} is available`)
  }
  if (changed) {
    await publish()
  }
}
checkForUpdate().catch(logUpdateError)
setInterval(
  () => {
    checkForUpdate().catch(logUpdateError)
  },
  24 * 60 * 60 * 1000,
)
console.log(`wai bridge: watching ${ACCOUNTS_DIR} and ${MODULES_DIR}`)
rescan()
