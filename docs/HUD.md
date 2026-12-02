# The wai UI (hud/)

wai's replacement for the default interface: unit frames, action bars, nameplates, auras, bags, chat,
minimap, tooltips, info panels and skins, in wai's design language (DESIGN.md), and changeable by
asking wai. Structured like ElvUI: one engine, one module per part of the screen, every setting a
path in a profile. It's off until the player turns it on (the login offer or `/wui`).

Read first: `docs/DESIGN.md` (look and feel), `docs/FOREVER-API.md` (what the client allows; secret
values!), then `hud/core/*.lua`.

## Layout

```
hud/core/      engine.lua (E: modules, profiles, events, combat queue, colours, kill)
               style.lua (E.border/panel/bar/icon/text/strip/skin/buttonStates/shadow)
               movers.lua (E.mover, edit mode), options.lua (/wui window), layout.lua (agent + profile strings)
               install.lua (login offer, setup, the "general" module)
hud/worldmap/  wai's own world map window (not WorldMapFrame; see below)
hud/gear/      the gear advisor: item scores and upgrade marks other parts draw (see below)
hud/<part>/    one folder per part; <part>.xml lists its Lua files in load order (the TOC includes it)
test/ui.lua    headless runner; test/wow.lua is the client stub; test/ui/<part>.lua is each part's suite
```

## A module

```lua
local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local M = E.module("plates", {
    label = "Nameplates",     -- shown in /wui
    order = 40,               -- init order (maps 20 < units 30 < everything else)
    secure = false,           -- true if Update touches protected frames (then it waits for combat to end)
    defaults = { width = 140, health = { height = 10 }, onlyMine = true },
    options = {
        { title = "Size", rows = {
            { key = "width", type = "range", min = 80, max = 260, step = 1, label = "Width", hint = "..." },
            { key = "health.height", type = "range", min = 4, max = 30, step = 1, label = "Health height" },
        } },
        { title = "Auras", rows = {
            { key = "onlyMine", type = "toggle", label = "Only my debuffs" },
            { key = "style", type = "select", values = { { "bar", "Bar" }, { "icons", "Icons" } }, label = "Style" },
            { key = "color", type = "color", label = "Colour" },   -- { r, g, b[, a] } 0-1
        } },
    },
})

function M:Initialize()  -- once at login, only when the wai UI and this part are on
    -- build frames, E.kill() the Blizzard ones, E.mover(frame, "Name", "Label", { point, relPoint, x, y })
    self:Update()
end

function M:Update()      -- re-apply self.db; runs after every option change and profile switch
end
```

- Reserved module fields: `db`, `running`, `name`, `label`, `options`, `order`, `secure`, `Initialize`,
  `Update`, `banner` (optional: `function() -> { text, button, onClick }`, a status line the options
  window draws over the part's page). Keep your own state on other fields (or a local table); the engine reads its own name for a
  module through `E.nameOf(m)`.
- `M.db` is this module's table in the live profile. Read it in `Update`; never cache sub-tables
  across calls (a profile switch replaces them).
- Every option row's `key` must exist in `defaults` with the same type; `E.set` refuses anything
  else, and so the agent can't break a profile. Mark rows that only apply after a reload `reload = true`.
- Events: `E.on(event, fn)` for global ones (guarded for you); unit events on your own frames with
  `RegisterUnitEvent`, wrapping handlers in `ns.core.guard`.
- Protected frames (secure buttons, Blizzard action bars) can't be created, moved, resized, shown or
  hidden in combat: build them in `Initialize` (login is out of combat), and use `E.afterCombat(key, fn)`.
- Blizzard frames: `E.kill(frame)` (reparents to a hidden frame and unregisters events), or
  `E.strip` + `E.skin` to restyle in place.
- Positions: `E.mover` only, so edit mode and the agent can move everything. Defaults follow the
  concept (below). Mover names are `PascalCase`, unique, stable (they're saved).
- Use the style.lua / theme.lua primitives for anything visual; add a primitive to style.lua (or
  theme.lua) rather than one-off drawing.
- Never automate gameplay: no auto-selling, auto-repair, auto-accept, auto-loot or casting.
  Buttons the player clicks are fine.
- Secret values: see FOREVER-API.md. The stub (test/wow.lua) makes health, power and percents secret
  tables that throw on comparison, arithmetic, indexing and concatenation, so tests catch misuse.

## Testing

`luajit test/ui.lua . <part>` runs one suite; `task ci` runs all. A suite file:

```lua
return {
  stubs = function(W) ... end,   -- add client APIs/frames your part needs, before the addon loads
  run = function(t) ... end,     -- t.W (stub), t.E, t.ns, t.ok(cond, msg), t.eq(a, b, msg)
}
```

The stub records everything: `W.fire(event, ...)`, `W.tick(dt, n)`, `W.combat(on)`,
`W.texts(pattern)` (visible FontStrings), `W.units[unit]` (fake unit data), `W.auras[unit]`,
`W.secret(v)`, `W.templates[name] = function(frame)` (what an XML template adds). Unknown capitalised
methods are no-ops, so stub only what you assert on.

## World map (hud/worldmap/)

A window of wai's own, not a restyled `WorldMapFrame`. Forever's gamepad interface reads the Mainline
map's tables and pins from secure code as it opens and closes, so anything an addon writes into it
taints that code and blocks actions. The module never touches `WorldMapFrame`: the map key is pointed
at the window with `SetOverrideBindingClick` (out of combat, the player's own binding untouched), and
Blizzard's map still opens for the quest log and quest links.

- `view.lua` is pure maths (tested directly): a view is the viewport size, the canvas size (the
  map's first art layer), a zoom (1 = the whole map fits) and the map point at the centre. Zoom
  eases in log space; a wheel zoom keeps its anchor (the point under the cursor) every frame; the
  centre is clamped so the map's edge never comes inside the viewport.
- `art.lua` draws `C_Map.GetMapArtLayerTextures` tiles (the sharpest layer, scaled to canvas
  units, the last row and column cropped) and `C_MapExplorationInfo` overlays on a canvas that
  `window.lua` scales and moves. It also walks the map tree (parents, the child under a point,
  rects, projection between maps).
- `pins.lua` places pins on an unscaled layer from map coordinates, so they keep their size.
  Facing, positions, names and classes can be secret: guard each.
- The public API is `ns.worldmap` (`toggle`, `open(mapID, x, y)`, `openZone(zone, x, y)`), used by
  chat links, `[[map:...]]` and the info strip.

## Gear (hud/gear/)

wai's own levelling-gear advisor; it depends on no other addon. `score.lua` reads an item's stats from
the client (`C_Item.GetItemStats`; Forever's flat "+1% hit" comes back as rating at the level-60 rate),
weights them for the player's class, spec (their pick in `gear.specs.<CLASS>`, else their biggest
talent tree, else the class's levelling spec) and level bracket (`weights.lua`), adds weapon DPS for the
hand it goes in (off hand half), checks the class can use it (Classic-era proficiencies, mail and plate
from 40, dual wield, shields, relics) and compares it with what's worn in the slot it would take
(rings and trinkets: the weaker; a two-hander: both hands).

- Any part that shows items marks them with `ns.gear.mark(parent, opts)` (an arrow and "+12%") and
  `ns.gear.show(mark, link, { later = true })`; `ns.gear.on(surface)` says whether the player wants
  marks there. Bags, the loot window and roll cards do; `surfaces.lua` covers tooltips, the paper doll,
  quest rewards (best pick: biggest upgrade, else best sell price) and the merchant.
- `ns.gear.onChange(fn)` re-draws after gear, level, talents, options or item data change.
- Marks only inform: nothing equips, buys, picks a reward or rolls.
- Scoring approach inspired by Forever Leveling BiS (Thunder); `weights.lua` is that addon's MIT-licensed
  v0.12.0-beta stat model, reshaped, with its licence. Don't copy anything from its later releases
  (All Rights Reserved).

## The agent

wai reads the UI with the `layout` game query (`E.describe`, with a part name for its options) and
changes it with `[[layout:path=value; ...]]` in a reply (`E.applyLayout`). Option labels and hints
are what it reads, so write them for a player.

## Concept (default layout)

![wai UI concept](assets/hud-concept.jpg)

Reference screen 1365x768 UI units (bottom-centre cluster):
- Round minimap at bottom centre (~137 across, centre ~96 up), inside a ring: left arc player
  health, right arc player power, thin inner XP ring; wai's portrait button on top of the ring.
- Action bars as two 6x2 blocks either side of the ring (buttons ~31, gap ~3): left block buttons
  1-6 over bar 2's 1-6, right block 7-12 over bar 2's 7-12. Keybinds top-right of each button.
- Player info right-aligned above the left block (combat badge, level, name, big health numbers and
  %), player buffs above it; pet and power mirrored above the right block.
- Player cast bar centred above the cluster (~184 wide).
- Target at top centre: round portrait, gold name + ELITE chip, "Level 35 · Furbolg · targeting
  you", a ~310 wide health bar with values and %, thin power bar, target-of-target chip to the
  right, cast bar and the player's debuffs on it below.
- No compass strip (the concept had one; it was removed). wai's own waypoint arrow sits at the top.
- Party list on the left (PARTY label, round role/class rings, name, %, thin bar, debuff marker).
- Chat pinned bottom-left, boxless, its docked tabs in one row, fading out when idle; wai's chat window
  bottom-right; info strip (off by default: gold, durability, fps · ms, free bag slots) under it.
