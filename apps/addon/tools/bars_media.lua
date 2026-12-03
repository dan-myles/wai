-- Generates the glyphs for wai's micro menu and bag bar (hud/bars/menu.lua): white 64px silhouettes
-- in 32-bit TGAs (tinted in game), drawn from signed distance fields so they stay clean at 16px.
-- Usage (from apps/addon): luajit tools/bars_media.lua
local SIZE = 64
local OUT = (arg and arg[1]) or "hud/bars/media/"

local function byte(n) return string.char(n % 256) end
local function short(n) return byte(n) .. byte(math.floor(n / 256)) end

local function write(path, shape)
  local f = assert(io.open(path, "wb"))
  f:write(byte(0), byte(0), byte(2), string.rep(byte(0), 5), short(0), short(0), short(SIZE), short(SIZE), byte(32), byte(0x28))
  local rows = {}
  for y = 0, SIZE - 1 do
    local row = {}
    for x = 0, SIZE - 1 do
      -- 4x4 supersampling of the field's sign gives smooth edges.
      local cover = 0
      for sy = 0, 3 do
        for sx = 0, 3 do
          if shape(x + (sx + 0.5) / 4, y + (sy + 0.5) / 4) <= 0 then cover = cover + 1 end
        end
      end
      row[#row + 1] = "\255\255\255" .. byte(math.floor(cover / 16 * 255 + 0.5))
    end
    rows[#rows + 1] = table.concat(row)
  end
  f:write(table.concat(rows))
  f:close()
end

-- Fields: negative inside. y grows downwards, like the image.
local function circle(cx, cy, r) return function(x, y) return math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) - r end end
local function ellipse(cx, cy, rx, ry) return function(x, y) return (math.sqrt(((x - cx) / rx) ^ 2 + ((y - cy) / ry) ^ 2) - 1) * math.min(rx, ry) end end
local function box(x0, y0, x1, y1, r)
  r = r or 0
  local cx, cy, hx, hy = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2 - r, (y1 - y0) / 2 - r
  return function(x, y)
    local dx, dy = math.abs(x - cx) - hx, math.abs(y - cy) - hy
    return math.sqrt(math.max(dx, 0) ^ 2 + math.max(dy, 0) ^ 2) + math.min(math.max(dx, dy), 0) - r
  end
end
local function capsule(ax, ay, bx, by, r)
  return function(x, y)
    local px, py, vx, vy = x - ax, y - ay, bx - ax, by - ay
    local t = math.max(0, math.min(1, (px * vx + py * vy) / (vx * vx + vy * vy)))
    return math.sqrt((px - vx * t) ^ 2 + (py - vy * t) ^ 2) - r
  end
end
local function ring(cx, cy, r, w) local c = circle(cx, cy, r); return function(x, y) return math.abs(c(x, y)) - w / 2 end end
local function poly(pts)
  return function(x, y)
    local d, inside = math.huge, false
    local n = #pts
    for i = 1, n do
      local a, b = pts[i], pts[i % n + 1]
      local vx, vy, px, py = b[1] - a[1], b[2] - a[2], x - a[1], y - a[2]
      local t = math.max(0, math.min(1, (px * vx + py * vy) / (vx * vx + vy * vy)))
      d = math.min(d, math.sqrt((px - vx * t) ^ 2 + (py - vy * t) ^ 2))
      if (a[2] > y) ~= (b[2] > y) and x < a[1] + (y - a[2]) * vx / vy then inside = not inside end
    end
    return inside and -d or d
  end
end
local function union(...) local fs = { ... }; return function(x, y) local d = math.huge; for _, f in ipairs(fs) do d = math.min(d, f(x, y)) end return d end end
local function cut(a, b) return function(x, y) return math.max(a(x, y), -b(x, y)) end end
local function clipBelow(f, yMax) return function(x, y) return math.max(f(x, y), y - yMax) end end

local function star(cx, cy, outer, inner, points, rot)
  local pts = {}
  for i = 0, points * 2 - 1 do
    local r = i % 2 == 0 and outer or inner
    local a = (rot or -math.pi / 2) + i * math.pi / points
    pts[#pts + 1] = { cx + math.cos(a) * r, cy + math.sin(a) * r }
  end
  return poly(pts)
end

local function person(cx, top, s)
  s = s or 1
  return union(circle(cx, top + 10 * s, 9.5 * s), clipBelow(ellipse(cx, top + 41 * s, 19 * s, 19 * s), top + 41 * s))
end

local glyphs = {
  -- Character: a head and shoulders.
  character = person(32, 8),
  -- Spellbook: a closed book with a spark cut out of its cover.
  spellbook = cut(union(box(15, 8, 50, 52, 4), box(13, 48, 50, 57, 3)), union(star(33, 29, 11, 3.2, 4), box(15, 50.5, 48, 53.5))),
  -- Talents: a five-pointed star.
  talents = star(32, 34, 26, 11, 5),
  -- Quests: the exclamation mark.
  quests = union(capsule(32, 10, 32, 38, 5.5), circle(32, 51, 5.5)),
  -- Social: two people, one behind the other.
  social = union(cut(person(40, 6, 0.85), person(26, 12, 1.0 + 0.18)), person(26, 12, 1.0)),
  -- Map: a folded map with two creases.
  map = cut(poly({ { 8, 14 }, { 23, 8 }, { 41, 14 }, { 56, 8 }, { 56, 50 }, { 41, 56 }, { 23, 50 }, { 8, 56 } }), union(capsule(23, 10, 23, 48, 1.3), capsule(41, 16, 41, 54, 1.3))),
  -- Main menu: three bars.
  menu = union(capsule(14, 18, 50, 18, 3.6), capsule(14, 32, 50, 32, 3.6), capsule(14, 46, 50, 46, 3.6)),
  -- Gear: a heater shield with a chevron cut across it.
  gear = cut(poly({ { 12, 10 }, { 52, 10 }, { 52, 30 }, { 46, 44 }, { 32, 56 }, { 18, 44 }, { 12, 30 } }),
    poly({ { 20, 24 }, { 32, 34 }, { 44, 24 }, { 44, 30.5 }, { 32, 40.5 }, { 20, 30.5 } })),
  -- Bags: a satchel with a handle, a flap seam and a clasp.
  bag = cut(union(poly({ { 15, 24 }, { 49, 24 }, { 55, 56 }, { 9, 56 } }), box(9, 46, 55, 57, 4), clipBelow(ring(32, 24, 9, 4.5), 24)),
    union(capsule(13, 35, 51, 35, 1.4), ring(32, 41, 3.4, 1.6))),
}

for name, shape in pairs(glyphs) do write(OUT .. name .. ".tga", shape) end
print("wrote bar glyphs to " .. OUT)
