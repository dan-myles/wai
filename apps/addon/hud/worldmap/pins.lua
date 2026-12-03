-- Everything drawn over the map art: you, your group, wai's waypoint and the places wai pointed out in
-- chat, quest objectives and flight masters. Pins sit on an unscaled layer over the canvas and are
-- placed from canvas coordinates (stitch.lua projects each map point onto the world) whenever the view
-- moves, so they keep their size at every zoom. Static layers are read from the client when the map
-- opens or the quest log changes; you and your group every tick.

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local T, C = E.T, E.C
local call, usable = M.call, M.usable

local ORDER = { "flights", "quests", "party", "wai" } -- bottom to top
local active, free = {}, {}                           -- layer -> { { f, u, t } }; kind -> spare frames
local BUILD = {}

-- Pins are tooltips and click targets, but a drag or wheel that starts on one still moves the map.
local function interactive(f)
    f:EnableMouse(true)
    if f.EnableMouseWheel then f:EnableMouseWheel(true) end
    f:SetScript("OnMouseDown", ns.core.guard(function(_, button) M.mouseDown(button) end))
    f:SetScript("OnMouseUp", ns.core.guard(function(self, button) M.mouseUp(button, self) end))
    f:SetScript("OnMouseWheel", ns.core.guard(function(_, delta) M.wheel(delta) end))
    f:SetScript("OnEnter", ns.core.guard(function(self) if self.tip then self:tip() end end))
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function tex(f, file, layer, size, color, sub)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(file)
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    if color then t:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
    return t
end

-- A map pin (round head over a point) anchored by its tip, in `color`, with a dark eye.
local function marker(size, color, glow)
    local f = CreateFrame("Frame", nil, M.pinLayer)
    f:SetSize(size, size)
    f.anchor = "BOTTOM"
    if glow then
        f.glow = tex(f, M.GLOW, "BACKGROUND", size * 2.2, T.alpha(color, 0.3))
        f.glow:SetPoint("CENTER", 0, size * 0.12)
    end
    f.shadow = tex(f, M.MARKER, "BORDER", size + 4, T.alpha(C.shadow, 0.55))
    f.shadow:SetPoint("CENTER", 1, -2)
    f.head = tex(f, M.MARKER, "ARTWORK", size, color)
    f.eye = tex(f, T.CIRCLE, "OVERLAY", math.floor(size * 0.3 + 0.5), T.alpha(C.bg, 0.95))
    f.eye:SetPoint("CENTER", 0, size * 0.125)
    interactive(f)
    return f
end

-- A small dark disc in a coloured ring.
local function disc(size, ring)
    local f = CreateFrame("Frame", nil, M.pinLayer)
    f:SetSize(size, size)
    f.fill = tex(f, T.CIRCLE, "BORDER", size - 2, T.alpha(C.bg, 0.92))
    f.ring = tex(f, T.RING, "ARTWORK", size, ring)
    interactive(f)
    return f
end

function BUILD.waypoint() return marker(26, C.goldSoft, true) end
function BUILD.reply() return marker(20, C.rare) end

function BUILD.quest()
    local f = disc(18, C.gold)
    f.glyph = E.text(f, "display", 11, C.gold, { layer = "OVERLAY" })
    f.glyph:SetPoint("CENTER", 0, 0)
    f.dot = tex(f, T.CIRCLE, "OVERLAY", 6, C.gold)
    return f
end

function BUILD.flight()
    local f = CreateFrame("Frame", nil, M.pinLayer)
    f:SetSize(18, 18)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    interactive(f)
    return f
end

function BUILD.party()
    local f = disc(12, T.alpha(C.shadow, 0.9))
    f.fill:SetSize(9, 9)
    return f
end

-- Layers ------------------------------------------------------------------------------------------------

local function clear(layer)
    for _, p in ipairs(active[layer] or {}) do
        p.f:Hide()
        p.f.data = nil
        local spare = free[p.f.kind]
        spare[#spare + 1] = p.f
    end
    active[layer] = {}
end

local function add(layer, kind, u, t)
    free[kind] = free[kind] or {}
    local f = table.remove(free[kind]) or BUILD[kind]()
    f.kind = kind
    table.insert(active[layer], { f = f, u = u, t = t })
    return f
end

function M.layerPins(layer) return active[layer] or {} end

local function on(layer) return M.db.layers[layer] end

-- Map percentages to text, like the waypoint arrow's tooltip.
local function at(zone, x, y) return ("%s  %.1f, %.1f"):format(zone or "", x, y) end

local function replyTip(self)
    local p = self.data
    T.tooltip(self, p.label, at(p.zone ~= "" and p.zone or GetZoneText(), p.x, p.y), "Click to set your waypoint here.")
end

local function replyClick(self, button)
    if button ~= "LeftButton" or not ns.way then return false end
    local p = self.data
    local ok, err = ns.way.setByZone(p.zone, p.x, p.y, p.label)
    if not ok and err then E.print(err) end
    M.refreshWai()
    return true
end

local function waypointTip(self)
    local w = self.data
    T.tooltip(self, w.title, at(w.zone, w.x * 100, w.y * 100), "Right-click to clear it.")
end

local function waypointClick(_, button)
    if button ~= "RightButton" or not ns.way then return false end
    ns.way.clear()
    M.refreshWai()
    return true
end

local function wayKey(w) return w and (w.map .. ":" .. w.x .. ":" .. w.y) or "" end

-- wai's pins: the places replies pointed out ([[way:...]], links.lua keeps them) and the waypoint.
function M.refreshWai()
    clear("wai")
    local w = ns.way and ns.way.get and ns.way.get()
    M.wayKey = wayKey(w)
    M.pinsSeen = ns.links and ns.links.pinsVersion
    if not (M.world() and on("wai")) then return M.placePins() end
    for _, p in ipairs(ns.links and ns.links.pins or {}) do
        local from
        if p.zone == "" then from = M.playerMap() elseif ns.way then from = ns.way.findMap(p.zone) end
        local u, t = nil, nil
        if from then u, t = M.toCanvas(from, p.x / 100, p.y / 100) end
        if u then
            local f = add("wai", "reply", u, t)
            f.data, f.tip, f.onClick = p, replyTip, replyClick
        end
    end
    if w then
        local u, t = M.toCanvas(w.map, w.x, w.y)
        if u then
            local f = add("wai", "waypoint", u, t)
            f.data, f.tip, f.onClick = w, waypointTip, waypointClick
            f:SetFrameLevel(M.pinLayer:GetFrameLevel() + 6)
        end
    end
    M.placePins()
end

local function questClick(self, button)
    if button ~= "LeftButton" then return false end
    M.focusQuest(self.data)
    return true
end

local function questTip(self)
    local id = self.data
    local title = C_QuestLog and call(C_QuestLog.GetTitleForQuestID, id)
    local lines = {}
    local objectives = C_QuestLog and call(C_QuestLog.GetQuestObjectives, id)
    for _, o in ipairs(type(objectives) == "table" and objectives or {}) do
        if usable(o.text) and o.text ~= "" then lines[#lines + 1] = (o.finished and "Done: " or "") .. o.text end
    end
    if self.complete then lines[#lines + 1] = "Ready to turn in." end
    T.tooltip(self, usable(title) and title or "Quest", unpack(lines))
end

-- Every quest the client marks on any zone of the world, once each: questID -> { u, t, zone }. The
-- floating quest log reads it to take you to a quest.
M.questSpots = {}

function M.refreshQuests()
    clear("quests")
    M.questSpots = {}
    local w = M.world()
    if not (w and C_QuestLog) then return end
    for _, z in ipairs(w.zones) do
        local list = call(C_QuestLog.GetQuestsOnMap, z.id)
        for _, q in ipairs(type(list) == "table" and list or {}) do
            local id, x, y = q.questID, q.x, q.y
            if usable(id) and usable(x) and usable(y) and tonumber(x) and tonumber(y) and not M.questSpots[id] then
                local u, t = M.toCanvas(z.id, x, y)
                if u then
                    M.questSpots[id] = { u = u, t = t, zone = z.id }
                    if on("quests") then
                        local f = add("quests", "quest", u, t)
                        local complete = call(C_QuestLog.IsComplete, id) or call(C_QuestLog.ReadyForTurnIn, id)
                        f.complete = usable(complete) and complete and true or false
                        f.glyph:SetText(f.complete and "?" or "")
                        f.dot:SetShown(not f.complete)
                        f.data, f.tip, f.onClick = id, questTip, questClick
                    end
                end
            end
        end
    end
end

-- Flight masters the client knows for this map, without the other faction's.
local function enemyFaction()
    local mine = UnitFactionGroup and UnitFactionGroup("player")
    local F = Enum and Enum.FlightPathFaction
    if not (F and usable(mine)) then return nil end
    if mine == "Horde" then return F.Alliance end
    if mine == "Alliance" then return F.Horde end
end

local function flightTip(self) T.tooltip(self, self.data, "Flight master") end

function M.refreshFlights()
    clear("flights")
    local w = M.world()
    if not (w and on("flights") and C_TaxiMap) then return end
    local enemy, seen = enemyFaction(), {}
    local maps = {}
    for _, c in ipairs(w.conts) do maps[#maps + 1] = c.id end
    if #maps == 0 then maps[1] = w.root end
    for _, mapID in ipairs(maps) do
        local nodes = call(C_TaxiMap.GetAllTaxiNodes, mapID)
        for _, node in ipairs(type(nodes) == "table" and nodes or {}) do
            local pos = node.position
            local x, y
            if type(pos) == "table" then
                if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
            end
            local id = usable(node.nodeID) and node.nodeID or nil
            local u, t
            if usable(x) and usable(y) and tonumber(x) and (enemy == nil or node.faction ~= enemy) and not (id and seen[id]) then
                u, t = M.toCanvas(mapID, x, y)
            end
            if u then
                if id then seen[id] = true end
                local f = add("flights", "flight", u, t)
                if usable(node.atlasName) and node.atlasName ~= "" then
                    f.icon:SetTexture(nil)
                    f.icon:SetAtlas(node.atlasName)
                    f.icon:SetVertexColor(1, 1, 1, 1)
                else
                    f.icon:SetTexture(T.CIRCLE)
                    f.icon:SetVertexColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3], 1)
                end
                f.data, f.tip, f.onClick = usable(node.name) and node.name or "Flight master", flightTip, nil
            end
        end
    end
end

local function unitTip(self) if self.data then T.tooltip(self, self.data) end end

-- Your group, in class colours. Positions, names and classes can be secret: those members are skipped
-- or drawn in gold without a name.
function M.refreshParty()
    clear("party")
    if not (M.world() and on("party")) then return end
    local prefix, n = "party", GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    if IsInRaid and IsInRaid() then prefix, n = "raid", GetNumGroupMembers() end
    if not usable(n) then return end
    for i = 1, n do
        local unit = prefix .. i
        local me = UnitIsUnit(unit, "player")
        if issecretvalue and issecretvalue(me) then me = false end
        local map = not me and call(C_Map.GetBestMapForUnit, unit)
        local pos = usable(map) and map and call(C_Map.GetPlayerMapPosition, map, unit)
        local x, y
        if type(pos) == "table" and pos.GetXY then x, y = pos:GetXY() end
        local u, t
        if usable(x) and usable(y) and not (x == 0 and y == 0) then u, t = M.toCanvas(map, x, y) end
        if u then
            local f = add("party", "party", u, t)
            local _, class = UnitClass(unit)
            local color = usable(class) and E.classColor(class) or C.goldSoft
            E.paint(f.fill, color)
            local name = UnitName(unit)
            f.data, f.tip, f.onClick = usable(name) and name or nil, unitTip, nil
        end
    end
end

-- You -------------------------------------------------------------------------------------------------

function M.playerMap()
    local id = call(C_Map.GetBestMapForUnit, "player")
    if usable(id) then return id end
end

-- Your position on `mapID`, or nil when you aren't on it (or it's secret).
function M.playerAt(mapID)
    local pos = mapID and call(C_Map.GetPlayerMapPosition, mapID, "player")
    if type(pos) ~= "table" or not pos.GetXY then return nil end
    local x, y = pos:GetXY()
    if not (usable(x) and usable(y)) or (x == 0 and y == 0) then return nil end
    return x, y
end

function M.buildPins(layer)
    M.pinLayer = layer
    local f = CreateFrame("Frame", nil, layer)
    f:SetSize(30, 30)
    f:SetFrameLevel(layer:GetFrameLevel() + 10)
    f.glow = tex(f, M.GLOW, "BACKGROUND", 54, T.alpha(C.goldSoft, 0.22))
    f.disc = tex(f, T.CIRCLE, "BORDER", 22, T.alpha(C.bg, 0.9))
    f.ring = tex(f, T.RING, "ARTWORK", 22, C.goldSoft)
    f.arrow = tex(f, T.NAV, "OVERLAY", 15, C.gold)
    f.dot = tex(f, T.CIRCLE, "OVERLAY", 7, C.gold)
    f:Hide()
    M.player = f

    -- The quest you picked in the quest log: a gold ring that pulses over its spot for a few seconds.
    local ring = CreateFrame("Frame", nil, layer)
    ring:SetSize(64, 64)
    ring:SetFrameLevel(layer:GetFrameLevel() + 8)
    ring.glow = tex(ring, M.GLOW, "BACKGROUND", 120, T.alpha(C.gold, 0.35))
    ring.ring = tex(ring, T.RING, "ARTWORK", 44, C.gold)
    ring:EnableMouse(false)
    ring:Hide()
    M.focusPin = ring
end

-- Your arrow turns with you. Facing can be nil (some instances, vehicles) or secret: then a dot.
function M.updatePlayer()
    local map = M.playerMap()
    local x, y = M.playerAt(map)
    local u, t
    if x then u, t = M.toCanvas(map, x, y) end
    M.me = u and { u = u, t = t, map = map, x = x, y = y } or nil
    M.myZone = map
    local facing = GetPlayerFacing and GetPlayerFacing()
    local turns = usable(facing) and type(facing) == "number"
    M.player.arrow:SetShown(turns)
    M.player.dot:SetShown(not turns)
    if turns then M.player.arrow:SetRotation(facing) end
end

-- Placement -------------------------------------------------------------------------------------------

local MARGIN = 20

local function place(f, u, t)
    local v = M.view
    local x, y = M.V.toScreen(v, u, t)
    if x < -MARGIN or y < -MARGIN or x > v.w + MARGIN or y > v.h + MARGIN then return f:Hide() end
    f:ClearAllPoints()
    f:SetPoint(f.anchor or "CENTER", M.pinLayer, "TOPLEFT", x, -y)
    f:Show()
end

-- Flight masters crowd a whole continent: they come in once zones are about this wide on screen
-- (screen px per zone-art px; a zone's art is 1002 px wide).
local FLIGHTS_FROM = 0.09

function M.placePins()
    if not M.pinLayer then return end
    local v, w = M.view, M.world()
    local zoomed = 1
    if v and w and w.zones[1] then zoomed = M.V.scale(v) * w.zones[1].scale end
    for _, layer in ipairs(ORDER) do
        local shown = v and (layer ~= "flights" or zoomed >= FLIGHTS_FROM)
        for _, p in ipairs(active[layer] or {}) do
            if shown then place(p.f, p.u, p.t) else p.f:Hide() end
        end
    end
    if not v then
        M.focusPin:Hide()
        return M.player:Hide()
    end
    if M.me then place(M.player, M.me.u, M.me.t) else M.player:Hide() end
    if M.focus then place(M.focusPin, M.focus.u, M.focus.t) else M.focusPin:Hide() end
end

-- Every static layer, for a new map or after a layer is switched.
function M.refreshPins()
    M.refreshFlights()
    M.refreshQuests()
    M.refreshParty()
    M.updatePlayer()
    M.refreshWai() -- places everything
end

-- Ten times a second while the map is open: you, your group, and wai's pins when they changed.
function M.tickPins()
    M.updatePlayer()
    M.refreshParty()
    local w = ns.way and ns.way.get and ns.way.get()
    if wayKey(w) ~= M.wayKey or (ns.links and ns.links.pinsVersion) ~= M.pinsSeen then return M.refreshWai() end
    M.placePins()
end

-- The waypoint's halo breathes slowly so it's the first thing you find on the map; a quest you picked
-- pulses for FOCUS seconds, then fades.
local FOCUS = 4

function M.pulse(now)
    for _, p in ipairs(active.wai or {}) do
        if p.f.kind == "waypoint" then p.f.glow:SetAlpha(0.55 + 0.45 * math.sin(now * 2.4)) end
    end
    local focus = M.focus
    if not focus then return end
    local age = now - focus.at
    if age > FOCUS + 0.6 then
        M.focus = nil
        M.focusPin:Hide()
        M.lightAt(0, 0, 0)
        return
    end
    local fade = 1 - M.ramp(age, FOCUS, FOCUS + 0.6)
    local beat = 0.5 + 0.5 * math.sin(age * 5)
    M.focusPin:SetAlpha(fade)
    M.focusPin.ring:SetSize(36 + 16 * beat, 36 + 16 * beat)
    M.focusPin.glow:SetAlpha(0.5 + 0.5 * beat)
    M.lightAt(focus.u, focus.t, fade * (0.6 + 0.4 * beat))
end
