-- The wai UI's layout renderer: eyes for a UI nobody can run headless. Boots the addon against the
-- client stub (test/boot.lua) with a realistic scene (a hunter with a pet, a target, buffs, bound
-- action bars), resolves every frame's anchors into screen rects (test/geometry.lua) and draws them
-- (textures with their colours, texcoords and wai's own TGAs, status bar fills, text) over a dark
-- world, as an SVG and, on macOS, a PNG. It also checks the layout: every HUD element on screen,
-- no two texts overlapping, no two parts of the screen on top of each other.
--
-- Usage (from apps/addon):
--   luajit test/render.lua . [--size 1920x1080] [--scale 0.71] [--out .render/hud] [--check] [--no-png]
--     [--settings <page>] [--search <text>]   (wai's settings window open on a page, e.g. chat, ui, ui:units)
--     [--tooltip unit|npc|item]                (a tooltip in the middle of the screen, laid out like the client)
--     [--gear <tab>] [--slot <slot>]           (the gear window on a tab: bis, dungeons, quests, crafting, wishlist)
--     [--combat]                               (mid-fight: Auto Shot running, Aimed Shot casting, clipping it)
--     [--loot]                                 (the loot feed mid-flow, what auto loot left, two roll cards)
--     [--armory] [--slot <slot>] [--tab rep|skills|honor|pet]  (the character armory, on a piece or a tab; the model is a stand-in)
-- --check exits non-zero when the layout breaks (task ci runs it at 1920x1080 and 2560x1440).
-- See docs/HUD.md ("Layout renderer").
local dir = arg[1] or "."
local opt = { size = "1920x1080", scale = 0.71, out = dir .. "/.render/hud" }
do
  local i = 2
  while arg[i] do
    local a = arg[i]
    if a == "--size" then opt.size = arg[i + 1]; i = i + 1
    elseif a == "--scale" then opt.scale = tonumber(arg[i + 1]); i = i + 1
    elseif a == "--out" then opt.out = arg[i + 1]; i = i + 1
    elseif a == "--check" then opt.check = true
    elseif a == "--no-png" then opt.nopng = true
    elseif a == "--hover" then opt.hover = true
    elseif a == "--settings" then opt.settings = arg[i + 1]; i = i + 1
    elseif a == "--search" then opt.search = arg[i + 1]; i = i + 1
    elseif a == "--tooltip" then opt.tooltip = arg[i + 1]; i = i + 1
    elseif a == "--gear" then opt.gear = arg[i + 1]; i = i + 1
    elseif a == "--slot" then opt.slot = arg[i + 1]; i = i + 1
    elseif a == "--combat" then opt.combat = true
    elseif a == "--loot" then opt.loot = true
    elseif a == "--armory" then opt.armory = true
    elseif a == "--tab" then opt.tab = arg[i + 1]; i = i + 1
    end
    i = i + 1
  end
end
local physW, physH = opt.size:match("(%d+)x(%d+)")
physW, physH = tonumber(physW), tonumber(physH)
-- The client's UI space: 768 / scale units tall, as wide as the screen's aspect.
local uiH = 768 / opt.scale
local uiW = uiH * physW / physH
local say = function(s) io.write(s, "\n") end

-- Scene ------------------------------------------------------------------------------------------------

local KEYS = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "MINUS", "EQUALS" }
local BINDS = {
  { "ACTIONBUTTON", "" }, { "MULTIACTIONBAR1BUTTON", "SHIFT-" }, { "MULTIACTIONBAR2BUTTON", "CTRL-" },
  { "MULTIACTIONBAR3BUTTON", "ALT-" },
}

local function scene(W)
  _G.GetPhysicalScreenSize = function() return physW, physH end
  W.cvars = W.cvars or {}
  W.cvars.useUiScale, W.cvars.uiScale = "1", tostring(opt.scale)
  UIParent.w, UIParent.h = uiW, uiH
  W.units.player = { name = "Sylvaeth", level = 34, class = "HUNTER", className = "Hunter", race = "Night Elf", health = 4210, maxHealth = 4800, power = 3456, maxPower = 4800, powerType = 0, powerToken = "MANA", guid = "Player-1-0001", player = true, reaction = 5 }
  W.units.pet = { name = "Shadowclaw", level = 33, health = 1300, maxHealth = 1500, power = 72, maxPower = 100, powerType = 2, powerToken = "FOCUS", guid = "Pet-0-1", reaction = 5 }
  W.units.target = { name = "Thistlefur Shaman", level = 35, classification = "elite", creatureType = "Humanoid", health = 1148, maxHealth = 2800, power = 900, maxPower = 1000, powerType = 0, powerToken = "MANA", guid = "Creature-0-1", reaction = 2, canAttack = true }
  W.units.targettarget = W.units.player
  W.bindings = W.bindings or {}
  for _, b in ipairs(BINDS) do
    for i, k in ipairs(KEYS) do W.bindings[b[2] .. k] = b[1] .. i end
  end
  W.bindings["CTRL-MOUSEWHEELUP"] = "MULTIACTIONBAR4BUTTON1"
  W.bindings["MOUSEWHEELDOWN"] = "MULTIACTIONBAR4BUTTON2"
  W.bindings["BUTTON4"] = "MULTIACTIONBAR4BUTTON3"
  W.bindings["SHIFT-BUTTON5"] = "MULTIACTIONBAR4BUTTON4"
  W.bindings["NUMPADPLUS"] = "MULTIACTIONBAR5BUTTON1"
  W.bindings["CTRL-NUMPAD3"] = "MULTIACTIONBAR5BUTTON2"
  W.happiness = 3
end

-- After login: auras, action icons, bindings and the target.
local function populate(W, E)
  local function aura(id, name, icon, left, helpful, stacks)
    return { name = name, icon = icon, applications = W.secret(stacks or 0), duration = W.secret(left and 1800 or 0), expirationTime = W.secret(left and W.now + left or 0), isHelpful = helpful ~= false, auraInstanceID = id, sourceUnit = "player" }
  end
  W.auras.player = {
    aura(1, "Aspect of the Hawk", "icon:hawk", nil), aura(2, "Trueshot Aura", "icon:trueshot", nil),
    aura(3, "Arcane Intellect", "icon:arcane", 2820), aura(4, "Mark of the Wild", "icon:mark", 1500),
    aura(5, "Well Fed", "icon:food", 720), aura(6, "Rapid Fire", "icon:rapid", 12),
    aura(7, "Curse of Agony", "icon:curse", 18, false),
  }
  W.auras.target = { aura(20, "Serpent Sting", "icon:serpent", 12, false), aura(21, "Hunter's Mark", "icon:mark2", 102, false) }
  W.auras.pet = { aura(30, "Mend Pet", "icon:mend", 9) }
  -- The stub container fills its buttons; the client also flows them, which is done here.
  local mod = E.modules.auras
  for _, c in pairs(mod and mod.containers or {}) do
    if c.UpdateAllAuras then c:UpdateAllAuras() end
    for _, g in pairs(c.groups or {}) do
      local l = g.opts.layout or {}
      local size, gap, line = l.elementWidth or 24, l.elementSpacing or 4, l.lineSpacing or 14
      local perRow = math.max(1, math.floor(((c.flow.line or 200) + gap) / (size + gap)))
      local anchor = c.flow.anchor or "BOTTOMRIGHT"
      local left = anchor:find("RIGHT") ~= nil
      local up = anchor:find("BOTTOM") ~= nil
      local n = 0
      for _, b in ipairs(g.buttons) do
        if b:IsShown() then
          local col, row = n % perRow, math.floor(n / perRow)
          b:ClearAllPoints()
          b:SetPoint(anchor, c, anchor, (left and -1 or 1) * col * (size + gap), (up and 1 or -1) * row * (size + line))
          n = n + 1
        end
      end
    end
  end
  -- Icons on most action slots; a few empty ones show what an empty slot looks like.
  local empty = { [11] = true, [12] = true, [24] = true, [36] = true, [35] = true, [48] = true, [47] = true, [46] = true }
  local slot = 0
  for _, prefix in ipairs({ "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton", "MultiBarLeftButton", "MultiBar5Button" }) do
    for i = 1, 12 do
      slot = slot + 1
      local b = _G[prefix .. i]
      if b and b.icon then b.icon:SetTexture(not empty[slot] and ("icon:" .. prefix .. i) or nil) end
      -- The client only shows the auto-attack flash while you swing.
      if b and b.Flash then b.Flash:Hide() end
    end
  end
  for i = 1, 10 do
    local b = _G["PetActionButton" .. i]
    if b and b.icon then b.icon:SetTexture(i <= 7 and ("icon:pet" .. i) or nil) end
    local s = _G["StanceButton" .. i]
    if s and s.icon then s.icon:SetTexture("icon:stance" .. i) end
  end
  -- Queued for a dungeon, with new mail, inside an instance: the rim's seats (hud/maps/seats.lua).
  if W.maps and _G.QueueStatusButton then
    W.maps.lfg, W.maps.instance = "queued", true
    _G.QueueStatusButton:Show()
    if MinimapCluster.IndicatorFrame and MinimapCluster.IndicatorFrame.MailFrame then MinimapCluster.IndicatorFrame.MailFrame:Show() end
    W.fire("PLAYER_ENTERING_WORLD", false, false)
  end
  W.fire("UPDATE_BINDINGS")
  W.fire("PLAYER_TARGET_CHANGED")
  W.fire("UNIT_PET", "player")
  W.fire("UNIT_AURA", "player")
  W.fire("PET_BAR_UPDATE")
  W.tick(0.1, 3)
  if E.modules.units and E.modules.units.refreshAll then E.modules.units.refreshAll() end
end

-- After every suite's stubs: a third of the way through the level, a little rested.
local function progress()
  _G.UnitXP = function() return 3000 end
  _G.UnitXPMax = function() return 10000 end
  _G.GetXPExhaustion = function() return 1200 end
end
local env = dofile(dir .. "/test/boot.lua")(dir, { screen = scene, before = progress })
local W, E = env.W, env.E
populate(W, E)
if opt.hover then
  -- What a mouseover shows: every hover-revealed bar at full opacity.
  local bars = E.modules.bars
  for _, bar in ipairs(bars and bars.bars or {}) do bar.hover = true; bars.fade(bar) end
  for _, bar in pairs(bars and bars.menus or {}) do bar.hover = true; bars.fade(bar) end
end
if opt.combat then
  -- The combat timeline mid-fight: Auto Shot on, a shot just gone, Aimed Shot 0.6s into its cast.
  W.fire("START_AUTOREPEAT_SPELL")
  W.fire("PLAYER_SWING", 2.9, 2)
  W.tick(0.1, 8)
  W.units.player.cast = { name = "Aimed Shot", start = (W.now - 0.6) * 1000, duration = 3000, icon = 135130 }
  W.fire("UNIT_SPELLCAST_START", "player")
  W.tick(0.05, 30)
end
if opt.settings then
  env.ns.settings.open(opt.settings)
  if opt.search then env.ns.settings.search(opt.search) end
  W.tick(0.1, 5) -- past the fade-in
end
if opt.gear then
  -- The hunter wears the weakest catalogue piece for each slot, so the window has upgrades to show,
  -- and has starred a few things.
  local gear = env.ns.gear
  local ctx = gear.context()
  local worn = {}
  for _, slot in ipairs(gear.ORDER) do
    local list = gear.ranked(ctx, slot)
    local pick = list[#list]
    if slot == "Finger1" or slot == "Trinket1" then pick = list[#list - 1] end
    if pick and not pick.later then worn[gear.SLOT_ID[slot]] = ("|cff1eff00|Hitem:%d::::::::::::|h[%s]|h|r"):format(pick.rec.id, pick.rec.name) end
  end
  _G.GetInventoryItemLink = function(_, id) return worn[id] end
  for i, r in ipairs(gear.ranked(ctx, "Chest")) do if i <= 2 then gear.wish(r.rec.id, true) end end
  for i, r in ipairs(gear.ranked(gear.context({ level = 44 }), "Legs")) do if i == 1 then gear.wish(r.rec.id, true) end end
  gear.open(opt.gear, opt.slot)
  W.tick(0.2, 5) -- past the fade-in and the change debounce
end
if opt.loot then
  -- A pull's worth of loot: items, a stack, a quest item, money and a roll result in the feed, a full
  -- bag's leftovers in the prompt, and two rolls in flight (one with Disenchant, one you can't Need).
  W.items["Thistlefur Ring"] = { id = 5, quality = 3, icon = "icon:ring" }
  W.items["Thick Furbolg Hide"] = { id = 6, quality = 1, icon = "icon:hide" }
  W.items["Bathran's Hair"] = { id = 7, quality = 1, icon = "icon:hair", class = 12 }
  W.items["Gnarled Ash Staff"] = { id = 8, quality = 2, icon = "icon:staff" }
  W.items["Ironpatch Blade"] = { id = 9, quality = 3, icon = "icon:blade" }
  local function loot(msg) W.fire("CHAT_MSG_LOOT", msg) end
  -- Forever's roll strings carry a loot history link first; a roll you lost shows who beat you.
  local function history(text) return "|HlootHistory:1|h[Loot]|h: " .. text end
  loot(history("You have selected Greed for: " .. W.link("Ironpatch Blade")))
  loot(history("Need Roll - 87 for " .. W.link("Ironpatch Blade") .. " by Brannock"))
  loot(history("Brannock won: " .. W.link("Ironpatch Blade")))
  W.tick(0.1, 2)
  loot("You receive loot: " .. W.link("Gnarled Ash Staff") .. ".")
  W.tick(0.1, 2)
  loot("You receive item: " .. W.link("Bathran's Hair") .. ".")
  W.tick(0.1, 2)
  loot("You receive loot: " .. W.link("Thick Furbolg Hide") .. "x4.")
  W.tick(0.1, 2)
  W.fire("CHAT_MSG_MONEY", "You loot 2 Silver, 37 Copper")
  W.tick(0.1, 4)
  W.loot = {
    { texture = "icon:ring", name = "Thistlefur Ring", quality = 3 },
    { texture = "icon:hide", name = "Thick Furbolg Hide", count = 2, quality = 1 },
    { texture = "icon:coin", name = "Linen Cloth", count = 3, quality = 1 },
  }
  W.fire("LOOT_OPENED", false, false)
  W.rolls[1] = { texture = "icon:blade", name = "Ironpatch Blade", quality = 3, de = true }
  W.rolls[2] = { texture = "icon:helm", name = "Thistlefur Headband", quality = 2, need = false, bop = true }
  W.fire("START_LOOT_ROLL", 1, 60000)
  W.fire("START_LOOT_ROLL", 2, 60000)
  W.rollLeft = 41000
  W.tick(0.1, 4)
end
if opt.armory then
  -- The hunter in middling catalogue gear, a few stats, then C. The model can't be drawn: a slate
  -- figure stands where the camera frames it.
  local ns, T = env.ns, env.ns.theme
  local A, gear = ns.armory, ns.gear
  local ctx = gear.context()
  local worn, quality = {}, {}
  for _, slot in ipairs(gear.ORDER) do
    local list = gear.ranked(ctx, slot)
    local pick = list[math.min(#list, slot == "Finger1" and 4 or 3)]
    local id = gear.SLOT_ID[slot]
    if pick and not pick.later and id ~= 13 then
      worn[id] = ("|cff1eff00|Hitem:%d:%s:::::::::::|h[%s]|h|r"):format(pick.rec.id, slot == "Chest" and "1887" or "", pick.rec.name)
      quality[id] = pick.rec.quality
    end
  end
  worn[0], quality[0] = "|cffffffff|Hitem:2519::::::::::::|h[Heavy Shot]|h|r", 1
  _G.GetInventoryItemLink = function(_, id) return worn[id] end
  _G.GetInventoryItemTexture = function(_, id) return worn[id] and ("icon:inv" .. id) or nil end
  _G.GetInventoryItemQuality = function(_, id) return quality[id] end
  _G.GetInventoryItemCount = function(_, id) return id == 0 and 812 or 1 end
  _G.UnitUsesAmmo = function() return true end
  _G.GetAverageItemLevel = function() return 35.2, 34.8 end
  _G.GetGuildInfo = function() return "Wardens of Ashenvale" end
  _G.UnitFactionGroup = function() return "Alliance", "Alliance" end
  _G.C_TooltipInfo = { GetInventoryItem = function(_, id) if id == 5 then return { lines = { { leftText = "+4 Agility", type = 15 } } } end end }
  _G.Enum.TooltipDataLineType = { ItemEnchantmentPermanent = 15 }
  _G.UnitStat = function(_, i) local v = ({ 61, 142, 118, 54, 70 })[i]; return v - 8, v, i == 2 and 8 or 0, 0 end
  _G.UnitArmor = function() return 1180, 1342, 1342, 162, 0 end
  _G.UnitDefenseSkill = function() return 170, 0 end
  _G.GetDodgeChance = function() return 8.42 end
  _G.UnitRangedDamage = function() return 2.9, 88.4, 121.6 end
  _G.UnitRangedAttackPower = function() return 412, 55, 0 end
  _G.GetRangedHitModifier = function() return 2 end
  _G.GetRangedCritChance = function() return 9.31 end
  _G.UnitResistance = function(_, school) return 0, ({ [2] = 15, [3] = 30, [4] = 0, [5] = 10, [6] = 5 })[school] or 0 end
  local F = {
    { name = "Alliance", isHeader = true },
    { name = "Darnassus", reaction = 7, currentReactionThreshold = 21000, nextReactionThreshold = 42000, currentStanding = 25200, isChild = true },
    { name = "Stormwind", reaction = 6, currentReactionThreshold = 9000, nextReactionThreshold = 21000, currentStanding = 15500, isWatched = true, isChild = true },
    { name = "Ironforge", reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 4000, isChild = true },
    { name = "Gnomeregan Exiles", reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 7600, isChild = true },
    { name = "Steamwheedle Cartel", isHeader = true },
    { name = "Booty Bay", reaction = 4, currentReactionThreshold = 0, nextReactionThreshold = 3000, currentStanding = 1300, isChild = true },
    { name = "Ratchet", reaction = 4, currentReactionThreshold = 0, nextReactionThreshold = 3000, currentStanding = 2100, isChild = true },
    { name = "Other", isHeader = true },
    { name = "Bloodsail Buccaneers", reaction = 2, currentReactionThreshold = -6000, nextReactionThreshold = -3000, currentStanding = -5200, atWarWith = true },
    { name = "Timbermaw Hold", reaction = 3, currentReactionThreshold = -3000, nextReactionThreshold = 0, currentStanding = -800 },
    { name = "Wardens of Cenarius", reaction = 4, currentReactionThreshold = 0, nextReactionThreshold = 3000, currentStanding = 400 },
  }
  _G.C_Reputation = { GetNumFactions = function() return #F end, GetFactionDataByIndex = function(i) return F[i] end }
  local SK = {
    { name = "Professions", isHeader = true, skillID = 11 },
    { name = "Skinning", rank = 142, maxRank = 150, skillLineCategoryID = 11, modifier = 0 },
    { name = "Leatherworking", rank = 130, maxRank = 150, skillLineCategoryID = 11, modifier = 5 },
    { name = "Secondary Skills", isHeader = true, skillID = 9 },
    { name = "First Aid", rank = 225, maxRank = 225, skillLineCategoryID = 9, modifier = 0 },
    { name = "Fishing", rank = 88, maxRank = 150, skillLineCategoryID = 9, modifier = 25 },
    { name = "Cooking", rank = 60, maxRank = 75, skillLineCategoryID = 9, modifier = 0 },
    { name = "Weapon Skills", isHeader = true, skillID = 6 },
    { name = "Bows", rank = 170, maxRank = 170, skillLineCategoryID = 6, modifier = 0 },
    { name = "Guns", rank = 155, maxRank = 170, skillLineCategoryID = 6, modifier = 0 },
    { name = "Swords", rank = 120, maxRank = 170, skillLineCategoryID = 6, modifier = 0 },
    { name = "Daggers", rank = 34, maxRank = 170, skillLineCategoryID = 6, modifier = 0 },
    { name = "Unarmed", rank = 1, maxRank = 170, skillLineCategoryID = 6, modifier = 0 },
    { name = "Armor Proficiencies", isHeader = true, skillID = 8 },
    { name = "Cloth", rank = 1, maxRank = 1, skillLineCategoryID = 8 },
    { name = "Leather", rank = 1, maxRank = 1, skillLineCategoryID = 8 },
    { name = "Mail", rank = 1, maxRank = 1, skillLineCategoryID = 8 },
    { name = "Languages", isHeader = true, skillID = 10 },
    { name = "Language: Common", rank = 300, maxRank = 300, skillLineCategoryID = 10 },
    { name = "Language: Darnassian", rank = 300, maxRank = 300, skillLineCategoryID = 10 },
  }
  _G.C_SkillInfo = { GetNumSkillLines = function() return #SK end, GetSkillLineInfo = function(i) return SK[i] end }
  _G.C_MajorFactions = { GetMajorFactionProgressionInfo = function() return { renownLevel = 3, renownReputationEarned = 1240, renownLevelThreshold = 3000, maxLevel = 14, currentWeekProgressiveMaxLevel = 5 } end }
  _G.GetCurrentArenaSeason = function() return 2 end
  _G.C_SeasonInfo = { GetTimeUntilCurrentPVPSeasonEnd = function() return 5 * 86400 end }
  _G.GetPVPLifetimeStats = function() return 1523, 0, 4 end
  _G.GetPVPSessionStats = function() return 12, 340 end
  _G.HasPetUI = function() return true end
  _G.GetPetHappiness = function() return 3 end
  _G.GetPetLoyalty = function() return "Loyalty level 4 (Faithful)" end
  _G.GetPetFoodTypes = function() return "Meat", "Fish" end
  _G.GetPetTrainingPoints = function() return 180, 120 end
  _G.GetPetExperience = function() return 2400, 6100 end
  _G.UnitCreatureFamily = function() return "Cat" end
  PaperDollFrame:Show()
  CharacterFrame:Hide()
  CharacterFrame:Show()
  W.tick(0.1, 30)
  if opt.tab then
    -- What Blizzard's sheet does for a tab: its page shown, the doll hidden; the armory follows.
    local FRAMES = { rep = "ReputationFrame", skills = "SkillsFrame", honor = "PVPRankFrame" }
    if opt.tab == "pet" then
      A.mode = "pet"
      A.sync()
    else
      PaperDollFrame:Hide()
      for _, name in pairs(FRAMES) do _G[name]:Hide() end
      _G[FRAMES[opt.tab]]:Show()
    end
    W.tick(0.1, 30)
  end
  if opt.slot then
    A.select(opt.slot)
    W.tick(0.1, 30)
  end
  local S = A.scene
  local sf = A.sceneFrame
  local stageW, stageH = A.size()
  local _, size, side = S.screen(0.5)
  local bh = size * stageH
  local function part(w, h, at, x, round)
    local t = sf:CreateTexture(nil, "ARTWORK")
    t:SetTexture(round and T.CIRCLE or T.SOLID)
    t:SetSize(w * bh, h * bh)
    t:SetPoint("CENTER", sf, "CENTER", side * stageW + (x or 0) * bh, S.screen(at) * stageH)
    T.gradient(t, "VERTICAL", { 0.10, 0.12, 0.16, 1 }, { 0.22, 0.25, 0.31, 1 })
  end
  part(0.13, 0.13, 0.91, 0, true)
  part(0.30, 0.34, 0.67, 0)
  part(0.07, 0.34, 0.6, -0.19)
  part(0.07, 0.34, 0.6, 0.19)
  part(0.11, 0.46, 0.25, -0.065)
  part(0.11, 0.46, 0.25, 0.065)
end
local G = dofile(dir .. "/test/geometry.lua")(W)

-- A tooltip, laid out the way the client does it: lines 10 in from the edges, the header line in
-- GameTooltipHeaderText, the rest in GameTooltipText, right-hand text pushed to the right edge, and
-- the tooltip as big as its lines plus any padding.
if opt.tooltip then
  local tt = GameTooltip
  W.units.mouseover = { name = "Elowen Venup", level = 34, class = "DRUID", className = "Druid", race = "Night Elf", player = true, guild = "Wardens", guildRank = "Officer", guid = "Player-1-0003", reaction = 5 }
  W.units.mouseovertarget = W.units.mouseover
  if opt.tooltip == "npc" then tt:SetUnit("target")
  elseif opt.tooltip == "item" then tt:SetItemByID(4545)
  else tt:SetUnit("mouseover") end
  GameTooltipStatusBar:SetMinMaxValues(0, 1)
  GameTooltipStatusBar:SetValue(0.72)
  tt:ClearAllPoints()
  tt:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  local name = tt:GetName()
  local y, w = 10, 0
  for i = 1, tt:NumLines() do
    local font = i == 1 and GameTooltipHeaderText or GameTooltipText
    local l, r = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
    local text = W.reveal(l.text)
    if l:IsShown() and type(text) == "string" and text ~= "" then
      local icon = tonumber(text:match("^|T[^:]*:(%d+)")) or 0
      local h = math.max(font.size or 12, icon)
      for _, fs in ipairs({ l, r }) do fs.fontSize, fs.fontPath, fs.shadow = font.size or 12, font.path, { 1, -1 } end
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", tt, "TOPLEFT", 10, -y)
      l:SetHeight(h)
      l.justifyH = "LEFT"
      local lw = G.textWidth(l) + icon
      local right = W.reveal(r.text)
      if type(right) == "string" and right ~= "" then
        r:ClearAllPoints()
        r:SetPoint("TOPRIGHT", tt, "TOPRIGHT", -10, -y)
        r:SetHeight(h)
        r.justifyH = "RIGHT"
        r:Show()
        lw = lw + 24 + G.textWidth(r)
      end
      w = math.max(w, lw)
      y = y + h + 2
    end
  end
  tt:SetSize(w + 20, y - 2 + 10 + (tt.pad and tt.pad[2] or 0))
  tt:Show()
end

-- What the client's secure drivers would show: unit-watched frames only while their unit exists,
-- visibility drivers by the scene's state (solo, out of combat, with a pet).
local STATE = { pet = true, nopet = false, combat = false, nocombat = true, ["group:raid"] = false, ["group:party"] = false, ["group"] = false }
local function driven(cond)
  for clause in cond:gmatch("[^;]+") do
    local conds, action = clause:match("^%s*(.-)%s*(%a+)%s*$")
    local pass = true
    for c in (conds or ""):gmatch("%[([^%]]*)%]") do
      for term in c:gmatch("[^,]+") do
        term = term:gsub("^%s+", ""):gsub("%s+$", "")
        if term ~= "" and not STATE[term] then pass = false end
      end
    end
    if pass then return action ~= "hide" end
  end
  return true
end
for _, f in ipairs(W.frames) do
  if f.drivers and f.drivers.visibility and not driven(f.drivers.visibility) then f.shown = false end
  local unit = f.unitWatch and f.attrs and f.attrs.unit
  if unit and not W.units[unit] then f.shown = false end
end

-- Drawing ----------------------------------------------------------------------------------------------

function hex(c, a)
  local r, g, b = c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1
  local function h(v) return ("%02x"):format(math.max(0, math.min(255, math.floor((v or 0) * 255 + 0.5)))) end
  return "#" .. h(r) .. h(g) .. h(b), (a or 1)
end

local function esc(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end

-- TGA -> PNG data URI (scaled down to at most 128px, which is plenty for a preview).
local bit = require("bit")
local crcTable = {}
for i = 0, 255 do
  local c = i
  for _ = 1, 8 do c = bit.band(c, 1) == 1 and bit.bxor(0xEDB88320, bit.rshift(c, 1)) or bit.rshift(c, 1) end
  crcTable[i] = c
end
local function crc32(s)
  local c = 0xFFFFFFFF
  for i = 1, #s do c = bit.bxor(crcTable[bit.band(bit.bxor(c, s:byte(i)), 0xFF)], bit.rshift(c, 8)) end
  return bit.bxor(c, 0xFFFFFFFF)
end
local function be32(n) return string.char(bit.band(bit.rshift(n, 24), 255), bit.band(bit.rshift(n, 16), 255), bit.band(bit.rshift(n, 8), 255), bit.band(n, 255)) end
local function chunk(kind, data) return be32(#data) .. kind .. data .. be32(crc32(kind .. data)) end
local function png(w, h, rows)
  local raw = table.concat(rows)
  local parts, a, b = { "\120\1" }, 1, 0
  local pos = 1
  while pos <= #raw do
    local block = raw:sub(pos, pos + 65534)
    pos = pos + #block
    local final = pos > #raw and 1 or 0
    local n = #block
    parts[#parts + 1] = string.char(final, bit.band(n, 255), bit.rshift(n, 8), bit.band(bit.bnot(n), 255), bit.band(bit.rshift(bit.bnot(n), 8), 255)) .. block
  end
  for i = 1, #raw do
    a = (a + raw:byte(i)) % 65521
    b = (b + a) % 65521
  end
  parts[#parts + 1] = be32(b * 65536 + a)
  return "\137PNG\r\n\26\n" .. chunk("IHDR", be32(w) .. be32(h) .. "\8\6\0\0\0") .. chunk("IDAT", table.concat(parts)) .. chunk("IEND", "")
end
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function base64(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local q = { bit.rshift(n, 18), bit.band(bit.rshift(n, 12), 63), bit.band(bit.rshift(n, 6), 63), bit.band(n, 63) }
    out[#out + 1] = B64:sub(q[1] + 1, q[1] + 1) .. B64:sub(q[2] + 1, q[2] + 1) .. (b and B64:sub(q[3] + 1, q[3] + 1) or "=") .. (c and B64:sub(q[4] + 1, q[4] + 1) or "=")
  end
  return table.concat(out)
end

local images, imageDefs, imageCount = {}, {}, 0
local function tga(path)
  if images[path] ~= nil then return images[path] or nil end
  images[path] = false
  local rel = path:gsub("\\", "/"):match("^Interface/AddOns/wai/(.+)$")
  local f = rel and io.open(dir .. "/" .. rel, "rb")
  if not f then return nil end
  local d = f:read("*a")
  f:close()
  local kind, w, h, bpp, desc = d:byte(3), d:byte(13) + d:byte(14) * 256, d:byte(15) + d:byte(16) * 256, d:byte(17), d:byte(18)
  if not (kind == 2 or kind == 10) or bpp ~= 32 then return nil end
  local px, pos = {}, 19 + d:byte(1)
  if kind == 2 then
    for i = 0, w * h - 1 do px[i] = pos + i * 4 end
  else
    local i = 0
    while i < w * h do
      local head = d:byte(pos)
      pos = pos + 1
      local n = bit.band(head, 127) + 1
      if head >= 128 then
        for k = 0, n - 1 do px[i + k] = pos end
        pos = pos + 4
      else
        for k = 0, n - 1 do px[i + k] = pos + k * 4 end
        pos = pos + n * 4
      end
      i = i + n
    end
  end
  local top = bit.band(desc, 32) ~= 0
  local step = math.max(1, math.ceil(math.max(w, h) / 128))
  local ow, oh = math.floor(w / step), math.floor(h / step)
  local rows = {}
  for y = 0, oh - 1 do
    local row = { "\0" }
    for x = 0, ow - 1 do
      -- Box filter over the step x step block, so thin arcs survive the downscale.
      local r, g, b, a = 0, 0, 0, 0
      for sy = 0, step - 1 do
        local yy = y * step + sy
        local srcY = top and yy or (h - 1 - yy)
        for sx = 0, step - 1 do
          local p = px[srcY * w + x * step + sx]
          local pa = d:byte(p + 3)
          b, g, r, a = b + d:byte(p) * pa, g + d:byte(p + 1) * pa, r + d:byte(p + 2) * pa, a + pa
        end
      end
      local n = step * step
      if a > 0 then row[#row + 1] = string.char(math.floor(r / a), math.floor(g / a), math.floor(b / a), math.floor(a / n)) else row[#row + 1] = "\0\0\0\0" end
    end
    rows[#rows + 1] = table.concat(row)
  end
  -- Each image is defined once and drawn by reference, or the SVG grows past what QuickLook renders.
  imageCount = imageCount + 1
  local id = "img" .. imageCount
  imageDefs[#imageDefs + 1] = ('<image id="%s" href="data:image/png;base64,%s" width="%d" height="%d"/>'):format(id, base64(png(ow, oh, rows)), ow, oh)
  images[path] = { id = id, w = ow, h = oh }
  return images[path]
end

local svg, defs, filters = {}, {}, {}
local function add(s) svg[#svg + 1] = s end
local function flipY(y) return uiH - y end

local function tint(r, g, b, desat)
  local key = ("t%02x%02x%02x%s"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), desat and "d" or "")
  if not filters[key] then
    filters[key] = true
    local m = desat and ("%f %f %f 0 0 %f %f %f 0 0 %f %f %f 0 0 0 0 0 1 0"):format(0.3 * r, 0.59 * r, 0.11 * r, 0.3 * g, 0.59 * g, 0.11 * g, 0.3 * b, 0.59 * b, 0.11 * b)
      or ("%f 0 0 0 0 0 %f 0 0 0 0 0 %f 0 0 0 0 0 1 0"):format(r, g, b)
    defs[#defs + 1] = ('<filter id="%s" color-interpolation-filters="sRGB"><feColorMatrix type="matrix" values="%s"/></filter>'):format(key, m)
  end
  return key
end

local clipN = 0
local function circleClip(x, y, w, h)
  clipN = clipN + 1
  defs[#defs + 1] = ('<clipPath id="c%d"><ellipse cx="%.2f" cy="%.2f" rx="%.2f" ry="%.2f"/></clipPath>'):format(clipN, x + w / 2, y + h / 2, w / 2, h / 2)
  return "c" .. clipN
end

-- A stand-in for game art we can't read (spell icons, portraits): a deterministic two-tone tile.
local function iconTile(key, x, y, w, h, a)
  local n = 0
  local k = tostring(key)
  for i = 1, #k do n = (n * 131 + k:byte(i) * 7 + i * 13) % 997 end
  n = (n * 37) % 360
  local id = "g" .. n
  if not filters[id] then
    filters[id] = true
    -- QuickLook ignores hsl(), so the colours are worked out here.
    local function hsl(h, sat, l)
      local c = (1 - math.abs(2 * l - 1)) * sat
      local x = c * (1 - math.abs((h / 60) % 2 - 1))
      local m = l - c / 2
      local r, g, b = 0, 0, 0
      if h < 60 then r, g = c, x elseif h < 120 then r, g = x, c elseif h < 180 then g, b = c, x
      elseif h < 240 then g, b = x, c elseif h < 300 then r, b = x, c else r, b = c, x end
      return hex({ r + m, g + m, b + m })
    end
    defs[#defs + 1] = ('<linearGradient id="%s" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'):format(id, hsl(n, 0.55, 0.52), hsl((n + 40) % 360, 0.6, 0.18))
  end
  add(('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" fill="url(#%s)" opacity="%.3f"/>'):format(x, y, w, h, id, a))
  add(('<circle cx="%.2f" cy="%.2f" r="%.2f" fill="#fff" opacity="%.3f"/>'):format(x + w * 0.42, y + h * 0.45, math.min(w, h) * 0.2, a * 0.35))
end

local SOLID = "Interface\\Buttons\\WHITE8X8"

local function drawTexture(o, r, alpha)
  local x, y, w, h = r[1], flipY(r[4]), r[3] - r[1], r[4] - r[2]
  if w <= 0.05 or h <= 0.05 then return end
  local c = o.color or { 1, 1, 1, 1 }
  local a = alpha * (c[4] or 1)
  if a <= 0.004 then return end
  local clip = o.masks and circleClip(x, y, w, h)
  if clip then add(('<g clip-path="url(#%s)">'):format(clip)) end
  local tex = o.texture
  if o.portraitOf then
    iconTile("portrait" .. o.portraitOf, x, y, w, h, a)
  elseif o.gradient then
    local g = o.gradient
    clipN = clipN + 1
    local vertical = g[1] == "VERTICAL"
    local from, to = g[2], g[3]
    -- VERTICAL gradients run bottom to top in the client.
    defs[#defs + 1] = ('<linearGradient id="lg%d" x1="0" y1="%d" x2="%d" y2="0"><stop offset="0" stop-color="%s" stop-opacity="%.3f"/><stop offset="1" stop-color="%s" stop-opacity="%.3f"/></linearGradient>'):format(
      clipN, vertical and 1 or 0, vertical and 0 or 1, hex(from), from.a or 1, hex(to), to.a or 1)
    add(('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" fill="url(#lg%d)" opacity="%.3f"/>'):format(x, y, w, h, clipN, alpha))
  elseif tex == nil and o.colorTexture then
    add(('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" fill="%s" opacity="%.3f"/>'):format(x, y, w, h, hex(c), a))
  elseif tex == SOLID then
    add(('<rect x="%.2f" y="%.2f" width="%.2f" height="%.2f" fill="%s" opacity="%.3f"/>'):format(x, y, w, h, hex(c), a))
  elseif type(tex) == "string" and tex:lower():find("%.tga$") and tga(tex) then
    local img = tga(tex)
    local tc = o.texCoord or { 0, 1, 0, 1 }
    local u0, u1, v0, v1
    if #tc >= 8 then
      u0, u1 = math.min(tc[1], tc[3], tc[5], tc[7]), math.max(tc[1], tc[3], tc[5], tc[7])
      v0, v1 = math.min(tc[2], tc[4], tc[6], tc[8]), math.max(tc[2], tc[4], tc[6], tc[8])
    else
      u0, u1, v0, v1 = tc[1], tc[2], tc[3], tc[4]
    end
    local flipX = u0 > u1
    if flipX then u0, u1 = u1, u0 end
    local vw, vh = math.max((u1 - u0) * img.w, 0.01), math.max((v1 - v0) * img.h, 0.01)
    local f = tint(c[1], c[2], c[3], o.desaturated)
    add(('<svg x="%.2f" y="%.2f" width="%.2f" height="%.2f" viewBox="%.3f %.3f %.3f %.3f" preserveAspectRatio="none" opacity="%.3f"><use href="#%s" filter="url(#%s)"%s/></svg>'):format(
      x, y, w, h, u0 * img.w, v0 * img.h, vw, vh, a, img.id, f,
      flipX and (' transform="translate(%.3f,0) scale(-1,1)"'):format((u0 + u1) * img.w) or ""))
  elseif tex ~= nil and tex ~= "" then
    iconTile(tex, x, y, w, h, a * (o.desaturated and 0.5 or 1))
  end
  if clip then add("</g>") end
end

local FRIZ = "Optima, 'Friz Quadrata', serif"
local function drawText(o, r, alpha)
  local t = W.reveal(o.text)
  if type(t) ~= "string" and type(t) ~= "number" then return end
  t = tostring(t)
  if t == "" then return end
  local size = G.fontSize(o)
  local face = o.fontPath or (o.font and o.font.fontPath) or ""
  local family = face:find("Geist") and (face:find("Medium") and "GeistMedium" or "Geist") or FRIZ
  local flags = o.fontFlags or (o.font and o.font.fontFlags) or ""
  local c = o.textColor or { 1, 1, 1, 1 }
  local a = alpha * (c[4] or 1)
  if a <= 0.004 then return end
  local x, w = r[1], r[3] - r[1]
  local anchor = "start"
  local j = o.justifyH or "CENTER"
  local natural = G.textWidth(o)
  -- Single-line text that doesn't fit is cut short with an ellipsis, like the client.
  local plain = G.plainText(o)
  if natural > w + 1 and w > 4 then
    local keep = math.max(1, math.floor(#plain * (w - size * 0.8) / natural))
    t = plain:sub(1, keep) .. "..."
  end
  -- An inline icon (|T...|t) at the start: a stand-in tile, the text after it.
  local iconKey, iconSize = t:match("^|T([^:|]*):(%d+)")
  if iconKey and j == "LEFT" then
    iconSize = tonumber(iconSize)
    iconTile(iconKey, x, flipY((r[2] + r[4]) / 2) - iconSize / 2, iconSize, iconSize, a)
    x = x + iconSize
  end
  if j == "CENTER" then anchor, x = "middle", x + w / 2 elseif j == "RIGHT" then anchor, x = "end", r[3] end
  local y = flipY((r[2] + r[4]) / 2) + size * 0.36
  local spans = {}
  local color = hex(c)
  for chunk, code, rest in (t .. "|cff000000"):gmatch("(.-)|c%x%x(%x%x%x%x%x%x)(.-)") do
    break
  end
  -- Colour escapes become tspans.
  local pos, cur = 1, color
  while true do
    local s, e, code = t:find("|c%x%x(%x%x%x%x%x%x)", pos)
    local part = t:sub(pos, (s or 0) - 1)
    if s == nil then part = t:sub(pos) end
    part = part:gsub("|r", "\0")
    for piece, reset in (part .. "\0"):gmatch("([^%z]*)(%z?)") do
      if piece ~= "" then spans[#spans + 1] = ('<tspan fill="%s">%s</tspan>'):format(cur, esc(piece:gsub("|T.-|t", ""))) end
      if reset == "\0" then cur = color end
    end
    if not s then break end
    cur = "#" .. code
    pos = e + 1
  end
  local body = table.concat(spans)
  local common = ('x="%.2f" y="%.2f" font-family="%s" font-size="%.2f" text-anchor="%s"'):format(x, y, family, size, anchor)
  if flags:find("OUTLINE") then
    add(('<text %s fill="#000" stroke="#000" stroke-width="%.2f" stroke-linejoin="round" opacity="%.3f">%s</text>'):format(common, size * 0.16, a, esc((t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")))))
  elseif o.shadow then
    add(('<text %s fill="#000" opacity="%.3f" transform="translate(%.2f,%.2f)">%s</text>'):format(common, a * 0.85, o.shadow[1] or 1, -(o.shadow[2] or -1), esc((t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")))))
  end
  add(('<text %s opacity="%.3f">%s</text>'):format(common, a, body))
end

-- Button state textures (hover, pressed, checked) aren't drawn at rest.
local states = {}
for _, o in ipairs(W.frames) do
  for _, k in ipairs({ "highlight", "pushed", "checked" }) do
    if type(o[k]) == "table" then states[o[k]] = true end
  end
end

-- Collect what's drawn, in the client's order: strata, frame level, layer, sublevel, creation.
local items = {}
for idx, o in ipairs(W.frames) do
  local region = o.kind == "Texture" or o.kind == "FontString"
  local fill = o.kind == "StatusBar" and o.barTexture
  local map = o == Minimap
  -- 3D portraits (PlayerModel) draw as a stand-in tile.
  local model = o.kind == "PlayerModel"
  if (region or fill or map or model) and o.layer ~= "HIGHLIGHT" and not states[o] then
    local vis, alpha = G.visible(o)
    if vis and alpha > 0.004 then
      local r = fill and G.fill(o) or G.rect(o)
      if r then
        local owner = region and o.parent or o
        local layer = region and (G.LAYERS[o.layer or "ARTWORK"] or 3) or 3
        items[#items + 1] = { o = o, r = r, alpha = alpha, idx = idx, strata = G.strata(owner), level = G.level(owner) + (fill and 0.5 or 0) + (map and 0.5 or 0) + (model and 0.5 or 0), layer = layer, sub = region and (o.sublevel or 0) or (fill and -1 or 0), fill = fill, map = map, model = model }
      end
    end
  end
end
table.sort(items, function(a, b)
  if a.strata ~= b.strata then return a.strata < b.strata end
  if a.level ~= b.level then return a.level < b.level end
  if a.layer ~= b.layer then return a.layer < b.layer end
  if a.sub ~= b.sub then return a.sub < b.sub end
  return a.idx < b.idx
end)

local function drawFill(o, r, alpha)
  local c = o.barColor or { 1, 1, 1, 1 }
  local tex = o.barTex
  if tex and tex.color then c = tex.color end
  local fake = { texture = o.barTexture, color = c, texCoord = nil }
  if tex and tex.gradient then fake.gradient = tex.gradient end
  -- A StatusBar shows the part of its texture under the fill.
  local full = G.rect(o)
  local f = G.fraction(o)
  if full and f < 1 then
    if o.orientation == "VERTICAL" then
      fake.texCoord = o.reverseFill and { 0, 1, 0, f } or { 0, 1, 1 - f, 1 }
    else
      fake.texCoord = o.reverseFill and { 1 - f, 1, 0, 1 } or { 0, f, 0, 1 }
    end
  end
  drawTexture(fake, r, alpha * (tex and tex.alpha or 1))
end

local function drawMap(r, alpha)
  local x, y, w, h = r[1], flipY(r[4]), r[3] - r[1], r[4] - r[2]
  defs[#defs + 1] = '<radialGradient id="terrain" cx="0.45" cy="0.4" r="0.7"><stop offset="0" stop-color="#5d6b3a"/><stop offset="0.55" stop-color="#3f4a2a"/><stop offset="1" stop-color="#2a3020"/></radialGradient>'
  add(('<ellipse cx="%.2f" cy="%.2f" rx="%.2f" ry="%.2f" fill="url(#terrain)" opacity="%.3f"/>'):format(x + w / 2, y + h / 2, w / 2, h / 2, alpha))
  add(('<path d="M %.2f %.2f q %.2f %.2f %.2f %.2f" stroke="#7a6a45" stroke-width="2" fill="none" opacity="0.6"/>'):format(x + w * 0.2, y + h * 0.7, w * 0.3, -h * 0.4, w * 0.6, -h * 0.35))
  add(('<polygon points="%.2f,%.2f %.2f,%.2f %.2f,%.2f" fill="#ffd100"/>'):format(x + w / 2, y + h / 2 - 5, x + w / 2 - 4, y + h / 2 + 4, x + w / 2 + 4, y + h / 2 + 4))
end

if os.getenv("RENDER_DEBUG") then
  local want = os.getenv("RENDER_DEBUG")
  local target = _G[want]
  for _, it in ipairs(items) do
    if (target and G.descends(it.o, target)) or (not target and tostring(it.o.texture or it.o.barTexture or ""):find(want, 1, true)) then
      say(("draw %s layer=%s sub=%s lvl=%s tex=%s color=%s r=%s"):format(it.o.kind, tostring(it.o.layer), tostring(it.sub), tostring(it.level), tostring(it.o.texture), it.o.color and table.concat(it.o.color, ",") or "-", table.concat(it.r, ",")))
    end
  end
end

for _, it in ipairs(items) do
  if it.model then
    local r = it.r
    iconTile("model" .. tostring(it.o.parent and it.o.parent.parent and it.o.parent.parent.name), r[1], flipY(r[4]), r[3] - r[1], r[4] - r[2], it.alpha)
  elseif it.map then drawMap(it.r, it.alpha)
  elseif it.fill then drawFill(it.o, it.r, it.alpha)
  elseif it.o.kind == "Texture" then drawTexture(it.o, it.r, it.alpha)
  else drawText(it.o, it.r, it.alpha) end
end

-- Checks -----------------------------------------------------------------------------------------------

local problems = {}
local function problem(s) problems[#problems + 1] = s end

local function label(o)
  local names = {}
  while o and o ~= UIParent and #names < 4 do
    if o.name then names[#names + 1] = o.name; break end
    names[#names + 1] = o.kind
    o = o.parent
  end
  return table.concat(names, "<")
end

local function fmt(r) return ("[%.0f,%.0f %.0fx%.0f]"):format(r[1], r[2], r[3] - r[1], r[4] - r[2]) end

-- Every part of the screen (each mover's frame) is fully on screen, shown or hover-revealed.
local parts = {}
for name, m in pairs(E.movers) do
  local f = m.frame
  local vis = G.visible(f)
  local r = G.rect(f)
  if vis and r and (r[3] - r[1]) > 1 then
    parts[#parts + 1] = { name = name, f = f, r = r }
    if not G.inside(r, uiW, uiH) then problem(("off screen: %s %s (screen %.0fx%.0f)"):format(name, fmt(r), uiW, uiH)) end
  end
end
table.sort(parts, function(a, b) return a.name < b.name end)
-- RENDER_PARTS=1 lists every part's rect (for laying out a screen size).
if os.getenv("RENDER_PARTS") then
  for _, p in ipairs(parts) do say(("part: %-16s %s"):format(p.name, fmt(p.r))) end
end
-- No two parts on top of each other (a part's own children don't count), wherever one of them is
-- the HUD's own (bars, unit frames, auras, minimap): other modules' parts are anchors for transient
-- windows (tooltip, loot, quest tracker) and their owners check them. Pairs meant to share space are
-- listed: the ring is drawn round the minimap.
local OWN = { Minimap = true, Ring = true, Player = true, Pet = true, Timeline = true, Target = true, TargetCastbar = true,
  Focus = true, FocusCastbar = true, Party = true, Boss = true, Buffs = true, Debuffs = true, VehicleExit = true,
  StanceBar = true, PetBar = true, MicroBar = true, BagBar = true, Meter = true }
for i = 1, 8 do OWN["Bar" .. i] = true end
-- Bars 5 and 6 own the screen's right edge (hidden until pointed at); the quest tracker still reaches
-- it until its owner moves it in.
-- On short screens boss frames share room with the side objectives (battlegrounds and world PvP
-- zones, which have no bosses).
local SHARE = { ["Minimap|Ring"] = true, ["Party|Raid"] = true, ["Bar5|Quests"] = true, ["Bar6|Quests"] = true, ["Boss|WidgetSide"] = true }
for i = 1, #parts do
  for j = i + 1, #parts do
    local a, b = parts[i], parts[j]
    local key = a.name .. "|" .. b.name
    if (OWN[a.name] or OWN[b.name]) and not SHARE[key] and not G.descends(a.f, b.f) and not G.descends(b.f, a.f) and G.overlap(a.r, b.r, 0.5) then
      problem(("overlap: %s %s and %s %s"):format(a.name, fmt(a.r), b.name, fmt(b.r)))
    end
  end
end

-- No two visible texts overlap.
local texts = {}
for _, it in ipairs(items) do
  if it.o.kind == "FontString" and G.plainText(it.o):match("%S") then
    local o, r = it.o, it.r
    -- The visible box: the text's own width inside its rect, by justification.
    local w = math.min(r[3] - r[1], G.textWidth(o))
    local l = (o.justifyH == "RIGHT") and r[3] - w or (o.justifyH == "LEFT") and r[1] or (r[1] + r[3]) / 2 - w / 2
    local size = G.fontSize(o)
    local cy = (r[2] + r[4]) / 2
    texts[#texts + 1] = { o = o, r = { l, cy - size * 0.45, l + w, cy + size * 0.45 } }
  end
end
for i = 1, #texts do
  for j = i + 1, #texts do
    local a, b = texts[i], texts[j]
    if G.overlap(a.r, b.r, 1) then
      problem(("text overlap: %q %s and %q %s"):format(G.plainText(a.o), label(a.o), G.plainText(b.o), label(b.o)))
    end
  end
end
for _, t in ipairs(texts) do
  if not G.inside(t.r, uiW, uiH, 1) then problem(("text off screen: %q %s"):format(G.plainText(t.o), label(t.o))) end
end

-- Output ----------------------------------------------------------------------------------------------

local geist = dir .. "/media/Geist-Regular.ttf"
local geistMedium = dir .. "/media/Geist-Medium.ttf"
local out = {}
-- Square, because QuickLook fits the picture's height into a square thumbnail; ffmpeg crops it after.
out[#out + 1] = ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %.2f %.2f">'):format(physW, physW, uiW, uiW)
out[#out + 1] = ('<style>@font-face{font-family:Geist;src:url("file://%s")}@font-face{font-family:GeistMedium;src:url("file://%s")}</style>'):format(
  io.popen('cd "' .. dir .. '" && pwd'):read("*l") .. "/media/Geist-Regular.ttf", io.popen('cd "' .. dir .. '" && pwd'):read("*l") .. "/media/Geist-Medium.ttf")
out[#out + 1] = '<defs><linearGradient id="world" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1b2433"/><stop offset="0.55" stop-color="#22301f"/><stop offset="1" stop-color="#2b2617"/></linearGradient>'
  .. '<radialGradient id="vignette" cx="0.5" cy="0.45" r="0.75"><stop offset="0.55" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.55"/></radialGradient>'
  .. table.concat(imageDefs) .. table.concat(defs) .. "</defs>"
out[#out + 1] = ('<rect width="%.2f" height="%.2f" fill="url(#world)"/><rect width="%.2f" height="%.2f" fill="url(#vignette)"/>'):format(uiW, uiH, uiW, uiH)
out[#out + 1] = table.concat(svg, "\n")
out[#out + 1] = "</svg>"
local _ = geist, geistMedium

os.execute('mkdir -p "' .. opt.out:match("^(.*)/[^/]*$") .. '"')
local path = opt.out .. ".svg"
local f = assert(io.open(path, "w"))
f:write(table.concat(out, "\n"))
f:close()

if not opt.nopng and not opt.check then
  -- QuickLook rasterises SVG (with its fonts) into a square thumbnail; ffmpeg crops it to the screen.
  local base = path:match("([^/]+)$")
  local folder = path:match("^(.*)/[^/]*$")
  local ok = os.execute(('timeout 60 qlmanage -t -s %d -o "%s" "%s" >/dev/null 2>&1'):format(physW, folder, path))
  local thumb = folder .. "/" .. base .. ".png"
  if (ok == 0 or ok == true) and io.open(thumb) then
    os.execute(('ffmpeg -y -loglevel error -i "%s" -vf "crop=%d:%d:0:0" "%s.png" && rm -f "%s"'):format(thumb, physW, physH, opt.out, thumb))
    -- A close-up of the bottom-centre cluster, where most of the detail is.
    local cw, ch = math.min(physW, math.floor(physH * 1.15)), math.floor(physH * 0.36)
    os.execute(('ffmpeg -y -loglevel error -i "%s.png" -vf "crop=%d:%d:%d:%d" "%s-cluster.png"'):format(opt.out, cw, ch, math.floor((physW - cw) / 2), physH - ch, opt.out))
    say("wrote " .. opt.out .. ".png and " .. opt.out .. "-cluster.png")
  else
    say("wrote " .. path .. " (no PNG: needs macOS qlmanage and ffmpeg)")
  end
end

for _, e in ipairs(W.errors) do say("error: " .. e) end
for _, p in ipairs(problems) do say("layout: " .. p) end
if opt.check then
  if #problems > 0 or #W.errors > 0 then
    say(("FAIL layout at %dx%d (UI scale %.2f): %d problem(s)"):format(physW, physH, opt.scale, #problems + #W.errors))
    os.exit(1)
  end
  say(("layout ok at %dx%d (UI scale %.2f)"):format(physW, physH, opt.scale))
end
