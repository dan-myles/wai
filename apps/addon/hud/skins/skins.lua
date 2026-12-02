-- Skins: Blizzard's windows (and a couple of addons') restyled in wai's design language, like ElvUI's
-- Skins module. Each skin is registered here by the files after this one with M.add, names the
-- frames it covers and gets its own toggle. A skin applies to each of its frames once, as soon as the
-- frame exists: at login, or after a load-on-demand Blizzard addon loads (ADDON_LOADED), or, for
-- addons that build their windows lazily, when a slow poll finds them. Turning a skin off takes a
-- reload, since Blizzard's art isn't put back.

local _, ns = ...
local E = ns.E
local K = ns.skinKit

local guard = function(fn) return ns.core.guard(fn) end

local defaults = { portrait = "ring", blizzard = {}, addons = {} }
local rows = { blizzard = {}, addons = {} }

local M = E.module("skins", {
    label = "Skins",
    order = 70,
    defaults = defaults,
    options = {
        { title = "Look", rows = {
            { key = "portrait", type = "select", values = { { "ring", "Ring" }, { "hide", "Hidden" } },
                label = "Window portraits", hint = "A small gold ring in the corner, or none", reload = true },
        } },
        { title = "Blizzard", rows = rows.blizzard },
        { title = "Addons", rows = rows.addons },
    },
})

M.registry, M.keys, M.done = {}, {}, {}

-- def: { label, hint, frames = { "Global" or "Global.Child", ... }, apply = function(K, frame, path),
-- group = "blizzard" | "addons", default = true, when = function() -> bool, poll = true }
function M.add(key, def)
    def.key = key
    def.group = def.group or "blizzard"
    M.registry[key] = def
    M.keys[#M.keys + 1] = key
    defaults[def.group][key] = def.default ~= false
    local list = rows[def.group]
    list[#list + 1] = { key = def.group .. "." .. key, type = "toggle", label = def.label,
        hint = def.hint or "Turning it off takes a /reload", reload = true }
end

-- Whether another wai UI part runs (they replace some Blizzard frames outright).
function M.active(name)
    local m = E.modules[name]
    return m and m.running and true or false
end

-- Whether an addon (Blizzard's or another's) is loaded.
function M.loaded(addon)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(addon) and true or false
end

-- A skin for plain windows: the frame, its tabs, then every standard widget inside.
function M.window(extra)
    return function(kit, f, path)
        kit.frame(f)
        kit.tabs(f)
        if extra then extra(kit, f, path) end
        kit.walk(f)
    end
end

-- Applies one skin to whichever of its frames exist and aren't done. Returns "off", "skipped",
-- "combat", "waiting" (a frame isn't there yet) or "done".
function M.try(key)
    local def = M.registry[key]
    if not def then return "unknown" end
    local group = M.db and M.db[def.group]
    if not (group and group[key]) then return "off" end
    if def.when and not def.when() then return "skipped" end
    -- Out of combat only: some windows are protected UI panels in combat.
    if InCombatLockdown() then
        E.afterCombat("skins:" .. key, function() M.try(key) end)
        return "combat"
    end
    local waiting = false
    for _, path in ipairs(def.frames) do
        if not M.done[path] then
            local f = K.get(path)
            if f then
                M.done[path] = true
                local ok, err = pcall(def.apply, K, f, path)
                if not ok then ns.core.report("ui skins " .. key .. ": " .. tostring(err)) end
            else
                waiting = true
            end
        end
    end
    return waiting and "waiting" or "done"
end

local poller
function M.applyAll()
    local polling = false
    for _, key in ipairs(M.keys) do
        if M.try(key) == "waiting" and M.registry[key].poll then polling = true end
    end
    -- Addon windows that are built on first open fire no event: look again every few seconds.
    if polling and not poller then
        poller = C_Timer.NewTicker(3, guard(function() M.applyAll() end))
    elseif not polling and poller then
        poller:Cancel()
        poller = nil
    end
end

function M:Initialize()
    K.portraitMode = self.db.portrait
    E.on("ADDON_LOADED", function() if M.ready then M.applyAll() end end)
    -- After every part has initialised, so `when` sees which ones run (bags, misc).
    C_Timer.After(0, guard(function()
        M.ready = true
        M.applyAll()
    end))
end

function M:Update()
    K.portraitMode = self.db.portrait
    -- Turning a skin on applies it now; turning one off waits for the reload.
    if M.ready then M.applyAll() end
end
