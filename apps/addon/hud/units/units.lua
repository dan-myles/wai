-- Unit frames: player, target, target of target, pet, focus, party, raid and boss, plus the HUD ring
-- around the minimap. This file declares the module (defaults and options) and the secret-safe
-- helpers the others share: elements.lua (bars, texts, cast bars, auras, indicators), frames.lua
-- (single-unit layouts), group.lua (party and raid) and ring.lua.
--
-- Secret values (FOREVER-API.md): health, power and many unit states can be secret. They go straight
-- into widget APIs and Blizzard's formatters; Lua never compares, measures or does maths on them.
-- `plain(v)` turns a secret into nil, so anything that needs a real value falls back cleanly.

local _, ns = ...
local E = ns.E
local C = E.C

local TEXT = {
    { "none", "None" }, { "percent", "Percent" }, { "current", "Current" }, { "current-max", "Current / max" },
    { "current-percent", "Current and %" }, { "deficit", "Missing" },
}
local TIMERS = { { "below", "Below" }, { "inside", "On icon" }, { "none", "None" } }
local KINDS = { { "debuffs", "Debuffs" }, { "buffs", "Buffs" }, { "all", "Both" } }
local CASTSTYLE = { { "above", "Text above" }, { "inside", "Text inside" } }

local function auras(enabled, size, max, kind, onlyMine)
    return { enabled = enabled, size = size, max = max, kind = kind, onlyMine = onlyMine, timers = "below" }
end
local function castbar(width, height, icon, latency)
    return { enabled = true, width = width, height = height, icon = icon, style = "above", latency = latency or false }
end

local M = E.module("units", {
    label = "Unit frames",
    order = 30,
    secure = true,
    defaults = {
        smooth = true,
        numbers = "full",
        classColor = true,
        reactionColor = true,
        valueColor = false,
        rangeAlpha = 0.45,
        colors = {
            health = { 0.31, 0.75, 0.42 },
            cast = { E.C.goldSoft[1], E.C.goldSoft[2], E.C.goldSoft[3] },
            uninterruptible = { 0.56, 0.58, 0.64 },
            interrupted = { 0.85, 0.26, 0.25 },
        },
        player = {
            enabled = true, width = 260, numberSize = 20, nameSize = 13,
            healthText = "current-max", percent = true, bar = false, barHeight = 3,
            combat = true, resting = true,
            auras = auras(false, 20, 10, "buffs", false), -- the auras module shows your buffs (with right-click cancel)
            castbar = castbar(184, 4, false, true),
        },
        pet = {
            enabled = true, width = 280, portrait = true, happiness = true,
            power = true, powerText = "current-max", powerPercent = true, powerSize = 20,
            auras = { enabled = false, size = 14, max = 6, kind = "debuffs", onlyMine = false, timers = "none" },
        },
        target = {
            enabled = true, width = 310, height = 14, powerHeight = 3,
            healthText = "current-max", percent = true, portrait = true, classIcon = false,
            combo = true, threat = true,
            auras = auras(true, 22, 8, "debuffs", true),
            castbar = castbar(210, 4, true),
        },
        targettarget = { enabled = true, width = 96 },
        focus = {
            enabled = true, width = 160, height = 10, powerHeight = 2, healthText = "percent",
            auras = auras(true, 18, 4, "debuffs", true),
            castbar = castbar(160, 4, true),
        },
        party = {
            enabled = true, player = false, width = 160, height = 4, spacing = 10,
            glyph = "class", healthText = "percent", label = true,
            debuffs = "dispellable", debuffSize = 16, range = true, threat = true, castbar = false,
        },
        raid = {
            enabled = true, width = 72, height = 34, perColumn = 5, spacing = 3,
            groupBy = "group", healthText = "none", range = true, dispel = true, threat = true,
        },
        boss = { enabled = true, width = 180, height = 14, spacing = 16, castbar = true, auras = auras(true, 18, 4, "debuffs", true) },
        ring = { enabled = true, size = 180, healthColor = "health", xp = true, rested = true, trackAlpha = 0.5 },
    },
    options = {
        { title = "General", rows = {
            { key = "smooth", type = "toggle", label = "Smooth bars", hint = "Bars glide to new values instead of jumping." },
            { key = "numbers", type = "select", values = { { "full", "4,210" }, { "short", "4.2K" } }, label = "Number style", hint = "Full numbers with commas, or short ones." },
            { key = "rangeAlpha", type = "range", min = 0.1, max = 1, step = 0.05, label = "Out of range fade", hint = "How see-through party and raid members are when out of range." },
        } },
        { title = "Colours", rows = {
            { key = "classColor", type = "toggle", label = "Class colours", hint = "Colour players' health by class." },
            { key = "reactionColor", type = "toggle", label = "Reaction colours", hint = "Colour creatures' health red, yellow or green by how they feel about you." },
            { key = "valueColor", type = "toggle", label = "Colour by health left", hint = "Health shades from green to red as it drops. Overrides class and reaction." },
            { key = "colors.health", type = "color", label = "Health", hint = "Health colour when class and reaction colours are off." },
            { key = "colors.cast", type = "color", label = "Cast bar", hint = "Fill of cast bars you can interrupt." },
            { key = "colors.uninterruptible", type = "color", label = "Can't interrupt", hint = "Fill of cast bars nobody can interrupt." },
            { key = "colors.interrupted", type = "color", label = "Interrupted", hint = "Cast bar colour when a cast is interrupted or fails." },
        } },
        { title = "Player", rows = {
            { key = "player.enabled", type = "toggle", label = "Player frame", hint = "Your name, level and health above the left bars.", reload = true },
            { key = "player.width", type = "range", min = 120, max = 360, step = 1, label = "Width" },
            { key = "player.healthText", type = "select", values = TEXT, label = "Health text", hint = "The numbers on your health bar." },
            { key = "player.percent", type = "toggle", label = "Health percent", hint = "The small % before the numbers." },
            { key = "player.numberSize", type = "range", min = 10, max = 32, step = 1, label = "Number size", hint = "Capped to fit inside the bar while the bars are on." },
            { key = "player.nameSize", type = "range", min = 8, max = 20, step = 1, label = "Name size" },
            { key = "player.bar", type = "toggle", label = "Health and power lines", hint = "Slim bars under your health and power numbers. The ring's arcs already show both." },
            { key = "player.barHeight", type = "range", min = 2, max = 12, step = 1, label = "Line height", hint = "Health and power lines alike." },
            { key = "player.combat", type = "toggle", label = "Combat badge", hint = "A red Combat chip while you're fighting." },
            { key = "player.resting", type = "toggle", label = "Resting badge", hint = "A Resting chip in inns and cities." },
            { key = "player.auras.enabled", type = "toggle", label = "Your buffs", hint = "Small buff icons above your name." },
            { key = "player.auras.size", type = "range", min = 12, max = 40, step = 1, label = "Buff size" },
            { key = "player.auras.max", type = "range", min = 1, max = 20, step = 1, label = "Most buffs shown" },
            { key = "player.auras.kind", type = "select", values = KINDS, label = "Show", hint = "Buffs, debuffs or both above your name." },
            { key = "player.auras.timers", type = "select", values = TIMERS, label = "Buff timers" },
        } },
        { title = "Player cast bar", rows = {
            { key = "player.castbar.enabled", type = "toggle", label = "Cast bar", hint = "Your cast bar above the minimap.", reload = true },
            { key = "player.castbar.width", type = "range", min = 80, max = 400, step = 1, label = "Width" },
            { key = "player.castbar.height", type = "range", min = 2, max = 30, step = 1, label = "Bar height" },
            { key = "player.castbar.style", type = "select", values = CASTSTYLE, label = "Text", hint = "Spell name above the bar, or inside a thicker bar." },
            { key = "player.castbar.icon", type = "toggle", label = "Spell icon" },
            { key = "player.castbar.latency", type = "toggle", label = "Latency", hint = "Shades the end of the bar you can't act on because of lag." },
        } },
        { title = "Pet and power", rows = {
            { key = "pet.enabled", type = "toggle", label = "Pet frame", hint = "Your pet's name, health and happiness above the right bars.", reload = true },
            { key = "pet.width", type = "range", min = 120, max = 360, step = 1, label = "Width" },
            { key = "pet.portrait", type = "toggle", label = "Pet portrait" },
            { key = "pet.happiness", type = "toggle", label = "Mood ring", hint = "Hunter pets: the portrait's ring turns green, yellow or red with your pet's happiness." },
            { key = "pet.auras.enabled", type = "toggle", label = "Pet auras", hint = "Your pet's debuffs (or buffs) in a row above its strip." },
            { key = "pet.auras.max", type = "range", min = 1, max = 16, step = 1, label = "Most pet auras shown" },
            { key = "pet.power", type = "toggle", label = "Your power", hint = "Your mana, rage or energy beside the ring, under the pet." },
            { key = "pet.powerText", type = "select", values = TEXT, label = "Power text" },
            { key = "pet.powerPercent", type = "toggle", label = "Power percent", hint = "The small \"72% mana\" after the numbers." },
            { key = "pet.powerSize", type = "range", min = 10, max = 32, step = 1, label = "Power number size" },
        } },
        { title = "Target", rows = {
            { key = "target.enabled", type = "toggle", label = "Target frame", hint = "Top centre: portrait, name, health and power.", reload = true },
            { key = "target.width", type = "range", min = 140, max = 500, step = 1, label = "Width" },
            { key = "target.height", type = "range", min = 6, max = 40, step = 1, label = "Health height" },
            { key = "target.powerHeight", type = "range", min = 0, max = 12, step = 1, label = "Power height", hint = "0 hides the power bar." },
            { key = "target.healthText", type = "select", values = TEXT, label = "Health text", hint = "Inside the bar on the left." },
            { key = "target.percent", type = "toggle", label = "Health percent", hint = "Inside the bar on the right." },
            { key = "target.portrait", type = "toggle", label = "Portrait" },
            { key = "target.classIcon", type = "toggle", label = "Class icon for players", hint = "Show a class icon instead of the face for players." },
            { key = "target.combo", type = "toggle", label = "Combo points", hint = "Rogues and druids: points on your target under its health." },
            { key = "target.threat", type = "toggle", label = "Threat glow", hint = "The health bar glows when you have the target's attention." },
        } },
        { title = "Target auras", rows = {
            { key = "target.auras.enabled", type = "toggle", label = "Auras", hint = "Icons under the target." },
            { key = "target.auras.kind", type = "select", values = KINDS, label = "Show" },
            { key = "target.auras.onlyMine", type = "toggle", label = "Only mine", hint = "Only auras you put on the target." },
            { key = "target.auras.size", type = "range", min = 12, max = 48, step = 1, label = "Size" },
            { key = "target.auras.max", type = "range", min = 1, max = 24, step = 1, label = "Most shown" },
            { key = "target.auras.timers", type = "select", values = TIMERS, label = "Timers" },
        } },
        { title = "Target cast bar", rows = {
            { key = "target.castbar.enabled", type = "toggle", label = "Cast bar", hint = "What your target is casting.", reload = true },
            { key = "target.castbar.width", type = "range", min = 80, max = 400, step = 1, label = "Width" },
            { key = "target.castbar.height", type = "range", min = 2, max = 30, step = 1, label = "Bar height" },
            { key = "target.castbar.style", type = "select", values = CASTSTYLE, label = "Text" },
            { key = "target.castbar.icon", type = "toggle", label = "Spell icon" },
        } },
        { title = "Target of target", rows = {
            { key = "targettarget.enabled", type = "toggle", label = "Target of target", hint = "A chip beside the target's health: who it's attacking.", reload = true },
            { key = "targettarget.width", type = "range", min = 60, max = 200, step = 1, label = "Width" },
        } },
        { title = "Focus", rows = {
            { key = "focus.enabled", type = "toggle", label = "Focus frame", hint = "A compact frame for your focus.", reload = true },
            { key = "focus.width", type = "range", min = 100, max = 360, step = 1, label = "Width" },
            { key = "focus.height", type = "range", min = 4, max = 30, step = 1, label = "Health height" },
            { key = "focus.powerHeight", type = "range", min = 0, max = 10, step = 1, label = "Power height" },
            { key = "focus.healthText", type = "select", values = TEXT, label = "Health text" },
            { key = "focus.auras.enabled", type = "toggle", label = "Auras" },
            { key = "focus.auras.onlyMine", type = "toggle", label = "Only mine" },
            { key = "focus.auras.max", type = "range", min = 1, max = 16, step = 1, label = "Most auras shown" },
            { key = "focus.castbar.enabled", type = "toggle", label = "Cast bar", reload = true },
            { key = "focus.castbar.width", type = "range", min = 80, max = 400, step = 1, label = "Cast bar width" },
        } },
        { title = "Party", rows = {
            { key = "party.enabled", type = "toggle", label = "Party frames", hint = "Your party on the left. Applies after /reload.", reload = true },
            { key = "party.player", type = "toggle", label = "Include yourself", hint = "Show yourself at the top of the party list." },
            { key = "party.label", type = "toggle", label = "PARTY label" },
            { key = "party.width", type = "range", min = 100, max = 300, step = 1, label = "Width" },
            { key = "party.height", type = "range", min = 2, max = 24, step = 1, label = "Bar height" },
            { key = "party.spacing", type = "range", min = 0, max = 40, step = 1, label = "Gap between members" },
            { key = "party.glyph", type = "select", values = { { "class", "Class" }, { "role", "Role" }, { "portrait", "Face" } }, label = "Ring icon", hint = "What's inside each member's ring." },
            { key = "party.healthText", type = "select", values = TEXT, label = "Health text" },
            { key = "party.debuffs", type = "select", values = { { "dispellable", "I can dispel" }, { "all", "All" }, { "none", "None" } }, label = "Debuff markers", hint = "Debuff icons beside each member." },
            { key = "party.debuffSize", type = "range", min = 10, max = 32, step = 1, label = "Debuff size" },
            { key = "party.range", type = "toggle", label = "Fade out of range" },
            { key = "party.threat", type = "toggle", label = "Threat glow", hint = "A member's ring glows when a monster is on them." },
            { key = "party.castbar", type = "toggle", label = "Cast bars", hint = "A thin cast bar under each member." },
        } },
        { title = "Raid", rows = {
            { key = "raid.enabled", type = "toggle", label = "Raid frames", hint = "A compact grid that replaces the party list in a raid.", reload = true },
            { key = "raid.width", type = "range", min = 40, max = 160, step = 1, label = "Cell width" },
            { key = "raid.height", type = "range", min = 16, max = 80, step = 1, label = "Cell height" },
            { key = "raid.perColumn", type = "range", min = 1, max = 40, step = 1, label = "Members per column" },
            { key = "raid.spacing", type = "range", min = 0, max = 20, step = 1, label = "Gap" },
            { key = "raid.groupBy", type = "select", values = { { "group", "Group" }, { "index", "Join order" } }, label = "Order", hint = "Columns by raid group, or in join order." },
            { key = "raid.healthText", type = "select", values = TEXT, label = "Health text" },
            { key = "raid.range", type = "toggle", label = "Fade out of range" },
            { key = "raid.dispel", type = "toggle", label = "Dispel highlight", hint = "Cells light up in the debuff's colour when you can dispel it." },
            { key = "raid.threat", type = "toggle", label = "Threat glow" },
        } },
        { title = "Boss", rows = {
            { key = "boss.enabled", type = "toggle", label = "Boss frames", hint = "Encounter bosses on the right, when the game has them.", reload = true },
            { key = "boss.width", type = "range", min = 100, max = 360, step = 1, label = "Width" },
            { key = "boss.height", type = "range", min = 6, max = 40, step = 1, label = "Health height" },
            { key = "boss.spacing", type = "range", min = 0, max = 60, step = 1, label = "Gap" },
            { key = "boss.castbar", type = "toggle", label = "Cast bars" },
            { key = "boss.auras.enabled", type = "toggle", label = "Debuffs", hint = "Your debuffs on each boss." },
        } },
        { title = "HUD ring", rows = {
            { key = "ring.enabled", type = "toggle", label = "HUD ring", hint = "Around the minimap: health on the left, power on the right, experience inside." },
            { key = "ring.size", type = "range", min = 120, max = 320, step = 1, label = "Size", hint = "Outer size when the ring has no minimap; round the minimap it fits the map." },
            { key = "ring.healthColor", type = "select", values = { { "health", "Green" }, { "class", "Class" } }, label = "Health colour", hint = "Green reads as health at a glance; class colour can look like mana for some classes." },
            { key = "ring.xp", type = "toggle", label = "Experience ring", hint = "The thin purple ring. Hidden at max level." },
            { key = "ring.rested", type = "toggle", label = "Rested experience", hint = "Shows rested experience ahead of your progress." },
            { key = "ring.trackAlpha", type = "range", min = 0, max = 1, step = 0.05, label = "Track darkness", hint = "How visible the empty part of the arcs is." },
        } },
    },
})

M.objects = {} -- every unit button, for refreshes
M.MEDIA = "Interface\\AddOns\\wai\\hud\\units\\media\\"
local guard = function(fn) return ns.core.guard(fn) end
M.guard = guard

-- Secrets -----------------------------------------------------------------------------------------

local secret = issecretvalue or function() return false end
M.secret = secret
local function plain(v)
    if secret(v) then return nil end
    return v
end
M.plain = plain

-- UnitIsPlayer can be secret for units whose identity is hidden: then they're not players to us.
function M.isPlayer(unit)
    return plain(UnitIsPlayer(unit)) == true
end

-- `fn(...)` or nil when it doesn't exist or throws: for APIs whose shape we're unsure of.
function M.try(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

-- Interpolation for StatusBar:SetValue; nil where the client has none.
function M.interp(smooth)
    local I = Enum and Enum.StatusBarInterpolation
    if not I then return nil end
    return smooth and I.ExponentialEaseOut or I.Immediate
end

function M.setBar(bar, cur, max, smooth)
    if secret(max) then bar:SetMinMaxValues(0, max) else bar:SetMinMaxValues(0, math.max(tonumber(max) or 1, 1)) end
    local i = M.interp(smooth)
    if i ~= nil then bar:SetValue(cur, i) else bar:SetValue(cur) end
end

-- Colours that may be secret (class colours of identity-secret units) go straight to the widget.
function M.paint(tex, c)
    if tex.SetStatusBarColor then tex:SetStatusBarColor(c[1], c[2], c[3]) else tex:SetVertexColor(c[1], c[2], c[3]) end
end

-- Numbers ------------------------------------------------------------------------------------------

-- Blizzard's formatters take secrets and hand back secret strings, which concatenate.
function M.num(v)
    local short = M.db and M.db.numbers == "short"
    local fn = short and AbbreviateNumbers or BreakUpLargeNumbers or AbbreviateNumbers
    if fn then return fn(v) end
    if secret(v) then return "" end
    return tostring(v)
end

local function scale100()
    return CurveConstants and CurveConstants.ScaleTo100
end

-- "88%" for health or power; nil when the client can't format a secret percent.
function M.percent(unit, power)
    local p
    if power then
        if UnitPowerPercent then p = M.try(UnitPowerPercent, unit, (UnitPowerType(unit)), false, scale100()) end
        if type(p) == "nil" then
            local cur, max = plain(UnitPower(unit)), plain(UnitPowerMax(unit))
            if cur and max then p = max > 0 and cur / max * 100 or 0 end
        end
    else
        if UnitHealthPercent then p = M.try(UnitHealthPercent, unit, true, scale100()) end
        if type(p) == "nil" then
            local cur, max = plain(UnitHealth(unit)), plain(UnitHealthMax(unit))
            if cur and max then p = max > 0 and cur / max * 100 or 0 end
        end
    end
    if type(p) == "nil" then return nil end
    if secret(p) then
        local round = C_StringUtil and C_StringUtil.RoundToNearestString
        if not round then return nil end
        local text = round(p)
        -- Secret strings concatenate on the client; if this one won't, the bare number will do.
        local ok, out = pcall(function() return text .. "%" end)
        if ok then return out end
        return text
    end
    return ("%d%%"):format(math.floor(p + 0.5))
end

-- Dead, Ghost or Offline when the client says so plainly; nil otherwise.
function M.status(unit)
    if plain(UnitIsConnected(unit)) == false and M.isPlayer(unit) then return "Offline" end
    if UnitIsGhost and plain(UnitIsGhost(unit)) then return "Ghost" end
    if plain(UnitIsDead(unit)) then return "Dead" end
end


-- Health or power (current, or max). Never `power and UnitPower(u) or UnitHealth(u)`: `or` tests the
-- value, and a secret can't be tested.
function M.amount(u, power, max)
    if power then
        if max then return UnitPowerMax(u) end
        return UnitPower(u)
    end
    if max then return UnitHealthMax(u) end
    return UnitHealth(u)
end

local MAXSEP = "|cff9298a3 / "
local formats = {
    none = function() return "" end,
    percent = function(u, power)
        local p = M.percent(u, power)
        if type(p) == "nil" then return "" end
        return p
    end,
    current = function(u, power) return M.num(M.amount(u, power)) end,
    -- The maximum in muted grey, so the current value is what you read.
    ["current-max"] = function(u, power)
        if power then return M.num(UnitPower(u)) .. MAXSEP .. M.num(UnitPowerMax(u)) .. "|r" end
        return M.num(UnitHealth(u)) .. MAXSEP .. M.num(UnitHealthMax(u)) .. "|r"
    end,
    ["current-percent"] = function(u, power)
        local p = M.percent(u, power)
        local cur = M.num(M.amount(u, power))
        if type(p) == "nil" then return cur end
        return cur .. " · " .. p
    end,
    deficit = function(u, power)
        local missing
        if not power and UnitHealthMissing then missing = UnitHealthMissing(u) end
        if type(missing) == "nil" then
            local cur = plain(M.amount(u, power))
            local max = plain(M.amount(u, power, true))
            if not (cur and max) then return "" end
            missing = max - cur
        end
        if not secret(missing) and missing <= 0 then return "" end
        return "-" .. M.num(missing)
    end,
}

-- A health or power text in one of the TEXT formats. Never throws: if a secret slips through a
-- formatter the client lacks, it falls back to a single number, then to nothing.
function M.text(unit, mode, power)
    if not power then
        local s = M.status(unit)
        if s then return s end
    end
    local fn = formats[mode] or formats.none
    local ok, s = pcall(fn, unit, power)
    if ok and type(s) ~= "nil" then return s end
    ok, s = pcall(formats.current, unit, power)
    if ok and type(s) ~= "nil" then return s end
    return ""
end

-- Colours ------------------------------------------------------------------------------------------

local valueCurve
local function byValue(unit)
    if valueCurve == nil then
        valueCurve = false
        if C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor then
            local ok, curve = pcall(function()
                local c = C_CurveUtil.CreateColorCurve()
                if Enum and Enum.LuaCurveType then c:SetType(Enum.LuaCurveType.Linear) end
                c:AddPoint(0, CreateColor(0.85, 0.26, 0.25, 1))
                c:AddPoint(0.5, CreateColor(0.91, 0.77, 0.28, 1))
                c:AddPoint(1, CreateColor(0.31, 0.75, 0.42, 1))
                return c
            end)
            if ok then valueCurve = curve end
        end
    end
    if not (valueCurve and UnitHealthPercent) then return nil end
    local color = M.try(UnitHealthPercent, unit, true, valueCurve)
    if type(color) == "nil" or secret(color) then return nil end
    local r, g, b = color:GetRGBA()
    return { r, g, b }
end

-- A class colour; secret class tokens go through C_ClassColor instead of indexing a table.
function M.classColor(class)
    if type(class) == "nil" then return nil end
    if secret(class) then
        local c = C_ClassColor and C_ClassColor.GetClassColor and M.try(C_ClassColor.GetClassColor, class)
        if not c then return nil end
        local r, g, b = c:GetRGBA()
        return { r, g, b }
    end
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b } end
end

function M.unitClassColor(unit)
    if not M.isPlayer(unit) then return nil end
    local _, class = UnitClass(unit)
    return M.classColor(class)
end

function M.reactionColor(unit)
    local r = plain(UnitReaction(unit, "player"))
    if r and E.colors.reaction[r] then return E.colors.reaction[r] end
    if plain(UnitCanAttack("player", unit)) then
        return plain(UnitIsEnemy("player", unit)) and E.colors.reaction[1] or E.colors.reaction[4]
    end
    return E.colors.reaction[5]
end

-- What a health bar is painted: grey when gone, then by value, class or reaction per the options.
function M.healthColor(unit)
    local db = M.db
    if plain(UnitIsConnected(unit)) == false then return E.colors.disconnected end
    if plain(UnitIsDeadOrGhost(unit)) then return E.colors.dead end
    if plain(UnitIsTapDenied(unit)) and not (UnitPlayerControlled and plain(UnitPlayerControlled(unit))) then return E.colors.tapped end
    if db.valueColor then
        local c = byValue(unit)
        if c then return c end
    end
    if db.classColor then
        local c = M.unitClassColor(unit)
        if c then return c end
    end
    if db.reactionColor and not M.isPlayer(unit) then return M.reactionColor(unit) end
    return db.colors.health
end

function M.powerColor(unit)
    local _, token = UnitPowerType(unit)
    token = plain(token)
    if token and E.colors.power[token] then return E.colors.power[token] end
    local c = token and PowerBarColor and PowerBarColor[token]
    if c then return { c.r, c.g, c.b } end
    return E.colors.power.MANA
end

-- Level colour against yours, as r, g, b.
function M.levelColor(level)
    if not level or level < 1 then return 1, 0.32, 0.32 end
    local fn = GetCreatureDifficultyColor or GetQuestDifficultyColor
    local c = fn and M.try(fn, level)
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    return C.text[1], C.text[2], C.text[3]
end

function M.hexOf(r, g, b)
    return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Dispel types as the client's step curve keys them (FOREVER-API.md), for debuff borders.
local DISPEL = { [0] = "none", "Magic", "Curse", "Disease", "Poison", "Bleed" }
local dispelCurve
function M.dispelCurve()
    if dispelCurve ~= nil then return dispelCurve or nil end
    dispelCurve = false
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor and Enum and Enum.LuaCurveType) then return nil end
    local ok, curve = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:SetType(Enum.LuaCurveType.Step)
        for i = 0, 5 do
            local col = E.colors.debuff[DISPEL[i]] or E.colors.debuff.none
            c:AddPoint(i, CreateColor(col[1], col[2], col[3], 1))
        end
        return c
    end)
    if ok then dispelCurve = curve end
    return dispelCurve or nil
end

-- The colour of one aura's dispel type: via the curve when fields are secret, else by name.
function M.dispelColor(unit, aura)
    local curve = M.dispelCurve()
    if curve and aura.auraInstanceID and C_UnitAuras.GetAuraDispelTypeColor then
        local c = M.try(C_UnitAuras.GetAuraDispelTypeColor, unit, aura.auraInstanceID, curve)
        if c then
            local r, g, b = c:GetRGBA()
            return { r, g, b, 1 }
        end
    end
    local name = plain(aura.dispelName)
    return name and E.colors.debuff[name] or E.colors.debuff.none
end

-- Blizzard frames -----------------------------------------------------------------------------------

-- What each unit type replaces. Killed once at login for the types that are on; turning one off
-- brings Blizzard's back after a reload.
local BLIZZARD = {
    player = { "PlayerFrame" },
    target = { "TargetFrame", "ComboFrame", "ComboPointPlayerFrame" },
    targettarget = { "TargetFrameToT" },
    focus = { "FocusFrame", "TargetofFocusFrame" },
    pet = { "PetFrame" },
    party = { "PartyFrame", "CompactPartyFrame", "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" },
    raid = { "CompactRaidFrameContainer", "CompactRaidFrameManager" },
    boss = { "Boss1TargetFrame", "Boss2TargetFrame", "Boss3TargetFrame", "Boss4TargetFrame", "Boss5TargetFrame" },
}
local CASTBARS = { player = { "CastingBarFrame", "PlayerCastingBarFrame" }, target = { "TargetFrameSpellBar" }, focus = { "FocusFrameSpellBar" } }

function M.killBlizzard()
    local db = M.db
    for key, names in pairs(BLIZZARD) do
        if db[key].enabled then
            for _, name in ipairs(names) do E.kill(name) end
        end
    end
    for key, names in pairs(CASTBARS) do
        if db[key].castbar.enabled then
            for _, name in ipairs(names) do E.kill(name) end
        end
    end
    if db.raid.enabled and CompactRaidFrameManager_SetSetting then
        pcall(CompactRaidFrameManager_SetSetting, "IsShown", "0")
    end
end

-- Lifecycle ------------------------------------------------------------------------------------------

function M.refreshAll()
    for _, b in ipairs(M.objects) do
        if b.Refresh then b:Refresh() end
    end
end

-- Range fade and target of target have no reliable events, so a light ticker polls them.
function M.tick()
    for _, b in ipairs(M.objects) do
        if b.poll and b:IsVisible() then b:poll() end
    end
end

function M:Initialize()
    for _, build in ipairs(M.builders) do guard(build)() end
    M.killBlizzard()
    if M.buildRing then M.ring = M.buildRing() end
    E.on("PLAYER_ENTERING_WORLD", M.refreshAll)
    E.on("GROUP_ROSTER_UPDATE", function()
        M.refreshAll()
        if M.arrange then E.afterCombat("units:arrange", M.arrange) end
    end)
    if C_Timer and C_Timer.NewTicker then M.ticker = C_Timer.NewTicker(0.2, guard(M.tick)) end
    -- A /reload in combat logs in under lockdown: sizing secure frames then would be blocked.
    E.afterCombat("update:units", function() self:Update() end)
end

-- Re-applies every option. The engine runs this after combat for us (secure = true).
function M:Update()
    for _, apply in ipairs(M.appliers) do guard(apply)(self.db) end
    if M.ring then guard(M.ring.Apply)(M.ring, self.db.ring) end
    M.refreshAll()
end

-- Builders register here as their files load; Initialize runs them in order.
M.builders, M.appliers = {}, {}
function M.add(build, apply)
    M.builders[#M.builders + 1] = build
    if apply then M.appliers[#M.appliers + 1] = apply end
end
