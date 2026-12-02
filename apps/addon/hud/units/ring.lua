-- The HUD ring round the minimap: player health on the left arc, power on the right, experience as a
-- thin inner ring. Health and power are secret, so no angle is ever computed: each arc is a half-ring
-- texture in a vertical StatusBar, which reveals it bottom-up as the client fills the bar. XP is
-- readable, so its ring runs clockwise all the way round: the left half fills bottom-up for the first
-- 50%, the right half top-down for the rest. Purely visual; it never takes the mouse.
-- Textures come from tools/units_textures.lua.

local _, ns = ...
local E = ns.E
local T = E.T
local M = E.modules.units
local plain = M.plain

local MEDIA = M.MEDIA

local function half(parent, file, side, reverse)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(MEDIA .. file .. ".tga")
    bar:SetOrientation("VERTICAL")
    if reverse and bar.SetReverseFill then bar:SetReverseFill(true) end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:EnableMouse(false)
    bar:SetPoint("TOP" .. side)
    bar:SetPoint("BOTTOM" .. side)
    bar.track = bar:CreateTexture(nil, "BACKGROUND")
    bar.track:SetTexture(MEDIA .. file .. ".tga")
    bar.track:SetAllPoints()
    return bar
end

local function track(bar, c, a)
    bar.track:SetVertexColor(c[1] * 0.35, c[2] * 0.35, c[3] * 0.35, a)
end

local Ring = {}

function Ring:Health()
    local conf = M.db.ring
    M.setBar(self.health, UnitHealth("player"), UnitHealthMax("player"), M.db.smooth)
    local c = conf.healthColor == "class" and T.classColor() or E.colors.health
    if plain(UnitIsDeadOrGhost("player")) then c = E.colors.dead end
    M.paint(self.health, c)
    track(self.health, c, conf.trackAlpha)
end

function Ring:Power()
    local conf = M.db.ring
    M.setBar(self.power, UnitPower("player"), UnitPowerMax("player"), M.db.smooth)
    local c = M.powerColor("player")
    M.paint(self.power, c)
    track(self.power, c, conf.trackAlpha)
end

-- Splits a 0-1 fraction over the two halves: left bottom-up, then right top-down.
local function split(left, right, f)
    left:SetValue(math.min(f, 0.5) * 2)
    right:SetValue(math.max(f - 0.5, 0) * 2)
end

function Ring:XP()
    local conf = M.db.ring
    local cur, max = plain(UnitXP("player")), plain(UnitXPMax("player"))
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or MAX_PLAYER_LEVEL or 60
    local on = conf.xp and cur and max and max > 0 and (plain(UnitLevel("player")) or 0) < cap
    for _, bar in ipairs(self.xpBars) do bar:SetShown(on and true or false) end
    if not on then return end
    local f = math.min(1, cur / max)
    split(self.xpLeft, self.xpRight, f)
    local rested = conf.rested and plain(GetXPExhaustion and GetXPExhaustion()) or 0
    split(self.restLeft, self.restRight, math.min(1, (cur + rested) / max))
    self.restLeft:SetShown(rested > 0)
    self.restRight:SetShown(rested > 0)
end

function Ring:Refresh()
    if not self:IsShown() then return end
    self:Health()
    self:Power()
    self:XP()
end

function Ring:Apply(conf)
    self:SetSize(conf.size, conf.size)
    for _, bar in ipairs(self.bars) do bar:SetWidth(conf.size / 2) end
    self:SetShown(conf.enabled)
    local xp, rested = E.colors.xp, E.colors.rested
    for _, bar in ipairs({ self.xpLeft, self.xpRight }) do
        M.paint(bar, xp)
        track(bar, xp, conf.trackAlpha)
    end
    for _, bar in ipairs({ self.restLeft, self.restRight }) do
        M.paint(bar, T.alpha(rested, 0.6))
        bar:GetStatusBarTexture():SetAlpha(0.55)
        bar.track:SetAlpha(0)
    end
    self:Refresh()
end

local EVENTS = { "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING" }
local UNIT = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }

-- Builds a ring. On the minimap when the minimap module put one on a mover (it initialises first),
-- otherwise on its own "Ring" mover at the bottom centre.
function M.buildRing()
    local r = CreateFrame("Frame", nil, UIParent)
    for k, v in pairs(Ring) do r[k] = v end
    r:EnableMouse(false)
    r:SetSize(172, 172)
    r.health = half(r, "arc_left", "LEFT")
    r.power = half(r, "arc_right", "RIGHT")
    r.restLeft = half(r, "xp_left", "LEFT")
    r.restRight = half(r, "xp_right", "RIGHT", true)
    r.xpLeft = half(r, "xp_left", "LEFT")
    r.xpRight = half(r, "xp_right", "RIGHT", true)
    r.bars = { r.health, r.power, r.restLeft, r.restRight, r.xpLeft, r.xpRight }
    r.xpBars = { r.xpLeft, r.xpRight, r.restLeft, r.restRight }
    local map = _G.Minimap
    if E.movers.Minimap and map then
        r:SetPoint("CENTER", map, "CENTER")
        r:SetFrameStrata(map:GetFrameStrata())
        r:SetFrameLevel(map:GetFrameLevel() + 2)
        r.anchor = "minimap"
    else
        E.mover(r, "Ring", "HUD ring", { "BOTTOM", "BOTTOM", 0, 10 })
        r.anchor = "mover"
    end
    for _, ev in ipairs(EVENTS) do pcall(r.RegisterEvent, r, ev) end
    for _, ev in ipairs(UNIT) do pcall(r.RegisterUnitEvent, r, ev, "player") end
    r:SetScript("OnEvent", M.guard(function(self, event, unit)
        if event:match("^UNIT_") and unit ~= "player" then return end
        if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then return self:Health() end
        if event:match("^UNIT_") then return self:Power() end
        self:Refresh()
    end))
    if M.db then r:Apply(M.db.ring) end
    return r
end
