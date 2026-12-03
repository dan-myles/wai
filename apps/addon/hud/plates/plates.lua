-- Nameplates: wai's own plate on top of every Blizzard nameplate, in the HUD's language (DESIGN.md):
-- a dark slate health bar with a hairline border and a faint sheen, Friz names with the wai shadow,
-- a soft gold glow on the target, a cast bar under it, your own debuffs above and crowd control and defensives large on the left.
--
-- Blizzard still owns the plate frames: it pools them and places them in the world. We build one
-- frame per Blizzard plate the first time we see it and reuse it for every unit that plate shows,
-- so ours pool with theirs. Everything updates from events, and auras from the client's own containers; the only OnUpdates
-- are a cast bar without duration objects and one module-wide mouseover watcher.
--
-- Files, in load order: plates.lua (this: the module, its options, shared helpers), filters.lua
-- (colours, curves, style filters, quest mobs), plate.lua (the frame), cast.lua, auras.lua and
-- manager.lua (the plate lifecycle, hiding Blizzard's, CVars).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local hex = T.hex

local HEALTH_TEXT = { { "none", "None" }, { "percent", "Percent" }, { "current", "Value" }, { "both", "Value and percent" } }

local M = E.module("plates", {
    label = "Nameplates",
    order = 40,
    defaults = {
        width = 140, scale = 1, targetScale = 1.12, alpha = 0.6, mouseover = true,
        classColors = true, quest = true,
        health = { height = 10, text = "percent", targetText = "both", textSize = 9 },
        minionScale = 0.8,
        name = { size = 10, level = true },
        cast = { enabled = true, height = 9, textSize = 8, target = true },
        pvp = { classIcons = true },
        debuffs = { enabled = true, onlyMine = true, size = 20, count = 5, position = "above", buffs = false },
        major = { enabled = true, size = 24, count = 2 },
        target = { glow = true, arrows = false },
        threat = { mode = "off" },
        friendly = { players = true, npcs = true },
        colors = {
            hostile = hex("D8433F"), neutral = hex("E8C547"), friendly = hex("4FBF6A"), tapped = hex("7A7F88"),
            threatGood = hex("4FBF6A"), threatWarn = hex("E0943A"), threatBad = hex("D8433F"),
            cast = hex("C9A24B"), shielded = hex("7A7F88"),
        },
        filters = {
            units = "", color = hex("3FA0FF"), scale = 1.15,
            casts = "", important = true, castColor = hex("FF6A3D"),
            execute = 0, executeColor = hex("9A6BFF"),
        },
        cvars = {
            manage = true, stacking = true, enemyMinions = true, enemyPets = true,
            friendlyPlayers = true, friendlyNPCs = true, friendlyMinions = false, friendlyPets = false,
        },
        names = { own = false, pets = false, target = false },
    },
    options = {
        { title = "Size", rows = {
            { key = "width", type = "range", min = 80, max = 260, step = 1, label = "Width", hint = "How wide each nameplate is" },
            { key = "health.height", type = "range", min = 4, max = 30, step = 1, label = "Health bar height" },
            { key = "cast.height", type = "range", min = 4, max = 24, step = 1, label = "Cast bar height" },
            { key = "scale", type = "range", min = 0.5, max = 2, step = 0.05, label = "Scale", hint = "Size of every nameplate" },
            { key = "targetScale", type = "range", min = 1, max = 1.6, step = 0.01, label = "Target scale", hint = "How much bigger your target's plate is" },
            { key = "minionScale", type = "range", min = 0.5, max = 1, step = 0.05, label = "Pets and totems", hint = "Size of plates for pets, totems and guardians, so the real enemies stand out" },
            { key = "alpha", type = "range", min = 0.1, max = 1, step = 0.05, label = "Other plates' opacity", hint = "Fades plates that aren't your target while you have one" },
        } },
        { title = "Text", rows = {
            { key = "name.size", type = "range", min = 7, max = 18, step = 1, label = "Name size" },
            { key = "name.level", type = "toggle", label = "Show level", hint = "Level before the name in difficulty colour; a gold dragon marks elites, silver rares, a skull bosses" },
            { key = "health.text", type = "select", values = HEALTH_TEXT, label = "Health text", hint = "Shown above the right end of the bar" },
            { key = "health.targetText", type = "select", values = HEALTH_TEXT, label = "Target's health text", hint = "Your target's plate can show more, like its health value" },
            { key = "health.textSize", type = "range", min = 7, max = 16, step = 1, label = "Health text size" },
            { key = "cast.textSize", type = "range", min = 6, max = 14, step = 1, label = "Cast text size" },
        } },
        { title = "Target", rows = {
            { key = "target.glow", type = "toggle", label = "Gold glow on target", hint = "A soft gold glow and border around your target's health bar" },
            { key = "target.arrows", type = "toggle", label = "Target arrows", hint = "Small gold arrows either side of your target's plate" },
            { key = "mouseover", type = "toggle", label = "Mouseover highlight", hint = "Brightens the plate under your mouse" },
        } },
        { title = "Colours", rows = {
            { key = "classColors", type = "toggle", label = "Class colours for players", hint = "Players' health bars in their class colour instead of hostile/friendly" },
            { key = "pvp.classIcons", type = "toggle", label = "Class icons on enemy players", hint = "Their class icon before the name" },
            { key = "colors.hostile", type = "color", label = "Hostile" },
            { key = "colors.neutral", type = "color", label = "Neutral" },
            { key = "colors.friendly", type = "color", label = "Friendly" },
            { key = "colors.tapped", type = "color", label = "Tapped", hint = "Mobs someone else has tagged" },
        } },
        { title = "Threat", rows = {
            { key = "threat.mode", type = "select", values = { { "off", "Off" }, { "tank", "Tank" }, { "dps", "DPS" } }, label = "Threat colours", hint = "Tank: green while you hold aggro. DPS: green while you don't" },
            { key = "colors.threatGood", type = "color", label = "Safe threat" },
            { key = "colors.threatWarn", type = "color", label = "Threat changing", hint = "Losing aggro as a tank, about to pull it as DPS" },
            { key = "colors.threatBad", type = "color", label = "Bad threat" },
        } },
        { title = "Cast bar", rows = {
            { key = "cast.enabled", type = "toggle", label = "Show cast bars", hint = "Spell icon, name and time under the health bar" },
            { key = "cast.target", type = "toggle", label = "Cast target", hint = "Who the spell is aimed at, under the bar; YOU in red when it's you" },
            { key = "colors.cast", type = "color", label = "Interruptible cast" },
            { key = "colors.shielded", type = "color", label = "Uninterruptible cast", hint = "Shown with a shield" },
        } },
        { title = "Debuffs", rows = {
            { key = "debuffs.enabled", type = "toggle", label = "Show debuffs" },
            { key = "debuffs.onlyMine", type = "toggle", label = "Only my debuffs", hint = "Hide debuffs other players put on the unit" },
            { key = "debuffs.size", type = "range", min = 12, max = 40, step = 1, label = "Icon size" },
            { key = "debuffs.count", type = "range", min = 1, max = 10, step = 1, label = "Most icons" },
            { key = "debuffs.position", type = "select", values = { { "above", "Above" }, { "below", "Below" } }, label = "Position", hint = "Above the name or under the cast bar" },
            { key = "debuffs.buffs", type = "toggle", label = "Enemy buffs", hint = "Also show buffs on enemies; blue borders are magic you can purge or steal" },
        } },
        { title = "Crowd control & defensives", rows = {
            { key = "major.enabled", type = "toggle", label = "Show CC and defensives", hint = "Larger icons left of the bars: crowd control from others, then big defensives and immunities (gold)" },
            { key = "major.size", type = "range", min = 14, max = 44, step = 1, label = "Icon size" },
            { key = "major.count", type = "range", min = 1, max = 4, step = 1, label = "Most of each" },
        } },
        { title = "Friendly", rows = {
            { key = "friendly.players", type = "toggle", label = "Names only for friendly players", hint = "Class-coloured names, no bars" },
            { key = "friendly.npcs", type = "toggle", label = "Names only for friendly NPCs" },
            { key = "quest", type = "toggle", label = "Quest mob marker", hint = "A gold ! beside mobs you still need for a quest" },
        } },
        { title = "Floating names", rows = {
            { key = "names.own", type = "toggle", label = "Your own name", hint = "The game's name over your character" },
            { key = "names.pets", type = "toggle", label = "Pet names", hint = "The game's names over your pet and other friendly pets, guardians and totems" },
            { key = "names.target", type = "toggle", label = "Your target's name", hint = "The game's large name over whatever you target, even your pet or a corpse; the target frame already names it" },
        } },
        { title = "Style filters", rows = {
            { key = "filters.units", type = "text", label = "Highlighted mobs", hint = "Comma-separated NPC names or NPC IDs, e.g. \"Hogger, 448\"; their plates get the highlight colour and scale" },
            { key = "filters.color", type = "color", label = "Highlight border" },
            { key = "filters.scale", type = "range", min = 1, max = 1.6, step = 0.01, label = "Highlight scale" },
            { key = "filters.casts", type = "text", label = "Important casts", hint = "Comma-separated spell names or IDs, e.g. \"Fear, 8122\"; their cast bars turn the important colour" },
            { key = "filters.important", type = "toggle", label = "Blizzard's important spells", hint = "Also colour casts the game marks as important" },
            { key = "filters.castColor", type = "color", label = "Important cast colour" },
            { key = "filters.execute", type = "range", min = 0, max = 50, step = 1, label = "Execute range %", hint = "Health bars under this percent turn the execute colour; 0 is off" },
            { key = "filters.executeColor", type = "color", label = "Execute colour" },
        } },
        { title = "Game settings", rows = {
            { key = "cvars.manage", type = "toggle", label = "Let wai set nameplate CVars", hint = "Off puts back the game settings you had before" },
            { key = "cvars.stacking", type = "toggle", label = "Stack enemy plates", hint = "Plates push apart instead of overlapping" },
            { key = "cvars.enemyMinions", type = "toggle", label = "Enemy minions" },
            { key = "cvars.enemyPets", type = "toggle", label = "Enemy pets" },
            { key = "cvars.friendlyPlayers", type = "toggle", label = "Friendly players", hint = "wai's name plates instead of the game's floating names" },
            { key = "cvars.friendlyNPCs", type = "toggle", label = "Friendly NPCs", hint = "wai's name plates instead of the game's floating NPC names" },
            { key = "cvars.friendlyMinions", type = "toggle", label = "Friendly minions" },
            { key = "cvars.friendlyPets", type = "toggle", label = "Friendly pets" },
        } },
    },
})

M.MEDIA = "Interface\\AddOns\\wai\\hud\\plates\\media\\"
M.GAP = 3                -- between the bars, and between the bar and the name line
M.BORDER = T.alpha(C.shadow, 0.9)
M.frames = {}            -- every frame we built, one per Blizzard plate
M.built = {}             -- Blizzard plate -> our frame
M.units = {}             -- unit token -> our frame, for plates on screen now
M.curves = {}            -- execute curves by base colour; cleared when options change
M.Plate = {}             -- methods every plate frame gets (plate.lua, cast.lua, auras.lua)

-- Secret values ----------------------------------------------------------------------------------
-- Unit data on Forever can be secret: never compare, measure or truth-test it. These helpers keep
-- every such check in one place.

local function secret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end
M.secret = secret

-- The value when it's readable, nil when it's secret.
function M.plain(v)
    if secret(v) then return nil end
    return v
end

-- Whether a value is there, without truth-testing a secret.
function M.has(v)
    return secret(v) or v ~= nil
end

local function after(ok, ...)
    if ok then return ... end
end

-- Calls an API that may be missing or throw on Forever; returns its results or nothing.
function M.try(fn, ...)
    if type(fn) ~= "function" then return end
    return after(pcall(fn, ...))
end

-- The first result of an API when it's present, doesn't throw and isn't secret.
function M.ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not secret(v) then return v end
end

-- SetText for values that may be secret (SetText takes them; `or ""` would truth-test them).
function M.text(fs, v)
    if secret(v) then fs:SetText(v) else fs:SetText(v ~= nil and v or "") end
end

-- Style ------------------------------------------------------------------------------------------

-- Re-sizes a HUD FontString; SetFontObject drops the wai shadow, so it goes back on.
function M.font(fs, size)
    fs:SetFontObject(T.font("display", size))
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.9)
end

function M.code(c)
    return ("|cff%02x%02x%02x"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end

function M.colorObject(c)
    if not CreateColor then return nil end
    return CreateColor(c[1], c[2], c[3], c[4] or 1)
end
