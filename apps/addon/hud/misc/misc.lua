-- Misc: the smaller pieces ElvUI keeps under "Misc" and "Blizzard": the loot feed and what auto
-- loot leaves behind, group loot rolls, the AFK screen, the combat error filter, raid tools, and movers for the Blizzard frames
-- that are left on screen. Each lives in its own file (misc.xml) and registers a part here; parts
-- initialise one by one so a client difference in one can't take the others down.
--
-- Not here, on purpose: an interrupt announcer (the combat log is closed to addons on Forever) and
-- a threat meter (UnitThreatSituation can be secret, with nothing secret-safe to drive a bar).

local _, ns = ...
local E = ns.E

local M = E.module("misc", {
    label = "Loot & misc",
    order = 46,
    defaults = {
        loot = true, rolls = true,
        feed = true, feedTime = 5, feedLines = 6, feedQuality = 0, feedMoney = true, feedRolls = false,
        afk = true,
        errors = true, errorSize = 14,
        raid = true,
        mirror = true, durability = 1, armour = true, armourAt = 25, talkingHead = false,
    },
    options = {
        { title = "Loot", rows = {
            { key = "loot", type = "toggle", reload = true, label = "No loot window", hint = "Loot goes to the feed. Anything auto loot can't take waits in a small row of items above it: click one to take it." },
            { key = "rolls", type = "toggle", reload = true, label = "wai loot rolls", hint = "Need, Greed and Pass on group loot as wai cards, with icon buttons." },
        } },
        { title = "Loot feed", rows = {
            { key = "feed", type = "toggle", label = "Loot feed", hint = "What you loot rises on screen: + icon, name and count, then fades." },
            { key = "feedTime", type = "range", min = 2, max = 12, step = 1, label = "Seconds on screen", hint = "How long each line stays before it floats away." },
            { key = "feedLines", type = "range", min = 3, max = 10, step = 1, label = "Lines", hint = "At most this many at once; the oldest leaves first." },
            { key = "feedQuality", type = "select", label = "Smallest quality", hint = "Items below it stay out of the feed. Quest items always show.",
              values = { { 0, "Poor" }, { 1, "Common" }, { 2, "Uncommon" }, { 3, "Rare" }, { 4, "Epic" } } },
            { key = "feedMoney", type = "toggle", label = "Money", hint = "Gold, silver and copper you loot, added up while it keeps coming." },
            { key = "feedRolls", type = "toggle", label = "Group roll results", hint = "Who won every group roll. Off: only your own (your wins, and who beat you on what you rolled for)." },
        } },
        { title = "Away", rows = {
            { key = "afk", type = "toggle", label = "AFK screen", hint = "Dims the screen while you're away. Any key or click hides it." },
        } },
        { title = "Errors", rows = {
            { key = "errors", type = "toggle", label = "Quiet errors in combat", hint = "Hides \"Not enough mana\", \"Out of range\" and the like while you fight." },
            { key = "errorSize", type = "range", min = 10, max = 24, step = 1, label = "Error text size", hint = "The red messages at the top of the screen." },
        } },
        { title = "Group", rows = {
            { key = "raid", type = "toggle", label = "Raid tools", hint = "Ready check, role check, markers and raid convert, when you lead or assist." },
        } },
        { title = "Blizzard frames", rows = {
            { key = "mirror", type = "toggle", reload = true, label = "wai breath bars", hint = "Breath and fatigue as wai bars." },
            { key = "armour", type = "toggle", reload = true, label = "wai armour card", hint = "Damaged gear as a wai card instead of the game's armour figure." },
            { key = "armourAt", type = "range", min = 5, max = 100, step = 5, label = "Show it at", hint = "The card shows once any piece is this worn (percent left)." },
            { key = "durability", type = "range", min = 0.5, max = 1.5, step = 0.05, label = "Armour size", hint = "The card, or the game's figure." },
            { key = "talkingHead", type = "toggle", reload = true, label = "Talking heads", hint = "The game's NPC dialogue box. Off hides it." },
        } },
    },
})

-- The game's own Auto Loot setting, shown over the page with a button to flip it. It's the player's
-- Blizzard option: wai never takes loot itself, it only offers the switch.
function M.banner()
    local on = GetCVarBool and GetCVarBool("autoLootDefault")
    if on then
        return { text = "Auto Loot is on (a game setting): loot goes straight to your bags and shows in the feed. Hold Shift while looting to pick items yourself.",
            button = "Turn Auto Loot off", onClick = function() SetCVar("autoLootDefault", "0") end }
    end
    return { text = "Auto Loot is off (a game setting): each corpse opens a small row of items to click. With it on, loot goes straight to your bags.",
        button = "Turn Auto Loot on", onClick = function() SetCVar("autoLootDefault", "1") end }
end

-- Shared by the loot parts. They live here, in a file the client has always had, so loot.lua and
-- rolls.lua still work after an update that a /reload picked up before the restart that loads
-- feed.lua and the glyphs (a missing texture just draws nothing).
local MEDIA = "Interface\\AddOns\\wai\\hud\\misc\\media\\"
M.glyphs = { need = MEDIA .. "need.tga", greed = MEDIA .. "greed.tga", disenchant = MEDIA .. "disenchant.tga", pass = MEDIA .. "pass.tga" }

function M.quality(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return { c.r, c.g, c.b, 1 } end
    return ns.E.C.text
end

-- Parts in load order: { name, init = fn, update = fn }.
M.parts = {}
function M.part(name, init, update)
    M.parts[#M.parts + 1] = { name = name, init = init, update = update }
end

function M:Initialize()
    for _, p in ipairs(self.parts) do
        local ok, err = pcall(p.init)
        if ok then p.ready = true else ns.core.report("ui misc " .. p.name .. ": " .. tostring(err)) end
    end
end

function M:Update()
    for _, p in ipairs(self.parts) do
        if p.ready and p.update then ns.core.guard(p.update)() end
    end
end

-- Keeps a Blizzard frame on a wai mover. Edit mode and Blizzard's layout managers move some of
-- these back (DurabilityFrame, the widget containers, BNToastFrame), so SetPoint is hooked and the
-- frame put back, out of combat when it's protected. Returns the holder, or nil if the frame
-- doesn't exist on this client.
function M.hold(frame, name, label, default, w, h, keys)
    if type(frame) == "string" then frame = _G[frame] end
    if not frame or not frame.SetPoint then return nil end
    local holder = CreateFrame("Frame", "WaiHold" .. name, UIParent)
    holder:SetSize(w or math.max(frame:GetWidth() or 0, 20), h or math.max(frame:GetHeight() or 0, 20))
    local point = default[1]
    local busy
    local function stick()
        busy = true
        local ok, err = pcall(function()
            frame:ClearAllPoints()
            frame:SetPoint(point, holder, point)
        end)
        busy = false
        if not ok then error(err, 0) end
    end
    local function place()
        if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
            return E.afterCombat("hold:" .. name, stick)
        end
        stick()
    end
    -- The old layout manager skips frames marked like this.
    frame.ignoreFramePositionManager = true
    hooksecurefunc(frame, "SetPoint", ns.core.guard(function(_, _, rel)
        if busy or rel == holder or rel == holder:GetName() then return end
        place()
    end))
    place()
    E.mover(holder, name, label, default, { module = "misc", keys = keys })
    return holder
end
