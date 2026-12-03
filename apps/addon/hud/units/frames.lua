-- Single-unit layouts: the player's and pet's plates either side of the minimap over the action
-- bars (portraits at their outer ends, health and power bars with the numbers inside); the target top
-- centre with a round portrait, faction and a wide bar, its target a small frame beside it; focus and
-- boss frames are compact. Every frame is a secure unit button on a mover; cast bars have their own.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.units
local plain = M.plain
local guard = M.guard

local function noop() end
local function auraConf(key) return function() return M.db[key].auras end end
local function castConf(key) return function() return M.db[key].castbar end end
local function addAuras(b)
    b.updates[#b.updates + 1] = function(self) self.auras.Update(self.auras) end
end

-- The player's and pet's plates ---------------------------------------------------------------------
-- Either side of the minimap, over the action bars (HUD.md, "Design"). Left: your portrait in wai's
-- bevelled frame (level on a badge) beside your name over a 20-tall health bar with the numbers
-- inside, and under it your pet as a second, slimmer bar with its own small portrait (its frame
-- tinted by its mood). Right, level with them: your experience over your power bar, and your pet's
-- command and autocasts under it.

local CL = E.cluster
local NAME_H, BAR_H, PET_H, GAP = 16, 20, 12, 4
local PLATE_H = NAME_H + GAP + BAR_H + GAP + PET_H
local PORTRAIT = 46

-- Text above a frame's children: its own frame, so nothing draws over it.
local function textLayer(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
    return f
end

-- A level badge on a portrait's lower outer corner: a dark disc in a gold hairline.
local function badge(portrait, side)
    local f = CreateFrame("Frame", nil, portrait)
    f:SetSize(20, 20)
    f:SetPoint("CENTER", portrait, "BOTTOM" .. side, side == "LEFT" and 7 or -7, 7)
    f:SetFrameLevel((portrait:GetFrameLevel() or 1) + 4)
    local ring = T.dot(f, 20, C.goldDim, "BACKGROUND")
    ring:SetPoint("CENTER")
    local disc = T.dot(f, 18, C.bg, "BORDER")
    disc:SetPoint("CENTER")
    f.text = E.text(f, "display", 10, C.gold)
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetJustifyH("CENTER")
    return f
end

-- Player ----------------------------------------------------------------------------------------------

local function badges(self, event)
    local conf = self:conf()
    local fighting
    if event == "PLAYER_REGEN_DISABLED" then fighting = true
    elseif event == "PLAYER_REGEN_ENABLED" then fighting = false
    else fighting = InCombatLockdown() or plain(UnitAffectingCombat("player")) == true end
    self.combat:SetShown(conf.combat and fighting)
    self.resting:SetShown(conf.resting and not fighting and IsResting() == true)
end

-- "31% to 35 · 12% rested" over the power bar; blank at the level cap.
local function experience(self)
    local fs = self.xpText
    if not fs then return end
    local cur, max = plain(UnitXP and UnitXP("player")), plain(UnitXPMax and UnitXPMax("player"))
    local level = plain(UnitLevel("player")) or 0
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or MAX_PLAYER_LEVEL or 60
    if not (cur and max and max > 0) or level >= cap then return fs:SetText("") end
    local text = ("%d%% to %d"):format(math.floor(cur / max * 100), level + 1)
    local rested = plain(GetXPExhaustion and GetXPExhaustion())
    if rested and rested > 0 then
        local c = E.colors.rested
        text = text .. "  |cff" .. M.hexOf(c[1], c[2], c[3]) .. ("%d%% rested"):format(math.floor(rested / max * 100)) .. "|r"
    end
    fs:SetText(text)
end

local function buildPlayer()
    local b = M.button("player", "player", "WaiUnitPlayer", UIParent, false)
    b.always = true
    b:SetSize(CL.width, PLATE_H)
    b.health = E.vital(b, 12)
    b.health.rim:SetPoint("TOPLEFT", 0, -(NAME_H + GAP))
    b.health.rim:SetPoint("TOPRIGHT", 0, -(NAME_H + GAP))
    b.health.rim:SetHeight(BAR_H)
    b.healthValue, b.healthPercent = b.health.left, b.health.right
    -- Health always reads as health: green, whatever the class colour.
    b.healthColor = function() return E.colors.health end
    M.addPrediction(b)
    local top = textLayer(b)
    b.textLayer = top
    b.nameText = E.text(top, "display", 13, C.gold)
    b.nameText:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.nameClass = true
    b.combat = M.chip(top, 8)
    b.combat:SetPoint("LEFT", b.nameText, "RIGHT", 8, 0)
    b.combat:Set("Combat", C.red, T.alpha(C.redBg, 0.9))
    b.resting = M.chip(top, 8)
    b.resting:SetPoint("LEFT", b.nameText, "RIGHT", 8, 0)
    b.resting:Set("Resting", C.muted, T.alpha(C.panel, 0.8))
    -- Your face at the plate's outer end, beside your name and health; level on its badge.
    b.portrait = E.frame(T.portrait(b, PORTRAIT, noop))
    b.portrait:SetPoint("TOPRIGHT", b, "TOPLEFT", -10, 6)
    b.badge = badge(b.portrait, "LEFT")
    b.levelText = b.badge.text
    M.addMark(b, top, 14):SetPoint("CENTER", b.portrait, "TOPLEFT", 6, -6)
    M.addLeader(b, top, 12):SetPoint("CENTER", b.portrait, "TOPRIGHT", -6, -6)
    b.auras = M.auras(b, "player", auraConf("player"), { grow = "LEFT", up = true, width = CL.width })
    b.auras:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 8)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, M.power, M.POWER)
    M.update(b, function(self) self.portrait:SetShown(M.db.player.portrait ~= false); M.portrait(self, "portrait") end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, badges, { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING" })
    M.update(b, experience, { "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION" })
    b:on("PLAYER_LEVEL_UP", M.title)
    addAuras(b)
    M.player = b
    E.mover(b, "Player", "Player", { "BOTTOMRIGHT", "BOTTOM", -CL.side, CL.info })

    M.playerCast = M.castbar("player", UIParent, castConf("player"))
    -- Over the minimap and its zone line, between the buff and debuff rows.
    E.mover(M.playerCast, "PlayerCastbar", "Player cast bar", { "BOTTOM", "BOTTOM", 0, CL.margin + CL.map + 40 })
end

local function applyPlayer(db)
    local b, conf = M.player, db.player
    local h = conf.bar and conf.barHeight or 0
    b:SetSize(conf.width, PLATE_H)
    M.font(b.nameText, conf.nameSize)
    b.health.rim:SetShown(conf.bar)
    b.health.rim:SetHeight(math.max(h, 1))
    M.font(b.health.left, conf.numberSize)
    b.health.right:SetShown(conf.percent)
    M.sizePrediction(b, conf.width, h)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    b:SetShown(conf.enabled)
    M.playerCast:Layout()
end

-- Pet ---------------------------------------------------------------------------------------------------
-- Your pet is a second bar under your health: its name and level inside on the left, its percent on
-- the right, a focus line along its foot, and a small portrait at its outer end whose frame is its
-- mood (green happy, yellow content, red unhappy). Its command and autocasts sit level with it on the
-- power side ("Passive · Growl"; an autocast that's off in grey). Dead and "No pet" say so.

local MOOD = {
    { E.colors.reaction[1], "Unhappy", "It deals 75% damage and may run away. Feed it." },
    { E.colors.reaction[4], "Content", "It deals normal damage." },
    { E.colors.health, "Happy", "It deals 125% damage." },
}
local STANCES = { PET_MODE_AGGRESSIVE = "Aggressive", PET_MODE_DEFENSIVE = "Defensive", PET_MODE_PASSIVE = "Passive", PET_MODE_ASSIST = "Assist" }
local PIPS = 3
local PET_GREEN = { 0.25, 0.62, 0.36 } -- a deeper green than yours, so the two never read as one

local function mood()
    if not (M.db.pet.happiness and GetPetHappiness) then return nil end
    local _, class = UnitClass("player")
    if class ~= "HUNTER" then return nil end
    local h = plain((GetPetHappiness()))
    return type(h) == "number" and MOOD[h] or nil
end

-- The pet's command and its autocast abilities, from its action slots.
local function petActions()
    local stance, pips = nil, {}
    if not GetPetActionInfo then return stance, pips end
    for i = 1, NUM_PET_ACTION_SLOTS or 10 do
        local ok, name, texture, token, active, allowed, enabled = pcall(GetPetActionInfo, i)
        if ok and name then
            local icon = plain(texture)
            if plain(token) and type(icon) == "string" and _G[icon] then icon = _G[icon] end
            if plain(token) and STANCES[name] and plain(active) then
                stance = { name = STANCES[name], icon = icon }
            elseif plain(allowed) and #pips < PIPS then
                pips[#pips + 1] = { name = plain(token) and (_G[name] or name) or name, icon = icon, on = plain(enabled) and true or false }
            end
        end
    end
    return stance, pips
end

local function strip(self)
    local m = mood()
    local ring = m and m[1] or C.goldSoft
    self.portrait.ring:SetVertexColor(ring[1], ring[2], ring[3])
    local dead = plain(UnitIsDead("pet")) == true
    self.portrait.art:SetDesaturated(dead)
    -- Name and level inside the bar; "Dead" in place of the percent.
    local name = plain((UnitName("pet"))) or ""
    local level = plain(UnitLevel("pet"))
    self.health.left:SetText(name .. ((level and level > 0) and ("  |cff9298a3" .. level .. "|r") or ""))
    self.dead:SetShown(dead)
    self.health.right:SetShown(not dead)
    local stance, pips = petActions()
    local parts = {}
    if stance then parts[#parts + 1] = "|cff" .. M.hexOf(C.muted[1], C.muted[2], C.muted[3]) .. stance.name .. "|r" end
    for _, p in ipairs(pips) do
        local c = p.on and C.goldSoft or C.subtle
        parts[#parts + 1] = "|cff" .. M.hexOf(c[1], c[2], c[3]) .. p.name .. (p.on and "" or " off") .. "|r"
    end
    self.tags:SetText(dead and "" or table.concat(parts, "|cff5f6672  ·  |r"))
    self.stance, self.autocasts = stance, pips
end

local function petFocus(self)
    M.setBar(self.focus, UnitPower("pet"), UnitPowerMax("pet"), M.db.smooth)
    M.paint(self.focus, M.powerColor("pet"))
end

local function buildPet()
    local p = M.player
    -- The pet's bar is its own secure unit button (click targets your pet) under your health.
    local b = M.button("pet", "pet", "WaiUnitPet", p)
    b:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT")
    b:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT")
    b:SetHeight(PET_H)
    b.health = E.vital(b, 10)
    b.health.rim:SetAllPoints(b)
    b.healthPercent = b.health.right
    b.healthColor = function() return PET_GREEN end
    b.focus = E.bar(b.health, { sheen = false, border = false })
    b.focus:SetPoint("BOTTOMLEFT", b.health.rim, "BOTTOMLEFT", 1, 1)
    b.focus:SetPoint("BOTTOMRIGHT", b.health.rim, "BOTTOMRIGHT", -1, 1)
    b.focus:SetHeight(2)
    b.focus:SetFrameLevel(b.health:GetFrameLevel() + 2)
    b.dead = E.text(b.health.top, "display", 10, C.red)
    b.dead:SetPoint("RIGHT", b.health.rim, "RIGHT", -7, 0)
    b.dead:SetText("Dead")
    b.dead:Hide()
    -- Under the right half of your portrait, clear of your level badge on its left.
    b.portrait = E.frame(T.portrait(b, 24, noop))
    b.portrait:SetPoint("RIGHT", b, "LEFT", -10, -2)
    b.auras = M.auras(b, "pet", auraConf("pet"), { grow = "RIGHT", up = true, width = CL.width })
    b.auras:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -4)
    M.update(b, M.health, M.HEALTH)
    M.update(b, petFocus, M.POWER)
    M.update(b, function(self) self.portrait:SetShown(M.db.pet.portrait); M.portrait(self, "portrait") end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, strip, { "UNIT_HAPPINESS", "PET_UI_UPDATE", "PET_BAR_UPDATE", "UNIT_FLAGS", "UNIT_NAME_UPDATE", "UNIT_LEVEL" })
    b:on("UNIT_PET", function(self) self:Refresh() end, "player")
    -- The unit tooltip, plus its mood, command and autocasts.
    b:HookScript("OnEnter", guard(function()
        if not (GameTooltip and GameTooltip:IsShown()) then return end
        local m = mood()
        if m then GameTooltip:AddLine(m[2] .. ". " .. m[3], m[1][1], m[1][2], m[1][3], true) end
        if b.stance then GameTooltip:AddLine(b.stance.name .. ": what it does when you fight.", C.muted[1], C.muted[2], C.muted[3], true) end
        for _, a in ipairs(b.autocasts or {}) do
            GameTooltip:AddLine(a.name .. (a.on and ": autocast on" or ": autocast off") .. " (right-click it on the pet bar to change).", C.muted[1], C.muted[2], C.muted[3], true)
        end
        GameTooltip:AddLine("Your pet's bar shows while you point here.", C.subtle[1], C.subtle[2], C.subtle[3], true)
        GameTooltip:Show()
    end))
    addAuras(b)
    M.pet = b

    -- Hunters and warlocks without their pet see that it's gone (dismissed, or dead and gone).
    b.none = CreateFrame("Frame", nil, p)
    b.none:SetAllPoints(b)
    b.none.box = E.border(b.none, T.alpha(C.lineStrong, 0.7), T.alpha(C.inset, 0.6))
    b.none.text = E.text(b.none, "display", 10, C.subtle)
    b.none.text:SetPoint("LEFT", 7, 0)
    b.none.text:SetText("No pet")
    b:HookScript("OnShow", function() b.none:Hide() end)
    b:HookScript("OnHide", guard(function()
        local _, class = UnitClass("player")
        b.none:SetShown(M.db.pet.enabled and (class == "HUNTER" or class == "WARLOCK"))
    end))
    b.none:Hide()

    -- Right of the minimap, level with the left plate: experience over your power bar (the player
    -- button drives it, so it shows with or without a pet), then the pet's command and autocasts.
    local block = CreateFrame("Frame", "WaiUnitPetBlock", UIParent)
    block:SetSize(CL.width, PLATE_H)
    local top = textLayer(block)
    p.xpText = E.text(top, "medium", 10, C.muted)
    p.xpText:SetPoint("TOPLEFT", block, "TOPLEFT", 1, -3)
    p.power = E.vital(block, 12)
    p.power.rim:SetPoint("TOPLEFT", 0, -(NAME_H + GAP))
    p.power.rim:SetPoint("TOPRIGHT", 0, -(NAME_H + GAP))
    p.power.rim:SetHeight(BAR_H)
    p.powerValue, p.powerPercent = p.power.left, p.power.right
    p.powerPercentBare = true
    p.powerPercentColored = true
    p.powerMode = function() return M.db.pet.powerText end
    b.tags = E.text(top, "medium", 10, C.muted)
    b.tags:SetPoint("BOTTOMLEFT", block, "BOTTOMLEFT", 1, 1)
    M.petBlock = block
    E.mover(block, "Pet", "Power and pet", { "BOTTOMLEFT", "BOTTOM", CL.side, CL.info })
end

local function applyPet(db)
    local conf, b, block, p = db.pet, M.pet, M.petBlock, M.player
    local h = db.player.bar and db.player.barHeight or 0
    block:SetSize(conf.width, PLATE_H)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    M.watch(b, conf.enabled)
    p.power.rim:SetShown(conf.power and db.player.bar)
    p.power.rim:SetHeight(math.max(h, 1))
    M.font(p.power.left, conf.powerSize)
    p.powerPercent:SetShown(conf.power and conf.powerPercent)
end

-- Target -----------------------------------------------------------------------------------------------------
-- Top centre: a round portrait (level badge in the difficulty colour) beside the name in its class or
-- reaction colour, ELITE and HORDE / ALLIANCE chips, "Level 35 · Night Elf Hunter · targeting you",
-- then a 22-tall health bar with the numbers inside and a thin power bar under it. Its target sits
-- to the right as a small frame of its own.

local FACTION = { Horde = { "HORDE", T.hex("D8433F") }, Alliance = { "ALLIANCE", T.hex("3F8CFF") } }
local TPORTRAIT = 54

local function subline(self)
    local u = self.unit
    local level = plain(UnitLevel(u))
    local parts = { "Level |cff" .. M.hexOf(M.levelColor(level)) .. ((level and level > 0) and level or "??") .. "|r" }
    local what
    if M.isPlayer(u) then
        local race, class = plain(UnitRace(u)), plain((UnitClass(u)))
        if race and class then what = race .. " " .. class else what = race or class end
    else
        what = plain(UnitCreatureFamily and UnitCreatureFamily(u)) or plain(UnitCreatureType(u))
    end
    if type(what) == "string" and what ~= "" then parts[#parts + 1] = what end
    if plain(UnitIsUnit("targettarget", "player")) == true then parts[#parts + 1] = "|cffff5a5atargeting you|r" end
    self.sub:SetText(table.concat(parts, "  ·  "))
    -- Players show which side they're on.
    local faction = M.isPlayer(u) and UnitFactionGroup and plain((UnitFactionGroup(u)))
    local f = faction and FACTION[faction]
    if f then self.faction:Set(f[1], f[2]) end
    self.faction:SetShown(f and true or false)
    self.faction:ClearAllPoints()
    self.faction:SetPoint("LEFT", self.classChip:IsShown() and self.classChip or self.nameText, "RIGHT", 6, 0)
    self.badge.text:SetTextColor(M.levelColor(level))
end

local function combo(self)
    local b = M.target
    local conf = M.db.target
    local _, class = UnitClass("player")
    local n = 0
    if conf.combo and (class == "ROGUE" or class == "DRUID") and GetComboPoints then
        n = plain(GetComboPoints("player", "target")) or 0
    end
    for i, pip in ipairs(self.pips) do
        local c = i <= n and C.gold or T.alpha(C.inset, 0.9)
        pip:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    end
    self:SetShown(n > 0 and b:IsShown())
end

local function threatGlow(self)
    local c = self:conf().threat and M.threat("player", self.unit)
    self.glow:SetShown(c ~= nil and c ~= false)
    if c then
        self.glow.border:SetBorder(c)
        self.glow.border:SetFill(T.alpha(c, 0.18))
    end
end

local function buildTarget()
    local b = M.button("target", "target", "WaiUnitTarget")
    b:SetSize(310 + TPORTRAIT + 12, 64)
    b.portrait = E.frame(T.portrait(b, TPORTRAIT, noop))
    b.portrait:SetPoint("TOPLEFT", 0, 0)
    b.badge = badge(b.portrait, "LEFT")
    b.levelText = b.badge.text
    local x = TPORTRAIT + 12
    b.nameText = E.text(b, "display", 14, C.gold)
    b.nameText:SetPoint("TOPLEFT", x, -1)
    b.nameClass, b.nameReaction = true, true
    b.classChip = M.chip(b, 8)
    b.classChip:SetPoint("LEFT", b.nameText, "RIGHT", 7, 0)
    b.faction = M.chip(b, 8)
    b.sub = E.text(b, "regular", 10, C.muted)
    b.sub:SetPoint("TOPLEFT", b.nameText, "BOTTOMLEFT", 0, -3)
    b.health = E.vital(b, 11)
    b.health.rim:SetPoint("TOPLEFT", x, -34)
    b.health.rim:SetPoint("TOPRIGHT", 0, -34)
    b.health.rim:SetHeight(22)
    b.healthValue, b.healthPercent = b.health.left, b.health.right
    b.power = E.vital(b, 9)
    b.power.rim:SetPoint("TOPLEFT", b.health.rim, "BOTTOMLEFT", 0, -2)
    b.power.rim:SetPoint("TOPRIGHT", b.health.rim, "BOTTOMRIGHT", 0, -2)
    b.power.rim:SetHeight(6)
    b.powerHides = true
    M.addPrediction(b)
    b.glow = CreateFrame("Frame", nil, b)
    b.glow:SetPoint("TOPLEFT", b.health.rim, -2, 2)
    b.glow:SetPoint("BOTTOMRIGHT", b.health.rim, 2, -2)
    b.glow.border = E.border(b.glow, C.red, T.alpha(C.red, 0.18))
    b.glow:Hide()
    M.addMark(b, b, 16):SetPoint("CENTER", b.portrait, "TOPLEFT", 6, -6)

    local pips = CreateFrame("Frame", nil, b)
    pips:SetSize(5 * 14, 4)
    pips:SetPoint("TOPLEFT", b.power.rim, "BOTTOMLEFT", 0, -3)
    pips.pips = {}
    for i = 1, 5 do
        local t = T.solid(pips, "ARTWORK", C.inset)
        t:SetSize(12, 4)
        t:SetPoint("LEFT", (i - 1) * 14, 0)
        pips.pips[i] = t
    end
    pcall(pips.RegisterUnitEvent, pips, "UNIT_POWER_FREQUENT", "player")
    pips:RegisterEvent("PLAYER_TARGET_CHANGED")
    pips:SetScript("OnEvent", M.guard(combo))
    pips:Hide()
    b.pips = pips

    b.auras = M.auras(b, "target", auraConf("target"), { grow = "CENTER", width = 310 })
    b.auras:SetPoint("TOP", b.health.rim, "BOTTOM", 0, -14)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, function(self)
        local conf = self:conf()
        self.portrait:SetShown(conf.portrait)
        M.portrait(self, conf.classIcon and "class" or "portrait")
    end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, subline, { "UNIT_TARGET", "UNIT_FACTION" })
    M.update(b, M.power, M.POWER)
    M.update(b, function() combo(pips) end)
    M.update(b, threatGlow, { "UNIT_THREAT_LIST_UPDATE" })
    b:on("UNIT_THREAT_SITUATION_UPDATE", threatGlow, "player")
    addAuras(b)
    b:on("PLAYER_TARGET_CHANGED", function(self) self:Refresh() end)
    M.target = b
    E.mover(b, "Target", "Target", { "TOP", "TOP", -40, -40 })

    M.targetCast = M.castbar("target", UIParent, castConf("target"))
    E.mover(M.targetCast, "TargetCastbar", "Target cast bar", { "TOP", "TOP", 0, -150 })
end

local function applyTarget(db)
    local b, conf = M.target, db.target
    b:SetSize(conf.width + TPORTRAIT + 12, math.max(TPORTRAIT, 34 + conf.height + (conf.powerHeight > 0 and conf.powerHeight + 2 or 0)))
    b.health.rim:SetHeight(conf.height)
    M.sizePrediction(b, conf.width, conf.height)
    b.power.rim:SetHeight(math.max(conf.powerHeight, 1))
    b.power.rim:SetShown(conf.powerHeight > 0)
    b.powerHides = conf.powerHeight > 0
    b.healthPercent:SetShown(conf.percent)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    M.watch(b, conf.enabled)
    M.targetCast:Layout()
end

-- Target of target: a small frame of its own beside the target's bar ------------------------------------------
-- "TARGETING" over its name (class or reaction colour), its round portrait, and a slim health bar
-- with the percent.

local function buildToT()
    local b = M.button("targettarget", "targettarget", "WaiUnitTargetTarget", UIParent, false)
    b:SetSize(136, 40)
    b.portrait = E.frame(T.portrait(b, 34, noop))
    b.portrait:SetPoint("LEFT", 0, 0)
    b.label = E.text(b, "medium", 8, C.subtle)
    b.label:SetPoint("TOPLEFT", 42, -2)
    b.label:SetText("TARGETING")
    b.nameText = E.text(b, "display", 11, C.text)
    b.nameText:SetPoint("TOPLEFT", b.label, "BOTTOMLEFT", 0, -2)
    b.nameText:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.nameClass, b.nameReaction = true, true
    b.health = E.vital(b, 8)
    b.health.rim:SetPoint("BOTTOMLEFT", 42, 2)
    b.health.rim:SetPoint("BOTTOMRIGHT", 0, 2)
    b.health.rim:SetHeight(8)
    b.health.left:Hide()
    b.health.right:Hide()
    M.update(b, M.title)
    M.update(b, M.health, M.HEALTH)
    M.update(b, function(self) M.portrait(self, "portrait") end, { "UNIT_PORTRAIT_UPDATE" })
    -- No event says when the target's target changes; the module's ticker polls it.
    b.poll = function(self) self:Refresh() end
    M.tot = b
    E.mover(b, "TargetTarget", "Target of target", { "TOPLEFT", "TOP", 160, -54 })
end

local function applyToT(db)
    M.tot:SetWidth(db.targettarget.width)
    M.watch(M.tot, db.targettarget.enabled)
end

-- Focus ------------------------------------------------------------------------------------------------------------

local function buildFocus()
    local b = M.button("focus", "focus", "WaiUnitFocus")
    b:SetSize(160, 28)
    b.nameText = E.text(b, "display", 11, C.gold)
    b.nameText:SetPoint("TOPLEFT")
    b.levelText = E.text(b, "display", 10, C.muted)
    b.levelText:SetPoint("LEFT", b.nameText, "RIGHT", 5, 0)
    b.levelDifficulty = true
    b.health = E.bar(b)
    b.health:SetPoint("TOPLEFT", 0, -15)
    b.healthValue = E.text(M.overlay(b.health), "display", 9, C.text)
    b.healthValue:SetPoint("RIGHT", -4, 0)
    b.healthValue:SetJustifyH("RIGHT")
    b.power = E.bar(b, { sheen = false })
    b.power:SetPoint("TOPLEFT", b.health, "BOTTOMLEFT", 0, -2)
    b.power:SetPoint("TOPRIGHT", b.health, "BOTTOMRIGHT", 0, -2)
    b.powerHides = true
    M.addPrediction(b)
    M.addMark(b, b, 14):SetPoint("RIGHT", b.health, "LEFT", -4, 0)
    b.auras = M.auras(b, "focus", auraConf("focus"), { grow = "RIGHT", width = 160 })
    b.auras:SetPoint("TOPLEFT", b, "TOPRIGHT", 6, 0)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, M.power, M.POWER)
    addAuras(b)
    b:on("PLAYER_FOCUS_CHANGED", function(self) self:Refresh() end)
    M.focus = b
    E.mover(b, "Focus", "Focus", { "TOP", "TOP", -300, -150 })

    M.focusCast = M.castbar("focus", UIParent, castConf("focus"))
    E.mover(M.focusCast, "FocusCastbar", "Focus cast bar", { "TOP", "TOP", -300, -186 })
end

local function applyFocus(db)
    local b, conf = M.focus, db.focus
    b:SetSize(conf.width, 15 + conf.height + (conf.powerHeight > 0 and conf.powerHeight + 2 or 0))
    b.health:SetSize(conf.width, conf.height)
    M.sizePrediction(b, conf.width, conf.height)
    b.power:SetHeight(math.max(conf.powerHeight, 1))
    b.powerHides = conf.powerHeight > 0
    if conf.powerHeight <= 0 then b.power:Hide() end
    b.auras.width = 120
    M.watch(b, conf.enabled)
    M.focusCast:Layout()
end

-- Boss ----------------------------------------------------------------------------------------------------------------

-- Only on clients that have boss units; Classic-era may not.
local function hasBoss()
    return (tonumber(MAX_BOSS_FRAMES) or 0) > 0 or _G.Boss1TargetFrame ~= nil
end

local function buildBoss()
    if not hasBoss() then return end
    local holder = CreateFrame("Frame", "WaiUnitBossHolder", UIParent)
    holder:SetSize(180, 5 * 50)
    holder.frames = {}
    for i = 1, 5 do
        local unit = "boss" .. i
        local b = M.button("boss", unit, "WaiUnitBoss" .. i, holder)
        b:SetSize(180, 30)
        b.nameText = E.text(b, "display", 11, C.gold)
        b.nameText:SetPoint("TOPLEFT")
        b.nameText:SetPoint("RIGHT", -40, 0)
        b.healthPercent = E.text(b, "display", 10, C.muted)
        b.healthPercent:SetPoint("TOPRIGHT")
        b.healthPercent:SetJustifyH("RIGHT")
        b.health = E.bar(b)
        b.health:SetPoint("TOPLEFT", 0, -15)
        b.healthValue = E.text(M.overlay(b.health), "display", 9, C.text)
        b.healthValue:SetPoint("LEFT", 4, 0)
        b.healthMode = "current"
        M.addMark(b, b, 14):SetPoint("RIGHT", b.health, "LEFT", -4, 0)
        b.cast = M.castbar(unit, b, function()
            local conf = M.db.boss
            return { enabled = conf.castbar, width = conf.width, height = 3, icon = false, style = "bare" }
        end)
        b.cast:SetPoint("TOPLEFT", b.health, "BOTTOMLEFT", 0, -2)
        b.auras = M.auras(b, unit, auraConf("boss"), { grow = "LEFT", width = 120 })
        b.auras:SetPoint("TOPRIGHT", b, "TOPLEFT", -8, 0)
        M.update(b, M.health, M.HEALTH)
        M.update(b, M.title, M.NAME)
        addAuras(b)
        b:on("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function(self) self:Refresh() end)
        b:on("UNIT_TARGETABLE_CHANGED", function(self) self:Refresh() end)
        holder.frames[i] = b
    end
    M.boss = holder
    E.mover(holder, "Boss", "Boss", { "RIGHT", "RIGHT", -280, 120 })
end

local function applyBoss(db)
    local holder = M.boss
    if not holder then return end
    local conf = db.boss
    local h = 15 + conf.height + 6
    for i, b in ipairs(holder.frames) do
        b:SetSize(conf.width, h)
        b.health:SetSize(conf.width, conf.height)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -(i - 1) * (h + conf.spacing))
        b.cast:Layout()
        M.watch(b, conf.enabled)
    end
    holder:SetSize(conf.width, 5 * (h + conf.spacing) - conf.spacing)
end

M.add(buildPlayer, applyPlayer)
M.add(buildPet, applyPet)
M.add(buildTarget, applyTarget)
M.add(buildToT, applyToT)
M.add(buildFocus, applyFocus)
M.add(buildBoss, applyBoss)
