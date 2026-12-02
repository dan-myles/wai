-- Gear: wai's own levelling-gear advisor. It scores every item with stat weights for the player's
-- class, spec and level (weights.lua, score.lua), compares it with what they wear, and marks the
-- upgrades wherever gear shows up: bags, tooltips, the character sheet, loot and roll frames, quest
-- rewards (with the best pick) and vendors. The agent asks the same numbers with the `gear` query.
-- Scoring approach inspired by Forever Leveling BiS (Thunder); see weights.lua for the weights' source.
--
-- This file: the module and its options, gain and threshold (ns.gear, which bags, the loot window and
-- roll cards call too), the upgrade mark every surface draws, and when to re-score. score.lua: stats,
-- weights and the class rules; surfaces.lua: tooltips, paper doll, quest rewards, merchant;
-- describe.lua: the agent's query. Marks only inform: nothing here equips, buys, loots or rolls.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local GREEN, BLUE = C.uncommon, C.rare

local G = {}
ns.gear = G

-- Specs per class in talent-tab order (Forever has talent trees but no spec API), and the usual
-- levelling one for a character with no talent points yet.
G.SPECS = {
    WARRIOR = { "arms", "fury", "protection" },
    PALADIN = { "holy", "protection", "retribution" },
    HUNTER = { "beastmastery", "marksmanship", "survival", "survivalmelee" },
    ROGUE = { "assassination", "combat", "subtlety" },
    PRIEST = { "discipline", "holy", "shadow" },
    SHAMAN = { "elemental", "enhancement", "restoration" },
    MAGE = { "arcane", "fire", "frost" },
    WARLOCK = { "affliction", "demonology", "destruction" },
    DRUID = { "balance", "feral", "bear", "restoration" },
}
G.LEVELLING = {
    WARRIOR = "arms", PALADIN = "retribution", HUNTER = "beastmastery", ROGUE = "combat", PRIEST = "shadow",
    SHAMAN = "enhancement", MAGE = "frost", WARLOCK = "affliction", DRUID = "feral",
}
G.SPEC_LABEL = {
    arms = "Arms", fury = "Fury", protection = "Protection", holy = "Holy", retribution = "Retribution",
    beastmastery = "Beast Mastery", marksmanship = "Marksmanship", survival = "Survival (ranged)",
    survivalmelee = "Survival (melee)", assassination = "Assassination", combat = "Combat", subtlety = "Subtlety",
    discipline = "Discipline", shadow = "Shadow", elemental = "Elemental", enhancement = "Enhancement",
    restoration = "Restoration", arcane = "Arcane", fire = "Fire", frost = "Frost", affliction = "Affliction",
    demonology = "Demonology", destruction = "Destruction", balance = "Balance", feral = "Feral (cat)", bear = "Feral (bear)",
}

local specDefaults = {}
for class in pairs(G.SPECS) do specDefaults[class] = "auto" end

local M = E.module("gear", {
    label = "Gear",
    order = 65,
    defaults = {
        specs = specDefaults,
        armorType = false,
        threshold = 2,
        tooltip = true,
        otherSpecs = false,
        later = true,
        character = true,
        loot = true,
        quest = true,
        best = true,
        merchant = true,
    },
    options = {
        { title = "Scoring", rows = {
            -- The player's own class's spec row is added at login (G.specRow): each class has its own.
            { key = "armorType", type = "toggle", label = "Best armour type only", hint = "Only mark armour of your class's heaviest type (mail for a warrior before 40, plate after), never lighter." },
            { key = "threshold", type = "range", min = 0, max = 50, step = 1, label = "Least gain to mark (%)", hint = "Only gear at least this much better than what it replaces gets an arrow, here and in the bags. 0 marks any gain." },
        } },
        { title = "Tooltips", rows = {
            { key = "tooltip", type = "toggle", label = "Upgrade line on items", hint = "How much better or worse an item is than what you wear, for your spec." },
            { key = "otherSpecs", type = "toggle", label = "Other specs", hint = "Also a line for each of your class's other specs the item is an upgrade for." },
            { key = "later", type = "toggle", label = "Higher-level gear", hint = "Gear you can't wear yet: how much better it will be at the level it needs." },
        } },
        { title = "Marks", rows = {
            { key = "character", type = "toggle", label = "Character sheet", hint = "An arrow on each gear slot you carry an upgrade for in your bags." },
            { key = "loot", type = "toggle", label = "Loot and rolls", hint = "Arrows and the gain on upgrades in the wai loot window and loot rolls." },
            { key = "quest", type = "toggle", label = "Quest rewards", hint = "Arrows and the gain on reward choices that beat your gear." },
            { key = "best", type = "toggle", label = "Best reward", hint = "Highlights the reward choice with the biggest upgrade, or the one that sells for the most when none is an upgrade." },
            { key = "merchant", type = "toggle", label = "Vendors", hint = "Arrows and the gain on gear a vendor sells." },
        } },
    },
})
G.module = M

-- The spec row for one class, added to the Scoring group for the player's class.
function G.specRow(class)
    local values = { { "auto", "From talents" } }
    for _, s in ipairs(G.SPECS[class] or {}) do values[#values + 1] = { s, G.SPEC_LABEL[s] or s } end
    return { key = "specs." .. class, type = "select", values = values, label = "Spec",
        hint = "What gear is scored for. From talents: the tree you've put the most points in (" .. (G.SPEC_LABEL[G.LEVELLING[class]] or "") .. " before any)." }
end

-- Secret first: even comparing a secret with nil can throw.
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
G.plain = plain

-- Gains -----------------------------------------------------------------------------------------------------
-- score.lua provides G.compare(link, spec): gain, pct, later, loading, detail.

-- Whether a gain is worth an arrow: better at all, and by at least the player's threshold (a percent
-- of the replaced item's score; an empty slot always counts).
function G.passes(gain, pct)
    if type(gain) ~= "number" or gain <= 0.01 then return false end
    local least = tonumber(E.get("gear.threshold")) or 0
    if pct == nil or least <= 0 then return true end
    return pct >= least
end

-- gain, pct, later for gear worth marking; nil otherwise. opts.later: also gear the player can wear
-- only at a higher level (returned with later = true).
function G.upgrade(link, opts)
    if not link then return nil end
    -- A scoring problem must never break the window drawing the mark.
    local ok, gain, pct, later = pcall(G.compare, link)
    if not ok then return nil end
    if later and not (opts and opts.later) then return nil end
    if G.passes(gain, pct) then return gain, pct, later end
    return nil
end

-- "+12%" (or "+1.2" when there's no percent: an empty slot).
function G.format(gain, pct)
    if pct then
        local n = math.floor(pct + 0.5)
        return n >= 1 and ("+%d%%"):format(n) or "+<1%"
    end
    return ("+%.1f"):format(gain)
end

-- Changes ----------------------------------------------------------------------------------------------------
-- Scores move with gear, level, talents and options; item data arrives late. Parts subscribe and
-- re-draw once per burst.

local subscribers = {}
function G.onChange(fn)
    subscribers[#subscribers + 1] = ns.core.guard(fn)
end

local pending
function G.changed(forget)
    if forget and G.forget then G.forget() end
    if pending then return end
    pending = true
    C_Timer.After(0.1, function()
        pending = nil
        for _, fn in ipairs(subscribers) do fn() end
    end)
end

-- The mark -----------------------------------------------------------------------------------------------------
-- A green arrow and "+12%" over an item button's corner (blue for gear the player can wear only
-- later). Bags, loot rows, roll cards, quest rewards, the merchant and the paper doll share it.

-- parent: the frame to draw on; opts: { size = arrow size, text = font size, point = corner, raise }.
function G.mark(parent, opts)
    opts = opts or {}
    local over = CreateFrame("Frame", nil, parent)
    over:SetAllPoints()
    over:SetFrameLevel((parent:GetFrameLevel() or 1) + (opts.raise or 3))
    local m = { frame = over }
    local point = opts.point or "TOPLEFT"
    m.arrow = over:CreateTexture(nil, "OVERLAY")
    m.arrow:SetTexture(T.ARROW)
    m.arrow:SetSize(opts.size or 9, opts.size or 9)
    m.arrow:SetPoint(point, point:find("LEFT") and 2 or -2, point:find("TOP") and -2 or point:find("BOTTOM") and 2 or 0)
    m.arrow:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
    m.arrow:Hide()
    m.text = E.text(over, "display", opts.text or 9, GREEN, { outline = true, layer = "OVERLAY" })
    if point:find("LEFT") then
        m.text:SetPoint("LEFT", m.arrow, "RIGHT", 0, 0)
    else
        m.text:SetPoint("RIGHT", m.arrow, "LEFT", 0, 0)
    end
    m.text:Hide()
    return m
end

-- Shows gain/pct on a mark (nil hides it). later: blue, for gear to wear at a higher level.
function G.paint(m, gain, pct, later)
    if not m then return end
    if gain == nil then
        m.arrow:Hide()
        m.text:SetText("")
        m.text:Hide()
        return
    end
    local c = later and BLUE or GREEN
    m.arrow:SetVertexColor(c[1], c[2], c[3])
    m.arrow:Show()
    m.text:SetTextColor(c[1], c[2], c[3])
    m.text:SetText(G.format(gain, pct))
    m.text:SetShown(pct ~= nil)
end

-- Marks `link` (nil clears). opts as G.upgrade's.
function G.show(m, link, opts)
    if not link then return G.paint(m, nil) end
    local gain, pct, later = G.upgrade(link, opts)
    G.paint(m, gain, pct, later)
    return gain, pct
end

-- Whether wai draws a surface's marks now: the gear part runs and the surface is on.
function G.on(surface)
    return M.running == true and M.db ~= nil and M.db[surface] == true
end

-- Options banner: what's being scored (options.lua draws it over the Gear page).
function M.banner()
    local class = G.class and G.class()
    local spec = class and G.spec(class)
    if not spec then return { text = "wai scores gear for your class, spec and level." } end
    local how = (M.db and M.db.specs and M.db.specs[class] == "auto") and " (from your talents)" or ""
    return { text = ("Scoring gear for %s%s at level %d. Arrows mark what beats what you wear; ask wai \"is this an upgrade?\" for the numbers."):format(G.SPEC_LABEL[spec] or spec, how, G.level()) }
end

-- Module ---------------------------------------------------------------------------------------------------------

function M:Initialize()
    local class = G.class()
    if class and G.SPECS[class] then table.insert(self.options[1].rows, 1, G.specRow(class)) end
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE" }) do
        E.on(event, function() G.changed() end)
    end
    -- Item data the client loads later: their stats (and so their scores) come with it.
    E.on("GET_ITEM_INFO_RECEIVED", function() G.changed() end)
    if G.surfaces then G.surfaces() end
    self:Update()
end

function M:Update()
    G.changed(true)
end
