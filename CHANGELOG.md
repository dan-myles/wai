# Changelog

## 0.9.4-nightly.89 (2026-12-03)

A `/reload` is enough: no new files.

- Street level is the map now when you zoom right in: the game's minimap of the ground fades in from
  where a zone fills the window until it's the main view, with the painted map's town names faintly
  showing through. You can zoom in further than before, till the ground is crisp.
- Places you haven't explored stay shaded at street level too.

## 0.9.4-nightly.88 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory's pet is posed: three-quarters towards you with its head turned to your
  character, standing on your left with a gap, further back, clear of your gear (it showed its back).

## 0.9.4-nightly.87 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory's pet stands a little further back and faces the camera more, so a big cat's
  tail no longer crosses your gear on the left.

## 0.9.4-nightly.86 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory's pet stands on your left, further back, and stays with you in the left pane
  beside the Reputation, Skills and Honor pages (you and your pet centred there).
- The tabs' gold underline sits centred under each label, and a dimmer one shows on hover.

## 0.9.4-nightly.85 (2026-12-03)

A `/reload` is enough: no new files.

- For coding agents: `wai dev open waimap` shows wai's map on Elwynn Forest and `waimapdeep` zooms it
  to street level over Goldshire, wherever the player is, so map work can be checked in game.

## 0.9.4-nightly.84 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory's pet stands further back, behind you and to your right, clear of your gear
  (a big cat stood over the right column), and steps out of sight beside the Reputation, Skills and
  Honor pages.

## 0.9.4-nightly.83 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory, another design pass:
  - A square frame with a fine gold edge and gold corner brackets (the rounded corners looked broken).
  - Your pet stands beside you. The Pet tab now just moves the camera over to it, with its card and
    stats floating in, instead of a separate page.
  - Models are set again a moment after they load, so one that arrived before its textures no
    longer stays white.
  - Gear you wear that's the best you can get at your level glows gold, with a line on its tooltip.
  - Resistances show their icons.
  - Skills: your professions and secondary skills as tiles with their icon, rank (Apprentice to
    Artisan), progress to the rank's cap and specialisation; weapon skills in a compact grid; armour
    and languages on one line each.
  - Honor fits the window: the rank's badge beside your rank and progress, the season and kills
    side by side under it.
  - Reputation without the lettered circles.
  - No Gear tab (it opened another window).
- Fixed: after switching the armory's tabs, the next time you opened your character sheet the game
  logged a Lua error (TextStatusBar, "tainted by wai"). The armory's tabs no longer touch the game's
  own sheet.

## 0.9.4-nightly.82 (2026-12-03)

A `/reload` is enough: no new files.

- The world map opens at a comfortable size instead of filling the screen. Drag its bottom-right
  corner to size it and its top edge to move it; it remembers both.
- No more black bars at the sides: the map always fills its window.
- Street-level detail: zoom right in and the game's own minimap of the ground (buildings, roads,
  terrain) blends into the map, like the minimap does. Layers → Street detail turns it off.
- The quest log on the map is restyled like the gear window: zones as headings you can fold, each
  quest's level in its difficulty colour, a gold "?" when it's ready to turn in, and every objective
  with its count and a thin progress line.
- Zone names no longer pile on top of each other: where two would overlap, the bigger zone's (or
  yours) shows. Unexplored land is dimmed less, so the map reads less muddy.

## 0.9.4-nightly.81 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory's Skills page lists each profession once (it showed every profession and
  secondary skill twice).

## 0.9.4-nightly.80 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory's × closes the window the same way the game's own close button does, so
  closing it never leaves a Lua error behind in dungeons.
- Opening another window (the spell book, a vendor, the dressing room) puts it on top of the armory
  instead of closing it, and the armory no longer closes by itself when a fight starts.

## 0.9.4-nightly.79 (2026-12-03)

A `/reload` is enough: no new files.

- Fixed the part switches in `/wai` → Interface: a part you switched off (the world map, the
  minimap, bars...) could never be switched back on; every click stored "off". They now flip both
  ways and take effect after `/reload`, as the message says. The agent's layout commands that turn
  parts on had the same bug and are fixed too.

## 0.9.4-nightly.78 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory is a proper window now: compact (three fifths of the screen's height), in
  wai's window frame with a fine gold edge and a soft inner shadow, instead of fading into the world.
- No line under the tabs cutting across your character, and no floor line behind the weapons.
- Tighter all round: a smaller header, gear closer to your character, stats closer in.
- It opens further out, so your whole character, polearm on the back included, sits inside the
  window with room to spare.
- Reputation keeps each group of factions together when it splits them into two columns.

## 0.9.4-nightly.77 (2026-12-03)

`/reload` is enough.

- No more giant floating name over your target: targeting your pet put a huge "Ghostty <Owner's
  Pet>" on screen, and corpses got the same. wai now turns off the game's forced target name
  (your target frame already names it). Nameplates > Floating names > Your target's name brings it
  back.

## 0.9.4-nightly.76 (2026-12-03)

A `/reload` is enough: no new files.

- The loot feed no longer shows other people's loot roll wins (they came out as a red "?" with the
  winner's name and a stray number). It's your loot only: your wins mark the item you receive, and
  an item you rolled on and lost shows "Lost to Name · Need 87". Everyone's results are an option
  (Loot & misc → Loot feed → Group roll results), off by default.
- Roll messages are now read correctly on Forever (they start with a loot history link), which also
  lets bind-on-pickup roll cards close once your roll is confirmed.

## 0.9.4-nightly.75 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory frames your whole character with room to spare, clear of the weapons row
  (what you carry on your back no longer pushes your feet down), on the Character tab and beside
  the Reputation, Skills and Honor pages.
- For developers: `wai dev open skills` opens Forever's Skills page again, and `wai dev open honor`
  opens the Honor page.

## 0.9.4-nightly.74 (2026-12-03)

A `/reload` is enough: no new files.

- The character armory now floats: a large stage above your action bars whose dark edges fade into
  the world instead of a black screen. Drag it by its header (or place it in edit mode).
- It opens on your whole character, head to feet.
- Reputation, Skills and Honor are the armory's own pages now, with your character standing to one
  side. Reputation: each faction with a crest in its standing's colour and a track of the eight
  standings filled to where you are; click one to watch it, click a group's title to fold it.
  Skills: a card per group with a bar per skill. Honor: your season rank's badge, progress to the
  next rank and the season, with your kills.
- The pet tab shows your pet's portrait, what it eats and its free training points.
- The piece-of-gear card shows the gear window's gains as they are now (later gear in blue).

## 0.9.4-nightly.73 (2026-12-03)

`/reload` is enough.

- Nameplate names use all the room up to the health text, so your target's name no longer gets cut
  to "Scarlet…" when its health value shows.

## 0.9.4-nightly.72 (2026-12-03)

A `/reload` is enough: no new files.

- Right-click and dropdown menus (unit and party frames, the queue eye, the addon menu, every
  dropdown) get the wai look instead of a "Use of function 'CreateTexture' is disallowed" error:
  Blizzard locks open menus against new art, so the slate panel and its shadow now sit on a layer of
  wai's own just beneath the menu.

## 0.9.4-nightly.71 (2026-12-03)

A `/reload` is enough: no new files (if you skipped nightly.70, restart the client fully once).

- The wai UI fits short screens: at 1366x768, or any screen at UI scale 1, the bottom cluster is a
  little smaller so it clears the chat, and the right side stacks cleanly: bars 5 and 6 fold into
  two columns of six, the quest tracker starts higher and ends over the damage meter, and the loot
  feed, vehicle seats and side objectives sit left of the minimap. Boss frames sit top right.
- The experience line is as wide as the action bars.

## 0.9.4-nightly.70 (2026-12-03)

**Restart the game client fully**: this adds new glyph art and a new file for the minimap. After that,
`/reload` is enough.

- Nothing clutters the inside of the minimap any more. The dungeon finder's eye, mail, tracking,
  calendar invitations, the instance's size and the addon menu are small gold medallions seated on
  the rim, between the compass marks, and only show when they matter.
- The queue eye breathes while you're queued and quickens once your group is ready. Its tooltip
  shows each queue's wait and estimate, the roles still needed and the role you queued as. Click it
  for the group finder; right-click for Blizzard's queue options.
- The addon menu lists every addon in one place: Blizzard's addon compartment entries and other
  addons' minimap buttons, as rows with their icon and name.
- Inside a dungeon or raid, a medallion shows its size (red on heroic).

## 0.9.4-nightly.69 (2026-12-03)

A `/reload` is enough: no new files.

- Gear scores count "+Attack Power" for ranged attacks too, as the game does: hunters' attack power
  gear was scored as if it did almost nothing.

## 0.9.4-nightly.68 (2026-12-03)

**Restart the game client fully**: the armory is new files. After that, `/reload` is enough.

- The character sheet is now wai's **character armory**: your character stands in the middle of a
  dark, lit stage as a big 3D model, your gear runs down both sides (icon, name in its quality
  colour, item level, enchant) with the weapons at its feet, and your stats float in the margins
  (attributes, defence, ranged/melee/spells for your class, resistances). C, the micro menu and Esc
  work as before.
- Click a piece of gear and the camera glides to it on your character and turns it slowly: the
  head, the shoulders, the boots. Click a weapon and your character draws it; a bow or gun is held.
  Click anywhere on the stage (or the piece again) to see the whole character. Drag to turn, scroll
  to zoom.
- The piece you pick gets a card with what the gear advisor would put there now and next, and a way
  into the gear window; right-click any piece to jump there. Hover shows the item, shift links,
  ctrl tries on, alt asks wai, and dragging an item from your bags onto a piece equips it.
- Tabs for Reputation, Skills and Honor show the game's own pages under the armory's header; Gear
  opens the gear window; hunters and warlocks get a Pet tab with their pet's model, mood and stats.
- Options under /wai → Interface → Character armory: floating stats, turning the picked piece,
  motion, the light's colour, closing when a fight starts.

## 0.9.4-nightly.67 (2026-12-03)

A `/reload` is enough: no new files.

- The world map's seams, smoothed: zone art that the game cut off at its map's border (Redridge,
  Burning Steppes, Alterac and a few more) now fades out there instead of ending in a hard straight
  edge, and each zone's surroundings blend wider into its neighbours'.
- Zoomed in, the world's coarse art fades away over the sea, so its big "Eastern Kingdoms" lettering
  no longer shows blurred between the zones.
- Explored land is a touch calmer in colour, so neighbouring zones' palettes jump less.
- If the map key still opens the game's map: wai's World map part may be off for that character.
  Turn it on in `/wai` → Interface, then `/reload`.

## 0.9.4-nightly.66 (2026-12-03)

A `/reload` is enough: no new files.

- Gear gains you can trust: what you wear is now scored from the same item data as everything it's
  compared with (the game's own stat list leaves out armour, which made every upgrade look several
  times bigger). Upgrade arrows, tooltips and the gear window agree.
- A gain more than three times what you wear reads "×4.0" instead of "+300%"; upgrades a few levels
  on show the same figure in blue instead of "Lv 42".

## 0.9.4-nightly.65 (2026-12-03)

**Restart the game client fully**: this adds the elite wing art and puts back the stitched world map
(nightly.62) that nightly.62's HUD commit had undone. After that, `/reload` is enough.

- No more pills on the target frame. A player target shows its faction's crest set into the corner
  of its portrait frame; elites and bosses get a gold wing wrapped round the portrait, rares a
  silver one, and the line under the name says "Elite", "Rare" or "Boss".
- Health numbers read cleanly: "435 / 4,329" all in one white, no dimmed maximum (the target, focus,
  boss frames and the mana bar).
- Fixed a "C stack overflow" from the 3D portraits: a model shown from its own load handler loaded
  again, forever. Portraits now only reload their model when the unit changes.

## 0.9.4-nightly.64 (2026-12-03)

A `/reload` is enough: no new files.

- For developers: `wai dev open` shows the gear window's Dungeons and Quests tabs too
  (`waigeardungeons`, `waigearquests`).

## 0.9.4-nightly.63 (2026-12-03)

A `/reload` is enough: no new files since nightly.49.

- The gear window has Forever's gear: Forever Leveling BiS's Forever item data (8,333 items, its
  zones, Forever's own dungeons with boss levels and drop chances, and where each quest starts), by
  Thunder, credited in the window and the README. Items carry the level they're in reach from, and
  class-only items only show for that class.
- It fits your screen: about 80% of its height, with a grip in the corner to make it bigger or
  smaller (remembered), and everything inside scales with it.
- No more pills: sources are the game's own art (the quest "!", a skull, a dragon, a map, an anvil,
  a coin, a PvP banner) with plain text, options are check boxes, pickers and cards are square, and
  the character sheet's way in is a helm button.
- Clicking a quest's header sets a waypoint on whoever gives it; dungeon loot shows each boss's level
  and each item's drop chance.
- Worn gear shows in its quality colour; slot names are no longer cut off.

## 0.9.4-nightly.62 (2026-12-03)

**Restart the game client fully**: the map has new files (its stitching, the zone table, the quest
log and two masks). Until then `/reload` loads half of it.

- The world map is one map now. Every zone sits in its place on a single world, so you scroll and zoom
  from both continents down to a zone's roads and towns without ever switching maps or fading between
  them. Zone names come and go as you zoom.
- Ultra detail where it counts: each zone's own art is drawn in place, its ridges, rivers and coast
  filling the land between zones; cities fade in with their street plan once you're close.
- Places you haven't explored are dimmed, like the game's fog. Layers (or `/wai`) can show them as
  they are, or leave them blank.
- A floating quest log on the map: your quests by zone with their objectives. Click one and the map
  glides to it and pulses over the spot. Click its title to fold it.
- The quest log key (L) and the quest log button now open wai's map with its quest log, instead of
  the game's "Map & Quest Log". The map key (M) still opens wai's map.
- The map is the window: nearly full screen, no frame. Its controls (continents, search, layers,
  zoom, back to you) show only while your pointer is on it, as plain text and icons.
- Click a zone to zoom onto it, double-click to zoom in, right-click to zoom out, Ctrl-click for a
  waypoint. The quest card's Map button opens wai's map on the quest.

## 0.9.4-nightly.61 (2026-12-03)

No restart needed: `/reload` is enough.

- Combat timeline: hunters always get their Auto Shot line. Weapon speeds the game hides in dungeons
  (or hasn't loaded yet at login) no longer drop it; the last known speed stands in, and any ranged
  shot brings its line back.

## 0.9.4-nightly.60 (2026-12-03)

A `/reload` is enough: no new files.

- Loot rolls and the loot row keep working if you `/reload` after updating to nightly.58 before
  restarting the game (the restart is still what turns on the loot feed and the roll button icons).

## 0.9.4-nightly.59 (2026-12-03)

`/reload` is enough.

- **Elite and rare marked with art, not a "+"**: a gold dragon before the level for elites, silver
  for rares, a skull in place of "??" for bosses. The level stays in its difficulty colour.
- **Health value on your target's plate**: "1.7K  39%" at the top right, the percent kept where it
  was. Nameplates > Text has a Target's health text option, and Health text sets it for every other
  plate: none, percent, value, or value and percent.
- **Your target stands out**: drawn over the plates around it, larger, glowing gold. Your focus gets
  a pale blue border. Pets, totems and guardians are smaller and have no level.
- **For PvP**: enemy players show their class icon. Cast bars name who the spell is aimed at, with
  "YOU" in red when it's you. The CC & defensives row from the last nightly rounds this out.
  docs/HUD.md has the research behind it.

## 0.9.4-nightly.58 (2026-12-03)

**Restart the game client fully**: this adds files (the loot feed and the roll buttons' icons).

- No more loot window. What you loot rises on screen right of your action bars: "+ icon Name ×3" in
  the item's quality colour, money as gold, silver and copper, quest items marked, and the gear
  arrow on upgrades. Each line slides in, stacks, then floats up and fades. Loot & misc → Loot feed:
  how long lines stay, how many, the smallest quality, money and roll results.
- Looting itself is the game's own Auto Loot setting; the Loot & misc page shows whether it's on with
  a button to switch it. Anything auto loot can't take (full bags, bind on pickup), or everything
  when it's off, waits in a small row of icons under the feed: click one to take it, Esc to close.
- Loot rolls redesigned: slim cards with the item, a draining time bar and round icon buttons (a die
  for Need, coins for Greed, a sparkle for Disenchant, an x for Pass) with tooltips. Who won, and with
  what roll, shows in the feed.

## 0.9.4-nightly.57 (2026-12-03)

No restart needed: `/reload` is enough.

- The damage meter now stands on the minimap's zone and clock line instead of hanging over it: the
  list sits at its bottom edge and grows upward as players join, so no number of bars can reach the
  zone line. Its spot comes from the minimap's own size (if you moved the meter yourself, it stays
  where you put it).

## 0.9.4-nightly.56 (2026-12-03)

**Restart the game client fully**: the combat timeline is new files.

- The combat timeline replaces your cast bar and Blizzard's swing timers: one element over the
  cluster where your cast and your auto-attacks share one time axis. "Now" is the left edge, so each
  bar ends where its thing lands: the cast on top, main hand, off hand and Auto Shot (or a wand's
  Shoot) as thin lines under it, and a hairline drops from the cast's end through them. Hunters see
  Auto Shot's wind-up in amber, red when a cast will hold the shot, with a mark where it lands
  instead. Casts show latency and the spell queue window at their end, flash gold when they land and
  turn red when interrupted; swings pulse as they land and dim out of range. It fades away when
  you stop. Options under Interface > Combat timeline (lines, wind-up, latency, size, seconds shown).
- Swings come from the client's own swing events (the combat log is closed to addons), so parry
  haste and swing resets show from the next swing.

## 0.9.4-nightly.55 (2026-12-03)

`/reload` is enough.

- **Nameplate auras no longer flood chat**: plates stopped reading aura data from addon code (which
  Forever forbids in combat: "Auras cannot be accessed when secret while tainted") and now use the
  game's own aura containers. Your debuffs (stings, DoTs, your CC) show on every plate with the
  game's countdown, swipe, stacks and dispel-type border, in combat too.
- **Crowd control and defensives on plates**: larger icons left of the bars for CC someone else put
  on the unit (a sheep you shouldn't break) and big defensives and immunities in gold. Options under
  Nameplates > Crowd control & defensives.
- Plate auras cost no addon code per aura change any more.

## 0.9.4-nightly.54 (2026-12-03)

No restart needed: `/reload` is enough.

- The damage meter sits higher over the minimap, clear of its zone and clock line (if you moved
  the meter yourself, it stays where you put it).
- When a fight starts or ends, the meter's bars stay put instead of briefly showing two sets of
  numbers on top of each other.

## 0.9.4-nightly.53 (2026-12-03)

`/reload` is enough.

- No more "GetAuraDataByIndex(): Auras cannot be accessed when secret" flooding chat in dungeons: in
  instances the game keeps other units' auras from addons, and wai's target, pet, focus and party
  aura rows now go quiet there instead of asking on every aura change. Your own buffs and debuffs
  (drawn by the game) keep showing.
- A wai error that repeats prints once every 30 seconds with how many times it happened, never a
  flood.
- The target frame updates everything on a new target: a "secret" label width (elite NPCs in
  instances) stopped the update after the name, leaving the last target's portrait, its "Level 34 ·
  Dwarf Paladin" line and ALLIANCE chip, and a blank white power bar. That was also the "numeric
  conversion on a secret number value" error. Each piece of a unit frame now updates on its own.
- Portraits fall back to the 2D picture when the game has no 3D model to give (no more black square).
- The HUD, as asked: no portrait of you (the orb is you) and no "to 35 · rested" text; in combat the
  orb's frame warms to red. Your pet's portrait sits at the cluster's left end with its bar standing
  under it in two columns, stances mirrored on the right. Buffs grow in from the mana bar's left end
  and debuffs from its right end, ten a row, wrapping upwards.

## 0.9.4-nightly.52 (2026-12-03)

**Restart the game client fully** if you haven't since nightly.48 (one restart covers both).

- Chat stays flush in the corner: the game could push its text about 35 in from the left edge after
  a reload.

## 0.9.4-nightly.51 (2026-12-03)

No restart needed: `/reload` is enough.

- The damage meter stays up: it no longer fades after a fight. Fading is still there in its options
  (wai UI → Damage meter → Fade out of combat) if you want it.
- Pointing at the meter keeps it as clean as at rest: no panel comes up behind it. Only its controls
  ease in, in the same type: a small caret after the title (what it shows), the fight's name on the
  right (older fights) and three dots at the end (report, reset, options).

## 0.9.4-nightly.50 (2026-12-03)

A `/reload` is enough: no new files.

- Tooltips open at their fixed spot again by default: the right edge, above the damage meter.
  Following the cursor is still an option (wai UI → Tooltips → Anchor).
- No more empty row in unit tooltips where Blizzard's repeated class, faction or PvP line was.

## 0.9.4-nightly.49 (2026-12-03)

**Restart the game client fully**: the gear window brings new files (its code, item catalogue and
glyphs). It's part of the wai UI.

- **The gear window** (`/wai gear`, a key under Key Bindings > AddOns, the shield in the micro menu,
  the Gear button on the character sheet, or Interface > General): your best gear for your level and
  spec, wai's own take on Forever Leveling BiS.
  - **Best in slot**: every slot you wear, how close it is to the best you can get and what the best
    would gain you; pick a slot for "Wearing → Best now" and its candidates by where they come from
    (quests, dungeons, raids, world drops, crafted, vendors, PvP), or one ranked list.
  - Plan ahead: a level stepper, look ahead up to 10 levels (later gear in blue), your spec (from
    talents or picked) and weapon setup (two-hander, dual wield, shield, off-hand item).
  - **Dungeons** by boss and the quests picked up for them, **Quests** by zone with "For you now" (the
    best rewards in reach; click a quest for a waypoint to its giver with Questie, else its zone on the
    map), **Crafting** by profession (yours first), and a **Wishlist**.
  - Star anything to wishlist it: it shows in the Wishlist tab, in its tooltip, optionally on screen,
    and wai tells you when it lands in your bags. Right-click hides an item; search filters every tab.
    Hover for the item, shift links, ctrl tries on, alt asks wai. Nothing equips, buys or rolls.
- Item tooltips name where gear comes from (quest, boss, vendor, profession).
- Ask wai "what's best for my wrists?": it now names the best you can get and where.
- This nightly's item catalogue is partial (mostly low-level gear) while wai finishes reading
  Wowhead's Forever database; the full catalogue follows in the next nightly.

## 0.9.4-nightly.48 (2026-12-03)

**Restart the game client fully**: this adds a file (chat bubbles).

- Chat bubbles redesigned: a compact dark rounded bubble that hugs the text, the speaker's name small
  over it in their class colour, a small tail, and a quick fade in.
- Inside dungeons the game doesn't let addons restyle bubbles, so there they keep Blizzard's box with
  wai's font. New option in Chat > Chat bubbles: "Bubbles in dungeons: Hide" turns them off inside
  instances and back on when you leave. The chat still shows every line.

## 0.9.4-nightly.47 (2026-12-03)

A `/reload` is enough: no new files.

- Chat sits flush in the bottom-left corner by default.
- The typing line's channel ("Party:") now starts at the same edge as the messages, not indented.

## 0.9.4-nightly.46 (2026-12-03)

A `/reload` is enough: no new files.

- Tooltips redesigned: a neutral dark panel with a hairline border instead of a class-coloured frame.
  The class colour is only on the name; NPCs' names take their reaction colour.
- Unit tooltips read name, <guild>, then "Level 38 Night Elf Druid" with just the level in its
  difficulty colour. Blizzard's extra "Druid" line, "(Player)" and the faction and PvP lines are gone.
- "Targeting" only shows when the unit targets someone else; "Targeting you" is red from enemies.
- The health bar is a slim line inside the bottom edge instead of a thick strip hanging under it.
- Item tooltips show the item's icon beside its name and the item level on the right of that line,
  with the quality colour on the border. New option: Item icon.
- Tooltips now open at the cursor by default (the fixed spot is still an option under Tooltips).

## 0.9.4-nightly.45 (2026-12-03)

**Restart the game client fully**: the damage meter is new files, which the game only picks up at
launch.

- wai's own damage meter replaces the game's (wai UI → Damage meter). At rest it's just a quiet
  title over a thin gold rule and one line per player: rank, name, amount and per second over a
  thin class-coloured bar. Bars glide to their new length, numbers count up, players slide to their
  new rank, newcomers fade in, and the meter comes up when a fight starts and fades a while after
  (pointing at it brings it back).
- Point at it for its controls: click the title for damage, DPS, healing, HPS, absorbs, damage
  taken, avoidable damage, enemy damage taken, interrupts, dispels or deaths; click the fight on the
  right for the current fight, overall or one of the last ten. Click a player for their spells
  (hover shows the top six; deaths show the last hits); right-click to report to your group, reset
  or open its options. You always keep a bar, even below the ones shown.
- The game hides names and numbers until a fight ends: the meter still fills its bars then, and
  shares, spells and reports come back once it's over. The game's own meter is switched off while
  wai's runs and comes back as you had it if you turn wai's off.

## 0.9.4-nightly.44 (2026-12-03)

No restart needed: `/reload` is enough.

- Chat redesigned: flush in the bottom-left corner with no box. The text floats on the world; hover
  or type and a soft dark shade fades up behind it with small tabs and a copy icon.
- The typing line sits under the messages in its own row and never covers a line. It shows a quiet
  field with a gold underline only while you type.
- The left info panel is gone (it was off by default). The info strip at the bottom right stays.

## 0.9.4-nightly.43 (2026-12-03)

**Restart the game client fully** (one restart covers nightly.42 and this): it adds the health orb's
and the portraits' art.

- A new bottom HUD after Guild Wars 2: one compact cluster at the bottom centre. Your health is a glass
  orb in the middle, bars 1 over 3 to its left and 2 over 4 to its right, your mana a shiny bar across
  the cluster's top.
- The pet bar is always there, a row of real buttons over the mana bar's left half: an ability on
  autocast breathes with a gold glow, the active command has a gold line. Stances sit on the right
  half. No more "Passive · Claw · Bite" text.
- Animated 3D portraits in a bevelled gold frame: your pet at the cluster's left end (its frame shows
  its mood, its health and focus under it), you at the right end (level on a badge, experience under
  you). The target frame's portrait is animated too.
- The minimap moves to the bottom-right corner with room round it; wai's chat window docks above it.
  The bottom-left corner stays the game chat's.
- Pointing at the experience line shows its numbers in a small pill that follows the pointer above
  the line, instead of under the minimap.
- Buffs sit over the cluster's left half and debuffs over its right, the cast bar between them.

## 0.9.4-nightly.42 (2026-12-02)

**Restart the game client fully**: this adds wai's own art (the bar texture, the portrait frame and
the minimap rim). Until then the bars and frames fall back to blank.

- Your pet is a second, slimmer bar right under your health: its name and level inside, its percent
  at the end, a focus line along its foot and a small portrait whose frame is its mood. Its command
  and autocasts sit level with it under your power bar; your experience ("30% to 35 · 12% rested")
  sits over the power bar.
- No more HEALTH and MANA words in the bars: the colours, sides and percentages say it.
- wai's own art: health and power fill with a bevelled bar texture, portraits sit in a bevelled gold
  frame, and the minimap has a bevelled gold rim with diamond marks at north, east, south and west.

## 0.9.4-nightly.41 (2026-12-02)

`/reload` is enough.

- Mouse-wheel key labels are short (`WU`, `CWD`, `MWU` for Cmd + wheel up) and any label too wide
  for its button shrinks to fit instead of spilling into the next one.

## 0.9.4-nightly.40 (2026-12-02)

`/reload` is enough.

- Your portrait is back: round, in a gold ring, at the outer end of your plate with your level on a
  badge. Health and power are taller (20) bars with the numbers inside, "HEALTH" or "MANA" and the
  percent at the far end, a gloss on top and a soft shade under it.
- Your pet has its own round portrait at the power plate's outer end (its ring is its mood, two thin
  bars under it its health and focus), its name and level over your power bar, and its command and
  autocasts at the row's far end.
- The target frame: a bigger portrait with its level on a badge in the difficulty colour, the name in
  its class or reaction colour, a HORDE or ALLIANCE chip on players, "targeting you" in red, and a
  22-tall health bar with the numbers inside over a slim power bar.
- Its target is a small frame of its own: "TARGETING", a round portrait, the name and a health bar.

## 0.9.4-nightly.39 (2026-12-02)

`/reload` is enough.

- Action bars read 1 to = left to right, by your keys. The "scrambled" order was never the layout:
  wai placed every button in Blizzard's slot order, but your keys had been bound by position under
  Blizzard's bottom-up Edit Mode grid (key 1 on slot 7, Shift-1 on bar 2's slot 9). Each bar is now
  laid out in the order of the keys bound to it, so your number row reads across the top row of
  each block. Action bars → Button order → By slot brings Blizzard's numbering back.

## 0.9.4-nightly.38 (2026-12-02)

`/reload` is enough.

- Fixes nightly.37's broken unit frames: Blizzard's player and pet frames showing, no health or
  power bars over the action bars, and a half-drawn pet strip. Hiding Blizzard's frames stopped
  partway (one of their child frames refused to be silenced), which also skipped wai's first update.
  Each frame is now hidden on its own, and a failure can't stop the rest.
- Action buttons put back after any re-anchor, including ones that move a button onto another frame
  wholesale, plus a once-a-second check out of combat.

## 0.9.4-nightly.37 (2026-12-02)

`/reload` is enough (after the restart nightly.34 asked for).

- No more "attempt to compare a secret number value (execution tainted by 'wai')" errors from
  Blizzard's unit frames: the frames the wai UI replaces stop updating their health and power bars
  entirely, and wai no longer touches the pet frame's unit watch (which tainted it).

## 0.9.4-nightly.36 (2026-12-02)

`/reload` is enough (after the restart nightly.34 asked for).

- Mouse-wheel and arrow-key labels on action buttons are plain letters (`WUp`, `CWDn`, `Up`): the
  game drew the arrow symbols as empty boxes.

## 0.9.4-nightly.35 (2026-12-02)

`/reload` is enough (the restart nightly.34 asked for still applies for its minimap texture).

- Action bars only touch a button when it isn't where it belongs, so wai never sets Blizzard's bar
  layout off itself; any layout Blizzard runs on its own is still undone.
- Dev mode records what moves the action buttons (`WaiDB.devBars`), to pin down the bar order bug
  still seen in game.

## 0.9.4-nightly.34 (2026-12-02)

**Restart the game client fully** (one restart covers nightly.26 to here): this adds a minimap
texture. After that, `/reload` is enough.

- No more health and power arcs round the minimap. The map stands alone, framed by a gold rim on a
  dark band with a soft shadow and a slight inner shade, the zone and clock as a quiet line over it.
- Health is a proper bar over the left action bars and power over the right, each as wide as the
  bars under it: a rimmed track with a soft sheen, "HEALTH" or "MANA" written inside, the percent
  at the inner end and the numbers above. Your name (in your class colour) and level sit over the
  health bar; your pet's strip sits over the power bar.
- Experience is a thin bar under the whole cluster (Info → Experience bar), with your rested stretch.
- Buffs sit over your name, debuffs over the pet's strip.

## 0.9.4-nightly.33 (2026-12-02)

Needs the one full client restart nightly.26 asked for, if you haven't done it yet; no new files
since, so after that `/reload` is enough.

- No wai button on the minimap ring with the wai UI on: open the chat with its key and settings
  with `/wai` (players without the wai UI keep the button).
- The map fills its ring: the client's own gold frame round the minimap is gone, so the map meets
  wai's ring with nothing between. The zone and clock are a quiet line over the ring's top.
- Action bars are compact 6x2 blocks beside the ring, 1-6 over 7-12: bar 1 left, bar 2 right,
  bars 3 and 4 under them, together about as tall as the ring. Stances and the pet's bar are small
  wings outside them.
- The pet's strip says its command and autocasts in words ("Defensive · Growl", one that's off in
  grey) instead of icon squares.

## 0.9.4-nightly.32 (2026-12-02)

`/reload` is enough.

- The macro window finds its icon cells however the client builds the grid, and skins new ones each
  time it opens: no stone slots behind macro icons.

## 0.9.4-nightly.31 (2026-12-02)

`/reload` is enough.

- The wai look now reaches Forever's own friends window (the social window), not only the classic
  one: flat rows, wai buttons, tabs and fields.

## 0.9.4-nightly.30 (2026-12-02)

`/reload` is enough.

- Quest log: the quest count above the list loses its bronze frame for a hairline box.

## 0.9.4-nightly.29 (2026-12-02)

Needs the full client restart nightly.26 asked for (the ring's new textures); after that, `/reload`.

- The ring round the minimap is now the health and power bars, clearly: a dark bezel with a gold
  rim holds health (green, left), power (right) and a thin XP ring that hugs the map, and the map
  fills it edge to edge. The zone and clock chip shows when you point at the map.
- Your block (left of the ring) and the pet's (right) say what each number is: big health and power
  numbers with the maximum muted, labelled "88% health" and "72% mana" in their arc's colour. No
  more flat green and blue slabs repeating the arcs (Unit frames → Player → "Health and power lines"
  brings slim ones back).
- Your name row sits above your numbers and the buffs above that, timers under each icon, so
  nothing collides.
- The pet's strip shows what a hunter glances at: its whole name, a mood ring (green happy, yellow
  content, red unhappy; hover for what it means), health over focus, its command and its autocast
  abilities. "Dead" and "No pet" say so.

## 0.9.4-nightly.28 (2026-12-02)

`/reload` is enough.

- **One settings window, opened by `/wai`.** Everything in one place: wai's own settings (Chat &
  agent, Fun, Privacy & updates, Developer) and the wai UI's (Interface: on or off, edit layout,
  keybind mode, setup, parts, profiles, then a page for every part). A search box at the top filters
  every setting by name, the nav keeps only pages with matches, and the footer shows the version and
  whether the bridge is in touch. Pages are slate cards under gold section labels and fade in as you
  switch.
- `/wai <message>` still asks wai. `/wai move`, `/wai bind` and `/wai setup` open the wai UI's edit
  mode, keybind mode and setup; `/editmode` still opens edit mode.
- The chat opens with your Toggle wai key or the minimap button. Right-clicking the minimap button,
  the ⚙ in the chat header and `/settings` in the chat open the settings window.
- `/wui` and the panel docked beside the chat are gone; everything they had is in the new window.
- Dev mode moved to `/wai` → Developer. `wai dev open waisettings` and `waiui` show the settings
  window to a coding agent.

## 0.9.4-nightly.27 (2026-12-02)

`/reload` is enough.

- The macro and icon pickers drop the stone slot behind every icon, whatever the client calls it.
- Dev mode records the layout of the system windows (Settings, addon list, macros, the clock...)
  the first time each opens, for checking their skins against Forever's own frames.

## 0.9.4-nightly.26 (2026-12-02)

**Restart the game client fully** (not just `/reload`): this adds new addon files (the pet bar's look,
wai's own micro menu and bag bar) and textures. Until you restart, the micro menu and bag bar are
missing.

- Action bars are in order and stay that way. Each bar is one whole row on one side of the minimap
  ring, reading 1 to 12 left to right: bar 1 (1 to =) left, bar 2 (Shift) right, bar 3 under bar 1,
  bar 4 under bar 2. Bars are no longer split down the middle round the ring. Whatever re-anchors a
  button (Blizzard's grid layout, which laid them out in its Edit Mode row order, filled bottom-up),
  wai puts it back on the next frame.
- Bars 5 and 6 are columns on the screen's right edge, hidden until you point at them.
- Key labels read cleanly: `-` and `=`, `S1`, `C=`, `CW↑` for Ctrl + wheel up, `M4`; never `CmWU`.
- Buttons have a hairline edge, an inner shadow and a gold hairline on hover; empty slots are faint
  outlines that light up while you drag a spell.
- The pet bar has no gold squares or corner brackets: the active command gets a gold line and
  autocast a gold dot. It stays hidden until you point at it or your pet; its keys always work.
- wai's own micro menu (character, spellbook, talents, quests, social, map, menu) and bag bar
  (backpack with free slots, bag slots) sit top right, shown on mouseover.
- Blizzard's pet frame (and the other unit frames wai replaces) can't come back: when the game
  re-parents or re-shows one, wai hides it again.
- Bar positions saved by older versions are reset once to the new layout.

## 0.9.4-nightly.25 (2026-12-02)

`/reload` is enough.

- No more "ScrollBox.lua:595: attempt to index a nil value" wai errors in chat at login: skins wait
  for a list to be set up before restyling its rows (gossip, and every skinned list window).

## 0.9.4-nightly.24 (2026-12-02)

No addon changes: nothing to reload.

- `wai dev` commands take turns: each holds one lock (`~/.wai/dev.lock`) for its whole run, so
  agents sharing your game don't open, reload or screenshot over each other. Others wait ("Waiting
  for another agent's dev command…"); a lock left by a crashed or hung command is taken over.
- `wai dev run -- <command>` keeps a whole sequence (open, reload, screenshot) under one lock.

## 0.9.4-nightly.23 (2026-12-02)

`/reload` is enough.

- Opening a letter no longer throws a wai error: the letter's text is a SimpleHTML, which takes a
  Color per text type on Forever, so its off-white now applies.

## 0.9.4-nightly.22 (2026-12-02)

`/reload` is enough (after the restart nightly.19 asked for).

- Book, plaque and letter pages now really turn off-white with gold chapter titles: Forever's pages
  take a colour object, and the old call was quietly refused.

## 0.9.4-nightly.21 (2026-12-02)

`/reload` is enough.

- **Settings, macros and the clock, finished**: Settings' category list now shows its selection as
  a gold bar, Blizzard's gold row labels turn off-white as the game sets them (disabled rows stay
  grey), and the macro and icon grids outline the picked icon in goldSoft. The stopwatch toggle on
  the clock keeps its icon in a hairline that turns gold while it's on.
- Chat settings stay with the chat channels skin (nightly.16); the system skins no longer list them.

## 0.9.4-nightly.20 (2026-12-02)

**Restart WoW once after updating** (new addon files: `hud/skins/commerce_*.lua`).

- **Commerce windows redone in wai's look** with the wai UI on (`/wui` → Skins). Buying, selling,
  sending, bidding and training are still Blizzard's own buttons; nothing is bought or sold for you.
  - **Merchant:** wares as slate cards with the icon in its quality border, the name in its
    quality colour and the price in Geist. A red card marks what you can't use or afford. Buyback
    names by quality, chevron page arrows, the repair and sell-junk buttons as icon squares, and the
    gear advisor's upgrade arrows on the wares as before.
  - **Mail:** the inbox as a list (unread senders gold, read mail muted), the send form with inset
    fields over a recessed letter, a gold Send button, and open letters without stationery.
  - **Trade:** both sides as cards with quality names; when a side accepts, a green hairline
    replaces Blizzard's glow. Trade is the gold button.
  - **Auction house:** category list and result tables as flat rows with gold washes and a gold
    edge on the selection, bordered item icons, recessed buy and sell panes, gold Buy, Buyout and
    Post buttons.
  - **Trainer and professions:** skills and recipes as rows (unavailable skills washed red, recipe
    categories as dim gold labels), the selected skill on a card, reagents in quality borders, gold
    Train and Create buttons.
  - **Guild bank** slots and tabs, and Blizzard's bank when the wai bags aren't running.

## 0.9.4-nightly.19 (2026-12-02)

**Restart WoW once after updating** (new addon files: `hud/skins/quest_*.lua`).

- **The quest, gossip and reading windows are redone** in wai's look with the wai UI on (`/wui` →
  Skins). No parchment, seals or scroll art left.
  - Quest dialog: the text on a slate page in Geist, titles and headings in gold Friz, open
    objectives bright and finished ones dimmed. Accept, Continue and Complete Quest are gold;
    Decline, Goodbye and Cancel are quiet outlines.
  - Rewards are tiles with the item's quality on its icon and name and the gear advisor's upgrade
    marks; the reward you pick is framed in gold.
  - Ask wai is now a small pill with wai's portrait in the dialog's title bar.
  - Gossip and quest greetings: the NPC's words in Geist, options as clean rows with their icon in a
    ringed disc and a gold hover.
  - Quest log (beside the map) and its popup: slate, gold zone headers, your quests in their
    difficulty colours with a gold hover, Abandon that warns red, Complete in gold.
  - Books and letters read like a page: Geist text, gold chapter titles, ‹ › to turn pages.
  - Charters, the guild registrar and the flight map in the same window frame.

## 0.9.4-nightly.18 (2026-12-02)

`/reload` is enough.

- **Every Blizzard control looks like wai's own** with the wai UI on (`/wui` → Skins), in every
  restyled window: outline buttons that turn gold on hover (a dialog's confirm button is the gold
  one), inset fields with the search glass and placeholder muted, slate dropdowns with a goldSoft
  chevron, sliders with a gold fill up to a round thumb and chevron steppers, check boxes as crisp
  goldSoft boxes or wai switches, thin gold scroll bars.
- **Popup menus are wai panels**: every dropdown list and right-click menu (the Menu system, and
  the older dropdown lists) gets a slate panel, a gold hover wash and goldSoft checks. Left alone
  with the gamepad interface on.
- **Settings is redone**, not just its frame: Game and AddOns tabs in wai's tab style, the category
  list with goldDim group labels and a gold selection bar, rows with wai switches, sliders and
  dropdowns, section headers over faded gold lines, and the key binding slots as outline buttons.
  Pages an addon draws itself stay as drawn.
- The addon list, macros and the icon picker, Quick Keybind, the clock and stopwatch, the colour
  picker, chat settings, help, the skip-cinematic dialog and popups get the same treatment.

## 0.9.4-nightly.17 (2026-12-02)

**Restart WoW once after updating** (new addon files: `hud/skins/character_*.lua`).

- **The character sheet, spell book and talents are redone** in wai's look with the wai UI on
  (`/wui` → Skins), built on Forever's own versions of these windows. No parchment, stone or
  filigree left.
  - Character: slate panes split by a faded gold rule, the stats in a recessed card with gold
    section labels and clean label / value rows, mode tabs as slate tiles (gold when selected), and a
    ‹ › chevron to fold the stats away.
  - Gear slots in a quality-coloured hairline with the item level in the item's colour; the gear
    advisor's upgrade arrows sit in the other corner. Your model (and your pet's) stands on a dark
    stage with a soft gold floor line.
  - Reputation, skills and currency: gold headers over faded rules, flat rows with a gold hover
    wash (red when at war), flat bars in their standing or skill colours. The detail panes and PvP
    rank (a gold progress ring) match.
  - Spell book: no book pages; spells are cropped icons in a hairline (passives in a ring) with the
    name in Friz and the rank muted under it, gold on hover, and ‹ › to turn pages.
  - Talents: the three trees on a recessed slate, split by faded rules under ringed tree headers.
    Each talent's border shows its state: gold when maxed, green when you can learn it, soft gold
    part-way, quiet when locked. Arrows turn gold once their talent is met.
  - Inspect, the dressing room, the pet stable and the tabard designer use the same pieces.
  - Equipment, spell and talent buttons are still Blizzard's: only their look changes.

## 0.9.4-nightly.16 (2026-12-02)

`/reload` is enough.

- **The social windows are redone** in wai's look with the wai UI on (`/wui` → Skins). Every bit of
  Blizzard art goes: no parchment, filigree, red buttons or gradients.
  - Friends: a status dot per friend (green online, gold away, red busy, dim offline), names in their
    class colour, an OFFLINE section label, flat rows with a gold hover wash, a round + to invite.
    Who names take their class colour too; the ignore list and add-friend dialogs are wai windows.
  - Guild and communities: flat community rows with goldSoft rings, hairline side tabs, flat roster
    headers, wai rows and dialogs.
  - Group finder, PvP and the queue pop, ready check, chat channels and the calendar (a grid of slate
    cells, today outlined in gold). Blizzard's raid manager too, when wai's raid frames are off.
  - Inviting, whispering, joining and queueing are still Blizzard's own buttons, restyled.

## 0.9.4-nightly.15 (2026-12-02)

Coming from nightly.12 or earlier? Restart WoW once (nightly.13 added addon files). Otherwise
`/reload` is enough.

- **Dev mode** (`/settings` → About → Dev mode, off by default) lets a coding agent working on wai
  check its UI in your running game. Nothing happens unless you turn it on, and never in combat.
  - `wai dev shot` takes the game's own screenshot (no screen recording, nothing on your desktop),
    crops and scales it to `~/.wai/shots/`, and clears it out of your Screenshots folder.
  - `wai dev reload [--shot]` reloads the UI for the agent, with a notice, and waits until it's back.
  - `wai dev open <window> [--shot]` opens a Blizzard window from a fixed list (character sheet,
    spellbook, talents, quest log, friends, settings…); `wai dev close` closes them.
  - `wai dev errors` lists wai's Lua errors and blocked actions since the game started.
  - wai never launches WoW or sends it keys or clicks, and the bridge can only pick from these
    actions: it never sends code to run.

## 0.9.4-nightly.14 (2026-12-02)

Coming from nightly.12 or earlier? Restart WoW once (nightly.13 added addon files).

- **No more default floating names** with the wai UI on. Your own name and your pet's are gone (both
  are options under Nameplates → Floating names). Friendly players and NPCs are named by wai's
  name-only plates instead of the game's text; wai turns friendly plates on for that. Turning off
  "Let wai set nameplate CVars", or the wai UI, puts your own settings back.
- **An armour card** replaces the game's armour figure: the most worn piece's percent, a thin bar, and
  what needs a repair; hover for every piece. It shows once something drops to 25% (`/wui` → Loot &
  misc → Show it at).
- The NPC talking head is off by default (Loot & misc → Talking heads brings it back, on a mover).
- Achievement and loot alerts sit on their own mover.
- Edit mode's inspector shows each loot, roll, raid, error and breath piece's own options.

## 0.9.4-nightly.13 (2026-12-02)

**Restart WoW once after updating** (new addon files: `hud/core/editmode.lua`, `hud/quests/`).

- **wai's edit mode replaces Blizzard's** while the wai UI is on. The Esc menu's Edit Mode button,
  `/editmode` and a key bound to Edit Mode all open wai's. Blizzard's Edit Mode can no longer move
  wai's frames. With the wai UI off, Blizzard's works as before.
  - Click any piece for its **inspector**: that part's own options (size, layout, visibility...) right
    beside it, plus Reset position and Reset its settings.
  - Undo for every change you make while editing, Reset all, Grid and Snap switches, and your
    profile in the toolbar. Arrow keys nudge (Shift: 10 at a time). Esc or Done closes it.
- **A quest tracker of wai's own** in place of Blizzard's.
  - Quests grouped by zone (where you are first) or nearest first, gold titles with difficulty-coloured
    levels, objectives with their counts and a thin progress line, finished ones dimmed, "Ready to turn
    in" in green.
  - Click a quest for wai's quest card: its description and objectives, Ask wai, a waypoint and the map
    when the game knows where it is, and Track/Untrack. Shift-click untracks, right-click folds one
    quest, the header folds them all.
  - `/wui` → Quest tracker: tracked or all quests, grouping, how many, folding or hiding in combat,
    width, height, text size.

## 0.9.4-nightly.12 (2026-12-02)

**Restart WoW once after updating** (new addon files: `hud/gear/`).

- **A gear advisor of wai's own** (the Gear part of the wai UI). It needs no other addon.
  - Scores every item from its stats for your class, spec and level, and compares it with what you
    wear in that slot: rings and trinkets against the weaker one, a two-hander against both hands.
    It knows which armour, weapons, shields and relics your class can use, and from which level.
  - Green arrows and the gain ("+12%") on upgrades in your bags, the wai loot window, loot rolls,
    quest rewards and vendors. Blue arrows mark gear for a higher level.
  - Arrows on the character sheet's slots you carry an upgrade for.
  - A tooltip line on every item: Upgrade, Downgrade, You wear this, or At level N. You can add a
    line for each of your class's other specs.
  - Quest rewards: the best pick is framed and tagged BEST, or SELLS BEST when none is an upgrade.
  - `/wui` → Gear: your spec (from your talents by default), best armour type only, the least gain
    to mark, and a switch per place.
  - Ask wai "is this an upgrade?" or "what should I wear?". It reads the same scores from the game.
  - It only marks. You equip, pick rewards and roll yourself.
  - Scoring approach inspired by Forever Leveling BiS by Thunder; its MIT-licensed v0.12.0-beta stat
    weights are bundled with credit (see README → Credits).
- Bag upgrade arrows now come from wai's own scores (they needed Forever Leveling BiS before). The
  Forever Leveling BiS window skin is gone: wai no longer skins or calls other addons.

## 0.9.4-nightly.11 (2026-12-02)

**Restart WoW once after updating** (new addon files and textures: `hud/worldmap/`).

- **A world map of wai's own** (a new part of the wai UI, on when the UI is on). Your map key (M)
  opens it; the game's map still opens for the quest log, quest links and other addons.
  - A wai panel with a gold zone title, a breadcrumb (Azeroth › Kalimdor › Ashenvale), "Find a zone"
    search, a Layers menu, and a dark vignette with faded edges over the game's own map art.
  - The wheel zooms smoothly about the cursor; drag to pan; double-click zooms in; + / − and a zoom
    readout (click it to see the whole map); a button to jump back to you.
  - Zoom out past a zone to its continent, then the world. Hover a zone to light it up with its
    level range, click to dive in. Right-click or the breadcrumb goes back up.
  - On the map: your arrow (a dot when the game hides your facing), your group in class colours,
    wai's waypoint as a gold pin (Ctrl-click anywhere to set it, right-click the pin to clear it),
    places wai pointed out in chat, quest objectives and turn-ins, flight masters, and your and the
    cursor's coordinates. Each can be switched off.
  - Options in `/wui` → World map: map key, size, scale, opacity, fade while moving, opening zoom
    and layers.
- wai can open the map for you: `[[map:Zone]]` or `[[map:Zone:X,Y:Label]]` in a reply opens it
  there (zoomed in on the pin), and stays as a link. Shift-click any waypoint pin in chat to see it
  on the map. Without the wai UI these open the game's map.
- Fixed: a waypoint for a zone wai didn't recognise landed in your own zone instead of failing.
- Fixed: the Forever Leveling BiS skin never applied before that addon had saved its settings.
- Removed the OpenMap menu skin: wai doesn't reach into other addons.

## 0.9.4-nightly.10 (2026-12-02)

- **The wai UI's bottom cluster, redone.**
  - Four action bars round the minimap ring, each side a 6×4 block: buttons 1–6 on the left and
    7–12 on the right, bar 1 on top. Bars 3 and 4 moved there from the right edge of the screen
    and keep their own pages and keybinds.
  - Key labels show the key you press: a main-keyboard key wins over a numpad key bound to the same
    button.
  - Your health and power are now bars flanking the ring above the action bars, with the numbers
    inside and a gold edge on the side by the ring. Your name and level sit over the health bar;
    your pet's name, level and health sit over the power bar, with its auras at the end of that
    row. Turn "Health and power bars" off under `/wui` → Unit frames for the old big numbers.
  - Buffs and debuffs sit above the bars, with room for their timers, so they no longer run into
    your name or your pet.
  - The pet bar and stance bar are two rows of five above the cast bar, clear of everything else.
  - Fixed: a thin blue arc poked out of the ring at the top right (the XP ring's right half).
- Bars and frames you already moved keep their saved spots; right-click a mover in edit mode to
  reset one to the new layout.

## 0.9.4-nightly.9 (2026-12-02)

- The wai UI's chat sits in the bottom-left corner. Its tabs are one evenly spaced row, and a
  floating window like Party docks as a tab ("One tab row", on by default). The dark band under
  it is gone: the typing box only shows while you type.
- The chat fades out after 20 seconds with nobody typing, no new messages and the mouse away. It
  comes back on a new message, on hover and on Enter. Turn it off or change the delay under
  `/wui` → Chat.
- The info strip in the bottom right (gold, durability, fps, free slots) is off by default. Turn it
  back on under `/wui` → Info.

## 0.9.4-nightly.8 (2026-12-02)

**Restart WoW once after updating** (new addon files).

- **Fishing mode.** Ask wai for "fishing mode", or turn it on in `/settings` → Fun. A small wai panel shows:
  - your Fishing skill and cap, with the gear and lure bonus
  - catches since your last skill point, and how many recent points took
  - your pole and the lure timer
  - the zone's skill range (red when you're below it, gold when some fish get away)
  - what you've caught here this session, with each fish's share
  - the session's catches, casts, fishing time and catches per hour
- While fishing mode is on, music and ambience play quieter so the bobber's splash stands out
  (there's no bite event in the game). The volumes come back when you turn it off or log out. A
  separate toggle in the Fun tab turns the quieting off.
- wai's replies follow along: calm, one tip at a time, aware of your skill, lure and catches.
- Ask "where should I fish at 150?", "how do I get past 150?" or "how close is my next skill-up?".
  The agent's new `fishing` game question knows your skill, gear, lures in your bags, what you've
  caught where, every zone's skill range, the levelling route and how each rank is learned, from
  Wowhead's Forever guide.
- A Fishing skill readout for the wai UI's info panels (`/wui` → Info). Click it to toggle fishing mode.
- It only reads. You cast, hook and loot every fish yourself: nothing casts, loots, clicks the bobber
  or binds keys for you, and the agent won't write macros that do.

## 0.9.4-nightly.7 (2026-12-02)

- Fixed: the wai UI's Esc menu showed half-stripped red Blizzard buttons on slate rows, and addon
  buttons (Polestar's) kept their full red art. Every menu button, pooled or added by an addon, is
  now a clean wai outline button (slate, hairline, Friz text, gold on hover) with a faded gold line
  between groups, and stays that way each time the menu opens.
- Fixed: other Blizzard windows' three-slice buttons (the newer red button template) are skinned
  fully too.

## 0.9.4-nightly.6 (2026-12-02)

- Fixed: with the wai UI on, the keyboard stopped working (movement, chat, keybinds, window keys).
  Its invisible edit-mode handles were catching every key. They now stay hidden outside edit mode,
  and only the one you select listens for arrow keys. The tests now fail if anything visible
  swallows keys.
- The compass strip at the top of the wai UI is gone; wai's waypoint arrow is back on its own.

## 0.9.4-nightly.5 (2026-12-02)

**Restart WoW once after updating** (new addon files and textures).

- **The wai UI: a full replacement for the default interface**, in wai's style and built around
  the concept in the README. It's off until you turn it on: a card offers it at login, or use `/wui`.
  - **Unit frames:**
    - player, target (round portrait, gold name, ELITE chip), target of target, pet, focus, party, raid and boss frames
    - cast bars, auras with your own debuffs on the target, heal prediction, range fade, dispel highlights and combo points
  - **The HUD ring:** your health and power arcs around a round minimap at the bottom centre, with XP inside.
  - **Action bars:**
    - Blizzard's own buttons in wai bars, split either side of the ring. They keep native paging, cooldowns and procs.
    - Keybind mode (`/wui bind`), mouseover and combat visibility, stance, pet, micro and bag bars.
  - **Nameplates:**
    - class and reaction colours, a gold glow on your target
    - cast bars with an uninterruptible shield, your debuffs with timers, threat colours, quest markers, friendly name-only mode
    - simple highlight rules for important mobs and casts
  - **Buffs and debuffs:** right-click to cancel, weapon enchants, timers.
  - **Loot and rolls:** a loot window and roll frames.
  - **Other panels:** an AFK screen, a combat error filter, raid tools, and movable Blizzard bits.
  - **Bags and bank:**
    - search, sort, item levels, quality borders, junk markers
    - Sell junk and Repair buttons (only when you click them)
    - Forever Leveling BiS upgrade arrows when you have it
  - **Chat:**
    - boxless, wai-style tabs
    - short channel names, clickable links, copy chat, timestamps
    - local history of party, guild and whispers
  - **Info strip:** gold, durability, fps and latency, and free bag slots, plus 10 more readouts and XP and reputation bars.
  - **Minimap, compass and tooltips:** a round minimap with an addon-button tray, a compass strip with wai's waypoint on it, and restyled tooltips.
  - **Restyled Blizzard windows:** about 40 of them, from the character sheet to the Esc menu.
  - **wai is the options window.** Ask "healer layout", "party frames on the left and bigger" or "only show my debuffs on nameplates" and it changes the UI for you. It reads the layout from the game first. You can also drag everything in edit mode (`/wui move`), set things in `/wui`, keep several profiles, and share them as export strings.

## 0.9.4-nightly.4 (2026-11-09)

**Restart WoW once after updating** (new addon files).

- **The game answers the agent's questions.** wai can now ask your client directly while it
  works on a reply, over the live link.
  - **Training:** wai carries Forever's full class trainer table (from WhatsTraining's Forever
    data), so "when do I get Disengage?" or "what can I train at 20?" is answered with the right
    level and cost, marked with what you already know. You no longer need to open a trainer first.
  - **With Questie installed:** wai reads Questie's Forever database for exact NPC and object
    spawn points, quest givers, turn-ins and prerequisites, your class trainers, and town services
    (bankers, innkeepers, flight masters...). Waypoints use those coordinates.
- **Everloot as another source.** The agent can read Everloot's player-observed Forever data:
  what a vendor actually sells, where an item drops or is sold, what's near a spot, talent builds,
  your realm's auction prices, and Blizzard's latest Forever hotfixes and blue posts. Only
  Everloot's Forever tools are allowed, and the version is pinned to Forever.
- Fixed: opening a vendor threw an error (`context.lua:408`) and wai never learned what vendors
  sell. Forever's client has a newer merchant API; wai uses it now.

## 0.9.4-nightly.3 (2026-11-09)

**Restart WoW once after updating** (new helper addons). Until you do, messages send when you reload.

- **A new live link, no more screenshots.** wai and the bridge now talk through 2,048 empty helper
  addons whose on/off states are bits: the addon switches its lane and saves, the bridge reads it
  from your character's `AddOns.txt` and writes its own lane back, and the addon reads that with
  `ResetAddOns()`. Nothing flashes on screen, no "Screen captured" message, no files in your
  Screenshots folder, and the old "live session is full, reload" limit is gone.
- **Faster.** Each frame carries an ack of the other side's, so the next one goes as soon as the
  last is confirmed, about one per game frame. Your messages are compressed, and the bridge sends
  only what changed: the new part of a streaming reply instead of the whole chat every time.
- **Self-healing.** Frames are checksummed; if either side saves over the other's lane, it's
  noticed and rewritten. A restarted bridge asks the addon what it already has and carries on.
- Opening the AddOns list pauses the link so your choices there aren't lost.
- UI modules and videos still load through their own slots, as before.

## 0.9.4-nightly.2 (2026-11-06)

wai stops answering from Classic memory.

- **The game is the first source.** Ask about talents and wai gets your real Forever talent trees.
  Ask about spells or training and it gets your spellbook plus every trainer you've opened (what
  each still teaches, at what level and cost). Ask where to buy something and it gets every vendor
  you've opened and their goods. wai learns a trainer's or vendor's list the first time you open
  its window.
- **Only Wowhead and CurseForge.** Claude can no longer web search, and can only fetch
  wowhead.com and curseforge.com pages. Codex's web search only returns those two sites. Classic,
  retail and guide sites are out.
- **Every reply is checked.** When a reply finishes, the bridge looks up each NPC, item, spell and
  quest it links on Wowhead Forever, plus waypoints placed on an NPC. Wrong IDs, names Forever
  doesn't have, and pins far from where Wowhead puts that NPC show up as a note under the reply
  ("Not confirmed on Wowhead Forever: ..."), and the agent is told to correct them next time.
- New rules for the agent: no fact from memory, no guessed waypoints, and "I couldn't verify
  that" instead of filling gaps.

## 0.9.4-nightly.1 (2026-11-06)

- **wai installs addons from CurseForge.** Ask for one ("install Details", "get me a quest
  helper") and wai finds it on CurseForge, checks it has a WoW: Forever build, and replies with an
  Install link. Click it and the bridge downloads that build and unpacks it into your AddOns
  folder, replacing an older copy. Restart WoW to load it.
- CurseForge is the only source. Nothing downloads until you click, and wai's own folders are
  never touched.

## 0.9.3 (2026-11-05)

Everything from the 0.9.3 nightlies. `/reload` after updating; no client restart needed.

- **Wowhead is wai's primary source.** Claude and Codex get fast `search` and `lookup` tools for
  Wowhead's Forever database (IDs, tooltips, exact NPC and object coordinates) and read full pages
  for quest givers and drop tables. Waypoints land on Wowhead's coordinates. The agent no longer
  lists its sources unless you ask.
- **wai always knows your quests.** The bridge remembers slow-changing context (character, notes,
  talents, quest log), so each message only sends what changed. Quests carry IDs and objective
  progress, and wai knows every quest you've turned in.
- **Pick a key to toggle wai** in Settings → General → Toggle wai. It opens and closes wai, even
  while you're typing, without typing the key into the input.
- **Settings has tabs (General, Fun, About)** and docks beside the chat window. The Fun menu moved
  into the Fun tab with TikTok mode, Killstreaks and the try-it buttons; `/fun` is gone.
  Shift-right-click the minimap button opens the Fun tab.
- **Update tracks:** Settings → About → Updates (or `wai track stable|nightly`) switches between
  stable releases and nightly prereleases.
- Fixes: blank space under replies that ended in hidden markup; the footer no longer says "Ready"
  when idle; keys no longer get swallowed while settings are open.

## 0.9.3-nightly.11 (2026-11-05)

- **Wowhead tools for the agent.** Claude and Codex both get `search` (a name to quest, NPC, item,
  spell, object and zone IDs) and `lookup` (tooltip, plus the zone and exact coordinates of NPCs and
  objects) for Wowhead's Forever database. They answer in well under a second, so the agent checks
  Wowhead far more often and sets waypoints at Wowhead's coordinates. Full pages still go through
  the agent's web fetch.
- Codex reads Wowhead data directly instead of going through web search.
- The agent no longer lists its sources unless you ask.

## 0.9.3-nightly.10 (2026-11-05)

- Fix: replies ending in hidden markup (TikTok mode's stream reactions) left a block of blank space
  at the bottom of the card.
- The footer no longer says "Ready" when wai is idle. It only shows a status while wai is thinking,
  writing or offline.

## 0.9.3-nightly.9 (2026-11-05)

- **Settings has tabs: General, Fun and About.** The panel is about half as tall as a single
  page would be, so it fits any screen.
- **The Fun menu moved into Settings → Fun:** TikTok mode, Killstreaks (moved out of General) and
  the try-it buttons (Chopper Gunner, Nuke, +1 kill, Reset streak, Play a video, Stream chat).
- `/fun` and the separate Fun window are gone. Shift-right-click on the minimap button opens
  Settings on the Fun tab.

## 0.9.3-nightly.8 (2026-11-05)

- Fix: with settings open, your wai key (and every other key, movement included) was swallowed by
  the Toggle wai button. It now only listens while you're choosing a key.
- Closing wai with settings open brings settings back the next time you open it. Settings you
  closed stay closed.

## 0.9.3-nightly.7 (2026-11-05)

- Fix: your wai key now closes the window as well as opening it, even while you're typing in
  wai. WoW skips key bindings while a text box has the cursor, so wai watches for its own key
  there. Your draft is kept and the key isn't typed.
- The setting is now called "Toggle wai".

## 0.9.3-nightly.6 (2026-11-05)

- Fix: opening wai with your key no longer types the key into the input (Ctrl-` used to leave a
  "`"). A draft you'd left there stays as it was.

## 0.9.3-nightly.5 (2026-11-05)

- Fix: in `/settings`, the Open wai hint no longer runs under the key button. Keys read the way
  WoW writes them ("Ctrl-`" instead of "CTRL-`").

## 0.9.3-nightly.4 (2026-11-05)

- **Wowhead's Forever database is wai's primary source.** Before answering about a specific
  quest, item, NPC, drop or location, Claude and Codex check `wowhead.com/forever`. They open
  pages by ID straight from your quest log and links (`quest=62`), and use a site search when
  they only have a name. Waypoints use Wowhead's coordinates where it has them. method.gg and
  Icy Veins remain the fallback.

## 0.9.3-nightly.3 (2026-11-05)

- Settings now dock to the chat window: the panel sits beside it (on the left if the window is
  near the right edge of the screen), moves with it when you drag it, and closes with it.
  Opening settings while the chat is closed opens both.

## 0.9.3-nightly.2 (2026-11-05)

wai always knows your quests, even when General chat is busy.

- **The bridge remembers slow-changing context.** Your character, notes, talents and quest log go
  out only when they change, and the bridge adds them to every prompt. Most messages now use
  about a third of the screenshot instead of all of it.
- **Quest log with progress:** each quest has its ID and objectives ("Gnarlpine Fang: 7/15").
  After the first message only quests that changed are sent, so a ticking objective costs a line.
- **Completed quests:** your whole turned-in history reaches wai over the first few messages,
  then one quest ID per turn-in. wai can tell which quests in a zone you still have to do.
- **Each field gets a budget.** Recent chat is capped and shortened (`[General]`, long lines
  trimmed), unless you ask about chat. Error reports only use space the message doesn't need.
- If the bridge loses its memory (a reinstall), the addon notices and sends everything again.
- Fix: in `/settings`, the version and bridge status get their own lines, so a long nightly
  version no longer runs off the panel. "Not heard from this session" now reads "no messages
  yet this session".

## 0.9.3-nightly.1 (2026-11-05)

The first nightly build.

- **Pick a key to open wai** in `/settings` → Open wai: click, then press a key or combination.
  It replaces wai's previous key, says what that key used to do, and saves with your bindings.
  Esc cancels and right-click clears. It's the same binding as Key Bindings → AddOns.
- **Update tracks.** `/settings` → Updates switches between Stable and Nightly (or `wai track
  stable|nightly`). Nightly builds are GitHub prereleases with new features first. Stable updates
  and the install scripts never see them. A release always counts as newer than its own
  nightlies, so nightly players move onto it when it ships.
- Releases tagged with a suffix (`v0.9.3-nightly.1`) are published as prereleases.

## 0.9.2 (2026-11-05)

- Right-clicking a chat tab no longer closes it. It opens a small menu with Rename and Delete.
  Delete asks for a second click; on your only tab it reads "Clear chat".
- Middle-click still closes a tab, like in a browser.

## 0.9.1 (2026-11-05)

wai writes your macros.

- Ask for a macro ("make me a mouseover heal macro", "fix my Polymorph macro") and wai creates it,
  or replaces the one with that name, keeping its icon. It also deletes macros when asked.
- New macros are character-specific unless they suit every character (`/reload`, emotes); wai is
  told to prefer character macros for class spells, pets, professions and gear.
- When your message mentions macros, wai sees your current ones (the ones you name first), so it
  edits the real thing.
- Changes asked for in combat save when combat ends. Over-long names (16) or bodies (255) are
  explained instead of saved.
- Replies show each macro as a small card with its text, which you can click to copy.
- Fix: a reply that starts with a hidden title no longer opens with a blank line.
- New addon file: restart WoW (not just `/reload`) after updating.

## 0.9.0 (2026-11-05)

Copy text from the chat.

- Click any message (yours, wai's, notes or errors) to select its text, then press Ctrl+C. You can
  also drag to select just part of it. Esc, or clicking back into the input, puts the message back.
- The copy is plain text: link colours and waypoint pins drop out, and item names keep their brackets.
- Links still work as before: clicking one never starts a selection.

## 0.8.0 (2026-11-05)

CLIProxyAPI support. Both agents can send their model calls through an API gateway.

- `wai proxy on` routes Claude and Codex through [CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI)
  at its default address (`http://127.0.0.1:8317`). Use `wai proxy <url>` for any other address, with
  or without `/v1`. `--key` sets the gateway's API key and `--model` picks the model both agents ask for.
  `wai proxy off` goes back to each CLI's own sign-in.
- Your own `~/.claude` and `~/.codex` configs stay as they are: wai passes the gateway to each CLI
  per run. It works for the background service too, which doesn't see your shell's environment.
- The key goes to the CLI through its environment, never on the command line, and a claude.ai login
  is never sent to the gateway.
- `wai status` checks that the gateway answers and accepts the key.

## 0.7.0 (2026-11-05)

Codex support. wai can now answer with Claude Code or OpenAI's Codex CLI.

- **Pick the agent** in `/settings` → General → Agent, or with `wai agent claude|codex` in a terminal.
  With no choice made, wai uses whichever CLI is installed (Claude first).
- **Switching mid-chat** keeps the conversation: each chat starts a new session with the new agent
  and hands it the recent messages. The bridge confirms the switch in chat, and refuses an agent
  that isn't installed.
- Codex gets everything Claude does: the wai skill on every prompt, web search, live activity
  ("Searching the web for ..."), reply markup, and UI modules (it may write only inside the addon
  folder).
- The window header says who's answering. `wai install` records where both CLIs live, and
  `wai status` checks both.
- Telemetry: a new `codex_error` event.

## 0.6.0 (2026-11-05)

Tab titles that keep up with the conversation.

- Claude names a chat with a short title ("Hunter leveling route") on its first reply, and again when
  the topic clearly changes. Background chats get retitled too.
- A name you give a tab yourself (double-click to rename) is never replaced.
- New titles fade in with a soft gold glow.
- Fix: names taken from a first message no longer end in a stray space.

## 0.5.0 (2026-11-05)

Opt-in, anonymous error reports. Off until you turn them on.

- **Consent:** wai asks once in game (Turn on / No thanks). Change it any time in `/settings` → Privacy,
  or with `wai telemetry on|off`.
- **What's sent:** an event type, a short detail with your character name, realm and home folder
  removed, the wai version, OS, client build and a random install id. Never chats or names. Full list
  in docs/TELEMETRY.md.
- **See what's sent** in Settings, and `wai telemetry show` in a terminal.
- **Collector:** `apps/telemetry`, a small Bun server that keeps only the documented fields. Point
  wai at it with `wai telemetry url <url>`; until then reports stay queued on your machine.
- Banners can now offer a second action.

## 0.4.0 (2026-11-05)

A minimap button.

- wai's portrait sits on the minimap ring. Left-click opens or closes the chat, right-click opens
  Settings, shift-right-click opens the Fun menu.
- Drag it anywhere around the ring; the spot is remembered.
- A small dot shows what wai is up to: pulsing blue while it works, gold when a reply is waiting.
- Hide it with **Minimap button** in `/settings`.

## 0.3.0 (2026-11-05)

A settings menu.

- **`/settings`** (or the new gear button in the chat header) opens a floating panel in wai's design,
  grouped into General, Windows and About.
- **Typing speed:** Instant, Fast or Normal, with a new segmented control.
- **Whisper replies:** turn off replies being posted to chat while the wai window is closed.
- **Killstreaks** on or off for this character (same switch as in `/fun`).
- **Reset window positions** puts every wai window back in its default spot.
- **About** shows the version and when the bridge was last heard from, with Check for updates and Help.
- CI uses `go-task/setup-task@v2` (Node 24).

## 0.2.0 (2026-11-05)

The repo now follows the syncfast monorepo template. No change in game beyond the version number.

- **Layout:** Bun workspaces: `apps/cli` (bridge and CLI), `apps/addon` (the WoW addon), and
  `tooling/typescript`, `tooling/oxfmt` and `tooling/oxlint` for shared presets. Versions are pinned
  in the root catalog.
- **Commands:** Task is the single entry point (`task ci`, `task build`, `task dev`, `task setup`,
  `task release:check`), with Turborepo running format, lint, typecheck and tests in every workspace.
- **Code quality:** oxfmt and oxlint (ultracite) across the CLI, which caught a variable shadowing the
  update function. TypeScript now runs with `noUncheckedIndexedAccess`.
- **Docs:** `AGENTS.md` (also `CLAUDE.md`) guides agents; the design guide moved to `docs/DESIGN.md`.
- **Fix:** `wai install` on macOS retries launchd registration while a previous registration is
  still unloading, instead of failing with "Input/output error".
- CI and releases run through a shared setup action and `actions/checkout@v5`.

## 0.1.0 (2026-11-05)

The `wai` CLI, with self-update. wai now ships as one standalone binary per platform (macOS arm64/x64,
Windows x64, Linux x64) carrying the bridge, the CLI and the addon.

- **Install:** `curl -fsSL …/install.sh | sh` (macOS/Linux) or `install.ps1` (Windows) downloads the
  binary for your machine, checks its SHA-256, installs it to `~/.local/bin` and runs `wai install`.
- **Commands:** `wai install`, `wai run`, `wai update` (`upgrade`), `wai status` (`doctor`), `wai logs [-f]`,
  `wai uninstall [--purge]`, `wai version`.
- **Self-update:** `wai update` replaces a managed install with the latest release after a checksum
  check, installs the new addon and restarts the bridge. It says when WoW needs a restart.
- **In game:** `/update` runs the update from the wai window and reports progress in the chat. The
  bridge checks for new releases daily and shows a banner with an Update button.
- **Video tools on demand:** yt-dlp and ffmpeg download into `~/.wai/bin` the first time they're needed.
- Includes everything built so far: reload-free chat with streaming and live activity, tabs,
  per-character memory, links and waypoints, combat context, alt-click asking, live UI modules,
  killstreaks, pixel video, TikTok mode and the Fun menu.
