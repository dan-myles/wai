-- Everything drawn over the map art: you, your group, wai's waypoint and the places wai pointed out in
-- chat, quest objectives and flight masters. Pins sit on an unscaled layer over the canvas and are
-- placed from map coordinates whenever the view moves, so they keep their size at every zoom.
-- Each layer is rebuilt from the client when the map changes; you and your group every tick.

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
    if not (M.mapID and on("wai")) then return M.placePins() end
    for _, p in ipairs(ns.links and ns.links.pins or {}) do
        local from
        if p.zone == "" then from = M.playerMap() elseif ns.way then from = ns.way.findMap(p.zone) end
        local u, t = nil, nil
        if from then u, t = M.project(from, p.x / 100, p.y / 100, M.mapID) end
        if u then
            local f = add("wai", "reply", u, t)
            f.data, f.tip, f.onClick = p, replyTip, replyClick
        end
    end
    if w then
        local u, t = M.project(w.map, w.x, w.y, M.mapID)
        if u then
            local f = add("wai", "waypoint", u, t)
            f.data, f.tip, f.onClick = w, waypointTip, waypointClick
            f:SetFrameLevel(M.pinLayer:GetFrameLevel() + 6)
        end
    end
    M.placePins()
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

function M.refreshQuests()
    clear("quests")
    if not (M.mapID and on("quests") and C_QuestLog) then return end
    local list = call(C_QuestLog.GetQuestsOnMap, M.mapID)
    for _, q in ipairs(type(list) == "table" and list or {}) do
        local id, x, y = q.questID, q.x, q.y
        if usable(id) and usable(x) and usable(y) and tonumber(x) and tonumber(y) then
            local f = add("quests", "quest", x, y)
            local complete = call(C_QuestLog.IsComplete, id) or call(C_QuestLog.ReadyForTurnIn, id)
            f.complete = usable(complete) and complete and true or false
            f.glyph:SetText(f.complete and "?" or "")
            f.dot:SetShown(not f.complete)
            f.data, f.tip, f.onClick = id, questTip, nil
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
    if not (M.mapID and on("flights") and C_TaxiMap) then return end
    local nodes = call(C_TaxiMap.GetAllTaxiNodes, M.mapID)
    local enemy = enemyFaction()
    for _, node in ipairs(type(nodes) == "table" and nodes or {}) do
        local pos = node.position
        local x, y
        if type(pos) == "table" then
            if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
        end
        if usable(x) and usable(y) and tonumber(x) and (enemy == nil or node.faction ~= enemy) then
            local f = add("flights", "flight", x, y)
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

local function unitTip(self) if self.data then T.tooltip(self, self.data) end end

-- Your group, in class colours. Positions, names and classes can be secret: those members are skipped
-- or drawn in gold without a name.
function M.refreshParty()
    clear("party")
    if not (M.mapID and on("party")) then return end
    local prefix, n = "party", GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
    if IsInRaid and IsInRaid() then prefix, n = "raid", GetNumGroupMembers() end
    if not usable(n) then return end
    for i = 1, n do
        local unit = prefix .. i
        local me = UnitIsUnit(unit, "player")
        if issecretvalue and issecretvalue(me) then me = false end
        local pos = not me and call(C_Map.GetPlayerMapPosition, M.mapID, unit)
        local x, y
        if type(pos) == "table" and pos.GetXY then x, y = pos:GetXY() end
        if usable(x) and usable(y) and not (x == 0 and y == 0) then
            local f = add("party", "party", x, y)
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
end

-- Your arrow turns with you. Facing can be nil (some instances, vehicles) or secret: then a dot.
function M.updatePlayer()
    local x, y = M.playerAt(M.mapID)
    M.me = x and { u = x, t = y } or nil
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

function M.placePins()
    if not M.pinLayer then return end
    for _, layer in ipairs(ORDER) do
        for _, p in ipairs(active[layer] or {}) do
            -- A map without art has no view: nothing to place on.
            if M.view then place(p.f, p.u, p.t) else p.f:Hide() end
        end
    end
    if not M.view then return M.player:Hide() end
    if M.me then place(M.player, M.me.u, M.me.t) else M.player:Hide() end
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

-- The waypoint's halo breathes slowly so it's the first thing you find on the map.
function M.pulse(now)
    for _, p in ipairs(active.wai or {}) do
        if p.f.kind == "waypoint" then p.f.glow:SetAlpha(0.55 + 0.45 * math.sin(now * 2.4)) end
    end
end
