-- Blizzard frames the wai UI keeps but puts on movers (ElvUI's "Blizzard" movers), and the breath /
-- fatigue timers redrawn as wai bars. Frames missing on this client are skipped.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

-- { frame names (first that exists), mover, label, default position, holder width, height }
local FRAMES = {
    { { "DurabilityFrame" }, "Durability", "Armour damage", { "RIGHT", "RIGHT", -16, -40 }, 60, 75 },
    { { "VehicleSeatIndicator" }, "VehicleSeats", "Vehicle seats", { "RIGHT", "RIGHT", -96, -40 }, 128, 128 },
    { { "UIWidgetTopCenterContainerFrame" }, "WidgetTop", "Objectives (top)", { "TOP", "TOP", 0, -176 }, 220, 40 },
    { { "UIWidgetBelowMinimapContainerFrame" }, "WidgetSide", "Objectives (side)", { "TOPRIGHT", "TOPRIGHT", -270, -170 }, 160, 60 },
    { { "TicketStatusFrame" }, "Ticket", "GM ticket", { "TOPLEFT", "TOPLEFT", 16, -16 }, 200, 40 },
    { { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" }, "Quests", "Quest tracker", { "TOPRIGHT", "TOPRIGHT", -16, -260 }, 240, 360 },
    { { "BNToastFrame" }, "Toasts", "Friend toasts", { "BOTTOMLEFT", "BOTTOMLEFT", 16, 250 }, 250, 50 },
}

local function first(names)
    for _, n in ipairs(names) do
        if _G[n] then return _G[n] end
    end
end

-- Mirror timers --------------------------------------------------------------------------------------

local COLORS = { BREATH = C.rare, EXHAUSTION = C.goldSoft, FEIGNDEATH = C.muted }
local WIDTH, HEIGHT, GAP = 220, 14, 18
local holder
local bars = {}

local function layout()
    local n = 0
    for _, timer in ipairs({ "BREATH", "EXHAUSTION", "FEIGNDEATH" }) do
        local b = bars[timer]
        if b and b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("TOP", holder, "TOP", 0, -n * (HEIGHT + GAP))
            n = n + 1
        end
    end
    for timer, b in pairs(bars) do
        if b:IsShown() and not COLORS[timer] then
            b:ClearAllPoints()
            b:SetPoint("TOP", holder, "TOP", 0, -n * (HEIGHT + GAP))
            n = n + 1
        end
    end
end

-- The value the client would show now: it drifts by `scale` per second from the last event.
local function now(b)
    if b.paused then return b.base end
    return math.max(0, math.min(b.cap, b.base + b.rate * (GetTime() - b.at) * 1000))
end

local function bar(timer)
    if bars[timer] then return bars[timer] end
    local b = E.bar(holder, { color = COLORS[timer] or C.goldSoft })
    b:SetSize(WIDTH, HEIGHT)
    b.label = E.text(b, "display", 11, C.text, { layer = "OVERLAY" })
    b.label:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 3)
    b.time = E.text(b, "regular", 10, C.muted, { layer = "OVERLAY" })
    b.time:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 3)
    b.time:SetJustifyH("RIGHT")
    b:SetScript("OnUpdate", ns.core.guard(function(self)
        local v = now(self)
        self:SetValue(v)
        self.time:SetText(("%ds"):format(math.ceil(v / 1000)))
    end))
    b:Hide()
    bars[timer] = b
    return b
end

local function start(timer, value, max, scale, paused, label)
    if type(timer) ~= "string" or timer == "UNKNOWN" then return end
    -- Secret or missing numbers: nothing safe to draw.
    for _, v in ipairs({ value, max, scale }) do
        if type(v) ~= "number" or issecretvalue(v) then return end
    end
    if max <= 0 then return end
    local b = bar(timer)
    b.base, b.cap, b.rate, b.at = value, max, scale, GetTime()
    b.paused = paused == true or (type(paused) == "number" and paused > 0)
    b:SetMinMaxValues(0, max)
    b:SetValue(value)
    b.label:SetText(type(label) == "string" and label or "")
    b:Show()
    layout()
end

local function mirror()
    holder = CreateFrame("Frame", "WaiMirrorTimers", UIParent)
    holder:SetSize(WIDTH, HEIGHT)
    E.mover(holder, "MirrorTimers", "Breath and fatigue", { "TOP", "TOP", 0, -120 })
    for i = 1, MIRRORTIMER_NUMTIMERS or 3 do E.kill("MirrorTimer" .. i) end
    E.kill(MirrorTimerContainer)
    E.on("MIRROR_TIMER_START", function(_, ...) start(...) end)
    E.on("MIRROR_TIMER_PAUSE", function(_, timer, paused)
        local b = bars[timer]
        if not b or not b:IsShown() then return end
        b.base, b.at = now(b), GetTime()
        b.paused = paused == true or (type(paused) == "number" and paused > 0)
    end)
    E.on("MIRROR_TIMER_STOP", function(_, timer)
        if bars[timer] then bars[timer]:Hide() end
        layout()
    end)
    -- Timers already running at login (a /reload under water).
    if GetMirrorTimerInfo then
        for i = 1, MIRRORTIMER_NUMTIMERS or 3 do
            local ok, timer, value, max, scale, paused, label = pcall(GetMirrorTimerInfo, i)
            if ok then start(timer, value, max, scale, paused, label) end
        end
    end
end

-- Part -------------------------------------------------------------------------------------------------

local function scale()
    if DurabilityFrame and DurabilityFrame.SetScale then DurabilityFrame:SetScale(M.db.durability) end
end

M.part("blizzard", function()
    M.held = {}
    for _, f in ipairs(FRAMES) do
        local frame = first(f[1])
        -- The quests part replaces the tracker (and takes over the "Quests" mover).
        if f[2] == "Quests" and E.modules.quests and E.enabled("quests") then frame = nil end
        if frame then M.held[f[2]] = M.hold(frame, f[2], f[3], f[4], f[5], f[6]) end
    end
    scale()
    if M.db.mirror then mirror() end
end, scale)

M.mirrorBars = bars
