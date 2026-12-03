-- Generates the loot glyphs in hud/misc/media/ (white with the shape in alpha, tinted in game, like
-- media/*.tga): the roll buttons' Need, Greed, Disenchant and Pass, drawn as clean modern glyphs
-- instead of Blizzard's dice, coin and shard art.
-- Usage (from apps/addon): luajit tools/loot_media.lua
--   need.tga        a die, tilted, its five pips cut out
--   greed.tga       two stacked coins, the front one with a groove round its face
--   disenchant.tga  a four-point sparkle and a small one beside it
--   pass.tga        an x with rounded ends
-- New textures only load after a full client restart.
local SIZE, SAMPLES = 64, 4

-- 32-bit uncompressed TGA, top-left origin (descriptor 0x28), the same header as media/*.tga.
-- inside(x, y) takes x, y in -1..1 (y down) and says whether that point is ink.
local function write(path, inside)
  local out = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, SIZE % 256, math.floor(SIZE / 256), SIZE % 256, math.floor(SIZE / 256), 32, 0x28) }
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      local hits = 0
      for sy = 0, SAMPLES - 1 do
        for sx = 0, SAMPLES - 1 do
          local u = (x + (sx + 0.5) / SAMPLES) / SIZE * 2 - 1
          local v = (y + (sy + 0.5) / SAMPLES) / SIZE * 2 - 1
          if inside(u, v) then hits = hits + 1 end
        end
      end
      out[#out + 1] = string.char(255, 255, 255, math.floor(hits / (SAMPLES * SAMPLES) * 255 + 0.5))
    end
  end
  local f = assert(io.open(path, "wb"))
  f:write(table.concat(out))
  f:close()
  print("wrote " .. path)
end

local function len(x, y) return math.sqrt(x * x + y * y) end

-- Rounded square of half-size h and corner radius r, centred on the origin.
local function rounded(x, y, h, r)
  local qx, qy = math.abs(x) - (h - r), math.abs(y) - (h - r)
  return len(math.max(qx, 0), math.max(qy, 0)) + math.min(math.max(qx, qy), 0) <= r
end

-- Distance from a point to the segment a-b.
local function segment(x, y, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local t = math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
  return len(x - ax - dx * t, y - ay - dy * t)
end

-- A die tilted a little, so it reads as thrown.
local function need(x, y)
  local a = math.rad(-14)
  local u = x * math.cos(a) - y * math.sin(a)
  local v = x * math.sin(a) + y * math.cos(a)
  if not rounded(u, v, 0.72, 0.22) then return false end
  for _, p in ipairs({ { -0.34, -0.34 }, { 0.34, -0.34 }, { 0, 0 }, { -0.34, 0.34 }, { 0.34, 0.34 } }) do
    if len(u - p[1], v - p[2]) < 0.13 then return false end
  end
  return true
end

-- Two coins, the back one peeking out top right, a clear gap between them.
local function greed(x, y)
  local fx, fy, fr = -0.16, 0.14, 0.7
  local d = len(x - fx, y - fy)
  if d <= fr then
    -- The front coin's face: a groove a little in from its rim.
    return not (d > fr * 0.62 and d < fr * 0.74)
  end
  local bx, by, br = 0.3, -0.32, 0.62
  return len(x - bx, y - by) <= br and d > fr + 0.1
end

-- A four-point sparkle (concave sides) and a small one up and right of it.
local function star(x, y, cx, cy, r)
  local u, v = math.abs(x - cx) / r, math.abs(y - cy) / r
  return math.sqrt(u) + math.sqrt(v) <= 1
end
local function disenchant(x, y)
  return star(x, y, -0.14, 0.14, 0.86) or star(x, y, 0.56, -0.56, 0.36)
end

local function pass(x, y)
  local w = 0.13
  return segment(x, y, -0.56, -0.56, 0.56, 0.56) <= w or segment(x, y, -0.56, 0.56, 0.56, -0.56) <= w
end

local dir = (arg and arg[1]) or "hud/misc/media"
os.execute('mkdir -p "' .. dir .. '"')
write(dir .. "/need.tga", need)
write(dir .. "/greed.tga", greed)
write(dir .. "/disenchant.tga", disenchant)
write(dir .. "/pass.tga", pass)
