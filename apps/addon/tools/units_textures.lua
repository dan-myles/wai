-- Generates the HUD ring textures for hud/units/ring.lua: white 32-bit TGAs (tinted in game), the
-- same layout as media/*.tga (uncompressed, top-left origin, 8 alpha bits).
-- Usage (from apps/addon): luajit tools/units_textures.lua
--
-- Each texture is one half (left or right) of a 512px ring square, so it's 256x512 and shows at
-- half the ring's width. A vertical StatusBar over a half reveals its arc bottom-up, which is how the
-- ring shows secret health and power: the client fills the bar, we never compute an angle.
-- The radii and angles below must match RING in hud/units/ring.lua.

local SIZE = 512
local OUT = (arg and arg[1]) or "hud/units/media/"

-- Radii as a fraction of the ring's outer radius. Angles in degrees, clockwise from 12 o'clock.
-- The ring is 180 units across round a 140 minimap (map edge at 0.778): XP hugs the map, the arcs sit
-- outside it, and the bezel (a dark band with a hairline rim) holds them as one instrument.
local ARC = { inner = 0.862, outer = 0.950, from = 200, to = 340 } -- health (left) and power (right, mirrored)
local XP = { inner = 0.797, outer = 0.832, from = 180, to = 360 } -- the thin inner ring, no gaps
local BEZEL = { inner = 0.772, outer = 0.985 } -- dark band behind XP and the arcs
local RIM = { inner = 0.978, outer = 0.992 } -- gold hairline round the outside

local function byte(n) return string.char(n % 256) end
local function short(n) return byte(n) .. byte(math.floor(n / 256)) end

local function write(path, w, h, alpha)
  local f = assert(io.open(path, "wb"))
  f:write(byte(0), byte(0), byte(2), string.rep(byte(0), 5), short(0), short(0), short(w), short(h), byte(32), byte(0x28))
  local rows = {}
  for y = 0, h - 1 do
    local row = {}
    for x = 0, w - 1 do
      row[#row + 1] = "\255\255\255" .. byte(alpha(x, y))
    end
    rows[#rows + 1] = table.concat(row)
  end
  f:write(table.concat(rows))
  f:close()
end

-- Coverage of a band of radius [inner, outer] between two angles, with round caps: the distance
-- from the pixel to the band's centre line, softened over one pixel.
local function band(spec, mirror)
  local r = SIZE / 2
  local mid = (spec.inner + spec.outer) / 2 * r
  local half = (spec.outer - spec.inner) / 2 * r
  local a0, a1 = math.rad(spec.from), math.rad(spec.to)
  local function point(a) return math.sin(a) * mid, math.cos(a) * mid end
  local x0, y0 = point(a0)
  local x1, y1 = point(a1)
  return function(px, py)
    -- Ring space: origin at the centre, y up. The left half covers x in [-r, 0].
    local x = px + 0.5 - (mirror and 0 or r)
    local y = r - (py + 0.5)
    if mirror then x = -x end
    local a = math.atan2(x, y)
    if a < 0 then a = a + 2 * math.pi end
    local d
    if a >= a0 and a <= a1 then
      d = math.abs(math.sqrt(x * x + y * y) - mid)
    else
      d = math.min(math.sqrt((x - x0) ^ 2 + (y - y0) ^ 2), math.sqrt((x - x1) ^ 2 + (y - y1) ^ 2))
    end
    local c = half - d + 0.5
    if c <= 0 then return 0 end
    if c >= 1 then return 255 end
    return math.floor(c * 255 + 0.5)
  end
end

-- A full annulus, softened over one pixel at both edges.
local function annulus(spec)
  local r = SIZE / 2
  return function(px, py)
    local x, y = px + 0.5 - r, r - (py + 0.5)
    local d = math.sqrt(x * x + y * y)
    local c = math.min(d - spec.inner * r, spec.outer * r - d) + 0.5
    if c <= 0 then return 0 end
    if c >= 1 then return 255 end
    return math.floor(c * 255 + 0.5)
  end
end

local function writeFull(path, alpha)
  local f = assert(io.open(path, "wb"))
  f:write(byte(0), byte(0), byte(2), string.rep(byte(0), 5), short(0), short(0), short(SIZE), short(SIZE), byte(32), byte(0x28))
  local rows = {}
  for y = 0, SIZE - 1 do
    local row = {}
    for x = 0, SIZE - 1 do row[#row + 1] = "\255\255\255" .. byte(alpha(x, y)) end
    rows[#rows + 1] = table.concat(row)
  end
  f:write(table.concat(rows))
  f:close()
end

writeFull(OUT .. "bezel.tga", annulus(BEZEL))
writeFull(OUT .. "rim.tga", annulus(RIM))
write(OUT .. "arc_left.tga", SIZE / 2, SIZE, band(ARC, false))
write(OUT .. "arc_right.tga", SIZE / 2, SIZE, band(ARC, true))
write(OUT .. "xp_left.tga", SIZE / 2, SIZE, band(XP, false))
write(OUT .. "xp_right.tga", SIZE / 2, SIZE, band(XP, true))
print("wrote ring textures to " .. OUT)
