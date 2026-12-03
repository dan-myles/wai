-- Generates the gear window's glyphs (hud/gear/*.lua): white 64px silhouettes in 32-bit TGAs, tinted
-- in game, drawn from signed distance fields so they stay clean at 12px.
-- Usage (from apps/addon): luajit tools/gear_media.lua
local SIZE = 64
local OUT = (arg and arg[1]) or "hud/gear/media/"

local function byte(n) return string.char(n % 256) end
local function short(n) return byte(n) .. byte(math.floor(n / 256)) end

local function write(path, shape)
  local f = assert(io.open(path, "wb"))
  f:write(byte(0), byte(0), byte(2), string.rep(byte(0), 5), short(0), short(0), short(SIZE), short(SIZE), byte(32), byte(0x28))
  local rows = {}
  for y = 0, SIZE - 1 do
    local row = {}
    for x = 0, SIZE - 1 do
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
local function capsule(ax, ay, bx, by, r)
  return function(x, y)
    local px, py, vx, vy = x - ax, y - ay, bx - ax, by - ay
    local t = math.max(0, math.min(1, (px * vx + py * vy) / (vx * vx + vy * vy)))
    return math.sqrt((px - vx * t) ^ 2 + (py - vy * t) ^ 2) - r
  end
end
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
local function outline(f, w) return function(x, y) return math.abs(f(x, y)) - w / 2 end end
local function round(f, r) return function(x, y) return f(x, y) - r end end

local function star(cx, cy, outer, inner)
  local pts = {}
  for i = 0, 9 do
    local r = i % 2 == 0 and outer or inner
    local a = -math.pi / 2 + i * math.pi / 5
    pts[#pts + 1] = { cx + math.cos(a) * r, cy + math.sin(a) * r }
  end
  return poly(pts)
end

local glyphs = {
  -- The wishlist star, filled and as an outline (not wished yet).
  star = round(star(32, 34, 25, 10.5), 2),
  starline = outline(round(star(32, 34, 23, 9.5), 2), 4.5),
  -- Owned: a tick.
  check = union(capsule(14, 34, 26, 46, 4.5), capsule(26, 46, 50, 20, 4.5)),
  -- Hidden: a circle with a bar through it.
  hide = union(outline(circle(32, 32, 21), 6), capsule(18, 46, 46, 18, 3)),
  -- Chevrons for steppers and pickers, one per direction (no rotation needed).
  chevron = union(capsule(24, 16, 40, 32, 4.5), capsule(40, 32, 24, 48, 4.5)),
  chevronleft = union(capsule(40, 16, 24, 32, 4.5), capsule(24, 32, 40, 48, 4.5)),
  chevrondown = union(capsule(16, 24, 32, 40, 4.5), capsule(32, 40, 48, 24, 4.5)),
}

for name, shape in pairs(glyphs) do write(OUT .. name .. ".tga", shape) end
print("wrote gear glyphs to " .. OUT)
