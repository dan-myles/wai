-- The world map: its keys, the view maths (cursor-anchored zoom, clamping, pan bounds), the stitched
-- world (zones in place, explored and unexplored pieces, culling, cities, labels), every pin layer,
-- wai's waypoint, secret and nil facing, the floating quest log, search, the continent switch, fading
-- and settings. C_Map is a small Kalimdor: Azeroth > Kalimdor > Ashenvale, Darkshore, Darnassus (a
-- city), and an instance that isn't on the world.

local MAPS = {
  [946] = { name = "Cosmic", mapType = 0, parentMapID = 0 },
  [947] = { name = "Azeroth", mapType = 1, parentMapID = 946 },
  [1414] = { name = "Kalimdor", mapType = 2, parentMapID = 947 },
  [1440] = { name = "Ashenvale", mapType = 3, parentMapID = 1414 },
  [1439] = { name = "Darkshore", mapType = 3, parentMapID = 1414 },
  [1457] = { name = "Darnassus", mapType = 3, parentMapID = 1414 },
  [9999] = { name = "Ragefire Chasm", mapType = 4, parentMapID = 1440 },
}
-- Where each map sits on another: l, r, t, b.
local RECTS = {
  ["1440:1414"] = { 0.40, 0.55, 0.30, 0.45 },
  ["1439:1414"] = { 0.40, 0.50, 0.15, 0.30 },
  ["1457:1414"] = { 0.30, 0.34, 0.10, 0.14 },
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
    C_Map.GetBestMapForUnit = function() return W.wm.map or 1440 end
    C_Map.GetMapChildrenInfo = function(id, mapType)
      local out = {}
      for child, m in pairs(MAPS) do
        if m.parentMapID == id and (not mapType or m.mapType == mapType) then out[#out + 1] = C_Map.GetMapInfo(child) end
      end
      table.sort(out, function(a, b) return a.mapID < b.mapID end)
      return out
    end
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
        if parent == id and MAPS[child].parentMapID == id and child ~= 1457 and u >= r[1] and u <= r[2] and t >= r[3] and t <= r[4] then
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
    -- Kalimdor's corners in world yards (x north, y west), as the game's tables have them.
    C_Map.GetWorldPosFromMapPos = function(id, pos)
      if id ~= 1414 then return nil end
      return 1, vec(12799.9 - pos.x * 0 - pos.y * (12799.9 + 11733.3), 17066.6 - pos.x * (17066.6 + 19733.2))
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
        local list = { { textureWidth = 300, textureHeight = 200, offsetX = 100, offsetY = 50, isShownByMouseOver = false, fileDataIDs = { 7001, 7002 } },
          { textureWidth = 64, textureHeight = 64, offsetX = 0, offsetY = 0, isShownByMouseOver = true, fileDataIDs = { 7003 } } }
        if W.wm.explored then list[#list + 1] = { textureWidth = 256, textureHeight = 256, offsetX = 272, offsetY = 251, isShownByMouseOver = false, fileDataIDs = { 8073181 } } end
        return list
      end,
    }
    _G.C_TaxiMap = {
      GetAllTaxiNodes = function(id)
        if id ~= 1414 then return {} end
        return {
          { nodeID = 1, name = "Astranaar", position = vec(0.45, 0.37), faction = 2, atlasName = "TaxiNode_Alliance" },
          { nodeID = 2, name = "Splintertree Post", position = vec(0.51, 0.39), faction = 1, atlasName = "TaxiNode_Horde" },
          { nodeID = 3, name = "Talrendis Point", position = vec(0.42, 0.40), faction = 0 },
          { nodeID = 3, name = "Talrendis Point", position = vec(0.42, 0.40), faction = 0 },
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
    W.bindings.L = "TOGGLEQUESTLOG"
    W.fire("UPDATE_BINDINGS")
    t.eq(W.overrides.M, "WaiWorldMapToggle", "M opens wai's map")
    t.eq(W.overrides.L, "WaiQuestLogToggle", "L opens its quest log")
    t.eq(W.bindings.M, "TOGGLEWORLDMAP", "the player's binding untouched")
    W.fire("UPDATE_BINDINGS")
    t.eq(W.overrides.M, "WaiWorldMapToggle", "still bound after a bindings update")
    W.combat(true)
    E.set("worldmap.mapKey", false)
    t.eq(W.overrides.M, "WaiWorldMapToggle", "waits for combat to end")
    W.combat(false)
    t.eq(W.overrides.M, nil, "the game's map again")
    t.eq(W.overrides.L, nil, "and quest log")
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

    -- Opening: the whole world on one canvas, on you, your zone framed and then some (the opening zoom).
    WaiWorldMapToggle.scripts.OnClick(WaiWorldMapToggle)
    t.ok(M.frame:IsShown(), "the map key opens it")
    M.viewport.left, M.viewport.bottom = 0, 0
    local w = M.world()
    t.eq(M.root, 947, "the world")
    t.eq(w.cw, 8016, "canvas in world-art units")
    t.eq(#w.zones, 3, "every zone stitched in")
    t.eq(w.byID[1457].kind, "city", "a zone map without pieces is a city")
    t.eq(w.byID[1440].kind, "zone", "Ashenvale's pieces from the table")
    t.eq(M.frame:GetWidth(), 1040, "its own size")
    t.eq(M.view.w, 1038, "the map is the window")
    t.ok(V.scale(M.view, 1) * w.cw >= M.view.w and V.scale(M.view, 1) * w.ch >= M.view.h, "the world covers it: no bars at the sides")
    local zu, zt = M.toCanvas(1440, 0.36, 0.49)
    t.ok(near(zu, 0.227) and near(zt, 0.3735), "a zone point onto the world")
    settle()
    t.ok(near(M.view.cu, zu) and near(M.view.cv, zt), "centred on you")
    local fz = V.frame(M.view, M.canvasRect(1440))
    t.ok(near(M.view.zoom, fz * 1.5, 1e-3), "your zone framed, at the opening zoom: " .. M.view.zoom)
    t.ok(near(M.frame:GetAlpha(), 1, 0.01), "faded in")
    t.ok(M.place:IsShown() and M.place.title:GetText() == "Ashenvale", "where you're looking")
    t.eq(M.place.where:GetText(), "Kalimdor", "and on which continent")
    t.eq(#W.texts("^Level 18%-30$"), 1, "level range")

    -- The stitch: Ashenvale's pieces in place on its frame, the unexplored ones dimmed, culled zones unbuilt.
    local ash = w.byID[1440]
    t.ok(ash.frame:IsShown() and ash.loaded, "your zone drawn and loaded")
    t.ok(near(ash.scale, 0.6), "its art scaled to its rect")
    local tex = {}
    local strip
    for _, r in ipairs(ash.frame.regions) do
      if r.kind == "Texture" then
        if r.fade then strip = strip or (r.texture == 8073182 and r) else tex[r.texture] = r end
      end
    end
    t.ok(tex[8073181] and tex[8073182], "the table's pieces")
    t.eq(tex[8073181].color[1], 0.7, "unexplored: dimmed")
    t.eq(select(4, tex[8073181]:GetPoint(1)), 272, "at its offset on the zone's art")
    t.ok(tex[7001] and tex[7002], "an explored piece the table doesn't know, drawn too")
    t.eq(tex[7001].color[1], 1, "explored: as it is")
    t.eq(tex[7002].w, 44, "its last tile is the remainder")
    t.ok(near(tex[7002].texCoord[2], 44 / 64) and near(tex[7002].texCoord[4], 200 / 256), "cropped to a power of two")
    t.ok(not tex[7003], "mouseover pieces skipped")
    t.ok(strip and strip.w == 40 and strip.fade[1] == "HORIZONTAL" and strip.fade[3] == 0, "a piece cut by the zone's border fades out at it")
    t.eq(tex[8073182].w, 106, "the rest of that tile drawn as it is")
    t.eq(select(4, strip:GetPoint(1)), 962, "the fade along the border")
    local under = 0
    for _, r in ipairs(ash.under.regions) do if r.kind == "Texture" and r.masks and r.texture then under = under + 1 end end
    t.eq(under, 12, "the zone's base art under its land, feathered")
    t.ok(ash.under:IsShown() and ash.under:GetFrameLevel() < w.byID[1439].frame:GetFrameLevel(), "under every zone's pieces")
    W.wm.explored = true
    W.fire("MAP_EXPLORATION_UPDATED")
    t.eq(tex[8073181].color[1], 1, "explored since: lit")
    E.set("worldmap.fog", "hide")
    t.ok(not tex[8073182].shown and tex[8073181].shown, "unexplored hidden")
    E.set("worldmap.fog", "show")
    t.ok(tex[8073182].shown and tex[8073182].color[1] == 1, "or shown as they are")
    E.set("worldmap.fog", "dim")
    t.eq(tex[8073182].color[1], 0.7, "dimmed again")
    local dark = w.byID[1439]
    M.glide(zu, 0.42, fz * 1.5)
    settle()
    t.ok(not dark.frame:IsShown() and #dark.frame.points == 0, "a zone out of view is hidden and let go")
    t.ok(not w.byID[1457].frame:IsShown(), "a city too small to read stays out")

    -- Zone names show by how big the zone is on screen.
    M.glide(zu, zt, 3)
    settle()
    t.ok(ash.label:IsShown() and ash.label:GetText() == "Ashenvale", "zone name at a middle zoom")
    t.ok(ash.label.levels:IsShown(), "with its levels")
    M.fit()
    settle()
    t.ok(not ash.label:IsShown(), "too small on the whole world")
    E.set("worldmap.layers.labels", false)
    M.glide(zu, zt, 3)
    settle()
    t.ok(not ash.label:IsShown(), "names off")
    E.set("worldmap.layers.labels", true)

    -- Cities come in, round-feathered, once they're big enough to read.
    local city = w.byID[1457]
    local cz, ccu, ccv = V.frame(M.view, M.canvasRect(1457))
    M.glide(ccu, ccv, cz * 1.5)
    settle()
    t.ok(city.frame:IsShown(), "a city up close")
    local masked = false
    for _, r in ipairs(city.frame.regions) do if r.kind == "Texture" and r.masks then masked = true end end
    t.ok(masked, "through its feather")
    t.ok(M.view.max > cz * 1.5, "the zoom goes deep enough for a city's plan")
    t.ok(w.base.frame:GetAlpha() < 0.3, "the world's coarse art fades over the sea up close")
    -- Street level: the game's minimap tiles in view, from the continents' WDT table.
    local street = {}
    for _, f in ipairs(W.frames) do
      if f.kind == "Texture" and f.shown and type(f.texture) == "number" and f.parent and f.parent.parent == M.canvas
        and f.parent:GetFrameLevel() == M.canvas:GetFrameLevel() + 190 then street[#street + 1] = f end
    end
    t.ok(#street > 0 and #street <= 160, "minimap tiles up close: " .. #street)
    local known = false
    for _, f in ipairs(street) do for _, id in pairs(M.MINIMAP[1]) do if id == f.texture then known = true end end end
    t.ok(known, "the game's own minimap files")
    E.set("worldmap.layers.street", false)
    t.ok(not street[1].shown, "street detail off")
    E.set("worldmap.layers.street", true)
    -- All the way in, the tiles are the main view, and unexplored land keeps its shade over them.
    local su, st = M.toCanvas(1440, 0.6, 0.5)
    M.glide(su, st, M.view.max)
    settle()
    t.ok(near(street[1].parent:GetAlpha(), 0.9, 1e-3), "the street layer takes over: " .. street[1].parent:GetAlpha())
    local shade
    for _, r in ipairs(ash.shade.regions) do if r.kind == "Texture" and r.texture == 8073182 and r.shown then shade = r end end
    t.ok(shade and shade.color[1] == 0 and near(shade.color[4], 0.45), "unexplored land shaded over the street")
    t.ok(near(ash.shade:GetAlpha(), 0.9, 1e-3), "as strongly as the street shows")
    t.ok(M.view.max * V.scale(M.view, 1) * w.street >= 2.9, "zoomed in till its pixels are crisp")

    -- The wheel zooms about the cursor, eased; the point under it stays put.
    M.fit()
    settle()
    -- (The world is wider than the view only past 1.19x, so the anchor sits on the middle column.)
    local mx = M.view.w / 2
    cursor(mx, 150)
    local before = { V.toMap(M.view, mx, 150) }
    M.wheel(1)
    t.ok(near(M.goal.zoom, 1.5), "one notch")
    W.tick(0.016, 3)
    t.ok(M.view.zoom > 1 and M.view.zoom < 1.5, "eased, not jumped")
    local mid = { V.toMap(M.view, mx, 150) }
    t.ok(near(mid[1], before[1], 1e-4) and near(mid[2], before[2], 1e-4), "anchored on the way")
    settle()
    local after = { V.toMap(M.view, mx, 150) }
    t.eq(M.view.zoom, 1.5, "arrived")
    t.ok(near(after[1], before[1], 1e-4) and near(after[2], before[2], 1e-4), "anchored at the end")
    for _ = 1, 40 do M.wheel(1) end
    settle()
    t.ok(near(M.view.zoom, M.view.max), "zoom in stops at the most")
    t.ok(M.zoomIn.disabled, "+ greys out")
    for _ = 1, 40 do M.wheel(-1) end
    settle()
    t.eq(M.view.zoom, 1, "and out at the whole world")
    t.eq(w.base.frame:GetAlpha(), 1, "the world's art whole")
    local any = false
    for _, f in ipairs(W.frames) do
      if f.kind == "Texture" and f.shown and f.parent and f.parent.parent == M.canvas and f.parent:GetFrameLevel() == M.canvas:GetFrameLevel() + 190 then any = true end
    end
    t.ok(not any, "no street tiles from afar")
    t.ok(M.zoomOut.disabled, "- greys out")

    -- Drag pans; a drag isn't a click.
    M.glide(0.3, 0.4, 4)
    settle()
    cursor(400, 300)
    M.mouseDown("LeftButton")
    local cu0 = M.view.cu
    cursor(300, 300)
    W.tick(0.016)
    t.ok(M.view.cu > cu0, "dragging left moves the map left")
    M.mouseUp("LeftButton")
    t.eq(M.goal.zoom, M.view.zoom, "no zoom from a drag")

    -- A click on a zone that's small on screen glides onto it; double-click zooms in; right-click out.
    M.fit()
    settle()
    local ax, ay = V.toScreen(M.view, M.toCanvas(1440, 0.5, 0.5))
    cursor(ax, ay)
    M.click("LeftButton")
    t.ok(near(M.goal.zoom, fz) and near(M.goal.cu, (0.2 + 0.275) / 2), "glides onto the zone")
    settle()
    W.tick(1)
    cursor(600, 300)
    M.click("LeftButton")
    t.ok(near(M.goal.zoom, fz), "a zone that fills the view stays put")
    M.click("LeftButton")
    t.ok(near(M.goal.zoom, fz * 2), "a double-click zooms in")
    settle()
    M.click("RightButton")
    t.ok(near(M.goal.zoom, fz * 2 / 2.25), "right-click zooms out")

    -- You: the arrow turns with you; nil or secret facing shows a dot.
    M.open()
    settle()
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

    -- Coordinates, in the zone under the cursor.
    M.hoverAt(V.toScreen(M.view, M.toCanvas(1440, 0.5, 0.5)))
    M.updateCoords()
    t.ok(M.coords:GetText():find("You|r  36.0, 49.0", 1, true), "your coordinates: " .. M.coords:GetText())
    t.ok(M.coords:GetText():find("Cursor|r  50.0, 50.0", 1, true), "the cursor's, in its zone")
    E.set("worldmap.layers.coords", false)
    t.ok(not M.coords:IsShown(), "coordinates off")
    E.set("worldmap.layers.coords", true)

    -- On the whole world: the zone under the cursor is named and lit.
    M.fit()
    settle()
    M.hoverAt(V.toScreen(M.view, M.toCanvas(1440, 0.5, 0.5)))
    t.ok(M.highlight:IsShown() and M.highlight.texture == 5555, "the zone under the cursor lit")
    t.eq(M.place.title:GetText(), "Ashenvale", "and named")
    M.hoverAt(nil)
    t.ok(not M.highlight:IsShown(), "gone when the cursor leaves")

    -- Quests, flights, party: every zone's, onto the world.
    t.eq(#M.layerPins("quests"), 2, "quest objectives (a secret position skipped)")
    local q = M.layerPins("quests")[2].f
    t.ok(q.complete and q.glyph:GetText() == "?", "turn-in marked")
    q.scripts.OnEnter(q)
    t.ok(M.questSpots[1001] and near(M.questSpots[1001].u, 0.2 + 0.5 * 0.075), "each quest's spot on the world")
    E.set("worldmap.layers.quests", false)
    t.eq(#M.layerPins("quests"), 0, "quests off")
    E.set("worldmap.layers.quests", true)
    t.eq(#M.layerPins("quests"), 2, "quests on")
    local flights = M.layerPins("flights")
    t.eq(#flights, 2, "your faction's flight masters and neutral ones, once each")
    t.eq(flights[1].f.icon.atlas, "TaxiNode_Alliance", "the game's flight icon")
    t.eq(flights[2].f.data, "Talrendis Point", "neutral one named")
    t.ok(not flights[1].f.shown, "too many for the whole world")
    M.glide(zu, zt, fz)
    settle()
    t.ok(flights[1].f.shown, "shown once zones are big enough")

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
    local wx, wy = V.toScreen(M.view, M.toCanvas(1440, 0.25, 0.25))
    W.ctrl = true
    cursor(wx, wy)
    M.mouseDown("LeftButton")
    M.mouseUp("LeftButton")
    W.ctrl = nil
    local set = calls[#calls]
    t.eq(set[2], 1440, "Ctrl-click sets the waypoint in the zone under it")
    t.ok(near(set[3], 0.25, 1e-3) and near(set[4], 0.25, 1e-3), "at the cursor")
    t.eq(table.concat(kinds("wai"), ","), "reply,waypoint", "gold pin for the waypoint")
    local wp = M.layerPins("wai")[2].f
    t.eq(wp.anchor, "BOTTOM", "the pin's tip on the spot")
    t.ok(near(select(4, wp:GetPoint(1)), wx, 1e-3), "placed at the spot")
    t.ok(wp.head.color[1] > 0.7 and wp.head.color[3] < 0.4, "gold")
    W.wm.way = nil
    W.tick(0.1, 2)
    t.eq(table.concat(kinds("wai"), ","), "reply", "a cleared waypoint leaves the map")
    ns.way.set(1440, 0.6, 0.6)
    W.tick(0.1, 2)
    wp = M.layerPins("wai")[2].f
    wp.scripts.OnMouseUp(wp, "RightButton")
    t.eq(W.wm.way, nil, "right-click on the pin clears it")

    -- The floating quest log: your quests by zone with objectives; a click takes you there.
    local function inPanel(pattern)
      local n = 0
      for _, f in ipairs(W.frames) do
        if f.kind == "FontString" and type(f.text) == "string" and f:IsVisible() and f.text:find(pattern) then
          local g = f.parent
          while g and g ~= M.questPanel do g = g.parent end
          if g then n = n + 1 end
        end
      end
      return n
    end
    W.tick(0.1, 2)
    t.ok(M.questPanel:IsShown(), "quest log on the map")
    t.eq(inPanel("^ASHENVALE$"), 1, "grouped by zone")
    t.eq(inPanel("^Bathran's Hair$"), 2, "your quests (its title and its objective)")
    local done, bar
    for _, r in ipairs(M.questRows) do
      if r.q and r.q.id == 1002 then done = r end
      if r.q and r.q.id == 1001 then bar = r.lines[1] end
    end
    t.ok(done and done.turnin.shown, "a finished quest marked to turn in")
    local have = bar and tonumber((bar.count.text or ""):match("^(%d+)/5$"))
    t.ok(have and have > 0 and bar.fill.shown, "objectives with their count and progress: " .. tostring(bar and bar.count.text))
    t.ok(near(bar.fill.w, bar.track.w * have / 5, 1e-6), "progress to scale")
    local sec = M.questSections[1]
    sec.scripts.OnClick(sec)
    W.tick(0.1, 2)
    t.eq(inPanel("^Bathran's Hair$"), 0, "a zone folds")
    t.eq(sec.count.text, "+2", "its count says what's hidden")
    sec.scripts.OnClick(sec)
    W.tick(0.1, 2)
    local row
    for _, r in ipairs(M.questRows) do if r.q and r.q.id == 1001 then row = r end end
    M.fit()
    settle()
    row.scripts.OnClick(row)
    t.ok(near(M.goal.cu, M.questSpots[1001].u) and near(M.goal.cv, M.questSpots[1001].t), "glides to the quest")
    t.ok(near(M.goal.zoom, fz), "its zone framed")
    settle()
    t.ok(M.focusPin:IsShown(), "a pulse over it")
    t.ok(M.highlight:IsShown(), "its zone lit")
    W.tick(0.1, 3)
    t.ok(inPanel("^Bathran's Hair$") == 2 and row.bar.shown, "picked in the list")
    W.tick(0.5, 12)
    t.ok(not M.focusPin:IsShown() and not M.highlight:IsShown(), "the pulse fades")
    for _, r in ipairs(M.questRows) do if r.q and r.q.id == 2002 then row = r end end
    row.scripts.OnClick(row)
    t.ok(M.notice and #W.texts("no marker") == 1, "a quest with no marker says so")
    M.questHead.scripts.OnClick(M.questHead)
    W.tick(0.1, 2)
    t.eq(M.questPanel:GetHeight(), 40, "folds to its header")
    t.eq(inPanel("^Bathran's Hair$"), 0, "quests hidden")
    WaiQuestLogToggle.scripts.OnClick(WaiQuestLogToggle)
    W.tick(0.1, 2)
    t.ok(M.frame:IsShown() and not M.db.questsFolded, "the quest log key unfolds it")
    WaiQuestLogToggle.scripts.OnClick(WaiQuestLogToggle)
    t.ok(not M.frame:IsShown(), "and again closes the map")
    WaiQuestLogToggle.scripts.OnClick(WaiQuestLogToggle)
    t.ok(M.frame:IsShown(), "and opens it")
    E.set("worldmap.questLog", false)
    t.ok(not M.questPanel:IsShown(), "quest log off")
    E.set("worldmap.questLog", true)

    -- The continent switch, search, and the agent's links all glide on the same canvas.
    local pills = {}
    for _, b in ipairs(M.switch.items) do if b:IsShown() then pills[#pills + 1] = b.label:GetText() end end
    t.eq(table.concat(pills, ","), "World,Kalimdor", "continent switch")
    M.switch.items[2].scripts.OnClick(M.switch.items[2])
    local kz, ku, kv = V.frame(M.view, 0, 0.5, 0, 1)
    t.ok(near(M.goal.zoom, math.max(1, kz)) and near(M.goal.cu, ku), "Kalimdor framed")
    M.glide(zu, zt, 4)
    settle()
    t.eq(M.switch.items[2].tint, E.C.text, "the continent you're on, lit")
    M.switch.items[1].scripts.OnClick(M.switch.items[1])
    t.eq(M.goal.zoom, 1, "the whole world")
    M.search.edit:SetText("Dark")
    t.ok(M.results:IsShown() and M.results.rows[1].name:GetText() == "Darkshore", "finds a zone")
    t.eq(M.results.rows[1].kind:GetText(), "Zone", "with its kind")
    M.search.edit.scripts.OnEnterPressed(M.search.edit)
    local dz, du = V.frame(M.view, M.canvasRect(1439))
    t.ok(near(M.goal.zoom, dz) and near(M.goal.cu, du), "Enter glides to it")
    t.ok(not M.results:IsShown(), "results close")
    t.eq(M.root, 947, "never another map")
    t.ok(ns.worldmap.openZone("Ashenvale", 40, 50), "open a zone")
    local ou, ot = M.toCanvas(1440, 0.4, 0.5)
    t.ok(near(M.goal.cu, ou) and near(M.goal.cv, ot) and near(M.goal.zoom, fz * 3), "on the spot, zoomed in")
    local ok, err = ns.worldmap.openZone("Nowhere")
    t.ok(not ok and err:find("Nowhere"), "unknown zone refused")

    -- In an instance off the world: its own map; back out, the same world.
    W.wm.map = 9999
    M.frame:Hide()
    M.open()
    t.eq(M.root, 9999, "an instance shows its own map")
    t.eq(#M.world().zones, 0, "alone")
    W.wm.map = nil
    M.open()
    t.ok(M.root == 947 and M.world() == w, "the world again, built once")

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
    E.set("worldmap.width", 800)
    t.eq(M.frame:GetWidth(), 800, "narrower")
    t.eq(M.view.w, 798, "the view follows")
    E.set("worldmap.height", 2000)
    t.eq(M.frame:GetHeight(), math.floor(768 * 0.96 + 0.5), "never taller than the screen")
    t.ok(not E.set("worldmap.width", 50000), "size limits")
    -- The grip sizes it from its centre; the size is kept on release.
    W.cursor = { 500, 300 }
    M.grip.scripts.OnMouseDown(M.grip)
    W.cursor = { 550, 260 }
    M.grip.scripts.OnUpdate(M.grip, 0.016)
    t.eq(M.frame:GetWidth(), 900, "the grip widens it")
    M.grip.scripts.OnMouseUp(M.grip)
    t.eq(E.get("worldmap.width"), 900, "and keeps the size")
    -- The top edge moves it, through its mover.
    M.handle.scripts.OnDragStart(M.handle)
    M.handle.scripts.OnDragStop(M.handle)
    t.ok(E.db.movers.WorldMap, "its place is kept")
    E.set("worldmap.layers.wai", false)
    t.eq(#M.layerPins("wai"), 0, "wai's pins off")
    E.set("worldmap.layers.wai", true)
    for k, val in pairs(E.defaults.worldmap) do E.set("worldmap." .. k, E.copy(val)) end

    -- The layers panel's switches are the options, and the controls show on hover.
    t.ok(not M.layersPanel:IsShown(), "layers panel starts closed")
    M.layersPanel:Show()
    local lrow = M.layersPanel.rows[2]
    lrow.scripts.OnClick(lrow)
    t.eq(E.get("worldmap.layers.quests"), false, "a switch in the panel")
    lrow.scripts.OnClick(lrow)
    t.eq(E.get("worldmap.layers.quests"), true, "and back")
    settle()
    t.ok(M.chrome:GetAlpha() > 0.9, "controls show while a panel is open")
    M.layersPanel:Hide()
    settle()
    t.ok(M.chrome:GetAlpha() < 0.05, "and hide when the cursor is off the map")

    -- Closing and reopening; nothing ever took the keyboard.
    t.eq(#W.keyEaters(), 0, "no keyboard taken while open")
    WaiWorldMapToggle.scripts.OnClick(WaiWorldMapToggle)
    t.ok(not M.frame:IsShown(), "the key closes it")
    t.ok(not M.layersPanel:IsShown(), "and its panels")
    ns.way, ns.links = nil, nil
  end,
}
