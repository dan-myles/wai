-- The round minimap, its chip, the seats on its rim and the addon menu.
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
    AddonCompartmentFrame.registeredAddons = { { text = "Compartment Addon", icon = "icon:compartment", func = function(name, button) W.maps.compartment = { name, button } end } }
    -- The queue eye and the queue APIs: queued for Scarlet Monastery 75 s ago, about 7 min to go.
    local q = CreateFrame("Button", "QueueStatusButton", UIParent)
    q:Hide()
    q.Click = function(_, button) W.maps.queueClick = button end
    _G.NUM_LE_LFG_CATEGORYS = 1
    _G.GetLFGMode = function() return W.maps.lfg end
    _G.GetLFGQueueStats = function()
      return true, false, 1, 0, 2, 0, 0, 0, nil, nil, "Scarlet Monastery", 300, 0, 0, 0, 420, W.now - 75
    end
    _G.GetLFGRoles = function() return false, false, false, true end
    _G.PVEFrame_ToggleFrame = function() W.maps.finder = true end
    _G.GetInstanceInfo = function()
      if W.maps.instance then return "Scarlet Monastery", "party", 1, "Normal", 5 end
      return "Kalimdor", "none", 0, "", 0
    end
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
    t.eq(Minimap:GetWidth(), 180, "default size")

    -- Blizzard art gone
    t.eq(MinimapCluster:GetParent(), E.hidden, "cluster hidden")
    t.eq(MinimapCompassTexture:GetParent(), E.hidden, "compass ring hidden")
    t.eq(Minimap.ZoomIn:GetParent(), E.hidden, "zoom in hidden")
    t.eq(Minimap.ZoomOut:GetParent(), E.hidden, "zoom out hidden")
    t.eq(GameTimeFrame:GetParent(), E.hidden, "calendar hidden")
    t.ok(not MinimapCluster.ZoneTextButton:IsVisible(), "zone text hidden")
    t.ok(not MinimapCluster.BorderTop:IsVisible(), "border hidden")

    -- Indicators: each of Blizzard's invisible under a medallion on the rim, the seat showing with it.
    local function onRim(seat)
      local _, rel, _, x, y = seat:GetPoint(1)
      local r = math.sqrt(x * x + y * y)
      return rel == Minimap and r > M.db.size / 2 + 2 and r < M.db.size / 2 + 10
    end
    local mail = MinimapCluster.IndicatorFrame
    t.eq(mail:GetParent(), M.holder, "mail indicator out of the cluster")
    t.eq(mail:GetAlpha(), 0, "Blizzard's mail art hidden")
    mail:SetAlpha(1)
    t.eq(mail:GetAlpha(), 0, "and stays hidden")
    mail.MailFrame:Show()
    t.ok(M.seats.mail:IsShown(), "mail seat with new mail")
    t.ok(onRim(M.seats.mail), "mail seat on the rim")
    mail.MailFrame:Hide()
    t.ok(not M.seats.mail:IsShown(), "and gone without")
    t.eq(MinimapCluster.Tracking:GetAlpha(), 0, "Blizzard's tracking button hidden")
    t.ok(not M.seats.tracking:IsShown(), "tracking seat off by default")
    E.set("maps.tracking", true)
    t.ok(M.seats.tracking:IsShown() and onRim(M.seats.tracking), "tracking seat on the rim")
    W.maps.menu = nil
    M.seats.tracking.scripts.OnClick(M.seats.tracking, "LeftButton")
    t.ok(W.maps.menu, "tracking seat opens the menu")
    E.set("maps.tracking", false)

    -- The queue: an eye on the rim that breathes while queued, a tooltip of the queue, the finder on
    -- click and Blizzard's queue menu on right-click.
    local queue = M.seats.queue
    t.ok(not queue:IsShown(), "no eye out of the queue")
    W.maps.lfg = "queued"
    QueueStatusButton:Show()
    t.ok(queue:IsShown() and onRim(queue), "eye on the rim while queued")
    t.eq(QueueStatusButton:GetAlpha(), 0, "Blizzard's eye hidden")
    t.eq(select(2, QueueStatusButton:GetPoint(1)), queue, "Blizzard's eye under the seat for its menus")
    queue.scripts.OnUpdate(queue, 1.2)
    t.ok(queue.glow:GetAlpha() > 0, "breathes while queued")
    local q = M.queues()[1]
    t.eq(q.title, "Dungeon Finder", "queue title")
    t.eq(q.lines[1], "Scarlet Monastery", "queue instance")
    t.eq(q.lines[2], "Waiting 1:15 · about 7:00", "wait time")
    t.eq(q.lines[3], "Still needed: 1 tank, 2 damage", "roles still needed")
    t.eq(q.lines[4], "Queued as Damage", "the player's role")
    queue.scripts.OnEnter(queue)
    queue.scripts.OnLeave(queue)
    queue.scripts.OnClick(queue, "LeftButton")
    t.ok(W.maps.finder, "click opens the group finder")
    queue.scripts.OnClick(queue, "RightButton")
    t.eq(W.maps.queueClick, "RightButton", "right-click is Blizzard's queue menu")
    W.maps.lfg = "lfgparty"
    queue.checked = -10
    queue.scripts.OnUpdate(queue, 0.1)
    t.eq(queue.glow:GetAlpha(), 0, "still once in the group")
    W.maps.lfg = nil
    QueueStatusButton:Hide()
    t.ok(not queue:IsShown(), "eye gone with the queue")

    -- The instance's size on the rim, inside a dungeon.
    W.maps.instance = true
    W.fire("PLAYER_ENTERING_WORLD", false, false)
    t.ok(M.seats.difficulty:IsShown() and onRim(M.seats.difficulty), "instance seat in a dungeon")
    t.eq(M.seats.difficulty.label:GetText(), "5", "its size")
    W.maps.instance = nil
    W.fire("PLAYER_ENTERING_WORLD", false, false)
    t.ok(not M.seats.difficulty:IsShown(), "gone outside")

    -- Zone and clock: a line over the ring, never on the map.
    t.eq(M.chip:GetPoint(1), "BOTTOM", "over the ring")
    t.eq(select(3, M.chip:GetPoint(1)), "TOP", "above the map's top")
    t.ok(select(5, M.chip:GetPoint(1)) >= 6, "clear of the rim")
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

    -- The addon menu: compartment entries and LibDBIcon buttons as rows, from a seat on the rim.
    local test = _G.LibDBIcon10_Test
    t.eq(test:GetParent():GetParent(), M.flyout, "LibDBIcon button gathered into a row")
    t.eq(test:GetWidth(), 16, "row icon size")
    t.ok(not test.border:IsShown(), "round border hidden")
    t.eq(test.icon:GetPoint(1), "TOPLEFT", "icon fills the square")
    t.eq(_G.GatherMatePin3:GetParent(), Minimap, "map pins left alone")
    t.eq(AddonCompartmentFrame:GetParent(), E.hidden, "Blizzard's compartment button hidden")
    t.ok(M.toggle:IsShown() and onRim(M.toggle), "addons seat on the rim")
    t.ok(not M.flyout:IsShown(), "menu starts closed")
    M.toggle.scripts.OnClick(M.toggle)
    t.ok(M.flyout:IsShown(), "click opens the menu")
    t.eq(#W.texts("^Compartment Addon$"), 1, "compartment entry listed")
    t.eq(#W.texts("^Test$"), 1, "LibDBIcon button listed by name")
    test:SetPoint("CENTER", Minimap, "CENTER", 80, 0) -- LibDBIcon re-placing it
    t.eq(test:GetParent():GetParent(), M.flyout, "stays in its row")
    for _, r in ipairs({ M.flyout:GetChildren() }) do
      if r.info then r.scripts.OnClick(r, "LeftButton") end
    end
    t.eq(W.maps.compartment and W.maps.compartment[1], "Compartment Addon", "compartment entry runs its addon's function")
    t.ok(not M.flyout:IsShown(), "menu closes after a pick")
    local late = CreateFrame("Button", "LibDBIcon10_Late", Minimap)
    -- The login re-scans are timers; earlier suites may already have ticked past them, so run the
    -- scan they'd run.
    W.tick(1, 6)
    M.collect()
    t.eq(late:GetParent():GetParent(), M.flyout, "late buttons gathered")
    E.set("maps.buttons", "orbit")
    t.eq(test:GetParent(), Minimap, "orbit hands it back to the map")
    t.eq(test:GetWidth(), 31, "original size back")
    t.ok(test.border:IsShown(), "border back")
    t.eq(test.icon:GetPoint(1), "CENTER", "icon placement back")
    t.eq(test.icon:GetWidth(), 18, "icon size back")
    t.ok(M.toggle:IsShown(), "addons seat stays for the compartment")
    t.eq(M.entries, 1, "only the compartment listed in orbit mode")
    E.set("maps.buttons", "flyout")
    t.eq(test:GetParent():GetParent(), M.flyout, "back in the menu")

    -- wai's own minimap button stands down on the wai UI's map (the chat has its key, settings /wai).
    local saved = ns.minimap
    assert(loadfile(t.dir .. "/minimap.lua"))("wai", ns)
    ns.settings.set("minimap", true)
    E.set("maps.size", 160)
    t.ok(not (_G.WaiMinimapButton and _G.WaiMinimapButton:IsShown()), "no wai button on the HUD's map")
    t.eq(Minimap:GetWidth(), 160, "size option")
    t.eq(M.holder:GetWidth(), 160, "holder follows")
    E.set("maps.size", 180)
    ns.minimap = saved
    t.ok(not E.defaults.maps.waiTop, "no 'wai on top' option")

    -- Movers
    t.ok(E.movers.Minimap, "Minimap mover")
    t.eq(E.movers.Minimap:GetPoint(1), "BOTTOMRIGHT", "minimap in the bottom-right corner")
    t.eq(select(4, E.movers.Minimap:GetPoint(1)), -40, "with room round it")
    t.ok(not E.movers.Compass, "no compass")
  end,
}
