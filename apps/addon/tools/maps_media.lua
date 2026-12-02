-- Generates the maps module's textures (hud/maps/media/*.tga). Run from apps/addon:
--   luajit tools/maps_media.lua
-- 32-bit uncompressed TGA, top-left origin, white so the game tints them.
--   mask.tga  256x256 anti-aliased disc. RGB and alpha both carry coverage, so it masks the minimap
--             whichever channel the client reads, and doubles as the hi-res backing disc / hairline ring.
--   tri.tga   32x32 downward triangle: the compass's waypoint marker.

local function write(path, w, h, cover)
    local out = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w % 256, math.floor(w / 256), h % 256, math.floor(h / 256), 32, 40) }
    for y = 0, h - 1 do
        local row = {}
        for x = 0, w - 1 do
            local a = math.floor(math.max(0, math.min(1, cover(x, y))) * 255 + 0.5)
            row[#row + 1] = string.char(a, a, a, a) -- BGRA
        end
        out[#out + 1] = table.concat(row)
    end
    local f = assert(io.open(path, "wb"))
    f:write(table.concat(out))
    f:close()
end

-- Coverage by 4x4 supersampling, so edges stay smooth when the game scales the texture.
local function sampled(w, h, inside)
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

local dir = (arg and arg[1]) or "hud/maps/media"
os.execute('mkdir -p "' .. dir .. '"')

local S = 256
write(dir .. "/mask.tga", S, S, sampled(S, S, function(x, y)
    local dx, dy = x - S / 2, y - S / 2
    return dx * dx + dy * dy <= (S / 2 - 1) ^ 2
end))

local T = 32
write(dir .. "/tri.tga", T, T, sampled(T, T, function(x, y)
    -- Apex at the bottom centre, flat edge along the top.
    local top, bottom = 4, T - 6
    if y < top or y > bottom then return false end
    local half = (bottom - y) / (bottom - top) * (T / 2 - 3)
    return math.abs(x - T / 2) <= half
end))

print("wrote " .. dir .. "/mask.tga, tri.tga")
