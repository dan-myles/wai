# The wai UI (hud/)

wai's replacement for the default interface: unit frames, action bars, nameplates, auras, bags, chat,
minimap, tooltips, info panels and skins, in wai's design language (DESIGN.md), and changeable by
asking wai. Structured like ElvUI: one engine, one module per part of the screen, every setting a
path in a profile. It's off until the player turns it on (the login offer, or `/wai` → Interface).

Read first: `docs/DESIGN.md` (look and feel), `docs/FOREVER-API.md` (what the client allows; secret
values!), then `hud/core/*.lua`.

## Layout

```
hud/core/      engine.lua (E: modules, profiles, events, combat queue, colours, kill)
               style.lua (E.border/panel/bar/icon/text/strip/skin/buttonStates/shadow)
               movers.lua (E.mover, edit mode, the inspector), editmode.lua (Blizzard's Edit Mode taken over)
               options.lua (its pages in wai's settings window, E.control, E.tools), layout.lua (agent + profile strings)
               install.lua (login offer, setup, the "general" module)
hud/worldmap/  wai's own world map window (not WorldMapFrame; see below)
hud/gear/      the gear advisor: item scores and upgrade marks other parts draw (see below)
hud/armory/    the character armory: wai's character screen over Blizzard's sheet (see below)
hud/quests/    wai's own quest tracker (see below)
hud/meter/     wai's own damage meter over C_DamageMeter (see below)
hud/timeline/  the combat timeline: your cast bar and swing timers on one time axis (see below)
hud/<part>/    one folder per part; <part>.xml lists its Lua files in load order (the TOC includes it)
test/ui.lua    headless runner; test/wow.lua is the client stub; test/ui/<part>.lua is each part's suite
```

## A module

```lua
local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local M = E.module("plates", {
    label = "Nameplates",     -- its page in /wai > Interface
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
  `Update`, `banner` (optional: `function() -> { text, button, onClick }`, a status line the settings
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
- Positions: `E.mover` only, so edit mode and the agent can move everything. Mover names are
  `PascalCase`, unique, stable (they're saved). A mover belongs to the module whose `Initialize` made
  it (or `opts.module`); edit mode's inspector shows that module's rows under a key naming the mover
  (`player.*` for `Player`, `stance.*` for `StanceBar`), `opts.keys` when given, else all of them.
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

## Edit mode (core/movers.lua, core/editmode.lua)

wai's edit mode replaces Blizzard's HUD Edit Mode while the wai UI is on. Open it with `/wai move`,
the settings window, `[[layout:edit=on]]`, or any of Blizzard's ways in: the Esc menu's Edit Mode
button, `/editmode`, or a key bound to Edit Mode. Every mover shows as a gold outline: drag (snaps to
the grid and other pieces' edges; Shift skips), arrow keys nudge the selected one (Shift: 10), right-
click resets it, click opens the **inspector** beside it (the piece's options from its module's
schema, Reset position, Reset its settings). The toolbar has the profile, Grid and Snap switches
(the player's own, `WaiDB.hud.global`), Undo (every change this session), Reset all and Done; Esc
closes it. Combat closes it.

Taint: wai never calls Blizzard's `EnterEditMode`/`ExitEditMode` and replaces no Blizzard function.
- Esc menu: an addon button covers Blizzard's Edit Mode button (re-found on every `InitButtons`, since
  the menu pools its buttons) and takes the click; Blizzard's button and script stay untouched.
  `HideUIPanel` goes through Blizzard's secure panel delegate.
- `/editmode`: its `SlashCmdList` entry is wrapped, which only taints that command's own dispatch.
- Key bindings: an override binding (set out of combat, per key, owner-scoped) clicks wai's button.
- Last resort: if something else opens Blizzard's Edit Mode, it's closed the next frame out of combat
  (its exit then runs tainted, which is why it's not the way in) and wai's opens.
- With the wai UI off, none of this is installed and Blizzard's Edit Mode works normally. Blizzard's
  layout only applies to Blizzard's system frames; the ones wai keeps sit on movers (`misc.hold`
  puts them back when Blizzard moves them).

## Quests (hud/quests/)

wai's own objective tracker; Blizzard's (`ObjectiveTrackerFrame`, or `QuestWatchFrame`/`WatchFrame`) is
parked under `E.hidden` with its events on, after combat, and re-parked if Blizzard re-parents it. It
reads the classic quest log API Forever answers (`GetQuestLogTitle`, `GetQuestLogLeaderBoard`), with
`C_QuestLog` only for watches (both families are read and both untrack), distance and waypoints; every
call is pcall'd and secret-checked.
- quests.lua reads and groups (the log's zone headers with the player's zone first, nearest first, or
  none); tracker.lua draws it in a fixed-height holder on the `Quests` mover; card.lua is the quest card.
- Click opens wai's quest card (description, Ask wai, Waypoint, Map, Track); shift-click untracks;
  right-click folds a quest; the header folds everything; `combat` folds or hides it while fighting.
- It never opens Blizzard's quest log or map (QuestMapFrame taints the Mainline map; see World map).
  The card's Map button opens wai's map on the quest.
- No quest item buttons: secure buttons would make the tracker protected in combat. Items are used
  from the bags.

## Nameplates (hud/plates/)

One wai frame per Blizzard plate (pooled with theirs), refreshed when the plate shows a new unit.
`plates.lua` options and secret helpers, `filters.lua` colours and curves, `plate.lua` the frame,
`cast.lua`, `auras.lua`, `manager.lua` (lifecycle, CVars).
- **Auras never pass through our Lua.** Each plate has two native `AuraContainer`s pointed at its
  `nameplateN` token: your debuffs (`HARMFUL|PLAYER`) above the name, and a larger row left of the
  bars with others' `HARMFUL|CROWD_CONTROL` and `HELPFUL|BIG_DEFENSIVE` (gold). The client fills
  icons, countdown numbers, swipe, stacks and dispel borders from data that is secret in combat;
  reading it ourselves errors ("secret while tainted"). No `UNIT_AURA` handler at all.
- Name line: raid icon, then art (a hostile player's class icon, the gold dragon for elites, silver
  for rares, a skull for bosses; a tinted diamond where the client lacks the atlas; never a "+" or a
  label), level in difficulty colour, name, and health text at the right. The target's health text
  has its own mode (`health.targetText`, value and percent by default); value and percent are two
  strings so neither secret is joined to the other.
- Hierarchy: the target is larger, glows gold, has a gold name and draws one stratum above the
  other plates (BACKGROUND/LOW only, never into the HUD); others fade; focus has a pale blue
  border; pets, totems and guardians are drawn at `minionScale` with no level.
- Cast bars: spell, time from duration objects, shield, important colour, and who it's aimed at
  ("YOU" in red), kept current by `UNIT_TARGET`.

### What PvP players want on plates (research)

Studied: Plater's PvP profiles, Tidy/ThreatPlates, BigDebuffs, Gladius and sArena, OmniCC,
NameplateAuras, and the Classic/TBC PvP setups built on them. What they show, in priority order:
1. Crowd control, immunities and big defensives on the enemy, large and sorted (BigDebuffs'
   order: immunity, CC, silence/lockout, root, defensive, offensive), apart from damage debuffs.
2. Your own DoTs and CC with readable countdowns (OmniCC-style numbers on the icon).
3. Enemy players by class at a glance: class-coloured bars plus a class icon; healers marked.
4. Cast bars that say whether you can kick it (shield), whether your interrupt is ready, and who
   the cast is aimed at; important casts (CC, heals) in a hotter colour.
5. Pets and totems told apart from players (smaller plates; icons for the totems that matter:
   Grounding, Tremor, Poison Cleansing, Earthbind).
6. Target, focus and mouseover emphasis; execute range; friendly plates name-only.

On Forever: 1–2 come from the client's own aura classifications (`CROWD_CONTROL`, `BIG_DEFENSIVE`),
so there's no spell list to keep up; 3 (class icons), 4 (shield, important, cast target), 5 (minion
scale) and 6 are in. Not possible or deferred (PARKING_LOT.md): healer marks (no specs, enemy roles
hidden, combat log closed), interrupt-ready colouring (needs the player's own cooldown in combat),
"interrupted by" names (combat log), per-totem icons (needs an NPC ID list).

### Cost

Measured headless (`luajit`, the stub; relative numbers, the client's C side not included):
`Health` 1.5 µs (2.0 µs with value and percent), `Emphasis` 1.0 µs, `Color` 0.2 µs, a target change
over every plate 1.0 µs per plate, a mouseover tick 0.06 µs per plate, aura changes 0 (no handler).
Unit events are registered per plate with `RegisterUnitEvent`, so the client only calls the plate
whose unit changed. The only OnUpdates: a cast bar without duration objects, and one mouseover
watcher that runs only while a plate is lit.

## Damage meter (hud/meter/)

wai's own meter over `C_DamageMeter` (the combat log is closed to addons; it's the data behind
Blizzard's meter). `data.lua` reads sessions, sources and spells and owns the options; `window.lua`
draws it on the `Meter` mover, over the minimap's footprint (its frame plus `maps.headroom()`, the zone
line over its rim). The list hugs the meter's bottom edge and grows upward, the header sliding with it.
- Blizzard's meter is an Edit Mode system: it's never touched, only switched off with its own
  `damageMeterEnabled` CVar. The player's value is kept in `WaiDB.hud.global.meterCVar` and put back
  when the meter part or the UI is off.
- Secret values (in combat: amounts, names, classes, GUIDs) only go to widgets: the bar's value and
  max, `AbbreviateNumbers` text, class colours through `C_ClassColor`. Sources arrive ranked, so the
  order needs no comparison; shares, the spell list and reports wait for plain numbers.
- Motion is one OnUpdate on the holder that idles when nothing moves. Rows are keyed by who they
  show (GUID, else name), so a new rank slides the same row; plain bars and numbers are eased by
  the meter, secret bars by the client (`Enum.StatusBarInterpolation`), and secret rows (no key)
  stay in place. `motion` off lands everything at once.
- Hover changes nothing but the controls, inline in the resting type: a caret on the title (the mode
  menu, `E.menu`), the fight's name on the right (the fights), three dots at the end (the actions;
  right-click anywhere on the header too). No panel or wash comes up. Always visible unless the
  player turns on `fade`. Reports go out only on that click, only to the player's group (solo:
  their own chat frame), never in combat.

## Combat timeline (hud/timeline/)

Your cast bar and swing timers in one element, on one time axis. `clock.lua` keeps the clock (when
each swing lands, the cast going on) and owns the options; `view.lua` draws it on the `Timeline`
mover, centred over the cluster just above the buff and debuff rows (`E.cluster.cast`).
- **Swings without the combat log:** `PLAYER_SWING (duration, swingType)` fires as each main-hand,
  off-hand or ranged swing goes off (it's what Blizzard's own swing timer runs on); Auto Shot (75)
  and Shoot (5019) through `UNIT_SPELLCAST_SUCCEEDED` back it up for ranged, never counted twice.
  `UnitAttackSpeed` gives the speeds (third return: ranged); `UNIT_ATTACK_SPEED` rescales a swing in
  flight. `PLAYER_ENTER/LEAVE_COMBAT` and `START/STOP_AUTOREPEAT_SPELL` say auto-attack is on;
  `C_SwingTimer` range checks dim a line whose target is out of reach.
- **Hunters:** Auto Shot's last `windup` seconds (0.5) are amber at the end of its line; a cast still
  going then holds the shot, so the wind-up turns red and a red mark shows where it lands instead.
- **Casts** use plain times from `UnitCastingInfo`/`UnitChannelInfo` to sit on the shared axis; if
  the client keeps them secret the bar runs on the duration object (`SetTimerDuration`) on its own
  scale, with no landing hairline.
- Blizzard's `PlayerCastingBarFrame` is killed; its swing timers (Edit Mode systems) are switched
  off through their `showSwingTimer` CVar only, the player's value kept in
  `WaiDB.hud.global.swingCVar` and put back with the timeline or the UI off.
- It only shows timing: nothing casts, queues or stops.

## Inventory: Blizzard's HUD with the wai UI on

Every Blizzard HUD system and always-on frame, what wai does with it and which part owns it.
Replace = wai draws its own; Hide = gone; Move = Blizzard's frame kept, on a wai mover (Blizzard's
layout can't move it back). "Overhaul" = the HUD overhaul thread (`hud/bars`, `hud/units`,
`hud/auras`); "skins" = the Blizzard window threads (`hud/skins`). Retail-only systems Forever
doesn't have are listed so they're handled if they appear.

Edit Mode systems (`Enum.EditModeSystem`, `EditModeManagerFrame.registeredSystemFrames`):

| System / frame | wai | Owner |
|---|---|---|
| Edit Mode itself (`EditModeManagerFrame`, its system dialogs) | Replace: wai's edit mode + inspector | core/editmode, core/movers |
| ActionBar: `MainActionBar`/`MainMenuBar`, `MultiBar*`, `MultiBar5-7`, `StanceBar`, `PetActionBar`, `PossessActionBar` | Replace (Blizzard's buttons in wai bars) | overhaul (bars) |
| CastBar: `PlayerCastingBarFrame` | Replace (the combat timeline) | timeline |
| SwingTimer: `SwingTimerMainHandFrame`, `SwingTimerOffHandFrame`, `SwingTimerRangedFrame` | Replace (the combat timeline; Blizzard's off through its `showSwingTimer` CVar, the player's value restored when the timeline is off) | timeline |
| UnitFrame: player, target, focus, party, raid, boss, arena, pet | Replace | overhaul (units) |
| AuraFrame: `BuffFrame`, `DebuffFrame` | Replace | overhaul (auras) |
| MicroMenu: `MicroMenu` | Replace (wai bar) | overhaul (bars) |
| Bags: `BagsBar` | Replace (wai bar); bag windows: wai's own bags | overhaul (bars); bags |
| VehicleLeaveButton | Move (wai holder) | overhaul (bars) |
| StatusTrackingBar: XP / reputation | Hide; the ring's XP arc and info bars instead | overhaul (bars), info |
| Minimap: `MinimapCluster` | Replace (round minimap); size, mask and ring fit: overhaul; mail, tracking, queue, calendar, instance, addon menu: seats on the rim (maps) | maps |
| ChatFrame | Replace (restyled frames on a mover) | chat |
| HudTooltip: `GameTooltipDefaultContainer` | Replace (wai tooltip anchor and look) | tooltip |
| LootFrame | Hide: no loot window. Loot shows in the feed; what auto loot leaves waits in the loot prompt | misc |
| ObjectiveTracker: `ObjectiveTrackerFrame` (`QuestWatchFrame`, `WatchFrame`) | Replace (wai quest tracker) | quests |
| TimerBars: `MirrorTimerContainer`, `MirrorTimer1-3` | Replace (wai breath and fatigue bars) | misc |
| DurabilityFrame | Replace (wai armour card: most worn piece, a bar, what needs repair; shows at `misc.armourAt`) | misc |
| VehicleSeatIndicator | Move | misc |
| ExtraAbilities: `ExtraAbilityContainer` (`ExtraActionBarFrame`, `ZoneAbilityFrame`) | Kept where Blizzard puts it: its bottom container lays it out from secure code, so pinning it would write into frames that code reads (taint); Forever's content barely uses it | none |
| EncounterBar: `EncounterBar`, `PlayerPowerBarAlt` | Kept, same reason | none |
| TalkingHeadFrame | Hide: stops listening (option: keep it, on a mover) | misc |
| DamageMeter | Replace (wai's meter; Blizzard's off through its `damageMeterEnabled` CVar, the player's value restored when wai's is off) | meter |
| ArchaeologyBar, CooldownViewer, PersonalResourceDisplay, EncounterEvents | Not on Forever's HUD; left to Blizzard if they appear | none |

Always-on frames outside Edit Mode:

| Frame | wai | Owner |
|---|---|---|
| Nameplates (`NamePlate*.UnitFrame`) | Replace (wai plates; name-only for friendly players and NPCs) | plates |
| Floating unit names (the world's own name text; `UnitName*` CVars) | Hide: yours, pets' and the forced one over your target (`UnitNameFocused`; options), and friendly players' and NPCs' wherever wai's name-only plates show them (friendly plates are switched on for that); the player's values come back with `cvars.manage` off or the UI off | plates |
| `UIErrorsFrame` | Replace look, mover, quiet in combat | misc |
| `AlertFrame` (loot, level and achievement toasts), `BNToastFrame` | Move (`Alerts` and `Toasts` movers) | misc |
| `UIWidgetTopCenterContainerFrame`, `UIWidgetBelowMinimapContainerFrame` | Move | misc |
| `TicketStatusFrame` | Move | misc |
| `GroupLootContainer`, `GroupLootFrame1-4` | Replace (wai roll cards with icon buttons) | misc |
| Raid tools (ready check, markers) | Replace (wai raid utility) | misc |
| AFK screen | Replace | misc |
| `ZoneTextFrame`, `RaidWarningFrame`, `RaidBossEmoteFrame`, `EventToastManagerFrame` | Kept: Friz text on the world, no chrome | none |
| `TotemFrame`, combo points | Replace | overhaul (units) |
| `CharacterFrame` (Character tab) | Replace look: the armory covers the screen, Blizzard's sheet stays open underneath at alpha 0 | armory |
| Windows (character pages, spellbook, quest log, merchant, game menu, settings, popups...) | Restyle | skins |

## Character armory (hud/armory/)

wai's character screen: the player as a 3D model centre stage on a dark, lit, floating stage (three
fifths of the screen's height, in wai's window chrome; on the `Armory` mover, dragged by its header), gear down both sides, weapons at the feet, stats
floating in the margins. `armory.lua` is the module and shared motion (keyed tweens,
`A.place`/`A.drift`), `scene.lua` the model and camera, `slots.lua` the gear cards and focus card,
`stats.lua` the stat panels, the pet card and the Reputation, Skills and Honor pages (in that file
so they arrived on a /reload), `shell.lua` the stage and wiring.

- **It follows CharacterFrame, never replaces it.** Every way in and out stays Blizzard's (C, the
  micro menu, `ToggleCharacter`, Esc, `wai dev open character`); CharacterFrame's OnShow/OnHide
  decide at once, its pages' a frame later (Blizzard hides the old page before showing the new).
  CharacterFrame stays open at alpha 0 under the armory (HIGH). Reputation, Skills, Honor are the
  armory's own pages, the character stepping to the left third (the `aside` view). Its tabs never
  touch Blizzard's sheet: switching the sheet's page from addon code (`ToggleCharacter`,
  `ShowSubFrame`) leaves `activeSubframe` tainted, and the next C runs the sheet's OnShow tainted,
  which compares the player frame's secret health (TextStatusBar). When Blizzard switches page
  itself (the reputation key), the armory follows with its own page. A page only Blizzard has (currency, statistics) brings CharacterFrame back at alpha 1,
  raised to DIALOG under the header (re-placed after `UpdateUIPanelPositions`). Only alpha, strata
  and points are touched on Blizzard's frames, never their Lua state.
- **Closing** is always Blizzard's, untainted: Esc, C, or the ×, which is a SecureActionButton
  (`WaiArmoryClose`, a child of CharacterFrame so it hides with it, ignoring its alpha, placed
  against the screen over the header) that clicks `CharacterFrameCloseButton`. Closing the sheet
  from addon code runs its OnHide tainted, which compares the player frame's secret health. So
  nothing closes it on its own: another UI panel opening (`ShowUIPanel` post-hook) is lifted to
  DIALOG over the armory, like the bags, the gear window, the world map and the dressing room, and
  every lifted frame gets its strata back on close. The secure child makes CharacterFrame
  protected: its strata and position (page mode) wait for combat to end; its alpha doesn't.
- **Cards** are wai's own buttons: hover `SetInventoryItem`, shift/ctrl through
  `HandleModifiedItemClick`, alt asks wai, drag picks up and dropping (or clicking with an item on
  the cursor) calls `PickupInventoryItem` on that slot, exactly what the paper doll does on the
  player's click. Right-click opens the gear window on the slot. Using an item (trinkets) isn't
  possible from a non-secure button: that stays on the action bars.
- **Camera** (`ModelScene` + one actor, no Blizzard camera mixin): `SetModelByUnit`, the actor's
  `GetActiveBoundingBox` gives its height, and each view (`S.VIEWS`) is a height on the model, how
  much of the model fills the stage, a turn, a pitch and a sideways shift; the camera sits on +X
  looking down -X and every value eases each frame. The scene's field of view is horizontal
  (measured in game): distances are scaled by the stage's aspect. Pieces with `spin` turn slowly once there.
  Weapons: `SetSheathed(false)` + the ready animation for the item (`S.stanceFor`); a ranged weapon
  is tried on in the main hand (`TryOn(link, "MAINHANDSLOT")`, hands cleared) so the character
  holds the bow or gun, and `Dress()` puts the worn gear back. Without `ModelScene` a `PlayerModel`
  only turns and zooms to the face. The camera's facing and FOV conventions were set from
  Blizzard's OrbitCameraMixin and confirmed in game (nightly.68: the model faces the camera).
- **The pet** stands beside you in the same scene (a second actor, loaded by its creature display,
  `SetModelByUnitCreatureDisplayID`, falling back to `SetModelByUnit`); the Pet tab only moves the
  camera to it (the camera's framing box is eased between subjects) and floats its card and stats in.
  Models are set again 0.6s and 2.5s after loading: one that arrives before its textures stream in
  otherwise stays white.
- **Best in slot**: pieces where what you wear is the gear advisor's best for your level
  (`ns.gear.overview`, worked out on opening and when scores change) get a gold icon edge and glow,
  and a line on their tooltip.
- Stats use the same calls as Forever's stats pane (`UnitStat`, `UnitArmor`, `GetCritChance`...),
  each through `A.call` and secret-checked; a hidden value shows "–". Hunters get Ranged, casters
  Spells, hybrids Melee and Spells. The pet tab (only with `HasPetUI`) shows the pet model, its card
  (happiness, loyalty, experience) and its stats.
- Pages: Reputation from `C_Reputation` (crest ring in the standing colour, eight-mark tier track,
  click to watch, a group's title folds it; no crests, Forever has no faction art), Skills from
  `C_SkillInfo` (professions and secondary skills as tiles with their icon, rank title by cap and a
  specialisation from the skill's child line; weapon skills as a three-column grid; armour and
  languages as one line each; class skills and child lines hidden as Forever's page does), Honor from `C_MajorFactions` faction 2800 (Forever's season
  rank, its `UI-Character-Info-Honor-Icon-<n>` badge beside the rank and progress, two cards side by
  side under it) plus `GetPVPLifetimeStats`/`GetPVPSessionStats`. Resistances use Forever's
  `UI-Character-Info-Resistance-<School>` atlases (spell icons where missing).
- The renderer can't draw 3D: `--armory` puts a slate stand-in figure where the camera frames the
  model; `--tab rep|skills|honor|pet` opens a tab.

## Loot (hud/misc/feed.lua, loot.lua, rolls.lua)

No loot window. Blizzard's `LootFrame` is killed and loot shows in the **feed**: one line per item
("+ [icon] Name ×N", money as coins, quest items marked, the gear mark on upgrades) that slides in,
stacks over older lines, then floats up and fades; the same item while its line is up adds to it.
Its only source is the client's loot messages (`CHAT_MSG_LOOT` / `MONEY` / `CURRENCY`) matched
against the global format strings for the player's own loot (`LOOT_ITEM_SELF*`, `LOOT_ITEM_PUSHED_SELF*`,
`YOU_LOOT_MONEY`, `LOOT_MONEY_SPLIT`, `CURRENCY_GAINED*`; `M.parse` handles positional `%2$s`).
Secret messages are skipped. Forever's roll strings (the retail engine's) start with a loot history
link, `|HlootHistory:%d|h[Loot]|h: %s won: %s`; `M.parse` drops that prefix from format and message
alike, so the captures are only who, the roll and the item. The feed is the player's own loot: their
win marks the item when it lands ("Won · Greed 64"), and an item they rolled on (their
`LOOT_ROLL_*_SELF` pick or a click on a roll card, not a pass) that someone else wins shows "Lost to
Name · Need 87". Everyone else's results are opt-in (`misc.feedRolls`, "Group roll results", off).
Nothing is sent anywhere.

- Taking loot is the client's and the player's. wai never calls `LootSlot` on its own: the game's
  Auto Loot (`autoLootDefault`) empties corpses, and the misc page's banner is the only thing that
  flips it, on the player's click. After `LOOT_OPENED` with auto loot, what's still there 0.4s later
  (bags full, bind-on-pickup, loot not yours yet), or everything without auto loot, waits in the
  **prompt** at the feed's foot (the lines rise above it): one icon per slot, a click loots that slot,
  Esc or x calls `CloseLoot`. BoP confirmation stays Blizzard's popup.
- Master loot: Blizzard's master looter list hangs off `LootFrame`, which is gone; untested on Forever.
- **Roll cards**: Need / Greed / Disenchant (only when `canDisenchant`) / Pass as round buttons with
  generated glyphs (`hud/misc/media`, `tools/loot_media.lua`), tooltips with the client's ineligible
  reason. A click calls `RollOnLoot` once; the card shows the pick and fades. Bind-on-pickup cards
  stay clickable until the client's own "You have selected ..." line, so a cancelled popup can roll again.

## Art (tools/hud_art.lua)

The HUD's own textures are generated, never drawn by hand: `luajit tools/hud_art.lua` writes
`media/vital.tga` (bar fill), `media/frame.tga` (round frame), `media/orb.tga` and `media/gloss.tga`
(the health orb), `media/square.tga` (portrait frame), `media/wing.tga` (the elite wing) and
`hud/maps/media/rim.tga` (minimap rim). They're white with the shading in brightness and alpha, so the game tints them. New
or regenerated textures need a full client restart. The roll buttons' glyphs come from
`luajit tools/loot_media.lua` (`hud/misc/media/need|greed|disenchant|pass.tga`); the micro menu's and the
minimap seats' glyphs from `luajit tools/bars_media.lua` (`hud/bars/media/`, `hud/maps/media/`).

## Layout renderer (test/render.lua)

Eyes for when the game isn't open. `luajit test/render.lua . [--size 1920x1080] [--scale 0.71]
[--hover] [--tooltip unit|npc|item] [--loot] [--armory [--slot Chest] [--tab rep]]` boots the UI against the stub (`test/boot.lua`, shared with the test runner) with a
realistic scene (a level 34 hunter with a pet and a target, buffs, a debuff, every bar bound and
filled), resolves every frame's anchor chain into screen rects (`test/geometry.lua`: points,
`SetAllPoints`, sizes, effective scale, status bar fills, strata and levels) and draws it over a dark
world: wai's TGAs with their tint and texcoords, solid and gradient textures, text in Friz (Optima
stands in) and Geist. It writes `.render/hud.svg` and, on macOS (QuickLook + ffmpeg),
`.render/hud.png` plus `.render/hud-cluster.png`, a close-up of the bottom centre. Spell icons and
portraits are coloured stand-in tiles. `--hover` shows hover-revealed bars; `--tooltip unit|npc|item` lays a tooltip out mid-screen; `--loot` shows the loot feed, prompt and roll cards; `RENDER_DEBUG=<frame name
or texture substring>` lists what's drawn there.

`--check` (run by `task ci` at 1920x1080 / 0.71, 2560x1440 / 0.64 and 1366x768 / 1) fails when a part of the
HUD's own (bars, unit frames, auras, minimap, menus) is off screen or overlaps another part, or any two
visible texts overlap. Parts meant to share space are listed in `SHARE`. Text widths are estimated a
little wide, so the check errs towards flagging.

## Verifying in game

The stub can't show layout. When the player has WoW open with dev mode on (`/wai` → Developer), check
a change for real: `wai dev reload --shot --region bottom` reloads, waits for the UI and writes a
PNG to Read; `wai dev open character --shot` shows a skinned Blizzard window; `wai dev errors` lists
wai's Lua errors and blocked actions since the client started. New files need the player to restart
the client. Never launch WoW or send it input. Details in AGENTS.md → Verifying in game.

## World map (hud/worldmap/)

A window of wai's own, not a restyled `WorldMapFrame`. Forever's gamepad interface reads the Mainline
map's tables and pins from secure code as it opens and closes, so anything an addon writes into it
taints that code and blocks actions. The module never touches `WorldMapFrame`: the map key
(`TOGGLEWORLDMAP`, `TOGGLEWORLDMAPSIZE`) and the quest log key (`TOGGLEQUESTLOG`) are pointed at
`WaiWorldMapToggle` / `WaiQuestLogToggle` with `SetOverrideBindingClick` (out of combat, the player's
own bindings untouched), and the micro menu's quest log button clicks `WaiQuestLogToggle` (the module
initialises before the bars for that). Quest links in chat still open Blizzard's quest log.

One stitched map of the whole world, inspired by OpenMap (studied, not copied):

- `stitch.lua` builds a world per root map (Azeroth, 947; an instance off the world is its own root)
  on one canvas, the root's art at `K` = 8 canvas units a pixel. Every zone is placed through
  `C_Map.GetMapRectOnMap(zone, root)` (composed through its parents when that fails). Layers: the
  root's art (fading over a sea colour past 2x, so its lettering doesn't show through); under every
  zone's land, each zone's base art through `media/feather.tga` (its torn frame fades out, its ridges
  and coast fill the gaps); each zone's explored-area pieces (its land, soft-edged, so zones meet
  without frames; where a piece runs into its map's border, the last 40 pixels fade by vertex alpha); cities (zone maps without pieces) through
  `media/oval.tga` once they're big enough to read. Layers fade by magnification (screen px per art
  px), never by map. A zone's frame is built and its files loaded the first time it's in view at a
  zoom that shows it; out of view it's hidden and lets go of its anchor, so pans don't lay it out.
- `data.lua` is generated (`tools/worldmap_data.lua`, from the game's tables and the continents' WDTs on
  wago.tools): every zone's pieces, because the client only lists the explored ones, and every terrain
  tile's minimap texture (`M.MINIMAP`). The client's list is still the
  source of truth for what's explored (and adds pieces the table doesn't know). Unexplored pieces are
  dimmed, shown or hidden (`fog`); `MAP_EXPLORATION_UPDATED` repaints.
- Street level: from where a zone fills the window, the minimap tiles in view (512 px each) fade in
  over the map until they're the main view (90%: the painted town names still show through), placed
  through each continent's corners in world yards (`C_Map.GetWorldPosFromMapPos`), loaded by file ID
  from a pool of 160. Unexplored pieces are drawn again over them in black (their shade), so the fog
  still reads. The zoom goes on till a minimap pixel is about 3 screen pixels.
- `view.lua` is pure maths (tested directly): the viewport, the canvas, a zoom (1 = the world covers
  the window: no bars at the sides) and the canvas point at the centre. Zoom eases in log space; a wheel zoom keeps the point
  under the cursor every frame; the centre is clamped so the map's edge never comes inside.
- `pins.lua` places pins on an unscaled layer from canvas points (`M.toCanvas(mapID, x, y)`), so they
  keep their size. Quests are read from every zone (`M.questSpots`), flights from each continent.
  Facing, positions, names and classes can be secret: guard each.
- `questlog.lua` is the floating quest log, reading `hud/quests` (`read`, `objectives`); a click
  glides to the quest and pulses over it (`M.focusQuest`).
- `window.lua`: the map is the window (`width` x `height`, never past the screen). Its top edge moves
  it through its mover (like the armory), its bottom-right grip sizes it. Plain text and glyph
  controls, no pills or chips, shown only while the cursor is on the map.
- The public API is `ns.worldmap` (`toggle`, `quests`, `open(mapID, x, y)`, `openZone(zone, x, y)`,
  `quest(q)`), used by chat links, `[[map:...]]`, the info strip and the quest card.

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
  marks there. Bags, the loot feed and prompt and roll cards do; `surfaces.lua` covers tooltips, the paper doll,
  quest rewards (best pick: biggest upgrade, else best sell price) and the merchant.
- `ns.gear.onChange(fn)` re-draws after gear, level, talents, options or item data change.
- Marks only inform: nothing equips, buys, picks a reward or rolls.
- Scoring approach inspired by Forever Leveling BiS (Thunder); `weights.lua` is that addon's MIT-licensed
  v0.12.0-beta stat model, reshaped, with its licence. Don't copy anything from its later releases
  (All Rights Reserved).

### The gear window

wai's own best-in-slot browser (`WaiGear`): `/wai gear`, the "Toggle the gear window" key, the micro
menu's shield, the General page's Gear window button and the helm button on the character sheet. It's
part of the gear part, so it needs the wai UI on.

- **Catalogue** (`items.lua`, generated; `catalog.lua`): Forever's gear from Forever Leveling BiS's Forever
  data (credited in README), converted by `luajit tools/gear_flbis.lua <unpacked ForeverLevelingBiS folder>`:
  one string per item (name, inventory type, the level it's in reach from, item level, quality, type,
  faction, stats in score.lua's keys, sources, class mask, random suffix), zones (type, level range),
  quests (level, giver and where), and dungeons in levelling order with bosses, their levels and drop
  chances. Everything the catalogue has is scored from its stats, worn gear included, and so are
  marks and tooltips (`G.stats`): the client's `GetItemStats` leaves out base armour, so mixing the two
  made candidates look several times better. Random-suffix items are read from the client (it knows
  the suffix rolled); as candidates they carry no base stats, so they rank low. Gains over three times
  what's worn read as "×4.0", not "+300%".
- **A plan** (`G.context`): class, spec (`gear.specs`), level (the header's stepper; the window's own),
  look-ahead (`gear.ahead`, gear wearable that many levels on, blue), weapon setup (`gear.weapons`:
  from what's worn, else the spec's usual), faction, sources (`gear.sources.*`).
- **Tabs** (`views.lua`): Best in slot (your slots with how close each is to the best and the gain the
  best brings; a slot's candidates grouped by source, top `gear.top` each, or one list), Dungeons (loot
  by boss and the quests filed under it; Show on map), Quests (zones; "For you now": the best rewards
  in reach; a quest header sets wai's waypoint on its giver, from the catalogue or Questie, else shows its zone),
  Crafting (by profession, yours first), Wishlist.
- **Rows**: hover for the item, shift links, ctrl tries on, alt asks wai, the star wishlists,
  right-click hides (the Hidden switch shows them again). Owned: worn, in bags, in the bank as last seen.
- **Wishlist** (`WaiCharDB.gear`): per character; a tooltip line, an on-screen card (`tracker.lua`,
  `GearWishlist` mover, `gear.tracker`), and a note and sound when one reaches your bags (it leaves).
- The agent's `gear` query reads the same catalogue (best per slot, a slot's top five).
- Not built (FLBiS has them): plans for other classes and races, custom weight profiles and their
  editor, hit-cap and set-bonus maths, item proc values, several wishlists, hiding whole bosses or
  vendors. Left out on purpose: equipping the best gear and auction house searches (wai never acts
  for the player), skins and music.

## The agent

wai reads the UI with the `layout` game query (`E.describe`, with a part name for its options) and
changes it with `[[layout:path=value; ...]]` in a reply (`E.applyLayout`). Option labels and hints
are what it reads, so write them for a player.

## Design: the bottom-centre cluster

After Guild Wars 2: one compact cluster at the bottom centre, built on one grid (`E.cluster` in
style.lua; every default position there derives from it, so parts line up and can't collide):

- **Grid.** Buttons 32, gaps 4; a bar is a 6x2 block (212 x 68), blocks 8 apart so each reads as
  its own bar. Bars 3/4 from 14 up, bars 1/2 at 90; the orb (140) centred between the stacks; the
  mana bar across the top at 166; buffs and debuffs from its ends at 186; the pet's wing (portrait
  over a 2x5 bar) and stances outside the blocks.
- **The health orb** is the centrepiece and your secure unit button: a glass sphere (`media/orb.tga`
  liquid in crimson, filling bottom-up as a vertical status bar, `media/gloss.tga` over it) in wai's
  bevelled round frame (`media/frame.tga`), your health and percent in its middle.
- **Mana** is a 12-tall `E.vital` bar across the whole cluster, over both bar stacks and the orb,
  like GW2's endurance bar: numbers on the left, percent on the right.
- **Bars.** Each 12-button bar is a whole 6x2 block either side of the orb, laid out by the keys bound
  to its buttons (1-9, 0, -, = across then down; `bars.order`), because players' keys often point at
  other slots (bound by position under Blizzard's bottom-up Edit Mode grid): bar 1 left over bar 3,
  bar 2 (Shift) right over bar 4. Bars 5 and 6 are hover-only columns on the right edge; the micro
  menu and bag bar are hover-only top right. Key labels are Geist Medium, ASCII only (`S1`, `C=`,
  `CWU`; a label too wide shrinks to fit).
- **Your pet** is the cluster's left wing, outside the mana bar's left end: its animated portrait
  (`PlayerModel`, `M.model`, the 2D portrait under it when no model loads) in wai's bevelled square
  frame (`media/square.tga`) tinted by its mood (green, yellow, red), name and level over it, health
  and focus under it, and its action bar standing under that in two columns of five (an ability on
  autocast breathes with a gold glow; the active command has a gold line). Stances mirror it on the
  right. There's no portrait of you: the orb is you; in combat its frame warms to red.
- **Buffs and debuffs** sit on the mana bar: buffs from its left end growing right, debuffs from its
  right end growing left, ten a row, wrapping upwards. Room above them is left for the player cast
  bar (owned by the combat timeline).
- **Short screens** (768 UI units tall: 1366x768, or any screen at UI scale 1; `E.compact`, from the
  physical height and the UI scale CVars) get a smaller cluster (28px buttons, a 120px orb) so it
  clears the chat, buffs and debuffs nine a row, bars 5 and 6 as two columns of six, the quest
  tracker up under the micro menu and shorter, and the loot feed, vehicle seats and side objectives
  left of the minimap's column. Boss frames go top right, under the target of target.
- **The minimap** sits in the bottom-right corner with room round it: map art in a round mask whose
  edge sits in the dark channel of wai's rim (`hud/maps/media/rim.tga`: a bevelled gold ring with
  diamond marks at the compass points), a soft shadow, an inner shade; the zone and clock as a line
  over it. The client's own frame round the map is removed. No wai button. wai's chat window docks
  above it. The bottom-left corner belongs to the game chat.
- **Nothing sits inside the map.** Blizzard's indicators become seats on the rim (`hud/maps/seats.lua`):
  small gold medallions on the rim's band between the compass diamonds, each with a glyph from
  `tools/bars_media.lua`. The queue eye (breathes while queued, quickly once the group is ready; its
  tooltip lists each queue's wait, roles still needed and the player's role; click opens the group
  finder, right-click is Blizzard's queue menu), battlegrounds, mail, tracking (an option), calendar
  invites, the instance's size (red on heroic) and the addon menu (`buttons.lua`: the compartment's
  entries and other addons' minimap buttons as rows). Each Blizzard indicator stays alive, invisible
  under its seat, so its menus open from the rim and its showing drives the seat's.
- **Experience** is a thin line under the bars; pointing at it shows its numbers in a small pill that
  follows the pointer above the line.
- **No pills.** Status is art or plain words, never a rounded chip.
- **Target** (top centre): an animated portrait with a level badge in the difficulty colour, a
  player's faction crest (the game's PvP crest) set into the frame's corner, elites and bosses with a
  gold wing (`media/wing.tga`) wrapped round the portrait and rares a silver one, the name in its class
  or reaction colour, a muted line ("Level 35 · Night
  Elf Hunter · targeting you", the last in red), a 22-tall vital bar with the numbers inside and a slim
  power bar. Its target is a small frame to the right: "TARGETING", a portrait, the name and a bar.
- **Colour.** Gold only for names, frames, rims and "on" states. Crimson for your health, the power
  colour for mana, health green for your pet. Everything else is slate and muted text.

## Design: the chat

The game chat owns the bottom-left corner, flush (6 from the edges). Its holder (the "Chat"
mover) is its whole footprint: a 20 tab row, the messages, and a 22 typing row kept free under them
(or between the tabs and the messages), so the box never covers a line and nothing else may sit
there. No box: the text floats on the world with a shadow. Hovering or typing brings up, over 0.2s,
a soft black radial glow centred off the screen corner (`worldmap/media/glow.tga`), the tabs (Friz 11,
muted, the active one gold with a 1px `goldSoft` underline; unread pulses gold) and a drawn copy
glyph (two offset hairline sheets) at the row's right end. The typing line has a recessed field with
a `goldSoft` foot only while focused; Blizzard's channel header ("Party:", in the channel colour)
is pulled from its 15 indent to the messages' edge after each `ChatEdit_UpdateHeader`.
Messages fade after `fadeTime`; the whole chat fades out when idle and returns on a message, hover
or Enter. There is no left info panel.

Chat bubbles (`chat/bubbles.lua`) are Blizzard's own, reskinned where the client allows it: outside
instances the art goes and a compact rounded panel (`bg` at 86%, a `line` hairline, radius 6) hugs the
text 8/5 in, the speaker's name in Friz 10 over it in their class colour (else the chat type's),
matched by message text from the CHAT_MSG events (never secret text; kept in memory 30s), off-white
Geist text, the minimap's small triangle as the tail, and a 0.15s fade in. Inside instances bubbles are
forbidden frames (FOREVER-API.md): they keep Blizzard's box and only take the font; "Bubbles in
dungeons: Hide" turns the CVars off there and puts the player's values back on the way out.

## Concept (default layout)

The concept was the starting point, not a spec: new parts are designed to be the best they can be in
wai's language (DESIGN.md) rather than to match it.

![wai UI concept](assets/hud-concept.jpg)

Reference screen 1365x768 UI units (bottom-centre cluster):
- (Superseded by "Design" above: no ring, no wai button.) Round minimap at bottom centre inside a
  health/power ring.
- (Superseded by "Design" above: bars are now one whole bar per side.) Action bars as two 6x2
  blocks either side of the ring. Keybinds top-right of each button.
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
