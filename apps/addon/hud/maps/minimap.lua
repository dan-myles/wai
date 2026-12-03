-- The round minimap at the bottom centre of the screen (HUD.md, "Design"): Minimap is lifted out of
-- MinimapCluster into a wai holder on a mover, masked round, framed by a gold rim on a dark band with
-- a soft shadow and an inner shade, the zone and clock as a line over the rim, and the mail,
-- tracking and queue indicators on badges just inside it. The client's own frame round the map is
-- removed. buttons.lua (addon buttons) extends the same module.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local MEDIA = "Interface\\AddOns\\wai\\hud\\maps\\media\\"
-- Hi-res anti-aliased disc (tools/maps_media.lua); the stock round mask is the fallback.
local MASK = MEDIA .. "mask.tga"
local FALLBACK_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local M = E.module("maps", {
    label = "Minimap",
    order = 20,
    defaults = {
        size = 180,
        chip = "always",
        zone = "zone",
        zoneColor = "gold",
        clock = "local",
        coords = "hover",
        tracking = false,
        buttons = "flyout",
    },
    options = {
        { title = "Minimap", rows = {
            { key = "size", type = "range", min = 100, max = 260, step = 1, label = "Size", hint = "How wide the round minimap is." },
            { key = "chip", type = "select", values = { { "always", "Always" }, { "hover", "On mouseover" } }, label = "Zone and clock", hint = "The line over the top of the map." },
            { key = "zone", type = "select", values = { { "zone", "Zone" }, { "subzone", "Subzone" } }, label = "Location chip", hint = "Show the zone (Ashenvale) or the spot inside it (Astranaar)." },
            { key = "zoneColor", type = "select", values = { { "gold", "Gold" }, { "pvp", "By PvP status" } }, label = "Location colour", hint = "PvP status: blue sanctuary, green friendly, red hostile, orange contested." },
            { key = "clock", type = "select", values = { { "local", "Local time" }, { "server", "Server time" }, { "none", "Off" } }, label = "Clock", hint = "The time beside the zone name." },
            { key = "coords", type = "select", values = { { "always", "Always" }, { "hover", "On mouseover" }, { "none", "Off" } }, label = "Coordinates", hint = "Your map position near the bottom of the minimap." },
            { key = "tracking", type = "toggle", label = "Tracking button", hint = "Right-clicking the map opens tracking either way." },
        } },
        { title = "Buttons", rows = {
            { key = "buttons", type = "select", values = { { "flyout", "In a flyout" }, { "orbit", "Around the map" } }, label = "Addon buttons", hint = "Gather other addons' minimap buttons behind one button on the rim, or leave them circling the map." },
        } },
    },
})
M.MEDIA = MEDIA

local PVP = {
    sanctuary = T.hex("68CCEF"), friendly = T.hex("1AFF1A"), hostile = T.hex("FF1A1A"),
    contested = T.hex("FFB300"), combat = T.hex("FF1A1A"), arena = T.hex("FF1A1A"),
}

-- Badges just inside the rim, in degrees counter-clockwise from the right. The top is the chip and
-- wai's portrait; the bottom is the coordinates.
M.ANGLES = { tracking = 145, queue = 35, battlefield = 55, mail = 215, buttons = 325 }

-- Secret first: even comparing a secret with nil can throw.
local function usable(v)
    if issecretvalue and issecretvalue(v) then return false end
    return v ~= nil
end
M.usable = usable

-- A child frame by key, or nil: cluster pieces differ between client builds.
local function field(t, key)
    local v = type(t) == "table" and t[key]
    return type(v) == "table" and v or nil
end
M.field = field

-- Keeps a Blizzard frame where wai put it. Edit mode, the micro menu and LibDBIcon re-anchor these
-- frames on their own schedule; re-placing after any foreign SetPoint wins without replacing their
-- methods. `frame.waiPlace = nil` releases it.
function M.pin(frame, place)
    frame.waiPlace = place
    local function apply(self)
        if self.waiPlacing or not self.waiPlace then return end
        self.waiPlacing = true
        local ok, err = pcall(self.waiPlace, self)
        self.waiPlacing = nil
        if not ok then ns.core.report("ui maps: " .. tostring(err)) end
    end
    apply(frame)
    if frame.waiPinned then return end
    frame.waiPinned = true
    hooksecurefunc(frame, "SetPoint", apply)
end

-- A point on a circle around the map's centre; inset > 0 is inside the rim.
function M.around(frame, angle, inset)
    local r = M.db.size / 2 - (inset or 0)
    local a = math.rad(angle)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

-- A dark round badge with a gold hairline behind a small Blizzard button, shown and hidden with it.
function M.badge(frame, size)
    if frame.waiBadge then return end
    local ring = T.dot(frame, size + 2 * T.px(), T.alpha(C.goldDim, 0.9), "BACKGROUND")
    ring:SetTexture(MASK)
    ring:SetDrawLayer("BACKGROUND", -8)
    ring:SetPoint("CENTER")
    local back = T.dot(frame, size, T.alpha(C.bg, 0.9), "BACKGROUND")
    back:SetTexture(MASK)
    back:SetDrawLayer("BACKGROUND", -7)
    back:SetPoint("CENTER")
    frame.waiBadge = back
end

-- Frames ----------------------------------------------------------------------------------------------

local holder, overlay, chip, coords

-- Blizzard's minimap furniture: compass ring, borders, zoom buttons, calendar, zone text, clock.
local function art()
    local cluster = MinimapCluster
    return {
        _G.MinimapCompassTexture, _G.MinimapBorder, _G.MinimapBorderTop, _G.MinimapNorthTag,
        _G.MinimapZoomIn, _G.MinimapZoomOut, field(Minimap, "ZoomIn"), field(Minimap, "ZoomOut"),
        _G.MiniMapWorldMapButton, _G.MinimapToggleButton, _G.GameTimeFrame, _G.TimeManagerClockButton,
        _G.MinimapZoneTextButton, _G.ExpansionLandingPageMinimapButton,
        field(cluster, "BorderTop"), field(cluster, "ZoneTextButton"),
        -- The client's own frame round the map (a gold ring on Forever) lives on the backdrop.
        _G.MinimapBackdrop, field(Minimap, "Backdrop"),
    }
end

-- Any art drawn on Minimap itself (border atlases, the compass) goes too: wai's rim replaces it, and
-- the map should meet the ring with nothing between. The map, its pins and the player arrow aren't
-- regions, so they stay.
local function stripMap()
    for _, r in ipairs({ Minimap:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and not r.waiOwn then
            r:SetAlpha(0)
            if not r.waiStripped then
                r.waiStripped = true
                hooksecurefunc(r, "SetAlpha", function(self, a) if a ~= 0 then self:SetAlpha(0) end end)
            end
        end
    end
end
M.stripMap = stripMap

local function hideArt()
    for _, f in pairs(art()) do E.kill(f) end
    stripMap()
end

-- Mail, tracking and queue indicators, by retail and classic names.
local function indicators()
    local cluster = MinimapCluster
    local mail = field(cluster, "IndicatorFrame")
    return {
        mail = { frame = mail or _G.MiniMapMailFrame or _G.MinimapMailFrame, face = field(mail, "MailFrame") },
        tracking = { frame = field(cluster, "Tracking") or _G.MiniMapTrackingFrame or _G.MiniMapTracking },
        queue = { frame = _G.QueueStatusButton or _G.MiniMapLFGFrame or _G.LFGMinimapFrame, scale = _G.QueueStatusButton and 0.55 },
        battlefield = { frame = _G.MiniMapBattlefieldFrame },
    }
end
M.indicators = indicators

local function moveIndicators()
    for _, name in ipairs({ "MiniMapMailBorder", "MiniMapTrackingBorder", "MiniMapTrackingBackground", "MiniMapBattlefieldBorder", "MiniMapLFGFrameBorder" }) do
        local r = _G[name]
        if r then
            r:SetAlpha(0)
            r:Hide()
        end
    end
    for key, ind in pairs(indicators()) do
        local f = ind.frame
        if f then
            f:SetParent(holder)
            f:SetFrameStrata(holder:GetFrameStrata())
            f:SetFrameLevel(Minimap:GetFrameLevel() + 6)
            if ind.scale then f:SetScale(ind.scale) end
            M.badge(ind.face or f, 20)
            M.pin(f, function(self) M.around(self, M.ANGLES[key], 13) end)
        end
    end
end

-- Right-click: the tracking menu, through whichever API this client has.
function M.trackingMenu()
    if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return end -- Forever's gamepad menus crash
    local frame = indicators().tracking.frame
    local button = field(frame, "Button") or _G.MiniMapTrackingButton or frame
    if button and button.OpenMenu then return pcall(button.OpenMenu, button) end
    if _G.MiniMapTrackingDropDown and ToggleDropDownMenu then return pcall(ToggleDropDownMenu, 1, nil, _G.MiniMapTrackingDropDown, "cursor") end
    if button and button.Click then pcall(button.Click, button) end
end

-- Middle-click: the calendar, if this client ships one.
function M.calendar()
    if ToggleCalendar then return pcall(ToggleCalendar) end
    if GameTimeFrame and GameTimeFrame.Click then pcall(GameTimeFrame.Click, GameTimeFrame) end
end

local function zoom(self, delta)
    local z = self.GetZoom and self:GetZoom()
    if type(z) ~= "number" then return end
    z = z + (delta > 0 and 1 or -1)
    local levels = self.GetZoomLevels and self:GetZoomLevels() or 6
    if z >= 0 and z < levels then self:SetZoom(z) end
end

-- The zone and clock as a quiet line of text over the map's rim, never on the map itself: gold Friz
-- zone, a muted dot and the time in Geist.
local CHIP_H = 16

-- How far the zone line reaches above the minimap's frame: its footprint is the frame plus this, so
-- parts placed over the minimap (the damage meter) clear it.
function M.headroom()
    return math.floor(M.db.size * (1 / 0.875 - 1) / 2) + 6 + CHIP_H
end

local function buildChip()
    chip = CreateFrame("Frame", "WaiMinimapZone", overlay)
    chip:SetHeight(CHIP_H)
    chip.zone = E.text(chip, "display", 11, C.gold)
    chip.zone:SetPoint("LEFT", 0, 0)
    chip.dot = E.text(chip, "regular", 10, C.subtle)
    chip.dot:SetPoint("LEFT", chip.zone, "RIGHT", 5, 0)
    chip.dot:SetText("·")
    chip.time = E.text(chip, "medium", 10, C.muted)
    chip.time:SetPoint("LEFT", chip.dot, "RIGHT", 5, 0)
    M.chip = chip
end

-- Zone name (and its PvP colour) and the clock; sized to its text like the concept's pill.
function M.updateChip()
    local db = M.db
    local name = db.zone == "subzone" and GetMinimapZoneText and GetMinimapZoneText() or GetZoneText and GetZoneText() or ""
    if not usable(name) then name = "" end
    chip.zone:SetText(name)
    local color = C.gold
    if db.zoneColor == "pvp" and GetZonePVPInfo then
        local kind = GetZonePVPInfo()
        if usable(kind) and PVP[kind] then color = PVP[kind] end
    end
    chip.zone:SetTextColor(color[1], color[2], color[3])

    local clock = ""
    if db.clock == "local" then
        clock = date("%H:%M")
    elseif db.clock == "server" and GetGameTime then
        local h, m = GetGameTime()
        if usable(h) and usable(m) then clock = ("%02d:%02d"):format(h, m) end
    end
    chip.time:SetText(clock)
    chip.time:SetShown(clock ~= "")
    chip.dot:SetShown(clock ~= "" and name ~= "")

    -- Unbounded: the width set below would otherwise cap the next measurement.
    local function width(fs, method)
        local ok, w = pcall(fs[method] or fs.GetStringWidth, fs)
        if ok and type(w) == "number" and not (issecretvalue and issecretvalue(w)) then return w end
        return #tostring(fs:GetText() or "") * 6
    end
    local full = width(chip.zone, "GetUnboundedStringWidth")
    local zoneW = math.min(full, db.size + 20)
    chip.zone:SetWidth(zoneW + 4)
    local w = zoneW + (clock ~= "" and 10 + width(chip.dot) + width(chip.time) or 0)
    chip:SetWidth(math.floor(w + 0.5))
    chip:SetShown((name ~= "" or clock ~= "") and (db.chip ~= "hover" or M.hover == true))
end

local function playerXY()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
    local map = C_Map.GetBestMapForUnit("player")
    if not usable(map) then return end
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return end
    local x, y = pos:GetXY()
    if not (usable(x) and usable(y)) or (x == 0 and y == 0) then return end
    return x, y
end
M.playerXY = playerXY

function M.updateCoords()
    local mode = M.db.coords
    local x, y = playerXY()
    local show = x and (mode == "always" or (mode == "hover" and M.hover))
    coords:SetShown(show and true or false)
    if show then coords:SetText(("%.1f, %.1f"):format(x * 100, y * 100)) end
end

function M:BuildMinimap()
    holder = CreateFrame("Frame", "WaiMinimapHolder", UIParent)
    holder:SetFrameStrata("LOW")
    holder:SetSize(self.db.size, self.db.size)
    self.holder = holder
    -- The frame: a soft shadow under everything, a slate disc while map tiles load, and wai's rim
    -- (tools/hud_art.lua: a dark channel the map's edge sits in, a bevelled gold ring, diamond marks
    -- at the compass points) on top of the map's edge.
    local function disc(sub, color)
        local t = holder:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetTexture(MASK)
        t:SetPoint("CENTER")
        E.paint(t, color)
        return t
    end
    holder.shadow = { disc(-8, T.alpha(C.shadow, 0.18)), disc(-8, T.alpha(C.shadow, 0.28)) }
    holder.back = disc(-5, C.bg)

    Minimap:SetParent(holder)
    Minimap:SetFrameStrata("LOW")
    Minimap:SetFrameLevel(holder:GetFrameLevel() + 2)
    self.pin(Minimap, function(map)
        map:ClearAllPoints()
        map:SetPoint("CENTER", holder, "CENTER")
    end)
    if not pcall(Minimap.SetMaskTexture, Minimap, MASK) then pcall(Minimap.SetMaskTexture, Minimap, FALLBACK_MASK) end
    -- LibDBIcon and friends ask this to lay their buttons on a circle.
    _G.GetMinimapShape = function() return "ROUND" end

    moveIndicators()
    hideArt()
    if MinimapCluster then E.kill(MinimapCluster, true) end
    E.on("ADDON_LOADED", function(_, name)
        if name == "Blizzard_TimeManager" then E.kill(_G.TimeManagerClockButton) end
    end)

    if Minimap.EnableMouseWheel then Minimap:EnableMouseWheel(true) end
    Minimap:SetScript("OnMouseWheel", ns.core.guard(zoom))
    Minimap:HookScript("OnMouseUp", ns.core.guard(function(_, button)
        if button == "RightButton" then M.trackingMenu() elseif button == "MiddleButton" then M.calendar() end
    end))
    Minimap:HookScript("OnEnter", ns.core.guard(function() M.hover = true; M.updateCoords(); M.updateChip() end))
    Minimap:HookScript("OnLeave", ns.core.guard(function() M.hover = false; M.updateCoords(); M.updateChip() end))

    -- Text over the map has to live on a frame above Minimap, which draws over its parent.
    overlay = CreateFrame("Frame", nil, holder)
    overlay:SetAllPoints(Minimap)
    overlay:SetFrameLevel(Minimap:GetFrameLevel() + 6)
    -- An inner shadow at the map's edge, so it sits just under the rim instead of on top of it.
    overlay.shade = overlay:CreateTexture(nil, "BACKGROUND")
    overlay.shade:SetTexture(MEDIA .. "shade.tga")
    overlay.shade:SetAllPoints()
    overlay.shade:SetVertexColor(0, 0, 0, 1)
    holder.ring = overlay:CreateTexture(nil, "BORDER")
    holder.ring:SetTexture(MEDIA .. "rim.tga")
    holder.ring:SetPoint("CENTER", Minimap, "CENTER")
    E.paint(holder.ring, C.goldSoft)
    buildChip()
    coords = E.text(overlay, "regular", 10, C.text, { outline = true })
    coords:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, 14)
    M.coords = coords

    for _, ev in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
        E.on(ev, function() M.updateChip() end)
    end
    -- Clock once a second, coordinates five times a second; nothing else needs a clock.
    local clockAt, coordAt = 0, 0
    holder:SetScript("OnUpdate", ns.core.guard(function(_, elapsed)
        clockAt, coordAt = clockAt + elapsed, coordAt + elapsed
        if clockAt >= 1 then
            clockAt = 0
            M.updateChip()
        end
        if coordAt >= 0.2 then
            coordAt = 0
            M.updateCoords()
        end
    end))

    -- The bottom-right corner, with room for its rim, shadow and the zone line over it.
    E.mover(holder, "Minimap", "Minimap", { "BOTTOMRIGHT", "BOTTOMRIGHT", -40, 40 })
end

function M:UpdateMinimap()
    local db = self.db
    local s = db.size
    holder:SetSize(s, s)
    Minimap:SetSize(s, s)
    -- The rim's channel starts at 0.875 of its radius (tools/hud_art.lua): that's the map's edge.
    local rim = math.floor(s / 0.875 + 0.5)
    holder.shadow[1]:SetSize(rim + 16, rim + 16)
    holder.shadow[2]:SetSize(rim + 8, rim + 8)
    holder.ring:SetSize(rim, rim)
    holder.back:SetSize(s, s)
    -- The client redraws the map at a new size on the next zoom change.
    if holder.size ~= s and Minimap.GetZoom and Minimap.SetZoom then
        holder.size = s
        local z = Minimap:GetZoom()
        if type(z) == "number" then
            pcall(Minimap.SetZoom, Minimap, z > 0 and z - 1 or z + 1)
            pcall(Minimap.SetZoom, Minimap, z)
        end
    end

    -- Just over the map's rim.
    chip:ClearAllPoints()
    chip:SetPoint("BOTTOM", Minimap, "TOP", 0, M.headroom() - CHIP_H)
    M.updateChip()
    M.updateCoords()

    for key, ind in pairs(indicators()) do
        local f = ind.frame
        if f and f.waiPlace then
            f.waiPlace(f)
            if key == "tracking" then
                -- Hidden, not removed: the right-click menu anchors to it.
                f:SetAlpha(db.tracking and 1 or 0)
                local button = field(f, "Button") or f
                if button.EnableMouse then button:EnableMouse(db.tracking) end
            end
        end
    end

    -- wai's own minimap button (minimap.lua) stands down while this module runs: the chat opens
    -- by its key and settings with /wai.
    if ns.minimap and ns.minimap.refresh then
        local ok, err = pcall(ns.minimap.refresh)
        if not ok then ns.core.report("ui maps: wai button: " .. tostring(err)) end
    end
end

function M:Initialize()
    self:BuildMinimap()
    self:BuildButtons()
    self:Update()
end

function M:Update()
    self:UpdateMinimap()
    self:UpdateButtons()
end
