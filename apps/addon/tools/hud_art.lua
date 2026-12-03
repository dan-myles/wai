-- Generates the HUD's own art: white 32-bit TGAs (tinted in game, so the shading is in the
-- brightness and alpha), drawn with 4x4 supersampling.
-- Usage (from apps/addon): luajit tools/hud_art.lua
--   media/vital.tga        256x64 status bar fill for health and power: a bright lip along the top,
--                          a glossy upper half, a deeper lower half and a soft dark foot.
--   media/frame.tga        128x128 portrait frame: a bevelled outer ring (lit from above), a dark
--                          channel, and a fine inner bead.
--   hud/maps/media/rim.tga 512x512 minimap rim: the same bevelled ring with a dark channel and
--                          small diamond marks at north, east, south and west.

local function byte(n) return string.char(math.max(0, math.min(255, math.floor(n + 0.5)))) end
local function short(n) return string.char(n % 256, math.floor(n / 256)) end

-- pixel(x, y) -> brightness 0-1, alpha 0-1 (at the pixel's centre in 0..w, 0..h, y down).
local function write(path, w, h, pixel, samples)
    samples = samples or 4
    local f = assert(io.open(path, "wb"))
    f:write(string.char(0, 0, 2), string.rep("\0", 5), short(0), short(0), short(w), short(h), string.char(32, 0x28))
    local rows = {}
    for y = 0, h - 1 do
        local row = {}
        for x = 0, w - 1 do
            local lum, a = 0, 0
            for sy = 0, samples - 1 do
                for sx = 0, samples - 1 do
                    local l, al = pixel(x + (sx + 0.5) / samples, y + (sy + 0.5) / samples)
                    lum, a = lum + l * al, a + al
                end
            end
            local n = samples * samples
            local v = a > 0 and lum / a or 0
            row[#row + 1] = byte(v * 255) .. byte(v * 255) .. byte(v * 255) .. byte(a / n * 255)
        end
        rows[#rows + 1] = table.concat(row)
    end
    f:write(table.concat(rows))
    f:close()
end

local function smooth(e0, e1, x)
    local t = math.max(0, math.min(1, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)
end
local function mix(a, b, t) return a + (b - a) * t end

-- The bar: brightness by height only.
write("media/vital.tga", 256, 64, function(_, y)
    local t = y / 64
    local v
    if t < 0.06 then v = mix(1.0, 0.94, t / 0.06) -- the lip
    elseif t < 0.5 then v = mix(0.94, 0.82, (t - 0.06) / 0.44) -- glossy top half
    elseif t < 0.54 then v = mix(0.82, 0.68, (t - 0.5) / 0.04) -- the break
    else v = mix(0.68, 0.5, (t - 0.54) / 0.46) end -- deeper lower half
    if t > 0.9 then v = v * mix(1, 0.75, (t - 0.9) / 0.1) end -- dark foot
    return v, 1
end, 1)

-- A ring with a bevel: bright on top, darker below; `r` in 0..1 of the radius.
local function ring(cx, cy, R, inner, outer, light)
    return function(x, y)
        local dx, dy = x - cx, y - cy
        local r = math.sqrt(dx * dx + dy * dy) / R
        if r < inner or r > outer then return nil end
        local mid = (inner + outer) / 2
        local across = (r - inner) / (outer - inner) -- 0 inner edge, 1 outer edge
        local up = -dy / (R * r + 1e-6) -- 1 at the top, -1 at the bottom
        local bevel = 0.5 + 0.5 * math.cos((across - 0.35) * math.pi) -- a rounded profile
        local v = (light or 0.78) + 0.24 * up + 0.22 * (bevel - 0.5)
        local edge = math.min(r - inner, outer - r) * R
        local a = math.min(1, edge * 1.2 + 0.4)
        local _ = mid
        return math.max(0.2, math.min(1, v)), a
    end
end

-- The portrait frame (128): outer bevelled ring 0.86-1.0, dark channel 0.80-0.86, fine bead 0.76-0.80.
do
    local S = 128
    local c = S / 2
    local outerRing = ring(c, c, c, 0.86, 0.995)
    local bead = ring(c, c, c, 0.755, 0.80, 0.9)
    write("media/frame.tga", S, S, function(x, y)
        local v, a = outerRing(x, y)
        if v then return v, a end
        local dx, dy = x - c, y - c
        local r = math.sqrt(dx * dx + dy * dy) / c
        if r >= 0.80 and r < 0.86 then return 0.12, 1 end -- the channel (tints to a dark gold)
        v, a = bead(x, y)
        if v then return v, a end
        return 0, 0
    end)
end

-- The minimap rim (512): map edge at 0.88 of the radius. A dark channel 0.88-0.905, the bevelled
-- ring 0.905-0.965, and diamond marks at the four compass points reaching to the edge.
do
    local S = 512
    local c = S / 2
    local band = ring(c, c, c, 0.905, 0.965)
    local function diamond(x, y)
        local dx, dy = x - c, y - c
        local r = math.sqrt(dx * dx + dy * dy) / c
        if r < 0.9 or r > 1.0 then return false end
        local a = math.atan2(dy, dx)
        for k = 0, 3 do
            local d = math.abs(((a - k * math.pi / 2) + math.pi) % (2 * math.pi) - math.pi)
            -- Narrow towards both ends: widest across the ring's middle.
            local half = 0.035 * (1 - math.abs(r - 0.95) / 0.05)
            if d < half then return true end
        end
        return false
    end
    write("hud/maps/media/rim.tga", S, S, function(x, y)
        if diamond(x, y) then
            local up = -(y - c) / c
            return 0.85 + 0.15 * up, 1
        end
        local v, a = band(x, y)
        if v then return v, a end
        local dx, dy = x - c, y - c
        local r = math.sqrt(dx * dx + dy * dy) / c
        if r >= 0.875 and r < 0.905 then return 0.1, 1 end -- the channel against the map's edge
        return 0, 0
    end, 2)
end

print("wrote media/vital.tga, media/frame.tga, hud/maps/media/rim.tga")
