-- Single-unit layouts: your health orb, mana bar and portrait, and your pet's, in the bottom cluster;
-- the target top centre with an animated portrait, faction and a wide bar, its target a small frame
-- beside it; focus and boss frames are compact. Every frame is a secure unit button on a mover; cast
-- bars have their own.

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

-- The cluster: orb, mana, portraits -------------------------------------------------------------------
-- After Guild Wars 2 (HUD.md, "Design"): your health is a glass orb in the middle of the action bars
-- (no portrait of you: the orb is you), your mana a bar across the cluster's top, and your pet stands
-- at the cluster's left end as an animated portrait (its frame is its mood, its health and focus under
-- it) over its own bar.

local CL = E.cluster
local ORB_RED = { 0.78, 0.13, 0.12 }
local PET_GREEN = { 0.25, 0.62, 0.36 }

-- Text above a frame's children: its own frame, so nothing draws over it.
local function textLayer(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
    return f
end

-- A level badge on a frame's corner: a dark disc in a gold hairline.
local function badge(host, point, x, y)
    local f = CreateFrame("Frame", nil, host)
    f:SetSize(20, 20)
    f:SetPoint("CENTER", host, point, x, y)
    f:SetFrameLevel((host:GetFrameLevel() or 1) + 8)
    local ring = T.dot(f, 20, C.goldDim, "BACKGROUND")
    ring:SetPoint("CENTER")
    local disc = T.dot(f, 18, C.bg, "BORDER")
    disc:SetPoint("CENTER")
    f.text = E.text(f, "display", 10, C.gold)
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetJustifyH("CENTER")
    return f
end

-- An animated portrait: the unit's 3D model, framed in wai's bevelled square (tools/hud_art.lua).
-- Models can't be masked round, so the frame is square with chamfered corners.
function M.model(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.back = T.solid(f, "BACKGROUND", C.inset)
    f.back:SetPoint("TOPLEFT", 3, -3)
    f.back:SetPoint("BOTTOMRIGHT", -3, 3)
    local glow = f:CreateTexture(nil, "BORDER")
    glow:SetTexture(T.SOLID)
    glow:SetPoint("TOPLEFT", 3, -3)
    glow:SetPoint("BOTTOMRIGHT", -3, 3)
    T.gradient(glow, "VERTICAL", { 0, 0, 0, 0 }, { 1, 1, 1, 0.06 })
    -- The 2D portrait under the model: what shows when the client has no model to give (a unit out
    -- of sight, some creatures in instances), instead of a black square.
    f.art = f:CreateTexture(nil, "ARTWORK")
    f.art:SetPoint("TOPLEFT", 3, -3)
    f.art:SetPoint("BOTTOMRIGHT", -3, 3)
    f.art:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    f.model = CreateFrame("PlayerModel", nil, f)
    f.model:SetPoint("TOPLEFT", 3, -3)
    f.model:SetPoint("BOTTOMRIGHT", -3, 3)
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel((f:GetFrameLevel() or 1) + 4)
    f.ring = top:CreateTexture(nil, "OVERLAY")
    f.ring:SetTexture(E.media.square)
    f.ring:SetAllPoints()
    E.paint(f.ring, C.goldSoft)
    f.top = top
    -- Sets the model only when the unit is someone else (or `force`, on UNIT_MODEL_CHANGED): setting
    -- it again reloads the model, and showing the frame from its load handler re-entered itself.
    function f:SetUnit(unit, force)
        local m = self.model
        if SetPortraitTexture then pcall(SetPortraitTexture, self.art, unit) end
        if not plain(UnitExists(unit)) then
            self.guid = nil
            if m:IsShown() then m:Hide() end
            return pcall(m.ClearModel, m)
        end
        local guid = plain(UnitGUID(unit)) or unit
        if guid == self.guid and not force then return end
        self.guid = guid
        pcall(m.ClearModel, m)
        pcall(m.SetUnit, m, unit)
        pcall(m.SetPortraitZoom, m, 1)
        pcall(m.SetCamDistanceScale, m, 1)
        -- No model file means nothing to draw: let the 2D portrait show.
        local ok, file = pcall(m.GetModelFileID, m)
        local loaded = ok and file ~= nil and not (issecretvalue and issecretvalue(file)) and file ~= 0
        if ok and issecretvalue and issecretvalue(file) then loaded = true end
        local want = loaded or not m.GetModelFileID
        if m:IsShown() ~= want then m:SetShown(want) end
    end
    -- Models arrive after a moment: show it then, once (never from inside a show).
    f.model:SetScript("OnModelLoaded", function(self)
        if self.loading or self:IsShown() then return end
        self.loading = true
        self:Show()
        self.loading = false
    end)
    return f
end

-- Player: the orb ------------------------------------------------------------------------------------------

-- In combat the orb's gold frame warms to red.
local function badges(self, event)
    local conf = self:conf()
    local fighting
    if event == "PLAYER_REGEN_DISABLED" then fighting = true
    elseif event == "PLAYER_REGEN_ENABLED" then fighting = false
    else fighting = InCombatLockdown() or plain(UnitAffectingCombat("player")) == true end
    E.paint(self.frame, (conf.combat and fighting) and T.hex("D8574A") or C.goldSoft)
end

local function buildPlayer()
    local D = CL.orb
    -- The orb is your secure unit button: click it to target yourself.
    local b = M.button("player", "player", "WaiUnitPlayer", UIParent, false)
    b.always = true
    b:SetSize(D, D)
    -- A round soft shadow under the orb (the button itself is square).
    for i, a in ipairs({ 0.32, 0.16, 0.07 }) do
        local sh = T.dot(b, D + i * 6, T.alpha(C.shadow, a), "BACKGROUND")
        sh:SetDrawLayer("BACKGROUND", -8 + i)
        sh:SetPoint("CENTER", 0, -2)
    end
    b.back = T.dot(b, D * 0.8, C.inset, "BACKGROUND")
    b.back:SetPoint("CENTER")
    -- The liquid: a vertical bar over a shaded disc, so it fills bottom-up as a sphere.
    local liquid = D * 0.76
    b.health = CreateFrame("StatusBar", nil, b)
    b.health:SetSize(liquid, liquid)
    b.health:SetPoint("CENTER")
    b.health:SetOrientation("VERTICAL")
    b.health:SetStatusBarTexture(E.media.orb)
    b.health:SetMinMaxValues(0, 1)
    b.health:SetValue(1)
    b.health.bg = b.health:CreateTexture(nil, "BACKGROUND")
    b.health.bg:SetTexture(E.media.orb)
    b.health.bg:SetAllPoints()
    b.health.bg:SetVertexColor(0.16, 0.05, 0.05, 0.9)
    b.healthColor = function() return ORB_RED end
    local glass = CreateFrame("Frame", nil, b)
    glass:SetAllPoints(b.health)
    glass:SetFrameLevel(b.health:GetFrameLevel() + 2)
    b.gloss = glass:CreateTexture(nil, "ARTWORK")
    b.gloss:SetTexture(E.media.gloss)
    b.gloss:SetAllPoints()
    local rim = CreateFrame("Frame", nil, b)
    rim:SetAllPoints()
    rim:SetFrameLevel(b.health:GetFrameLevel() + 3)
    b.frame = rim:CreateTexture(nil, "OVERLAY")
    b.frame:SetTexture(E.media.frame)
    b.frame:SetAllPoints()
    E.paint(b.frame, C.goldSoft)
    local top = textLayer(rim)
    b.textLayer = top
    b.healthValue = E.text(top, "display", 17, C.text)
    b.healthValue:SetPoint("CENTER", 0, 6)
    b.healthValue:SetJustifyH("CENTER")
    b.healthValue:SetShadowOffset(1, -1)
    b.healthPercent = E.text(top, "display", 11, T.alpha(C.text, 0.8))
    b.healthPercent:SetPoint("TOP", b.healthValue, "BOTTOM", 0, -3)
    b.healthPercent:SetJustifyH("CENTER")
    M.addMark(b, top, 16):SetPoint("CENTER", b, "TOP", 0, -6)
    b.auras = M.auras(b, "player", auraConf("player"), { grow = "LEFT", up = true, width = CL.width })
    b.auras:SetPoint("BOTTOMRIGHT", b, "TOPLEFT", 0, 8)

    -- Your mana: a bar across the whole cluster, over the bars and the orb.
    local mana = CreateFrame("Frame", "WaiUnitPower", UIParent)
    mana:SetSize(2 * CL.outer, 12)
    b.power = E.vital(mana, 9)
    b.power.rim:SetAllPoints(mana)
    b.powerValue, b.powerPercent = b.power.left, b.power.right
    b.powerPercentBare, b.powerPercentColored = true, true
    b.powerMode = function() return M.db.pet.powerText end
    b.manaFrame = mana
    E.mover(mana, "Power", "Mana", { "BOTTOM", "BOTTOM", 0, CL.mana })

    M.update(b, M.health, M.HEALTH)
    M.update(b, M.power, M.POWER)
    M.update(b, badges, { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" })
    addAuras(b)
    M.player = b
    E.mover(b, "Player", "Health orb", { "BOTTOM", "BOTTOM", 0, CL.centre - CL.orb / 2 })
end

local function applyPlayer(db)
    local b, conf = M.player, db.player
    b.healthPercent:SetShown(conf.percent)
    b.manaFrame:SetShown(db.pet.power)
    b.powerPercent:SetShown(db.pet.powerPercent)
    b.auras.width = CL.width
    b:SetShown(conf.enabled)
end

-- Pet: the left wing ---------------------------------------------------------------------------------------
-- Your pet at the cluster's left end, its top level with the mana bar: its animated portrait framed in
-- its mood (green happy, yellow content, red unhappy; the tooltip says what it means), its name and
-- level over it, its health and focus under it, and its action bar standing under that (the bars
-- module). "Dead" and "No pet" say so.

local MOOD = {
    { E.colors.reaction[1], "Unhappy", "It deals 75% damage and may run away. Feed it." },
    { E.colors.reaction[4], "Content", "It deals normal damage." },
    { E.colors.health, "Happy", "It deals 125% damage." },
}

local function mood()
    if not (M.db.pet.happiness and GetPetHappiness) then return nil end
    local _, class = UnitClass("player")
    if class ~= "HUNTER" then return nil end
    local h = plain((GetPetHappiness()))
    return type(h) == "number" and MOOD[h] or nil
end

local function petState(self)
    local m = mood()
    local ring = m and m[1] or C.goldSoft
    E.paint(self.portrait.ring, ring)
    local dead = plain(UnitIsDead("pet")) == true
    self.dead:SetShown(dead)
    self.levelText:SetShown(not dead)
end

local function petFocus(self)
    M.setBar(self.focus, UnitPower("pet"), UnitPowerMax("pet"), M.db.smooth)
    M.paint(self.focus, M.powerColor("pet"))
end

local function buildPet()
    local block = CreateFrame("Frame", "WaiUnitPetBlock", UIParent)
    block:SetSize(CL.wing, CL.wingTop)
    -- The pet's portrait and bars are its secure unit button: click to target your pet.
    local b = M.button("pet", "pet", "WaiUnitPet", block)
    b:SetAllPoints(block)
    b.portrait = M.model(b, CL.wing)
    b.portrait:SetPoint("TOP", 0, -18)
    local top = textLayer(b)
    top:SetFrameLevel(b.portrait.top:GetFrameLevel() + 4)
    -- Right-aligned to the portrait, so a long name runs outwards, never into the buff row.
    b.levelText = E.text(top, "display", 11, C.muted)
    b.levelText:SetPoint("TOPRIGHT", 0, 0)
    b.levelText:SetJustifyH("RIGHT")
    b.nameText = E.text(top, "display", 12, C.gold)
    b.nameText:SetPoint("RIGHT", b.levelText, "LEFT", -4, 0)
    b.nameText:SetJustifyH("RIGHT")
    b.dead = E.text(top, "display", 11, C.red)
    b.dead:SetPoint("CENTER", b.portrait, "CENTER", 0, 0)
    b.dead:SetText("Dead")
    b.dead:Hide()
    b.health = E.vital(b, 8)
    b.health.rim:SetPoint("TOPLEFT", b.portrait, "BOTTOMLEFT", 0, -4)
    b.health.rim:SetPoint("TOPRIGHT", b.portrait, "BOTTOMRIGHT", 0, -4)
    b.health.rim:SetHeight(7)
    b.health.left:Hide()
    b.health.right:Hide()
    b.healthColor = function() return PET_GREEN end
    b.focus = E.vital(b, 8)
    b.focus.rim:SetPoint("TOPLEFT", b.health.rim, "BOTTOMLEFT", 0, -2)
    b.focus.rim:SetPoint("TOPRIGHT", b.health.rim, "BOTTOMRIGHT", 0, -2)
    b.focus.rim:SetHeight(4)
    b.focus.left:Hide()
    b.focus.right:Hide()
    b.auras = M.auras(b, "pet", auraConf("pet"), { grow = "RIGHT", up = true, width = CL.width })
    b.auras:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 6)
    M.update(b, M.health, M.HEALTH)
    M.update(b, petFocus, M.POWER)
    M.update(b, M.title, M.NAME)
    M.update(b, function(self, event) self.portrait:SetShown(M.db.pet.portrait); self.portrait:SetUnit("pet", event == "UNIT_MODEL_CHANGED") end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, petState, { "UNIT_HAPPINESS", "PET_UI_UPDATE", "UNIT_FLAGS" })
    b:on("UNIT_PET", function(self) self:Refresh() end, "player")
    -- The unit tooltip, plus its mood.
    b:HookScript("OnEnter", guard(function()
        if not (GameTooltip and GameTooltip:IsShown()) then return end
        local m = mood()
        if m then
            GameTooltip:AddLine(m[2] .. ". " .. m[3], m[1][1], m[1][2], m[1][3], true)
            GameTooltip:Show()
        end
    end))
    addAuras(b)
    M.pet = b

    -- Hunters and warlocks without their pet see that it's gone (dismissed, or dead and gone).
    b.none = CreateFrame("Frame", nil, block)
    b.none:SetAllPoints(block)
    local empty = b.none:CreateTexture(nil, "ARTWORK")
    empty:SetTexture(E.media.square)
    empty:SetSize(CL.wing, CL.wing)
    empty:SetPoint("TOP", 0, -18)
    E.paint(empty, T.alpha(C.lineStrong, 0.8))
    b.none.text = E.text(b.none, "display", 11, C.subtle)
    b.none.text:SetPoint("CENTER", empty, "CENTER", 0, 0)
    b.none.text:SetText("No pet")
    b:HookScript("OnShow", function() b.none:Hide() end)
    b:HookScript("OnHide", guard(function()
        local _, class = UnitClass("player")
        b.none:SetShown(M.db.pet.enabled and (class == "HUNTER" or class == "WARLOCK"))
    end))
    b.none:Hide()
    M.petBlock = block
    E.mover(block, "Pet", "Your pet", { "TOPRIGHT", "BOTTOM", -CL.outer - 12, CL.petTop })
end

local function applyPet(db)
    M.watch(M.pet, db.pet.enabled)
    M.pet.auras.width = CL.width
end

-- Target -----------------------------------------------------------------------------------------------------
-- Top centre: a round portrait (level badge in the difficulty colour) beside the name in its class or
-- reaction colour, ELITE and HORDE / ALLIANCE chips, "Level 35 · Night Elf Hunter · targeting you",
-- then a 22-tall health bar with the numbers inside and a thin power bar under it. Its target sits
-- to the right as a small frame of its own.

-- Players' side as the game's own crest, set into the portrait frame's corner.
local FACTION = { Horde = "Interface\\TargetingFrame\\UI-PVP-Horde", Alliance = "Interface\\TargetingFrame\\UI-PVP-Alliance" }
local TPORTRAIT = 54

local function subline(self)
    local u = self.unit
    local level = plain(UnitLevel(u))
    local parts = { "Level |cff" .. M.hexOf(M.levelColor(level)) .. ((level and level > 0) and level or "??") .. "|r" }
    if self.kind then parts[1] = parts[1] .. " |cff" .. M.hexOf(self.kind[2][1], self.kind[2][2], self.kind[2][3]) .. self.kind[1] .. "|r" end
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
    local crest = faction and FACTION[faction]
    if crest then self.faction:SetTexture(crest) end
    self.faction:SetShown(crest and true or false)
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
    b.portrait = M.model(b, TPORTRAIT)
    b.portrait:SetPoint("TOPLEFT", 0, 0)
    b.badge = badge(b.portrait, "BOTTOMLEFT", 4, 4)
    b.levelText = b.badge.text
    local x = TPORTRAIT + 12
    b.nameText = E.text(b, "display", 14, C.gold)
    b.nameText:SetPoint("TOPLEFT", x, -1)
    b.nameClass, b.nameReaction = true, true
    -- Elite, rare and boss: the wing behind the portrait, its pivot under the portrait's centre.
    local wing = CreateFrame("Frame", nil, b)
    wing:SetFrameLevel(math.max(0, (b.portrait:GetFrameLevel() or 1) - 1))
    wing:SetAllPoints(b.portrait)
    b.wing = wing:CreateTexture(nil, "BACKGROUND")
    b.wing:SetTexture(E.media.wing)
    b.wing:SetSize(TPORTRAIT * 1.6, TPORTRAIT * 1.6)
    b.wing:SetPoint("BOTTOMRIGHT", b.portrait, "CENTER", TPORTRAIT * 1.6 * 28 / 128, -TPORTRAIT * 1.6 * 28 / 128)
    b.wing:Hide()
    -- The faction crest, set into the frame's top-right corner.
    b.faction = b.portrait.top:CreateTexture(nil, "OVERLAY", nil, 2)
    b.faction:SetSize(30, 30)
    b.faction:SetPoint("CENTER", b.portrait, "TOPRIGHT", -2, -2)
    b.faction:SetTexCoord(0.02, 0.62, 0.02, 0.62)
    b.faction:Hide()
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
    M.update(b, function(self, event)
        local conf = self:conf()
        self.portrait:SetShown(conf.portrait)
        self.portrait:SetUnit(self.unit, event == "UNIT_MODEL_CHANGED")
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
    -- Short screens: right, left of the quest tracker and under the target of target.
    E.mover(holder, "Boss", "Boss", E.compact and { "TOPRIGHT", "TOPRIGHT", -262, -100 } or { "RIGHT", "RIGHT", -280, 120 })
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
