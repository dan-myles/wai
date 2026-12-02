-- The map window: a wai panel (gold Friz title, breadcrumb, zone search, layers and close in the
-- header), the map viewport with its vignette, zoom controls and hover chip, and a footer with
-- coordinates and how-tos. Input: the wheel zooms about the cursor, drag pans, a click opens the zone
-- under it, double-click zooms in, right-click goes up, Ctrl-click sets wai's waypoint. One OnUpdate
-- (only while the window is shown) runs the eased animation, the drag, the hover and a 0.1s tick.
-- Nothing here takes the keyboard except the search field while it has focus.

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local T, C = E.T, E.C
local V = M.V
local guard = ns.core.guard

local PAD, HEADER, FOOTER = 12, 56, 30
local ASPECT = 1.5 -- the game's map art is 3:2
local STEP = 1.5   -- zoom per wheel notch or button press
local TICK = 0.1

local frame, viewport, canvas, shade, pinLayer, empty
local title, levels, crumbs, chevrons, search, results, layersButton, layersPanel
local readout, hover, coords
local drag, lastClick = nil, { at = 0, x = 0, y = 0 }
local alpha, canvasAlpha, tick = 0, 1, 0

-- Header --------------------------------------------------------------------------------------------------

-- The breadcrumb, top level first; the last part is the map you're on.
local function updateCrumbs()
    local path = M.path(M.mapID)
    local x = 0
    for i, crumb in ipairs(crumbs) do
        local part = path[i]
        crumb:SetShown(part ~= nil)
        chevrons[i]:SetShown(part ~= nil and i > 1)
        if part then
            if i > 1 then
                chevrons[i]:ClearAllPoints()
                chevrons[i]:SetPoint("LEFT", crumb:GetParent(), "TOPLEFT", 16 + x + 3, -42)
                x = x + 14
            end
            crumb.id = part.id
            crumb.child = path[i + 1] and path[i + 1].id
            crumb.current = i == #path
            crumb.label:SetText(part.name)
            local c = crumb.current and C.text or C.muted
            crumb.label:SetTextColor(c[1], c[2], c[3])
            local w = math.ceil(crumb.label:GetStringWidth())
            crumb:SetSize(w, 16)
            crumb:ClearAllPoints()
            crumb:SetPoint("LEFT", crumb:GetParent(), "TOPLEFT", 16 + x, -42)
            x = x + w
        end
    end
end

function M.updateHeader()
    local info = M.info(M.mapID)
    title:SetText(info and info.name or "World map")
    local range = M.levels(M.mapID)
    levels:SetText(range and ("Level " .. range) or "")
    updateCrumbs()
end

local function crumb(parent, i)
    local b = CreateFrame("Button", nil, parent)
    b.label = E.text(b, "regular", 11, C.muted)
    b.label:SetPoint("LEFT")
    b:SetScript("OnEnter", function(self)
        if not self.current then self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
    end)
    b:SetScript("OnLeave", function(self)
        local c = self.current and C.text or C.muted
        self.label:SetTextColor(c[1], c[2], c[3])
    end)
    b:SetScript("OnClick", guard(function(self)
        if self.current then return end
        M.show(self.id, { from = self.child })
    end))
    local chevron = parent:CreateTexture(nil, "OVERLAY")
    chevron:SetTexture(T.ARROW)
    chevron:SetSize(8, 8)
    chevron:SetRotation(-math.pi / 2)
    chevron:SetVertexColor(C.subtle[1], C.subtle[2], C.subtle[3])
    crumbs[i], chevrons[i] = b, chevron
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
    search = E.searchBox(frame, "Find a zone", guard(showResults), function() pickResult(1) end)
    search:SetSize(190, 26)
    results = CreateFrame("Frame", nil, frame)
    results:SetFrameLevel(frame:GetFrameLevel() + 60)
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
    { "party", "Party and raid" }, { "coords", "Coordinates" },
}

local function buildLayers()
    layersButton = T.button(frame, "outline", "Layers", { height = 26, size = 11, onClick = function()
        layersPanel:SetShown(not layersPanel:IsShown())
        if layersPanel:IsShown() then for _, row in ipairs(layersPanel.rows) do row:Refresh() end end
    end })
    layersPanel = CreateFrame("Frame", nil, frame)
    layersPanel:SetFrameLevel(frame:GetFrameLevel() + 60)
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

-- Viewport --------------------------------------------------------------------------------------------------

-- A dark fade along one inside edge of the viewport.
local function edgeFade(point1, point2, horizontal, size, from, to)
    local t = T.solid(shade, "ARTWORK", C.clear)
    t:SetPoint(point1)
    t:SetPoint(point2)
    if horizontal then t:SetWidth(size) else t:SetHeight(size) end
    T.gradient(t, horizontal and "HORIZONTAL" or "VERTICAL", from, to)
end

local function zoomButton(parent, text, tip, onClick)
    local b = T.button(parent, "ghost", text, { width = 28, height = 26, radius = 6, size = 15, onClick = onClick })
    b:HookScript("OnEnter", function(self) T.tooltip(self, tip) end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function buildControls()
    local zoom = CreateFrame("Frame", nil, viewport)
    zoom:SetFrameLevel(viewport:GetFrameLevel() + 40)
    zoom:SetSize(34, 118)
    zoom:SetPoint("BOTTOMRIGHT", -10, 10)
    T.box(zoom, 8, T.alpha(C.bg, 0.88), C.line)
    local me = zoomButton(zoom, nil, "Back to you", function() M.centerOnMe() end)
    me.icon = me:CreateTexture(nil, "OVERLAY")
    me.icon:SetTexture(T.NAV)
    me.icon:SetSize(13, 13)
    me.icon:SetPoint("CENTER")
    me.Paint(false)
    me:SetPoint("TOP", 0, -3)
    local zin = zoomButton(zoom, "+", "Zoom in (mouse wheel)", function() M.zoomBy(STEP) end)
    zin:SetPoint("TOP", me, "BOTTOM", 0, -2)
    readout = CreateFrame("Button", nil, zoom)
    readout:SetSize(30, 20)
    readout:SetPoint("TOP", zin, "BOTTOM", 0, -2)
    readout.text = E.text(readout, "display", 10, C.muted)
    readout.text:SetPoint("CENTER")
    readout:SetScript("OnClick", guard(function() M.fit() end))
    readout:SetScript("OnEnter", function(self)
        readout.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        T.tooltip(self, "Zoom", "Click to see the whole map.")
    end)
    readout:SetScript("OnLeave", function()
        readout.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
        GameTooltip:Hide()
    end)
    local zout = zoomButton(zoom, "-", "Zoom out (mouse wheel)", function() M.zoomBy(1 / STEP) end)
    zout:SetPoint("TOP", readout, "BOTTOM", 0, -2)
    M.zoomIn, M.zoomOut, M.readout = zin, zout, readout

    -- The zone under the cursor on a continent or the world: its name and level range.
    hover = CreateFrame("Frame", nil, viewport)
    hover:SetFrameLevel(viewport:GetFrameLevel() + 40)
    hover:SetHeight(24)
    hover:SetPoint("TOPLEFT", 10, -10)
    T.box(hover, 8, T.alpha(C.bg, 0.88), C.line)
    hover.name = E.text(hover, "display", 12, C.gold)
    hover.name:SetPoint("LEFT", 10, 0)
    hover.levels = E.text(hover, "regular", 11, C.muted)
    hover.levels:SetPoint("LEFT", hover.name, "RIGHT", 8, 0)
    hover:Hide()
    M.hoverChip = hover
end

local function buildViewport()
    viewport = CreateFrame("Frame", "WaiWorldMapView", frame)
    viewport:SetPoint("TOPLEFT", PAD, -HEADER)
    viewport:SetClipsChildren(true)
    viewport:EnableMouse(true)
    viewport:EnableMouseWheel(true)
    E.border(viewport, C.line, C.inset)
    viewport:SetScript("OnMouseDown", guard(function(_, button) M.mouseDown(button) end))
    viewport:SetScript("OnMouseUp", guard(function(_, button) M.mouseUp(button) end))
    viewport:SetScript("OnMouseWheel", guard(function(_, delta) M.wheel(delta) end))
    viewport:SetScript("OnLeave", guard(function() M.hoverAt(nil) end))
    M.viewport = viewport

    canvas = CreateFrame("Frame", nil, viewport)
    canvas:SetFrameLevel(viewport:GetFrameLevel() + 1)
    M.canvas = canvas
    M.buildArt(canvas)

    shade = CreateFrame("Frame", nil, viewport)
    shade:SetAllPoints()
    shade:SetFrameLevel(viewport:GetFrameLevel() + 20)
    local vignette = shade:CreateTexture(nil, "BORDER")
    vignette:SetTexture(M.VIGNETTE)
    vignette:SetAllPoints()
    vignette:SetVertexColor(0, 0, 0, 0.62)
    local edge, clear = T.alpha(C.inset, 0.9), T.alpha(C.inset, 0)
    edgeFade("TOPLEFT", "TOPRIGHT", false, 34, clear, edge)
    edgeFade("BOTTOMLEFT", "BOTTOMRIGHT", false, 34, edge, clear)
    edgeFade("TOPLEFT", "BOTTOMLEFT", true, 34, edge, clear)
    edgeFade("TOPRIGHT", "BOTTOMRIGHT", true, 34, clear, edge)

    pinLayer = CreateFrame("Frame", nil, viewport)
    pinLayer:SetAllPoints()
    pinLayer:SetFrameLevel(viewport:GetFrameLevel() + 30)
    M.buildPins(pinLayer)

    empty = E.text(viewport, "regular", 13, C.muted, { layer = "OVERLAY" })
    empty:SetPoint("CENTER")
    empty:SetText("There's no map for this place. Right-click to go up.")
    empty:Hide()
    buildControls()
end

function M:Build()
    frame = CreateFrame("Frame", "WaiWorldMap", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetSize(self.db.width, HEADER + FOOTER + (self.db.width - 2 * PAD) / ASPECT)
    T.panel(frame, 10)
    local sheen = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    sheen:SetTexture(T.SOLID)
    sheen:SetPoint("TOPLEFT", 10, -1)
    sheen:SetPoint("TOPRIGHT", -10, -1)
    sheen:SetHeight(HEADER - 8)
    T.gradient(sheen, "VERTICAL", T.alpha(C.gold, 0), T.alpha(C.gold, 0.07))
    M.frame = frame

    title = E.text(frame, "display", 15, C.gold)
    title:SetPoint("TOPLEFT", 16, -12)
    levels = E.text(frame, "regular", 11, C.muted)
    levels:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 10, 1)
    M.title = title
    crumbs, chevrons = {}, {}
    for i = 1, 6 do crumb(frame, i) end
    M.crumbs = crumbs

    local close = T.button(frame, "ghost", nil, { width = 26, height = 26, radius = 13, onClick = function() frame:Hide() end })
    close:SetPoint("TOPRIGHT", -10, -14)
    close.label = T.label(close, "regular", 16, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    buildLayers()
    layersButton:SetPoint("RIGHT", close, "LEFT", -8, 0)
    buildSearch()
    search:SetPoint("RIGHT", layersButton, "LEFT", -8, 0)

    buildViewport()

    coords = E.text(frame, "regular", 11, C.text)
    coords:SetPoint("BOTTOMLEFT", 16, 10)
    M.coords = coords
    local how = E.text(frame, "regular", 11, C.subtle)
    how:SetPoint("BOTTOMRIGHT", -16, 10)
    how:SetJustifyH("RIGHT")
    how:SetText("Scroll to zoom  ·  Drag to move  ·  Right-click to go up  ·  Ctrl-click sets your waypoint")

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
    E.on("QUEST_LOG_UPDATE", function() if frame:IsShown() then M.refreshQuests(); M.placePins() end end)

    E.mover(frame, "WorldMap", "World map", { "CENTER", "CENTER", 0, 30 })
end

-- Settings ----------------------------------------------------------------------------------------------------

function M.applySettings()
    local db = M.db
    local w = db.width
    local vw = w - 2 * PAD
    local vh = math.floor(vw / ASPECT + 0.5)
    frame:SetScale(db.scale)
    frame:SetSize(w, HEADER + vh + FOOTER)
    viewport:SetSize(vw, vh)
    local mover = E.movers.WorldMap
    if mover then mover:SetSize(w * db.scale, (HEADER + vh + FOOTER) * db.scale) end
    coords:SetShown(db.layers.coords)
    local v = M.view
    if v then
        v.w, v.h = vw, vh
        v.zoom, v.cu, v.cv = V.clamp(v, v.zoom, v.cu, v.cv)
        M.goal.zoom, M.goal.cu, M.goal.cv = V.clamp(v, M.goal.zoom, M.goal.cu, M.goal.cv)
        M.goal.anchor = nil
        M.refreshPins()
        M.applyView()
    end
end

-- Showing maps ------------------------------------------------------------------------------------------------

-- Moves the canvas to the view: scaled for the zoom, its top left wherever the centre puts it.
function M.applyView()
    local v = M.view
    if not v then return end
    local s = V.scale(v)
    canvas:SetScale(s)
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", viewport, "TOPLEFT", (v.w / 2 - v.cu * v.cw * s) / s, -(v.h / 2 - v.cv * v.ch * s) / s)
    readout.text:SetText(("%.1fx"):format(v.zoom))
    M.zoomIn:SetDisabled(M.goal.zoom >= v.max - 1e-3)
    M.zoomOut:SetDisabled(M.goal.zoom <= v.min + 1e-3 and not M.parentOf(M.mapID))
    M.placePins()
end

-- Shows a map. how: { u, t, zoom } to start on a point, or { from = childID } to start framed on that
-- child and pull back to the whole map (going up).
function M.show(mapID, how)
    how = how or {}
    M.pending = nil
    M.mapID = mapID
    M.changedAt = GetTime()
    M.hoverAt(nil)
    local cw, ch = M.loadArt(mapID)
    M.updateHeader()
    if not cw then
        M.view = nil
        canvas:Hide()
        empty:Show()
        M.refreshPins()
        return false
    end
    canvas:Show()
    empty:Hide()
    canvas:SetSize(cw, ch)
    local v = V.new(viewport:GetWidth(), viewport:GetHeight(), cw, ch, M.maxZoom(mapID))
    M.view = v
    local goal = { zoom = 1, cu = 0.5, cv = 0.5 }
    if how.u then goal.zoom, goal.cu, goal.cv = V.clamp(v, how.zoom or 1, how.u, how.t) end
    local l, r, t, b
    if how.from then l, r, t, b = M.rect(how.from, mapID) end
    if l then
        v.zoom, v.cu, v.cv = V.frame(v, l, r, t, b)
    else
        v.zoom, v.cu, v.cv = goal.zoom, goal.cu, goal.cv
    end
    M.goal = goal
    canvasAlpha = 0
    canvas:SetAlpha(0)
    M.refreshPins()
    M.applyView()
    return true
end

-- Opens the window on a map (default: where you are, zoomed in on you by the opening zoom).
function M.open(mapID, focus)
    if not frame:IsShown() then frame:Show() end
    local mine = M.playerMap()
    mapID = mapID or mine
    if mapID and not M.layers(mapID) then mapID = M.parentOf(mapID) or mapID end
    if not focus and mapID and mapID == mine then
        local x, y = M.playerAt(mapID)
        if x then focus = { u = x, t = y, zoom = M.db.zoom } end
    end
    if not mapID then return M.show(947) end
    return M.show(mapID, focus)
end

function M.toggle()
    if frame:IsShown() then return frame:Hide() end
    M.open()
end

function M.up()
    local parent = M.mapID and M.parentOf(M.mapID)
    if parent then M.show(parent, { from = M.mapID }) end
end

-- Into a child zone: the parent zooms onto it first, then the child takes over.
function M.enter(child)
    local l, r, t, b = M.rect(child, M.mapID)
    if not (l and M.view) then return M.show(child) end
    local goal = {}
    goal.zoom, goal.cu, goal.cv = V.frame(M.view, l, r, t, b)
    M.goal = goal
    M.pending = { id = child, at = GetTime() }
end

function M.fit()
    if M.view then M.goal = { zoom = 1, cu = 0.5, cv = 0.5 } end
end

-- Zoom by `factor` about a screen point (default: the viewport's centre). Wheel notches stack on the
-- goal, so a quick spin zooms further, smoothly.
function M.zoomBy(factor, x, y)
    local v = M.view
    if not v or M.pending then return end
    x, y = x or v.w / 2, y or v.h / 2
    local u, t = V.toMap(v, x, y)
    local zoom = math.max(v.min, math.min(v.max, M.goal.zoom * factor))
    local cu, cv = V.anchor(v, zoom, u, t, x, y)
    local goal = { anchor = { u = u, t = t, x = x, y = y } }
    goal.zoom, goal.cu, goal.cv = V.clamp(v, zoom, cu, cv)
    M.goal = goal
end

function M.centerOnMe()
    if not M.me then return M.open() end
    local v = M.view
    local goal = {}
    goal.zoom, goal.cu, goal.cv = V.clamp(v, math.max(M.goal.zoom, M.db.zoom), M.me.u, M.me.t)
    M.goal = goal
end

function M.setWaypoint(u, t)
    if not ns.way then return end
    local zone, x, y = M.zoneAt(M.mapID, u, t)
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
    if button == "RightButton" then return M.up() end
    local v = M.view
    if button ~= "LeftButton" or not v or M.pending then return end
    local x, y = M.cursor()
    local u, t = V.toMap(v, x, y)
    if u < 0 or u > 1 or t < 0 or t > 1 then return end
    if IsControlKeyDown() then return M.setWaypoint(u, t) end
    local now = GetTime()
    local double = now - lastClick.at < 0.35 and math.abs(x - lastClick.x) < 6 and math.abs(y - lastClick.y) < 6
    lastClick = { at = double and 0 or now, x = x, y = y }
    if double then return M.zoomBy(2, x, y) end
    local child = M.childAt(M.mapID, u, t)
    if child then M.enter(child.mapID) end
end

function M.wheel(delta)
    local v = M.view
    if not v or M.pending then return end
    -- Past the whole map, the wheel goes up a level (not twice in one spin).
    if delta < 0 and M.goal.zoom <= v.min + 1e-3 and v.zoom <= v.min + 0.02 then
        if GetTime() - (M.changedAt or 0) > 0.4 then M.up() end
        return
    end
    local x, y = M.cursor()
    M.zoomBy(delta > 0 and STEP or 1 / STEP, x, y)
end

-- The cursor over the map (nil: it left): coordinates, and the zone it would open, lit up.
function M.hoverAt(x, y)
    local v = M.view
    local u, t
    if x and v then u, t = V.toMap(v, x, y) end
    if u and (u < 0 or u > 1 or t < 0 or t > 1) then u = nil end
    M.cursorAt = u and { u = u, t = t } or nil
    local child = u and M.childAt(M.mapID, u, t)
    if not child then
        M.hovered = nil
        M.highlight:Hide()
        hover:Hide()
        return
    end
    M.lightAt(M.mapID, u, t, v.cw, v.ch)
    if M.hovered == child.mapID then return end
    M.hovered = child.mapID
    hover.name:SetText(child.name or "")
    local range = M.levels(child.mapID)
    hover.levels:SetText(range or "")
    hover:SetWidth(math.ceil(hover.name:GetStringWidth() + (range and hover.levels:GetStringWidth() + 8 or 0)) + 20)
    hover:Show()
end

local function pct(p) return ("%.1f, %.1f"):format(p.u * 100, p.t * 100) end

function M.updateCoords()
    if not M.db.layers.coords then return end
    local parts = {}
    if M.me then parts[#parts + 1] = "|cff9298a3You|r  " .. pct(M.me) end
    if M.cursorAt then parts[#parts + 1] = "|cff9298a3Cursor|r  " .. pct(M.cursorAt) end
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

-- Every frame while the window is shown.
function M.update(dt)
    if not frame:IsShown() then return end
    local db = M.db
    -- Fade: in on open, down while you run (unless the cursor is on the map), eased.
    local target = db.alpha
    if db.fade and moving() and not frame:IsMouseOver() then target = math.min(db.alpha, db.fadeAlpha) end
    alpha = alpha + (target - alpha) * (1 - math.exp(-10 * dt))
    if math.abs(target - alpha) < 0.005 then alpha = target end
    frame:SetAlpha(alpha)
    if canvasAlpha < 1 then
        canvasAlpha = math.min(1, canvasAlpha + dt / 0.18)
        canvas:SetAlpha(canvasAlpha)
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
            local arrived = V.step(v, M.goal, dt)
            M.applyView()
            if M.pending and (arrived or GetTime() - M.pending.at > 0.3) then M.show(M.pending.id) end
        elseif M.pending then
            M.show(M.pending.id)
        end
        if viewport:IsMouseOver() and not drag then M.hoverAt(M.cursor()) end
    end

    M.pulse(GetTime())
    tick = tick + dt
    if tick >= TICK then
        tick = 0
        M.tickPins()
        M.updateCoords()
    end
end
