-- Data bars: thin wai bars for experience (with the rested stretch), the watched reputation and honor
-- when the client tracks it. Numbers show over the bar on hover (or always / never, an option). These
-- are wai's own bars; Blizzard's XP and reputation bars belong to the bars module.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.info
local guard = ns.core.guard

local bars = {}
M.bars = bars
M.barEvents = {
    PLAYER_XP_UPDATE = true, PLAYER_LEVEL_UP = true, UPDATE_EXHAUSTION = true, PLAYER_UPDATE_RESTING = true,
    UPDATE_FACTION = true, HONOR_XP_UPDATE = true, HONOR_LEVEL_UPDATE = true, PLAYER_ENTERING_WORLD = true,
}

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end

local function textShown(f)
    local mode = M.db.bars.text
    f.text:SetShown(mode == "always" or (mode == "hover" and f.hover))
end

local function databar(key, name, label, default, color)
    local f = CreateFrame("Frame", "WaiInfo" .. name, UIParent)
    f:SetSize(400, 4)
    f:SetFrameStrata("LOW")
    f.key = key
    f.bar = E.bar(f, { color = color, sheen = false })
    f.bar:SetAllPoints()
    f.bar.bg:SetVertexColor(C.inset[1], C.inset[2], C.inset[3], 0.75)
    -- Rested experience: a lighter stretch right after the filled part.
    f.extra = T.solid(f.bar, "ARTWORK", T.alpha(E.colors.rested, 0.45), 1)
    f.extra:SetPoint("TOPLEFT", f.bar:GetStatusBarTexture(), "TOPRIGHT")
    f.extra:SetPoint("BOTTOMLEFT", f.bar:GetStatusBarTexture(), "BOTTOMRIGHT")
    f.extra:Hide()
    f.text = E.text(f, "regular", 10, C.text, { outline = true })
    f.text:SetPoint("BOTTOM", f, "TOP", 0, 3)
    f.text:SetJustifyH("CENTER")
    f.text:Hide()
    -- A 4px bar is hard to hit; the hover area reaches a little above and below.
    f:EnableMouse(true)
    f:SetHitRectInsets(0, 0, -6, -6)
    f:SetScript("OnEnter", guard(function(self)
        self.hover = true
        textShown(self)
    end))
    f:SetScript("OnLeave", guard(function(self)
        self.hover = false
        textShown(self)
    end))
    E.mover(f, name, label, default)
    bars[key] = f
    return f
end

function M.buildBars()
    databar("xp", "XPBar", "Experience bar", { "BOTTOM", "BOTTOM", 0, 2 }, E.colors.xp)
    databar("rep", "RepBar", "Reputation bar", { "BOTTOM", "BOTTOM", 0, 8 }, E.colors.health)
    databar("honor", "HonorBar", "Honor bar", { "BOTTOM", "BOTTOM", 0, 14 }, T.hex("E0733A"))
end

-- Sizes the bar from its options; false when it's off.
local function size(f)
    local db = M.db[f.key]
    if not db.enabled then
        f:Hide()
        return false
    end
    f:SetSize(db.width, db.height)
    return true
end

local function xp(f)
    if not size(f) then return end
    local cur, max, rested = M.xp()
    if not cur then return f:Hide() end
    f:Show()
    f.bar:SetMinMaxValues(0, max)
    f.bar:SetValue(cur)
    local stretch = math.min(rested, max - cur)
    f.extra:SetShown(stretch > 0)
    if stretch > 0 then f.extra:SetWidth(f:GetWidth() * stretch / max) end
    local text = ("Level %d · %s / %s (%d%%)"):format(UnitLevel("player"), M.group(cur), M.group(max), math.floor(cur / max * 100))
    if rested > 0 then text = text .. (" · Rested %d%%"):format(math.floor(rested / max * 100)) end
    f.text:SetText(text)
end

local function rep(f)
    if not size(f) then return end
    local name, standing, low, high, value = M.watched()
    if not name or secret(value) then return f:Hide() end
    f:Show()
    local span = math.max((high or 0) - (low or 0), 1)
    f.bar:SetMinMaxValues(0, span)
    f.bar:SetValue(value - low)
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[standing]
    if c then f.bar:SetColor({ c.r, c.g, c.b }) end
    f.text:SetText(("%s · %s · %s / %s"):format(name, M.standing(standing), M.group(value - low), M.group(span)))
end

local function honor(f)
    if not size(f) then return end
    -- Classic-era clients have no honor progress; the bar only exists where UnitHonor does.
    if not (UnitHonor and UnitHonorMax) then return f:Hide() end
    local cur, max = UnitHonor("player"), UnitHonorMax("player")
    if secret(cur) or secret(max) or type(cur) ~= "number" or type(max) ~= "number" or max <= 0 then return f:Hide() end
    f:Show()
    f.bar:SetMinMaxValues(0, max)
    f.bar:SetValue(cur)
    local level = UnitHonorLevel and UnitHonorLevel("player")
    f.text:SetText(("Honor%s · %s / %s"):format(type(level) == "number" and (" level " .. level) or "", M.group(cur), M.group(max)))
end

function M.updateBars()
    if not bars.xp then return end
    xp(bars.xp)
    rep(bars.rep)
    honor(bars.honor)
    for _, f in pairs(bars) do textShown(f) end
end
