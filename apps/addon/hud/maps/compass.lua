-- The compass strip at the top of the screen (HUD.md concept): a tape of heading ticks that scrolls
-- with GetPlayerFacing(), N/E/S/W on it, the centre marked, a gold triangle at wai's waypoint and
-- "Astranaar · 212 yd" underneath. GetPlayerFacing() is nil in instances, so the tape hides there.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.maps

local HEIGHT = 22
local BASE = 5 -- the baseline's height above the frame's bottom; ticks rise from it
local LETTERS = { [0] = "N", [90] = "E", [180] = "S", [270] = "W" }

local usable = M.usable
local frame, tape, ticks, marker, way, wayText

-- Facing is radians counter-clockwise from north; a compass reads degrees clockwise.
function M.heading(facing)
    return (360 - math.deg(facing)) % 360
end

-- Where a bearing sits on the tape, in units right of the centre. Wraps around north, so 350 is just
-- left of 0. Returns nil (and the unclamped offset) when it's off the visible span.
function M.offset(bearing, heading, width, span)
    local d = (bearing - heading + 180) % 360 - 180
    local x = d * width / span
    if math.abs(x) > width / 2 then return nil, x end
    return x
end

-- Ticks fade out toward the tape's ends.
local function fade(x, width)
    local half = width / 2
    return math.max(0, math.min(1, (half - math.abs(x)) / (half * 0.3)))
end

-- Waypoint ------------------------------------------------------------------------------------------

-- wai's active waypoint as { map, x, y, title } (x, y 0..1). waypoint.lua keeps it in
-- WaiCharDB.way while it's set and clears it on arrival; a way.target() getter wins if it ever exists.
local function target()
    if ns.way and ns.way.target then return ns.way.target() end
    return WaiCharDB and WaiCharDB.way
end

local function worldPos(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not ok or not pos then return end
    if not (usable(continent) and usable(pos.x) and usable(pos.y)) then return end
    return continent, pos.x, pos.y
end

local cache = {}
local function targetPos(w)
    local key = ("%s:%s:%s"):format(tostring(w.map), tostring(w.x), tostring(w.y))
    if cache.key ~= key then
        cache.key = key
        cache.continent, cache.x, cache.y = worldPos(w.map, w.x, w.y)
    end
    return cache.continent, cache.x, cache.y
end

local function playerPos()
    local x, y = M.playerXY()
    if not x then return end
    return worldPos(C_Map.GetBestMapForUnit("player"), x, y)
end

-- Compass bearing (degrees clockwise from north) and yards from the player to the waypoint.
-- World X points north and Y points west, as in waypoint.lua.
function M.bearing(px, py, tx, ty)
    local dx, dy = tx - px, ty - py
    return (360 - math.deg(math.atan2(dy, dx))) % 360, math.sqrt(dx * dx + dy * dy)
end

-- Frames ------------------------------------------------------------------------------------------

local function tick(height, alpha)
    local t = T.solid(tape, "ARTWORK", T.alpha(C.text, alpha))
    t:SetSize(T.px(), height)
    t.alpha = alpha
    return t
end

function M:BuildCompass()
    local db = self.db.compass
    frame = CreateFrame("Frame", "WaiCompass", UIParent)
    frame:SetSize(db.width, HEIGHT)
    frame:SetFrameStrata("LOW")
    M.compass = frame

    tape = CreateFrame("Frame", nil, frame)
    tape:SetAllPoints()
    frame.tape = tape
    local line = T.fadedLine(tape, T.alpha(C.text, 0.32))
    line:SetPoint("BOTTOMLEFT", 0, BASE)
    line:SetPoint("BOTTOMRIGHT", 0, BASE)

    ticks = {}
    for b = 0, 355, 5 do
        local t = b % 45 == 0 and tick(6, 0.7) or b % 15 == 0 and tick(4, 0.5) or tick(2, 0.3)
        t.bearing = b
        ticks[#ticks + 1] = t
        if LETTERS[b] then
            local l = E.text(tape, "display", 10, b == 0 and C.gold or C.text)
            l:SetText(LETTERS[b])
            l.bearing, l.alpha, l.raise = b, 1, BASE + 8
            ticks[#ticks + 1] = l
            frame[LETTERS[b]] = l
        end
    end
    frame.ticks = ticks

    local centre = T.solid(tape, "OVERLAY", C.goldSoft)
    centre:SetSize(T.px(), 9)
    centre:SetPoint("BOTTOM", tape, "BOTTOM", 0, BASE - 2)

    marker = tape:CreateTexture(nil, "OVERLAY")
    marker:SetTexture(M.MEDIA .. "tri.tga")
    marker:SetSize(10, 10)
    E.paint(marker, C.gold)
    marker:Hide()
    frame.marker = marker

    way = CreateFrame("Frame", nil, frame)
    way:SetHeight(14)
    way:SetPoint("TOP", frame, "BOTTOM", 0, -6)
    local pin = way:CreateTexture(nil, "ARTWORK")
    pin:SetTexture(T.PIN)
    pin:SetSize(11, 11)
    pin:SetPoint("LEFT")
    wayText = E.text(way, "regular", 11, C.muted)
    wayText:SetPoint("LEFT", pin, "RIGHT", 4, 0)
    way:Hide()
    frame.way, frame.wayText = way, wayText

    E.mover(frame, "Compass", "Compass", { "TOP", "TOP", 0, -10 })
end

local function place(r, x, width)
    if not x then return r:Hide() end
    r:ClearAllPoints()
    r:SetPoint("BOTTOM", tape, "BOTTOM", x, r.raise or BASE)
    r:SetAlpha(r.alpha * fade(x, width))
    r:Show()
end

local function waypoint(db, heading)
    local w = db.waypoint and target()
    if not (w and w.map and w.x and w.y) then
        marker:Hide()
        return way:Hide()
    end
    local title = usable(w.title) and w.title or "Waypoint"
    local continent, tx, ty = targetPos(w)
    local pc, px, py = playerPos()
    if not (tx and px) or pc ~= continent then
        marker:Hide()
        wayText:SetText(title .. (px and tx and " · another continent" or ""))
    else
        local bearing, yards = M.bearing(px, py, tx, ty)
        wayText:SetText(("%s · %d yd"):format(title, math.floor(yards + 0.5)))
        if heading then
            -- Off the visible span it waits at the nearer end, dimmed, so you know which way to turn.
            local x, raw = M.offset(bearing, heading, db.width, db.span)
            local half = db.width / 2
            marker:ClearAllPoints()
            marker:SetPoint("BOTTOM", tape, "BOTTOM", x or (raw > 0 and half or -half), BASE + 9)
            marker:SetAlpha(x and 1 or 0.45)
            marker:Show()
        else
            marker:Hide()
        end
    end
    way:SetWidth(15 + wayText:GetStringWidth())
    way:Show()
end

function M.refreshCompass()
    local db = M.db.compass
    local facing = GetPlayerFacing and GetPlayerFacing()
    local heading = usable(facing) and M.heading(facing) or nil
    tape:SetShown(heading ~= nil)
    if heading then
        for _, t in ipairs(ticks) do place(t, M.offset(t.bearing, heading, db.width, db.span), db.width) end
    end
    waypoint(db, heading)
end

local elapsedSince = 0
local function onUpdate(_, elapsed)
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < 0.05 then return end -- 20 fps is smooth enough for a heading tape
    elapsedSince = 0
    M.refreshCompass()
end

function M:UpdateCompass()
    local db = self.db.compass
    frame:SetSize(db.width, HEIGHT)
    frame:SetShown(db.enabled)
    -- The tape only ticks while it's on screen.
    frame:SetScript("OnUpdate", db.enabled and ns.core.guard(onUpdate) or nil)
    if db.enabled then M.refreshCompass() end
    if ns.way and ns.way.setArrowShown then ns.way.setArrowShown(not (db.enabled and db.waypoint and db.hideArrow)) end
end
