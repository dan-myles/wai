-- Generates the world map's textures (hud/worldmap/media/*.tga). Run from apps/addon:
--   luajit tools/worldmap_media.lua
-- 32-bit uncompressed TGA, top-left origin, white with coverage in alpha so the game tints them.
--   marker.tga    64x64 map pin (a round head over a point): wai's waypoint and reply pins. The tip
--                 is the bottom centre, so it anchors by BOTTOM.
--   glow.tga      128x128 soft round glow: halos behind the player arrow and the waypoint.
--   vignette.tga  256x256 clear centre darkening towards the edges and corners: the map's vignette.
--   oval.tga      256x256 a soft-edged oval: the mask a city's plan is drawn through on the stitched
--                 map, so it melts into its zone's art round it.
--   feather.tga   256x256 a soft-edged rectangle: the mask a zone's base art is drawn through, so its
--                 torn paper frame melts away into its neighbours'.

local function write(path, w, h, cover)
    local out = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w % 256, math.floor(w / 256), h % 256, math.floor(h / 256), 32, 40) }
    for y = 0, h - 1 do
        local row = {}
        for x = 0, w - 1 do
            local a = math.floor(math.max(0, math.min(1, cover(x, y))) * 255 + 0.5)
            row[#row + 1] = string.char(255, 255, 255, a) -- BGRA
        end
        out[#out + 1] = table.concat(row)
    end
    local f = assert(io.open(path, "wb"))
    f:write(table.concat(out))
    f:close()
end

-- Coverage by 4x4 supersampling, so edges stay smooth when the game scales the texture.
local function sampled(inside)
    return function(x, y)
        local n = 0
        for sy = 0, 3 do
            for sx = 0, 3 do
                if inside(x + (sx + 0.5) / 4, y + (sy + 0.5) / 4) then n = n + 1 end
            end
        end
        return n / 16
    end
end

local function smooth(e0, e1, v)
    local t = math.max(0, math.min(1, (v - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)
end

local dir = (arg and arg[1]) or "hud/worldmap/media"
os.execute('mkdir -p "' .. dir .. '"')

-- Pin: a circle (centre cx, cy, radius r) joined to a tip at the bottom by its two tangent lines.
local P = 64
local cx, cy, r, tip = 32, 24, 19, 62
local d = tip - cy
local a = math.acos(r / d) -- angle from straight down to each tangent point
local t1x, t1y = cx + r * math.sin(a), cy + r * math.cos(a)
local t2x, t2y = cx - r * math.sin(a), t1y
local function side(ax, ay, bx, by, px, py) return (bx - ax) * (py - ay) - (by - ay) * (px - ax) end
write(dir .. "/marker.tga", P, P, sampled(function(x, y)
    local dx, dy = x - cx, y - cy
    if dx * dx + dy * dy <= r * r then return true end
    local s1 = side(cx, tip, t1x, t1y, x, y)
    local s2 = side(t1x, t1y, t2x, t2y, x, y)
    local s3 = side(t2x, t2y, cx, tip, x, y)
    return (s1 >= 0 and s2 >= 0 and s3 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0)
end))

local G = 128
write(dir .. "/glow.tga", G, G, function(x, y)
    local dist = math.sqrt((x + 0.5 - G / 2) ^ 2 + (y + 0.5 - G / 2) ^ 2) / (G / 2)
    return (1 - smooth(0, 1, dist)) ^ 1.6
end)

local V = 256
write(dir .. "/vignette.tga", V, V, function(x, y)
    -- Distance from the centre in a squircle, so the corners darken more than the edge midpoints.
    local u, v = math.abs((x + 0.5) / V * 2 - 1), math.abs((y + 0.5) / V * 2 - 1)
    local dist = (u ^ 4 + v ^ 4) ^ 0.25
    return smooth(0.55, 1.08, dist)
end)

local O = 256
write(dir .. "/oval.tga", O, O, function(x, y)
    local u, v = (x + 0.5) / O * 2 - 1, (y + 0.5) / O * 2 - 1
    return 1 - smooth(0.62, 0.98, math.sqrt(u * u + v * v))
end)

local F = 256
write(dir .. "/feather.tga", F, F, function(x, y)
    local u, v = (x + 0.5) / F, (y + 0.5) / F
    local edge = math.min(u, 1 - u, v, 1 - v)
    return smooth(0.03, 0.13, edge)
end)

print("wrote " .. dir .. "/marker.tga, glow.tga, vignette.tga, oval.tga, feather.tga")
