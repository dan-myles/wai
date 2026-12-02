-- The world map: its key, the view maths (cursor-anchored zoom, clamping, pan bounds), art tiles and
-- explored areas, going in and out of zones, every pin layer, wai's waypoint, secret and nil facing,
-- search, fading and settings. C_Map is a small Kalimdor: Azeroth > Kalimdor > Ashenvale, Darkshore.

local MAPS = {
  [946] = { name = "Cosmic", mapType = 0, parentMapID = 0 },
  [947] = { name = "Azeroth", mapType = 1, parentMapID = 946 },
  [1414] = { name = "Kalimdor", mapType = 2, parentMapID = 947 },
  [1440] = { name = "Ashenvale", mapType = 3, parentMapID = 1414 },
  [1439] = { name = "Darkshore", mapType = 3, parentMapID = 1414 },
}
-- Where each map sits on another: l, r, t, b.
local RECTS = {
  ["1440:1414"] = { 0.40, 0.55, 0.30, 0.45 },
  ["1439:1414"] = { 0.40, 0.50, 0.15, 0.30 },
  ["1414:947"] = { 0.00, 0.50, 0.00, 1.00 },
  ["1440:947"] = { 0.20, 0.275, 0.30, 0.45 },
}
local PLAYER = { x = 0.36, y = 0.49 } -- in Ashenvale

local function onto(child, parent, x, y)
  if child == parent then return x, y end
  local r = RECTS[child .. ":" .. parent]
  if r then return r[1] + x * (r[2] - r[1]), r[3] + y * (r[4] - r[3]) end
end

return {
  stubs = function(W)
    W.wm = { facing = 1.2, party = {} }
    W.overrides = {}
    W.bindings = W.bindings or {}
    W.bindings.M = "TOGGLEWORLDMAP"
    if not _G.GetBindingKey then
      _G.GetBindingKey = function(command)
        local keys = {}
        for key, cmd in pairs(W.bindings) do if cmd == command then keys[#keys + 1] = key end end
        table.sort(keys)
        return unpack(keys)
      end
    end
    _G.SetOverrideBindingClick = function(_, _, key, button)
      if W.inCombat then error("SetOverrideBindingClick in combat") end
      W.overrides[key] = button
    end
    _G.ClearOverrideBindings = function() W.overrides = {} end
    _G.GetCursorPosition = function() if W.cursor then return W.cursor[1], W.cursor[2] end return 0, 0 end
    _G.IsPlayerMoving = function() return W.wm.moving end
    _G.GetPlayerFacing = function() return W.wm.facing end
    _G.UnitFactionGroup = _G.UnitFactionGroup or function() return "Alliance", "Alliance" end
    _G.CreateVector2D = _G.CreateVector2D or function(x, y) return { x = x, y = y } end
    Enum.FlightPathFaction = { Neutral = 0, Horde = 1, Alliance = 2 }
    if not rawget(W.Obj, "SetRotation") then W.Obj.SetRotation = function(self, r) self.rotation = r end end
    if not rawget(W.Obj, "SetTexCoord") then W.Obj.SetTexCoord = function(self, ...) self.texCoord = { ... } end end

    local vec = function(x, y) return { x = x, y = y, GetXY = function(v) return v.x, v.y end } end
    C_Map.GetMapInfo = function(id)
      local m = MAPS[id]
      if m then return { mapID = id, name = m.name, mapType = m.mapType, parentMapID = m.parentMapID } end
      return { name = "Ashenvale", mapType = 3 } -- the shared stub's answer, for other suites
    end
    C_Map.GetBestMapForUnit = function() return 1440 end
    C_Map.GetMapArtLayers = function(id)
      local m = MAPS[id]
      if m and m.mapType >= 1 then return { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } end
    end
    C_Map.GetMapArtLayerTextures = function(id)
      local files = {}
      for i = 1, 12 do files[i] = id * 100 + i end
      return files
    end
    C_Map.GetMapRectOnMap = function(child, parent)
      local r = RECTS[child .. ":" .. parent]
      if r then return r[1], r[2], r[3], r[4] end
    end
    C_Map.GetMapInfoAtPosition = function(id, u, t)
      for key, r in pairs(RECTS) do
        local child, parent = key:match("^(%d+):(%d+)$")
        child, parent = tonumber(child), tonumber(parent)
        if parent == id and MAPS[child].parentMapID == id and u >= r[1] and u <= r[2] and t >= r[3] and t <= r[4] then
          return C_Map.GetMapInfo(child)
        end
      end
    end
    C_Map.GetMapHighlightInfoAtPosition = function(id, u, t)
      local child = C_Map.GetMapInfoAtPosition(id, u, t)
      if not child then return 0 end
      local r = RECTS[child.mapID .. ":" .. id]
      return 5555, nil, 0.9, 0.8, r[2] - r[1], r[4] - r[3], r[1], r[3]
    end
    C_Map.GetMapLevels = function(id) if id == 1440 then return 18, 30 end if id == 1439 then return 10, 20 end end
    C_Map.GetPlayerMapPosition = function(id, unit)
      local p = unit == "player" and PLAYER or W.wm.party[unit]
      if not p then return nil end
      if W.wm.secretPos then return vec(W.secret(p.x), W.secret(p.y)) end
      if type(p.x) == "table" then return vec(p.x, p.y) end
      local x, y = onto(1440, id, p.x, p.y)
      if x then return vec(x, y) end
    end
    _G.C_MapExplorationInfo = {
      GetExploredMapTextures = function(id)
        if id ~= 1440 then return {} end
        return { { textureWidth = 300, textureHeight = 200, offsetX = 100, offsetY = 50, isShownByMouseOver = false, fileDataIDs = { 7001, 7002 } },
          { textureWidth = 64, textureHeight = 64, offsetX = 0, offsetY = 0, isShownByMouseOver = true, fileDataIDs = { 7003 } } }
      end,
    }
    _G.C_TaxiMap = {
      GetAllTaxiNodes = function(id)
        if id ~= 1440 then return {} end
        return {
          { nodeID = 1, name = "Astranaar", position = vec(0.34, 0.48), faction = 2, atlasName = "TaxiNode_Alliance" },
          { nodeID = 2, name = "Splintertree Post", position = vec(0.73, 0.61), faction = 1, atlasName = "TaxiNode_Horde" },
          { nodeID = 3, name = "Talrendis Point", position = vec(0.12, 0.70), faction = 0 },
        }
      end,
    }
    _G.C_QuestLog = _G.C_QuestLog or {}
    C_QuestLog.GetQuestsOnMap = function(id)
      if id ~= 1440 then return {} end
      return { { questID = 1001, x = 0.5, y = 0.6 }, { questID = 1002, x = 0.2, y = 0.3 }, { questID = 1003, x = W.secret(0.1), y = 0.1 } }
    end
    C_QuestLog.IsComplete = function(id) return id == 1002 end
    C_QuestLog.GetTitleForQuestID = function(id) return ({ [1001] = "Bathran's Hair", [1002] = "The Ruins of Stardust" })[id] end
    C_QuestLog.GetQuestObjectives = function(id) if id == 1001 then return { { text = "Bathran's Hair: 0/5", finished = false } } end end
  end,

  run = function(t)
    local E, W, ns = t.E, t.W, t.ns
    local M = E.modules.worldmap
    local V = M.V
    local near = function(a, b, eps) return math.abs(a - b) < (eps or 1e-6) end
    local function settle() W.tick(0.05, 60) end
    local function cursor(x, y) W.cursor = { x, M.viewport:GetHeight() - y } end
    local function kinds(layer)
      local out = {}
      for _, p in ipairs(M.layerPins(layer)) do out[#out + 1] = p.f.kind end
      return out
    end

    -- wai's waypoint and chat pins, stood in for (waypoint.lua and links.lua aren't loaded here).
    local calls = {}
    ns.way = {
      get = function() return W.wm.way end,
      set = function(map, x, y, label)
        calls[#calls + 1] = { "set", map, x, y, label }
        W.wm.way = { map = map, x = x, y = y, title = label or MAPS[map].name, zone = MAPS[map].name }
        return true
      end,
      setByZone = function(zone, x, y, label) calls[#calls + 1] = { "setByZone", zone, x, y, label }; return true end,
      clear = function() W.wm.way = nil end,
      findMap = function(name) for id, m in pairs(MAPS) do if m.name:lower() == name:lower() then return id end end end,
      searchMaps = function(q)
        local out = {}
        for id, m in pairs(MAPS) do if m.name:lower():find(q, 1, true) then out[#out + 1] = { id = id, name = m.name, type = m.mapType } end end
        table.sort(out, function(a, b) return a.name < b.name end)
        return out
      end,
    }
    ns.links = { pins = { { zone = "Ashenvale", x = 50, y = 50, label = "Moonwell" } }, pinsVersion = 1 }

    t.ok(M.running, "world map running")
    t.ok(not M.frame:IsShown(), "closed at login")
    t.eq(M.frame:GetFrameStrata(), "HIGH", "above the HUD")
    t.ok(E.movers.WorldMap, "WorldMap mover")
    local special = false
    for _, name in ipairs(UISpecialFrames) do if name == "WaiWorldMap" then special = true end end
    t.ok(special, "Esc closes it")

    -- The map key: an override on the player's own key, given back when switched off, not in combat.
    -- Earlier suites rebind keys and replace the binding stubs; bind M again as the player would.
    W.bindings.M = "TOGGLEWORLDMAP"
    if not GetBindingKey("TOGGLEWORLDMAP") then
      _G.GetBindingKey = function(command)
        local keys = {}
        for key, cmd in pairs(W.bindings) do if cmd == command then keys[#keys + 1] = key end end
        return unpack(keys)
      end
    end
    W.fire("UPDATE_BINDINGS")
    t.eq(W.overrides.M, "WaiWorldMapToggle", "M opens wai's map")
    t.eq(W.bindings.M, "TOGGLEWORLDMAP", "the player's binding untouched")
    W.fire("UPDATE_BINDINGS")
    t.eq(W.overrides.M, "WaiWorldMapToggle", "still bound after a bindings update")
    W.combat(true)
    E.set("worldmap.mapKey", false)
    t.eq(W.overrides.M, "WaiWorldMapToggle", "waits for combat to end")
    W.combat(false)
    t.eq(W.overrides.M, nil, "the game's map again")
    E.set("worldmap.mapKey", true)
    t.eq(W.overrides.M, "WaiWorldMapToggle", "and back")

    -- View maths: a 900x600 viewport on 1002x668 art.
    local v = V.new(900, 600, 1002, 668, 6)
    local x, y = V.toScreen(v, 0.25, 0.75)
    local u, tt = V.toMap(v, x, y)
    t.ok(near(u, 0.25) and near(tt, 0.75), "screen and map round-trip")
    x, y = V.toScreen(v, 0.5, 0.5)
    t.ok(near(x, 450) and near(y, 300), "centre at the centre")
    local mu, mt = V.toMap(v, 200, 150)
    local z, cu, cv = V.zoomAt(v, 3, 200, 150)
    v.zoom, v.cu, v.cv = z, cu, cv
    u, tt = V.toMap(v, 200, 150)
    t.ok(z == 3 and near(u, mu) and near(tt, mt), "zoom keeps the point under the cursor")
    z = V.zoomAt(v, 40, 200, 150)
    t.eq(z, 6, "zoom stops at the most")
    z = V.zoomAt(v, 0.1, 200, 150)
    t.eq(z, 1, "and at the whole map")
    v.zoom, v.cu, v.cv = 1, 0.5, 0.5
    z, cu, cv = V.pan(v, 300, -200)
    t.ok(cu == 0.5 and cv == 0.5, "the whole map can't be dragged away")
    v.zoom = 4
    z, cu, cv = V.pan(v, 10000, 10000)
    t.ok(near(cu, 0.125) and near(cv, 0.125), "panning stops at the top-left edge: " .. cu .. "," .. cv)
    z, cu, cv = V.pan(v, -10000, -10000)
    t.ok(near(cu, 0.875) and near(cv, 0.875), "and at the bottom-right edge")
    v.cu, v.cv = 0.4, 0.6
    z, cu, cv = V.pan(v, 0, 0)
    t.ok(near(cu, 0.4) and near(cv, 0.6), "inside the bounds it stays put")
    z, cu, cv = V.frame(v, 0.40, 0.55, 0.30, 0.45)
    t.ok(near(cu, 0.475) and near(cv, 0.375) and near(z, 6), "framing a zone")
    local goal = { zoom = 2, cu = 0.3, cv = 0.3 }
    v.zoom, v.cu, v.cv = 1, 0.5, 0.5
    local steps = 0
    while not V.step(v, goal, 1 / 60) and steps < 600 do steps = steps + 1 end
    t.ok(steps < 120 and v.zoom == 2 and v.cu == 0.3, "eases to its goal in well under 2s: " .. steps)

    -- Opening: your zone, on you, at the opening zoom.
    WaiWorldMapToggle.scripts.OnClick(WaiWorldMapToggle)
    t.ok(M.frame:IsShown(), "the map key opens it")
    M.viewport.left, M.viewport.bottom = 0, 0
    t.eq(M.mapID, 1440, "your zone")
    t.eq(M.title:GetText(), "Ashenvale", "gold title")
    t.eq(#W.texts("^Level 18%-30$"), 1, "level range")
    local crumbs = {}
    for _, c in ipairs(M.crumbs) do if c:IsShown() then crumbs[#crumbs + 1] = c.label:GetText() end end
    t.eq(table.concat(crumbs, " > "), "Azeroth > Kalimdor > Ashenvale", "breadcrumb")
    t.eq(M.view.zoom, 1.5, "opening zoom")
    t.ok(near(M.view.cu, 0.36) and near(M.view.cv, 0.49), "centred on you")
    t.eq(M.view.w, 936, "viewport fills the window")
    t.eq(M.view.h, 624, "at the map's 3:2")
    settle()
    t.ok(near(M.frame:GetAlpha(), 1, 0.01), "faded in")
    t.eq(M.readout.text:GetText(), "1.5x", "zoom readout")

    -- Art: twelve 256 tiles, the last column and row cropped to the art; explored areas on top.
    local tiles = {}
    for _, r in ipairs(M.art.regions) do if r.shown then tiles[#tiles + 1] = r end end
    t.eq(#tiles, 12, "every tile")
    t.eq(tiles[1].texture, 144001, "first tile")
    t.eq(tiles[4].w, 234, "last column cut to the art's width")
    t.ok(near(tiles[4].texCoord[2], 234 / 256), "and its texture cropped to match")
    t.eq(tiles[12].h, 156, "last row cut to its height")
    local explored = {}
    for _, r in ipairs(M.explored.regions) do if r.shown then explored[#explored + 1] = r end end
    t.eq(#explored, 2, "explored overlay tiles (mouseover ones skipped)")
    t.eq(explored[2].w, 44, "its last tile is the remainder")
    t.ok(near(explored[2].texCoord[2], 44 / 64) and near(explored[2].texCoord[4], 200 / 256), "cropped to a power of two")
    t.eq(select(4, explored[2]:GetPoint(1)), 356, "placed after the first tile")

    -- The wheel zooms about the cursor, eased; the point under it stays put.
    cursor(200, 150)
    local before = { V.toMap(M.view, 200, 150) }
    M.wheel(1)
    t.ok(near(M.goal.zoom, 2.25), "one notch")
    W.tick(0.016, 3)
    t.ok(M.view.zoom > 1.5 and M.view.zoom < 2.25, "eased, not jumped")
    local mid = { V.toMap(M.view, 200, 150) }
    t.ok(near(mid[1], before[1], 1e-4) and near(mid[2], before[2], 1e-4), "anchored on the way")
    settle()
    local after = { V.toMap(M.view, 200, 150) }
    t.eq(M.view.zoom, 2.25, "arrived")
    t.ok(near(after[1], before[1], 1e-4) and near(after[2], before[2], 1e-4), "anchored at the end")
    for _ = 1, 10 do M.wheel(1) end
    settle()
    t.eq(M.view.zoom, 6, "zoom in stops at the most")
    t.ok(M.zoomIn.disabled, "+ greys out")
    M.zoomBy(1 / 1.5)
    settle()
    t.ok(near(M.view.zoom, 4), "the - button")

    -- Drag pans; a drag isn't a click.
    cursor(400, 300)
    M.mouseDown("LeftButton")
    local cu0 = M.view.cu
    cursor(300, 300)
    W.tick(0.016)
    t.ok(M.view.cu > cu0, "dragging left moves the map left")
    M.mouseUp("LeftButton")
    t.eq(M.mapID, 1440, "still here after a drag")

    -- Double-click zooms in; fit goes back out.
    M.fit()
    settle()
    cursor(468, 312)
    M.click("LeftButton")
    t.eq(M.goal.zoom, 1, "one click on a zone doesn't zoom")
    M.click("LeftButton")
    t.eq(M.goal.zoom, 2, "a double-click does")
    M.fit()
    settle()

    -- You: the arrow turns with you; nil or secret facing shows a dot.
    t.ok(M.player:IsShown() and M.player.arrow:IsShown(), "your arrow")
    t.eq(M.player.arrow.rotation, 1.2, "turned with you")
    W.wm.facing = nil
    W.tick(0.1, 2)
    t.ok(not M.player.arrow:IsShown() and M.player.dot:IsShown(), "no facing: a dot")
    W.wm.facing = W.secret(2)
    W.tick(0.1, 2)
    t.ok(not M.player.arrow:IsShown() and M.player.dot:IsShown(), "secret facing: a dot, no error")
    W.wm.facing = 0.5
    W.tick(0.1, 2)
    t.eq(M.player.arrow.rotation, 0.5, "arrow back")
    W.wm.secretPos = true
    W.tick(0.1, 2)
    t.ok(not M.player:IsShown(), "secret position: no arrow")
    W.wm.secretPos = nil
    W.tick(0.1, 2)
    t.ok(M.player:IsShown(), "and back")

    -- Coordinates.
    M.hoverAt(468, 312)
    M.updateCoords()
    t.ok(M.coords:GetText():find("You|r  36.0, 49.0", 1, true), "your coordinates: " .. M.coords:GetText())
    t.ok(M.coords:GetText():find("Cursor|r  50.0, 50.0", 1, true), "the cursor's")
    E.set("worldmap.layers.coords", false)
    t.ok(not M.coords:IsShown(), "coordinates off")
    E.set("worldmap.layers.coords", true)

    -- Quests, flights, party.
    t.eq(#M.layerPins("quests"), 2, "quest objectives (a secret position skipped)")
    local q = M.layerPins("quests")[2].f
    t.ok(q.complete and q.glyph:GetText() == "?", "turn-in marked")
    q.scripts.OnEnter(q)
    E.set("worldmap.layers.quests", false)
    t.eq(#M.layerPins("quests"), 0, "quests off")
    E.set("worldmap.layers.quests", true)
    t.eq(#M.layerPins("quests"), 2, "quests on")
    local flights = M.layerPins("flights")
    t.eq(#flights, 2, "your faction's flight masters and neutral ones")
    t.eq(flights[1].f.icon.atlas, "TaxiNode_Alliance", "the game's flight icon")
    t.eq(flights[2].f.data, "Talrendis Point", "neutral one named")
    E.set("worldmap.layers.flights", false)
    t.eq(#M.layerPins("flights"), 0, "flights off")
    E.set("worldmap.layers.flights", true)

    W.units.party1 = { name = "Thrall", class = "SHAMAN", level = 30 }
    W.units.party2 = { name = "Jaina", class = "MAGE", level = 30 }
    W.groupSize = 3
    W.wm.party.party1 = { x = 0.5, y = 0.5 }
    W.wm.party.party2 = { x = W.secret(0.4), y = W.secret(0.4) }
    W.tick(0.1, 2)
    local party = M.layerPins("party")
    t.eq(#party, 1, "party member on the map (a secret position skipped)")
    t.eq(party[1].f.data, "Thrall", "named for the tooltip")
    t.ok(near(party[1].f.fill.color[1], 0) and near(party[1].f.fill.color[3], 0.87), "class colour")
    E.set("worldmap.layers.party", false)
    W.tick(0.1, 2)
    t.eq(#M.layerPins("party"), 0, "party off")
    E.set("worldmap.layers.party", true)
    W.units.party1, W.units.party2, W.groupSize = nil, nil, nil

    -- wai's pins: the reply pin, then a waypoint from Ctrl-click, in gold, cleared by right-click.
    t.eq(table.concat(kinds("wai"), ","), "reply", "chat pin on the map")
    local reply = M.layerPins("wai")[1].f
    M.mouseDown("LeftButton")
    reply.scripts.OnMouseUp(reply, "LeftButton")
    t.eq(calls[1][1], "setByZone", "clicking a chat pin sets the waypoint")
    t.eq(calls[1][5], "Moonwell", "with its label")
    W.ctrl = true
    cursor(234, 156)
    M.mouseDown("LeftButton")
    M.mouseUp("LeftButton")
    W.ctrl = nil
    local set = calls[#calls]
    t.eq(set[2], 1440, "Ctrl-click sets the waypoint here")
    t.ok(near(set[3], 0.25) and near(set[4], 0.25), "at the cursor")
    t.eq(table.concat(kinds("wai"), ","), "reply,waypoint", "gold pin for the waypoint")
    local wp = M.layerPins("wai")[2].f
    t.eq(wp.anchor, "BOTTOM", "the pin's tip on the spot")
    t.eq(select(4, wp:GetPoint(1)), 234, "placed at the spot")
    t.ok(wp.head.color[1] > 0.7 and wp.head.color[3] < 0.4, "gold")
    W.wm.way = nil
    W.tick(0.1, 2)
    t.eq(table.concat(kinds("wai"), ","), "reply", "a cleared waypoint leaves the map")
    ns.way.set(1440, 0.6, 0.6)
    W.tick(0.1, 2)
    wp = M.layerPins("wai")[2].f
    wp.scripts.OnMouseUp(wp, "RightButton")
    t.eq(W.wm.way, nil, "right-click on the pin clears it")
    t.eq(M.mapID, 1440, "without going up")

    -- Out to the continent: the wheel past the whole map, starting framed on the zone.
    M.fit()
    settle()
    W.tick(0.5)
    cursor(468, 312)
    M.wheel(-1)
    t.eq(M.mapID, 1414, "zoomed out to Kalimdor")
    t.ok(M.view.zoom > 1, "starts on Ashenvale")
    W.tick(0.016, 20)
    M.wheel(-1)
    t.eq(M.mapID, 1414, "not straight on up in one spin")
    settle()
    t.eq(M.view.zoom, 1, "then shows the continent")

    -- On the continent: the zone under the cursor lights up and opens on click.
    local ax, ay = V.toScreen(M.view, 0.47, 0.37)
    M.hoverAt(ax, ay)
    t.ok(M.hoverChip:IsShown() and M.hoverChip.name:GetText() == "Ashenvale", "hovered zone named")
    t.eq(M.hoverChip.levels:GetText(), "18-30", "with its levels")
    t.ok(M.highlight:IsShown() and M.highlight.texture == 5555, "and lit")
    M.hoverAt(nil)
    t.ok(not M.hoverChip:IsShown() and not M.highlight:IsShown(), "gone when the cursor leaves")
    t.eq(table.concat(kinds("wai"), ","), "reply", "chat pin shown on the continent too")
    t.ok(M.player:IsShown(), "and you")
    W.ctrl = true
    cursor(ax, ay)
    M.mouseDown("LeftButton")
    M.mouseUp("LeftButton")
    W.ctrl = nil
    set = calls[#calls]
    t.ok(set[2] == 1440 and near(set[3], (0.47 - 0.40) / 0.15, 1e-3), "Ctrl-click on a continent sets it in the zone below")
    M.mouseDown("LeftButton")
    M.mouseUp("LeftButton")
    t.ok(M.pending and M.pending.id == 1440, "a click dives into the zone")
    settle()
    t.eq(M.mapID, 1440, "and opens it")

    -- Right-click goes up; the breadcrumb jumps.
    M.click("RightButton")
    t.eq(M.mapID, 1414, "right-click goes up")
    M.crumbs[1].scripts.OnClick(M.crumbs[1])
    t.eq(M.mapID, 947, "breadcrumb to Azeroth")
    M.click("RightButton")
    t.eq(M.mapID, 947, "nothing above the world")

    -- Search.
    M.search.edit:SetText("Dark")
    t.ok(M.results:IsShown() and M.results.rows[1].name:GetText() == "Darkshore", "finds a zone")
    t.eq(M.results.rows[1].kind:GetText(), "Zone", "with its kind")
    M.search.edit.scripts.OnEnterPressed(M.search.edit)
    t.eq(M.mapID, 1439, "Enter opens it")
    t.ok(not M.results:IsShown(), "results close")

    -- The agent and chat links open it on a spot.
    t.ok(ns.worldmap.openZone("Ashenvale", 40, 50), "open a zone")
    t.ok(M.mapID == 1440 and M.goal.zoom == 4, "zoomed in")
    t.ok(near(M.goal.cu, 0.4) and near(M.goal.cv, 0.5), "on the spot")
    local ok, err = ns.worldmap.openZone("Nowhere")
    t.ok(not ok and err:find("Nowhere"), "unknown zone refused")

    -- Fades while you run, unless switched off.
    W.wm.moving = true
    settle()
    t.ok(near(M.frame:GetAlpha(), 0.35, 0.01), "faded while moving")
    E.set("worldmap.fade", false)
    settle()
    t.ok(near(M.frame:GetAlpha(), 1, 0.01), "not when off")
    E.set("worldmap.fade", true)
    W.wm.moving = W.secret(true)
    settle()
    t.ok(near(M.frame:GetAlpha(), 1, 0.01), "a secret answer counts as standing still")
    W.wm.moving = nil

    -- Settings.
    E.set("worldmap.width", 1200)
    t.eq(M.viewport:GetWidth(), 1176, "wider")
    t.eq(M.viewport:GetHeight(), 784, "and taller to keep 3:2")
    t.eq(M.view.w, 1176, "the view follows")
    E.set("worldmap.scale", 1.2)
    t.eq(M.frame:GetScale(), 1.2, "scale")
    t.ok(not E.set("worldmap.width", 5000), "size limits")
    E.set("worldmap.layers.wai", false)
    t.eq(#M.layerPins("wai"), 0, "wai's pins off")
    t.ok(not M.layersPanel:IsShown(), "layers panel starts closed")
    E.set("worldmap.layers.wai", true)
    for k, val in pairs(E.defaults.worldmap) do E.set("worldmap." .. k, E.copy(val)) end

    -- The layers panel's switches are the options.
    M.layersPanel:Show()
    local row = M.layersPanel.rows[2]
    row.scripts.OnClick(row)
    t.eq(E.get("worldmap.layers.quests"), false, "a switch in the panel")
    row.scripts.OnClick(row)
    t.eq(E.get("worldmap.layers.quests"), true, "and back")

    -- Closing and reopening; nothing ever took the keyboard.
    t.eq(#W.keyEaters(), 0, "no keyboard taken while open")
    WaiWorldMapToggle.scripts.OnClick(WaiWorldMapToggle)
    t.ok(not M.frame:IsShown(), "the key closes it")
    t.ok(not M.layersPanel:IsShown(), "and its panels")
    ns.way, ns.links = nil, nil
  end,
}
