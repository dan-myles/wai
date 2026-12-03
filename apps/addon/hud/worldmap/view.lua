-- The map's view maths, pure so the tests can drive it: which part of the map the viewport shows, where
-- a map point lands on screen, and how zoom and pan move that.
--
-- A view: w, h (the viewport in UI units), cw, ch (the canvas: the map art's size), zoom (1 = the whole
-- map covers the viewport), cu, cv (the map point at the viewport's centre, 0..1), min, max (zoom limits). Screen
-- points are from the viewport's top left with y down, like map coordinates.

local _, ns = ...
local M = ns.E.modules.worldmap
local V = {}
M.V = V

local RATE = 12 -- how fast animations close the gap: about 90% in 0.2s

function V.new(w, h, cw, ch, max)
    return { w = w, h = h, cw = cw, ch = ch, zoom = 1, cu = 0.5, cv = 0.5, min = 1, max = max or 6 }
end

-- UI units per canvas unit at `zoom`; at zoom 1 the map covers the viewport (no bars at the sides:
-- the map's edges past the viewport's shape are cut instead).
function V.scale(v, zoom)
    return math.max(v.w / v.cw, v.h / v.ch) * (zoom or v.zoom)
end

function V.toScreen(v, u, t)
    local s = V.scale(v)
    return v.w / 2 + (u - v.cu) * v.cw * s, v.h / 2 + (t - v.cv) * v.ch * s
end

function V.toMap(v, x, y)
    local s = V.scale(v)
    return v.cu + (x - v.w / 2) / (v.cw * s), v.cv + (y - v.h / 2) / (v.ch * s)
end

-- On an axis the map doesn't fill it stays centred; otherwise its edge can't come inside the viewport.
local function axis(c, half)
    if half >= 0.5 then return 0.5 end
    return math.max(half, math.min(1 - half, c))
end

function V.clamp(v, zoom, cu, cv)
    zoom = math.max(v.min, math.min(v.max, zoom))
    local s = V.scale(v, zoom)
    return zoom, axis(cu, v.w / 2 / (v.cw * s)), axis(cv, v.h / 2 / (v.ch * s))
end

-- The centre at `zoom` that keeps map point (u, t) under screen point (x, y).
function V.anchor(v, zoom, u, t, x, y)
    local s = V.scale(v, zoom)
    return u - (x - v.w / 2) / (v.cw * s), t - (y - v.h / 2) / (v.ch * s)
end

-- Zoom about screen point (x, y), the point under the cursor staying put: the clamped zoom and centre.
function V.zoomAt(v, zoom, x, y)
    local u, t = V.toMap(v, x, y)
    zoom = math.max(v.min, math.min(v.max, zoom))
    local cu, cv = V.anchor(v, zoom, u, t, x, y)
    return V.clamp(v, zoom, cu, cv)
end

-- A drag of (dx, dy) screen units: the map follows the cursor.
function V.pan(v, dx, dy)
    local s = V.scale(v)
    return V.clamp(v, v.zoom, v.cu - dx / (v.cw * s), v.cv - dy / (v.ch * s))
end

-- The zoom and centre that frame a rectangle of the map (0..1 edges), with a little room around it.
function V.frame(v, l, r, t, b)
    local fit = V.scale(v, 1)
    local across = v.w / (v.cw * fit) / math.max(r - l, 1e-3)
    local down = v.h / (v.ch * fit) / math.max(b - t, 1e-3)
    return V.clamp(v, math.min(across, down) * 0.9, (l + r) / 2, (t + b) / 2)
end

-- One frame of animation towards `goal` ({ zoom, cu, cv, anchor? }). Zoom eases in log space so every
-- step feels the same size; with an anchor (a wheel zoom) the centre is solved from it each frame, so the
-- point under the cursor stays under it the whole way. Returns true once it has arrived.
function V.step(v, goal, dt)
    local k = 1 - math.exp(-RATE * dt)
    local lz = math.log(v.zoom)
    lz = lz + (math.log(goal.zoom) - lz) * k
    local zoom, cu, cv = math.exp(lz), nil, nil
    local a = goal.anchor
    if a then
        cu, cv = V.anchor(v, zoom, a.u, a.t, a.x, a.y)
    else
        cu, cv = v.cu + (goal.cu - v.cu) * k, v.cv + (goal.cv - v.cv) * k
    end
    zoom, cu, cv = V.clamp(v, zoom, cu, cv)
    -- Close enough when under a tenth of a pixel from the goal on screen.
    local s = V.scale(v, zoom)
    local near = math.abs(math.log(goal.zoom) - math.log(zoom)) < 1e-3
        and math.abs(goal.cu - cu) * v.cw * s < 0.1 and math.abs(goal.cv - cv) * v.ch * s < 0.1
    if near then zoom, cu, cv = goal.zoom, goal.cu, goal.cv end
    v.zoom, v.cu, v.cv = zoom, cu, cv
    return near
end
