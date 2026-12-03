-- wai UI: an opinionated replacement for the default interface, in wai's design language (DESIGN.md).
-- Laid out like ElvUI: this engine (E) owns profiles, modules, the combat queue and Blizzard frame
-- hiding; movers.lua, style.lua and options.lua build on it; each part of the screen is a module
-- under hud/ that declares its defaults and options and applies them in Update. The agent changes
-- the UI through the same option paths ([[layout:...]], layout.lua), so anything a player can set,
-- wai can set.
--
-- Storage: profiles are account-wide (WaiDB.hud.profiles, stored sparse: only what differs from the
-- defaults); which profile a character uses, whether the UI is on and which modules run are
-- per character (WaiCharDB.hud), because those need a reload to change.

local _, ns = ...
local E = { modules = {}, list = {}, defaults = { movers = {} }, queue = {} }
-- Each module's registered name, kept off the module table so a module's own fields can't clobber it.
local names = {}
ns.E = E
E.T = ns.theme
E.C = ns.theme.C

local guard = function(fn) return ns.core.guard(fn) end

-- Frames parented here are gone for good: the way to remove Blizzard frames without tainting them.
E.hidden = CreateFrame("Frame")
E.hidden:Hide()

function E.print(...)
    print("|cffc9a24bwai ui:|r", ...)
end

-- Tables -----------------------------------------------------------------------------------------

local function copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copy(v) end
    return out
end
E.copy = copy

-- Writes `src` over `dst` key by key; tables merge, everything else replaces.
local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then merge(dst[k], v) else dst[k] = copy(v) end
    end
    return dst
end
E.merge = merge

-- What in `t` differs from `base`; nil when nothing does. Colours and lists compare as wholes.
local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
local function diff(t, base)
    if type(t) ~= "table" or type(base) ~= "table" or base[1] ~= nil then
        if same(t, base) then return nil end
        return copy(t)
    end
    local out
    for k, v in pairs(t) do
        local d = diff(v, base[k])
        if d ~= nil then
            out = out or {}
            out[k] = d
        end
    end
    return out
end
E.diff = diff
E.same = same

-- "unitframes.player.width" -> parent table, last key.
local function walk(root, path, create)
    local t, last = root, nil
    for part in path:gmatch("[^%.]+") do
        if last then
            local key = tonumber(last) or last
            if type(t[key]) ~= "table" then
                if not create then return nil end
                t[key] = {}
            end
            t = t[key]
        end
        last = part
    end
    if not last then return nil end
    return t, tonumber(last) or last
end
E.walk = walk

-- Profiles ---------------------------------------------------------------------------------------

local function store()
    WaiDB.hud = WaiDB.hud or {}
    WaiDB.hud.profiles = WaiDB.hud.profiles or {}
    WaiDB.hud.global = WaiDB.hud.global or {}
    WaiCharDB.hud = WaiCharDB.hud or {}
    local char = WaiCharDB.hud
    char.profile = char.profile or "Default"
    char.modules = char.modules or {}
    return WaiDB.hud, char
end

function E.profileName()
    local _, char = store()
    return char.profile
end

function E.profiles()
    local acct = store()
    local names = {}
    for name in pairs(acct.profiles) do names[#names + 1] = name end
    if not acct.profiles[E.profileName()] then names[#names + 1] = E.profileName() end
    table.sort(names)
    return names
end

-- Keeps the live profile's differences from the defaults in SavedVariables.
function E.save()
    if not E.db then return end
    local acct = store()
    acct.profiles[E.profileName()] = diff(E.db, E.defaults) or {}
end

local function load(name)
    local acct, char = store()
    char.profile = name
    E.db = merge(copy(E.defaults), acct.profiles[name] or {})
    for _, m in ipairs(E.list) do m.db = E.db[names[m]] end
end

local function refresh()
    for _, m in ipairs(E.list) do
        if m.running then E.update(m) end
    end
    if E.placeMovers then E.placeMovers() end
end

-- Switches to (or creates) a profile. `from` copies another profile into a new one.
function E.setProfile(name, from)
    name = strtrim(tostring(name or ""))
    if name == "" then return false, "a profile needs a name" end
    E.save()
    local acct = store()
    if from and acct.profiles[from] and not acct.profiles[name] then acct.profiles[name] = copy(acct.profiles[from]) end
    load(name)
    refresh()
    return true
end

function E.resetProfile(module)
    if module then
        local m = E.modules[module]
        if not m then return false, "no part of the UI is called " .. module end
        E.db[module] = copy(E.defaults[module])
        m.db = E.db[module]
        E.save()
        E.update(m)
        return true
    else
        E.db.movers = {}
        for name in pairs(E.defaults) do E.db[name] = copy(E.defaults[name]) end
        for _, m in ipairs(E.list) do m.db = E.db[names[m]] end
    end
    E.save()
    refresh()
    return true
end

function E.deleteProfile(name)
    if name == E.profileName() then return false, "switch to another profile first" end
    store().profiles[name] = nil
    return true
end

-- Modules ----------------------------------------------------------------------------------------

-- opts: { label, defaults = {}, options = { group rows }, secure = bool, order = n }
-- `secure` modules own protected frames: their Update waits for combat to end.
function E.module(name, opts)
    opts = opts or {}
    local m = { name = name, label = opts.label or name, secure = opts.secure, options = opts.options, order = opts.order or 50 }
    names[m] = name
    E.defaults[name] = opts.defaults or {}
    E.modules[name] = m
    E.list[#E.list + 1] = m
    table.sort(E.list, function(a, b) return a.order < b.order end)
    return m
end

function E.nameOf(m) return names[m] end

-- Whether a module runs for this character (changing it needs a reload).
function E.enabled(name)
    local _, char = store()
    if not char.enabled then return false end
    if not name then return true end
    return char.modules[name] ~= false
end

function E.setEnabled(name, on)
    local _, char = store()
    -- Not `on and nil or false`: that's always false. On is the default, so it's stored as nil.
    if not name then
        char.enabled = on
    elseif on then
        char.modules[name] = nil
    else
        char.modules[name] = false
    end
end

function E.update(m)
    if not m.running or not m.Update then return end
    if m.secure then
        E.afterCombat("update:" .. names[m], function() m:Update() end)
    else
        guard(function() m:Update() end)()
    end
end

-- Options -----------------------------------------------------------------------------------------
-- A path names one setting: "unitframes.player.width", or "movers.Player" for a position. Every
-- module's `options` is a list of groups { title, rows = { { key, type, label, hint, ... } } } with
-- keys relative to the module; the settings window draws them and set() checks values against them.

-- The option row for a full path, if the module describes it.
function E.option(path)
    local mod, rest = path:match("^([^%.]+)%.(.+)$")
    local m = mod and E.modules[mod]
    for _, group in ipairs(m and m.options or {}) do
        for _, row in ipairs(group.rows or {}) do
            if row.key == rest then return row, m end
        end
    end
end

function E.get(path)
    local t, key = walk(E.db, path)
    if t then return t[key] end
end

local function isColor(v)
    if type(v) ~= "table" or #v < 3 or #v > 4 then return false end
    for _, n in ipairs(v) do
        if type(n) ~= "number" or n < 0 or n > 1 then return false end
    end
    return true
end

-- Checks a value against the defaults and the option's limits; returns ok, err.
function E.check(path, value)
    local mod = path:match("^[^%.]+")
    if mod == "movers" then
        local name = path:match("^movers%.(.+)$")
        if not (name and E.movers and E.movers[name]) then return false, "no movable frame called " .. tostring(name) end
        if value ~= false and (type(value) ~= "table" or type(value[1]) ~= "string" or type(value[3]) ~= "number" or type(value[4]) ~= "number") then
            return false, path .. " takes { point, relativePoint, x, y }"
        end
        return true
    end
    local dt, dkey = walk(E.defaults, path)
    local def = dt and dt[dkey]
    if def == nil then return false, "unknown option " .. path end
    if type(def) ~= type(value) then return false, path .. " takes a " .. type(def) end
    if type(def) == "table" and isColor(def) and not isColor(value) then return false, path .. " takes a colour { r, g, b } from 0 to 1" end
    local row = E.option(path)
    if row and row.min and (value < row.min or value > row.max) then
        return false, ("%s goes from %s to %s"):format(path, row.min, row.max)
    end
    if row and row.values then
        for _, v in ipairs(row.values) do
            if v[1] == value then return true end
        end
        return false, path .. " can't be " .. tostring(value)
    end
    return true
end

-- Sets one option and re-applies its module. Returns ok, err.
function E.set(path, value)
    local ok, err = E.check(path, value)
    if not ok then return false, err end
    local t, key = walk(E.db, path, true)
    if value == false and path:match("^movers%.") then value = nil end
    t[key] = copy(value)
    E.save()
    local m = E.modules[path:match("^[^%.]+")]
    if m then E.update(m) end
    if path:match("^movers%.") and E.placeMovers then E.placeMovers() end
    return true
end

-- Combat ------------------------------------------------------------------------------------------

-- Protected frames can't be created, moved or resized in combat: run now or once it ends.
function E.afterCombat(key, fn)
    if not InCombatLockdown() then return guard(fn)() end
    E.queue[key or fn] = fn
end

-- Events -------------------------------------------------------------------------------------------

local bus = CreateFrame("Frame")
local listeners = {}
-- An event this client doesn't have throws on RegisterEvent; skip it rather than fail the module.
function E.on(event, fn)
    if not listeners[event] then
        if not pcall(bus.RegisterEvent, bus, event) then return false end
        listeners[event] = {}
    end
    table.insert(listeners[event], guard(fn))
end
bus:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(listeners[event] or {}) do fn(event, ...) end
end)

E.on("PLAYER_REGEN_ENABLED", function()
    local pending = E.queue
    E.queue = {}
    for _, fn in pairs(pending) do guard(fn)() end
end)

E.on("PLAYER_LOGOUT", function() E.save() end)

-- Blizzard frames ---------------------------------------------------------------------------------

-- Removes a Blizzard frame for good. Unit frames also stop listening, so they can't re-show.
-- Killed frames stay killed: Blizzard's own code re-parents some of them (Edit Mode re-anchoring unit
-- frames, the pet frame on UNIT_PET), so SetParent is hooked to put them back under the hidden frame,
-- out of combat when the frame is protected. Only the parent is fought over: a secure driver (the
-- pet frame's unit watch) may still Show the frame, which is harmless under a hidden parent, and
-- hiding it or touching its unit watch from addon code would taint it.
local killed = setmetatable({}, { __mode = "k" })
E.killed = killed
local function rekill(frame)
    if not killed[frame] or frame:GetParent() == E.hidden then return end
    if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
        return E.afterCombat("kill:" .. tostring(frame), function() frame:SetParent(E.hidden) end)
    end
    frame:SetParent(E.hidden)
end

function E.kill(frame, keepEvents)
    if type(frame) == "string" then frame = _G[frame] end
    if not frame then return end
    if frame.UnregisterAllEvents and not keepEvents then frame:UnregisterAllEvents() end
    if frame.SetParent then frame:SetParent(E.hidden) end
    if frame.Hide then frame:Hide() end
    if killed[frame] == nil and frame.SetParent and frame.GetParent then
        killed[frame] = true
        hooksecurefunc(frame, "SetParent", guard(rekill))
    end
end

-- Stops a killed frame's children updating too: Blizzard's unit frames register their health and
-- power bars' own events, which keep running (and, started from a frame wai touched, run tainted,
-- where comparing a secret value throws).
function E.silence(frame, depth)
    if type(frame) == "string" then frame = _G[frame] end
    if not frame or not frame.GetChildren then return end
    depth = depth or 3
    local ok, children = pcall(function() return { frame:GetChildren() } end)
    if not ok then return end
    for _, child in ipairs(children) do
        -- One child the client won't let us touch mustn't stop the rest (or the caller).
        pcall(function()
            if child.IsForbidden and child:IsForbidden() then return end
            if child.UnregisterAllEvents then child:UnregisterAllEvents() end
            if depth > 1 then E.silence(child, depth - 1) end
        end)
    end
end

-- Colours -----------------------------------------------------------------------------------------

local hex = E.T.hex
E.colors = {
    health = hex("4FBF6A"),
    tapped = hex("7A7F88"),
    dead = hex("5F6672"),
    disconnected = hex("5F6672"),
    reaction = { hex("D8433F"), hex("D8433F"), hex("E0733A"), hex("E8C547"), hex("4FBF6A"), hex("4FBF6A"), hex("4FBF6A"), hex("4FBF6A") },
    power = {
        MANA = hex("3F8CFF"), RAGE = hex("D8433F"), FOCUS = hex("E08040"), ENERGY = hex("F0D44A"),
        HAPPINESS = hex("4FBF6A"), RUNIC_POWER = hex("00C8FF"),
    },
    xp = hex("9A6BFF"), rested = hex("3FA0FF"),
    debuff = { Magic = hex("3F8CFF"), Curse = hex("A44BFF"), Disease = hex("B88A3C"), Poison = hex("3FBF4A"), none = hex("D8433F") },
}

function E.classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b, 1 } end
    return E.C.goldSoft
end

-- Class or reaction colour. Identity can be secret on Forever: then fall back to hostility checks.
function E.unitColor(unit)
    local player = UnitIsPlayer(unit)
    if issecretvalue and issecretvalue(player) then player = nil end
    if player then
        local _, class = UnitClass(unit)
        if issecretvalue and issecretvalue(class) then return E.colors.health end
        return E.classColor(class)
    end
    local r = UnitReaction(unit, "player")
    if issecretvalue and issecretvalue(r) then r = nil end
    if r then return E.colors.reaction[r] or E.colors.health end
    local hostile = UnitCanAttack("player", unit)
    if issecretvalue and issecretvalue(hostile) then hostile = nil end
    if hostile then return E.colors.reaction[2] end
    return E.colors.health
end

-- Login ---------------------------------------------------------------------------------------------

E.on("PLAYER_LOGIN", function()
    store()
    load(E.profileName())
    if not E.enabled() then
        if E.offer then E.offer() end
        return
    end
    -- One part failing must never stop the rest from starting.
    for _, m in ipairs(E.list) do
        local name = names[m]
        if E.enabled(name) and m.Initialize then
            -- Movers made while a part starts belong to it: edit mode's inspector shows its options.
            E.initializing = name
            local ok, err = pcall(m.Initialize, m)
            E.initializing = nil
            if ok then m.running = true else ns.core.report("ui " .. name .. ": " .. tostring(err)) end
        end
    end
    if E.placeMovers then E.placeMovers() end
    if E.takeOverEditMode then guard(E.takeOverEditMode)() end
end)
