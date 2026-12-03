-- The stitched map: one canvas for a whole world. Every zone sits in place on it, so there's no
-- switching between maps: you zoom from both continents down into a zone's streets on the same canvas.
--
-- How it's drawn (all from the game's own art, read through C_Map at run time):
--   - the root map's art (Azeroth) underneath, fading over a sea colour up close (its lettering would
--     show blurred through the sea between zones);
--   - under every zone's land, each zone's base art through a soft rectangle (media/feather.tga): its
--     torn-paper frame fades out, its ridges, rivers and coast fill the gaps between zones;
--   - each zone's explored-area pieces (data.lua lists them all; the client lists the ones you've
--     explored). A zone map's base art is a torn-paper frame round mostly blank parchment; the pieces
--     are its land, with soft edges, so zones laid side by side meet seamlessly on the world's art
--     with no frames or parchment halos. Pieces you haven't explored are dimmed (the fog), or left out;
--   - cities (zone maps with no pieces: their base art is the city plan) in a round feather (media/oval.tga), once
--     they're big enough on screen to read.
-- Each layer fades by how magnified it is (screen pixels per art pixel), never by which map you're on.
-- Zones are culled: a zone's frame is anchored and its textures load only while it's in view at a
-- zoom that shows it; out of view it lets go of its anchor, so a pan doesn't lay it out again.
--
-- Coordinates: a map point (mapID, x, y in 0..1) goes to the root map through C_Map.GetMapRectOnMap,
-- then to the canvas (cw x ch canvas units, u, t in 0..1), which is the root map at K units a pixel.

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local C = E.C
local call, usable = M.call, M.usable

M.ROOT = 947 -- Azeroth
local CONTINENT, ZONE = 2, 3
local K = 8          -- canvas units per root-art pixel on a stitched world (keeps frame scales near 1)
local TILE = 256
local MARGIN = 0.15  -- of the view's size: zones this near the view stay loaded

-- Magnification (screen px per art px) where each layer fades in.
local FADE = {
    zone = { 0.15, 0.24 },
    city = { 0.42, 0.68 },
}
-- Zone names show while the zone is this wide on screen (px).
local LABEL_IN, LABEL_OUT = { 80, 130 }, { 900, 1400 }
local WORLD_FADE = 0.82
local YARDS = 533.33333 -- a minimap tile's side
-- Zones are painted in their own palettes; a touch of desaturation softens the jumps between them.
local CALM = 0.15
-- Unexplored pieces: dimmed like the game's fog, a little desaturated.
local FOG = { 0.7, 0.67, 0.62 }

local function ramp(x, a, b)
    if x <= a then return 0 end
    if x >= b then return 1 end
    local k = (x - a) / (b - a)
    return k * k * (3 - 2 * k)
end
M.ramp = ramp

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

-- Where `child` sits on `mapID`: l, r, t, b (0..1; a continent's frame can reach past the world's), or nil.
function M.rect(child, mapID)
    local l, r, t, b = call(C_Map.GetMapRectOnMap, child, mapID)
    if not (usable(l) and usable(r) and usable(t) and usable(b)) then return nil end
    if not (tonumber(l) and tonumber(r) and tonumber(t) and tonumber(b)) or r <= l or b <= t then return nil end
    return l, r, t, b
end

-- Level range text for a zone ("18-30"), if the client knows it.
function M.levels(mapID)
    local lo, hi = call(C_Map.GetMapLevels, mapID)
    if not (usable(lo) and usable(hi) and tonumber(lo) and tonumber(hi)) or hi <= 0 then return nil end
    return lo == hi and tostring(lo) or ("%d-%d"):format(lo, hi)
end

local function children(mapID, mapType)
    local list = call(C_Map.GetMapChildrenInfo, mapID, mapType, false)
    return type(list) == "table" and list or {}
end

-- The world being shown ------------------------------------------------------------------------------

local world          -- the stitched world on the canvas
local worlds = {}    -- root -> its world, built the first time it's shown
local worldBox       -- a continent's corners in world yards (street level, below)
local canvas, glow   -- canvas frames (scaled with the zoom)
local sea            -- the canvas's backdrop on a stitched world
local SEA = { 0.44, 0.46, 0.43 } -- the zone maps' sea, as near as one colour gets
local labelLayer     -- unscaled, over the canvas

-- A map's place on the root, composed through its parents when the client can't answer directly.
local function rootRect(id, root)
    if id == root then return 0, 1, 0, 1 end
    local l, r, t, b = M.rect(id, root)
    if l then return l, r, t, b end
    local info = M.info(id)
    local parent = info and info.parentMapID
    if not parent or parent == 0 or parent == id then return nil end
    local pl, pr, pt, pb = rootRect(parent, root)
    local cl, cr, ct, cb = M.rect(id, parent)
    if not (pl and cl) then return nil end
    return pl + cl * (pr - pl), pl + cr * (pr - pl), pt + ct * (pb - pt), pt + cb * (pb - pt)
end

-- Root coordinates to canvas units, and back.
local function toCanvas(rx, ry) return rx * world.ux, ry * world.uy end

-- The explored-area pieces of a zone: data.lua's list (all of them) merged with what the client says is
-- explored (the source of truth; a piece the table doesn't know is still drawn). Keyed by first file.
local function piecesOf(z)
    local list, byKey = {}, {}
    local data = M.DATA and M.DATA.pieces[z.art or -1]
    for _, p in ipairs(data or {}) do
        local files = {}
        for i = 5, #p do files[#files + 1] = p[i] end
        local piece = { w = p[1], h = p[2], x = p[3], y = p[4], files = files, explored = false }
        list[#list + 1] = piece
        byKey[files[1]] = piece
    end
    local explored = C_MapExplorationInfo and call(C_MapExplorationInfo.GetExploredMapTextures, z.id)
    for _, info in ipairs(type(explored) == "table" and explored or {}) do
        local files = info.fileDataIDs
        if not info.isShownByMouseOver and type(files) == "table" and files[1] and tonumber(info.textureWidth) then
            local piece = byKey[files[1]]
            if not piece then
                piece = { w = info.textureWidth, h = info.textureHeight, x = info.offsetX or 0, y = info.offsetY or 0, files = files }
                list[#list + 1] = piece
                byKey[files[1]] = piece
            end
            piece.explored = true
        end
    end
    return list
end

local function pow2(n)
    local p = 16
    while p < n do p = p * 2 end
    return p
end

-- One art tile: TOPLEFT at (x, y) in its frame's units, w x h of it shown out of a file fw x fh.
local function tile(frame, layer, file, x, y, w, h, fw, fh)
    local tex = frame:CreateTexture(nil, layer)
    tex:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
    tex:SetSize(w, h)
    tex:SetTexCoord(0, w / fw, 0, h / fh)
    tex.file = file
    return tex
end

-- A frame on the canvas over a map's rect, sized in the map's art pixels and scaled to the rect.
local function artFrame(m, level)
    local f = CreateFrame("Frame", nil, canvas)
    f:SetSize(m.aw, m.ah)
    f:SetScale(m.scale)
    f:SetFrameLevel(canvas:GetFrameLevel() + level)
    f:Hide()
    return f
end

-- A map's base art as tiles on `frame` (default its own), the last row and column cropped to the art.
local function baseTiles(m, layer, mask, frame)
    frame = frame or m.frame
    local files = call(C_Map.GetMapArtLayerTextures, m.id, 1)
    if type(files) ~= "table" then return {} end
    local tw, th = m.tw, m.th
    local cols = math.ceil(m.aw / tw)
    local out = {}
    for i, file in ipairs(files) do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        local x, y = col * tw, row * th
        if x < m.aw and y < m.ah then
            local tex = tile(frame, layer, file, x, y, math.min(tw, m.aw - x), math.min(th, m.ah - y), tw, th)
            if mask then tex:AddMaskTexture(mask) end
            out[#out + 1] = tex
        end
    end
    return out
end

local function feather(frame, file)
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(frame)
    return mask
end

-- A piece cut off by its zone map's own border is opaque right up to that edge (the map's frame hid
-- it), so on the stitched map those edges are feathered: the tile is drawn in parts, the EDGE art
-- pixels along such an edge as their own texture fading in by vertex alpha (no mask files needed).
local EDGE = 40

-- Cuts [0, n] at a feathered start (a) and end (b): the spans, each with the alpha it fades from and to.
local function spans(n, fadeIn, fadeOut)
    local out = {}
    local a = fadeIn and math.min(EDGE, n) or 0
    local b = fadeOut and math.min(EDGE, n - a) or 0
    if a > 0 then out[#out + 1] = { 0, a, 0, 1 } end
    if n - a - b > 0 then out[#out + 1] = { a, n - b, 1, 1 } end
    if b > 0 then out[#out + 1] = { n - b, n, 1, 0 } end
    return out
end

-- Paints a texture's tint with its fade: a gradient when it's an edge strip, else a flat colour.
local function tint(tex, r, g, b)
    local f = tex.fade
    if not f then return tex:SetVertexColor(r, g, b, 1) end
    E.T.gradient(tex, f[1], { r, g, b, f[2] }, { r, g, b, f[3] })
end

-- Unexplored land under the street layer: the minimap tiles cover the painted fog, so each unexplored
-- piece is drawn again over them, black at SHADE (its own alpha is the land's shape).
local SHADE = { dim = 0.45, hide = 0.85 }

local function paintPiece(z, piece)
    local fog = M.db.fog
    for _, tex in ipairs(piece.shade or {}) do
        local a = not piece.explored and SHADE[fog]
        if a then
            tex:SetVertexColor(0, 0, 0, a)
            tex:Show()
        else
            tex:Hide()
        end
    end
    for _, tex in ipairs(piece.tex) do
        if piece.explored or fog == "show" then
            tint(tex, 1, 1, 1)
            if tex.SetDesaturation then tex:SetDesaturation(CALM) end
            tex:Show()
        elseif fog == "hide" then
            tex:Hide()
        else
            tint(tex, FOG[1], FOG[2], FOG[3])
            if tex.SetDesaturation then tex:SetDesaturation(0.45) end
            tex:Show()
        end
    end
end

-- A zone's textures, made the first time it shows. Pieces are grids of 256 tiles at an offset; the last
-- row and column are the next power of two wide, cut to the piece.
local function buildZone(z)
    z.built = true
    if z.kind == "city" then
        z.tiles = baseTiles(z, "ARTWORK", feather(z.frame, M.OVAL))
        return
    end
    z.pieces = piecesOf(z)
    -- Under every zone's land, its base art with the torn frame feathered away: the ridges, rivers and
    -- coast round its land, which fill the gaps between zones' pieces.
    z.tiles = baseTiles(z, "BACKGROUND", feather(z.under, M.FEATHER), z.under)
    for _, piece in ipairs(z.pieces) do
        piece.tex = {}
        local left, top = piece.x <= 1, piece.y <= 1
        local right, bottom = piece.x + piece.w >= z.aw - 1, piece.y + piece.h >= z.ah - 1
        local cols, rows = math.ceil(piece.w / TILE), math.ceil(piece.h / TILE)
        for row = 1, rows do
            local h = row < rows and TILE or (piece.h - TILE * (rows - 1))
            local fh = row < rows and TILE or pow2(h)
            for col = 1, cols do
                local w = col < cols and TILE or (piece.w - TILE * (cols - 1))
                local fw = col < cols and TILE or pow2(w)
                local file = piece.files[(row - 1) * cols + col]
                if file then
                    local x0, y0 = piece.x + (col - 1) * TILE, piece.y + (row - 1) * TILE
                    -- Feathered spans along the piece's cut edges; corners fade across.
                    for _, sx in ipairs(spans(w, left and col == 1, right and col == cols)) do
                        for _, sy in ipairs(spans(h, top and row == 1, bottom and row == rows)) do
                            local tex = z.frame:CreateTexture(nil, "ARTWORK")
                            tex:SetPoint("TOPLEFT", z.frame, "TOPLEFT", x0 + sx[1], -(y0 + sy[1]))
                            tex:SetSize(sx[2] - sx[1], sy[2] - sy[1])
                            tex:SetTexCoord(sx[1] / fw, sx[2] / fw, sy[1] / fh, sy[2] / fh)
                            tex.file = file
                            if sx[3] ~= sx[4] then
                                tex.fade = { "HORIZONTAL", sx[3], sx[4] }
                            elseif sy[3] ~= sy[4] then
                                -- Vertical gradients run bottom to top.
                                tex.fade = { "VERTICAL", sy[4], sy[3] }
                            end
                            piece.tex[#piece.tex + 1] = tex
                            z.tiles[#z.tiles + 1] = tex
                            -- Its shade over the street layer: the same cut of the same file.
                            local sh = z.shade:CreateTexture(nil, "ARTWORK")
                            sh:SetPoint("TOPLEFT", z.shade, "TOPLEFT", x0 + sx[1], -(y0 + sy[1]))
                            sh:SetSize(sx[2] - sx[1], sy[2] - sy[1])
                            sh:SetTexCoord(sx[1] / fw, sx[2] / fw, sy[1] / fh, sy[2] / fh)
                            sh.file = file
                            piece.shade = piece.shade or {}
                            piece.shade[#piece.shade + 1] = sh
                            z.tiles[#z.tiles + 1] = sh
                        end
                    end
                end
            end
        end
        paintPiece(z, piece)
    end
end

-- Textures load their files only once asked to, the first time their map is shown.
local function load(m)
    if m.loaded then return end
    m.loaded = true
    for _, tex in ipairs(m.tiles or {}) do tex:SetTexture(tex.file, nil, nil, "TRILINEAR") end
end

-- Shows or hides a map frame; hidden frames let go of their anchor so a pan doesn't lay them out.
local function place(m, alpha)
    if alpha <= 0.005 then
        if m.frame:IsShown() then
            m.frame:Hide()
            m.frame:ClearAllPoints()
            for _, f in ipairs({ m.under, m.shade }) do
                f:Hide()
                f:ClearAllPoints()
            end
        end
        return false
    end
    if not m.frame:IsShown() then
        if not m.built then buildZone(m) end
        load(m)
        m.frame:ClearAllPoints()
        m.frame:SetPoint("TOPLEFT", canvas, "TOPLEFT", m.cx / m.scale, -m.cy / m.scale)
        m.frame:Show()
        for _, f in ipairs({ m.under, m.shade }) do
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", m.frame)
            f:Show()
        end
    end
    m.frame:SetAlpha(alpha)
    if m.under then m.under:SetAlpha(alpha) end
    if m.shade then m.shade:SetAlpha(alpha * (world and world.streetAlpha or 0)) end
    return true
end

-- A map's art layer: its pixel size and tile size, and its frame's scale on the canvas.
local function measure(m)
    local layers = M.layers(m.id)
    if not layers then return false end
    local base = layers[1]
    m.aw, m.ah = base.layerWidth, base.layerHeight
    m.tw, m.th = base.tileWidth or TILE, base.tileHeight or TILE
    m.cx, m.cy = toCanvas(m.l, m.t)
    local x2, y2 = toCanvas(m.r, m.b)
    -- A frame scales evenly; the art and its rect share an aspect, so the width sets the scale.
    m.cw, m.ch = x2 - m.cx, y2 - m.cy
    m.scale = m.cw / m.aw
    return true
end

-- Where a zone's land is: the middle of its pieces, weighted by size (its label goes there).
local function middle(z)
    local sx, sy, sw = 0, 0, 0
    for _, p in ipairs(z.pieces or {}) do
        local a = p.w * p.h
        sx, sy, sw = sx + (p.x + p.w / 2) * a, sy + (p.y + p.h / 2) * a, sw + a
    end
    if sw == 0 then return z.cx + z.cw / 2, z.cy + z.ch / 2 end
    return z.cx + sx / sw * z.scale, z.cy + sy / sw * z.scale
end

local function label(z)
    local fs = E.text(labelLayer, "display", z.kind == "city" and 11 or 13, C.text, { layer = "OVERLAY" })
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetShadowOffset(1, -1)
    fs:SetText(z.name)
    fs:Hide()
    local range = M.levels(z.id)
    if range then
        fs.levels = E.text(labelLayer, "regular", 10, C.muted, { layer = "OVERLAY" })
        fs.levels:SetShadowColor(0, 0, 0, 1)
        fs.levels:SetShadowOffset(1, -1)
        fs.levels:SetText(range)
        fs.levels:SetPoint("TOP", fs, "BOTTOM", 0, -1)
        fs.levels:Hide()
    end
    return fs
end

-- Shows the world for `root`, built the first time (each is kept for the session). Returns it, or nil
-- when the root has no art.
function M.stitch(root)
    if world and world.root == root then return world end
    local layers = M.layers(root)
    if not layers then return nil end
    if world then
        for _, m in ipairs(world.maps) do
            m.frame:Hide()
            m.frame:ClearAllPoints()
            if m.label then m.label:Hide(); if m.label.levels then m.label.levels:Hide() end end
        end
    end
    if worlds[root] then
        world = worlds[root]
        return world
    end
    local w = { root = root, maps = {}, zones = {}, conts = {}, byID = {}, rects = {} }
    local base = layers[1]
    w.rw, w.rh = base.layerWidth, base.layerHeight
    local conts = {}
    for _, c in ipairs(children(root, CONTINENT)) do
        local l, r, t, b = M.rect(c.mapID, root)
        if l then conts[#conts + 1] = { info = c, l = l, r = r, t = t, b = b } end
    end
    local k = #conts > 0 and K or 1
    w.ux, w.uy = w.rw * k, w.rh * k
    w.cw, w.ch = w.ux, w.uy
    world = w
    worlds[root] = w

    local function add(info, kind, l, r, t, b, level)
        local m = { id = info.mapID, name = info.name or "", kind = kind, l = l, r = r, t = t, b = b }
        if not measure(m) then return nil end
        w.byID[m.id] = m
        if not level then return m end
        m.art = (M.DATA and M.DATA.art[m.id]) or call(C_Map.GetMapArtID, m.id)
        m.frame = artFrame(m, level)
        w.maps[#w.maps + 1] = m
        return m
    end

    -- The root's own art: always under everything. Continents have art of their own, but it's barely
    -- sharper than the world's and its sea doesn't match it, so they're only places (hit tests, the
    -- switch, the zone glow), not layers.
    w.base = add({ mapID = root, name = "" }, "root", 0, 1, 0, 1, 1)
    w.base.tiles = baseTiles(w.base, "BACKGROUND")
    w.base.built = true
    sea:SetShown(k > 1)

    local zones = {}
    for _, c in ipairs(conts) do
        local m = add(c.info, "continent", c.l, c.r, c.t, c.b)
        if m then
            w.conts[#w.conts + 1] = m
            m.world = worldBox(m.id)
            -- Canvas units per minimap pixel (a tile is 512 pixels across).
            if m.world and not w.street then w.street = YARDS / math.abs(m.world.Y0 - m.world.Y1) * m.cw / 512 end
        end
        for _, z in ipairs(children(c.info.mapID, ZONE)) do zones[#zones + 1] = z end
    end
    for _, z in ipairs(children(root, ZONE)) do zones[#zones + 1] = z end

    -- Zones, the small ones (cities) over the big ones.
    local placed = {}
    for _, z in ipairs(zones) do
        local l, r, t, b = rootRect(z.mapID, root)
        if l and not placed[z.mapID] then
            placed[z.mapID] = true
            placed[#placed + 1] = { info = z, l = l, r = r, t = t, b = b, area = (r - l) * (b - t) }
        end
    end
    table.sort(placed, function(a, b) return a.area > b.area end)
    for i, p in ipairs(placed) do
        local art = (M.DATA and M.DATA.art[p.info.mapID]) or call(C_Map.GetMapArtID, p.info.mapID)
        -- A zone map without pieces is a city: its base art is the city's plan.
        local hasPieces = art and M.DATA and M.DATA.pieces[art] ~= nil
        local m = add(p.info, hasPieces and "zone" or "city", p.l, p.r, p.t, p.b, #placed + 3 + i)
        if m then
            -- Every zone's base art sits under every zone's land.
            if hasPieces then
                m.under = artFrame(m, 2 + i)
                m.shade = artFrame(m, 195) -- over the street layer (190), under the glow (200)
            end
            w.zones[#w.zones + 1] = m
            m.label = label(m)
        end
    end

    -- Zoomed in till the finest art shows at about 2.5 screen pixels to each of its own.
    w.finest = w.base.scale
    for _, z in ipairs(w.zones) do w.finest = math.min(w.finest, z.scale) end
    return w
end

function M.world() return world end

-- Whether a map has a place on `root`'s world.
function M.placedOn(mapID, root) return rootRect(mapID, root) ~= nil end

-- Builds the layers the canvas holds: map frames are made on demand, the glow on top.
function M.buildStitch(frame, labels)
    canvas = frame
    labelLayer = labels
    -- The open sea, under the world's art: what shows as that art fades up close.
    sea = canvas:CreateTexture(nil, "BACKGROUND", nil, -8)
    sea:SetAllPoints()
    sea:SetColorTexture(SEA[1], SEA[2], SEA[3], 1)
    glow = CreateFrame("Frame", nil, canvas)
    glow:SetAllPoints()
    glow:SetFrameLevel(canvas:GetFrameLevel() + 200)
    M.highlight = glow:CreateTexture(nil, "OVERLAY")
    M.highlight:SetBlendMode("ADD")
    M.highlight:Hide()
    M.glowLayer = glow
end

-- Coordinates -----------------------------------------------------------------------------------------

-- A map point (x, y in 0..1 of mapID) as canvas fractions (u, t), or nil when it isn't on this world.
function M.toCanvas(mapID, x, y)
    if not (world and mapID and x and y) then return nil end
    local r = world.rects[mapID]
    if r == nil then
        local l, rr, t, b = rootRect(mapID, world.root)
        r = l and { l, rr, t, b } or false
        world.rects[mapID] = r
    end
    if not r then return nil end
    local cx, cy = toCanvas(r[1] + x * (r[2] - r[1]), r[3] + y * (r[4] - r[3]))
    return cx / world.cw, cy / world.ch
end

-- The zone (or city) under a canvas point and the point in its coordinates: mapID, x, y. Off every
-- zone: the continent under it, else the root.
function M.zoneAt(u, t)
    if not world then return nil end
    local cx, cy = u * world.cw, t * world.ch
    -- Zone rects overlap their neighbours (each zone map draws some of theirs), so the continent says
    -- whose land a point is; off its zones, the smallest rect under the point.
    for _, c in ipairs(world.conts) do
        local x, y = (cx - c.cx) / c.cw, (cy - c.cy) / c.ch
        if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            local info = call(C_Map.GetMapInfoAtPosition, c.id, x, y)
            local z = type(info) == "table" and info.mapID and world.byID[info.mapID]
            if z and z.kind ~= "continent" then
                return z.id, (cx - z.cx) / z.cw, (cy - z.cy) / z.ch
            end
        end
    end
    for i = #world.zones, 1, -1 do -- smallest first
        local z = world.zones[i]
        local x, y = (cx - z.cx) / z.cw, (cy - z.cy) / z.ch
        if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return z.id, x, y end
    end
    for _, c in ipairs(world.conts) do
        local x, y = (cx - c.cx) / c.cw, (cy - c.cy) / c.ch
        if x >= 0 and x <= 1 and y >= 0 and y <= 1 then return c.id, x, y end
    end
    return world.root, u, t
end

-- A map's rect as canvas fractions: l, r, t, b.
function M.canvasRect(mapID)
    local l, t = M.toCanvas(mapID, 0, 0)
    local r, b = M.toCanvas(mapID, 1, 1)
    if l then return l, r, t, b end
end

-- Street level -----------------------------------------------------------------------------------------
-- Past the zone art's own pixels, the game's minimap tiles (data.lua: the continents' WDTs list
-- them) are laid over the map in their place, fading in from where a zone fills the window until
-- they're the main view; the painted map shows through faintly (its town names), and unexplored land
-- keeps its shade over them. They're loaded
-- by file ID from the client, only the ones in view, from a small pool.

local STREET = 0.9      -- the tiles at their closest: the main view, the painted map a faint tint
local POOL = 160        -- tiles drawn at most (a view never needs more once they're in)
local mini              -- the layer: { frame, free = {}, shown = { key = texture } }

local function miniLayer()
    if mini then return mini end
    local f = CreateFrame("Frame", nil, canvas)
    f:SetAllPoints()
    f:SetFrameLevel(canvas:GetFrameLevel() + 190)
    mini = { frame = f, free = {}, shown = {}, count = 0 }
    return mini
end

-- Where a tile of continent c sits on the canvas: left, top, width, height.
local function tileBox(c, x, y)
    local b = c.world
    local function cu(Y) return c.cx + (b.Y0 - Y) / (b.Y0 - b.Y1) * c.cw end
    local function cv(X) return c.cy + (b.X0 - X) / (b.X0 - b.X1) * c.ch end
    local l, r = cu((32 - x) * YARDS), cu((31 - x) * YARDS)
    local t, bt = cv((32 - y) * YARDS), cv((31 - y) * YARDS)
    return l, t, r - l, bt - t
end

local function hideMini()
    if not mini then return end
    for key, tex in pairs(mini.shown) do
        tex:Hide()
        tex:ClearAllPoints()
        mini.free[#mini.free + 1] = tex
        mini.shown[key] = nil
    end
    mini.frame:Hide()
end

-- The tiles under the view box (canvas units), at `alpha`.
local function showMini(x0, x1, y0, y1, s, alpha)
    if not (M.MINIMAP and alpha > 0.005) then return hideMini() end
    local layer = miniLayer()
    local want, n = {}, 0
    for _, c in ipairs(world.conts) do
        local b, tiles = c.world, c.world and M.MINIMAP[c.world.map]
        if tiles then
            -- The view in world yards, then in tile indices.
            local Ya = b.Y0 - (x0 - c.cx) / c.cw * (b.Y0 - b.Y1)
            local Yb = b.Y0 - (x1 - c.cx) / c.cw * (b.Y0 - b.Y1)
            local Xa = b.X0 - (y0 - c.cy) / c.ch * (b.X0 - b.X1)
            local Xb = b.X0 - (y1 - c.cy) / c.ch * (b.X0 - b.X1)
            local tx0, tx1 = math.max(0, math.floor(32 - Ya / YARDS)), math.min(63, math.floor(32 - Yb / YARDS))
            local ty0, ty1 = math.max(0, math.floor(32 - Xa / YARDS)), math.min(63, math.floor(32 - Xb / YARDS))
            if (tx1 - tx0 + 1) * (ty1 - ty0 + 1) <= POOL then
                for tx = tx0, tx1 do
                    for ty = ty0, ty1 do
                        local file = tiles[tx * 64 + ty]
                        if file and n < POOL then
                            n = n + 1
                            want[b.map .. ":" .. tx * 64 + ty] = { c, tx, ty, file }
                        end
                    end
                end
            end
        end
    end
    for key, tex in pairs(layer.shown) do
        if not want[key] then
            tex:Hide()
            tex:ClearAllPoints()
            layer.free[#layer.free + 1] = tex
            layer.shown[key] = nil
        end
    end
    for key, t in pairs(want) do
        if not layer.shown[key] then
            local tex = table.remove(layer.free) or layer.frame:CreateTexture(nil, "ARTWORK")
            local l, top, w, h = tileBox(t[1], t[2], t[3])
            tex:SetTexture(t[4], nil, nil, "TRILINEAR")
            tex:SetPoint("TOPLEFT", layer.frame, "TOPLEFT", l, -top)
            tex:SetSize(w, h)
            tex:Show()
            layer.shown[key] = tex
        end
    end
    layer.frame:SetAlpha(alpha)
    layer.frame:Show()
end

-- A continent's corners in world yards (x north, y west), from the client: the minimap tiles hang on it.
worldBox = function(id)
    if not (CreateVector2D and C_Map.GetWorldPosFromMapPos) then return nil end
    local map, a = call(C_Map.GetWorldPosFromMapPos, id, CreateVector2D(0, 0))
    local _, b = call(C_Map.GetWorldPosFromMapPos, id, CreateVector2D(1, 1))
    if not (usable(map) and type(a) == "table" and type(b) == "table" and a.GetXY and b.GetXY) then return nil end
    local X0, Y0 = a:GetXY()
    local X1, Y1 = b:GetXY()
    if not (usable(X0) and usable(Y0) and usable(X1) and usable(Y1)) or X0 == X1 or Y0 == Y1 then return nil end
    return { map = map, X0 = X0, Y0 = Y0, X1 = X1, Y1 = Y1 }
end

-- The view -------------------------------------------------------------------------------------------

local function hideLabel(fs)
    fs:Hide()
    if fs.levels then fs.levels:Hide() end
end

-- Names already placed this view, as screen boxes; a name that would overlap one is left out (the
-- bigger zones and yours go first).
local taken = {}
local function free(x, y, w, h)
    for _, b in ipairs(taken) do
        if x < b[1] + b[3] and b[1] < x + w and y < b[2] + b[4] and b[2] < y + h then return false end
    end
    taken[#taken + 1] = { x, y, w, h }
    return true
end

local function zoneLabel(z, s, v, alpha)
    local fs = z.label
    if not fs then return end
    local width = z.cw * s
    local a = alpha * ramp(width, LABEL_IN[1], LABEL_IN[2]) * (1 - ramp(width, LABEL_OUT[1], LABEL_OUT[2]))
    if a <= 0.01 then return hideLabel(fs) end
    if not z.mx then z.mx, z.my = middle(z) end
    local x, y = M.V.toScreen(v, z.mx / world.cw, z.my / world.ch)
    local w, h = (fs:GetStringWidth() or 60) + 8, fs.levels and 30 or 18
    if not free(x - w / 2, y - 9, w, h) then return hideLabel(fs) end
    fs:ClearAllPoints()
    fs:SetPoint("CENTER", labelLayer, "TOPLEFT", x, -y)
    local c = z.id == M.myZone and C.gold or (z.kind == "city" and C.goldSoft or C.text)
    fs:SetTextColor(c[1], c[2], c[3], a)
    fs:Show()
    if fs.levels then
        fs.levels:SetAlpha(a)
        fs.levels:Show()
    end
end

-- Every view change: each layer's fade, which zones are in view (and loaded), and the labels.
function M.stitchView(v)
    if not world then return end
    local s = M.V.scale(v)
    -- The view's box in canvas units, with a margin so zones load a little before they come in.
    local hw, hh = v.w / 2 / s, v.h / 2 / s
    local cx, cy = v.cu * world.cw, v.cv * world.ch
    local mx, my = hw * (1 + 2 * MARGIN), hh * (1 + 2 * MARGIN)
    local x0, x1, y0, y1 = cx - mx, cx + mx, cy - my, cy + my
    local function inView(m) return m.cx < x1 and m.cx + m.cw > x0 and m.cy < y1 and m.cy + m.ch > y0 end

    -- The world's art gets coarse up close and its lettering shows through the sea between zones: it
    -- fades over the sea's colour as it's magnified past 2x.
    place(world.base, 1 - WORLD_FADE * ramp(s * world.base.scale, 2, 5))
    local labels = M.db.layers.labels
    for _, z in ipairs(world.zones) do
        local fade = z.kind == "city" and FADE.city or FADE.zone
        local a = ramp(s * z.scale, fade[1], fade[2])
        place(z, inView(z) and a or 0)
    end
    -- Names: yours first, then the biggest zones, each only where it fits.
    taken = {}
    local mine = M.myZone and world.byID[M.myZone]
    if mine and mine.label and labels and inView(mine) then zoneLabel(mine, s, v, 1) end
    for _, z in ipairs(world.zones) do
        if z.label and z ~= mine then
            if labels and inView(z) then zoneLabel(z, s, v, 1) else hideLabel(z.label) end
        end
    end
    if mine and mine.label and not (labels and inView(mine)) then hideLabel(mine.label) end
    -- Street level: the minimap tiles come in as the zone art's own pixels run out.
    local street = world.street and M.db.layers.street and STREET * ramp(s * world.street, 0.3, 1) or 0
    if street > 0.005 then showMini(x0, x1, y0, y1, s, street) else hideMini() end
    if street ~= world.streetAlpha then
        world.streetAlpha = street
        for _, z in ipairs(world.zones) do
            if z.shade and z.frame:IsShown() then z.shade:SetAlpha(z.frame:GetAlpha() * street) end
        end
    end
    -- The zone glow belongs to the zoomed-out map; it fades as zones fill the view.
    M.glowAlpha = 1 - ramp(s * (world.zones[1] and world.zones[1].scale or 1), 0.3, 0.6)
end

-- The fog changed (explored a piece, or the option): repaint the zones built so far.
function M.refreshFog()
    if not world then return end
    for _, z in ipairs(world.zones) do
        if z.built and z.pieces then
            local fresh = piecesOf(z)
            local byKey = {}
            for _, p in ipairs(fresh) do byKey[p.files[1]] = p end
            for _, p in ipairs(z.pieces) do
                local now = byKey[p.files[1]]
                p.explored = now and now.explored or false
                paintPiece(z, p)
            end
        end
    end
end

-- Lights the zone under (u, t) in gold, as the game does on its continent maps: the continent's own
-- highlight art for the zone, placed on the canvas. `strength` scales it (a quest's zone pulses).
function M.lightAt(u, t, strength)
    local hl = M.highlight
    if not world or (strength or 1) <= 0.01 then return hl:Hide() end
    local cx, cy = u * world.cw, t * world.ch
    for _, c in ipairs(world.conts) do
        local x, y = (cx - c.cx) / c.cw, (cy - c.cy) / c.ch
        if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            local file, _, tx, ty, w, h, sx, sy = call(C_Map.GetMapHighlightInfoAtPosition, c.id, x, y)
            local ok = usable(file) and tonumber(file) and file > 0 and tonumber(w) and tonumber(h) and w > 0 and h > 0
                and tonumber(tx) and tonumber(ty) and tonumber(sx) and tonumber(sy)
            if ok then
                hl:SetTexture(file, nil, nil, "TRILINEAR")
                hl:SetTexCoord(0, tx, 0, ty)
                hl:ClearAllPoints()
                hl:SetPoint("TOPLEFT", glow, "TOPLEFT", c.cx + sx * c.cw, -(c.cy + sy * c.ch))
                hl:SetSize(w * c.cw, h * c.ch)
                hl:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.45 * (strength or 1))
                hl:Show()
                return
            end
        end
    end
    hl:Hide()
end

-- The continents (and the world), for the continent switch: { id, name, l, r, t, b } in canvas fractions.
function M.continents()
    local out = {}
    if not world then return out end
    for _, c in ipairs(world.conts) do
        out[#out + 1] = { id = c.id, name = c.name, l = c.cx / world.cw, r = (c.cx + c.cw) / world.cw,
            t = c.cy / world.ch, b = (c.cy + c.ch) / world.ch }
    end
    table.sort(out, function(a, b) return a.l < b.l end)
    return out
end
