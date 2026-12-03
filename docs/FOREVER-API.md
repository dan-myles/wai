# WoW: Forever UI API notes

Forever ("Camelot", client 1.60.x, `## Interface: 16001`) is Classic-era content on the Midnight
(12.x) engine: retail-style frames and mixins, and **secret values**. These notes come from reading
Forever-compatible addons (EnhanceQoL, Plater, Bagnon) on 2026-12-02. Use them when building the wai
UI (`apps/addon/hud/`), and verify anything marked "no evidence" defensively (`pcall`, existence checks).

Short names: UF = EnhanceQoLUnitFrames, EQ = EnhanceQoL, RB = EnhanceQoLResourceBars,
CP = EnhanceQoLCooldownPanels, BG = EnhanceQoLBags, TT = EnhanceQoLTooltip, MV = EnhanceQoLMover,
CS = EnhanceQoLChatSocial, PL = Plater, DF = Plater's DetailsFramework.

Forever's own Blizzard UI is the `Camelot` flavour in Blizzard's shipped interface code (mirrored at
github.com/Gethe/wow-ui-source): each addon's TOC loads `[Game]` files with `[AllowLoadGameType camelot]`,
e.g. `Blizzard_UIPanels_Game/Camelot/CharacterFrame.xml` (side mode tabs, left and right panes, a stats
ScrollBox) and `Blizzard_PlayerSpells/Camelot` (the spell book and the classic trees on the trait frame).
Read those before skinning a window; the Mainline files are often not what Forever runs.

## Rules of thumb

- A secret can't be compared, used in arithmetic, measured or used as a table key. It *can* be
  passed to widget APIs (`StatusBar:SetValue/SetMinMaxValues`, `FontString:SetText`,
  `Cooldown:SetCooldownFromDurationObject`, `SetTimerDuration`, `*FromBoolean`) and to Blizzard
  formatters (`AbbreviateNumbers`, `BreakUpLargeNumbers`, `C_StringUtil.*`), which return secret
  strings you can concatenate with `..` and `SetText`.
- Secret booleans: either pass to a `*FromBoolean` API (`SetAlphaFromBoolean`,
  `SetVertexColorFromBoolean`, `C_CurveUtil.EvaluateColorValueFromBoolean`) or treat as nil:
  `if issecretvalue(x) then x = nil end`.
- Predicates: `issecretvalue(v)`, `issecrettable(t)`, `canaccessvalue(v)`,
  `C_Secrets.ShouldAurasBeSecret()`, `C_Secrets.ShouldUnitIdentityBeSecret(unit)`.
- **No restricted snippet compiler** (`loadstring_untainted` missing): secure snippets
  (`SecureHandlerStateTemplate` `_onstate-*`, `SecureHandlerWrapScript`, `Execute`) can't be relied
  on. Prefer Blizzard's own secure frames (action buttons page themselves) and plain attributes.
  Group header `initialConfigFunction` snippets: no evidence either way.
- Frame geometry can be secret on some frames (`GetAlpha`, aura icon `GetHeight`): check first.
- `UnitName(unit)` returns `name, surname` (not realm).
- No specializations: fall back to class.

## Health and power

```lua
local cur, max = UnitHealth(u), UnitHealthMax(u)          -- may be secret
bar:SetMinMaxValues(0, issecretvalue(max) and max or math.max(max, 1))
bar:SetValue(cur, Enum.StatusBarInterpolation.ExponentialEaseOut) -- or .Immediate
local pct = UnitHealthPercent(u, true, CurveConstants.ScaleTo100)  -- secret 0-100
local ppct = UnitPowerPercent(u, powerType, false, CurveConstants.ScaleTo100)
```
- Colour by percent without comparing: `local c = C_CurveUtil.CreateColorCurve(); c:SetType(Enum.LuaCurveType.Linear)`;
  `c:AddPoint(1, CreateColor(...)); c:AddPoint(0.2, CreateColor(...))`; `UnitHealthPercent(u, true, c):GetRGBA()`.
  Number curves: `C_CurveUtil.CreateCurve()` + `AddPoint(x, n)`.
- Text: `AbbreviateNumbers(UnitHealth(u)) .. " / " .. AbbreviateNumbers(UnitHealthMax(u))`;
  percent `C_StringUtil.RoundToNearestString(pct) .. "%"`; deficit `"-" .. AbbreviateNumbers(UnitHealthMissing(u))`;
  optional parts `C_StringUtil.WrapString(secret, " (", ")")`. `SetFormattedText` with secrets: no evidence (avoid).
  Plater does use `string.format("%s", secretString)`.
- Heal prediction: `local calc = CreateUnitHealPredictionCalculator(); UnitGetDetailedHealPrediction(u, "player", calc)`,
  then `calc:GetIncomingHeals()`, `calc:GetTotalDamageAbsorbs()` (secret, straight into `SetValue`). Fallback `UnitGetIncomingHeals(u)`.
- `UnitIsDead/Ghost/Connected/AFK/DND` may be secret: nil them.
- Class colour for a secret class token: `C_ClassColor.GetClassColor(class):GetRGBA()` (don't index `RAID_CLASS_COLORS` with it).
- Reaction: `UnitReaction(u, "player")` / `UnitSelectionType(u)` may be secret; fall back to `UnitCanAttack`, `UnitIsEnemy`, `UnitIsFriend`.
- Tapped: `UnitIsTapDenied(u) and not UnitPlayerControlled(u)`. Threat: `UnitThreatSituation(u)` may be secret (hide the indicator).
- Events: `UNIT_HEALTH UNIT_MAXHEALTH UNIT_MAX_HEALTH_MODIFIERS_CHANGED UNIT_HEAL_PREDICTION UNIT_ABSORB_AMOUNT_CHANGED UNIT_POWER_UPDATE UNIT_POWER_FREQUENT UNIT_MAXPOWER UNIT_DISPLAYPOWER UNIT_THREAT_SITUATION_UPDATE UNIT_FLAGS UNIT_CONNECTION UNIT_FACTION`.

## Cast bars

- `UnitCastingInfo(u)` -> `name, text, texture, startMS, endMS, isTradeSkill, castGUID, notInterruptible, spellId`;
  `UnitChannelInfo(u)` -> `name, text, texture, startMS, endMS, isTradeSkill, notInterruptible, spellId`. Times and
  `notInterruptible` may be secret.
- Drive the bar with a duration object:
  ```lua
  local d = channel and UnitChannelDuration(u) or UnitCastingDuration(u)
  bar:SetTimerDuration(d, Enum.StatusBarInterpolation.Immediate,
    channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
  ```
- Time text without OnUpdate: `local b = C_DurationUtil.CreateDurationTextBinding(); b:SetFontString(fs); b:SetDuration(d); b:SetUpdateInterval(0.1)`;
  formatter `C_StringUtil.CreateNumericRuleFormatter()` with
  `SetBreakpoints({ { threshold = 0, step = 0.1, rounding = Enum.NumericRuleFormatRounding.Nearest, format = "%.1f" } })`, `b:SetFormatter(f); b:SetEnabled(true)`.
  Guard every call. `d:GetRemainingDuration()` is secret.
- Shield for uninterruptible: `shield:SetAlphaFromBoolean(notInterruptible, 1, 0)`, `tex:SetVertexColorFromBoolean(notInterruptible, colorIfTrue, colorIfFalse)`.
- Events: `UNIT_SPELLCAST_START STOP FAILED INTERRUPTED DELAYED INTERRUPTIBLE NOT_INTERRUPTIBLE CHANNEL_START CHANNEL_STOP CHANNEL_UPDATE`.

## Auras

- `C_Secrets.ShouldAurasBeSecret()`; `UNIT_AURA_BLOCKED` fires when hidden.
- **Reading aura data from addon code errors in combat**: `GetAuraDataByIndex()` (and the other
  getters) raise "Auras cannot be accessed when secret while tainted". Display auras through the
  native `AuraContainer` instead (below): the client picks, sorts and fills every button. Plates use
  one per Blizzard plate and re-point it with `SetUnit("nameplateN")`; creating containers and
  `SetUnit` work in combat, `LoadAddOn("Blizzard_AuraContainer")` is done at login.
- Scan: `local slots = { C_UnitAuras.GetAuraSlots(unit, filter, max) }` (index 1 is the continuation token; data from 2)
  then `C_UnitAuras.GetAuraDataBySlot(unit, slot)`. Or `C_UnitAuras.GetUnitAuras(unit, "HARMFUL", max, Enum.UnitAuraSortRule.Expiration)`.
- `UNIT_AURA` updateInfo: `isFullUpdate`, `addedAuras`, `updatedAuraInstanceIDs`, `removedAuraInstanceIDs`.
- Filter test: `not C_UnitAuras.IsAuraFilteredOutByInstanceID(unit, id, "HARMFUL|PLAYER")`. Filters: `HELPFUL`, `HELPFUL|PLAYER`,
  `HELPFUL|RAID`, `HARMFUL`, `HARMFUL|PLAYER`, `HARMFUL|RAID`, `HARMFUL|RAID_PLAYER_DISPELLABLE`, `HARMFUL|CROWD_CONTROL`,
  `HARMFUL|IMPORTANT`, `HELPFUL|BIG_DEFENSIVE` (immunities and major defensives, any unit).
- Secret fields: `applications`, `dispelName`, `canActivePlayerDispel`, `duration`, `expirationTime`, `points`, `isDebuff`.
  Readable: `isHelpful`, `isHarmful`, `isRaid`, `isFromPlayerOrPlayerPet`, `isNameplateOnly`, `icon`, `spellId`, `auraInstanceID`.
- Swirl: `cd:SetCooldownFromDurationObject(C_UnitAuras.GetAuraDuration(unit, id))`; countdown numbers via `cd:SetHideCountdownNumbers(false)`.
- Stacks: `count:SetText(C_UnitAuras.GetAuraApplicationDisplayCount(unit, id, 2, 1000))` (4th arg required).
- Dispel colour: step colour curve keyed 0 none, 1 Magic, 2 Curse, 3 Disease, 4 Poison, 5 Bleed;
  `C_UnitAuras.GetAuraDispelTypeColor(unit, id, curve):GetRGBA()`.
- Blizzard's native container: `C_AddOns.LoadAddOn("Blizzard_AuraContainer")`, `CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")`,
  `SetUnit`, `AddAuraGroup(key, filter, { maxFrameCount, sortMethod, sortDirection, layout, initializeFrame, candidateFilters })`, `SetEnabled(true)`.
  `candidateFilters` narrows a group by readable flags: `{ isFromPlayerOrPlayerPet = false }`, `{ isBossAura = true }`,
  `{ includeSpellIDs = {...} }`. Several groups share one container's flow in `layout.layoutIndex` order.
  AuraButtons are access-restricted right after `initializeFrame` returns: style them there (size, mouse,
  icon/cooldown/count regions, `AddDispelTypeTexture`), and build a new container to restyle.
- Player buffs: nobody uses `SecureAuraHeaderTemplate`; `BuffFrame` / `DebuffFrame` exist (retail style).

## Nameplates

- Events `NAME_PLATE_CREATED`, `NAME_PLATE_UNIT_ADDED`, `FORBIDDEN_NAME_PLATE_UNIT_ADDED`, `NAME_PLATE_UNIT_REMOVED`;
  `C_NamePlate.GetNamePlateForUnit(unit)`, `C_NamePlate.GetNamePlates()`.
- Hide Blizzard's: hook `plate.UnitFrame:Show`; if protected `ClearAllPoints(); SetParent(nil)`, else `Hide()`.
- Per plate: `C_NamePlateManager.SetNamePlateSimplified(unit, false)`; hit-test via `plate:CanChangeHitTestPoints()`,
  `ClearAllHitTestPoints()`, `SetAllHitTestPoints(frame)`. Size `C_NamePlate.SetNamePlateSize(w, h)`.
- CVars that matter: `nameplateStackingTypes`, `nameplateSimplifiedTypes`, `nameplateShowFriendlyPlayers*`,
  `nameplateShowOffscreen`. Legacy scale/motion/inset CVars are ignored.
- Level `UnitLevel` (plain; -1 = "??"), colour `GetCreatureDifficultyColor`/`GetRelativeDifficultyColor`; `UnitClassification`.
- Secret target/focus states: treat as false.
- Floating unit names (not plates) are `UnitName*` CVars: `UnitNameOwn`, `UnitNameNPC`,
  `UnitNameFriendly{Player,Pet,Guardian,Minion,Totem}Name`, `UnitNameEnemy*Name`. `UnitNameFocused`
  forces the target's floating name on regardless (large, with the "<Owner's Pet>" title; also
  corpses), so it's what shows a giant name over a targeted pet in a dungeon.
- Friendly plates are forbidden inside instances (`FORBIDDEN_NAME_PLATE_UNIT_ADDED`): the client
  draws its own name-only plates for party members there; addons can't style them. The
  `nameplateShowOnlyNameForFriendlyPlayerUnits` CVar keeps them names only.

## Action bars

- Forever's buttons are retail mixin buttons (`ActionBarActionButtonMixin`, `ActionButton_UpdateRangeIndicator`).
  Bars: `MainMenuBar` or `MainActionBar`, `MultiBarBottomLeft/BottomRight/Right/Left`, `MultiBar5-7`, `PetActionBar`
  (or `PetActionBarFrame`), `StanceBar` (or `StanceBarFrame`); buttons `ActionButtonN`, `<Bar>ButtonN`,
  `PetActionButtonN`, `StanceButtonN`; `MicroMenu`, `BagsBar`, `MainMenuBarVehicleLeaveButton`.
- Nobody builds their own action buttons on Forever. Reusing Blizzard's (they page, cooldown, range-check
  and bind themselves) is the safe route; hiding is done with alpha/state drivers, not reparenting, in EQoL.
- Spell cooldowns: `C_Spell.GetSpellCooldownDuration(id)` -> duration object for `SetCooldownFromDurationObject`.
  `C_Spell.GetSpellCooldown` fields may be secret. Range: `C_Spell.EnableSpellRangeCheck` + `SPELL_RANGE_CHECK_UPDATE`.
- Cooldown text: Blizzard countdown numbers, `cd:SetCountdownFormatter(formatter)`, `SetCountdownMillisecondsThreshold`.

## Unit frames

- `CreateFrame("Button", name, parent, "SecureUnitButtonTemplate,PingableUnitFrameTemplate")`; attributes
  `unit`, `*type1 = "target"`, `*type2 = "togglemenu"`; `RegisterUnitWatch(frame)` or `RegisterStateDriver(frame, "visibility", cond)`.
  Optional: `frame:SetRolesets("unitFrames")`, `ClickCastFrames[frame] = true`.
- Group headers: `SecureGroupHeaderTemplate` with `showParty showRaid showPlayer showSolo groupBy groupingOrder groupFilter sortMethod
  unitsPerColumn maxColumns point xOffset yOffset columnSpacing columnAnchorPoint template initialConfigFunction`;
  visibility `RegisterStateDriver(header, "visibility", "[group:raid] hide; [group:party] show; hide")`.
- Hide Blizzard: `UnregisterAllEvents()`, `Hide()`, `SetParent(hidden)`, hook `Show`/`SetShown` to re-hide. Frames:
  `PlayerFrame TargetFrame TargetFrameToT FocusFrame TargetofFocusFrame PetFrame ComboFrame PartyFrame CompactPartyFrame
  CompactRaidFrameContainer` + `CompactRaidFrameManager_SetSetting("IsShown", "0")`.
- Combo points belong to the target: `GetComboPoints("player", "target")`; events `UNIT_POWER_FREQUENT` (COMBO_POINTS), `PLAYER_TARGET_CHANGED`.
- Focus exists. Icons: `GetRaidTargetIndex` + `SetRaidTargetIconTexture`, `UnitIsGroupLeader`, `GetReadyCheckStatus`.
- Range fade: `frame:SetAlphaFromBoolean(UnitInRange(unit), 1, 0.45)` (secret).

## Bags

- `C_Container.GetContainerNumSlots/GetContainerItemInfo/UseContainerItem/PickupContainerItem/SortBags/GetContainerNumFreeSlots`.
- Item level: `C_Item.GetCurrentItemLevel(ItemLocation:CreateFromBagAndSlot(bag, slot))`, fallback `C_Item.GetDetailedItemLevelInfo(link)`.
  `C_Item.GetItemInfo` first, global `GetItemInfo` fallback.
- Item buttons inherit `ContainerFrameItemButtonTemplate`; the combined-bag slot template is gone (use atlas `bags-item-slot64`).
- Hide `ContainerFrame1..6`, `ContainerFrameCombinedBags`; post-hook `OpenBag OpenAllBags OpenBackpack ToggleAllBags ToggleBackpack ToggleBag`.
- Events `BAG_UPDATE BAG_UPDATE_DELAYED BAG_UPDATE_COOLDOWN ITEM_LOCK_CHANGED BANKFRAME_OPENED BANKFRAME_CLOSED PLAYERBANKSLOTS_CHANGED`.

## Tooltips

- `TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes or Enum.TooltipDataType.Unit/Item, fn)`;
  `data.type` may be secret. `tooltip:GetPrimaryTooltipInfo()`. No `OnTooltipSetUnit/Item` evidence.
- `hooksecurefunc("GameTooltip_SetDefaultAnchor", fn)`; health bar `GameTooltipStatusBar`; tooltips use NineSlice.

## Chat, minimap, misc

- Chat filters: `ChatFrameUtil.AddMessageEventFilter`; `C_ChatInfo.SendChatMessage`; message text can be secret.
  Frames `ChatFrameNTab`, `ChatFrameMenuButton`, `ChatFrameChannelButton`, `QuickJoinToastButton`.
- Chat bubbles (retail engine, unverified on Forever beyond this): `C_ChatBubbles.GetAllChatBubbles(includeForbidden)`
  lists the world's bubble frames; each one's first child holds `.String` (the text, maybe secret), `.Tail` and
  the backdrop art. **Inside instances every bubble is forbidden**: no addon can restyle, move, read or hide it,
  and friendly nameplates there are forbidden too, so nothing can be anchored over a party member's head. What
  still works there: the shared `ChatBubbleFont` font object (its font reaches forbidden bubbles too) and the
  `chatBubbles` / `chatBubblesParty` CVars (on or off, not per bubble). There is no unit-to-screen API.
- Minimap is retail-layout: `MinimapCompassTexture`, `Minimap:SetMaskTexture(...)`, define `GetMinimapShape()`;
  `MinimapCluster.Tracking`, `.IndicatorFrame.MailFrame`, `.ZoneTextButton`, `.BorderTop`, `Minimap.ZoomIn/ZoomOut`, `AddonCompartmentFrame`.
- `BackdropTemplate` exists. Settings: `Settings.RegisterCanvasLayoutCategory` (fallback `InterfaceOptions_AddCategory`).
- `C_AddOns.*` for addon metadata. `C_MerchantFrame.GetItemInfo(i)` (no `GetMerchantItemInfo`).
- Retail-only frames (garrison, covenant...) are absent.

## Menus

Every dropdown and right-click menu on the retail `Blizzard_Menu` system (unit and party frame
menus through `UnitPopup` -> `MenuUtil.CreateContextMenu`, the minimap's tracking, the queue eye,
the addon compartment, every `WowStyle1DropdownTemplate`) is a pooled `MenuTemplateBase` frame from
`Menu.GetManager()`. Read on the `forever` branch of wow-ui-source, 2026-12-03:
- **An open menu is compositor-locked**, in and out of instances alike: `MenuMixin:Init` runs
  `CreateCompositor(frame)` (`Blizzard_Menu/Compositor.lua`) on each acquire, which swaps the frame's
  metatable until the menu closes. `CreateTexture`, `CreateMaskTexture`, `CreateFontString`,
  `CreateAnimationGroup`, `CreateLine` and `SetForbidden` then report "Use of function '...' is
  disallowed" through `assertsafe` (the error handler, not `error()`), already when the key is looked up,
  and return a function that returns nothing. `pcall` can't hide it, `IsForbidden()` is false and
  `issecure`/`CanChangeProtectedState` say nothing about it. Only `DisableCompositor()` on the menu
  description turns it off. Seen in game (Scarlet Monastery, 2026-12-03): the group finder's listing
  right-click (`Blizzard_LFGVanilla_Browse` `CreateSearchEntryMenu`) and dropdown buttons
  (`DropdownButton:SetMenuOpen`); by the code above it's every menu, not only those.
- Tell a locked frame by the redirects the compositor adds: `frame.AttachTexture` (also
  `AttachFontString`, `AttachFrame`, `AttachTemplate`) is a function only then. `E.locked(frame)`.
- Draw on a child instead: `CreateFrame` is global and children aren't locked (Blizzard dropped that,
  too costly), and menu frames are never freed, so one child per frame lasts. `E.canvas(frame)` does
  this and `E.shadow`, `E.border` and `K.border` draw through it. Keys written on a locked frame go to a
  discard table and vanish on close: keep state in our own weak tables. Regions already on it and its
  children (entries, the ScrollBox) can be restyled freely.
- Hook `manager.OpenMenu` / `OpenContextMenu` (runs after the menu is built) and
  `description:AddMenuAcquiredCallback` for submenus.
- Avoid touching Blizzard menus when `InputUtil.IsGamepadUIEnabled()` (target menu init crashes).

## Swing timers

The combat log is closed, so Classic swing timers' CLEU approach can't work. Forever's own
`Blizzard_SwingTimer` (Camelot flavour; read on the `forever` branch of wow-ui-source, 2026-12-03) runs on:
- `PLAYER_SWING (swingDuration, swingType)`: fires as a swing goes off; the next lands `swingDuration`
  later. `Enum.PlayerSwingType`: `MainHand` 0, `OffHand` 1, `Ranged` 2. Blizzard registers it only
  while its frames need it; an addon can register it itself (no evidence it's gated by the
  `showSwingTimer` CVar; verify in game).
- `UnitAttackSpeed("player")` -> main hand, off hand (nil or 0 without one), **ranged** (third return).
  `UNIT_ATTACK_SPEED`, `UNIT_INVENTORY_CHANGED` (`WEAPON_SLOT_CHANGED` isn't reliable on entering the world).
- `C_SwingTimer.EnableRangeCheck(swingType, on)` turns on `PLAYER_SWING_RANGE_UPDATE (swingType, isInRange,
  checksRange)`; `C_SwingTimer.IsTargetWithinSwingRange(swingType)` -> bool or nil (nil isn't "out of range").
- Blizzard's bars: `SwingTimerMainHandFrame`, `SwingTimerOffHandFrame`, `SwingTimerRangedFrame`, Edit Mode
  systems shown only with the `showSwingTimer` CVar on.
- Not reported: parry haste and swing resets (Slam, a melee swing pushed back) show from the next
  `PLAYER_SWING` on. Auto Shot and Shoot also come as `UNIT_SPELLCAST_SUCCEEDED` (spells 75, 5019).
- `PLAYER_ENTER_COMBAT` / `PLAYER_LEAVE_COMBAT`: melee auto-attack on and off;
  `START_AUTOREPEAT_SPELL` / `STOP_AUTOREPEAT_SPELL`: Auto Shot or Shoot on and off.
