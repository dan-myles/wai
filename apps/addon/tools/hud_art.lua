-- Generates the HUD's own art: white 32-bit TGAs (tinted in game, so the shading is in the
-- brightness and alpha), drawn with 4x4 supersampling.
-- Usage (from apps/addon): luajit tools/hud_art.lua
--   media/vital.tga        256x64 status bar fill for health and power: a bright lip along the top,
--                          a glossy upper half, a deeper lower half and a soft dark foot.
--   media/frame.tga        128x128 portrait frame: a bevelled outer ring (lit from above), a dark
--                          channel, and a fine inner bead.
--   hud/maps/media/rim.tga 512x512 minimap rim: the same bevelled ring with a dark channel and
--                          small diamond marks at north, east, south and west.
--   media/orb.tga          256x256 the health orb's liquid: a disc lit from the upper left, deeper
--                          towards the rim, with a brighter meniscus band near the top.
--   media/gloss.tga        256x256 the orb's glass: a soft specular crescent at the upper left and a
--                          faint rim light at the bottom, alpha only.
--   media/square.tga       128x128 square portrait frame: a bevelled gold border with chamfered
--                          corners and a dark inner line, for the animated 3D portraits.
--   media/wing.tga         128x128 the elite wing that wraps a target's portrait: bevelled feathers
--                          fanning up and out from the portrait's left, a curled spine along them.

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

-- The orb's liquid (256): brightness falls off from a light source at the upper left.
do
    local S = 256
    local c = S / 2
    write("media/orb.tga", S, S, function(x, y)
        local dx, dy = (x - c) / c, (y - c) / c
        local r = math.sqrt(dx * dx + dy * dy)
        if r > 1 then return 0, 0 end
        local lx, ly = dx + 0.35, dy + 0.45
        local light = 1 - math.min(1, math.sqrt(lx * lx + ly * ly) / 1.5)
        local v = 0.45 + 0.55 * light
        v = v * (1 - 0.35 * smooth(0.7, 1.0, r)) -- deeper at the rim
        return v, math.min(1, (1 - r) * c * 0.5 + 0.5)
    end)
end

-- The orb's glass (256): alpha only, white.
do
    local S = 256
    local c = S / 2
    write("media/gloss.tga", S, S, function(x, y)
        local dx, dy = (x - c) / c, (y - c) / c
        local r = math.sqrt(dx * dx + dy * dy)
        if r > 0.98 then return 1, 0 end
        -- Specular: an ellipse up and left, soft edged.
        local ex, ey = (dx + 0.28) / 0.5, (dy + 0.42) / 0.3
        local e = math.sqrt(ex * ex + ey * ey)
        local spec = (1 - smooth(0.4, 1.0, e)) * 0.55
        -- Rim light along the bottom.
        local rim = smooth(0.8, 0.97, r) * smooth(0.1, 0.8, dy) * 0.35
        return 1, math.max(spec, rim)
    end)
end

-- The square portrait frame (128): border 10% wide, chamfered corners, bevel lit from above.
do
    local S = 128
    local B = 0.075 * S
    local CH = 0.12 * S
    write("media/square.tga", S, S, function(x, y)
        local ix, iy = math.min(x, S - x), math.min(y, S - y)
        -- Outside the chamfer: transparent.
        if ix + iy < CH then return 0, 0 end
        local inBorder = ix < B or iy < B or ix + iy < CH + B * 1.4
        if not inBorder then return 0, 0 end
        local d = math.min(ix, iy, (ix + iy - CH) / 1.4)
        if d > B - 1.5 then return 0.12, 1 end -- the dark inner line
        local across = d / (B - 1.5)
        local bevel = 0.5 + 0.5 * math.cos((across - 0.35) * math.pi)
        local up = 1 - y / S * 2
        local v = 0.78 + 0.2 * up + 0.22 * (bevel - 0.5)
        return math.max(0.2, math.min(1, v)), 1
    end)
end

-- The wing (128): seven feathers fanning from a pivot near the right edge, longest at the top, each
-- a tapered blade with a bevel along its length and a dark centre line; a rounded spine joins them.
do
    local S = 128
    local px, py = 100, 100 -- the pivot, behind the portrait
    local feathers = {}
    for k = 0, 6 do
        local a = math.rad(116 + k * 14) -- from up round to left
        local len = 92 - k * 7
        feathers[#feathers + 1] = { a = a, len = len, w = 9 - k * 0.6 }
    end
    write("media/wing.tga", S, S, function(x, y)
        local best, lum = nil, 0
        for _, f in ipairs(feathers) do
            local dx, dy = math.cos(f.a), -math.sin(f.a)
            local vx, vy = x - px, y - py
            local along = vx * dx + vy * dy
            if along > 6 and along < f.len then
                local across = vx * -dy + vy * dx
                local t = along / f.len
                local half = f.w * (1 - t * t) + 1.2 -- tapering to a point
                local d = math.abs(across) / half
                if d < 1 then
                    local bevel = 0.5 + 0.5 * math.cos(d * math.pi * 0.9)
                    local v = 0.55 + 0.45 * bevel - 0.18 * t
                    if d < 0.12 then v = v * 0.55 end -- the shaft
                    if not best or v > lum then best, lum = f, v end
                end
            end
        end
        local sx, sy = x - px, y - py
        local r = math.sqrt(sx * sx + sy * sy)
        if r < 14 then return 0.7 + 0.3 * (1 - r / 14), 1 end -- the spine's boss
        if best then return lum, 1 end
        return 0, 0
    end)
end

print("wrote media/vital.tga, frame.tga, orb.tga, gloss.tga, square.tga, wing.tga, hud/maps/media/rim.tga")
