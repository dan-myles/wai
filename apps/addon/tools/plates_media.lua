-- Generates the nameplate textures in hud/plates/media/ (white, tinted in game, like media/*.tga).
-- Usage (from apps/addon): luajit tools/plates_media.lua
-- New textures only load after a full client restart, so regenerate before a release, not live.
local SIZE, SAMPLES = 32, 4

-- 32-bit uncompressed TGA, top-left origin (descriptor 0x28), the same header as media/*.tga.
local function write(path, inside)
  local out = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, SIZE % 256, math.floor(SIZE / 256), SIZE % 256, math.floor(SIZE / 256), 32, 0x28) }
  for y = 0, SIZE - 1 do
    for x = 0, SIZE - 1 do
      -- Supersample each pixel so the edges stay smooth when the client scales them down.
      local hits = 0
      for sy = 0, SAMPLES - 1 do
        for sx = 0, SAMPLES - 1 do
          if inside(x + (sx + 0.5) / SAMPLES, y + (sy + 0.5) / SAMPLES) then hits = hits + 1 end
        end
      end
      local a = math.floor(hits / (SAMPLES * SAMPLES) * 255 + 0.5)
      out[#out + 1] = string.char(255, 255, 255, a)
    end
  end
  local f = assert(io.open(path, "wb"))
  f:write(table.concat(out))
  f:close()
  print("wrote " .. path)
end

-- A solid arrowhead pointing right (the target's side arrows; the right one is mirrored in game).
local function arrow(x, y)
  local tipX, baseX, top, bottom = 27, 7, 5, 27
  if x < baseX or x > tipX then return false end
  local half = (bottom - top) / 2 * (tipX - x) / (tipX - baseX)
  return math.abs(y - 16) <= half
end

-- A heater shield: flat top with rounded shoulders, tapering to a point (uninterruptible casts).
local function shield(x, y)
  local cx = 16
  if y < 4 or y > 29 then return false end
  if y < 16 then
    local half = 10
    if y < 7 then half = 10 - (7 - y) * 0.8 end
    return math.abs(x - cx) <= half
  end
  local t = (y - 16) / 13
  return math.abs(x - cx) <= 10 * (1 - t ^ 1.7)
end

local dir = (arg and arg[1]) or "hud/plates/media"
os.execute('mkdir -p "' .. dir .. '"')
write(dir .. "/arrow.tga", arrow)
write(dir .. "/shield.tga", shield)
