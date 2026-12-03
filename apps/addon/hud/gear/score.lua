-- Scoring an item for the player: its stats from the client, weighted for their class, spec and
-- level (weights.lua), plus its weapon DPS for the hand it goes in; then what it gains over what they
-- wear in the slot it would take. Which gear a class can use, and from which level, is the class's
-- proficiencies in Classic-era rules.

local _, ns = ...
local G = ns.gear
local plain = G.plain

-- Client stats (GetItemStats) -> the weights' keys.
local STAT = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int", ITEM_MOD_SPIRIT_SHORT = "spi", RESISTANCE0_NAME = "armor",
    ITEM_MOD_ATTACK_POWER_SHORT = "atkpwr", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rgdatkpwr",
    ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feratkpwr", ITEM_MOD_MELEE_ATTACK_POWER_SHORT = "feratkpwr",
    ITEM_MOD_SPELL_POWER_SHORT = "splpwr", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spldmg",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "splheal",
    ITEM_MOD_ARCANE_DAMAGE_DONE_SHORT = "arcsplpwr", ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = "firsplpwr",
    ITEM_MOD_FROST_DAMAGE_DONE_SHORT = "frosplpwr", ITEM_MOD_HOLY_DAMAGE_DONE_SHORT = "holsplpwr",
    ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = "natsplpwr", ITEM_MOD_SHADOW_DAMAGE_DONE_SHORT = "shasplpwr",
    ITEM_MOD_HASTE_RATING_SHORT = "hastertng", ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defrtng",
    ITEM_MOD_BLOCK_VALUE_SHORT = "block", ITEM_MOD_MANA_REGENERATION_SHORT = "manargn",
    ITEM_MOD_POWER_REGEN0_SHORT = "manargn", ITEM_MOD_HEALTH_REGEN_SHORT = "healthrgn",
    ITEM_MOD_HEALTH_REGENERATION_SHORT = "healthrgn",
}
-- Forever's gear gives hit, crit, expertise, dodge, parry and block as flat percentages, which the
-- client reports as rating at the level-60 rate: so much rating per 1%.
local PCT = {
    ITEM_MOD_HIT_RATING_SHORT = { "hitPct", 10 }, ITEM_MOD_HIT_MELEE_RATING_SHORT = { "hitPct", 10 },
    ITEM_MOD_HIT_RANGED_RATING_SHORT = { "hitPct", 10 }, ITEM_MOD_HIT_SPELL_RATING_SHORT = { "hitPct", 10 },
    ITEM_MOD_CRIT_RATING_SHORT = { "critPct", 14 }, ITEM_MOD_CRIT_MELEE_RATING_SHORT = { "critPct", 14 },
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = { "critPct", 14 }, ITEM_MOD_CRIT_SPELL_RATING_SHORT = { "critPct", 14 },
    ITEM_MOD_EXPERTISE_RATING_SHORT = { "expPct", 10 }, ITEM_MOD_DODGE_RATING_SHORT = { "dodgePct", 12 },
    ITEM_MOD_PARRY_RATING_SHORT = { "parryPct", 15 }, ITEM_MOD_BLOCK_RATING_SHORT = { "blockPct", 5 },
}
local DPS = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"

-- The player ----------------------------------------------------------------------------------------------

function G.class()
    local ok, _, class = pcall(UnitClass, "player")
    class = ok and plain(class)
    return type(class) == "string" and class or nil
end

function G.level()
    local ok, l = pcall(UnitLevel, "player")
    l = ok and plain(l)
    return type(l) == "number" and l > 0 and l or 1
end

-- The talent tree with the most points, as a tab index; nil with none spent. GetTalentTabInfo's
-- return shape differs between client versions (as context.lua reads it).
local function talentTab()
    if not (GetNumTalentTabs and GetTalentTabInfo) then return nil end
    local ok, n = pcall(GetNumTalentTabs)
    local best, most = nil, 0
    for i = 1, (ok and plain(n)) or 0 do
        local ok2, _, _, a3, _, a5 = pcall(GetTalentTabInfo, i)
        local points = ok2 and (type(plain(a3)) == "number" and a3 or plain(a5)) or nil
        if type(points) == "number" and points > most then best, most = i, points end
    end
    return best
end

-- The spec scored for: the player's pick, else their biggest talent tree's, else the class's
-- levelling one.
function G.spec(class)
    class = class or G.class()
    local specs = G.SPECS[class or ""]
    if not specs then return nil end
    local db = G.module.db
    local pick = db and db.specs and db.specs[class]
    for _, s in ipairs(specs) do
        if s == pick then return s end
    end
    local tab = talentTab()
    return tab and specs[tab] or G.LEVELLING[class]
end

-- The weights for a spec at a level (default: the player's), a copy with crit and hit filled in.
-- Kept per class, spec and level: the window scores thousands of items against the same few.
local weightCache = {}
function G.weights(spec, class, lvl)
    class = class or G.class()
    spec = spec or G.spec(class)
    lvl = lvl or G.level()
    local key = tostring(class) .. ":" .. tostring(spec) .. ":" .. lvl
    if weightCache[key] then return weightCache[key] end
    local brackets = G.WEIGHTS[class or ""] and G.WEIGHTS[class][spec or ""]
    if not brackets then return nil end
    local pick = brackets[#brackets]
    for _, b in ipairs(brackets) do
        if lvl <= b.upTo then pick = b break end
    end
    local w = {}
    for k, v in pairs(pick) do if k ~= "upTo" then w[k] = v end end
    for key, by in pairs(G.PCT_AT_60) do
        if w[key] == nil then
            local base = by[class] and by[class][spec] or 0
            w[key] = base * math.min(lvl, 60) / 60
        end
    end
    weightCache[key] = w
    return w
end

-- What a class can use -------------------------------------------------------------------------------------
-- Weapon (class 2) and armour (class 4) subclasses.

local WEAPON, ARMOR = 2, 4
local AXE1, AXE2, BOW, GUN, MACE1, MACE2, POLE, SWORD1, SWORD2, STAFF, FIST, MISC, DAGGER, THROWN, XBOW, WAND, FISHING =
    0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 14, 15, 16, 18, 19, 20
local CLOTH, LEATHER, MAIL, PLATE, SHIELD, LIBRAM, IDOL, TOTEM = 1, 2, 3, 4, 6, 7, 8, 9

local function set(...)
    local t = {}
    for i = 1, select("#", ...) do t[select(i, ...)] = true end
    return t
end

-- weapons: the types the class can train; armor: its heaviest (a step lighter before ARMOR_LEVEL when
-- that's mail or plate); dual: the level it dual wields from; shield; relic: its relic type.
local ARMOR_LEVEL = 40
local CLASS = {
    WARRIOR = { weapons = set(AXE1, AXE2, BOW, GUN, MACE1, MACE2, POLE, SWORD1, SWORD2, STAFF, FIST, DAGGER, THROWN, XBOW), armor = PLATE, dual = 20, shield = true },
    PALADIN = { weapons = set(AXE1, AXE2, MACE1, MACE2, POLE, SWORD1, SWORD2), armor = PLATE, shield = true, relic = LIBRAM },
    HUNTER = { weapons = set(AXE1, AXE2, BOW, GUN, POLE, SWORD1, SWORD2, STAFF, FIST, DAGGER, THROWN, XBOW), armor = MAIL, dual = 20 },
    ROGUE = { weapons = set(BOW, GUN, MACE1, SWORD1, FIST, DAGGER, THROWN, XBOW), armor = LEATHER, dual = 1 },
    PRIEST = { weapons = set(MACE1, STAFF, DAGGER, WAND), armor = CLOTH },
    SHAMAN = { weapons = set(AXE1, AXE2, MACE1, MACE2, STAFF, FIST, DAGGER), armor = MAIL, shield = true, relic = TOTEM },
    MAGE = { weapons = set(SWORD1, STAFF, DAGGER, WAND), armor = CLOTH },
    WARLOCK = { weapons = set(SWORD1, STAFF, DAGGER, WAND), armor = CLOTH },
    DRUID = { weapons = set(MACE1, MACE2, STAFF, FIST, DAGGER), armor = LEATHER, relic = IDOL },
}
G.CLASS = CLASS

local function heaviest(class, lvl)
    local max = CLASS[class].armor
    if max >= MAIL and lvl < ARMOR_LEVEL then max = max - 1 end
    return max
end

-- Equip location -> paper doll slots it can go in.
local SLOTS_OF = {
    INVTYPE_HEAD = { "Head" }, INVTYPE_NECK = { "Neck" }, INVTYPE_SHOULDER = { "Shoulder" }, INVTYPE_CLOAK = { "Back" },
    INVTYPE_CHEST = { "Chest" }, INVTYPE_ROBE = { "Chest" }, INVTYPE_WRIST = { "Wrist" }, INVTYPE_HAND = { "Hands" },
    INVTYPE_WAIST = { "Waist" }, INVTYPE_LEGS = { "Legs" }, INVTYPE_FEET = { "Feet" },
    INVTYPE_FINGER = { "Finger0", "Finger1" }, INVTYPE_TRINKET = { "Trinket0", "Trinket1" },
    INVTYPE_WEAPON = { "MainHand" }, INVTYPE_2HWEAPON = { "MainHand" }, INVTYPE_WEAPONMAINHAND = { "MainHand" },
    INVTYPE_WEAPONOFFHAND = { "SecondaryHand" }, INVTYPE_SHIELD = { "SecondaryHand" }, INVTYPE_HOLDABLE = { "SecondaryHand" },
    INVTYPE_RANGED = { "Ranged" }, INVTYPE_RANGEDRIGHT = { "Ranged" }, INVTYPE_THROWN = { "Ranged" }, INVTYPE_RELIC = { "Ranged" },
}
G.SLOTS_OF = SLOTS_OF
G.SLOT_ID = {
    Head = 1, Neck = 2, Shoulder = 3, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrist = 9, Hands = 10,
    Finger0 = 11, Finger1 = 12, Trinket0 = 13, Trinket1 = 14, Back = 15, MainHand = 16, SecondaryHand = 17, Ranged = 18,
}

-- Items ------------------------------------------------------------------------------------------------------

-- { id, loc, classID, subID, name, quality, req, price } for an item link or id; nil if unknown.
function G.itemInfo(link)
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if not (instant and link) then return nil end
    local ok, id, _, _, loc, _, classID, subID = pcall(instant, link)
    if not ok or not plain(id) then return nil end
    local info = { id = plain(id), loc = plain(loc), classID = plain(classID), subID = plain(subID) }
    local full = C_Item and C_Item.GetItemInfo or GetItemInfo
    if full then
        local ok2, name, _, quality, _, req, _, _, _, _, _, price = pcall(full, link)
        if ok2 then info.name, info.quality, info.req, info.price = plain(name), plain(quality), plain(req), plain(price) end
    end
    return info
end

-- The weights' stat keys -> values for an item, its weapon DPS as `dps` (the catalogue's when it has
-- the item); nil, true while the client hasn't loaded it (it's asked to, and GET_ITEM_INFO_RECEIVED re-scores). Kept per link.
local cache = {}
function G.stats(link)
    if cache[link] then return cache[link] end
    -- The gear window's catalogue first (catalog.lua): its stats include what the client's leave out
    -- (base armour), so marks, tooltips and the window agree. Random-suffix items come from the client,
    -- which knows the suffix rolled.
    local id = type(link) == "number" and link or tonumber(tostring(link):match("item:(%d+)"))
    local rec = id and G.item and G.item(id)
    if rec and not rec.random then
        cache[link] = rec.stats
        return rec.stats
    end
    local fn = C_Item and C_Item.GetItemStats or GetItemStats
    if not fn then return nil end
    local ok, raw = pcall(fn, link)
    raw = ok and plain(raw)
    if type(raw) ~= "table" or next(raw) == nil then
        local id = type(link) == "number" and link or tonumber(tostring(link):match("item:(%d+)"))
        if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return nil, true
    end
    local out = {}
    for k, v in pairs(raw) do
        v = plain(v)
        if type(v) == "number" then
            local pct = PCT[k]
            if pct then
                out[pct[1]] = (out[pct[1]] or 0) + v / pct[2]
            elseif STAT[k] then
                out[STAT[k]] = (out[STAT[k]] or 0) + v
            elseif k == DPS then
                out.dps = v
            end
        end
    end
    cache[link] = out
    return out
end
function G.forget() wipe(cache) end

-- "yes", "later" (not at this level yet) or "no", and the level it needs.
function G.usable(info, class, lvl)
    class, lvl = class or G.class(), lvl or G.level()
    local c = CLASS[class or ""]
    if not (info and c and SLOTS_OF[info.loc or ""]) then return "no" end
    local need = type(info.req) == "number" and info.req or 1
    local sub = info.subID
    if info.classID == WEAPON then
        if sub == FISHING then return "no" end
        if sub ~= MISC and not c.weapons[sub] then return "no" end
        if info.loc == "INVTYPE_WEAPONOFFHAND" then
            if not c.dual then return "no" end
            need = math.max(need, c.dual)
        end
    elseif info.classID == ARMOR and info.loc ~= "INVTYPE_CLOAK" and type(sub) == "number" and sub > 0 then
        if sub == SHIELD then
            if not c.shield then return "no" end
        elseif sub == LIBRAM or sub == IDOL or sub == TOTEM then
            if c.relic ~= sub then return "no" end
        elseif sub <= PLATE then
            if sub > c.armor then return "no" end
            if sub > heaviest(class, lvl) then need = math.max(need, ARMOR_LEVEL) end
            local db = G.module.db
            if db and db.armorType and sub < heaviest(class, math.max(lvl, need)) then return "no" end
        else
            return "no"
        end
    end
    if need > lvl then return "later", need end
    return "yes", need
end

-- A stats table's score in a slot ("MainHand", "SecondaryHand", "Ranged" or any other), for a spec
-- at a level (default: the player's).
function G.scoreStats(stats, slot, spec, class, lvl)
    local w = G.weights(spec, class, lvl)
    if not w then return nil end
    local s = 0
    for k, v in pairs(stats) do
        if k ~= "dps" and w[k] then s = s + w[k] * v end
    end
    -- "+Attack Power" on gear raises ranged attack power too; the stat model's atkpwr weight is the
    -- melee side alone (a hunter's is near zero), so add the ranged side.
    if stats.atkpwr and w.rgdatkpwr then s = s + w.rgdatkpwr * stats.atkpwr end
    local dps = stats.dps or 0
    if dps > 0 then
        local weight = 0
        if slot == "MainHand" then
            weight = w.dps or 0
        elseif slot == "SecondaryHand" then
            weight = 0.5 * (w.dps or 0) -- off-hand swings do half damage
        elseif slot == "Ranged" then
            weight = w.rangedDps or 0
        end
        s = s + math.max(0, dps * weight)
    end
    return s
end

-- An item's score from the client's stats; nil, true while they load.
function G.score(link, slot, spec, class, lvl)
    local stats, loading = G.stats(link)
    if not stats then return nil, loading end
    return G.scoreStats(stats, slot, spec, class, lvl)
end

-- Against what's worn -------------------------------------------------------------------------------------------

local function worn(slot)
    if not GetInventoryItemLink then return nil end
    local ok, link = pcall(GetInventoryItemLink, "player", G.SLOT_ID[slot])
    link = ok and plain(link)
    return type(link) == "string" and link or nil
end
G.wornLink = worn

local function wornScore(slot, spec, class)
    local link = worn(slot)
    if not link then return 0, nil end
    return G.score(link, slot, spec, class) or 0, link
end

local function idOf(link)
    return type(link) == "number" and link or tonumber(tostring(link):match("item:(%d+)"))
end

-- gain, pct, later, loading, detail for `link` against what the player wears, for a spec (nil: theirs).
-- gain is nil when the class can't use it; pct is nil when it fills an empty slot. Rings and
-- trinkets go against the weaker of the two; a two-hander against both hands; anything for the off
-- hand against nothing while a two-hander is worn. detail: { slot, score, replaced, need }.
function G.compare(link, spec)
    local class = G.class()
    local info = G.itemInfo(link)
    if not info then return nil, nil, false, true end
    local use, need = G.usable(info, class, G.level())
    if use == "no" then return nil end
    local slots = SLOTS_OF[info.loc]
    local slot, low, have
    for _, s in ipairs(slots) do
        local score, l = wornScore(s, spec, class)
        if l and (l == link or idOf(l) == info.id) and score == G.score(link, s, spec, class) then
            local mine = G.score(link, s, spec, class) or 0
            return 0, 0, false, false, { slot = s, score = mine, replaced = score, need = need }
        end
        if not low or score < low then slot, low, have = s, score, l end
    end
    local score, loading = G.score(link, slot, spec, class)
    if not score then return nil, nil, false, loading end
    local empty = have == nil
    if info.loc == "INVTYPE_2HWEAPON" then
        local off, offLink = wornScore("SecondaryHand", spec, class)
        low = low + off
        empty = empty and offLink == nil
    elseif slot == "SecondaryHand" then
        local main = worn("MainHand")
        local mi = main and G.itemInfo(main)
        if mi and mi.loc == "INVTYPE_2HWEAPON" then low, empty = 0, true end
    end
    local gain = score - low
    local pct = (not empty and low > 0) and gain / low * 100 or nil
    return gain, pct, use == "later", false, { slot = slot, score = score, replaced = low, need = need }
end
