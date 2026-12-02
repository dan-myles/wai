import { expect, test } from "bun:test"
import { mkdtemp, readFile, rm, utimes, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"

import {
  WINDOWS,
  consoleErrors,
  explain,
  frame,
  newestShot,
  parseCrop,
  regionRect,
} from "./dev"

const blank = (width: number, height: number) => ({
  data: new Uint8Array(width * height * 3),
  height,
  width,
})

test("named regions cover the screen", () => {
  expect(regionRect("bottom", 2560, 1440)).toEqual({
    h: 480,
    w: 2560,
    x: 0,
    y: 960,
  })
  expect(regionRect("top", 2560, 1440)).toEqual({ h: 480, w: 2560, x: 0, y: 0 })
  expect(regionRect("right", 2560, 1440)).toEqual({
    h: 1440,
    w: 853,
    x: 1707,
    y: 0,
  })
  expect(regionRect("center", 2560, 1440)).toEqual({
    h: 480,
    w: 853,
    x: 853,
    y: 480,
  })
  expect(regionRect("bottom-left", 2561, 1441)).toEqual({
    h: 720,
    w: 1281,
    x: 0,
    y: 721,
  })
})

test("crop takes pixels or fractions, clamped to the shot", () => {
  expect(parseCrop("100,200,300,400", 2560, 1440)).toEqual({
    h: 400,
    w: 300,
    x: 100,
    y: 200,
  })
  expect(parseCrop("0.25, 0.5, 0.5, 0.5", 2560, 1440)).toEqual({
    h: 720,
    w: 1280,
    x: 640,
    y: 720,
  })
  expect(parseCrop("2500,1400,500,500", 2560, 1440)).toEqual({
    h: 40,
    w: 60,
    x: 2500,
    y: 1400,
  })
  expect(() => parseCrop("1,2,3", 100, 100)).toThrow("x,y,w,h")
  expect(() => parseCrop("a,b,c,d", 100, 100)).toThrow("x,y,w,h")
  expect(() => parseCrop("100,0,10,10", 100, 100)).toThrow("outside")
})

test("full shots shrink to fit; crops keep full detail unless asked", () => {
  const shot = blank(2560, 1440)
  expect(frame(shot, {}).width).toBe(1600)
  expect(frame(shot, { max: 0 }).width).toBe(2560)
  const bottom = frame(shot, { region: "bottom" })
  expect([bottom.width, bottom.height]).toEqual([2560, 480])
  const zoom = frame(shot, { crop: "0,0,0.5,0.5", region: "bottom" })
  expect([zoom.width, zoom.height]).toEqual([1280, 240])
  expect(frame(shot, { region: "bottom", scale: 0.5 }).width).toBe(1280)
  expect(() => frame(shot, { region: "middle" })).toThrow("unknown region")
  expect(() => frame(shot, { scale: 2 })).toThrow("--scale")
})

const CONSOLE = `
Blizzard_Console_SavedVars = {
["version"] = 3,
["messageHistory"] = {
{
"Lua Error: [string \\"@Interface/AddOns/wai/ui.lua\\"]:10: old run",
3,
},
{
"-------------------------------------------------- Previous Session --------------------------------------------------",
0,
},
{
"Time set to 12/2/2026 (Wed) 13:03",
0,
},
{
"Lua Error: Interface/AddOns/wai/hud/units/units.lua:42: attempt to compare secret number\\n[Interface/AddOns/wai/hud/units/units.lua]:42: in function <...>\\n",
3,
},
{
"Lua Error: Interface/AddOns/wai/hud/units/units.lua:42: attempt to compare secret number\\n[Interface/AddOns/wai/hud/units/units.lua]:42: in function <...>\\n",
3,
},
{
"Lua Error: ...lizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua:2623: bad argument #1 to 'pairs'",
3,
},
{
"[ADDON_ACTION_BLOCKED] AddOn 'wai' tried to call the protected function 'MultiBarBottomLeft:Show()'.",
0,
},
},
["isShown"] = false,
}
`

test("console errors: this run only, wai's, repeats folded", () => {
  const found = consoleErrors(CONSOLE)
  expect(found.map((e) => e.count)).toEqual([2, 1])
  expect(found[0]!.text).toStartWith(
    "Lua Error: Interface/AddOns/wai/hud/units/units.lua:42",
  )
  expect(found[1]!.text).toContain("ADDON_ACTION_BLOCKED")
  expect(consoleErrors(CONSOLE, true)).toHaveLength(3)
  expect(consoleErrors("Blizzard_Console_SavedVars = {}")).toEqual([])
})

test("the dev-mode gate: only ok goes ahead; combat waits; off says how to turn it on", () => {
  expect(explain("ok")).toBeUndefined()
  expect(explain("combat")).toBe("retry")
  expect(explain("busy")).toBe("retry")
  expect(explain("off")).toContain("/settings → About → Dev mode")
  expect(explain("offline")).toContain("never launches")
  expect(explain("missing ToggleAchievementFrame is missing")).toContain(
    "no such window",
  )
  expect(explain("addons-shot-only")).toContain("--shot")
})

test("finds the screenshot the game just wrote, not older ones or other files", async () => {
  const dir = await mkdtemp(join(tmpdir(), "wai-shots-"))
  try {
    const old = join(dir, "WoWScrnShot_110926_135255.tga")
    const fresh = join(dir, "WoWScrnShot_120226_160000.tga")
    await writeFile(old, "x")
    await writeFile(fresh, "x")
    await writeFile(join(dir, "notes.txt"), "x")
    const since = Date.now() - 5000
    await utimes(old, new Date(since - 60_000), new Date(since - 60_000))
    expect(await newestShot(dir, since)).toBe(fresh)
    expect(await newestShot(dir, Date.now() + 60_000)).toBeUndefined()
    expect(await newestShot(join(dir, "missing"), 0)).toBeUndefined()
  } finally {
    await rm(dir, { force: true, recursive: true })
  }
})

test("window names match the addon's DEV_WINDOWS", async () => {
  const lua = await readFile(
    resolve(import.meta.dir, "../../addon/wai.lua"),
    "utf-8",
  )
  const block =
    /local DEV_WINDOWS = \{[^\n]*\n([\s\S]*?)\n\}/.exec(lua)?.[1] ?? ""
  const names = [...block.matchAll(/^ {4}(\w+) = /gm)].map((m) => m[1])
  expect([...names].sort()).toEqual([...WINDOWS].sort())
})
