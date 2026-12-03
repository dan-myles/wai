-- Combat timeline: your cast and your auto-attacks on one time axis (view.lua draws it). This file
-- declares the module and keeps the clock: when each swing lands and when the cast ends.
--
-- The combat log is closed to addons, so swing timers can't watch for melee hits the way Classic
-- addons did. Forever's own swing timer (Blizzard_SwingTimer) is driven by PLAYER_SWING
-- (duration, swingType), fired as each swing goes off; UnitAttackSpeed gives the speeds (third
-- return: ranged). Auto Shot and wand Shoot also come through UNIT_SPELLCAST_SUCCEEDED, kept as a
-- fallback for ranged. Parry haste and swing resets the client doesn't report show from the next
-- swing on. This only displays timing: it never casts, queues or stops anything.

local _, ns = ...
local E = ns.E

local M = E.module("timeline", {
    label = "Combat timeline",
    order = 32,
    defaults = {
        width = 240, castHeight = 10, laneHeight = 4, scale = 1,
        icon = true, labels = true, ticks = true,
        mainhand = true, offhand = true, ranged = true,
        windup = 0.5, latency = true, queue = true,
        span = 0, fade = true,
        color = { E.C.goldSoft[1], E.C.goldSoft[2], E.C.goldSoft[3] },
    },
    options = {
        { title = "Swings", rows = {
            { key = "mainhand", type = "toggle", label = "Main hand", hint = "When your next main-hand swing lands." },
            { key = "offhand", type = "toggle", label = "Off hand", hint = "Dual wielding: your off-hand swing on its own line." },
            { key = "ranged", type = "toggle", label = "Ranged", hint = "Auto Shot, or a wand's Shoot." },
            { key = "windup", type = "range", min = 0, max = 1, step = 0.05, label = "Auto Shot wind-up (seconds)",
                hint = "Hunters: the last moment before Auto Shot fires, when moving or casting delays it. 0 hides it." },
        } },
        { title = "Cast", rows = {
            { key = "latency", type = "toggle", label = "Latency", hint = "Red at the end of a cast: the part your lag eats." },
            { key = "queue", type = "toggle", label = "Spell queue", hint = "A lighter band at the end of a cast: the window where your next spell queues." },
            { key = "icon", type = "toggle", label = "Spell icon" },
            { key = "color", type = "color", label = "Cast colour" },
        } },
        { title = "Look", rows = {
            { key = "width", type = "range", min = 160, max = 600, step = 2, label = "Width", hint = "Wider spreads time out. Past 240 it reaches into your buffs and debuffs: move them out." },
            { key = "castHeight", type = "range", min = 4, max = 24, step = 1, label = "Cast bar height" },
            { key = "laneHeight", type = "range", min = 2, max = 10, step = 1, label = "Swing line height" },
            { key = "scale", type = "range", min = 0.6, max = 1.6, step = 0.05, label = "Scale" },
            { key = "span", type = "range", min = 0, max = 6, step = 0.5, label = "Seconds shown",
                hint = "How much time the width covers. 0 fits your slowest weapon or current cast." },
            { key = "labels", type = "toggle", label = "Line labels", hint = "MH, OH and the ranged label beside each line." },
            { key = "ticks", type = "toggle", label = "Second marks", hint = "A faint tick each second along the bottom." },
            { key = "fade", type = "toggle", label = "Hide when idle", hint = "Shows while you cast or attack; gone a moment after." },
        } },
    },
})

local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) if not secret(v) and type(v) == "number" then return v end end
local function pass(ok, ...) if ok then return ... end end
local function try(fn, ...) if type(fn) == "function" then return pass(pcall(fn, ...)) end end
M.secret, M.num, M.try = secret, num, try

-- Swing kinds in the order of Enum.PlayerSwingType (0 main hand, 1 off hand, 2 ranged).
M.KINDS = { "mainhand", "offhand", "ranged" }
local function kindOf(swingType)
    local t = Enum and Enum.PlayerSwingType
    if t then
        if swingType == t.MainHand then return "mainhand" end
        if swingType == t.OffHand then return "offhand" end
        if swingType == t.Ranged then return "ranged" end
    end
    if type(swingType) == "number" then return M.KINDS[swingType + 1] end
end
M.kindOf = kindOf

-- Auto Shot and Shoot (wands): the ranged swing, when PLAYER_SWING doesn't say.
local RANGED = { [75] = true, [5019] = true }
-- Two reports of one shot (PLAYER_SWING and the spell) arrive together; one counts.
local SAME = 0.25

local K = { swings = {}, auto = { melee = false, ranged = false }, range = {} }
M.clock = K

-- Weapon speeds in seconds: main hand, off hand, ranged (nil when there's no such weapon).
-- In instances and combat the client can keep them secret: then the last plain value stands in
-- (a secret speed still means the weapon is there; nil or 0 means it isn't).
K.known = {}
function K.speeds()
    local raw = { try(UnitAttackSpeed, "player") }
    if raw[3] == nil and UnitRangedDamage then raw[3] = try(UnitRangedDamage, "player") end
    local out = {}
    for i, kind in ipairs(M.KINDS) do
        local v = raw[i]
        if secret(v) then
            out[i] = K.known[kind]
        elseif type(v) == "number" and v > 0 then
            out[i], K.known[kind] = v, v
        end
    end
    return out[1], out[2], out[3]
end

function K.speed(kind)
    local mh, oh, rg = K.speeds()
    if kind == "mainhand" then return mh elseif kind == "offhand" then return oh else return rg end
end

-- A swing went off: the next one lands `duration` from now.
function K.swing(kind, duration, now)
    now = now or GetTime()
    duration = num(duration) or K.speed(kind)
    if not (kind and duration and duration > 0) then return end
    local s = K.swings[kind]
    if s and s.last and now - s.last < SAME then return end
    K.known[kind] = K.known[kind] or duration
    K.swings[kind] = { last = now, speed = duration, land = now + duration }
    if M.onSwing then M.onSwing(kind) end
end

-- Haste changed mid-swing: what's left of the swing stretches or shrinks with it.
function K.rescale(now)
    now = now or GetTime()
    for kind, s in pairs(K.swings) do
        local new = K.speed(kind)
        if new and s.speed and new ~= s.speed and s.land > now then
            local left = (s.land - now) * new / s.speed
            s.speed, s.land = new, now + left
        end
    end
end

-- Seconds until `kind` lands (0 once it has), or nil with no swing on record.
function K.remaining(kind, now)
    local s = K.swings[kind]
    if not s then return nil end
    return math.max(0, s.land - (now or GetTime()))
end

-- The cast going on now: { name, icon, start, finish, channel, shield, duration } with plain times
-- in seconds, or times nil when the client keeps them secret (then `duration` drives the bar).
function K.readCast()
    local name, text, icon, startMS, endMS, _, _, shield = try(UnitCastingInfo, "player")
    local channel = false
    if type(name) == "nil" and UnitChannelInfo then
        name, text, icon, startMS, endMS, _, shield = try(UnitChannelInfo, "player")
        channel = true
    end
    if type(name) == "nil" then return nil end
    local c = { name = type(text) ~= "nil" and text or name, icon = icon, channel = channel, shield = shield }
    local s, f = num(startMS), num(endMS)
    if s and f and f > s then
        c.start, c.finish = s / 1000, f / 1000
    else
        local fn = channel and UnitChannelDuration or UnitCastingDuration
        c.duration = fn and try(fn, "player")
    end
    return c
end

-- Hunters' Auto Shot: the shot is aimed for its last `windup` seconds, and a cast still going then
-- holds it until the cast ends. Returns windup start, landing, and when a cast that clips it lets
-- it land instead (nil when nothing clips it).
function K.plan(now, windup, cast)
    local s = K.swings.ranged
    if not s then return nil end
    local land = s.land
    local from = math.max(now, land - windup)
    local delayed
    if cast and cast.finish and not cast.channel and cast.finish > land - windup then
        delayed = math.max(land, cast.finish + windup)
    end
    return from, land, delayed
end

-- Whether there's anything to show: a cast, auto-attack on, or a swing not long landed.
function K.active(now, cast)
    if cast then return true end
    if K.auto.melee or K.auto.ranged then return true end
    for _, s in pairs(K.swings) do
        if s.land + 1.5 > now then return true end
    end
    return false
end

function K.class()
    local _, class = try(UnitClass, "player")
    if secret(class) then return nil end
    return class
end

-- Events ------------------------------------------------------------------------------------------

function M.events()
    E.on("PLAYER_SWING", function(_, duration, swingType)
        K.swing(kindOf(swingType), duration)
    end)
    E.on("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
        if unit ~= "player" then return end
        if RANGED[num(spellID) or 0] then K.swing("ranged") end
        if M.onCast then M.onCast("succeeded") end
    end)
    E.on("UNIT_ATTACK_SPEED", function(_, unit)
        if unit ~= "player" then return end
        K.rescale()
        if M.relayout then M.relayout() end
    end)
    E.on("PLAYER_ENTER_COMBAT", function() K.auto.melee = true; if M.wake then M.wake() end end)
    E.on("PLAYER_LEAVE_COMBAT", function() K.auto.melee = false end)
    E.on("START_AUTOREPEAT_SPELL", function() K.auto.ranged = true; if M.wake then M.wake() end end)
    E.on("STOP_AUTOREPEAT_SPELL", function() K.auto.ranged = false end)
    E.on("PLAYER_SWING_RANGE_UPDATE", function(_, swingType, inRange, checks)
        local kind = kindOf(swingType)
        if not kind then return end
        if secret(inRange) or secret(checks) then K.range[kind] = nil return end
        K.range[kind] = (checks and not inRange) and "out" or nil
    end)
    E.on("PLAYER_TARGET_CHANGED", function()
        for i, kind in ipairs(M.KINDS) do
            local r = C_SwingTimer and try(C_SwingTimer.IsTargetWithinSwingRange, i - 1)
            K.range[kind] = (not secret(r) and r == false) and "out" or nil
        end
    end)
    -- Gear isn't always loaded when the UI starts: entering the world reads it again.
    for _, ev in ipairs({ "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        E.on(ev, function() if M.relayout then M.relayout() end end)
    end
    local casts = {
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
        "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE",
    }
    for _, ev in ipairs(casts) do
        E.on(ev, function(event, unit) if unit == "player" and M.onCast then M.onCast(event) end end)
    end
end

-- Range checks: the client only reports range changes for swing types someone asked about.
function M.watchRange(on)
    if not (C_SwingTimer and C_SwingTimer.EnableRangeCheck) then return end
    for i, kind in ipairs(M.KINDS) do
        try(C_SwingTimer.EnableRangeCheck, i - 1, on and M.db[kind] and true or false)
    end
end

-- Blizzard's swing timers ------------------------------------------------------------------------
-- They're Edit Mode systems: switched off through their own CVar, never touched (writing into them
-- taints Blizzard's layout). The player's value comes back with the timeline (or the UI) off.

local CVAR = "showSwingTimer"

local function saved()
    local hud = WaiDB and WaiDB.hud
    if not hud then return nil end
    hud.global = hud.global or {}
    return hud.global
end

local function getCVar()
    local v = try(C_CVar and C_CVar.GetCVar or GetCVar, CVAR)
    if secret(v) then return nil end
    return v
end

function M.hideBlizzard()
    local now, g = getCVar(), saved()
    if now == nil or now == "0" or not g then return end
    if g.swingCVar == nil then g.swingCVar = now end
    try(C_CVar and C_CVar.SetCVar or SetCVar, CVAR, "0")
end

function M.restoreBlizzard()
    local g = saved()
    if not g or g.swingCVar == nil then return end
    try(C_CVar and C_CVar.SetCVar or SetCVar, CVAR, g.swingCVar)
    g.swingCVar = nil
end

E.on("PLAYER_LOGIN", function()
    if not M.running then E.afterCombat("timeline:cvar", M.restoreBlizzard) end
end)
