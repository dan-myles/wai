-- Blizzard frames the wai UI keeps but puts on movers (ElvUI's "Blizzard" movers), the breath /
-- fatigue timers redrawn as wai bars, the armour figure redrawn as a wai card, and the talking head
-- (off by default). Frames missing on this client are skipped.
--
-- Left where Blizzard puts them, on purpose: ExtraAbilityContainer, EncounterBar and
-- PlayerPowerBarAlt. Blizzard's bottom frame container lays them out from secure code (the extra
-- action button is secure), so pinning them to a mover would mean writing into frames that code
-- reads; Forever's content barely uses them.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

-- { frame names (first that exists), mover, label, default position, holder width, height }
local FRAMES = {
    { { "DurabilityFrame" }, "Durability", "Armour damage", { "RIGHT", "RIGHT", -16, -40 }, 60, 75, { "armour", "durability" } },
    -- Short screens: left of the minimap's column (the meter sits over the minimap there).
    { { "VehicleSeatIndicator" }, "VehicleSeats", "Vehicle seats", E.compact and { "BOTTOMRIGHT", "BOTTOMRIGHT", -(E.cluster.map + 68), E.cluster.cast } or { "RIGHT", "RIGHT", -96, -40 }, 128, 128 },
    { { "UIWidgetTopCenterContainerFrame" }, "WidgetTop", "Objectives (top)", { "TOP", "TOP", 0, -176 }, 220, 40 },
    { { "UIWidgetBelowMinimapContainerFrame" }, "WidgetSide", "Objectives (side)", E.compact and { "BOTTOMRIGHT", "BOTTOMRIGHT", -(E.cluster.map + 68), 420 } or { "TOPRIGHT", "TOPRIGHT", -270, -170 }, 160, 60 },
    { { "TicketStatusFrame" }, "Ticket", "GM ticket", { "TOPLEFT", "TOPLEFT", 16, -16 }, 200, 40 },
    { { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" }, "Quests", "Quest tracker", { "TOPRIGHT", "TOPRIGHT", -16, E.compact and -64 or -260 }, 240, E.compact and 280 or 360 },
    { { "BNToastFrame" }, "Toasts", "Friend toasts", { "BOTTOMLEFT", "BOTTOMLEFT", 16, 250 }, 250, 50 },
    { { "AlertFrame" }, "Alerts", "Alerts", { "BOTTOM", "BOTTOM", 0, 330 }, 300, 60 },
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
    E.mover(holder, "MirrorTimers", "Breath and fatigue", { "TOP", "TOP", 0, -120 }, { keys = { "mirror" } })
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

-- Armour card -------------------------------------------------------------------------------------------
-- Damaged gear as a wai card in place of the game's armour figure: the most worn piece's percent in
-- Friz, a thin bar, and the pieces that need a repair. Like the figure, it only shows once something
-- is worn down (to `armourAt` percent); hover lists every piece.

local SLOTS = {
    { 1, HEADSLOT or "Head" }, { 3, SHOULDERSLOT or "Shoulders" }, { 5, CHESTSLOT or "Chest" },
    { 6, WAISTSLOT or "Waist" }, { 7, LEGSSLOT or "Legs" }, { 8, FEETSLOT or "Feet" },
    { 9, WRISTSLOT or "Wrist" }, { 10, HANDSSLOT or "Hands" }, { 16, MAINHANDSLOT or "Main Hand" },
    { 17, SECONDARYHANDSLOT or "Off Hand" }, { 18, RANGEDSLOT or "Ranged" },
}
local WORN = T.hex("E0943A")
local CARD_W, CARD_H = 176, 54
local card

-- Equipped pieces with durability, most worn first: { name, pct }.
local function pieces()
    local list = {}
    if not GetInventoryItemDurability then return list end
    for _, slot in ipairs(SLOTS) do
        local ok, cur, max = pcall(GetInventoryItemDurability, slot[1])
        if ok and type(cur) == "number" and type(max) == "number" and not issecretvalue(cur) and not issecretvalue(max) and max > 0 then
            list[#list + 1] = { name = slot[2], pct = cur / max * 100 }
        end
    end
    table.sort(list, function(a, b) return a.pct < b.pct end)
    return list
end

local function tone(pct)
    if pct <= 0 then return C.red end
    if pct <= 25 then return WORN end
    return C.goldSoft
end

local function percent(pct) return ("%d%%"):format(math.floor(pct + 0.5)) end

local function refreshCard()
    if not card then return end
    card.body:SetScale(M.db.durability)
    card:SetSize(CARD_W * M.db.durability, CARD_H * M.db.durability)
    local list = pieces()
    local worst = list[1]
    if not worst or worst.pct > M.db.armourAt then return card:Hide() end
    local c = tone(worst.pct)
    card.pct:SetText(worst.pct <= 0 and "BROKEN" or percent(worst.pct))
    card.pct:SetTextColor(c[1], c[2], c[3])
    card.bar:SetMinMaxValues(0, 100)
    card.bar:SetValue(worst.pct)
    card.bar:SetStatusBarColor(c[1], c[2], c[3])
    local names, more = {}, 0
    for _, p in ipairs(list) do
        if p.pct <= M.db.armourAt then
            if #names < 3 then names[#names + 1] = p.name else more = more + 1 end
        end
    end
    card.list:SetText(table.concat(names, " · ") .. (more > 0 and ("  +" .. more) or ""))
    card:Show()
end

local function armour()
    E.kill(DurabilityFrame)
    card = CreateFrame("Frame", "WaiArmour", UIParent)
    card:SetSize(CARD_W, CARD_H)
    -- Scaled inside a holder, so the mover keeps the card's real size.
    local body = CreateFrame("Frame", nil, card)
    body:SetSize(CARD_W, CARD_H)
    body:SetPoint("TOPLEFT")
    E.panel(body, "transparent")
    card.body = body
    local label = E.text(body, "display", 10, C.goldDim)
    label:SetPoint("TOPLEFT", 10, -9)
    label:SetText("ARMOUR")
    card.pct = E.text(body, "display", 14, C.goldSoft)
    card.pct:SetPoint("TOPRIGHT", -10, -6)
    card.pct:SetJustifyH("RIGHT")
    card.bar = E.bar(body, { color = C.goldSoft, sheen = false, border = false })
    card.bar:SetHeight(2)
    card.bar:SetPoint("TOPLEFT", 10, -26)
    card.bar:SetPoint("TOPRIGHT", -10, -26)
    card.list = E.text(body, "regular", 11, C.muted)
    card.list:SetPoint("TOPLEFT", card.bar, "BOTTOMLEFT", 0, -6)
    card.list:SetPoint("RIGHT", -10, 0)
    card.list:SetWordWrap(false)
    card:EnableMouse(true)
    card:SetScript("OnEnter", function(self)
        local lines = {}
        for _, p in ipairs(pieces()) do lines[#lines + 1] = p.name .. "  " .. percent(p.pct) end
        T.tooltip(self, "Armour", unpack(lines))
    end)
    card:SetScript("OnLeave", function() GameTooltip:Hide() end)
    card:Hide()
    E.mover(card, "Durability", "Armour", { "RIGHT", "RIGHT", -16, -40 }, { module = "misc", keys = { "armour", "armourAt", "durability" } })
    for _, event in ipairs({ "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        E.on(event, refreshCard)
    end
    refreshCard()
end
M.armourCard = function() return card end

-- Talking head ------------------------------------------------------------------------------------------
-- Off: it stops listening, so it never plays (not reparented: Blizzard's bottom container lays it
-- out). On: kept, on a mover. It can load on demand (Blizzard_TalkingHeadUI).

local function talkingHead()
    local f = _G.TalkingHeadFrame
    if not f or M.held.TalkingHead or M.talkingHeadOff then return end
    if M.db.talkingHead then
        M.held.TalkingHead = M.hold(f, "TalkingHead", "Talking head", { "BOTTOM", "BOTTOM", 0, 380 }, 570, 155, { "talkingHead" })
    else
        M.talkingHeadOff = true
        f:UnregisterAllEvents()
        f:Hide()
    end
end

-- Part -------------------------------------------------------------------------------------------------

local function scale()
    if DurabilityFrame and DurabilityFrame.SetScale and not card then DurabilityFrame:SetScale(M.db.durability) end
    refreshCard()
end

M.part("blizzard", function()
    M.held = {}
    for _, f in ipairs(FRAMES) do
        local frame = first(f[1])
        -- The quests part replaces the tracker (and takes over the "Quests" mover); the armour card
        -- replaces the figure.
        if f[2] == "Quests" and E.modules.quests and E.enabled("quests") then frame = nil end
        if f[2] == "Durability" and M.db.armour then frame = nil end
        if frame then M.held[f[2]] = M.hold(frame, f[2], f[3], f[4], f[5], f[6], f[7]) end
    end
    if M.db.armour then armour() end
    scale()
    if M.db.mirror then mirror() end
    talkingHead()
    E.on("ADDON_LOADED", talkingHead)
end, scale)

M.mirrorBars = bars
