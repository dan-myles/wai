-- Map art and the map tree. The canvas is a frame the size of the map's art (its first art layer, in
-- canvas units); window.lua scales and moves it for zoom and pan. On it: the art tiles (the sharpest
-- layer the map has, scaled down to canvas units), the explored-area overlays and a gold highlight on
-- the zone under the cursor. Every client call is guarded: maps without art (the cosmos, some
-- instances) just have none.

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local C = E.C
local call, usable = M.call, M.usable

local ZONE = 3
local MAX_ZOOM = { [1] = 4, [2] = 8, [ZONE] = 6 } -- world, continent, zone; anything else 6

-- Map tree --------------------------------------------------------------------------------------------

function M.info(mapID)
    if not mapID then return nil end
    local info = call(C_Map.GetMapInfo, mapID)
    return type(info) == "table" and info or nil
end

function M.layers(mapID)
    local layers = mapID and call(C_Map.GetMapArtLayers, mapID)
    local base = type(layers) == "table" and layers[1]
    if type(base) ~= "table" or not (tonumber(base.layerWidth) and tonumber(base.layerHeight)) then return nil end
    if base.layerWidth <= 0 or base.layerHeight <= 0 then return nil end
    return layers
end

function M.maxZoom(mapID)
    local info = M.info(mapID)
    return info and MAX_ZOOM[info.mapType] or 6
end

-- The nearest ancestor with art to go up to.
function M.parentOf(mapID)
    local info = M.info(mapID)
    for _ = 1, 8 do
        local parent = info and info.parentMapID
        if not parent or parent == 0 then return nil end
        if M.layers(parent) then return parent end
        info = M.info(parent)
    end
end

-- Ancestors from the top down, ending with the map itself: the breadcrumb.
function M.path(mapID)
    local out, id = {}, mapID
    for _ = 1, 8 do
        local info = M.info(id)
        if not info then break end
        if id == mapID or M.layers(id) then table.insert(out, 1, { id = id, name = info.name or "?" }) end
        id = info.parentMapID
        if not id or id == 0 then break end
    end
    return out
end

-- A child map under a point of `mapID` (what a click there opens), or nil.
function M.childAt(mapID, u, t)
    local info = call(C_Map.GetMapInfoAtPosition, mapID, u, t)
    if type(info) ~= "table" or not info.mapID or info.mapID == mapID or not M.layers(info.mapID) then return nil end
    return info
end

-- Where `child` sits on `mapID`: l, r, t, b (0..1), or nil.
function M.rect(child, mapID)
    local l, r, t, b = call(C_Map.GetMapRectOnMap, child, mapID)
    if not (tonumber(l) and tonumber(r) and tonumber(t) and tonumber(b)) or r <= l or b <= t then return nil end
    return l, r, t, b
end

-- A point of `from` on `to` (both maps): through `from`'s place on `to` when it's inside it, otherwise
-- through world coordinates. Nil when it isn't on `to`.
function M.project(from, x, y, to)
    if from == to then return x, y end
    local l, r, t, b = M.rect(from, to)
    if l then return l + x * (r - l), t + y * (b - t) end
    if not (CreateVector2D and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos) then return nil end
    local continent, world = call(C_Map.GetWorldPosFromMapPos, from, CreateVector2D(x, y))
    if not (continent and world) then return nil end
    local _, pos = call(C_Map.GetMapPosFromWorldPos, continent, world, to)
    if type(pos) ~= "table" then return nil end
    local u, v
    if pos.GetXY then u, v = pos:GetXY() else u, v = pos.x, pos.y end
    if not (usable(u) and usable(v)) or u < 0 or u > 1 or v < 0 or v > 1 then return nil end
    return u, v
end

-- The zone at a point of `mapID` and the point in that zone's coordinates (for a waypoint): on a zone
-- that's the map itself; on a continent, the zone under the point.
function M.zoneAt(mapID, u, t)
    local info = M.info(mapID)
    if info and info.mapType and info.mapType >= ZONE then return mapID, u, t end
    local child = M.childAt(mapID, u, t)
    if not child then return mapID, u, t end
    local l, r, top, b = M.rect(child.mapID, mapID)
    if not l then return mapID, u, t end
    return child.mapID, (u - l) / (r - l), (t - top) / (b - top)
end

-- Level range text for a zone ("18-30"), if the client knows it.
function M.levels(mapID)
    local lo, hi = call(C_Map.GetMapLevels, mapID)
    if not (usable(lo) and usable(hi) and tonumber(lo) and tonumber(hi)) or hi <= 0 then return nil end
    return lo == hi and tostring(lo) or ("%d-%d"):format(lo, hi)
end

-- Art -------------------------------------------------------------------------------------------------

local pools = { tiles = {}, explored = {} }

local function texture(pool, parent, i, layer)
    local t = pool[i]
    if not t then
        t = parent:CreateTexture(nil, layer)
        pool[i] = t
    end
    t:Show()
    return t
end

local function hideFrom(pool, n)
    for i = n, #pool do pool[i]:Hide() end
end

-- The map art's tiles live on `art`, a child of the canvas sized in the sharpest layer's pixels and
-- scaled down to canvas units, so zooming in reads the most detailed textures the map has.
function M.buildArt(canvas)
    M.art = CreateFrame("Frame", nil, canvas)
    M.art:SetPoint("TOPLEFT")
    M.explored = CreateFrame("Frame", nil, canvas)
    M.explored:SetPoint("TOPLEFT")
    M.explored:SetFrameLevel(canvas:GetFrameLevel() + 2)
    M.glowLayer = CreateFrame("Frame", nil, canvas)
    M.glowLayer:SetAllPoints()
    M.glowLayer:SetFrameLevel(canvas:GetFrameLevel() + 3)
    M.highlight = M.glowLayer:CreateTexture(nil, "OVERLAY")
    M.highlight:SetBlendMode("ADD")
    M.highlight:Hide()
end

-- Tint that sits the parchment art into wai's dark slate without hiding detail.
local ART_TINT = { 0.9, 0.88, 0.84 }

local function tile(tex, file, x, y, w, h, cropW, cropH)
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", tex:GetParent(), "TOPLEFT", x, -y)
    tex:SetSize(w, h)
    tex:SetTexCoord(0, cropW, 0, cropH)
    tex:SetTexture(file, nil, nil, "TRILINEAR")
    tex:SetVertexColor(ART_TINT[1], ART_TINT[2], ART_TINT[3], 1)
end

local function pow2(n)
    local p = 16
    while p < n do p = p * 2 end
    return p
end

-- Explored-area overlays: each is a grid of tiles at an offset, its last row and column cut to size.
local function drawExplored(mapID, tw, th)
    local list = C_MapExplorationInfo and call(C_MapExplorationInfo.GetExploredMapTextures, mapID)
    local n = 0
    for _, info in ipairs(type(list) == "table" and list or {}) do
        local files = info.fileDataIDs
        if not info.isShownByMouseOver and type(files) == "table" and tonumber(info.textureWidth) and tonumber(info.textureHeight) then
            local wide, tall = math.ceil(info.textureWidth / tw), math.ceil(info.textureHeight / th)
            for j = 1, tall do
                local ph, fh = th, th
                if j == tall then
                    ph = info.textureHeight % th
                    if ph == 0 then ph = th end
                    fh = pow2(ph)
                end
                for k = 1, wide do
                    local pw, fw = tw, tw
                    if k == wide then
                        pw = info.textureWidth % tw
                        if pw == 0 then pw = tw end
                        fw = pow2(pw)
                    end
                    local file = files[(j - 1) * wide + k]
                    if file then
                        n = n + 1
                        local tex = texture(pools.explored, M.explored, n, "ARTWORK")
                        tile(tex, file, (info.offsetX or 0) + tw * (k - 1), (info.offsetY or 0) + th * (j - 1), pw, ph, pw / fw, ph / fh)
                    end
                end
            end
        end
    end
    hideFrom(pools.explored, n + 1)
end

-- Draws `mapID`'s art on the canvas. Returns the canvas size (cw, ch), or nil when the map has no art.
function M.loadArt(mapID)
    local layers = M.layers(mapID)
    if not layers then
        hideFrom(pools.tiles, 1)
        hideFrom(pools.explored, 1)
        return nil
    end
    local base, top = layers[1], layers[#layers]
    local cw, ch = base.layerWidth, base.layerHeight
    local files = call(C_Map.GetMapArtLayerTextures, mapID, #layers)
    if type(files) ~= "table" then files = {} end
    local tw, th = top.tileWidth or 256, top.tileHeight or 256
    local W, H = top.layerWidth or cw, top.layerHeight or ch
    M.art:SetScale(cw / W)
    M.art:SetSize(W, H)
    local cols, rows = math.ceil(W / tw), math.ceil(H / th)
    local n = 0
    for row = 1, rows do
        for col = 1, cols do
            local file = files[(row - 1) * cols + col]
            if file then
                n = n + 1
                -- The last row and column overhang the art; crop them so nothing shows past its edge.
                local x, y = (col - 1) * tw, (row - 1) * th
                local w, h = math.min(tw, W - x), math.min(th, H - y)
                tile(texture(pools.tiles, M.art, n, "BACKGROUND"), file, x, y, w, h, w / tw, h / th)
            end
        end
    end
    hideFrom(pools.tiles, n + 1)
    M.explored:SetSize(cw, ch)
    drawExplored(mapID, base.tileWidth or 256, base.tileHeight or 256)
    M.highlight:Hide()
    return cw, ch
end

-- Lights the child zone under (u, t) in gold, as the game does on its continent maps.
function M.lightAt(mapID, u, t, cw, ch)
    local file, _, tx, ty, w, h, sx, sy = call(C_Map.GetMapHighlightInfoAtPosition, mapID, u, t)
    local ok = usable(file) and tonumber(file) and file > 0 and tonumber(w) and tonumber(h) and w > 0 and h > 0
        and tonumber(tx) and tonumber(ty) and tonumber(sx) and tonumber(sy)
    if not ok then
        M.highlight:Hide()
        return
    end
    local hl = M.highlight
    hl:SetTexture(file, nil, nil, "TRILINEAR")
    hl:SetTexCoord(0, tx, 0, ty)
    hl:ClearAllPoints()
    hl:SetPoint("TOPLEFT", M.glowLayer, "TOPLEFT", sx * cw, -sy * ch)
    hl:SetSize(w * cw, h * ch)
    hl:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.45)
    hl:Show()
end

