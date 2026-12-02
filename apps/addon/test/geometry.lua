-- Screen geometry for the client stub (test/wow.lua): resolves every frame's and region's anchor
-- chain into a rect in UIParent units, the way the client lays them out. Used by the layout renderer
-- (test/render.lua) and its overlap checks.
--
-- A rect is { l, b, r, t } (bottom-left origin, like the client). Effective scale multiplies down the
-- parent chain; sizes and anchor offsets are in a frame's own scale. A region with no anchors, or
-- anchored to something that can't be placed, has no rect (the client wouldn't draw it).
local G = {}

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
G.STRATA, G.LAYERS = STRATA, LAYERS

return function(W)
  local cache, busy = {}, {}

  function G.reset() cache, busy = {}, {} end

  local function scale(o)
    local s = 1
    while o and o ~= UIParent do
      s = s * (o.scale or 1)
      o = o.parent
    end
    return s
  end
  G.scale = scale

  local function at(r, point)
    local x = point:find("LEFT") and r[1] or point:find("RIGHT") and r[3] or (r[1] + r[3]) / 2
    local y = point:find("TOP") and r[4] or point:find("BOTTOM") and r[2] or (r[2] + r[4]) / 2
    return x, y
  end

  local function fontSize(o) return o.fontSize or (o.font and o.font.fontSize) or 12 end
  G.fontSize = fontSize

  local function plainText(o)
    local t = W.reveal(o.text)
    if type(t) == "table" then t = "" end
    t = tostring(t or "")
    return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  "))
  end
  -- Characters, not bytes: UTF-8 continuation bytes don't take space.
  local function chars(s) return #(s:gsub("[\128-\191]", "")) end
  G.chars = chars
  local function _unused()
  end
  G.plainText = plainText

  -- Friz Quadrata advances about 0.56 of its size per character, Geist a little less.
  local function textWidth(o)
    local face = (o.fontPath or (o.font and o.font.fontPath) or "")
    local k = face:find("Geist") and 0.52 or 0.56
    return chars(plainText(o)) * fontSize(o) * k
  end
  G.textWidth = textWidth

  local function fraction(bar)
    local v, lo, hi = W.reveal(bar.value), W.reveal(bar.min), W.reveal(bar.max)
    if type(v) ~= "number" or type(lo) ~= "number" or type(hi) ~= "number" or hi <= lo then return 1 end
    return math.max(0, math.min(1, (v - lo) / (hi - lo)))
  end
  G.fraction = fraction

  local rect
  -- A StatusBar's fill texture covers the filled part of the bar.
  local function fill(bar)
    local r = rect(bar)
    if not r then return nil end
    local f = fraction(bar)
    if bar.orientation == "VERTICAL" then
      local h = (r[4] - r[2]) * f
      if bar.reverseFill then return { r[1], r[4] - h, r[3], r[4] } end
      return { r[1], r[2], r[3], r[2] + h }
    end
    local w = (r[3] - r[1]) * f
    if bar.reverseFill then return { r[3] - w, r[2], r[3], r[4] } end
    return { r[1], r[2], r[1] + w, r[4] }
  end
  G.fill = fill

  local function resolve(o)
    if o == UIParent then return { 0, 0, UIParent.w, UIParent.h } end
    local p = o.parent
    if p and p.kind == "StatusBar" and p.barTex == o then return fill(p) end
    local points = o.points or {}
    -- A scroll child has no anchors: its scroll frame pins its top left, moved by the scroll offset.
    if #points == 0 and p and p.scrollChild == o then
      local pr = rect(p)
      if not pr then return nil end
      local s = scale(o)
      local top = pr[4] + (p.scroll or 0) * s
      return { pr[1], top - (o.h or 0) * s, pr[1] + (o.w or 0) * s, top }
    end
    if #points == 0 then return nil end
    local s = scale(o)
    local byPoint, order = {}, {}
    for _, args in ipairs(points) do
      local point = args[1]
      if point == "ALL" then
        local target = args[2] or p
        if not target then return nil end
        local r = rect(target)
        return r and { r[1], r[2], r[3], r[4] } or nil
      end
      local rel, relPoint, x, y
      local a2, a3 = args[2], args[3]
      if type(a2) == "number" then
        rel, relPoint, x, y = p, point, a2, a3 or 0
      elseif a2 == nil then
        rel, relPoint, x, y = p, point, 0, 0
      else
        rel = type(a2) == "string" and _G[a2] or a2
        if type(a3) == "string" then
          relPoint, x, y = a3, args[4] or 0, args[5] or 0
        elseif type(a3) == "number" then
          relPoint, x, y = point, a3, args[4] or 0
        else
          relPoint, x, y = point, 0, 0
        end
      end
      if not byPoint[point] then order[#order + 1] = point end
      byPoint[point] = { rel, relPoint, x, y }
    end
    local L, R, CX, B, T, CY
    for _, point in ipairs(order) do
      local a = byPoint[point]
      if not a[1] then return nil end
      local rr = rect(a[1])
      if not rr then return nil end
      local px, py = at(rr, a[2])
      px, py = px + a[3] * s, py + a[4] * s
      if point:find("LEFT") then L = px elseif point:find("RIGHT") then R = px else CX = px end
      if point:find("TOP") then T = py elseif point:find("BOTTOM") then B = py else CY = py end
    end
    local w, h = (o.w or 0) * s, (o.h or 0) * s
    if o.kind == "FontString" then
      if w <= 0 then w = textWidth(o) * s end
      if h <= 0 then h = fontSize(o) * 1.15 * s end
    end
    if not (L and R) then
      if L then R = L + w elseif R then L = R - w elseif CX then L, R = CX - w / 2, CX + w / 2 else return nil end
    end
    if not (B and T) then
      if B then T = B + h elseif T then B = T - h elseif CY then B, T = CY - h / 2, CY + h / 2 else return nil end
    end
    return { L, B, R, T }
  end

  function rect(o)
    if not o then return nil end
    local c = cache[o]
    if c ~= nil then return c or nil end
    if busy[o] then return nil end
    busy[o] = true
    local r = resolve(o)
    busy[o] = nil
    cache[o] = r or false
    return r
  end
  G.rect = rect

  -- Shown up the chain, and how see-through all the way up.
  function G.visible(o)
    local a = 1
    while o do
      if not o.shown then return false, 0 end
      a = a * (o.alpha or 1)
      if o == UIParent then return true, a end
      o = o.parent
    end
    return false, 0
  end

  function G.level(f)
    local l = 0
    local chain = {}
    while f and f ~= UIParent do
      chain[#chain + 1] = f
      f = f.parent
    end
    for i = #chain, 1, -1 do
      local x = chain[i]
      l = x.frameLevel or (l + 1)
    end
    return l
  end

  function G.strata(f)
    while f and f ~= UIParent do
      if f.frameStrata then return STRATA[f.frameStrata] or 3 end
      f = f.parent
    end
    return 3
  end

  function G.overlap(a, b, slack)
    slack = slack or 0
    return a[1] < b[3] - slack and b[1] < a[3] - slack and a[2] < b[4] - slack and b[2] < a[4] - slack
  end

  function G.inside(r, w, h, slack)
    slack = slack or 0.5
    return r[1] >= -slack and r[2] >= -slack and r[3] <= w + slack and r[4] <= h + slack
  end

  function G.descends(o, ancestor)
    while o do
      if o == ancestor then return true end
      o = o.parent
    end
    return false
  end

  return G
end
