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
local guard = M.guard

local function noop() end
local function auraConf(key) return function() return M.db[key].auras end end
local function castConf(key) return function() return M.db[key].castbar end end
local function addAuras(b)
    b.updates[#b.updates + 1] = function(self) self.auras.Update(self.auras) end
end

-- The player's and pet's blocks -------------------------------------------------------------------
-- They hug the ring above the bars (HUD.md, "Design"), mirrored: the player's right-aligned on the
-- left, the pet's left-aligned on the right. The ring's arcs are the health and power bars, so the
-- blocks carry the numbers, each with a small label in its arc's colour ("88% health" by the left
-- arc's green, "72% mana" by the right arc's blue): no second bar telling the same thing.
-- Two rows, 46 high: the numbers (Friz 20) along the bottom, the name row (or the pet's strip) above.

local CL = E.cluster
local BLOCK_W, BLOCK_H, NAME_Y = 260, 46, 28

-- Text above a frame's children: its own frame, so nothing draws over it.
local function textLayer(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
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

-- "88% health": the percent, then what it is, in the health arc's colour.
local function healthLabel(self)
    local p = not M.status("player") and M.percent("player")
    if type(p) ~= "string" and not M.secret(p) then p = nil end
    local ok, s = pcall(function()
        if type(p) == "nil" then return "health" end
        return p .. " health"
    end)
    self.healthPercent:SetText(ok and s or "")
    local c = M.ringHealthColor and M.ringHealthColor() or E.colors.health
    self.healthPercent:SetTextColor(c[1], c[2], c[3])
end

local function buildPlayer()
    local b = M.button("player", "player", "WaiUnitPlayer", UIParent, false)
    b.always = true
    b:SetSize(BLOCK_W, BLOCK_H)
    -- Off by default: the ring's left arc is the health bar. On: a slim bar under the numbers.
    b.health = E.bar(b, { sheen = false })
    b.health:SetPoint("BOTTOMLEFT")
    b.health:SetPoint("BOTTOMRIGHT")
    b.health:SetHeight(3)
    M.addPrediction(b)
    local top = textLayer(b)
    b.textLayer = top
    b.healthValue = E.text(top, "display", 20, C.text)
    b.healthValue:SetJustifyH("RIGHT")
    b.healthPercent = E.text(top, "display", 11, E.colors.health)
    b.healthPercent:SetJustifyH("RIGHT")
    b.healthPercent:SetPoint("BOTTOMRIGHT", b.healthValue, "BOTTOMLEFT", -8, 3)
    b.nameText = E.text(top, "display", 13, C.gold)
    b.nameText:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, NAME_Y)
    b.nameText:SetJustifyH("RIGHT")
    b.levelText = E.text(top, "display", 12, C.muted)
    b.levelText:SetPoint("BOTTOMRIGHT", b.nameText, "BOTTOMLEFT", -6, 0)
    b.levelText:SetJustifyH("RIGHT")
    b.combat = M.chip(top, 9)
    b.combat:SetPoint("RIGHT", b.levelText, "LEFT", -8, 1)
    b.combat:Set("Combat", C.red, T.alpha(C.redBg, 0.9))
    b.resting = M.chip(top, 9)
    b.resting:SetPoint("RIGHT", b.levelText, "LEFT", -8, 1)
    b.resting:Set("Resting", C.muted, T.alpha(C.panel, 0.8))
    M.addMark(b, top, 14):SetPoint("RIGHT", b.nameText, "LEFT", -4, 0)
    M.addLeader(b, top, 12):SetPoint("BOTTOMLEFT", b.nameText, "TOPRIGHT", -8, 0)
    b.auras = M.auras(b, "player", auraConf("player"), { grow = "LEFT", up = true, width = BLOCK_W })
    b.auras:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 8)
    M.update(b, M.health, M.HEALTH)
    M.update(b, healthLabel, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, M.power, M.POWER)
    M.update(b, badges, { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING" })
    b:on("PLAYER_LEVEL_UP", M.title)
    addAuras(b)
    M.player = b
    E.mover(b, "Player", "Player", { "BOTTOMRIGHT", "BOTTOM", -CL.side, CL.info })

    M.playerCast = M.castbar("player", UIParent, castConf("player"))
    E.mover(M.playerCast, "PlayerCastbar", "Player cast bar", { "BOTTOM", "BOTTOM", 0, CL.margin + CL.ring + 22 })
end

local function applyPlayer(db)
    local b, conf = M.player, db.player
    b:SetSize(conf.width, BLOCK_H)
    M.font(b.nameText, conf.nameSize)
    M.font(b.levelText, conf.nameSize - 1)
    M.font(b.healthValue, conf.numberSize)
    b.health:SetShown(conf.bar)
    b.health:SetHeight(conf.barHeight)
    b.healthPercent:SetShown(conf.percent)
    b.healthValue:ClearAllPoints()
    b.healthValue:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, conf.bar and conf.barHeight + 3 or 0)
    M.sizePrediction(b, conf.width, conf.barHeight)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    b:SetShown(conf.enabled)
    M.playerCast:Layout()
end

-- Pet ---------------------------------------------------------------------------------------------------
-- What a hunter glances at, in one strip: a round portrait whose ring is the pet's mood, its name
-- and level, a health line over a focus line, the command it's on (aggressive, defensive, passive)
-- and its autocast abilities (gold ring: on; dim: off). Dead and "no pet" say so in words.

local MOOD = {
    { E.colors.reaction[1], "Unhappy", "It deals 75% damage and may run away. Feed it." },
    { E.colors.reaction[4], "Content", "It deals normal damage." },
    { E.colors.health, "Happy", "It deals 125% damage." },
}
local STANCES = { PET_MODE_AGGRESSIVE = "Aggressive", PET_MODE_DEFENSIVE = "Defensive", PET_MODE_PASSIVE = "Passive", PET_MODE_ASSIST = "Assist" }
local PIPS = 3
local STRIP_H = 18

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
    -- Long names stop short of the bars; most fit whole.
    local fs = self.nameText
    fs:SetWidth(0)
    local w = plain(fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 80
    fs:SetWidth(math.min(104, w * 1.1 + 2))
    local m = mood()
    local ring = m and m[1] or C.goldSoft
    self.portrait.ring:SetVertexColor(ring[1], ring[2], ring[3])
    local dead = plain(UnitIsDead("pet")) == true
    self.dead:SetShown(dead)
    self.health:SetShown(not dead)
    self.focus:SetShown(not dead)
    self.portrait.art:SetDesaturated(dead)
    local stance, pips = petActions()
    self.stance:SetShown(stance ~= nil and not dead)
    if stance then self.stance.icon:SetTexture(stance.icon) end
    self.stance.name = stance and stance.name
    local x = 0
    for i, pip in ipairs(self.pips) do
        local p = pips[i]
        pip:SetShown(p ~= nil and not dead)
        if p then
            pip.icon:SetTexture(p.icon)
            pip.icon:SetDesaturated(not p.on)
            pip.icon:SetAlpha(p.on and 1 or 0.45)
            pip.border:SetBorder(p.on and C.gold or T.alpha(C.lineStrong, 0.8))
            pip.name, pip.on = p.name, p.on
            x = i
        end
    end
    self.shownPips = x
end

local function petFocus(self)
    M.setBar(self.focus, UnitPower("pet"), UnitPowerMax("pet"), M.db.smooth)
    M.paint(self.focus, M.powerColor("pet"))
end

local function tip(frame, title, line)
    frame:SetScript("OnEnter", function(self) T.tooltip(self, title(self), line and line(self) or nil) end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function buildPet()
    local block = CreateFrame("Frame", "WaiUnitPetBlock", UIParent)
    block:SetSize(BLOCK_W, BLOCK_H)
    local b = M.button("pet", "pet", "WaiUnitPet", block)
    b:SetPoint("BOTTOMLEFT", block, "BOTTOMLEFT", 0, NAME_Y)
    b:SetSize(BLOCK_W, STRIP_H)
    b.portrait = T.portrait(b, STRIP_H, noop)
    b.portrait:SetPoint("LEFT")
    b.nameText = E.text(b, "display", 12, C.gold)
    b.nameText:SetPoint("LEFT", b.portrait, "RIGHT", 6, 0)
    b.nameText:SetWordWrap(false)
    b.levelText = E.text(b, "display", 11, C.muted)
    b.levelText:SetPoint("LEFT", b.nameText, "RIGHT", 5, 0)
    -- Health over focus: two hairline bars, the pet's state at a glance.
    b.health = E.bar(b, { sheen = false, border = false })
    b.health:SetSize(46, 3)
    b.health:SetPoint("BOTTOMLEFT", b.levelText, "RIGHT", 9, 1)
    b.focus = E.bar(b, { sheen = false, border = false })
    b.focus:SetSize(46, 2)
    b.focus:SetPoint("TOPLEFT", b.health, "BOTTOMLEFT", 0, -1)
    b.dead = E.text(b, "display", 11, C.red)
    b.dead:SetPoint("LEFT", b.levelText, "RIGHT", 9, 0)
    b.dead:SetText("Dead")
    b.dead:Hide()
    -- Its command, then its autocast abilities.
    b.stance = CreateFrame("Frame", nil, b)
    b.stance:SetSize(14, 14)
    b.stance:SetPoint("LEFT", b.health, "RIGHT", 10, -1)
    b.stance.border = E.border(b.stance, C.goldDim, C.inset)
    b.stance.icon = b.stance:CreateTexture(nil, "ARTWORK")
    b.stance.icon:SetPoint("TOPLEFT", T.px(), -T.px())
    b.stance.icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    b.stance.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.stance:EnableMouse(true)
    tip(b.stance, function(self) return self.name or "Command" end, function() return "What your pet does when you fight." end)
    b.pips = {}
    for i = 1, PIPS do
        local pip = CreateFrame("Frame", nil, b)
        pip:SetSize(14, 14)
        pip:SetPoint("LEFT", i == 1 and b.stance or b.pips[i - 1], "RIGHT", i == 1 and 6 or 3, 0)
        pip.border = E.border(pip, C.gold, C.inset)
        pip.icon = pip:CreateTexture(nil, "ARTWORK")
        pip.icon:SetPoint("TOPLEFT", T.px(), -T.px())
        pip.icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
        pip.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pip:EnableMouse(true)
        tip(pip, function(self) return self.name or "" end, function(self) return self.on and "Autocast on. Right-click it on the pet bar to turn it off." or "Autocast off. Right-click it on the pet bar to turn it on." end)
        pip:Hide()
        b.pips[i] = pip
    end
    b.auras = M.auras(b, "pet", auraConf("pet"), { grow = "RIGHT", up = true, width = BLOCK_W })
    b.auras:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 6)
    M.update(b, M.health, M.HEALTH)
    M.update(b, petFocus, M.POWER)
    M.update(b, M.title, M.NAME)
    M.update(b, function(self) self.portrait:SetShown(M.db.pet.portrait); M.portrait(self, "portrait") end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, strip, { "UNIT_HAPPINESS", "PET_UI_UPDATE", "PET_BAR_UPDATE", "UNIT_FLAGS" })
    b:on("UNIT_PET", function(self) self:Refresh() end, "player")
    -- The unit tooltip, plus its mood.
    b:HookScript("OnEnter", guard(function()
        local m = mood()
        if m and GameTooltip and GameTooltip:IsShown() then
            GameTooltip:AddLine(m[2] .. ". " .. m[3], m[1][1], m[1][2], m[1][3], true)
            GameTooltip:Show()
        end
    end))
    addAuras(b)
    M.pet = b

    -- Hunters and warlocks without their pet see that it's gone (dismissed, or dead and gone).
    b.none = CreateFrame("Frame", nil, block)
    b.none:SetAllPoints(b)
    b.none.ring = b.none:CreateTexture(nil, "ARTWORK")
    b.none.ring:SetTexture(T.RING)
    b.none.ring:SetSize(STRIP_H, STRIP_H)
    b.none.ring:SetPoint("LEFT")
    E.paint(b.none.ring, C.lineStrong)
    b.none.text = E.text(b.none, "display", 12, C.subtle)
    b.none.text:SetPoint("LEFT", b.none.ring, "RIGHT", 6, 0)
    b.none.text:SetText("No pet")
    b:HookScript("OnShow", function() b.none:Hide() end)
    b:HookScript("OnHide", guard(function()
        local _, class = UnitClass("player")
        b.none:SetShown(M.db.pet.enabled and (class == "HUNTER" or class == "WARLOCK"))
    end))
    b.none:Hide()

    -- The player's power lives here, mirroring health across the ring; the player button drives it,
    -- so it shows with or without a pet.
    local p = M.player
    p.power = E.bar(block, { sheen = false })
    p.power:SetPoint("BOTTOMLEFT")
    p.power:SetPoint("BOTTOMRIGHT")
    p.power:SetHeight(3)
    local top = textLayer(block)
    p.powerValue = E.text(top, "display", 20, C.text)
    p.powerPercent = E.text(top, "display", 11, C.muted)
    p.powerPercent:SetPoint("BOTTOMLEFT", p.powerValue, "BOTTOMRIGHT", 8, 3)
    p.powerMode = function() return M.db.pet.powerText end
    p.powerPercentColored = true
    M.petBlock = block
    E.mover(block, "Pet", "Pet and power", { "BOTTOMLEFT", "BOTTOM", CL.side, CL.info })
end

local function applyPet(db)
    local conf, b, block, p = db.pet, M.pet, M.petBlock, M.player
    local plate = db.player.bar
    block:SetSize(conf.width, BLOCK_H)
    b:SetWidth(conf.width)
    b.auras.width = conf.width
    b.auras:SetWidth(conf.width)
    M.watch(b, conf.enabled)
    p.power:SetShown(conf.power and plate)
    p.power:SetHeight(db.player.barHeight)
    p.powerValue:SetShown(conf.power)
    p.powerPercent:SetShown(conf.power and conf.powerPercent)
    M.font(p.powerValue, conf.powerSize)
    p.powerValue:ClearAllPoints()
    p.powerValue:SetPoint("BOTTOMLEFT", block, "BOTTOMLEFT", 0, plate and db.player.barHeight + 3 or 0)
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
