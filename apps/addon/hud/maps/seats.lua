-- The minimap's rim seats: small gold medallions on the rim's band, between the compass diamonds,
-- for everything that used to clutter the map: the queue eye, mail, tracking, calendar invites, the
-- instance's size and the addon menu (buttons.lua). Each Blizzard indicator stays alive but
-- invisible under its seat, so its own menus and state still work; the seat shows while it does.
-- Nothing sits inside the map.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.maps

local MEDIA = M.MEDIA
local SIZE, GLYPH = 22, 13
local usable, field = M.usable, M.field

-- Degrees counter-clockwise from the right: clear of the diamonds (0/90/180/270), the zone line on
-- top and the coordinates at the bottom.
M.ANGLES = { queue = 30, battlefield = 60, calendar = 120, tracking = 150, mail = 210, difficulty = 240, buttons = 330 }

M.seats = {}

-- A point on a circle around the map's centre; inset > 0 is inside the rim.
function M.around(frame, angle, inset)
    local r = M.db.size / 2 - (inset or 0)
    local a = math.rad(angle)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- The middle of the rim's bevelled band (tools/hud_art.lua: 0.905-0.965 of the rim's radius, which
-- is the map's / 0.875), as an inset from the map's edge.
function M.rimInset() return -math.floor(M.db.size * 0.0345 + 0.5) end

local function paintSeat(s, hot)
    E.paint(s.ring, hot and C.gold or C.goldSoft)
    E.paint(s.glyph, hot and C.gold or s.tint or C.goldSoft)
    if s.label then s.label:SetTextColor(unpack(hot and C.gold or s.tint or C.goldSoft)) end
end

-- One medallion: a dark disc in the portrait frame's gold ring, a glyph (tools/bars_media.lua) and a
-- soft glow behind it for the queue's pulse.
function M.seat(key, glyph, tip)
    local s = CreateFrame("Button", "WaiMinimapSeat_" .. key, M.holder)
    s:SetSize(SIZE, SIZE)
    s:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    s:RegisterForClicks("AnyUp")
    s.key = key
    s.glow = s:CreateTexture(nil, "BACKGROUND", nil, -8)
    s.glow:SetTexture(MEDIA .. "mask.tga")
    s.glow:SetSize(SIZE + 12, SIZE + 12)
    s.glow:SetPoint("CENTER")
    E.paint(s.glow, C.gold)
    s.glow:SetAlpha(0)
    s.back = s:CreateTexture(nil, "BACKGROUND")
    s.back:SetTexture(MEDIA .. "mask.tga")
    s.back:SetSize(SIZE - 2, SIZE - 2)
    s.back:SetPoint("CENTER")
    E.paint(s.back, C.bg)
    s.ring = s:CreateTexture(nil, "BORDER")
    s.ring:SetTexture(E.media.frame)
    s.ring:SetAllPoints()
    s.glyph = s:CreateTexture(nil, "ARTWORK")
    s.glyph:SetSize(GLYPH, GLYPH)
    s.glyph:SetPoint("CENTER")
    if glyph then s.glyph:SetTexture(MEDIA .. glyph .. ".tga") end
    paintSeat(s, false)
    s:SetScript("OnEnter", ns.core.guard(function(self)
        paintSeat(self, true)
        if tip then tip(self) end
    end))
    s:SetScript("OnLeave", function(self)
        paintSeat(self, false)
        GameTooltip:Hide()
    end)
    M.pin(s, function(self) M.around(self, M.ANGLES[key], M.rimInset()) end)
    s:Hide()
    M.seats[key] = s
    return s
end

-- Blizzard's indicators, by retail and classic names. `face` is the part that shows and hides.
local function indicators()
    local cluster = MinimapCluster
    local mail = field(cluster, "IndicatorFrame")
    return {
        mail = { frame = mail or _G.MiniMapMailFrame or _G.MinimapMailFrame, face = field(mail, "MailFrame") },
        tracking = { frame = field(cluster, "Tracking") or _G.MiniMapTrackingFrame or _G.MiniMapTracking },
        queue = { frame = _G.QueueStatusButton or _G.LFGMinimapFrame or _G.MiniMapLFGFrame },
        battlefield = { frame = _G.MiniMapBattlefieldFrame },
    }
end
M.indicators = indicators

-- Invisible and out of the mouse's way, for good: Blizzard sets their alpha back on its own events.
local function hush(f)
    if f.waiHushed then return end
    f.waiHushed = true
    f:SetAlpha(0)
    hooksecurefunc(f, "SetAlpha", function(self, a) if a ~= 0 then self:SetAlpha(0) end end)
    for _, b in ipairs({ f, field(f, "Button") }) do
        if b.EnableMouse then b:EnableMouse(false) end
    end
end

-- Under its seat, so the menus and tooltips Blizzard anchors to it open from the rim.
local function stand(key, ind)
    local f = ind.frame
    if not f then return end
    f:SetParent(M.holder)
    f:SetFrameStrata(M.holder:GetFrameStrata())
    hush(f)
    M.pin(f, function(self)
        self:ClearAllPoints()
        self:SetPoint("CENTER", M.seats[key], "CENTER")
    end)
    local face = ind.face or f
    if not face.waiSeated then
        face.waiSeated = true
        local refresh = function() M.refreshSeats() end
        hooksecurefunc(face, "Show", refresh)
        hooksecurefunc(face, "Hide", refresh)
    end
end

-- Queues --------------------------------------------------------------------------------------------

local CATEGORY = { "Dungeon Finder", "Raid Finder", "Scenarios", "Raid Finder", "Flex raid", "World PvP", "Battleground" }
local MODE = {
    queued = "In the queue", rolecheck = "Role check", proposal = "Your group is ready",
    suspended = "Queue paused", lfgparty = "In a finder group", abandonedInDungeon = "In a finder group",
}

local function clock(sec)
    if not usable(sec) or type(sec) ~= "number" or sec <= 0 then return nil end
    sec = math.floor(sec)
    if sec >= 3600 then return ("%d:%02d:%02d"):format(sec / 3600, sec % 3600 / 60, sec % 60) end
    return ("%d:%02d"):format(sec / 60, sec % 60)
end

local function roles()
    if not GetLFGRoles then return nil end
    local ok, _, tank, healer, dps = pcall(GetLFGRoles)
    if not ok then return nil end
    local out = {}
    if tank == true then out[#out + 1] = "Tank" end
    if healer == true then out[#out + 1] = "Healer" end
    if dps == true then out[#out + 1] = "Damage" end
    return #out > 0 and table.concat(out, ", ") or nil
end

-- Every queue the player is in: { title, mode, lines = {...}, waiting, ready }.
function M.queues()
    local out = {}
    if GetLFGMode then
        for cat = 1, NUM_LE_LFG_CATEGORYS or 1 do
            local ok, mode = pcall(GetLFGMode, cat)
            if ok and usable(mode) and type(mode) == "string" then
                local q = { title = CATEGORY[cat] or "Group Finder", mode = MODE[mode] or mode, lines = {},
                    waiting = mode == "queued" or mode == "rolecheck" or mode == "suspended", ready = mode == "proposal" }
                local s = GetLFGQueueStats and { pcall(GetLFGQueueStats, cat) } or {}
                if s[1] and s[2] then
                    local name, average, mine, since = s[12], s[13], s[17], s[18]
                    if usable(name) and type(name) == "string" and name ~= "" then table.insert(q.lines, name) end
                    local waited = usable(since) and type(since) == "number" and since > 0 and clock(GetTime() - since)
                    local expect = clock(usable(mine) and type(mine) == "number" and mine > 0 and mine or average)
                    if waited then table.insert(q.lines, "Waiting " .. waited .. (expect and (" · about " .. expect) or "")) end
                    local need = {}
                    for i, role in ipairs({ "tank", "healer", "damage" }) do
                        local n = s[3 + i]
                        if usable(n) and type(n) == "number" and n > 0 then need[#need + 1] = n .. " " .. role end
                    end
                    if q.waiting and #need > 0 then table.insert(q.lines, "Still needed: " .. table.concat(need, ", ")) end
                end
                local as = q.waiting and roles()
                if as then table.insert(q.lines, "Queued as " .. as) end
                out[#out + 1] = q
            end
        end
    end
    -- The group finder's listing (Forever's vanilla-style tool).
    local listing = C_LFGList and C_LFGList.HasActiveEntryInfo
    local ok, listed = pcall(listing or function() end)
    if ok and listed == true then
        local q = { title = "Group Finder", mode = "Listed", lines = {} }
        local okA, n = pcall(C_LFGList.GetNumApplicants or function() end)
        if okA and usable(n) and type(n) == "number" and n > 0 then table.insert(q.lines, n .. (n == 1 and " applicant" or " applicants")) end
        out[#out + 1] = q
    end
    local okB, max = pcall(GetMaxBattlefieldID or function() return 0 end)
    for i = 1, okB and usable(max) and tonumber(max) or 0 do
        local okS, status, map = pcall(GetBattlefieldStatus, i)
        if okS and usable(status) and status ~= "none" and status ~= nil then
            local q = { title = usable(map) and map or "Battleground", lines = {}, waiting = status == "queued", ready = status == "confirm",
                mode = status == "queued" and "In the queue" or status == "confirm" and "Ready to enter" or "In battle" }
            if q.waiting then
                local okW, waited = pcall(GetBattlefieldTimeWaited or function() end, i)
                local okE, expect = pcall(GetBattlefieldEstimatedWaitTime or function() end, i)
                waited = okW and usable(waited) and type(waited) == "number" and clock(waited / 1000)
                expect = okE and usable(expect) and type(expect) == "number" and clock(expect / 1000)
                if waited then table.insert(q.lines, "Waiting " .. waited .. (expect and (" · about " .. expect) or "")) end
            end
            out[#out + 1] = q
        end
    end
    return out
end

local function queueTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local list = M.queues()
    if #list == 0 then GameTooltip:SetText("Group Finder", unpack(C.gold)) end
    for i, q in ipairs(list) do
        if i > 1 then GameTooltip:AddLine(" ") end
        GameTooltip:AddDoubleLine(q.title, q.mode, C.gold[1], C.gold[2], C.gold[3], unpack(q.ready and C.gold or C.text))
        for _, line in ipairs(q.lines) do GameTooltip:AddLine(line, C.text[1], C.text[2], C.text[3]) end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click for the group finder, right-click for queue options", C.muted[1], C.muted[2], C.muted[3], true)
    GameTooltip:Show()
end

local function openFinder()
    for _, name in ipairs({ "PVEFrame_ToggleFrame", "ToggleLFGParentFrame", "ToggleLFDParentFrame" }) do
        if type(_G[name]) == "function" then return pcall(_G[name]) end
    end
end

-- Breathes while queued, faster and brighter once the group is ready.
local function pulse(s, elapsed)
    s.phase = (s.phase or 0) + elapsed
    if s.phase - (s.checked or 0) >= 1 then
        s.checked = s.phase
        local waiting, ready = false, false
        for _, q in ipairs(M.queues()) do
            waiting = waiting or q.waiting
            ready = ready or q.ready
        end
        s.state = ready and "ready" or waiting and "waiting" or nil
    end
    if not s.state then
        s.glow:SetAlpha(0)
        s.glyph:SetAlpha(1)
        return
    end
    local speed, peak = s.state == "ready" and 5 or 2, s.state == "ready" and 0.75 or 0.4
    local w = 0.5 + 0.5 * math.sin(s.phase * speed)
    s.glow:SetAlpha(peak * w)
    s.glyph:SetAlpha(0.7 + 0.3 * w)
end

-- Other seats ---------------------------------------------------------------------------------------

local function mailTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("New mail", unpack(C.gold))
    local ok, a, b, c = pcall(GetLatestThreeSenders or function() end)
    if ok then
        for _, who in ipairs({ a, b, c }) do
            if usable(who) and type(who) == "string" then GameTooltip:AddLine(who, unpack(C.text)) end
        end
    end
    GameTooltip:Show()
end

local function trackingTip(self)
    T.tooltip(self, "Tracking", "Click to choose what the map shows.")
end

local function invites()
    local ok, n = pcall(C_Calendar and C_Calendar.GetNumPendingInvites or function() return 0 end)
    return ok and usable(n) and type(n) == "number" and n or 0
end

local function calendarTip(self)
    local n = invites()
    T.tooltip(self, "Calendar", ("%d new invitation%s. Click to open the calendar."):format(n, n == 1 and "" or "s"))
end

-- The instance the player is in, for the difficulty seat: { name, size, mode, heroic } or nil.
function M.instance()
    local ok, name, kind, id, mode, size = pcall(GetInstanceInfo)
    if not ok or not usable(kind) or (kind ~= "party" and kind ~= "raid") then return nil end
    local heroic = false
    if GetDifficultyInfo and usable(id) then
        local okD, _, _, isHeroic, _, displayHeroic = pcall(GetDifficultyInfo, id)
        heroic = okD and (isHeroic == true or displayHeroic == true)
    end
    return { name = usable(name) and name or nil, size = usable(size) and tonumber(size) or nil, mode = usable(mode) and mode or nil, heroic = heroic }
end

local function difficultyTip(self)
    local i = M.instance()
    if not i then return end
    T.tooltip(self, i.name or "Instance", i.mode or (i.size and (i.size .. " players")) or "")
end

-- Building and state ----------------------------------------------------------------------------------

function M.refreshSeats()
    local seats, db, ind = M.seats, M.db, indicators()
    if not seats.queue then return end
    local function on(key) local i = ind[key]; local f = i.frame and (i.face or i.frame); return f and f:IsShown() or false end
    seats.queue:SetShown(on("queue"))
    seats.battlefield:SetShown(on("battlefield"))
    local mail = ind.mail.frame and on("mail")
    if not ind.mail.frame and HasNewMail then mail = HasNewMail() == true end
    seats.mail:SetShown(mail)
    seats.tracking:SetShown(db.tracking and true or false)
    seats.calendar:SetShown(invites() > 0)
    local i = M.instance()
    seats.difficulty:SetShown(i ~= nil)
    if i then
        seats.difficulty.label:SetText(i.size and tostring(i.size) or "")
        seats.difficulty.tint = i.heroic and C.red or nil
        paintSeat(seats.difficulty, false)
    end
end

function M:BuildSeats()
    local queue = M.seat("queue", "eye", queueTip)
    queue:SetScript("OnClick", ns.core.guard(function(_, button)
        local f = indicators().queue.frame
        if button == "RightButton" and f and f.Click then return pcall(f.Click, f, "RightButton") end
        openFinder()
    end))
    queue:SetScript("OnUpdate", ns.core.guard(pulse))
    local battle = M.seat("battlefield", "battle", function(self)
        T.tooltip(self, "Battlegrounds", "Click for your queues.")
    end)
    battle:SetScript("OnClick", ns.core.guard(function(_, button)
        local f = indicators().battlefield.frame
        if f and f.Click then pcall(f.Click, f, button) end
    end))
    M.seat("mail", "mail", mailTip)
    local tracking = M.seat("tracking", "track", trackingTip)
    tracking:SetScript("OnClick", ns.core.guard(function() M.trackingMenu() end))
    local calendar = M.seat("calendar", "calendar", calendarTip)
    calendar:SetScript("OnClick", ns.core.guard(function() M.calendar() end))
    local difficulty = M.seat("difficulty", nil, difficultyTip)
    difficulty.label = E.text(difficulty, "display", 10, C.goldSoft)
    difficulty.label:SetPoint("CENTER", 0, 0)

    for _, name in ipairs({ "MiniMapMailBorder", "MiniMapTrackingBorder", "MiniMapTrackingBackground", "MiniMapBattlefieldBorder", "MiniMapLFGFrameBorder" }) do
        local r = _G[name]
        if r then
            r:SetAlpha(0)
            r:Hide()
        end
    end
    for key, ind in pairs(indicators()) do stand(key, ind) end
    for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_DIFFICULTY_CHANGED", "UPDATE_PENDING_MAIL",
        "CALENDAR_UPDATE_PENDING_INVITES", "LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "UPDATE_BATTLEFIELD_STATUS", "GROUP_ROSTER_UPDATE" }) do
        E.on(ev, function() M.refreshSeats() end)
    end
end

function M:UpdateSeats()
    for _, s in pairs(M.seats) do
        if s.waiPlace then s.waiPlace(s) end
    end
    M.refreshSeats()
end
