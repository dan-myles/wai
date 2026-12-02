-- The round minimap, its chip and indicators, and the addon-button flyout.
return {
  stubs = function(W)
    W.maps = {}
    -- The client's frame round the map: a backdrop frame and art on Minimap itself.
    _G.MinimapBackdrop = W.new("Frame", Minimap, "MinimapBackdrop")
    Minimap.waiBorder = Minimap:CreateTexture(nil, "OVERLAY")
    Minimap.waiBorder:SetTexture("Interface\\Minimap\\MinimapBorder")
    function Minimap:SetMaskTexture(t) W.maps.mask = t end
    Minimap.zoom = 2
    function Minimap:GetZoom() return self.zoom end
    function Minimap:SetZoom(z) self.zoom = z end
    function Minimap:GetZoomLevels() return 6 end
    Minimap.ZoomIn = CreateFrame("Button", nil, Minimap)
    Minimap.ZoomOut = CreateFrame("Button", nil, Minimap)

    CreateFrame("Frame", "MinimapCompassTexture", MinimapCluster)
    MinimapCluster.BorderTop = CreateFrame("Frame", nil, MinimapCluster)
    MinimapCluster.ZoneTextButton = CreateFrame("Button", nil, MinimapCluster)
    MinimapCluster.Tracking = CreateFrame("Frame", nil, MinimapCluster)
    MinimapCluster.Tracking.Button = CreateFrame("Button", nil, MinimapCluster.Tracking)
    MinimapCluster.Tracking.Button.OpenMenu = function() W.maps.menu = true end
    MinimapCluster.IndicatorFrame = CreateFrame("Frame", nil, MinimapCluster)
    MinimapCluster.IndicatorFrame.MailFrame = CreateFrame("Frame", nil, MinimapCluster.IndicatorFrame)
    CreateFrame("Button", "GameTimeFrame", MinimapCluster)
    CreateFrame("Button", "AddonCompartmentFrame", MinimapCluster)
    _G.ToggleCalendar = function() W.maps.calendar = true end
    _G.GetZonePVPInfo = function() return W.maps.pvp end

    -- An addon's LibDBIcon button, and a map pin that must stay on the map.
    local b = CreateFrame("Button", "LibDBIcon10_Test", Minimap)
    b:SetSize(31, 31)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("CENTER")
    b.border = b:CreateTexture(nil, "OVERLAY")
    CreateFrame("Button", "GatherMatePin3", Minimap)

    -- Map position -> world yards: world X points north, Y west (like the client).
    C_Map.GetWorldPosFromMapPos = function(_, v) return 1, { x = (1 - v.y) * 1000, y = (1 - v.x) * 1000 } end
    _G.CreateVector2D = _G.CreateVector2D or function(x, y) return { x = x, y = y } end
  end,

  run = function(t)
    local E, W, ns = t.E, t.W, t.ns
    local M = E.modules.maps
    local near = function(a, b) return math.abs(a - b) < 0.01 end
    -- Back to the defaults through E.set, so only this module re-applies (resetProfile refreshes all).
    local function reset()
      for k, v in pairs(E.defaults.maps) do E.set("maps." .. k, E.copy(v)) end
    end
    t.ok(M.running, "maps module running")

    -- Round, reparented, masked
    t.eq(Minimap:GetParent(), M.holder, "minimap lifted into the holder")
    t.eq(GetMinimapShape(), "ROUND", "GetMinimapShape")
    t.ok(W.maps.mask and W.maps.mask:find("hud\\maps\\media\\mask.tga", 1, true), "round mask set: " .. tostring(W.maps.mask))
    t.eq(select(2, Minimap:GetPoint(1)), M.holder, "anchored to the holder")
    Minimap:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 5, 5)
    t.eq(Minimap:GetNumPoints(), 1, "a foreign SetPoint is undone")
    t.eq(select(2, Minimap:GetPoint(1)), M.holder, "still on the holder")
    t.eq(Minimap:GetWidth(), 140, "default size")

    -- Blizzard art gone
    t.eq(MinimapCluster:GetParent(), E.hidden, "cluster hidden")
    t.eq(MinimapCompassTexture:GetParent(), E.hidden, "compass ring hidden")
    t.eq(Minimap.ZoomIn:GetParent(), E.hidden, "zoom in hidden")
    t.eq(Minimap.ZoomOut:GetParent(), E.hidden, "zoom out hidden")
    t.eq(GameTimeFrame:GetParent(), E.hidden, "calendar hidden")
    t.ok(not MinimapCluster.ZoneTextButton:IsVisible(), "zone text hidden")
    t.ok(not MinimapCluster.BorderTop:IsVisible(), "border hidden")

    -- Indicators moved out of the cluster, onto the holder
    t.eq(MinimapCluster.IndicatorFrame:GetParent(), M.holder, "mail indicator on the map")
    t.ok(MinimapCluster.IndicatorFrame.MailFrame.waiBadge, "mail badge styled")
    t.eq(MinimapCluster.Tracking:GetParent(), M.holder, "tracking on the map")
    t.eq(MinimapCluster.Tracking:GetAlpha(), 0, "tracking button off by default")
    E.set("maps.tracking", true)
    t.eq(MinimapCluster.Tracking:GetAlpha(), 1, "tracking button on")
    E.set("maps.tracking", false)

    -- Zone and clock: a line over the ring, never on the map.
    t.eq(M.chip:GetPoint(1), "BOTTOM", "over the ring")
    t.eq(select(3, M.chip:GetPoint(1)), "TOP", "above the map's top")
    t.ok(select(5, M.chip:GetPoint(1)) >= 20, "clear of the ring")
    t.ok(M.chip:IsShown(), "shown by default")
    E.set("maps.chip", "hover")
    t.ok(not M.chip:IsShown(), "on mouseover: hidden at rest")
    Minimap.scripts.OnEnter(Minimap)
    t.ok(M.chip:IsShown(), "chip on mouseover")
    Minimap.scripts.OnLeave(Minimap)
    t.ok(not M.chip:IsShown(), "and gone after")
    E.set("maps.chip", "always")
    -- The client's own art on the map (its gold frame) is gone; the map meets the ring.
    t.eq(MinimapBackdrop:GetParent(), E.hidden, "backdrop and its frame killed")
    t.eq(Minimap.waiBorder:GetAlpha(), 0, "art on the map itself hidden")
    Minimap.waiBorder:SetAlpha(1)
    t.eq(Minimap.waiBorder:GetAlpha(), 0, "and stays hidden")
    t.eq(#W.texts("^Ashenvale$"), 1, "zone in the chip")
    t.ok(M.chip.time:GetText():match("^%d%d:%d%d$"), "local time in the chip")
    t.ok(M.chip:GetWidth() > 40, "chip sized to its text")
    E.set("maps.zone", "subzone")
    t.eq(#W.texts("^Astranaar$"), 1, "subzone option")
    E.set("maps.clock", "server")
    t.eq(M.chip.time:GetText(), "21:47", "server time")
    E.set("maps.clock", "none")
    t.ok(not M.chip.time:IsShown(), "clock off")
    W.maps.pvp = "hostile"
    E.set("maps.zoneColor", "pvp")
    local r, g = M.chip.zone:GetTextColor()
    t.ok(near(r, 1) and g < 0.2, "hostile zone in red")
    reset()
    r, g = M.chip.zone:GetTextColor()
    t.ok(near(r, 1) and g > 0.7, "gold again after reset")

    -- Coordinates
    t.ok(not M.coords:IsShown(), "coords wait for mouseover")
    Minimap.scripts.OnEnter(Minimap)
    t.eq(M.coords:GetText(), "36.0, 49.0", "coords on hover")
    Minimap.scripts.OnLeave(Minimap)
    t.ok(not M.coords:IsShown(), "coords hide on leave")
    E.set("maps.coords", "always")
    t.ok(M.coords:IsShown(), "coords always")
    E.set("maps.coords", "hover")

    -- Clicks and the wheel
    Minimap.scripts.OnMouseUp(Minimap, "RightButton")
    t.ok(W.maps.menu, "right-click opens tracking")
    Minimap.scripts.OnMouseUp(Minimap, "MiddleButton")
    t.ok(W.maps.calendar, "middle-click opens the calendar")
    local z = Minimap.zoom
    Minimap.scripts.OnMouseWheel(Minimap, 1)
    t.eq(Minimap.zoom, z + 1, "wheel zooms in")
    Minimap.scripts.OnMouseWheel(Minimap, -1)
    t.eq(Minimap.zoom, z, "wheel zooms out")

    -- Addon buttons
    local test = _G.LibDBIcon10_Test
    t.eq(test:GetParent(), M.flyout, "LibDBIcon button gathered")
    t.eq(test:GetWidth(), 24, "flyout size")
    t.ok(not test.border:IsShown(), "round border hidden")
    t.eq(test.icon:GetPoint(1), "TOPLEFT", "icon fills the square")
    t.eq(_G.GatherMatePin3:GetParent(), Minimap, "map pins left alone")
    t.eq(AddonCompartmentFrame:GetParent(), M.flyout, "compartment in the flyout")
    t.ok(M.toggle:IsShown(), "flyout button shown")
    t.ok(not M.flyout:IsShown(), "flyout starts closed")
    M.toggle.scripts.OnClick(M.toggle)
    t.ok(M.flyout:IsShown(), "click opens the flyout")
    test:SetPoint("CENTER", Minimap, "CENTER", 80, 0) -- LibDBIcon re-placing it
    t.eq(select(2, test:GetPoint(1)), M.flyout, "stays in the flyout")
    local late = CreateFrame("Button", "LibDBIcon10_Late", Minimap)
    -- The login re-scans are timers; earlier suites may already have ticked past them, so run the
    -- scan they'd run.
    W.tick(1, 6)
    M.collect()
    t.eq(late:GetParent(), M.flyout, "late buttons gathered")
    E.set("maps.buttons", "orbit")
    t.eq(test:GetParent(), Minimap, "orbit hands it back to the map")
    t.eq(test:GetWidth(), 31, "original size back")
    t.ok(test.border:IsShown(), "border back")
    t.eq(test.icon:GetPoint(1), "CENTER", "icon placement back")
    t.eq(test.icon:GetWidth(), 18, "icon size back")
    t.ok(not M.toggle:IsShown() and not M.flyout:IsShown(), "no flyout in orbit mode")
    t.eq(AddonCompartmentFrame:GetParent(), M.holder, "compartment on the ring")
    E.set("maps.buttons", "flyout")
    t.eq(test:GetParent(), M.flyout, "back in the flyout")

    -- wai's own minimap button stands down on the wai UI's map (the chat has its key, settings /wai).
    local saved = ns.minimap
    assert(loadfile(t.dir .. "/minimap.lua"))("wai", ns)
    ns.settings.set("minimap", true)
    E.set("maps.size", 160)
    t.ok(not (_G.WaiMinimapButton and _G.WaiMinimapButton:IsShown()), "no wai button on the HUD's map")
    t.eq(Minimap:GetWidth(), 160, "size option")
    t.eq(M.holder:GetWidth(), 160, "holder follows")
    E.set("maps.size", 140)
    ns.minimap = saved
    t.ok(not E.defaults.maps.waiTop, "no 'wai on top' option")

    -- Movers
    t.ok(E.movers.Minimap, "Minimap mover")
    t.eq(E.movers.Minimap:GetPoint(1), "BOTTOM", "minimap at the bottom")
    t.eq(select(5, E.movers.Minimap:GetPoint(1)), E.cluster.centre - E.cluster.map / 2, "minimap centred in the cluster's ring")
    t.ok(not E.movers.Compass, "no compass")
  end,
}
