-- The character armory: wai's character screen. Your character stands in the middle of a dark,
-- lit stage as a 3D model; your gear runs down both sides and the weapons sit at its feet; your
-- stats float in the margins. Pick a piece and the camera glides to it on the model (and turns it
-- slowly); pick a weapon and the character draws it. It replaces the character sheet's look, not
-- the sheet: Blizzard's CharacterFrame still opens and closes it (C, the micro menu, ToggleCharacter,
-- Esc) and stays underneath, invisible, so nothing Blizzard owns is replaced or tainted.
--
-- Files: armory.lua (this: the module, shared helpers, motion), scene.lua (the model and its camera),
-- slots.lua (gear cards and the focus card), stats.lua (floating stat panels, the pet's card),
-- shell.lua (the screen: backdrop, header, tabs, and how it follows CharacterFrame).
-- It only shows things and runs the player's own clicks: nothing equips, uses or buys by itself.

local _, ns = ...
local E = ns.E

local A = {}
ns.armory = A

local M = E.module("armory", {
    label = "Character armory",
    order = 75,
    defaults = { spin = true, motion = true, stats = true, light = "class", closeInCombat = true },
    options = {
        { title = "Armory", rows = {
            { key = "stats", type = "toggle", label = "Floating stats",
                hint = "Your attributes, attack, spells, defences and resistances in the margins round your character." },
            { key = "spin", type = "toggle", label = "Turn the piece you pick",
                hint = "Clicking a piece of gear turns your character slowly once the camera is there." },
            { key = "motion", type = "toggle", label = "Motion",
                hint = "The camera glides between pieces, panels drift in and dust floats in the light. Off: everything cuts straight there." },
            { key = "light", type = "select", values = { { "class", "Class colour" }, { "faction", "Faction" }, { "gold", "Gold" } },
                label = "Light", hint = "The colour of the light behind your character." },
            { key = "closeInCombat", type = "toggle", label = "Close in combat",
                hint = "The armory covers the screen: close it when a fight starts." },
        } },
    },
})
A.module = M

-- The screen's frame: the header's height, the weapons row's, the margins' panels and the edge.
A.HEADER_H, A.BOTTOM_H, A.PANEL_W, A.MARGIN = 146, 104, 260, 40
A.MEDIA = "Interface\\AddOns\\wai\\hud\\worldmap\\media\\"

-- Secret first: even comparing a secret with nil can throw (FOREVER-API.md).
function A.plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

-- Calls a client function that may be missing or may throw; its results, or nothing.
local function pass(ok, ...)
    if ok then return ... end
end
function A.call(fn, ...)
    if type(fn) ~= "function" then return end
    return pass(pcall(fn, ...))
end

-- A method on a client object that may lack it.
function A.method(obj, name, ...)
    local fn = obj and obj[name]
    if type(fn) ~= "function" then return end
    return pass(pcall(fn, obj, ...))
end

function A.motion()
    return not (M.db and M.db.motion == false)
end

-- Motion ----------------------------------------------------------------------------------------------
-- Tweens the shell's OnUpdate runs: fn(p) with p eased 0..1 after `delay`, then done(). Keyed, so a
-- new tween on the same key replaces the old one (a panel drifting back out mid-drift-in).

A.tweens = {}

local function ease(p) return 1 - (1 - p) ^ 3 end
A.ease = ease

function A.tween(key, duration, fn, opts)
    opts = opts or {}
    if not A.motion() or duration <= 0 then
        fn(1)
        if opts.done then opts.done() end
        A.tweens[key] = nil
        return
    end
    A.tweens[key] = { t = -(opts.delay or 0), d = duration, fn = fn, done = opts.done }
    fn(0)
end

function A.stepTweens(dt)
    for key, tw in pairs(A.tweens) do
        tw.t = tw.t + dt
        if tw.t >= 0 then
            local p = math.min(1, tw.t / tw.d)
            tw.fn(ease(p))
            if p >= 1 then
                A.tweens[key] = nil
                if tw.done then tw.done() end
            end
        end
    end
end

-- Anchors a frame at its resting place (what A.drift slides back to).
function A.place(f, point, rel, relPoint, x, y)
    f.rest = { point, rel, relPoint, x or 0, y or 0 }
    f:ClearAllPoints()
    f:SetPoint(point, rel, relPoint, x or 0, y or 0)
end

local function offset(f, dx, dy)
    local r = f.rest
    if not r then return end
    f:ClearAllPoints()
    f:SetPoint(r[1], r[2], r[3], r[4] + dx, r[5] + dy)
end

-- Fades a frame from where it is to `to`; with dx/dy it starts that far from its resting place
-- (A.place) and glides home, or (opts.away) glides that far out as it fades.
function A.drift(f, key, to, opts)
    opts = opts or {}
    local dx, dy = opts.dx or 0, opts.dy or 0
    local from = f:GetAlpha() or 0
    if (dx ~= 0 or dy ~= 0) and not opts.away then from = 0 end
    if to > 0 then f:Show() end
    A.tween(key, opts.duration or 0.4, function(p)
        f:SetAlpha(from + (to - from) * p)
        if dx ~= 0 or dy ~= 0 then
            local k = opts.away and p or (1 - p)
            offset(f, dx * k, dy * k)
        end
    end, { delay = opts.delay, done = function()
        if to <= 0 then
            f:Hide()
            offset(f, 0, 0)
        end
        if opts.done then opts.done() end
    end })
end

-- Item quality colours (the gear window's, so both screens agree).
local QUALITY = { [0] = "9D9D9D", [1] = "FFFFFF", [2] = "1EFF00", [3] = "0070DD", [4] = "A335EE", [5] = "FF8000", [6] = "E6CC80", [7] = "00CCFF" }
function A.quality(q)
    return E.T.hex(QUALITY[A.plain(q) or 1] or "FFFFFF")
end
