-- Single-unit layouts, after the concept: the player and power plates flank the ring above the bars
-- (a gold name row over a bar with the numbers inside it, the ring-side end marked in gold); the
-- pet sits in the power plate's name row; the target sits top centre with a round portrait, a wide
-- bar and its target as a chip; focus and boss frames are compact. With player.bar off the plates
-- fall back to big numbers over the world. Every frame is a secure unit button on a mover; cast bars
-- have their own.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.units
local plain = M.plain

local function noop() end
local function auraConf(key) return function() return M.db[key].auras end end
local function castConf(key) return function() return M.db[key].castbar end end
local function addAuras(b)
    b.updates[#b.updates + 1] = function(self) self.auras.Update(self.auras) end
end

-- Plates ------------------------------------------------------------------------------------------------
-- Both plates share one shape so they mirror across the ring: a 16px name row, a 4px gap, the bar.

local ROW, GAP = 16, 4

-- Text above a bar: its own frame, so the bar (a child frame) never draws over it.
local function textLayer(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
    return f
end

-- A 2px goldSoft edge at the bar's ring-side end.
local function accent(layer, bar, side)
    local t = T.solid(layer, "OVERLAY", C.goldSoft)
    t:SetWidth(2)
    t:SetPoint("TOP" .. side, bar, "TOP" .. side)
    t:SetPoint("BOTTOM" .. side, bar, "BOTTOM" .. side)
    return t
end

local function plateHeight(conf)
    return conf.bar and ROW + GAP + conf.barHeight or 40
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

local function buildPlayer()
    local b = M.button("player", "player", "WaiUnitPlayer", UIParent, false)
    b.always = true
    b:SetSize(200, 38)
    b.health = E.bar(b)
    b.health:SetPoint("BOTTOMLEFT")
    b.health:SetPoint("BOTTOMRIGHT")
    M.addPrediction(b)
    local top = textLayer(b)
    b.textLayer = top
    b.healthValue = E.text(top, "display", 12, C.text)
    b.healthValue:SetJustifyH("RIGHT")
    b.healthPercent = E.text(top, "display", 10, C.muted)
    b.nameText = E.text(top, "display", 12, C.gold)
    b.nameText:SetPoint("TOPRIGHT")
    b.nameText:SetJustifyH("RIGHT")
    b.levelText = E.text(top, "display", 12, C.muted)
    b.levelText:SetPoint("RIGHT", b.nameText, "LEFT", -5, 0)
    b.accent = accent(top, b.health, "RIGHT")
    b.combat = M.chip(top, 9)
    b.combat:SetPoint("RIGHT", b.levelText, "LEFT", -7, 0)
    b.combat:Set("× Combat", C.red, T.alpha(C.redBg, 0.9))
    b.resting = M.chip(top, 9)
    b.resting:SetPoint("RIGHT", b.levelText, "LEFT", -7, 0)
    b.resting:Set("Resting", C.muted, T.alpha(C.panel, 0.8))
    M.addMark(b, top, 14):SetPoint("LEFT", b, "TOPRIGHT", 4, -7)
    M.addLeader(b, top, 12):SetPoint("LEFT", b, "TOPRIGHT", 20, -7)
    b.auras = M.auras(b, "player", auraConf("player"), { grow = "LEFT", up = true, width = 200 })
    b.auras:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 6)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, M.power, M.POWER)
    M.update(b, badges, { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING" })
    b:on("PLAYER_LEVEL_UP", M.title)
    addAuras(b)
    M.player = b
    -- Above bar 1 (top at 141), the ring-side edge on the left block's (x -99).
    E.mover(b, "Player", "Player", { "BOTTOM", "BOTTOM", -199, 147 })

    M.playerCast = M.castbar("player", UIParent, castConf("player"))
    E.mover(M.playerCast, "PlayerCastbar", "Player cast bar", { "BOTTOM", "BOTTOM", 0, 194 })
end

local function applyPlayer(db)
    local b, conf = M.player, db.player
    b:SetSize(conf.width, plateHeight(conf))
    M.font(b.nameText, conf.nameSize)
    M.font(b.levelText, conf.nameSize)
    b.health:SetShown(conf.bar)
    b.health:SetHeight(conf.barHeight)
    b.accent:SetShown(conf.bar)
    b.healthPercent:SetShown(conf.percent)
    b.healthValue:ClearAllPoints()
    b.healthPercent:ClearAllPoints()
    if conf.bar then
        -- Numbers inside the bar: the value at the ring end, the percent at the outer end.
        M.font(b.healthValue, math.min(conf.numberSize, math.max(9, conf.barHeight - 4)))
        b.healthValue:SetPoint("RIGHT", b.health, "RIGHT", -7, 0)
        b.healthPercent:SetPoint("LEFT", b.health, "LEFT", 6, 0)
    else
        M.font(b.healthValue, conf.numberSize)
        b.healthValue:SetPoint("BOTTOMRIGHT")
        b.healthPercent:SetPoint("BOTTOMRIGHT", b.healthValue, "BOTTOMLEFT", -6, 2)
    end
    M.sizePrediction(b, conf.width, conf.barHeight)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    b:SetShown(conf.enabled)
    M.playerCast:Layout()
end

-- Pet and power ------------------------------------------------------------------------------------------

local HAPPY = { { 0.85, 0.26, 0.25 }, { 0.91, 0.77, 0.28 }, { 0.31, 0.75, 0.42 } }
local function happiness(self)
    local conf = M.db.pet
    local h = GetPetHappiness and plain(GetPetHappiness())
    local _, class = UnitClass("player")
    local on = conf.happiness and class == "HUNTER" and type(h) == "number" and HAPPY[h] ~= nil
    self.happy:SetShown(on and true or false)
    if not on then return end
    self.happy:SetMinMaxValues(0, 3)
    self.happy:SetValue(h)
    M.paint(self.happy, HAPPY[h])
end

-- Pet auras sit at the right end of the pet's row, one row of small icons, so nothing stacks into the
-- debuffs above.
local PET_AURAS = 72

local function buildPet()
    local block = CreateFrame("Frame", "WaiUnitPetBlock", UIParent)
    block:SetSize(200, 38)
    local b = M.button("pet", "pet", "WaiUnitPet", block)
    b:SetPoint("TOPLEFT")
    b:SetSize(200, ROW)
    b.portrait = T.portrait(b, 16, noop)
    b.portrait:SetPoint("LEFT")
    b.nameText = E.text(b, "display", 11, C.gold)
    b.nameText:SetPoint("LEFT", b.portrait, "RIGHT", 6, 0)
    b.nameText:SetWordWrap(false)
    b.levelText = E.text(b, "display", 11, C.muted)
    b.levelText:SetPoint("LEFT", b.nameText, "RIGHT", 5, 0)
    b.health = E.bar(b, { sheen = false, border = false })
    b.health:SetSize(36, 3)
    b.health:SetPoint("LEFT", b.levelText, "RIGHT", 8, 0)
    b.happy = E.bar(b, { sheen = false, border = false })
    b.happy:SetSize(20, 3)
    b.happy:SetPoint("LEFT", b.health, "RIGHT", 4, 0)
    b.auras = M.auras(b, "pet", auraConf("pet"), { grow = "LEFT", up = true, width = PET_AURAS })
    b.auras:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 1)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, function(self) self.portrait:SetShown(M.db.pet.portrait); M.portrait(self, "portrait") end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, happiness, { "UNIT_HAPPINESS", "PET_UI_UPDATE" })
    b:on("UNIT_PET", function(self) self:Refresh() end, "player")
    addAuras(b)
    M.pet = b

    -- The player's power lives here (the concept mirrors health and power either side of the ring),
    -- but the player button drives it, so it shows with or without a pet.
    local p = M.player
    p.power = E.bar(block)
    p.power:SetPoint("BOTTOMLEFT")
    p.power:SetPoint("BOTTOMRIGHT")
    local top = textLayer(block)
    p.powerValue = E.text(top, "display", 12, C.text)
    p.powerPercent = E.text(top, "display", 10, C.muted)
    p.powerAccent = accent(top, p.power, "LEFT")
    p.powerMode = function() return M.db.pet.powerText end
    M.petBlock = block
    E.mover(block, "Pet", "Pet and power", { "BOTTOM", "BOTTOM", 199, 147 })
end

local function applyPet(db)
    local conf, b, block, p = db.pet, M.pet, M.petBlock, M.player
    local plate = db.player.bar
    block:SetSize(conf.width, plateHeight(db.player))
    b:SetWidth(conf.width)
    b.nameText:SetWidth(math.max(40, conf.width - PET_AURAS - 100))
    b.auras.width = PET_AURAS
    b.auras:SetWidth(PET_AURAS)
    M.watch(b, conf.enabled)
    p.power:SetShown(conf.power and plate)
    p.power:SetHeight(db.player.barHeight)
    p.powerAccent:SetShown(conf.power and plate)
    p.powerValue:SetShown(conf.power)
    p.powerPercent:SetShown(conf.power and conf.powerPercent)
    p.powerValue:ClearAllPoints()
    p.powerPercent:ClearAllPoints()
    if plate then
        -- Mirrors the health plate: the value at the ring end, "72% mana" at the outer end.
        M.font(p.powerValue, math.min(conf.powerSize, math.max(9, db.player.barHeight - 4)))
        p.powerValue:SetPoint("LEFT", p.power, "LEFT", 7, 0)
        p.powerPercent:SetPoint("RIGHT", p.power, "RIGHT", -6, 0)
    else
        M.font(p.powerValue, conf.powerSize)
        p.powerValue:SetPoint("BOTTOMLEFT", block, "BOTTOMLEFT")
        p.powerPercent:SetPoint("BOTTOMLEFT", p.powerValue, "BOTTOMRIGHT", 6, 2)
    end
end

-- Target -----------------------------------------------------------------------------------------------------

-- "Level 35 · Furbolg · targeting you", then the header is re-centred over the bar.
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
    if plain(UnitIsUnit("targettarget", "player")) == true then parts[#parts + 1] = "targeting you" end
    self.sub:SetText(table.concat(parts, " · "))
    local portrait = self.portrait:IsShown() and 44 or 0
    local nw = plain(self.nameText:GetStringWidth()) or 140
    local cw = self.classChip:IsShown() and (plain(self.classChip:GetWidth()) or 30) + 6 or 0
    local sw = plain(self.sub:GetStringWidth()) or 140
    self.head:SetWidth(portrait + math.max(nw + cw, sw))
    self.nameText:ClearAllPoints()
    self.nameText:SetPoint("TOPLEFT", portrait, -3)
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
    b:SetSize(310, 60)
    b.head = CreateFrame("Frame", nil, b)
    b.head:SetSize(220, 36)
    b.head:SetPoint("TOP", 0, 0)
    b.portrait = T.portrait(b.head, 36, noop)
    b.portrait:SetPoint("LEFT")
    b.nameText = E.text(b.head, "display", 13, C.gold)
    b.nameText:SetPoint("TOPLEFT", 44, -3)
    b.classChip = M.chip(b.head, 8)
    b.classChip:SetPoint("LEFT", b.nameText, "RIGHT", 6, 0)
    b.sub = E.text(b.head, "display", 10, C.muted)
    b.sub:SetPoint("TOPLEFT", b.nameText, "BOTTOMLEFT", 0, -4)
    b.health = E.bar(b)
    b.health:SetPoint("TOPLEFT", 0, -40)
    local over = M.overlay(b.health)
    b.healthValue = E.text(over, "display", 10, C.text)
    b.healthValue:SetPoint("LEFT", 6, 0)
    b.healthPercent = E.text(over, "display", 10, C.text)
    b.healthPercent:SetPoint("RIGHT", -6, 0)
    b.healthPercent:SetJustifyH("RIGHT")
    b.power = E.bar(b, { sheen = false })
    b.power:SetPoint("TOPLEFT", b.health, "BOTTOMLEFT", 0, -2)
    b.power:SetPoint("TOPRIGHT", b.health, "BOTTOMRIGHT", 0, -2)
    b.powerHides = true
    M.addPrediction(b)
    b.glow = CreateFrame("Frame", nil, b)
    b.glow:SetPoint("TOPLEFT", b.health, -2, 2)
    b.glow:SetPoint("BOTTOMRIGHT", b.health, 2, -2)
    b.glow.border = E.border(b.glow, C.red, T.alpha(C.red, 0.18))
    b.glow:Hide()
    M.addMark(b, b.head, 16):SetPoint("CENTER", b.portrait, "TOPLEFT", 4, -4)

    local pips = CreateFrame("Frame", nil, b)
    pips:SetSize(5 * 14, 4)
    pips:SetPoint("TOPLEFT", b.power, "BOTTOMLEFT", 0, -3)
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
    b.auras:SetPoint("TOP", b, "BOTTOM", 0, -34)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, function(self)
        local conf = self:conf()
        self.portrait:SetShown(conf.portrait)
        M.portrait(self, conf.classIcon and "class" or "portrait")
    end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, subline, { "UNIT_TARGET" })
    M.update(b, M.power, M.POWER)
    M.update(b, function() combo(pips) end)
    M.update(b, threatGlow, { "UNIT_THREAT_LIST_UPDATE" })
    b:on("UNIT_THREAT_SITUATION_UPDATE", threatGlow, "player")
    addAuras(b)
    b:on("PLAYER_TARGET_CHANGED", function(self) self:Refresh() end)
    M.target = b
    E.mover(b, "Target", "Target", { "TOP", "TOP", 0, -50 })

    M.targetCast = M.castbar("target", UIParent, castConf("target"))
    E.mover(M.targetCast, "TargetCastbar", "Target cast bar", { "TOP", "TOP", 0, -130 })
end

local function applyTarget(db)
    local b, conf = M.target, db.target
    b:SetSize(conf.width, 40 + conf.height + (conf.powerHeight > 0 and conf.powerHeight + 2 or 0))
    b.health:SetSize(conf.width, conf.height)
    M.sizePrediction(b, conf.width, conf.height)
    b.power:SetHeight(math.max(conf.powerHeight, 1))
    b.powerHides = conf.powerHeight > 0
    if conf.powerHeight <= 0 then b.power:Hide() end
    b.healthPercent:SetShown(conf.percent)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    M.watch(b, conf.enabled)
    M.targetCast:Layout()
end

-- Target of target: a chip beside the target's bar -------------------------------------------------------------

local function buildToT()
    local b = M.button("targettarget", "targettarget", "WaiUnitTargetTarget", UIParent, false)
    b:SetSize(96, 18)
    b.box = T.box(b, 9, T.alpha(C.panel, 0.85), C.line)
    b.dot = T.dot(b, 9, C.goldSoft)
    b.dot:SetPoint("LEFT", 6, 0)
    b.nameText = E.text(b, "display", 10, C.text)
    b.nameText:SetPoint("LEFT", b.dot, "RIGHT", 5, 0)
    b.nameText:SetPoint("RIGHT", -7, 0)
    b.nameClass, b.nameReaction = true, true
    M.update(b, M.title)
    M.update(b, function(self)
        local c = M.healthColor(self.unit)
        self.dot:SetVertexColor(c[1], c[2], c[3])
    end)
    -- No event says when the target's target changes; the module's ticker polls it.
    b.poll = function(self) self:Refresh() end
    b:HookScript("OnEnter", function(self) self.box:SetBorder(C.goldSoft) end)
    b:HookScript("OnLeave", function(self) self.box:SetBorder(C.line) end)
    M.tot = b
    E.mover(b, "TargetTarget", "Target of target", { "TOP", "TOP", 211, -100 })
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
