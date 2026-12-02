-- The HUD ring round the minimap: player health on the left arc, power on the right, experience as a
-- thin inner ring. Health and power are secret, so no angle is ever computed: each arc is a half-ring
-- texture in a vertical StatusBar, which reveals it bottom-up as the client fills the bar. XP is
-- readable, so its ring runs clockwise all the way round: the left half fills bottom-up for the first
-- 50%, the right half top-down for the rest. Its halves are cropped textures, not StatusBars: a
-- reverse-filled vertical StatusBar draws a stretched sliver outside the ring in the client.
-- A dark bezel with a gold hairline rim holds the arcs and the XP ring as one instrument, and its
-- inner edge meets the map's hairline, so map, XP, arcs and rim read as one round piece.
-- Purely visual; it never takes the mouse.
-- Textures come from tools/units_textures.lua.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.units
local plain = M.plain

local MEDIA = M.MEDIA

local function half(parent, file, side)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(MEDIA .. file .. ".tga")
    bar:SetOrientation("VERTICAL")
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

-- A readable half ring, revealed bottom-up (or top-down) by cropping its texture. Quacks like the
-- StatusBar halves (SetValue, SetStatusBarColor, GetStatusBarTexture) so the ring treats both alike.
local Crop = {}
function Crop:SetValue(v)
    v = math.max(0, math.min(1, tonumber(v) or 0))
    self.value = v
    local fill, size = self.fill, self:GetParent().size or 172
    fill:SetShown(v > 0)
    if v <= 0 then return end
    fill:SetSize(size / 2, size * v)
    if self.fromTop then fill:SetTexCoord(0, 1, 0, v) else fill:SetTexCoord(0, 1, 1 - v, 1) end
end
function Crop:GetValue() return self.value end
function Crop:SetMinMaxValues() end
function Crop:GetStatusBarTexture() return self.fill end
function Crop:SetStatusBarColor(r, g, b) self.fill:SetVertexColor(r, g, b) end

local function crop(parent, file, side, fromTop)
    local f = CreateFrame("Frame", nil, parent)
    for k, v in pairs(Crop) do f[k] = v end
    f:EnableMouse(false)
    f:SetPoint("TOP" .. side)
    f:SetPoint("BOTTOM" .. side)
    f.fromTop = fromTop
    f.track = f:CreateTexture(nil, "BACKGROUND")
    f.track:SetTexture(MEDIA .. file .. ".tga")
    f.track:SetAllPoints()
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetTexture(MEDIA .. file .. ".tga")
    f.fill:SetPoint((fromTop and "TOP" or "BOTTOM") .. side)
    f:SetValue(0)
    return f
end

local function track(bar, c, a)
    bar.track:SetVertexColor(c[1] * 0.35, c[2] * 0.35, c[3] * 0.35, a)
end

local Ring = {}

-- The left arc's colour, which the player's block labels its percent in.
function M.ringHealthColor()
    local conf = M.db and M.db.ring
    if conf and conf.healthColor == "class" then return T.classColor() end
    return E.colors.health
end

function Ring:Health()
    local conf = M.db.ring
    M.setBar(self.health, UnitHealth("player"), UnitHealthMax("player"), M.db.smooth)
    local c = M.ringHealthColor()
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

-- Round the minimap the ring fits the map: the map's edge sits on the bezel's inner edge.
local MAP = 0.778
function Ring:Apply(conf)
    local size = conf.size
    if self.anchor == "minimap" and Minimap and (Minimap:GetWidth() or 0) > 0 then size = math.floor(Minimap:GetWidth() / MAP + 0.5) end
    self.size = size
    self:SetSize(size, size)
    for _, bar in ipairs(self.bars) do bar:SetWidth(size / 2) end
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
    r.bezel = r:CreateTexture(nil, "BACKGROUND", nil, -6)
    r.bezel:SetTexture(MEDIA .. "bezel.tga")
    r.bezel:SetAllPoints()
    r.bezel:SetVertexColor(C.bg[1], C.bg[2], C.bg[3], 0.88)
    r.rim = r:CreateTexture(nil, "OVERLAY", nil, 2)
    r.rim:SetTexture(MEDIA .. "rim.tga")
    r.rim:SetAllPoints()
    r.rim:SetVertexColor(C.goldDim[1], C.goldDim[2], C.goldDim[3], 0.9)
    r.health = half(r, "arc_left", "LEFT")
    r.power = half(r, "arc_right", "RIGHT")
    r.restLeft = crop(r, "xp_left", "LEFT")
    r.restRight = crop(r, "xp_right", "RIGHT", true)
    r.xpLeft = crop(r, "xp_left", "LEFT")
    r.xpRight = crop(r, "xp_right", "RIGHT", true)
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
