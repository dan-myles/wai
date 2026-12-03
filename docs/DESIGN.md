# wai design language

Modern Warcraft: a UI that feels native in World of Warcraft without the medieval ornament. Think a
well-made modern unit frame: dark slate panels, thin gold lines, round portraits, Friz Quadrata for
titles, quiet motion. Everything is drawn from plain textures in `addon/theme.lua`; no Blizzard
frame templates, no other addons.

## Principles

1. **Native, not nostalgic.** Use WoW's visual vocabulary (gold, Friz Quadrata, quality colours, ringed portraits), skip parchment, filigree and bevels.
2. **Calm surfaces, gold accents.** Panels are dark and flat. Gold marks what matters: titles, the primary action, focus, borders.
3. **Readable first.** Display text is Friz Quadrata. Anything you read for more than a line is Geist.
4. **One system.** Every wai surface (chat window, waypoint arrow, quest-dialog button) uses `theme.lua` primitives. New UI adds a primitive there instead of one-off drawing.
5. **Quiet motion.** Short fades, pulsing dots for "working", a typewriter for streamed text. Nothing bounces.

## Colour

Defined in `T.C` (`theme.lua`).

| Token | Hex | Use |
|---|---|---|
| `bg` | `#0D1016` | Window background |
| `panel` | `#141922` | Cards, buttons, banners |
| `panelHover` | `#1A202B` | Hovered outline buttons |
| `inset` | `#090B0F` | Recessed fields (input, notes, portrait backs) |
| `line` | `#262C36` | Hairline borders on cards and inputs |
| `lineStrong` | `#39414E` | Stronger dividers |
| `gold` | `#FFD100` | Titles, names, hovered text (WoW's own gold) |
| `goldSoft` | `#C9A24B` | Primary buttons, rings, focus, the arrow |
| `goldDim` | `#8C6F3A` | Window border, section labels, faded dividers |
| `text` | `#ECE6D6` | Body text, a warm off-white |
| `muted` | `#9298A3` | Secondary text, hints |
| `subtle` | `#5F6672` | Placeholders, disabled text |
| `ink` | `#1A1206` | Text and icons on gold |
| `uncommon` | `#1EFF00` | Status: ready, arrived |
| `rare` | `#3FA0FF` | Status: thinking or writing; waypoint pins |
| `red` / `redBg` / `redLine` | `#FF5A5A` / `#220C0E` / `#6E2228` | Errors |

Your messages use your **class colour** at 20% over `panel`, with a 45% class-colour border.
Status colours borrow WoW's item-quality colours so they read instantly.
Link colours follow WoW: items by quality, spells `#71D5FF`, quests `#FFFF00`, NPC names `#FFD100`.

## Type

| Face | File | Use |
|---|---|---|
| Display | `Fonts\FRIZQT__.TTF` (Friz Quadrata) | Titles, names, buttons, status, section labels. Always with a 1px black drop shadow. |
| Regular | `media/Geist-Regular.ttf` | Message text, input, hints |
| Medium | `media/Geist-Medium.ttf` | Banner text |

Sizes: 17 empty-state title · 15 window title · 13 messages and input · 12 names, buttons, notes · 11 hints, small buttons · 10 status and uppercase section labels (`NEW CONVERSATION`, `ASKING ABOUT`).
Line spacing 3–4px on multi-line text.

## Shape and depth

- **Radius:** 10 window and cards · 8 notes, banners, chips, attachment bar · 6 small buttons · fully round for icon buttons, the send button and portraits.
- **Borders:** 1 physical pixel (`T.px()`), never thicker. The window border is `goldDim` at 85%. Cards use `line`.
- **Dividers:** `T.fadedLine`, a gold hairline that fades out at both ends. Never a hard full-width rule.
- **Shadow:** three stacked rounded rects at 35/16/7% black, spreading 4/8/12px (`T.panel`).
- **Depth:** the window gets a faint vertical gradient, and the header a 7% gold sheen falling from the top edge.
- **Portraits:** round art in a gold ring (`T.portrait`); wai's is the Arcane Intellect icon.

## Components

- **Window** (`ui.lua`): header (portrait, title, subtitle, New Chat, close), message list, banner, attachment bar, input, footer (hint, status dot, resize grip). Drag by the header, resize from the corner, Esc closes.
- **Messages:** yours are right-aligned class-tinted bubbles. wai's sit on a slate card beside a portrait, with the name in gold. Notes (command output) are inset cards with a dim gold border. Errors are red cards. New conversations are a centred uppercase label between faded lines.
- **Thinking:** three gold dots pulsing in sequence, followed by a softly pulsing activity line ("Searching the web for …"). The line also appears under a streaming reply while a tool runs.
- **Tabs:** a strip under the header. The active tab has gold Friz text, a 7% gold wash and a 2px `goldSoft` underline; inactive tabs are muted. A pulsing `rare` dot means working and a gold dot means unread. `+` adds a tab; double-click renames inline; right-click opens a small menu (a panel with Rename and a red Delete that asks for a second click, "Clear chat" on the last tab); middle-click closes. When wai retitles a tab, the new name fades in from 30% under a gold wash that settles over about 0.8s.
- **Killstreak:** a large gold count with a `KILLSTREAK` label that pops under the top of the screen. Chopper Gunner is a thermal-green tint, black vignette and rotating reticle. Nuke is a pulsing red vignette with a 120pt red countdown, ending in a white flash.
- **Buttons** (`T.button`): `gold` filled call to action with ink text; `outline` slate with a hairline that turns gold on hover; `ghost` text-only gold. Disabled buttons drop to `panel` and `subtle`.
- **Input:** recessed `inset` field. On focus the border turns `goldSoft` with a soft gold glow behind it. Round gold send button with an arrow.
- **Toggles** (`T.toggle`): a label (Geist 13, gold on hover) with an optional muted hint, and a 36×20 rounded track on the right. Off is an `inset` track, `line` border and muted knob. On is a `goldSoft` track with an `ink` knob that slides across.
- **Segmented control** (`T.segmented`): a label and hint on the left; on the right a 24px `inset` track with a hairline border holding pill segments in Geist Medium 11. The selected segment fills `goldSoft` with `ink` text; the others are muted and turn gold on hover.
- **Macro cards:** a macro in a reply renders on its own lines: "Macro Name (this character)" in dim gold, then each line of the body in muted grey. While it streams in, a single "Writing a macro…" line stands in for it.
- **Selecting text:** clicking a message (not a link) swaps its text for a read-only edit box in the same font and spot, fully highlighted in translucent gold; the footer hint turns into "Ctrl+C to copy · Esc when done". Links, colours and pins drop out of the copied text.
- **Settings window** (`settings.lua`, `/wai`, the gear in the chat header, right-click on the minimap button): one 860×620 window in the window chrome for all of wai and the wai UI, centred, dragged by its header, Esc closes. **Header:** the 40px ringed portrait, "Settings" in gold Friz 17 over a muted subtitle, a 7% gold sheen falling from the top, then a search field (a recessed `inset` box with a hairline and a drawn magnifier, its border and glass `goldSoft` while focused, a × to clear) and the close ×, over a faded gold rule. **Nav** (200px, scrolls when long): `WAI` and `INTERFACE` as `goldDim` Friz 10 caps, then pages in Friz 12, muted, `text` on hover with a 3.5% wash, the open page gold on a 7% wash with a 2px `goldSoft` bar on its left edge; hovering a page shows its one-line description. A vertical faded rule parts nav and content. **Content:** the page title in gold Friz 18 and its line in muted Geist 12, then sections: a `goldDim` caps label with a faded line running right, over a slate card (`panel` at 85%, `line` hairline, radius 10) holding the rows 16px in, split by `line` hairlines. Rows are the theme controls (toggle, segmented, slider, dropdown, swatch, the key picker), each with a one-line hint; actions are rows of equal outline buttons (tooltips on hover); Fun's "Try it" is a three-column grid. Switching pages fades the content in over 0.16s while it rises 6px into place. **Search** filters rows by label and hint across every page (a page's or section's name matches all of it); the nav keeps only pages with matches, each with its count in `goldSoft`, and nothing found shows a centred "Nothing matches" with a muted hint to ask wai. **Footer:** an 8px status dot (`uncommon` in touch, `goldSoft` stale, `subtle` before any contact), the version in gold Friz and the bridge's last contact in muted Geist; on the right "Esc closes" in `subtle` and an outline "Open the chat".
- **Minimap button:** a 32px wai portrait (gold ring, arcane icon) on the minimap ring. On hover the ring turns full `gold` and an 18% gold halo appears behind it. A 9px status dot at the top right pulses `rare` blue while wai works and holds `gold` when a reply is unread.
- **Banners:** one line plus an optional gold action and an optional ghost secondary action to its left (the privacy consent banner's "No thanks"). Tones: warn (gold), error (red), info (blue).
- **Attachment bar:** `ASKING ABOUT` label, item icon, the link, and a × to remove.
- **Suggestions:** a slate list above the input. The command name is gold Friz, the hint is muted and right-aligned, and the selected row gets an 8% gold wash.
- **World map** (`hud/worldmap`): the map is the window: a dark sheet nearly the size of the screen with a hairline and a shadow, the game's own art stitched into one world under a soft vignette. Everything over it is plain text or a glyph with a black shadow, never a pill or chip: the place you're pointing at in gold Friz 17 top left (its level range muted beside it, its continent `subtle` under it), coordinates muted bottom left, and, only while the cursor is on the map, the continents as plain text (the one you're on in off-white), the search field, "Layers" and × top right, and ⌖ + zoom − bottom right, muted and gold on hover. Zone names are off-white Friz 13 with a shadow (yours gold, cities `goldSoft` 11), fading in and out by how big the zone is on screen. Unexplored land is dimmed and a little desaturated. The quest log floats on the left: an 80% slate panel, its zones as goldDim Friz 10 headings over a faded rule, quests in Geist 12 with their level in difficulty colour, objectives muted (done ones `subtle`); a picked quest gets a 2px gold bar and a gold ring that pulses over its spot on the map for four seconds. You: a gold arrowhead in a gold ring on a dark disc with a soft halo. wai's waypoint: a `goldSoft` map pin whose halo breathes; places from chat are `rare` blue pins; quests are dark discs in a gold ring (`?` to turn in); party members are class-coloured dots. Zoom and pan ease out over about 0.2s; the window fades in as it opens.
- **Waypoint arrow** (`waypoint.lua`): a 58px dark disc in a gold ring with a gold arrowhead inside, on a faint gold halo. Place name in gold Friz and distance in muted Geist underneath. When you arrive, it turns `uncommon` green and fades out.
- **Character windows** (`hud/skins/character*.lua`): Blizzard's character sheet, spell book, talents, inspect and stable keep their buttons but lose every bit of parchment. Panes are slate split by vertical faded rules; the stats pane is a recessed `inset` card. Section labels are gold Friz over a faded rule, stat rows a muted Geist label and a Friz value on a 3.5% zebra. Mode tabs are slate tiles with a hairline, the selected one `goldSoft` with a 7% wash and a 2px bar on its inner edge. Gear slots have a quality hairline, their item level bottom-right in the quality colour, and the gear advisor's arrow top-left. Models stand on a recessed stage with a soft gold rise and a faded floor line. Bars are flat fills in an `inset` track (standing colours kept). Spells are cropped icons in a hairline (passives in a `goldDim` ring) with Friz names and muted rank text; talent trees sit on a recessed slate under ringed headers, each talent bordered by its state (gold maxed, green learnable, `goldSoft` partial, quiet when locked) and arrows turning `goldSoft` once met.
- **Damage meter** (`hud/meter`): no panel. A `goldDim` Friz 10 caps title (the mode) and a muted clock over a faded gold rule, then one line per player: a `subtle` rank, the name in Geist Medium (yours gold), the amount right-aligned and the per second muted beside it, over a 3px class-coloured bar on a 6% track with a bright tip. Pointing at it keeps that look: the title warms to `goldSoft` with a small caret, the fight's name appears on the right and three muted dots ease in at the end as the clock steps aside; no panel, no wash. Menus are square slate panels (`E.menu`) with a 2px `goldSoft` mark on the current pick. Bars glide, numbers count up, rows slide to a new rank, newcomers fade in from the right. Always visible; fading out of combat is an option.
- **Gear window** (`hud/gear/window.lua`, `views.lua`): the window chrome at 1010×660. Header: the class portrait in a gold ring, "Gear" in gold Friz 17 over a muted "Beast Mastery Hunter · level 34", and on the right the plan as compact outline pickers (spec, a `‹ Level 34 ›` stepper on an `inset` track whose number turns `rare` blue while you plan ahead, look-ahead), the search field, a `goldSoft` cog and the ×. Tabs as everywhere (gold Friz, 7% wash, 2px `goldSoft` bar). Panes split by a vertical faded rule: a 316px nav on the left, content on the right under a gold Friz 16 title and a muted line. Item rows are 38 tall: a subtle rank, the 28px icon in its quality hairline with an inner shade, the name in its quality colour over a muted source line, then `Lv 36` (`subtle`, `rare` blue when it's for later), the score, the gain in Friz (`uncommon` green, `rare` when later, `goldSoft` "Worn", `subtle` losses), what you own (`uncommon` "In bags", `goldSoft` "In bank") and the star (`starline` outline, filled `gold` when wished). Section headers are `goldDim` caps over a faded line with a muted count; quest headers keep their case in `goldSoft` and turn gold when they do something. The left slot column: icon, a caps slot label, the worn name in quality colour, a 3px meter of how close it is to the best (`goldDim` → `goldSoft` → `gold` at 97%) and the gain the best would bring. No pills: switches are the game's own art in a square hairline plus plain Geist 11 text (sources: the quest "!", a skull for dungeons, a dragon for raids, a map, an anvil, a coin, a PvP banner; options: a 14px check box with a gold tick), lit `goldSoft` with gold text when on, greyed and dim when off. Cards, pickers and the level stepper are square-cornered hairline boxes like the character sheet's. The character sheet's way in is a 30px helm icon in a `goldDim` hairline over the model, gold on hover. Empty lists say why in muted Geist 13 with a `subtle` hint. The wishlist card on screen is a transparent slate panel with a `goldDim` caps title.
- **Combat timeline** (`hud/timeline`): your cast and swings on one time axis, "now" at the left edge
  (a `goldDim` hairline) and time running right, so every bar ends where its thing lands and things
  that land together line up. The cast is a 10-tall `goldSoft` bar with the spell's name in Friz 11
  and the time left in muted Geist over it and its icon beside both; its end carries the spell queue
  window (a 16% white band) and latency (red), a bright edge, and a `goldSoft` hairline dropping
  through the swing lines. Swings are 4-tall lines under it (off-white main hand and Auto Shot, muted
  off hand), labelled `MH`, `OH`, `SHOT` or `WAND` in `subtle` Geist 8 in the left gutter, with a
  faint tick each second under them. Auto Shot's wind-up is amber, red when a cast will hold the
  shot, with a red mark where it lands instead. A landing swing pulses at the now line; a due swing
  breathes there; a finished cast flashes there in gold; an interrupted one turns red with
  "Interrupted" and fades. Out-of-range lines dim and their label turns red. The width eases to fit
  the slowest weapon or the cast; the whole thing fades out a moment after you stop.
- **Loot** (`hud/misc`): no loot window. The feed is text on the world right of the cluster: per line a soft black wash fading right, a 2px quality line on the left (green and up), a `goldSoft` "+", a 20px icon in its quality hairline, the name in Friz 13 in its quality colour, "×5" muted, then a Geist 11 detail ("Quest item" in quest yellow, "Won · Need 87" in `goldSoft`, "Brannock · Need 87" for others' wins, which swap the "+" for a die). Lines slide in from the left over 0.28s, newer push older up, and after a few seconds each floats 18px up as it fades over 0.7s; more of the same item flashes its count gold. What auto loot leaves sits under the lines in a small 78% slate strip: `LOOT` in `goldDim` caps, "Click to take", an x, and 34px icon slots. Roll cards are 330×58 slate cards with a quality line down the left, a 40px icon, the name in Friz 13, "Bind on pickup · 41s" muted, a 2px bar draining along the foot (red in the last fifth) and 26px round buttons: an `inset` disc in a hairline ring with a white glyph (die, coins, sparkle, x) that takes its colour on hover (gold; `rare` for Disenchant, red for Pass) with a soft halo; the pick fills with that colour and an ink glyph.
- **Tooltips** (`T.tooltip`): gold title, muted wrapped lines.
- **Game tooltips** (`hud/tooltip`, with the wai UI on): a neutral slate panel that lifts a touch toward the top, a `line` hairline and a soft shadow; never a class-tinted frame. Units: the name in its class or reaction colour (the only class colour on the tooltip), `<Guild>` in a soft green, then "Level 34 Night Elf Druid" with only "Level 34" in its difficulty colour (Elite in `goldSoft`), Blizzard's repeated class, faction and PvP lines gone, and "Targeting name" (muted label, coloured name) only when it's someone else: "Targeting you" is red from an enemy, `goldSoft` from a friend. A 3px health bar lies flush along the inside of the bottom edge under a hairline, always health green. Items: the border in the quality colour, the icon beside the name and "iLvl 34" on the right of the name line; the gear advisor's line follows Blizzard's. Tooltips open at a fixed spot on the right edge, above the damage meter (a mover), or optionally at the cursor. Blizzard's redundant lines are dropped with a line pre-call so they leave no empty row.
- **Social windows** (`hud/skins/social.lua`: friends, Who, ignore, guild and communities, group finder, PvP, ready check, calendar, channels): Blizzard's windows in the window chrome with every piece of their art gone. List rows are flat: no plate, a 6% gold wash on hover, a `line` hairline under each, a selected row as a 10% gold wash with a 2px `goldSoft` left edge. A friend's status is an 8px dot (`uncommon` online, `gold` away, `red` busy, dim `subtle` offline) and their name takes their class colour (`subtle` when offline). Section breaks (the offline friends, channel groups, friend requests) are `goldDim` Friz 10 caps between faded gold lines. Small icon buttons (invite, month arrows, maximise) are round slate discs in a hairline ring with a `goldSoft` glyph, gold on hover. Side tabs are hairline boxes that turn `goldSoft` when selected. The calendar is a grid of slate cells on the dark ground, today in a `goldSoft` hairline. Windows fade in over 0.15s.
- **Quest windows** (`hud/skins/quest*.lua`: the quest dialog, gossip, the quest log beside Blizzard's map and its popup, books and letters, charters, the guild registrar, the flight map): the window chrome with the text on a `panel` slate card with a `line` hairline, never parchment. Quest titles are gold Friz 15, section headings gold Friz 13 over a short faded rule, prose Geist 13 off-white with 3px leading, hints muted Geist 12; objectives off-white while open, `subtle` once done. The call to action (Accept, Continue, Complete Quest, Sign, Purchase) is a filled `goldSoft` button with ink Friz; the way out (Decline, Goodbye, Cancel) an outline; Abandon turns red on hover. Rewards are tiles: a hairline round the row, the cropped icon in its quality colour, the name in Geist in the same colour (common stays off-white); hover lifts the hairline to `goldDim`, the chosen reward gets a `goldSoft` frame on a `goldDeep` fill, and the gear advisor's marks sit on top. Gossip options and greeting quests are rows with a 7% gold wash and a 2px `goldSoft` bar on hover, their icon on a dark disc in a dim gold ring. "Ask wai" is an outline pill with wai's ringed portrait in the dialog's title bar. In the quest log, zone headers are gold over a faded rule and quest titles keep their difficulty colours. Book pages are Geist on the card with chapter titles in gold Friz and `goldSoft` ‹ › chevrons. The flight map keeps its art inside a hairline.
- **Commerce windows** (`hud/skins/commerce*.lua`: merchant, mail, trade, auction house, trainer, professions, banks): grids are cards, lists are rows. A merchant's wares and the trade slots are slate cards with a hairline that turns `goldDim` on hover, the icon cropped in its quality hairline, the name in its quality colour (Geist 11) and the price in Geist beside Blizzard's coin glyphs; a ware you can't use or afford sits on a `redBg` card with a `redLine` hairline. The inbox, auction results, categories, trainer skills and recipes are flat rows with a `line` hairline, a 6% gold wash on hover and the selected row as a 10% wash with a 2px `goldSoft` left edge; recipe categories are `goldDim` Friz 11 over a dim gold rule. Unread mail has its sender in gold Friz, read mail is muted. Letters, item lists and buy/sell panes are recessed `inset` panels; stationery is gone. Each window's main action (Buy, Buyout, Post, Send, Trade, Train, Create) is the gold button. Repair, sell-junk and guild bank tab buttons keep Blizzard's icon in a recessed square. When a trade side accepts, its slots get an `uncommon` hairline instead of Blizzard's glow.
- **Fishing panel** (`fishing.lua`): a 240px standard panel, right of centre by default and draggable. `FISHING MODE` in gold Friz and a ×; "Fishing 142 / 150" in 13pt Friz with the gear and lure bonus muted beside it, over a 2px `goldSoft` progress line on a `line` track; muted lines for catches since the last point and the lure timer (`goldSoft`) with the pole (red when none). Under a faded gold divider, the subzone and zone as a 10pt `goldDim` label with the zone's skill range right-aligned (muted when every catch lands, `goldSoft` when some get away, red "NEEDS 55" below the minimum), then up to five fish caught here this session with count and share right-aligned; when there's nothing yet, what was caught here before. A second divider holds the session line (catches · casts · active time · per hour) and a ghost "New session" button. It only informs: no buttons that fish.
- **Video player:** a standard panel with the title in gold Friz, a ×, a 5-unit block grid and a 2px gold progress bar on a `line` track. Click the picture to pause. In TikTok mode it docks 12px to the right of the chat window with a pulsing red `LIVE` tag, 15pt Friz captions with a heavy shadow over the lower third, and stream chat bottom-left with names in bright neon colours.
- **UI modules** that Claude builds use these same primitives; module code gets `theme.lua` as `wai.theme`.

## Motion

- Windows and the arrow fade in over 0.12–0.2s.
- Streamed text types at 90 characters per second, speeding up to catch up so it never lags the stream.
- "Working" states pulse; idle states stay still.

## Copy

Short, warm, a little in-world ("Well met, adventurer"), never cute. Commands and hints are plain imperatives ("Set a waypoint arrow"). Error copy says what to do next ("Is the bridge running?").

## Assets

All in `addon/media`, generated as 32-bit TGA (white, tinted in game, except `pin.tga`, which is pre-coloured `rare` blue):
`circle.tga` (rounded corners, dots, masks), `ring.tga` (portrait rings), `arrow.tga` (send), `nav.tga` (waypoint arrowhead), `pin.tga` (inline waypoint pin). The world map's are in `hud/worldmap/media` (`tools/worldmap_media.lua`): `marker.tga` (map pin, anchored by its tip), `glow.tga` (soft halo), `vignette.tga` (dark edges and corners). Fonts: Geist (OFL, `LICENSE-Geist.txt`).
The loot glyphs are in `hud/misc/media` (`tools/loot_media.lua`): `need.tga`, `greed.tga`, `disenchant.tga`, `pass.tga`.
New addon files and textures only load after a full client restart.
