-- The map window: almost all map. A dark sheet (moved by its top edge, sized by its corner) holds the
-- stitched world (stitch.lua); over it float the place you're pointing at (top left), the floating
-- quest log (questlog.lua, left), quiet coordinates (bottom left), and controls that show only while the
-- cursor is on the map: the continent switch, zone search, layers and close (top right), zoom and
-- "back to you" (bottom right).
--
-- Input: the wheel zooms about the cursor, drag pans, a click on a zone that's small on screen zooms
-- onto it, double-click zooms in, right-click zooms out, Ctrl-click sets wai's waypoint. One OnUpdate
-- (only while shown) runs the eased animation, the drag, the hover and a 0.1s tick. Nothing here takes
-- the keyboard except the search field while it has focus; Esc closes the window (UISpecialFrames).

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local T, C = E.T, E.C
local V = M.V
local guard = ns.core.guard

local STEP = 1.5   -- zoom per wheel notch or button press
local TICK = 0.1

local frame, viewport, canvas, pinLayer, labelLayer, empty, notice
local place, chrome, zoomBox, search, results, layersButton, layersPanel, switch
local readout, coords
local drag, lastClick = nil, { at = 0, x = 0, y = 0 }
local alpha, chromeAlpha, tick, noticeUntil = 0, 0, 0, 0
local buildHandle, buildGrip -- moving and sizing, defined with the settings below

-- Plain controls: no pills or chips anywhere in wai's UI, just text or an icon over the map with a shadow,
-- muted, gold under the cursor.
local function glyph(parent, text, size, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.label = E.text(b, text and #text > 2 and "regular" or "display", size or 15, C.muted)
    b.label:SetPoint("CENTER")
    b.label:SetShadowColor(0, 0, 0, 1)
    b.label:SetShadowOffset(1, -1)
    if text then b.label:SetText(text) end
    b:SetSize(math.max(24, math.ceil(b.label:GetStringWidth()) + 8), 24)
    b.tint = C.muted
    local function paint(c)
        b.label:SetTextColor(c[1], c[2], c[3])
        if b.icon then b.icon:SetVertexColor(c[1], c[2], c[3]) end
    end
    b.Paint = function() paint(b.disabled and C.subtle or b.tint) end
    function b:SetDisabled(d)
        self.disabled = d
        self.Paint()
    end
    b:SetScript("OnEnter", function(self)
        if not self.disabled then paint(C.gold) end
        if tip then T.tooltip(self, tip) end
    end)
    b:SetScript("OnLeave", function(self)
        self.Paint()
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", guard(function(self, mouse) if not self.disabled then onClick(mouse) end end))
    return b
end

-- The place you're looking at ---------------------------------------------------------------------------

-- The place chip: the zone under the cursor (else at the middle of the view), its level range, and the
-- continent it's on.
local function setPlace(mapID)
    if mapID == place.id then return end
    place.id = mapID
    local info = mapID and M.info(mapID)
    if not info then return place:Hide() end
    place.title:SetText(info.name or "")
    local range = M.levels(mapID)
    place.levels:SetText(range and ("Level " .. range) or "")
    local parent = info.parentMapID and info.parentMapID ~= 0 and M.info(info.parentMapID)
    place.where:SetText(parent and info.mapType and info.mapType >= 3 and parent.name or "")
    place:Show()
end

-- Zone search: the waypoint arrow's map index, best matches first.
local MAP_TYPE = { [1] = "World", [2] = "Continent", [3] = "Zone", [4] = "Dungeon", [5] = "Area", [6] = "Area" }

local function showResults(text)
    local found = (text ~= "" and ns.way and ns.way.searchMaps) and ns.way.searchMaps(text, #results.rows) or {}
    for i, row in ipairs(results.rows) do
        local hit = found[i]
        row:SetShown(hit ~= nil)
        if hit then
            row.id = hit.id
            row.name:SetText(hit.name)
            row.kind:SetText(MAP_TYPE[hit.type] or "")
        end
    end
    results:SetHeight(#found * 22 + 8)
    results:SetShown(#found > 0)
end

local function pickResult(index)
    local row = results.rows[index or 1]
    if not (row and row:IsShown() and row.id) then return end
    search.edit:SetText("")
    search.edit:ClearFocus()
    results:Hide()
    M.open(row.id)
end

local function buildSearch()
    search = E.searchBox(chrome, "Find a zone", guard(showResults), function() pickResult(1) end)
    search:SetSize(180, 26)
    results = CreateFrame("Frame", nil, chrome)
    results:SetFrameLevel(chrome:GetFrameLevel() + 20)
    results:SetWidth(240)
    results:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -4)
    T.box(results, 8, C.panel, C.lineStrong)
    results.rows = {}
    for i = 1, 7 do
        local row = CreateFrame("Button", nil, results)
        row:SetHeight(22)
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22)
        row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 22)
        row.bg = T.box(row, 6, C.clear)
        row.name = E.text(row, "regular", 12, C.text)
        row.name:SetPoint("LEFT", 8, 0)
        row.kind = E.text(row, "regular", 10, C.subtle)
        row.kind:SetPoint("RIGHT", -8, 0)
        row:SetScript("OnEnter", function(self)
            self.bg:SetFill(T.alpha(C.gold, 0.08))
            self.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        end)
        row:SetScript("OnLeave", function(self)
            self.bg:SetFill(C.clear)
            self.name:SetTextColor(C.text[1], C.text[2], C.text[3])
        end)
        row:SetScript("OnClick", guard(function() pickResult(i) end))
        results.rows[i] = row
    end
    results:Hide()
    M.search, M.results = search, results
end

local LAYERS = {
    { "wai", "wai's pins" }, { "quests", "Quests" }, { "flights", "Flight paths" },
    { "party", "Party and raid" }, { "labels", "Zone names" }, { "street", "Street detail" }, { "coords", "Coordinates" },
}

local function buildLayers()
    layersButton = glyph(chrome, "Layers", 12, nil, function()
        layersPanel:SetShown(not layersPanel:IsShown())
        if layersPanel:IsShown() then for _, row in ipairs(layersPanel.rows) do row:Refresh() end end
    end)
    layersPanel = CreateFrame("Frame", nil, chrome)
    layersPanel:SetFrameLevel(chrome:GetFrameLevel() + 20)
    layersPanel:SetSize(230, #LAYERS * 30 + 40)
    layersPanel:SetPoint("TOPRIGHT", layersButton, "BOTTOMRIGHT", 0, -6)
    T.box(layersPanel, 8, C.panel, C.lineStrong)
    local label = E.text(layersPanel, "display", 10, C.goldDim)
    label:SetPoint("TOPLEFT", 14, -12)
    label:SetText("ON THE MAP")
    layersPanel.rows = {}
    for i, l in ipairs(LAYERS) do
        local path = "worldmap.layers." .. l[1]
        local row = T.toggle(layersPanel, {
            label = l[2],
            get = function() return E.get(path) end,
            set = function(on) E.set(path, on) end,
        })
        row:SetPoint("TOPLEFT", 14, -30 - (i - 1) * 30)
        row:SetPoint("TOPRIGHT", -14, -30 - (i - 1) * 30)
        layersPanel.rows[i] = row
    end
    layersPanel:Hide()
    M.layersPanel = layersPanel
end

-- The continent switch: the continents' names as plain text (and the whole world), the one you're
-- looking at in full colour.
local function buildSwitch()
    switch = CreateFrame("Frame", nil, chrome)
    switch:SetHeight(24)
    switch.items = {}
    M.switch = switch
end

local function switchItem(i)
    local b = switch.items[i]
    if b then return b end
    b = glyph(switch, nil, 12, nil, function()
        local self = switch.items[i]
        if self.id then return M.open(self.id, { whole = true }) end
        M.fit()
    end)
    switch.items[i] = b
    return b
end

function M.updateSwitch()
    local list = { { name = "World" } }
    for _, c in ipairs(M.continents()) do list[#list + 1] = c end
    local x = 0
    for i, c in ipairs(list) do
        local b = switchItem(i)
        b.id = c.id
        b.label:SetText(c.name)
        b:SetWidth(math.ceil(b.label:GetStringWidth()) + 12)
        b:ClearAllPoints()
        b:SetPoint("LEFT", switch, "LEFT", x, 0)
        b:Show()
        x = x + b:GetWidth() + 4
    end
    for i = #list + 1, #switch.items do switch.items[i]:Hide() end
    switch:SetWidth(math.max(1, x))
    switch:SetShown(#list > 1)
end

-- Lights the continent the view is on (the world when it shows more than one).
local function markSwitch(zoom, cu, cv)
    local current
    if zoom > 1.4 then
        for _, c in ipairs(M.continents()) do
            if cu >= c.l and cu <= c.r and cv >= c.t and cv <= c.b then current = c.id end
        end
    end
    for _, b in ipairs(switch.items) do
        local on = b.id == current or (b.id == nil and current == nil)
        b.tint = on and C.text or C.muted
        if not b:IsMouseOver() then b.Paint() end
    end
end

-- Viewport --------------------------------------------------------------------------------------------

local function buildZoom()
    zoomBox = CreateFrame("Frame", nil, chrome)
    zoomBox:SetSize(30, 104)
    zoomBox:SetPoint("BOTTOMRIGHT", -16, 26)
    local me = glyph(zoomBox, nil, 15, "Back to you", function() M.centerOnMe() end)
    me.icon = me:CreateTexture(nil, "OVERLAY")
    me.icon:SetTexture(T.NAV)
    me.icon:SetSize(14, 14)
    me.icon:SetPoint("CENTER")
    me.Paint()
    me:SetPoint("TOP", 0, 0)
    local zin = glyph(zoomBox, "+", 18, "Zoom in (mouse wheel)", function() M.zoomBy(STEP) end)
    zin:SetPoint("TOP", me, "BOTTOM", 0, -2)
    readout = glyph(zoomBox, "1x", 10, "Click to see the whole world.", function() M.fit() end)
    readout.text = readout.label
    readout:SetPoint("TOP", zin, "BOTTOM", 0, 0)
    local zout = glyph(zoomBox, "-", 18, "Zoom out (mouse wheel)", function() M.zoomBy(1 / STEP) end)
    zout:SetPoint("TOP", readout, "BOTTOM", 0, 0)
    M.zoomIn, M.zoomOut, M.readout = zin, zout, readout
end

local function buildChrome()
    -- Controls that show on hover.
    chrome = CreateFrame("Frame", nil, viewport)
    chrome:SetAllPoints()
    chrome:SetFrameLevel(viewport:GetFrameLevel() + 50)
    chrome:SetAlpha(0)
    M.chrome = chrome

    local close = glyph(chrome, "×", 18, "Close (Esc)", function() frame:Hide() end)
    close:SetPoint("TOPRIGHT", -12, -12)
    M.closeButton = close
    buildLayers()
    layersButton:SetPoint("RIGHT", close, "LEFT", -8, 0)
    buildSearch()
    search:SetPoint("RIGHT", layersButton, "LEFT", -8, 0)
    buildSwitch()
    switch:SetPoint("RIGHT", search, "LEFT", -10, 0)
    buildZoom()

    -- Always there, but quiet: where you're pointing, and coordinates.
    place = CreateFrame("Frame", nil, viewport)
    place:SetFrameLevel(viewport:GetFrameLevel() + 45)
    place:SetSize(300, 40)
    place:SetPoint("TOPLEFT", 18, -14)
    place.title = E.text(place, "display", 17, C.gold)
    place.title:SetPoint("TOPLEFT")
    place.title:SetShadowColor(0, 0, 0, 1)
    place.title:SetShadowOffset(1, -1)
    place.levels = E.text(place, "regular", 11, C.muted)
    place.levels:SetPoint("BOTTOMLEFT", place.title, "BOTTOMRIGHT", 10, 2)
    place.where = E.text(place, "regular", 11, C.subtle)
    place.where:SetPoint("TOPLEFT", place.title, "BOTTOMLEFT", 0, -3)
    place:Hide()
    M.place = place

    coords = E.text(viewport, "regular", 11, C.muted, { layer = "OVERLAY" })
    coords:SetPoint("BOTTOMLEFT", 18, 14)
    coords:SetShadowColor(0, 0, 0, 1)
    coords:SetShadowOffset(1, -1)
    M.coords = coords

    notice = E.text(viewport, "regular", 12, C.text, { layer = "OVERLAY" })
    notice:SetPoint("BOTTOM", 0, 18)
    notice:SetShadowColor(0, 0, 0, 1)
    notice:SetShadowOffset(1, -1)
    notice:Hide()
end

-- A line at the bottom of the map for a few seconds.
function M.notice(text)
    notice:SetText(text)
    notice:SetAlpha(1)
    notice:Show()
    noticeUntil = GetTime() + 3
end

local function buildViewport()
    viewport = CreateFrame("Frame", "WaiWorldMapView", frame)
    viewport:SetPoint("TOPLEFT", 1, -1)
    viewport:SetPoint("BOTTOMRIGHT", -1, 1)
    viewport:SetClipsChildren(true)
    viewport:EnableMouse(true)
    viewport:EnableMouseWheel(true)
    viewport:SetScript("OnMouseDown", guard(function(_, button) M.mouseDown(button) end))
    viewport:SetScript("OnMouseUp", guard(function(_, button) M.mouseUp(button) end))
    viewport:SetScript("OnMouseWheel", guard(function(_, delta) M.wheel(delta) end))
    viewport:SetScript("OnLeave", guard(function() M.hoverAt(nil) end))
    M.viewport = viewport
    local sea = T.solid(viewport, "BACKGROUND", C.inset)
    sea:SetAllPoints()

    canvas = CreateFrame("Frame", nil, viewport)
    canvas:SetFrameLevel(viewport:GetFrameLevel() + 1)
    M.canvas = canvas

    local shade = CreateFrame("Frame", nil, viewport)
    shade:SetAllPoints()
    shade:SetFrameLevel(viewport:GetFrameLevel() + 20)
    local vignette = shade:CreateTexture(nil, "BORDER")
    vignette:SetTexture(M.VIGNETTE)
    vignette:SetAllPoints()
    vignette:SetVertexColor(0, 0, 0, 0.5)

    labelLayer = CreateFrame("Frame", nil, viewport)
    labelLayer:SetAllPoints()
    labelLayer:SetFrameLevel(viewport:GetFrameLevel() + 25)
    M.labelLayer = labelLayer
    M.buildStitch(canvas, labelLayer)

    pinLayer = CreateFrame("Frame", nil, viewport)
    pinLayer:SetAllPoints()
    pinLayer:SetFrameLevel(viewport:GetFrameLevel() + 30)
    M.buildPins(pinLayer)

    empty = E.text(viewport, "regular", 13, C.muted, { layer = "OVERLAY" })
    empty:SetPoint("CENTER")
    empty:SetText("There's no map for this place.")
    empty:Hide()
    buildChrome()
    buildHandle()
    buildGrip()
    M.buildQuestLog(viewport)
end

function M:Build()
    frame = CreateFrame("Frame", "WaiWorldMap", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    E.shadow(frame, 0.8)
    E.border(frame, C.line, C.inset)
    M.frame = frame
    buildViewport()

    frame:SetScript("OnShow", guard(function()
        alpha = 0
        frame:SetAlpha(0)
    end))
    frame:SetScript("OnHide", guard(function()
        drag = nil
        search.edit:SetText("")
        search.edit:ClearFocus()
        results:Hide()
        layersPanel:Hide()
        M.hoverAt(nil)
        GameTooltip:Hide()
    end))
    frame:SetScript("OnUpdate", guard(function(_, dt) M.update(dt) end))
    frame:Hide()
    tinsert(UISpecialFrames, "WaiWorldMap") -- Esc closes it
    E.on("QUEST_LOG_UPDATE", function()
        if not frame:IsShown() then return end
        M.refreshQuests()
        M.placePins()
        M.refreshQuestLog()
    end)
    E.on("MAP_EXPLORATION_UPDATED", function() M.refreshFog() end)

    E.mover(frame, "WorldMap", "World map", { "CENTER", "CENTER", 0, 0 })
end

-- Settings ----------------------------------------------------------------------------------------------

-- The window's size: the player's (the grip, or the options), never past the screen.
local function size(w, h)
    w = math.floor(math.min(w or M.db.width, UIParent:GetWidth() * 0.98) + 0.5)
    h = math.floor(math.min(h or M.db.height, UIParent:GetHeight() * 0.96) + 0.5)
    frame:SetSize(w, h)
    local mover = E.movers.WorldMap
    if mover then mover:SetSize(w, h) end
    local v = M.view
    if not v then return end
    v.w, v.h = w - 2, h - 2
    v.zoom, v.cu, v.cv = V.clamp(v, v.zoom, v.cu, v.cv)
    M.goal.zoom, M.goal.cu, M.goal.cv = V.clamp(v, M.goal.zoom, M.goal.cu, M.goal.cv)
    M.goal.anchor = nil
    M.applyView()
end
M.resize = size

function M.applySettings()
    size()
    coords:SetShown(M.db.layers.coords)
    M.applyQuestLog()
    if M.view then
        M.refreshFog()
        M.refreshPins()
        M.applyView()
    end
end

-- Moving and sizing ----------------------------------------------------------------------------------------------

-- The top edge moves the window through its mover, so edit mode and a /reload keep the place.
function buildHandle()
    local band = CreateFrame("Frame", nil, viewport)
    band:SetPoint("TOPLEFT")
    band:SetPoint("TOPRIGHT")
    band:SetHeight(14)
    band:SetFrameLevel(viewport:GetFrameLevel() + 44)
    band:EnableMouse(true)
    band:RegisterForDrag("LeftButton")
    band.line = T.fadedLine(band, T.alpha(C.goldSoft, 0.6))
    band.line:SetPoint("TOPLEFT", 40, -1)
    band.line:SetPoint("TOPRIGHT", -40, -1)
    band.line:SetAlpha(0)
    band:SetScript("OnEnter", function(self) self.line:SetAlpha(1) end)
    band:SetScript("OnLeave", function(self) self.line:SetAlpha(0) end)
    band:SetScript("OnDragStart", guard(function()
        local m = E.movers.WorldMap
        if not m or InCombatLockdown() then return end
        m:SetMovable(true)
        m:StartMoving()
        band.moving = m
    end))
    band:SetScript("OnDragStop", guard(function()
        local m = band.moving
        band.moving = nil
        if not m then return end
        m:StopMovingOrSizing()
        local x, y = m:GetCenter()
        local cx, cy = UIParent:GetCenter()
        if E.db and E.db.movers and x and cx then
            E.db.movers.WorldMap = { "CENTER", "CENTER", math.floor(x - cx + 0.5), math.floor(y - cy + 0.5) }
            E.save()
        end
    end))
    M.handle = band
end

-- The bottom-right grip sizes it (from its centre, as it hangs on its mover there).
function buildGrip()
    local grip = CreateFrame("Button", nil, chrome)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(chrome:GetFrameLevel() + 5)
    grip.dots = {}
    for i, p in ipairs({ { 12, 4 }, { 8, 4 }, { 12, 8 }, { 4, 4 }, { 8, 8 }, { 12, 12 } }) do
        local d = T.dot(grip, 2.5, C.goldDim, "OVERLAY")
        d:SetPoint("BOTTOMLEFT", p[1], p[2])
        grip.dots[i] = d
    end
    local function tint(c) for _, d in ipairs(grip.dots) do d:SetVertexColor(c[1], c[2], c[3]) end end
    grip:SetScript("OnEnter", function(self)
        tint(C.gold)
        T.tooltip(self, "Size", "Drag to make the map bigger or smaller. Drag its top edge to move it.")
    end)
    grip:SetScript("OnLeave", function() tint(C.goldDim) GameTooltip:Hide() end)
    local drag
    local function cursor()
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale() or 1
        return x / s, y / s
    end
    grip:SetScript("OnMouseDown", guard(function()
        local x, y = cursor()
        drag = { x = x, y = y, w = frame:GetWidth(), h = frame:GetHeight() }
    end))
    grip:SetScript("OnMouseUp", guard(function()
        if not drag then return end
        local w, h = drag.now and drag.now[1], drag.now and drag.now[2]
        drag = nil
        if not w then return end
        E.set("worldmap.width", math.floor(w / 10 + 0.5) * 10)
        E.set("worldmap.height", math.floor(h / 10 + 0.5) * 10)
    end))
    grip:SetScript("OnUpdate", guard(function()
        if not drag then return end
        local x, y = cursor()
        -- Centred: each side moves by the drag, so the corner stays under the cursor.
        local w = math.max(480, drag.w + 2 * (x - drag.x))
        local h = math.max(320, drag.h + 2 * (drag.y - y))
        drag.now = { w, h }
        size(w, h)
    end))
    M.grip = grip
end

-- The view -------------------------------------------------------------------------------------------------

-- Moves the canvas to the view: scaled for the zoom, its top left wherever the centre puts it.
function M.applyView()
    local v = M.view
    if not v then return end
    local s = V.scale(v)
    canvas:SetScale(s)
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", viewport, "TOPLEFT", (v.w / 2 - v.cu * v.cw * s) / s, -(v.h / 2 - v.cv * v.ch * s) / s)
    markSwitch(M.goal.zoom, M.goal.cu, M.goal.cv)
    readout.text:SetText(v.zoom < 9.95 and ("%.1fx"):format(v.zoom) or ("%dx"):format(v.zoom + 0.5))
    M.zoomIn:SetDisabled(M.goal.zoom >= v.max - 1e-3)
    M.zoomOut:SetDisabled(M.goal.zoom <= v.min + 1e-3)
    M.stitchView(v)
    M.placePins()
end

-- Puts a world on the canvas (built the first time). Returns false when the root has no art.
function M.setRoot(root)
    local w = M.stitch(root)
    if not w then
        M.view = nil
        canvas:Hide()
        empty:Show()
        return false
    end
    canvas:Show()
    empty:Hide()
    canvas:SetSize(w.cw, w.ch)
    if M.view and M.root == root then return true end
    M.root = root
    local v = V.new(frame:GetWidth() - 2, frame:GetHeight() - 2, w.cw, w.ch)
    -- The deepest zoom shows the finest art (a city's plan) at about 2.5 screen pixels a pixel.
    -- Or, on a world with street detail, its minimap pixels at about 3 screen pixels each.
    v.max = math.max(4, 2.5 / (V.scale(v, 1) * w.finest), w.street and 3 / (V.scale(v, 1) * w.street) or 0)
    M.view = v
    M.goal = { zoom = 1, cu = 0.5, cv = 0.5 }
    M.updateSwitch()
    M.refreshPins()
    M.refreshQuestLog()
    return true
end

-- The zoom and centre that frame a map (zone, city, continent), or nil when it isn't on this world.
local function framing(mapID)
    local l, r, t, b = M.canvasRect(mapID)
    if not l then return nil end
    return V.frame(M.view, l, r, t, b)
end

-- The world a map is on: Azeroth for everything placed on it, else the map itself (an instance, an
-- island of its own) or its nearest ancestor with art.
local function rootFor(mapID)
    if not mapID or M.placedOn(mapID, M.ROOT) then return M.ROOT end
    local id = mapID
    for _ = 1, 8 do
        if M.layers(id) then return id end
        local info = M.info(id)
        id = info and info.parentMapID
        if not id or id == 0 then break end
    end
    return M.ROOT
end

-- Opens the window on a map (default: where you are). how: { x, y (0..1 of mapID), zoom = how far in
-- past the map's own fit } or { whole = true } to frame the whole map; nothing: the opening zoom on you.
function M.open(mapID, how)
    local opening = not frame:IsShown()
    if opening then
        M.applySettings() -- the screen's size or UI scale may have changed since
        frame:Show()
    end
    how = how or {}
    local mine = M.playerMap()
    mapID = mapID or mine
    if not M.setRoot(rootFor(mapID)) then return false end
    local v = M.view
    local goal = {}
    local zoom, cu, cv = nil, nil, nil
    if mapID then zoom, cu, cv = framing(mapID) end
    if mapID and how.x and how.y then
        local u, t = M.toCanvas(mapID, how.x, how.y)
        if u then cu, cv, zoom = u, t, (zoom or 1) * (how.zoom or 1) end
    elseif mapID and mapID == mine and not how.whole and M.me then
        cu, cv, zoom = M.me.u, M.me.t, (zoom or 1) * M.db.zoom
    end
    if mapID == M.root then zoom, cu, cv = 1, 0.5, 0.5 end
    goal.zoom, goal.cu, goal.cv = V.clamp(v, zoom or 1, cu or 0.5, cv or 0.5)
    M.goal = goal
    if opening then
        -- A gentle settle: start a little further out and ease in.
        v.zoom, v.cu, v.cv = V.clamp(v, goal.zoom / 1.25, goal.cu, goal.cv)
    end
    M.applyView()
    return true
end

function M.toggle()
    if frame:IsShown() then return frame:Hide() end
    M.open()
end

function M.fit()
    if M.view then M.goal = { zoom = 1, cu = 0.5, cv = 0.5 } end
end

-- Zoom by `factor` about a screen point (default: the viewport's centre). Wheel notches stack on the
-- goal, so a quick spin zooms further, smoothly.
function M.zoomBy(factor, x, y)
    local v = M.view
    if not v then return end
    x, y = x or v.w / 2, y or v.h / 2
    local u, t = V.toMap(v, x, y)
    local zoom = math.max(v.min, math.min(v.max, M.goal.zoom * factor))
    local cu, cv = V.anchor(v, zoom, u, t, x, y)
    local goal = { anchor = { u = u, t = t, x = x, y = y } }
    goal.zoom, goal.cu, goal.cv = V.clamp(v, zoom, cu, cv)
    M.goal = goal
end

-- Glide to a canvas point at least as close as `zoom`.
function M.glide(u, t, zoom)
    local v = M.view
    if not v then return end
    local goal = {}
    goal.zoom, goal.cu, goal.cv = V.clamp(v, zoom or M.goal.zoom, u, t)
    M.goal = goal
end

function M.centerOnMe()
    if not M.me then return M.notice("You aren't on this map.") end
    local zoom = framing(M.me.map)
    M.glide(M.me.u, M.me.t, math.max(M.goal.zoom, (zoom or 1) * M.db.zoom))
end

-- Takes you to a quest: its marker on the map, framed with its zone, and a pulse over it.
function M.focusQuest(questID, q)
    local spot = M.questSpots and M.questSpots[questID]
    if not spot and q and E.modules.quests and E.modules.quests.where then
        local map, x, y = E.modules.quests.where(q)
        local u, t = M.toCanvas(map, x, y)
        if u then spot = { u = u, t = t, zone = map } end
    end
    if not spot then return M.notice("This quest has no marker on the map.") end
    local zoom = framing(spot.zone)
    M.glide(spot.u, spot.t, zoom or M.goal.zoom)
    M.focus = { u = spot.u, t = spot.t, at = GetTime() }
    M.placePins()
end

function M.setWaypoint(u, t)
    if not ns.way then return end
    local zone, x, y = M.zoneAt(u, t)
    local ok, err = ns.way.set(zone, x, y)
    if not ok and err then E.print(err) end
    M.refreshWai()
end

-- Input -----------------------------------------------------------------------------------------------------------

-- The cursor in viewport units from its top left.
function M.cursor()
    local cx, cy = GetCursorPosition()
    local s = viewport:GetEffectiveScale()
    return cx / s - viewport:GetLeft(), viewport:GetTop() - cy / s
end

function M.mouseDown(button)
    if button ~= "LeftButton" or not M.view then return end
    local x, y = M.cursor()
    drag = { x = x, y = y, moved = false }
end

-- A release that wasn't a drag is a click: a pin's own click first, then the map's.
function M.mouseUp(button, pin)
    local dragged = drag and drag.moved
    drag = nil
    if dragged then return end
    if pin and pin.onClick and not IsControlKeyDown() and pin:onClick(button) then return end
    M.click(button)
end

function M.click(button)
    local v = M.view
    if not v then return end
    local x, y = M.cursor()
    if button == "RightButton" then return M.zoomBy(1 / (STEP * STEP), x, y) end
    if button ~= "LeftButton" then return end
    local u, t = V.toMap(v, x, y)
    if u < 0 or u > 1 or t < 0 or t > 1 then return end
    if IsControlKeyDown() then return M.setWaypoint(u, t) end
    local now = GetTime()
    local double = now - lastClick.at < 0.35 and math.abs(x - lastClick.x) < 6 and math.abs(y - lastClick.y) < 6
    lastClick = { at = double and 0 or now, x = x, y = y }
    if double then return M.zoomBy(2, x, y) end
    -- A zone that's still small on screen: glide onto it.
    local zone = M.zoneAt(u, t)
    local zoom, cu, cv = nil, nil, nil
    if zone and zone ~= M.root then zoom, cu, cv = framing(zone) end
    if zoom and zoom > M.goal.zoom * 1.3 then M.glide(cu, cv, zoom) end
end

function M.wheel(delta)
    if not M.view then return end
    local x, y = M.cursor()
    M.zoomBy(delta > 0 and STEP or 1 / STEP, x, y)
end

-- The cursor over the map (nil: it left): the zone under it named and lit up.
function M.hoverAt(x, y)
    local v = M.view
    local u, t
    if x and v then u, t = V.toMap(v, x, y) end
    if u and (u < 0 or u > 1 or t < 0 or t > 1) then u = nil end
    M.cursorAt = u and { u = u, t = t } or nil
    local zone, zx, zy
    if u then zone, zx, zy = M.zoneAt(u, t) end
    if u then M.cursorAt.map, M.cursorAt.x, M.cursorAt.y = zone, zx, zy end
    if not M.focus then
        if u and (M.glowAlpha or 0) > 0.01 then M.lightAt(u, t, M.glowAlpha) else M.highlight:Hide() end
    end
    if not zone and v then zone = M.zoneAt(v.cu, v.cv) end
    setPlace(zone)
end

local function pct(x, y) return ("%.1f, %.1f"):format(x * 100, y * 100) end

function M.updateCoords()
    if not M.db.layers.coords then return end
    local parts = {}
    if M.me then parts[#parts + 1] = "|cff9298a3You|r  " .. pct(M.me.x, M.me.y) end
    local c = M.cursorAt
    if c and c.map and c.map ~= M.root then parts[#parts + 1] = "|cff9298a3Cursor|r  " .. pct(c.x, c.y) end
    coords:SetText(table.concat(parts, "     "))
end

-- Is the player running? Either answer can be secret; then it counts as standing still.
local function moving()
    if IsPlayerMoving then
        local m = IsPlayerMoving()
        return M.usable(m) and m == true
    end
    local speed = GetUnitSpeed and GetUnitSpeed("player")
    return M.usable(speed) and type(speed) == "number" and speed > 0
end

local function ease(from, to, dt, rate)
    local x = from + (to - from) * (1 - math.exp(-rate * dt))
    if math.abs(to - x) < 0.005 then return to end
    return x
end

-- Every frame while the window is shown.
function M.update(dt)
    if not frame:IsShown() then return end
    local db = M.db
    -- Fade: in on open, down while you run (unless the cursor is on the map), eased.
    local over = frame:IsMouseOver()
    local target = db.alpha
    if db.fade and moving() and not over then target = math.min(db.alpha, db.fadeAlpha) end
    alpha = ease(alpha, target, dt, 9)
    frame:SetAlpha(alpha)
    -- The controls show while the cursor is on the map (or the search or layers are open).
    local wanted = (over or search.edit:HasFocus() or layersPanel:IsShown()) and 1 or 0
    if chromeAlpha ~= wanted then
        chromeAlpha = ease(chromeAlpha, wanted, dt, 12)
        chrome:SetAlpha(chromeAlpha)
    end
    if notice:IsShown() then
        local left = noticeUntil - GetTime()
        if left <= 0 then notice:Hide() elseif left < 0.5 then notice:SetAlpha(left / 0.5) end
    end

    local v = M.view
    if v then
        if drag and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then drag = nil end
        if drag then
            local x, y = M.cursor()
            local dx, dy = x - drag.x, y - drag.y
            if not drag.moved and dx * dx + dy * dy > 16 then drag.moved = true end
            if drag.moved then
                v.zoom, v.cu, v.cv = V.pan(v, dx, dy)
                drag.x, drag.y = x, y
                M.goal = { zoom = v.zoom, cu = v.cu, cv = v.cv }
                M.applyView()
            end
        elseif M.goal and (v.zoom ~= M.goal.zoom or v.cu ~= M.goal.cu or v.cv ~= M.goal.cv) then
            V.step(v, M.goal, dt)
            M.applyView()
        end
        if viewport:IsMouseOver() and not drag then M.hoverAt(M.cursor()) end
    end

    M.pulse(GetTime())
    tick = tick + dt
    if tick >= TICK then
        tick = 0
        M.tickPins()
        M.updateCoords()
        if v and not viewport:IsMouseOver() then setPlace(M.zoneAt(v.cu, v.cv)) end
    end
end
