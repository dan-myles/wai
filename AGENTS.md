# wai Agents.md

wai puts Claude (or Codex) inside World of Warcraft: Forever as a native addon. A Bun bridge talks to the
game through files only: a live link over helper addons' enabled states in AddOns.txt, plus
load-on-demand slot addons for UI modules and video. See README.md for how it works and
docs/DESIGN.md for the visual language.

## Workspace Rules

- Bun workspaces: `apps/*` are products, `tooling/*` are shared configs. Apps may depend on
  tooling, never the other way around.
  - `apps/cli` (`@wai/cli`): the bridge and the `wai` CLI, compiled to one binary per platform.
  - `apps/addon` (`@wai/addon`): the WoW addon in Lua 5.1, plus its headless test suite.
  - `apps/telemetry` (`@wai/telemetry`): the collector for opt-in error reports (docs/TELEMETRY.md).
  - `tooling/typescript`, `tooling/oxfmt`, `tooling/oxlint`: the presets every TypeScript workspace extends.
- Never install dependencies in the repo root; install in the target workspace. Turborepo is the
  only root dependency. Shared versions live in the root `package.json` catalog (`"catalog:"`).
- Every TypeScript workspace ships a `tsconfig.json` extending a `@wai/tsconfig` preset; its
  `typecheck` script runs `tsc` against it. Don't pass compiler options on the command line.
- Never edit `tsconfig*.json` files unless explicitly requested.

## Architecture

- **The link (both ways, live):** 1024 `wai_upNNNN` and 1024 `wai_dnNNNN` helper addons are bit
  lanes. The addon sets its lane with `EnableAddOn`/`DisableAddOn` + `SaveAddOns()` (which rewrites
  the character's AddOns.txt) and reads the bridge's with `ResetAddOns()`. One frame per lane, each
  with a seq and an ack of the other lane: stop-and-wait both ways. Frame layout and lane sizes must
  match between `apps/addon/link.lua` and `apps/cli/src/link.ts`; `link.test.ts` runs both against
  one file. Messages down are Lua table literals of what changed (`sync.ts`), deflated when the
  client can inflate. Never call `ResetAddOns`/`SaveAddOns` while the AddOns list is open.
- **Bulk (bridge to game):** 40 UI module slots and 200 video slots, load-on-demand addons the bridge
  rewrites; loading one reads it from disk live. Pool sizes are mirrored in `apps/cli/src/files.ts`
  and the addon.
- WoW only sees files that existed at launch and caches textures, so anything new the game must
  load has to be a pre-created file. New addon files need a full client restart.
- The client has secret values: guard unit data with `issecretvalue` + `pcall` (see `context.lua`).
  The combat log is closed to addons; use `C_DamageMeter` and `C_DeathRecap`.
- Agents live in `apps/cli/src/agent.ts` (shared), `claude.ts` and `codex.ts`; each chat's session
  belongs to one agent. An optional gateway (`wai proxy`, e.g. CLIProxyAPI) is passed to each CLI per
  run through flags and env, never by editing the player's own CLI configs. The agent's capabilities live in
  `apps/cli/SKILL.md`, injected into every prompt. `wai mcp` (`mcp.ts`, `wowhead.ts`, `curseforge.ts`,
  `everloot.ts`) is attached to every run the same way (Claude's `--mcp-config`, Codex's
  `-c mcp_servers.*`); its tools must stay read-only and marked so, or Codex refuses them. Its `game`
  tool posts to the bridge's local endpoint (`--game`, index.ts), which asks the addon over the link;
  `query.lua` answers from `training.lua` (WhatsTraining's Forever tables, kept verbatim) and, when
  installed, Questie's `LibQuestieDB`. Reply markup
  (`[[item:..]]`, `[[setway:..]]`, `[[remember:..]]`...) is rendered and acted on by `links.lua` and `wai.lua`.
- Game context (`context.lua` -> `apps/cli/src/context.ts`) must fit one message: slow fields are
  remembered by the bridge and sent only on change, keyed to the bridge's `ctxEpoch`; the rest are
  budgeted per field.
- **The wai UI (`apps/addon/hud/`):** an ElvUI-style interface replacement, off until the player turns
  it on. `hud/core/engine.lua` owns modules, profiles (sparse diffs in `WaiDB.hud`), the combat queue
  and option paths (`E.set` validates against defaults and option rows); `movers.lua` places
  everything; `layout.lua` is the agent's side (`[[layout:...]]`, the `layout` game query). Each part
  is a module in `hud/<part>/` listed by its `<part>.xml`. Read docs/HUD.md before touching it and
  docs/FOREVER-API.md for the client (secret values; no restricted snippets, so reuse Blizzard's
  secure action buttons). `test/ui.lua` runs the UI suites against `test/wow.lua` and scans for
  secret misuse the stub can't catch.
- Telemetry is opt-in and anonymous. Never add a field to reports without updating
  docs/TELEMETRY.md and the collector's schema, and never send chat text or names.
- Agents may only read wowhead.com and curseforge.com (`SOURCES` in `agent.ts`): Claude through
  `--allowedTools WebFetch(domain:...)` with WebSearch disallowed, Codex through
  `tools.web_search.allowed_domains`. Everloot is reached only through `everloot.ts`, which allows its
  Forever-specific tools and pins `version`/`game` to Forever. Facts come from the game first
  (`context.lua`, the `game` tool), then Wowhead, then Everloot; `verify.ts` checks every finished reply.
- Addons install from CurseForge only, and only after the player clicks an Install link
  (`curseforge.ts`); never from other sites, and never over wai's own folders.
- Never write anything that automates gameplay. wai reads state, shows information and builds UI.

## Code Standards

- TypeScript with strict mode and `noUncheckedIndexedAccess`. Do not use `any`.
- Prefer named imports and named exports; avoid default function exports.
- Prefer early returns over nested `if`s, and single-word names.
- Comments explain why: ownership, ordering, failure behavior, client quirks. Don't narrate statements.
- The CLI's `oxlint.config.ts` turns off a few ultracite rules for its codecs and ordered IO, each
  with a reason. Don't add exemptions without one; fix the code instead.
- Lua: one `local _, ns = ...` namespace per file, `ns.core.guard` around every handler (Lua
  errors are hidden in game), and the `theme.lua` primitives for anything visual.

## Workflow

- Task is the entry point: `task install`, `task ci` (format, lint, typecheck, test via
  Turborepo), `task ci:fix`, `task build`, `task dev`, `task setup`, `task status`.
- `task ci` needs `luajit` for the addon tests. Before committing, run `task ci:fix` then `task ci`.
- Releases: bump `apps/cli/package.json` and `apps/addon/wai.toc`, add a `CHANGELOG.md` section,
  run `task release:check VERSION=x.y.z`, then push a `vx.y.z` tag. GitHub Actions builds every
  platform and publishes the release; `wai update` picks it up. Each release bumps the patch number
  (0.9.0, 0.9.1, 0.9.2...). Nightlies are prereleases of the next patch (`v0.9.3-nightly.1`,
  `-nightly.2`...): same steps, and only players on the nightly track get them.
- Never open WoW from automation. Verify game-facing changes with the headless addon suite, then
  in game (below) when the player has it open.
- Use conventional commits, with scopes when they add clarity.
- Never add `Co-authored-by` trailers for AI tools, assistants, bots, or model vendors unless explicitly requested.
- Ideas not being worked on go in `PARKING_LOT.md`.

## Verifying in game

`wai dev` (`apps/cli/src/dev.ts`; `task dev:shot`, `task dev:reload`, `task dev:errors`) checks UI work
in the running client. The bridge asks the addon over the link; the addon only acts while the player
has **dev mode** on (`/wai` → Developer → Dev mode, off by default) and never in combat (wai waits).

- `wai dev shot [--region bottom|top|left|right|center|top-left|...] [--crop x,y,w,h] [--scale f] [--max px]`
  takes the game's own `Screenshot()`, crops and downscales it, writes a PNG to `~/.wai/shots/`,
  prints its path and deletes the original from the player's Screenshots folder. Read the PNG.
  Crops keep full detail (`--region bottom` for the bar cluster, `--crop 0.4,0.6,0.2,0.4` to zoom).
- `wai dev reload [--shot ...]` reloads the UI (`ReloadUI()` in the addon), waits for the link's
  hello, then optionally shoots. With dev mode off it waits for the player's own `/reload`. New files
  (Lua, XML, textures) need a full client restart, which only the player does; it says so.
- `wai dev open <window> [--shot ...]` opens one window from a fixed list: Blizzard's (character,
  reputation, skills, honor, spellbook, talents, questlog, friends, guild, lfg, pvp, macros, keybinds,
  settings, addons, gamemenu, calendar, achievements, dressup, bags, map) and wai's settings
  (`waisettings` on Chat & agent, `waiui` on Interface > General) the gear window (`waigear`, `waigeardungeons`, `waigearquests`) and wai's map on Elwynn (`waimap`; `waimapdeep`
  zooms to street level), with Blizzard's own
  toggles, closing other panels first; `wai dev close` closes them. NPC windows (merchant, mail,
  trainer, bank, auction) need the NPC, so they can't be opened this way. `addons` opens only with
  `--shot` and closes after (the link pauses while it's open). Opening panels from addon code can
  taint them: `wai dev reload` when done.
- `wai dev errors [--all]` lists this client run's Lua errors and blocked actions that mention wai
  (`WTF/SavedVariables/Blizzard_Console.lua`, written on reload and logout; plus `Logs/FrameXML.log`).
  The loop: change, `wai dev reload --shot`, Read the PNG, `wai dev errors`.
- Agents share one client: every `wai dev` command holds `~/.wai/dev.lock` for its whole run, and
  others wait their turn ("Waiting for another agent's dev command…", `--lock-wait <s>`, default
  600). A holder that died or hangs (untouched for 30s) is taken over. To keep a sequence together,
  run it under one lock: `wai dev run -- sh -c "wai dev open character && wai dev reload --shot"`.
- Still never launch WoW, never send it input (keys, clicks, AppleScript) and never capture the
  desktop. The bridge only sends fixed actions and window names, never Lua.

## Tech Debt

- Remove tech debt when it's safe. When relocating or replacing code, delete the original in the
  same change. If removal is unsafe, surface it instead of leaving it silently.

<!-- BEGIN:turborepo-agent-rules -->

# This is NOT the Turborepo you know

Turborepo configuration, task behavior, and CLI commands can vary between installed versions and may differ from your training data. Resolve the `turbo` package from this file's directory or relevant workspace; in monorepos, it may not be visible from the repository root. For example, run `node -p "require.resolve('turbo/package.json')"` from a workspace that depends on `turbo`.

Read `docs/README.md` inside that installed package first, then read the relevant pages from its `docs/` directory before changing Turborepo configuration or commands. Heed deprecation notices. These bundled docs match the installed package version and are available without network access.

This block is written and re-added by `turbo` before repository-scoped commands when an AI agent is detected. In the Turborepo source repository, its template is defined in `crates/turborepo-cli/src/cli/agent_guidance.rs`. Removing the managed block while updates are enabled means a later qualifying invocation will add it again. Set `"agentGuidance": false` in the root `turbo.json` or `turbo.jsonc` to opt out; this does not remove an existing block. Keep the block committed with your work to avoid an uncommitted change on the next agent invocation.
<!-- END:turborepo-agent-rules -->
