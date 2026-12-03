-- Damage meter: wai's own window over the client's combat data. The combat log is closed to addons,
-- so C_DamageMeter (the data behind Blizzard's own meter) is the only source. This file reads it;
-- window.lua draws it.
--
-- Blizzard's meter is switched off through its own CVar (damageMeterEnabled), never by touching its
-- frames: it's an Edit Mode system, and writing into those taints Blizzard's layout code. The value
-- the player had comes back when the meter part (or the whole wai UI) is off.
--
-- Secret values: in combat the client hides amounts, names, classes and GUIDs. Secrets only ever go
-- to widgets (StatusBar values, SetText through AbbreviateNumbers, SetTexture). The API hands
-- sources over already ranked, so order needs no comparison; percents, the spell breakdown and
-- reports wait until the numbers are plain again (the fight ends).

local _, ns = ...
local E = ns.E

-- { key (Enum.DamageMeterType), label, icon, kind }. kind: "amount" (total, then per second),
-- "rate" (per second first), "count" (whole numbers, no rate), "death" (time of death).
local MODES = {
    { "DamageDone", "Damage done", "Interface\\Icons\\INV_Sword_04", "amount" },
    { "Dps", "DPS", "Interface\\Icons\\Ability_MeleeDamage", "rate" },
    { "HealingDone", "Healing done", "Interface\\Icons\\Spell_Holy_HolyBolt", "amount" },
    { "Hps", "HPS", "Interface\\Icons\\Spell_Holy_FlashHeal", "rate" },
    { "Absorbs", "Absorbs", "Interface\\Icons\\Spell_Holy_PowerWordShield", "amount" },
    { "DamageTaken", "Damage taken", "Interface\\Icons\\Ability_Defend", "amount" },
    { "AvoidableDamageTaken", "Avoidable damage", "Interface\\Icons\\Ability_Rogue_Feint", "amount" },
    { "EnemyDamageTaken", "Enemy damage taken", "Interface\\Icons\\Ability_DualWield", "amount" },
    { "Interrupts", "Interrupts", "Interface\\Icons\\Ability_Kick", "count" },
    { "Dispels", "Dispels", "Interface\\Icons\\Spell_Holy_DispelMagic", "count" },
    { "Deaths", "Deaths", "Interface\\Icons\\Ability_Creature_Cursed_02", "death" },
}

-- Only the types this client has (all of them when the enum can't be read, so options still check).
local function available()
    local types = Enum and Enum.DamageMeterType
    local out = {}
    for _, m in ipairs(MODES) do
        if not types or types[m[1]] ~= nil then out[#out + 1] = m end
    end
    return out
end

local values = {}
for _, m in ipairs(available()) do values[#values + 1] = { m[1], m[2] } end

local M = E.module("meter", {
    label = "Damage meter",
    order = 48,
    defaults = {
        mode = "DamageDone", segment = "current", autoCurrent = true,
        rows = 5, width = 220, scale = 1, textSize = 11, thickness = 3,
        opacity = 0, icons = false, rank = true, rate = true, percent = false,
        fade = true, fadeAlpha = 0.25, fadeDelay = 8, motion = true, locked = false,
    },
    options = {
        { title = "Meter", rows = {
            { key = "mode", type = "select", values = values, label = "Shows",
                hint = "What the bars measure. Click the meter's title to switch." },
            { key = "segment", type = "select", values = { { "current", "Current fight" }, { "overall", "Overall" } },
                label = "Fight", hint = "The fight it starts on. Point at the meter for older ones." },
            { key = "autoCurrent", type = "toggle", label = "Back to the current fight in combat",
                hint = "A new fight brings the meter back from an older one or a spell list." },
        } },
        { title = "Size", rows = {
            { key = "rows", type = "range", min = 3, max = 20, step = 1, label = "Bars shown",
                hint = "More players scroll with the mouse wheel; you always keep a bar." },
            { key = "width", type = "range", min = 160, max = 400, step = 2, label = "Width" },
            { key = "scale", type = "range", min = 0.6, max = 1.6, step = 0.05, label = "Scale" },
            { key = "textSize", type = "range", min = 9, max = 15, step = 1, label = "Text size" },
            { key = "thickness", type = "range", min = 1, max = 12, step = 1, label = "Bar thickness" },
        } },
        { title = "Look", rows = {
            { key = "opacity", type = "range", min = 0, max = 1, step = 0.05, label = "Background",
                hint = "A panel behind the bars; 0 leaves just the bars, with a faint one while you point at it." },
            { key = "icons", type = "toggle", label = "Class icons" },
            { key = "rank", type = "toggle", label = "Rank numbers" },
            { key = "rate", type = "toggle", label = "Per second", hint = "DPS or HPS beside each total." },
            { key = "percent", type = "toggle", label = "Share", hint = "Each player's share of the total." },
        } },
        { title = "Behaviour", rows = {
            { key = "fade", type = "toggle", label = "Fade out of combat",
                hint = "Comes up when a fight starts and goes quiet after; pointing at it brings it back." },
            { key = "fadeAlpha", type = "range", min = 0, max = 1, step = 0.05, label = "Faded to" },
            { key = "fadeDelay", type = "range", min = 0, max = 60, step = 1, label = "Fade after (seconds)" },
            { key = "motion", type = "toggle", label = "Animate",
                hint = "Bars glide, numbers count up and rows slide into their new rank." },
            { key = "locked", type = "toggle", label = "Lock (click-through)",
                hint = "The meter ignores the mouse, so it never blocks a click. Edit mode still moves it." },
        } },
    },
})

local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) if not secret(v) and type(v) == "number" then return v end end
local function pass(ok, ...) if ok then return ... end end
local function try(fn, ...)
    if type(fn) == "function" then return pass(pcall(fn, ...)) end
end
M.secret, M.num, M.try = secret, num, try

function M.modes() return available() end

function M.modeInfo(key)
    for _, m in ipairs(MODES) do
        if m[1] == key then return { key = m[1], label = m[2], icon = m[3], kind = m[4] } end
    end
    return M.modeInfo("DamageDone")
end

local function meterType(key) return Enum and Enum.DamageMeterType and Enum.DamageMeterType[key] end
local function sessionType(segment)
    local t = Enum and Enum.DamageMeterSessionType
    return t and (segment == "overall" and t.Overall or t.Current)
end

function M.available()
    return C_DamageMeter ~= nil and C_DamageMeter.GetCombatSessionFromType ~= nil and meterType("DamageDone") ~= nil
end

-- The selection's sources: { sources, max, total, duration }. `total` (and a sorted list) only when
-- every amount is plain; `max` may be secret (it only goes to SetMinMaxValues).
function M.read(mode, segment, sessionID)
    local out = { sources = {} }
    local DM, mt = C_DamageMeter, meterType(mode)
    if not DM or mt == nil then return out end
    local session
    if sessionID then
        session = try(DM.GetCombatSessionFromID, sessionID, mt)
    else
        session = try(DM.GetCombatSessionFromType, sessionType(segment), mt)
    end
    if secret(session) or type(session) ~= "table" then return out end
    local list = session.combatSources
    if secret(list) or type(list) ~= "table" then list = {} end
    local total, plain = 0, true
    for _, s in ipairs(list) do
        if type(s) == "table" then
            out.sources[#out.sources + 1] = s
            local a = num(s.totalAmount)
            if a then total = total + a else plain = false end
        end
    end
    out.max = session.maxAmount
    if plain then
        out.total = total
        local top = 0
        for _, s in ipairs(out.sources) do top = math.max(top, s.totalAmount) end
        if secret(out.max) or num(out.max) == nil then out.max = top end
        if mode ~= "Deaths" then
            -- Stable: the API's order breaks ties.
            local rank = {}
            for i, s in ipairs(out.sources) do rank[s] = i end
            table.sort(out.sources, function(a, b)
                if a.totalAmount ~= b.totalAmount then return a.totalAmount > b.totalAmount end
                return rank[a] < rank[b]
            end)
        end
    end
    out.duration = num(session.durationSeconds)
    if not out.duration and not sessionID and DM.GetSessionDurationSeconds then
        out.duration = num(try(DM.GetSessionDurationSeconds, sessionType(segment)))
    end
    return out
end

-- Recent fights, newest first: { id, name, duration }.
function M.sessions(limit)
    local DM = C_DamageMeter
    local list = DM and try(DM.GetAvailableCombatSessions)
    local out = {}
    if secret(list) or type(list) ~= "table" then return out end
    for i = #list, 1, -1 do
        local s = list[i]
        local id = type(s) == "table" and num(s.sessionID)
        if id then
            local name = s.name
            if secret(name) or type(name) ~= "string" or name == "" then name = "Fight " .. id end
            out[#out + 1] = { id = id, name = name, duration = num(s.durationSeconds) }
            if #out >= (limit or 12) then break end
        end
    end
    return out
end

function M.isMe(source)
    local me = source and source.isLocalPlayer
    return not secret(me) and me == true
end

-- Who a source is, kept for the spell list: nil when the client hides it (in combat).
function M.identify(source)
    local me = M.isMe(source)
    local guid, creature = source.sourceGUID, source.sourceCreatureID
    if secret(guid) then guid = nil end
    if secret(creature) or me then creature = nil end
    if not me and guid == nil and creature == nil then return nil end
    local name, class = source.name, source.classFilename
    return {
        guid = guid, creature = creature, me = me,
        name = (not secret(name) and type(name) == "string") and name or nil,
        class = (not secret(class) and type(class) == "string") and class or nil,
    }
end

-- One source's spells: { spells = { { id, name, icon, amount, rate } }, total, max }, or nil.
function M.spells(mode, segment, sessionID, who)
    local DM, mt = C_DamageMeter, meterType(mode)
    if not (DM and who and mt ~= nil) then return nil end
    local query, arg = DM.GetCombatSessionSourceFromType, sessionType(segment)
    if sessionID then query, arg = DM.GetCombatSessionSourceFromID, sessionID end
    local function ask(guid, creature)
        local d = try(query, arg, mt, guid, creature)
        if secret(d) or type(d) ~= "table" or secret(d.combatSpells) or type(d.combatSpells) ~= "table" then return nil end
        return d
    end
    local d = ask(who.guid, who.creature)
    -- The API's shorthand for "you" (no GUID) is only ever used for you.
    if who.me and (not d or #d.combatSpells == 0) then d = ask(nil, nil) or d end
    if not d then return nil end
    local list, total = {}, 0
    for _, sp in ipairs(d.combatSpells) do
        local amount = type(sp) == "table" and num(sp.totalAmount)
        if amount then
            local id = num(sp.spellID or sp.spellId)
            local name = id and C_Spell and try(C_Spell.GetSpellName, id)
            if secret(name) or type(name) ~= "string" then name = nil end
            local creature = sp.creatureName
            if secret(creature) or type(creature) ~= "string" or creature == "" then creature = nil end
            local icon = id and C_Spell and try(C_Spell.GetSpellTexture, id)
            if secret(icon) then icon = nil end
            list[#list + 1] = {
                id = id, name = name or creature or (id == 6603 and "Melee") or "Unknown", icon = icon or 136243,
                amount = amount, rate = num(sp.amountPerSecond),
            }
            total = total + amount
        end
    end
    table.sort(list, function(a, b) return a.amount > b.amount end)
    return { spells = list, total = total, max = list[1] and list[1].amount or 1 }
end

-- The last blows of a death (newest last): { { name, amount, by } }, or nil.
function M.lastHits(source, n)
    local id = num(source and source.deathRecapID)
    if not id or id <= 0 or not C_DeathRecap then return nil end
    local events = try(C_DeathRecap.GetRecapEvents, id)
    if secret(events) or type(events) ~= "table" then return nil end
    local out = {}
    for i = math.max(1, #events - (n or 5) + 1), #events do
        local e = events[i]
        if type(e) == "table" then
            local name = e.spellName
            if secret(name) or type(name) ~= "string" then
                local sid = num(e.spellId)
                name = sid and C_Spell and try(C_Spell.GetSpellName, sid)
                if secret(name) or type(name) ~= "string" then name = "Melee" end
            end
            local by = e.sourceName
            if secret(by) or type(by) ~= "string" then by = nil end
            out[#out + 1] = { name = name, amount = num(e.amount), by = by }
        end
    end
    return #out > 0 and out or nil
end

-- Numbers ------------------------------------------------------------------------------------------

function M.short(n)
    local a = math.abs(n)
    if a >= 1e9 then return ("%.2fB"):format(n / 1e9) end
    if a >= 1e6 then return ("%.2fM"):format(n / 1e6) end
    if a >= 1e5 then return ("%dK"):format(math.floor(n / 1e3 + 0.5)) end
    if a >= 1e3 then return ("%.1fK"):format(n / 1e3) end
    if a >= 100 or n == math.floor(n) then return ("%d"):format(math.floor(n + 0.5)) end
    return ("%.1f"):format(n)
end

-- Text for an amount that may be secret: the client's own abbreviation takes secrets.
function M.amount(v)
    if secret(v) then return AbbreviateNumbers and AbbreviateNumbers(v) or "" end
    if type(v) == "number" then return M.short(v) end
    return ""
end

function M.clock(s)
    s = math.max(0, math.floor(s + 0.5))
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

-- What a report says: one line per player, or nil while anything is hidden.
function M.reportLines(view, n)
    if not view.total then return nil end
    local info = M.modeInfo(M.db.mode)
    local lines = {}
    for i, s in ipairs(view.sources) do
        if i > (n or 5) then break end
        local name = s.name
        if secret(name) or type(name) ~= "string" then return nil end
        local amount = info.kind == "death" and num(s.deathTimeSeconds) or num(s.totalAmount)
        if not amount then return nil end
        local text
        if info.kind == "death" then
            text = M.clock(amount)
        else
            local rate = num(s.amountPerSecond)
            local pct = view.total > 0 and (s.totalAmount / view.total * 100) or 0
            text = M.short(amount)
            if rate and info.kind ~= "count" then text = text .. (" (%s/s, %.0f%%)"):format(M.short(rate), pct)
            else text = text .. (" (%.0f%%)"):format(pct) end
        end
        lines[#lines + 1] = ("%d. %s %s"):format(i, name, text)
    end
    return lines
end

-- Blizzard's meter --------------------------------------------------------------------------------

local CVAR = "damageMeterEnabled"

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
    if g.meterCVar == nil then g.meterCVar = now end
    try(C_CVar and C_CVar.SetCVar or SetCVar, CVAR, "0")
end

function M.restoreBlizzard()
    local g = saved()
    if not g or g.meterCVar == nil then return end
    try(C_CVar and C_CVar.SetCVar or SetCVar, CVAR, g.meterCVar)
    g.meterCVar = nil
end

-- With the meter part (or the whole UI) off, Blizzard's meter comes back as the player had it.
E.on("PLAYER_LOGIN", function()
    if not M.running then E.afterCombat("meter:cvar", M.restoreBlizzard) end
end)
