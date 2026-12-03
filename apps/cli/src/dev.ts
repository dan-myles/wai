import type { Image, Rect } from "./image"

// `wai dev`: lets a coding agent check wai's UI in the running game. Screenshots come from the game's
// own Screenshot(), reloads from the addon's ReloadUI(), windows from Blizzard's own toggles, all
// asked over the live link through the bridge (index.ts `devAction`) and only while the player has
// dev mode on in wai's settings (/wai → Developer). Nothing here launches WoW, sends it input or touches the desktop.
import { realpathSync } from "node:fs"
import {
  mkdir,
  readFile,
  readdir,
  stat,
  unlink,
  writeFile,
} from "node:fs/promises"
import { dirname, join } from "node:path"

import { DEV_FILE, DEV_LOCK, SHOTS_DIR, findWowDir } from "./files"
import { crop, encodePng, parseTga, scale } from "./image"
import { TOKEN_ENV, withLock } from "./lock"
import { parseSavedVariables } from "./lua"

// Window names `wai dev open` takes; the addon maps each to Blizzard's own toggle (DEV_WINDOWS in
// wai.lua; dev.test.ts checks the two lists match).
export const WINDOWS = [
  "character",
  "reputation",
  "skills",
  "honor",
  "spellbook",
  "talents",
  "questlog",
  "friends",
  "guild",
  "lfg",
  "pvp",
  "macros",
  "keybinds",
  "settings",
  "addons",
  "gamemenu",
  "waisettings",
  "waiui",
  "waigear",
  "waigeardungeons",
  "waigearquests",
  "editmode",
  "blizzeditmode",
  "calendar",
  "achievements",
  "dressup",
  "bags",
  "map",
  "waimap",
  "waimapdeep",
] as const

export const REGIONS = [
  "top",
  "bottom",
  "left",
  "right",
  "center",
  "top-left",
  "top-right",
  "bottom-left",
  "bottom-right",
] as const
type Region = (typeof REGIONS)[number]

// A full screenshot is downscaled to this longest side unless asked otherwise; crops keep full detail.
const FULL_MAX = 1600
const KEEP_SHOTS = 50
const SETTLE_MS = 2000 // after a reload, for the UI to finish laying out
const RETRY_MS = 2000
const LOCK_WAIT_S = 600 // a queue of agents, each maybe waiting out a fight

const USAGE = `Usage: wai dev <command>

  shot [shot options]              screenshot the game and print the PNG's path
  reload [--shot] [shot options]   reload the UI, wait until it's back (and screenshot it)
  open <window> [--shot] [...]     open a window (waisettings, waiui: wai's settings; waigear, waigeardungeons, waigearquests: the gear window's tabs): ${WINDOWS.join(", ")}
  close                            close open windows
  errors [--all]                   Lua errors and blocked actions this session (--all: every addon)
  run -- <command...>              run a sequence holding the dev lock: run -- sh -c "wai dev open character && wai dev reload --shot"

Every command waits its turn behind other agents' (one lock, ~/.wai/dev.lock; --lock-wait <seconds>, default ${LOCK_WAIT_S}).

Shot options:
  --region <${REGIONS.join("|")}>
  --crop x,y,w,h      pixels from the top-left, or fractions of the screen (all values <= 1)
  --scale <0-1>       downscale by this factor
  --max <px>          downscale so the longest side fits (default ${FULL_MAX} for full shots, 0 = never)
  --out <path>        where to write the PNG (default ~/.wai/shots/<time>.png)
  --wait <seconds>    how long to wait out combat or a missing reload (default 120)

Needs dev mode in game: /wai → Developer → Dev mode. Never in combat; wai waits for it to end.`

// --- Pure helpers (tested) -----------------------------------------------------------------------

export function regionRect(
  region: Region,
  width: number,
  height: number,
): Rect {
  const third = (n: number) => Math.round(n / 3)
  const half = (n: number) => Math.round(n / 2)
  switch (region) {
    case "top": {
      return { h: third(height), w: width, x: 0, y: 0 }
    }
    case "bottom": {
      return {
        h: height - third(height * 2),
        w: width,
        x: 0,
        y: third(height * 2),
      }
    }
    case "left": {
      return { h: height, w: third(width), x: 0, y: 0 }
    }
    case "right": {
      return {
        h: height,
        w: width - third(width * 2),
        x: third(width * 2),
        y: 0,
      }
    }
    case "center": {
      return {
        h: third(height),
        w: third(width),
        x: third(width),
        y: third(height),
      }
    }
    default: {
      const [v, hz] = region.split("-")
      return {
        h: v === "top" ? half(height) : height - half(height),
        w: hz === "left" ? half(width) : width - half(width),
        x: hz === "left" ? 0 : half(width),
        y: v === "top" ? 0 : half(height),
      }
    }
  }
}

// "x,y,w,h" in pixels, or as fractions of the screenshot when every value is at most 1. Clamped to
// the image; throws on anything else.
export function parseCrop(spec: string, width: number, height: number): Rect {
  const parts = spec.split(",").map((p) => Number(p.trim()))
  if (parts.length !== 4 || parts.some((n) => !Number.isFinite(n) || n < 0)) {
    throw new Error(`--crop wants x,y,w,h (got "${spec}")`)
  }
  const fractions = parts.every((n) => n <= 1)
  const [x, y, w, h] = fractions
    ? [
        parts[0]! * width,
        parts[1]! * height,
        parts[2]! * width,
        parts[3]! * height,
      ].map(Math.round)
    : parts.map(Math.round)
  const left = Math.min(x!, width)
  const top = Math.min(y!, height)
  const rect = {
    h: Math.min(h!, height - top),
    w: Math.min(w!, width - left),
    x: left,
    y: top,
  }
  if (rect.w <= 0 || rect.h <= 0) {
    throw new Error(
      `--crop ${spec} is outside the ${width}x${height} screenshot`,
    )
  }
  return rect
}

export interface ShotOptions {
  region?: string
  crop?: string
  scale?: number
  max?: number
  out?: string
}

// Crops, then downscales: by --scale, else to --max, else full shots to FULL_MAX.
export function frame(img: Image, opts: ShotOptions): Image {
  let out = img
  if (opts.region) {
    if (!(REGIONS as readonly string[]).includes(opts.region)) {
      throw new Error(
        `unknown region "${opts.region}"; use ${REGIONS.join(", ")}`,
      )
    }
    out = crop(out, regionRect(opts.region as Region, img.width, img.height))
  }
  if (opts.crop) {
    out = crop(out, parseCrop(opts.crop, out.width, out.height))
  }
  if (opts.scale !== undefined) {
    if (!(opts.scale > 0 && opts.scale <= 1)) {
      throw new Error("--scale wants a number between 0 and 1")
    }
    return scale(out, opts.scale)
  }
  const max = opts.max ?? (opts.region || opts.crop ? 0 : FULL_MAX)
  const longest = Math.max(out.width, out.height)
  return max > 0 && longest > max ? scale(out, max / longest) : out
}

export interface ConsoleError {
  text: string
  count: number
}

const PROBLEM =
  /Lua Error|ADDON_ACTION_(?:BLOCKED|FORBIDDEN)|protected function|forbidden|blocked/i
const WAI = /AddOns[\\/]wai|\bwai\b/i
const SESSION = /-{10,} Previous Session -{10,}/

// Blizzard_Console.lua keeps the console's history across sessions: entries are { text, category }
// (3 = error), and a "Previous Session" line separates client runs. Returns this run's errors and
// blocked actions (only wai's unless `all`), repeats folded together.
export function consoleErrors(src: string, all = false): ConsoleError[] {
  const saved = parseSavedVariables(src).Blizzard_Console_SavedVars
  const history =
    saved &&
    typeof saved === "object" &&
    !Array.isArray(saved) &&
    Array.isArray(saved.messageHistory)
      ? saved.messageHistory
      : []
  const entries = history.flatMap((e) =>
    Array.isArray(e) && typeof e[0] === "string"
      ? [{ category: e[1], text: e[0] }]
      : [],
  )
  // Only this run: everything after the last "Previous Session" line.
  let from = 0
  for (const [i, e] of entries.entries()) {
    if (SESSION.test(e.text)) {
      from = i + 1
    }
  }
  const found = new Map<string, ConsoleError>()
  for (const { category, text } of entries.slice(from)) {
    if (category !== 3 && !PROBLEM.test(text)) {
      continue
    }
    if (!all && !WAI.test(text)) {
      continue
    }
    const clean = text.trim()
    const seen = found.get(clean)
    if (seen) {
      seen.count++
    } else {
      found.set(clean, { count: 1, text: clean })
    }
  }
  return [...found.values()]
}

// What the addon (or bridge) answered, for the agent: undefined means go ahead, "retry" means wait
// and ask again, anything else is the error to show.
export function explain(status: string): string | undefined {
  switch (status) {
    case "ok": {
      return undefined
    }
    case "combat":
    case "busy": {
      return "retry"
    }
    case "off": {
      return "Dev mode is off. In game: /wai → Developer → Dev mode (the player turns it on; agents can't)."
    }
    case "offline": {
      return "The game isn't connected to the bridge. Is WoW running and logged in to a character? wai never launches it."
    }
    case "timeout": {
      return "The game didn't answer in time. Is it loading, or is the AddOns list open (the link pauses then)?"
    }
    case "unknown": {
      return `Unknown window. Use one of: ${WINDOWS.join(", ")}.`
    }
    case "addons-shot-only": {
      return "The AddOns list pauses wai's link while it's open, so it only opens for a screenshot: wai dev open addons --shot."
    }
    case "failed": {
      return "The game couldn't take the screenshot."
    }
    default: {
      return status.startsWith("missing")
        ? `This client has no such window (${status.slice(8) || "no toggle found"}).`
        : `The game said: ${status}`
    }
  }
}

// The game's newest screenshot written at or after `since` (ms), if any.
export async function newestShot(dir: string, since: number) {
  let best: { path: string; mtime: number } | undefined
  for (const name of await readdir(dir).catch(() => [])) {
    if (!/^WoWScrnShot_.*\.(tga|jpe?g|png)$/i.test(name)) {
      continue
    }
    const s = await stat(join(dir, name)).catch(() => {})
    if (s && s.mtimeMs >= since && (!best || s.mtimeMs > best.mtime)) {
      best = { mtime: s.mtimeMs, path: join(dir, name) }
    }
  }
  return best?.path
}

// --- Talking to the bridge -----------------------------------------------------------------------

interface DevInfo {
  url: string
  wowDir: string
}

async function devInfo(): Promise<DevInfo> {
  const info = await readFile(DEV_FILE, "utf-8")
    .then((s) => JSON.parse(s) as Partial<DevInfo>)
    .catch(() => {})
  if (!info?.url || !info.wowDir) {
    throw new Error(
      `The bridge isn't running, or predates wai dev (no ${DEV_FILE}). Start it (wai status) and try again.`,
    )
  }
  return { url: info.url, wowDir: info.wowDir }
}

async function call(body: Record<string, unknown>): Promise<string> {
  const { url } = await devInfo()
  const res = await fetch(url, {
    body: JSON.stringify(body),
    method: "POST",
  }).catch(() => {
    throw new Error("Couldn't reach the bridge. Is it running? (wai status)")
  })
  return (await res.text()).trim()
}

// Asks until the game says yes, waiting out combat (and a screenshot already in flight).
async function ask(
  body: Record<string, unknown>,
  waitMs: number,
): Promise<string> {
  const deadline = Date.now() + waitMs
  let told = false
  for (;;) {
    const status = await call(body)
    if (explain(status) !== "retry") {
      return status
    }
    if (Date.now() > deadline) {
      throw new Error("Still in combat; try again when the fight is over.")
    }
    if (!told) {
      console.error("In combat: waiting for it to end…")
      told = true
    }
    await Bun.sleep(RETRY_MS)
  }
}

function check(status: string) {
  const problem = explain(status)
  if (problem) {
    throw new Error(problem)
  }
}

// --- Commands ------------------------------------------------------------------------------------

function options(args: string[]) {
  const flag = (name: string) => {
    const i = args.indexOf(`--${name}`)
    return i === -1 ? undefined : args[i + 1]
  }
  const num = (name: string) => {
    const v = flag(name)
    if (v === undefined) {
      return
    }
    const n = Number(v)
    if (!Number.isFinite(n)) {
      throw new TypeError(`--${name} wants a number`)
    }
    return n
  }
  return {
    shot: args.includes("--shot"),
    shotOptions: {
      crop: flag("crop"),
      max: num("max"),
      out: flag("out"),
      region: flag("region"),
      scale: num("scale"),
    } satisfies ShotOptions,
    waitMs: (num("wait") ?? 120) * 1000,
  }
}

const stamp = () =>
  new Date().toISOString().replaceAll(/[:.]/g, "-").slice(0, 19)

async function prune() {
  const names = (await readdir(SHOTS_DIR).catch(() => []))
    .filter((n) => n.endsWith(".png"))
    .sort()
  for (const name of names.slice(0, -KEEP_SHOTS)) {
    await unlink(join(SHOTS_DIR, name)).catch(() => null)
  }
}

// Waits for the file the game just wrote, then reads it once its size stops changing.
async function takeFile(dir: string, since: number) {
  const deadline = Date.now() + 10_000
  let last = -1
  while (Date.now() < deadline) {
    const path = await newestShot(dir, since)
    const size = path ? (await stat(path).catch(() => {}))?.size : undefined
    if (path && size && size === last) {
      return path
    }
    last = size ?? -1
    await Bun.sleep(150)
  }
  throw new Error(
    `The game said it took a screenshot, but no new file showed up in ${dir}.`,
  )
}

async function shot(opts: ReturnType<typeof options>, window?: string) {
  const { wowDir } = await devInfo()
  const dir = join(wowDir, "Screenshots")
  // File times have coarse resolution on some filesystems; a second of slack is plenty.
  const since = Date.now() - 1000
  check(await ask({ action: "shot", window }, opts.waitMs))
  const source = await takeFile(dir, since)
  if (!/\.tga$/i.test(source)) {
    throw new Error(
      `Expected a TGA screenshot (wai asks for one); got ${source}. Left it in place.`,
    )
  }
  const img = frame(
    parseTga(new Uint8Array(await readFile(source))),
    opts.shotOptions,
  )
  const out =
    opts.shotOptions.out ??
    join(
      SHOTS_DIR,
      `${stamp()}${window ? `-${window}` : ""}${opts.shotOptions.region ? `-${opts.shotOptions.region}` : ""}.png`,
    )
  await mkdir(join(out, ".."), { recursive: true })
  await writeFile(out, encodePng(img))
  // The player's Screenshots folder isn't ours to fill.
  await unlink(source).catch(() => null)
  await prune()
  console.log(`${out} (${img.width}x${img.height})`)
}

// When the running client started (ms), from `ps`; undefined if it isn't running or not on macOS.
function clientStart() {
  if (process.platform !== "darwin") {
    return
  }
  const ps = Bun.spawnSync(["ps", "-axo", "lstart=,comm="]).stdout.toString()
  const line = ps
    .split("\n")
    .find((l) => l.endsWith("/MacOS/World of Warcraft"))
  const started = line ? Date.parse(line.slice(0, 24)) : Number.NaN
  return Number.isNaN(started) ? undefined : started
}

// Addon files the running client hasn't seen: created after it started. /reload won't load them.
async function newFiles(wowDir: string) {
  const started = clientStart()
  if (started === undefined) {
    return []
  }
  let root: string
  try {
    root = realpathSync(join(wowDir, "Interface", "AddOns", "wai"))
  } catch {
    return []
  }
  const found: string[] = []
  for (const name of await readdir(root, { recursive: true })) {
    if (
      !/\.(lua|xml|toc|tga|blp|png|ttf)$/i.test(name) ||
      /^(ui|test|tools)[\\/]/.test(name)
    ) {
      continue
    }
    const s = await stat(join(root, name)).catch(() => {})
    if (s && s.birthtimeMs > started) {
      found.push(name)
    }
  }
  return found
}

async function reload(opts: ReturnType<typeof options>) {
  const { wowDir } = await devInfo()
  const status = await ask({ action: "reload" }, opts.waitMs)
  if (status === "off") {
    // Fallback: the player reloads; the link's hello says when the UI is back.
    console.error(
      "Dev mode is off, so wai can't reload for you. Type /reload in game (or turn on /wai → Developer → Dev mode). Waiting…",
    )
    check(await call({ action: "hello", timeout: opts.waitMs }))
  } else {
    check(status)
  }
  console.log("UI reloaded.")
  const fresh = await newFiles(wowDir)
  if (fresh.length) {
    console.log(
      `New files since WoW started need a full client restart (the player's call; /reload won't load them): ${fresh.join(", ")}`,
    )
  }
  if (opts.shot) {
    await Bun.sleep(SETTLE_MS)
    await shot(opts)
  }
}

async function errors(args: string[]) {
  const wowDir = (await devInfo().catch(() => {}))?.wowDir ?? findWowDir()
  if (!wowDir) {
    throw new Error(
      "Couldn't find WoW: Forever. Set WOW_DIR or run wai install.",
    )
  }
  const all = args.includes("--all")
  const path = join(wowDir, "WTF", "SavedVariables", "Blizzard_Console.lua")
  const src = await readFile(path, "utf-8").catch(() => "")
  const found = src ? consoleErrors(src, all) : []
  const saved = await stat(path).catch(() => {})
  const ago = saved
    ? Math.round((Date.now() - saved.mtimeMs) / 1000)
    : undefined
  console.log(
    ago === undefined
      ? `No ${path} yet: the client writes it on /reload and logout.`
      : `Blizzard_Console.lua saved ${ago}s ago (the client writes it on /reload and logout).`,
  )
  // XML load errors land in FrameXML.log, which the client only rewrites when it has some: older
  // than this run means it's another run's.
  const xmlPath = join(wowDir, "Logs", "FrameXML.log")
  const xmlTime = (await stat(xmlPath).catch(() => {}))?.mtimeMs ?? 0
  const current = xmlTime >= (clientStart() ?? 0)
  const xml = (current ? await readFile(xmlPath, "utf-8").catch(() => "") : "")
    .split("\n")
    .filter((l) => l.trim() && (all || WAI.test(l)))
  for (const e of found) {
    console.log(`\n${e.count > 1 ? `(x${e.count}) ` : ""}${e.text}`)
  }
  for (const l of xml) {
    console.log(`\nFrameXML.log: ${l.trim()}`)
  }
  if (!found.length && !xml.length) {
    console.log(all ? "No errors this session." : "No wai errors this session.")
    return
  }
  process.exitCode = 1
}

// `wai dev run -- <command>`: runs a whole sequence (a script, `sh -c "…"`) holding the lock; the
// wai dev commands inside it share it.
async function run(argv: string[], token: string) {
  const [cmd, ...rest] = argv[0] === "--" ? argv.slice(1) : argv
  if (!cmd) {
    throw new Error(
      'wai dev run wants a command: wai dev run -- sh -c "wai dev open character && wai dev shot"',
    )
  }
  const child = Bun.spawn([cmd, ...rest], {
    env: { ...process.env, [TOKEN_ENV]: token },
    stdio: ["inherit", "inherit", "inherit"],
  })
  process.exitCode = await child.exited
}

async function command(name: string | undefined, rest: string[], token = "") {
  const opts = options(rest)
  switch (name) {
    case "shot": {
      await shot(opts)
      break
    }
    case "reload": {
      await reload(opts)
      break
    }
    case "open": {
      const [window] = rest
      if (!window || !(WINDOWS as readonly string[]).includes(window)) {
        throw new Error(explain("unknown"))
      }
      if (opts.shot) {
        await shot(opts, window)
      } else {
        check(await ask({ action: "open", window }, opts.waitMs))
        console.log(`Opened ${window}.`)
      }
      break
    }
    case "close": {
      check(await ask({ action: "close" }, opts.waitMs))
      console.log("Closed open windows.")
      break
    }
    case "errors": {
      await errors(rest)
      break
    }
    case "run": {
      await run(rest, token)
      break
    }
    default: {
      console.log(USAGE)
      if (name && name !== "help" && name !== "--help") {
        process.exitCode = 1
      }
    }
  }
}

const COMMANDS = new Set(["shot", "reload", "open", "close", "errors", "run"])

// Several agents share one client: each command (or `run` sequence) holds DEV_LOCK throughout, and
// the rest wait their turn.
export async function dev(args: string[]) {
  const [name, ...rest] = args
  if (!name || !COMMANDS.has(name)) {
    return command(name, rest)
  }
  const lockWait = Number(rest[rest.indexOf("--lock-wait") + 1])
  await mkdir(dirname(DEV_LOCK), { recursive: true })
  await withLock(DEV_LOCK, (token) => command(name, rest, token), {
    onWait: (pid) =>
      console.error(`Waiting for another agent's dev command (pid ${pid})…`),
    waitMs:
      (rest.includes("--lock-wait") && Number.isFinite(lockWait)
        ? lockWait
        : LOCK_WAIT_S) * 1000,
  })
}
