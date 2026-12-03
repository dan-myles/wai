// Builds the gear window's item list, apps/addon/hud/gear/items.lua, from Wowhead's Forever database
// (its per-item XML and its tooltip endpoint; list pages refuse scripts). Every equippable item
// Forever has: slot, levels, quality, type, faction, stats in wai's scoring keys, and where it comes
// from (drop, quest, vendor, crafted), plus the zones and quests those name. Facts only, gathered for
// wai; no other addon's lists are used.
//
// Usage: bun scripts/gear-items.ts [--max 24000] [--jobs 8] [--rate 0.8] [--tooltip-rate 10] [--offline]
// First every id's tooltip (the CDN, fast) to find the gear, then each gear item's XML (the site,
// slow) for its stats, faction and sources.
// Responses are cached in .cache/wowhead-items/, so a rerun only asks for what it hasn't seen.
import { mkdir, readFile, writeFile } from "node:fs/promises"
import { join, resolve } from "node:path"

const ROOT = resolve(import.meta.dir, "..")
const CACHE = join(ROOT, ".cache", "wowhead-items")
const OUT = resolve(ROOT, "../addon/hud/gear/items.lua")
const SITE = "https://www.wowhead.com/forever"
const TOOLTIP = "https://nether.wowhead.com/forever/tooltip"
const HEADERS = { "user-agent": "wai (+https://github.com/dan-myles/wai)" }

const arg = (name: string, fallback: number) => {
  const i = process.argv.indexOf(`--${name}`)
  const v = i === -1 ? undefined : Number(process.argv[i + 1])
  return v !== undefined && Number.isFinite(v) ? v : fallback
}
const MAX = arg("max", 24_000)
const JOBS = arg("jobs", 8)

type Json = Record<string, unknown>
interface Item {
  json?: Json
  equip?: Json
}

const sleep = (ms: number) => Bun.sleep(ms)

// Wowhead's site sits behind a firewall that blocks a client asking too fast (it tripped at about
// two pages a second), and the block covers every wai bridge on that machine too. Its tooltip CDN
// takes far more. So each host has its own pace, and a refusal pauses that host for five minutes.
interface Pace {
  rate: number
  next: number
  paused: number
  queue: Promise<void>
}
const pace = (rate: number): Pace => ({
  rate,
  next: 0,
  paused: 0,
  queue: Promise.resolve(),
})
const SITE_PACE = pace(arg("rate", 0.8))
const TOOLTIP_PACE = pace(arg("tooltip-rate", 10))

// Waits for this host's next turn. Turns are handed out in order, one waiter at a time, so a long
// queue of requests costs one timer, not one per request.
function slot(p: Pace): Promise<void> {
  const turn = p.queue.then(async () => {
    for (;;) {
      const now = Date.now()
      const at = Math.max(p.next, p.paused)
      if (at <= now) {
        p.next = now + 1000 / p.rate
        return
      }
      await sleep(at - now)
    }
  })
  p.queue = turn
  return turn
}

const stamp = () => new Date().toISOString().slice(11, 19)

async function fetchText(url: string, host: Pace): Promise<string | undefined> {
  for (let attempt = 0; attempt < 12; attempt++) {
    await slot(host)
    try {
      const res = await fetch(url, { headers: HEADERS })
      if (res.status === 404) {
        return undefined
      }
      if (res.ok) {
        return await res.text()
      }
      if (res.status === 403 || res.status === 429) {
        if (host.paused < Date.now()) {
          console.log(
            `  ${stamp()} Wowhead refused (${res.status}); pausing 5 minutes`,
          )
        }
        host.paused = Math.max(host.paused, Date.now() + 300_000)
        continue
      }
    } catch {
      // network hiccup: retried below
    }
    await sleep(1000 * 2 ** Math.min(attempt, 5))
  }
  throw new Error(`Wowhead kept refusing ${url}`)
}

// --offline builds from the item details already cached and asks the site nothing (a partial
// catalogue while a crawl runs); zone and quest names still come from the tooltip CDN.
const OFFLINE = process.argv.includes("--offline")

async function cached<T>(
  key: string,
  load: () => Promise<T>,
  site = false,
): Promise<T | null> {
  const path = join(CACHE, `${key}.json`)
  try {
    return JSON.parse(await readFile(path, "utf8")) as T
  } catch {
    if (OFFLINE && site) {
      return null
    }
    const value = await load()
    await writeFile(path, JSON.stringify(value ?? null))
    return value
  }
}

// The XML's json blobs are object bodies without their braces.
function blob(xml: string, tag: string): Json | undefined {
  const m = xml.match(
    new RegExp(`<${tag}><!\\[CDATA\\[(.*?)\\]\\]></${tag}>`, "s"),
  )
  if (!m?.[1]) {
    return undefined
  }
  try {
    return JSON.parse(`{${m[1]}}`) as Json
  } catch {
    return undefined
  }
}

const item = (id: number) =>
  cached<Item | null>(
    `i${id}`,
    async () => {
      const xml = await fetchText(`${SITE}/item=${id}&xml`, SITE_PACE)
      if (!xml?.includes("<json>")) {
        return null
      }
      return { json: blob(xml, "json"), equip: blob(xml, "jsonEquip") }
    },
    true,
  )

const tooltip = (type: string, id: number) =>
  cached<{ name?: string; tooltip?: string; quality?: number } | null>(
    `t${type[0]}${id}`,
    async () => {
      const text = await fetchText(`${TOOLTIP}/${type}/${id}`, TOOLTIP_PACE)
      return text
        ? (JSON.parse(text) as { name?: string; tooltip?: string })
        : null
    },
  )

async function pool<T>(list: T[], fn: (x: T) => Promise<unknown>) {
  let next = 0
  let done = 0
  const worker = async () => {
    while (next < list.length) {
      const x = list[next++]!
      await fn(x)
      done++
      if (done % 1000 === 0) {
        console.log(`  ${done}/${list.length}`)
      }
    }
  }
  await Promise.all(Array.from({ length: JOBS }, worker))
}

// Wowhead's stat keys -> wai's (score.lua's): Forever's flat percentages arrive as rating at the
// level-60 rate, converted the same way the client's are.
const PLAIN: Record<string, string> = {
  str: "str",
  agi: "agi",
  sta: "sta",
  int: "int",
  spi: "spi",
  armor: "armor",
  armorbonus: "armor",
  atkpwr: "atkpwr",
  rgdatkpwr: "rgdatkpwr",
  feratkpwr: "feratkpwr",
  splpwr: "splpwr",
  spldmg: "spldmg",
  splheal: "splheal",
  arcsplpwr: "arcsplpwr",
  firsplpwr: "firsplpwr",
  frosplpwr: "frosplpwr",
  holsplpwr: "holsplpwr",
  natsplpwr: "natsplpwr",
  shasplpwr: "shasplpwr",
  hastertng: "hastertng",
  defrtng: "defrtng",
  block: "block",
  manargn: "manargn",
  healthrgn: "healthrgn",
}
const PCT: Record<string, [string, number]> = {
  hitrtng: ["hitPct", 10],
  splhitrtng: ["hitPct", 10],
  critstrkrtng: ["critPct", 14],
  splcritstrkrtng: ["critPct", 14],
  exprtng: ["expPct", 10],
  dodgertng: ["dodgePct", 12],
  parryrtng: ["parryPct", 15],
  blockrtng: ["blockPct", 5],
}
// Melee and ranged variants only count when the item has no general rating of that kind.
const VARIANT: Record<string, string> = {
  mlehitrtng: "hitrtng",
  rgdhitrtng: "hitrtng",
  mlecritstrkrtng: "critstrkrtng",
  rgdcritstrkrtng: "critstrkrtng",
}

function stats(it: Item): string {
  const e = it.equip ?? {}
  const out = new Map<string, number>()
  const add = (k: string, v: number) => out.set(k, (out.get(k) ?? 0) + v)
  for (const [k, raw] of Object.entries(e)) {
    if (typeof raw !== "number") {
      continue
    }
    const base = VARIANT[k]
    const key = base && e[base] === undefined ? base : k
    const plain = PLAIN[key]
    const pct = PCT[key]
    if (plain) {
      add(plain, raw)
    } else if (pct) {
      add(pct[0], raw / pct[1])
    }
  }
  const dps = it.json?.dps
  if (typeof dps === "number" && dps > 0) {
    out.set("dps", dps)
  }
  return [...out].map(([k, v]) => `${k}=${Number(v.toFixed(2))}`).join(",")
}

// Wowhead's source codes we show; the rest (fished, pickpocketed, store...) aren't how gear is found.
const KIND: Record<number, string> = {
  1: "c",
  2: "d",
  3: "p",
  4: "q",
  5: "v",
  11: "e",
}

interface More {
  t?: number
  ti?: number
  n?: string
  z?: number
  c?: number
  s?: number
}

const clean = (s: string) => s.replaceAll(/[~;]/g, " ")

// "d~Baron Rivendare~10440~2017;q~WANTED: "Hogger"~176~12;v;c~~~165" (kind~name~id~zone or skill).
function sources(it: Item, zones: Set<number>, quests: Set<number>): string {
  const codes = (it.json?.source as number[] | undefined) ?? []
  const more = (it.json?.sourcemore as More[] | undefined) ?? []
  const out: string[] = []
  for (const [i, code] of codes.entries()) {
    const kind = KIND[code]
    if (!kind) {
      continue
    }
    const m = more[i]
    if (!m) {
      // A drop with no named source is a world drop.
      out.push(kind === "d" ? "w" : kind)
      continue
    }
    const name = m.n ? clean(m.n) : ""
    if (kind === "q") {
      if (m.ti) {
        quests.add(m.ti)
      }
      if (m.c && m.c > 0) {
        zones.add(m.c)
      }
      out.push(`q~${name}~${m.ti ?? ""}~${m.c && m.c > 0 ? m.c : ""}`)
    } else if (kind === "c") {
      out.push(`c~~~${m.s ?? ""}`)
    } else {
      if (m.z) {
        zones.add(m.z)
      }
      out.push(`${m.t === 2 ? "o" : kind}~${name}~${m.ti ?? ""}~${m.z ?? ""}`)
    }
  }
  return out.slice(0, 3).join(";")
}

const lua = (s: string) =>
  `"${s.replaceAll("\\", "\\\\").replaceAll('"', '\\"').replaceAll("\n", " ")}"`

// The slot names a gear tooltip starts with.
const GEAR_SLOTS = new Set([
  "Head",
  "Neck",
  "Shoulder",
  "Back",
  "Chest",
  "Wrist",
  "Hands",
  "Waist",
  "Legs",
  "Feet",
  "Finger",
  "Trinket",
  "One-Hand",
  "Two-Hand",
  "Main Hand",
  "Off Hand",
  "Held In Off-hand",
  "Ranged",
  "Thrown",
  "Relic",
])

// Equippable: armour or weapon in a slot a character uses (not shirts, tabards, bags or ammo).
const SLOTS = new Set([
  1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 20, 21, 22, 23, 25,
  26, 28,
])

async function main() {
  await mkdir(CACHE, { recursive: true })
  const ids = Array.from({ length: MAX }, (_, i) => i + 1)
  console.log(
    `${stamp()} Reading ${ids.length} tooltips from Wowhead Forever...`,
  )
  // Each gear item's details are asked for as soon as its tooltip says it's gear; they queue on the
  // site's slow pace while the tooltips run on.
  const items = new Map<number, Item>()
  const details: Promise<void>[] = []
  const detail = async (id: number) => {
    const it = await item(id)
    if (it) {
      items.set(id, it)
    }
  }
  await pool(ids, async (id) => {
    if (OFFLINE) {
      details.push(detail(id))
      return
    }
    const t = await tooltip("item", id)
    const where = t?.tooltip?.match(
      /<table width="100%"><tr><td>([^<]*)<\/td>/,
    )?.[1]
    if (where && GEAR_SLOTS.has(where)) {
      details.push(detail(id))
    }
  })
  console.log(
    `${stamp()} ${details.length} gear items; waiting for their details...`,
  )
  await Promise.all(details)
  const zones = new Set<number>()
  const quests = new Set<number>()
  const rows: string[] = []
  for (const id of [...items.keys()].sort((a, b) => a - b)) {
    const it = items.get(id)!
    const j = it.json ?? {}
    const inv = Number(j.slot ?? 0)
    const quality = Number(j.quality ?? 0)
    const req = Number(j.reqlevel ?? 1)
    const kind = Number(j.classs ?? -1)
    if (!SLOTS.has(inv) || (kind !== 2 && kind !== 4) || req > 60) {
      continue
    }
    const src = sources(it, zones, quests)
    // Grey and white gear is only worth listing when a quest gives it.
    if (quality < 1 || (quality < 2 && !src.includes("q~"))) {
      continue
    }
    if (!src) {
      continue // no known way to get it on Forever
    }
    const fields = [
      clean(String(j.name ?? "")),
      inv,
      req,
      Number(j.level ?? 0),
      quality,
      kind,
      Number(j.subclass ?? 0),
      Number(j.side ?? 3),
      stats(it),
      src,
    ]
    rows.push(`    [${id}] = ${lua(fields.join("|"))},`)
  }
  console.log(
    `${rows.length} gear items; ${zones.size} zones, ${quests.size} quests`,
  )
  const zoneRows: string[] = []
  await pool(
    [...zones].sort((a, b) => a - b),
    async (z) => {
      const t = await tooltip("zone", z)
      if (!t?.name) {
        return
      }
      const html = t.tooltip ?? ""
      const kind = html.match(/Type: (\w+)/)?.[1] ?? "Zone"
      const range = html.match(/Level (\d+)(?:-(\d+))?/)
      const lo = range?.[1] ?? ""
      const hi = range?.[2] ?? lo
      const where = html.match(/Location: ([^<]+)/)?.[1] ?? ""
      zoneRows.push(
        `    [${z}] = ${lua(`${clean(t.name)}|${kind}|${lo}|${hi}|${clean(where)}`)},`,
      )
    },
  )
  const questRows: string[] = []
  await pool(
    [...quests].sort((a, b) => a - b),
    async (q) => {
      const t = await tooltip("quest", q)
      const level = t?.tooltip?.match(/Level (\d+)/)?.[1]
      if (level) {
        questRows.push(`    [${q}] = ${level},`)
      }
    },
  )
  const byId = (a: string, b: string) =>
    Number(a.match(/\[(\d+)\]/)?.[1]) - Number(b.match(/\[(\d+)\]/)?.[1])
  const today = new Date().toISOString().slice(0, 10)
  const text = `-- Generated by apps/cli/scripts/gear-items.ts from Wowhead's Forever database (${today}); don't edit.
-- Every equippable item Forever has that a player can get, for the gear window's lists. One string
-- per item, read by items.lua's G.item: name|slot|required level|item level|quality|class|subclass|
-- faction (1 Alliance, 2 Horde, 3 both)|stats in score.lua's keys|sources. A source is
-- kind~name~id~zone: d drop (npc), o object, w world drop, q quest (quest id, zone), v vendor,
-- c crafted (skill in the zone field), p PvP, e event. Slot is Wowhead's inventory type.

local _, ns = ...
local G = ns.gear

G.ITEMS = {
${rows.join("\n")}
}

-- Zone id -> name|type|lowest level|highest level|the zone a dungeon is in.
G.ZONES = {
${zoneRows.sort(byId).join("\n")}
}

-- Quest id -> its level.
G.QUEST_LEVEL = {
${questRows.sort(byId).join("\n")}
}
`
  await writeFile(OUT, text)
  console.log(`Wrote ${OUT}`)
}

await main()
