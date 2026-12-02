-- The AFK screen: while you're away the screen dims and a wai card at the bottom shows who you
-- are and how long you've been gone. Any key or click hides it; it never clears AFK (that's the
-- game's, when you move or type). No camera spin: that would be moving the camera for the player.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

local screen, since, dismissed

-- UnitIsAFK can be secret; then we can't tell, so we treat it as not away.
local function away()
    local afk = UnitIsAFK("player")
    if issecretvalue(afk) then return false end
    return afk and true or false
end

local function clock(seconds)
    seconds = math.floor(seconds)
    local h, m, s = math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
    return ("%02d:%02d"):format(m, s)
end

-- Identity can be secret on this client; anything secret is left out rather than compared.
local function plain(v)
    if issecretvalue(v) then return nil end
    return v
end

local function who()
    local name = plain(UnitName("player"))
    local level = plain(UnitLevel("player"))
    local class, token = UnitClass("player")
    class, token = plain(class), plain(token)
    local guild = plain(GetGuildInfo and GetGuildInfo("player"))
    screen.who:SetText(name or "")
    local c = E.classColor(token)
    screen.who:SetTextColor(c[1], c[2], c[3])
    local line = "Level " .. tostring(level or "?") .. " " .. (class or "")
    if guild and guild ~= "" then line = line .. "  ·  <" .. guild .. ">" end
    screen.info:SetText(line)
end

local function hide()
    if screen and screen:IsShown() then screen:Hide() end
end

local function build()
    screen = CreateFrame("Frame", "WaiAFK", UIParent)
    screen:SetAllPoints(UIParent)
    screen:SetFrameStrata("FULLSCREEN_DIALOG")
    screen:EnableMouse(true)
    local shade = T.solid(screen, "BACKGROUND", T.alpha(C.shadow, 0.6))
    shade:SetAllPoints()

    local card = CreateFrame("Frame", nil, screen)
    card:SetSize(560, 104)
    card:SetPoint("BOTTOM", 0, 64)
    T.panel(card, 10)
    local avatar = T.portrait(card, 56, T.waiIcon)
    avatar:SetPoint("LEFT", 20, 0)
    screen.who = T.label(card, "display", 17, C.gold)
    screen.who:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 14, -4)
    screen.info = T.label(card, "regular", 12, C.muted)
    screen.info:SetPoint("TOPLEFT", screen.who, "BOTTOMLEFT", 0, -5)
    local line = T.label(card, "regular", 11, C.subtle)
    line:SetPoint("TOPLEFT", screen.info, "BOTTOMLEFT", 0, -9)
    line:SetText("wai is here when you're back")
    local label = T.label(card, "display", 10, C.goldDim)
    label:SetPoint("TOPRIGHT", -22, -26)
    label:SetJustifyH("RIGHT")
    label:SetText("AWAY")
    screen.time = T.label(card, "display", 22, C.text)
    screen.time:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", 0, -4)
    screen.time:SetJustifyH("RIGHT")

    -- Swallows the key or click that wakes it, so that press doesn't also act in the world.
    screen:EnableKeyboard(true)
    screen:SetScript("OnKeyDown", ns.core.guard(function()
        dismissed = true
        hide()
    end))
    screen:SetScript("OnMouseDown", ns.core.guard(function()
        dismissed = true
        hide()
    end))
    screen:SetScript("OnUpdate", ns.core.guard(function(self, elapsed)
        self.tick = (self.tick or 0) + elapsed
        if self.tick < 0.25 then return end
        self.tick = 0
        self.time:SetText(clock(GetTime() - (since or GetTime())))
    end))
    screen:SetScript("OnShow", function(self)
        self.tick = 1
        T.fadeIn(self, 0.2)
    end)
    screen:Hide()
end

local function check()
    if not away() then
        since, dismissed = nil, nil
        return hide()
    end
    since = since or GetTime()
    if dismissed or not M.db.afk or InCombatLockdown() then return hide() end
    if not screen then build() end
    who()
    screen.time:SetText(clock(GetTime() - since))
    screen:Show()
end

M.part("afk", function()
    E.on("PLAYER_FLAGS_CHANGED", function(_, unit)
        if unit == "player" then check() end
    end)
    E.on("PLAYER_REGEN_DISABLED", hide)
end, check)

M.afk = { check = check }
