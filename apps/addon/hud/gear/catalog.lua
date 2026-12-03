-- The gear window's catalogue: every item Forever has that a player can get (items.lua, generated
-- from Forever Leveling BiS's Forever data by tools/gear_flbis.lua), parsed on first use, scored for a
-- class, spec and level with score.lua's weights, and ranked per slot. Indexes by dungeon (bosses and
-- their loot), quest zone and profession; what the player owns (worn, bags, the bank as last seen);
-- their wishlist and the items they've hidden (per character, WaiCharDB.gear).
--
-- Candidates are scored from the catalogue's stats so planning works at any level without the client
-- loading thousands of items; worn gear is scored from the client's own stats (it may carry a random
-- suffix the catalogue's base item doesn't).

local _, ns = ...
local G = ns.gear
local plain = G.plain

-- Wowhead's inventory types -> the client's equip locations.
local LOC = {
    [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST",
    [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST", [10] = "INVTYPE_HAND",
    [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET", [13] = "INVTYPE_WEAPON", [14] = "INVTYPE_SHIELD",
    [15] = "INVTYPE_RANGED", [16] = "INVTYPE_CLOAK", [17] = "INVTYPE_2HWEAPON", [20] = "INVTYPE_ROBE",
    [21] = "INVTYPE_WEAPONMAINHAND", [22] = "INVTYPE_WEAPONOFFHAND", [23] = "INVTYPE_HOLDABLE",
    [25] = "INVTYPE_THROWN", [26] = "INVTYPE_RANGEDRIGHT", [28] = "INVTYPE_RELIC",
}

-- The paper doll in reading order (left column, then right, then weapons), and how each is named.
G.ORDER = { "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
    "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }
G.SLOT_LABEL = { Head = "Head", Neck = "Neck", Shoulder = "Shoulders", Back = "Back", Chest = "Chest", Wrist = "Wrists",
    Hands = "Hands", Waist = "Waist", Legs = "Legs", Feet = "Feet", Finger0 = "Ring", Finger1 = "Ring",
    Trinket0 = "Trinket", Trinket1 = "Trinket", MainHand = "Main hand", SecondaryHand = "Off hand", Ranged = "Ranged" }
-- The pairs share one ranked list: the second shows its runner-up.
G.PAIR = { Finger1 = "Finger0", Trinket1 = "Trinket0" }

-- Where an item comes from, as the window groups it (in this order).
G.KINDS = { "quest", "dungeon", "raid", "world", "crafted", "vendor", "pvp" }
G.KIND_LABEL = { quest = "Quests", dungeon = "Dungeon drops", raid = "Raid drops", world = "World drops",
    crafted = "Crafted", vendor = "Vendors", pvp = "PvP" }
G.KIND_SHORT = { quest = "Quest", dungeon = "Dungeon", raid = "Raid", world = "World", crafted = "Crafted",
    vendor = "Vendor", pvp = "PvP" }

G.PROFESSIONS = { [164] = "Blacksmithing", [165] = "Leatherworking", [197] = "Tailoring", [202] = "Engineering",
    [333] = "Enchanting", [171] = "Alchemy", [755] = "Jewelcrafting", [186] = "Mining", [182] = "Herbalism",
    [393] = "Skinning", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing" }

local function split(s, sep)
    local out, from = {}, 1
    while true do
        local at = s:find(sep, from, true)
        if not at then
            out[#out + 1] = s:sub(from)
            return out
        end
        out[#out + 1] = s:sub(from, at - 1)
        from = at + #sep
    end
end

-- Quests ------------------------------------------------------------------------------------------------------

local quests = {}
-- { level, giver, zone (id), x, y (map percent) } for a quest id; nil if the catalogue doesn't know it.
function G.questInfo(id)
    id = tonumber(id)
    if not id then return nil end
    local qd = quests[id]
    if qd ~= nil then return qd or nil end
    local s = G.QUESTS and G.QUESTS[id]
    if not s then
        quests[id] = false
        return nil
    end
    local f = split(s, "|")
    qd = { level = tonumber(f[1]), giver = f[2] ~= "" and f[2] or nil, zone = tonumber(f[3]), x = tonumber(f[4]), y = tonumber(f[5]) }
    quests[id] = qd
    return qd
end

function G.questLevel(id)
    local qd = G.questInfo(id)
    return qd and qd.level
end

-- Zones ------------------------------------------------------------------------------------------------------

local zones = {}
-- { id, name, type ("Zone", "Dungeon", "Raid", "City"...), lo, hi, location (a dungeon's zone) } for a
-- Wowhead zone id; nil if unknown.
function G.zone(id)
    id = tonumber(id)
    if not id then return nil end
    local z = zones[id]
    if z ~= nil then return z or nil end
    local s = G.ZONES and G.ZONES[id]
    if not s then
        zones[id] = false
        return nil
    end
    local f = split(s, "|")
    z = { id = id, name = f[1], type = f[2], lo = tonumber(f[3]), hi = tonumber(f[4]), location = f[5] ~= "" and f[5] or nil }
    zones[id] = z
    return z
end

local function kindOf(src)
    local k = src.kind
    if k == "q" then return "quest" end
    if k == "c" then return "crafted" end
    if k == "v" then return "vendor" end
    if k == "p" then return "pvp" end
    if k == "d" or k == "o" then
        -- An instance Wowhead gives no level range isn't one players run for gear (a city, an event).
        local z = G.zone(src.zone)
        if z and z.lo and z.type == "Dungeon" then return "dungeon" end
        if z and z.lo and z.type == "Raid" then return "raid" end
    end
    return "world"
end

-- Items ------------------------------------------------------------------------------------------------------

local records = {}
-- The catalogue's record for an item id: { id, name, inv, loc, req, ilvl, quality, classID, subID, side,
-- stats, sources = { { kind, name, id, zone, what } }, kind (the first source's group), kinds (set) };
-- nil for an item that isn't gear the catalogue knows.
function G.item(id)
    id = tonumber(id)
    if not id then return nil end
    local r = records[id]
    if r ~= nil then return r or nil end
    local s = G.ITEMS and G.ITEMS[id]
    if not s then
        records[id] = false
        return nil
    end
    local f = split(s, "|")
    local inv = tonumber(f[2]) or 0
    r = {
        id = id, name = f[1], inv = inv, loc = LOC[inv], req = tonumber(f[3]) or 1, ilvl = tonumber(f[4]) or 0,
        quality = tonumber(f[5]) or 1, classID = tonumber(f[6]), subID = tonumber(f[7]), side = tonumber(f[8]) or 3,
        classes = tonumber(f[11]) or 0, random = f[12] == "1", stats = {}, sources = {}, kinds = {},
    }
    for k, v in (f[9] or ""):gmatch("(%w+)=([%d%.%-]+)") do r.stats[k] = tonumber(v) end
    for _, part in ipairs(split(f[10] or "", ";")) do
        if part ~= "" then
            local p = split(part, "~")
            local src = { kind = p[1], name = p[2] ~= "" and p[2] or nil, id = tonumber(p[3]), zone = tonumber(p[4]) }
            src.what = kindOf(src)
            r.sources[#r.sources + 1] = src
            r.kinds[src.what] = true
            r.kind = r.kind or src.what
        end
    end
    r.kind = r.kind or "world"
    records[id] = r
    return r
end

local all
-- Every record, built once (about the first time the window opens).
function G.items()
    if all then return all end
    all = {}
    for id in pairs(G.ITEMS or {}) do
        local r = G.item(id)
        if r and r.loc then all[#all + 1] = r end
    end
    table.sort(all, function(a, b) return a.id < b.id end)
    return all
end

-- "Quest · WANTED: "Hogger" · Elwynn Forest", "Drop · Edwin VanCleef · The Deadmines" for a source.
function G.sourceText(src, short)
    if not src then return "" end
    local zone = G.zone(src.zone)
    local where = zone and zone.name
    local k = src.kind
    if k == "q" then
        local lvl = G.questLevel(src.id)
        local name = src.name or "A quest"
        if lvl and not short then name = name .. " (" .. lvl .. ")" end
        return "Quest · " .. name .. (where and (" · " .. where) or "")
    end
    if k == "c" then
        local prof = G.PROFESSIONS[src.zone or 0] or src.name or "a profession"
        return "Crafted · " .. prof .. (src.id and src.id > 1 and (" (" .. src.id .. ")") or "")
    end
    if k == "v" then return "Vendor" .. (src.name and (" · " .. src.name) or "") .. (where and (" · " .. where) or "") end
    if k == "p" then return "PvP reward" end
    if k == "e" then return "World event" end
    if k == "w" then return "World drop (BoE)" end
    local what = k == "o" and "Found in" or "Drops from"
    if src.name then return what .. " " .. src.name .. (where and (" · " .. where) or "") end
    return "Drops" .. (where and (" in " .. where) or "")
end

-- The player and the plan -----------------------------------------------------------------------------------

function G.faction()
    local ok, f = pcall(UnitFactionGroup, "player")
    f = ok and plain(f)
    return f == "Horde" and 2 or f == "Alliance" and 1 or nil
end

-- How the hands are used: "2h", "dual", "shield" or "held". The player's pick (gear.weapons.<CLASS>),
-- else what they wear, else what the spec usually carries.
local DEFAULT_SETUP = {
    WARRIOR = { arms = "2h", fury = "dual", protection = "shield" },
    PALADIN = { holy = "shield", protection = "shield", retribution = "2h" },
    ROGUE = "dual", HUNTER = "2h", PRIEST = "2h", MAGE = "2h", WARLOCK = "2h", DRUID = "2h",
    SHAMAN = { elemental = "shield", enhancement = "2h", restoration = "shield" },
}
G.SETUPS = { { "auto", "From what you wear" }, { "2h", "Two-hander" }, { "dual", "Dual wield" },
    { "shield", "One-hand and shield" }, { "held", "One-hand and off-hand item" } }

function G.setup(class, spec, lvl)
    class = class or G.class()
    local db = G.module.db
    local pick = db and db.weapons and db.weapons[class or ""]
    local c = G.CLASS[class or ""]
    local function allowed(s)
        if s == "dual" then return c and c.dual and (lvl or G.level()) >= c.dual end
        if s == "shield" then return c and c.shield end
        return s == "2h" or s == "held"
    end
    if pick and pick ~= "auto" and allowed(pick) then return pick end
    local main, off = G.wornLink("MainHand"), G.wornLink("SecondaryHand")
    local mi, oi = main and G.itemInfo(main), off and G.itemInfo(off)
    if mi and mi.loc == "INVTYPE_2HWEAPON" then return "2h" end
    if oi then
        if oi.loc == "INVTYPE_SHIELD" and allowed("shield") then return "shield" end
        if oi.loc == "INVTYPE_HOLDABLE" then return "held" end
        if allowed("dual") then return "dual" end
    end
    local d = DEFAULT_SETUP[class or ""]
    if type(d) == "table" then d = d[spec or ""] end
    if d and allowed(d) then return d end
    return "2h"
end

-- The equip locations that fill a slot under a weapon setup ({} for the off hand behind a two-hander).
local LOCS = {}
for loc, slots in pairs(G.SLOTS_OF) do
    for _, s in ipairs(slots) do
        LOCS[s] = LOCS[s] or {}
        LOCS[s][loc] = true
    end
end
function G.locsFor(slot, setup)
    if slot == "MainHand" then
        if setup == "2h" then return { INVTYPE_2HWEAPON = true } end
        return { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }
    end
    if slot == "SecondaryHand" then
        if setup == "dual" then return { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true } end
        if setup == "shield" then return { INVTYPE_SHIELD = true } end
        if setup == "held" then return { INVTYPE_HOLDABLE = true } end
        return {}
    end
    return LOCS[G.PAIR[slot] or slot] or {}
end

-- A plan: who and what gear is scored for. opts: { level, spec, ahead }.
function G.context(opts)
    opts = opts or {}
    local class = G.class()
    local spec = opts.spec or G.spec(class)
    local level = math.max(1, math.min(60, opts.level or G.level()))
    local db = G.module.db or {}
    return {
        class = class, spec = spec, level = level, mine = G.level(),
        ahead = opts.ahead or db.ahead or 0, setup = G.setup(class, spec, level),
        faction = G.faction(), sources = db.sources or {}, worn = {},
    }
end

-- A worn item's score at the plan's level and spec, from the same stats the candidates are scored
-- from: the catalogue's. The client's GetItemStats leaves out what Forever's engine doesn't count as a
-- stat (base armour, for one), so scoring worn gear from it and candidates from the catalogue made
-- every candidate look several times better. Only an item with a random suffix (or one the catalogue
-- lacks) is read from the client, which knows which suffix it rolled.
local function wornScore(ctx, slot)
    local cached = ctx.worn[slot]
    if cached then return cached[1], cached[2] end
    local link = G.wornLink(slot)
    local score = 0
    if link then
        local r = G.item(tonumber(link:match("item:(%d+)")))
        if r and not r.random then
            score = G.scoreStats(r.stats, slot, ctx.spec, ctx.class, ctx.level) or 0
        else
            score = G.score(link, slot, ctx.spec, ctx.class, ctx.level)
                or (r and G.scoreStats(r.stats, slot, ctx.spec, ctx.class, ctx.level)) or 0
        end
    end
    ctx.worn[slot] = { score, link }
    return score, link
end
G.wornScoreIn = wornScore

-- What a candidate for `slot` replaces: rings and trinkets the weaker of the two, a two-hander both
-- hands, an off-hand item nothing while a two-hander is worn. Returns the score and whether it's empty.
-- loc: the candidate's equip location (a two-hander replaces both hands whatever the setup).
function G.replaced(ctx, slot, loc)
    local base = G.PAIR[slot] or slot
    if base == "Finger0" or base == "Trinket0" then
        local other = base == "Finger0" and "Finger1" or "Trinket1"
        local a, la = wornScore(ctx, base)
        local b, lb = wornScore(ctx, other)
        if not la or not lb then return 0, true end
        return math.min(a, b), false
    end
    local score, link = wornScore(ctx, base)
    if base == "MainHand" and (loc == "INVTYPE_2HWEAPON" or (loc == nil and ctx.setup == "2h")) then
        local off, offLink = wornScore(ctx, "SecondaryHand")
        return score + off, link == nil and offLink == nil
    end
    if base == "SecondaryHand" then
        local main = G.wornLink("MainHand")
        local mi = main and G.itemInfo(main)
        if mi and mi.loc == "INVTYPE_2HWEAPON" then return 0, true end
    end
    return score, link == nil
end

local function wornIds()
    local ids = {}
    for _, slot in ipairs(G.ORDER) do
        local link = G.wornLink(slot)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then ids[id] = slot end
    end
    return ids
end

-- Scores one record for a slot under a plan: { rec, score, gain, pct, need, later, worn } or nil when
-- the class can't use it, it's the other faction's, or it needs more than the plan's level + ahead.
-- Class bits in the catalogue's class masks (the game's class ids as bits).
local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }

function G.rate(ctx, rec, slot)
    if ctx.faction and rec.side ~= 3 and rec.side ~= ctx.faction then return nil end
    if rec.classes ~= 0 and bit and bit.band(rec.classes, CLASS_BIT[ctx.class or ""] or 0) == 0 then return nil end
    local use, need = G.usable(rec, ctx.class, ctx.level)
    if use == "no" then return nil end
    need = need or rec.req
    if need > ctx.level + (ctx.ahead or 0) then return nil end
    local scoreSlot = G.PAIR[slot] or slot
    if scoreSlot == "Finger0" or scoreSlot == "Trinket0" then scoreSlot = "Other" end
    local score = G.scoreStats(rec.stats, scoreSlot, ctx.spec, ctx.class, ctx.level)
    if not score then return nil end
    local low, empty = G.replaced(ctx, slot, rec.loc)
    local gain = score - low
    return {
        rec = rec, score = score, gain = gain, pct = (not empty and low > 0) and gain / low * 100 or nil,
        need = need, later = need > ctx.level, empty = empty,
    }
end

-- Whether a record passes the plan's source switches (any of its sources on).
local function sourceOn(ctx, rec)
    for k in pairs(rec.kinds) do
        if ctx.sources[k] ~= false then return true end
    end
    return false
end

-- The ranked candidates for a slot: every usable record that fills it, best score first.
-- filter: { search = lower-case text, upgrades = bool, hidden = bool (show hidden too), kinds = { kind = true } }.
function G.ranked(ctx, slot, filter)
    filter = filter or {}
    local locs = G.locsFor(slot, ctx.setup)
    local worn = wornIds()
    local out = {}
    for _, rec in ipairs(G.items()) do
        if locs[rec.loc] and sourceOn(ctx, rec) and (filter.hidden or not G.hidden(rec.id))
            and (not filter.search or filter.search == "" or rec.name:lower():find(filter.search, 1, true)) then
            local r = G.rate(ctx, rec, slot)
            if r then
                r.worn = worn[rec.id] ~= nil
                if r.worn then r.gain, r.pct = 0, 0 end
                if not filter.upgrades or (r.gain > 0.01 and not r.worn) then out[#out + 1] = r end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.rec.id < b.rec.id
    end)
    return out
end

-- The best candidate for each slot: { [slot] = { best = rating or nil, next = a better one only
-- wearable later, or nil, worn = score, pctOfBest } }. Rings and trinkets: the best and the runner-up.
function G.overview(ctx)
    local out = {}
    for _, slot in ipairs(G.ORDER) do
        if not G.PAIR[slot] then
            local list = G.ranked(ctx, slot)
            local now, second, later
            for _, r in ipairs(list) do
                if not r.later then
                    if not now then
                        now = r
                    elseif not second and r.rec.id ~= now.rec.id then
                        second = r
                    end
                elseif not later and not now then
                    later = r
                end
                if now and second then break end
            end
            local function entry(s, best)
                local score = wornScore(ctx, s)
                local e = { best = best, worn = score, link = G.wornLink(s) }
                if best and best.score > 0 then e.pctOfBest = math.min(1, score / best.score) end
                return e
            end
            out[slot] = entry(slot, now)
            if slot == "Finger0" or slot == "Trinket0" then
                out[slot == "Finger0" and "Finger1" or "Trinket1"] = entry(slot == "Finger0" and "Finger1" or "Trinket1", second)
            end
            -- The best wearable within the look-ahead, if it beats today's best.
            for _, r in ipairs(list) do
                if r.later then
                    if not now or r.score > now.score then out[slot].next = r end
                    break
                end
            end
            out[slot].later = later
        end
    end
    return out
end

-- Owned --------------------------------------------------------------------------------------------------------
-- Worn, in the bags, or in the bank as it was when the player last opened it.

local function char()
    WaiCharDB = WaiCharDB or {}
    WaiCharDB.gear = WaiCharDB.gear or {}
    local c = WaiCharDB.gear
    c.wish = c.wish or {}
    c.hidden = c.hidden or {}
    c.bank = c.bank or {}
    return c
end
G.char = char

local bags
local function containerIds(from, to, into)
    local size = C_Container and C_Container.GetContainerNumSlots
    local link = C_Container and C_Container.GetContainerItemLink
    if not (size and link) then return into end
    for bag = from, to do
        local ok, n = pcall(size, bag)
        n = ok and plain(n) or 0
        for slot = 1, (type(n) == "number" and n or 0) do
            local ok2, l = pcall(link, bag, slot)
            l = ok2 and plain(l)
            local id = type(l) == "string" and tonumber(l:match("item:(%d+)"))
            if id then into[id] = true end
        end
    end
    return into
end

function G.scanBags()
    bags = containerIds(0, NUM_BAG_SLOTS or 4, {})
end

-- While the bank is open: its main slots (-1) and bank bags.
function G.scanBank()
    local first = (NUM_BAG_SLOTS or 4) + 1
    local ids = containerIds(-1, -1, {})
    containerIds(first, first + (NUM_BANKBAGSLOTS or 6) - 1, ids)
    char().bank = ids
end

-- "worn", "bags", "bank" or nil.
function G.owned(id)
    if not bags then G.scanBags() end
    if wornIds()[id] then return "worn" end
    if bags[id] then return "bags" end
    if char().bank[id] then return "bank" end
    return nil
end

-- Wishlist and hidden ----------------------------------------------------------------------------------------------

function G.wished(id) return char().wish[id] ~= nil end

function G.wish(id, on)
    local c = char()
    if on == nil then on = c.wish[id] == nil end
    c.wish[id] = on and (time and time() or 0) or nil
    G.changed()
    return on
end

-- The wishlist, oldest first: { { id, rec, added } }.
function G.wishlist()
    local out = {}
    for id, added in pairs(char().wish) do out[#out + 1] = { id = id, rec = G.item(id), added = added } end
    table.sort(out, function(a, b)
        if a.added ~= b.added then return a.added < b.added end
        return a.id < b.id
    end)
    return out
end

function G.hidden(id) return char().hidden[id] == true end

function G.hide(id, on)
    local c = char()
    if on == nil then on = not c.hidden[id] end
    c.hidden[id] = on or nil
    G.changed()
    return on
end

function G.hiddenCount()
    local n = 0
    for _ in pairs(char().hidden) do n = n + 1 end
    return n
end

-- A wished item the player now has leaves the list, with a note in chat (and a sound) so they know.
function G.checkWishes()
    if not bags then G.scanBags() end
    local c = char()
    for id in pairs(c.wish) do
        local where = wornIds()[id] and "worn" or bags[id] and "bags"
        if where then
            c.wish[id] = nil
            if G.module.db and G.module.db.wishAlert then
                local r = G.item(id)
                local _, link = pcall(C_Item and C_Item.GetItemInfo or GetItemInfo, id)
                link = plain(link)
                ns.E.print(("Got %s: off your wishlist."):format(type(link) == "string" and link or (r and r.name or ("item " .. id))))
                if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then pcall(PlaySound, SOUNDKIT.UI_EPICLOOT_TOAST) end
            end
            G.changed()
        end
    end
end

-- Indexes ------------------------------------------------------------------------------------------------------------

local dungeons, questZones, crafts
-- Dungeons and raids: { { zone, bosses = { { name, items = { rec } } }, quests = { { id, name, items } } } }
-- sorted by level; quests are the ones Wowhead files under the dungeon (picked up for it).
function G.dungeons()
    if dungeons then return dungeons end
    local byZone = {}
    local function at(zoneId)
        local z = G.zone(zoneId)
        if not (z and z.lo and (z.type == "Dungeon" or z.type == "Raid")) then return nil end
        local d = byZone[zoneId]
        if not d then
            d = { zone = z, bosses = {}, byBoss = {}, quests = {}, byQuest = {} }
            byZone[zoneId] = d
        end
        return d
    end
    -- The curated boss tables first (levelling order, boss levels, drop chances); loot from their
    -- zones then comes only from them.
    for i, entry in ipairs(G.DUNGEONS or {}) do
        local d = at(entry.zone)
        if d then
            d.order, d.curated = i, true
            for _, row in ipairs(entry.bosses) do
                local f = split(row, "|")
                local b = { name = f[1], level = tonumber(f[2]), items = {}, pct = {} }
                for id, pct in (f[3] or ""):gmatch("(%d+):([%d%.]*)") do
                    local rec = G.item(tonumber(id))
                    if rec then
                        b.items[#b.items + 1] = rec
                        b.pct[rec.id] = tonumber(pct)
                    end
                end
                if #b.items > 0 then
                    d.byBoss[b.name] = b
                    d.bosses[#d.bosses + 1] = b
                end
            end
        end
    end
    for _, rec in ipairs(G.items()) do
        for _, src in ipairs(rec.sources) do
            if (src.kind == "d" or src.kind == "o") and src.zone then
                local d = at(src.zone)
                if d and not d.curated then
                    local name = src.name or "Trash"
                    local b = d.byBoss[name]
                    if not b then
                        b = { name = name, id = src.id, items = {} }
                        d.byBoss[name] = b
                        d.bosses[#d.bosses + 1] = b
                    end
                    b.items[#b.items + 1] = rec
                end
            elseif src.kind == "q" and src.zone then
                local d = at(src.zone)
                if d then
                    local key = src.id or src.name or ("item" .. rec.id)
                    local q = d.byQuest[key]
                    if not q then
                        q = { id = src.id, name = src.name or "A quest", level = G.questLevel(src.id), items = {} }
                        d.byQuest[key] = q
                        d.quests[#d.quests + 1] = q
                    end
                    q.items[#q.items + 1] = rec
                end
            end
        end
    end
    dungeons = {}
    for _, d in pairs(byZone) do
        if not d.curated then table.sort(d.bosses, function(a, b) return a.name < b.name end) end
        table.sort(d.quests, function(a, b) return (a.level or 0) < (b.level or 0) end)
        dungeons[#dungeons + 1] = d
    end
    table.sort(dungeons, function(a, b)
        local la, lb = a.zone.lo or 99, b.zone.lo or 99
        if la ~= lb then return la < lb end
        if (a.order or 999) ~= (b.order or 999) then return (a.order or 999) < (b.order or 999) end
        return a.zone.name < b.zone.name
    end)
    return dungeons
end

-- Quest rewards by zone: { { zone, quests = { { id, name, level, items } } } } sorted by the zone's level.
function G.questZones()
    if questZones then return questZones end
    local byZone, byQuest = {}, {}
    for _, rec in ipairs(G.items()) do
        for _, src in ipairs(rec.sources) do
            if src.kind == "q" then
                local key = src.id or src.name or ("item" .. rec.id)
                local q = byQuest[key]
                if not q then
                    q = { id = src.id, name = src.name or "A quest", level = G.questLevel(src.id), items = {}, zoneId = src.zone }
                    byQuest[key] = q
                    local zid = src.zone or 0
                    local z = byZone[zid]
                    if not z then
                        z = { zone = G.zone(zid) or { id = 0, name = "Elsewhere", type = "Zone" }, quests = {} }
                        byZone[zid] = z
                    end
                    z.quests[#z.quests + 1] = q
                end
                q.items[#q.items + 1] = rec
            end
        end
    end
    questZones = {}
    for _, z in pairs(byZone) do
        table.sort(z.quests, function(a, b)
            if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
            return a.name < b.name
        end)
        questZones[#questZones + 1] = z
    end
    table.sort(questZones, function(a, b)
        local la, lb = a.zone.lo or 99, b.zone.lo or 99
        if la ~= lb then return la < lb end
        return a.zone.name < b.zone.name
    end)
    return questZones
end

-- Crafted gear by profession: { { skill, name, items = { rec } } } with the player's own first.
function G.crafts()
    if crafts then return crafts end
    local bySkill = {}
    for _, rec in ipairs(G.items()) do
        for _, src in ipairs(rec.sources) do
            if src.kind == "c" and src.zone and G.PROFESSIONS[src.zone] then
                local p = bySkill[src.zone]
                if not p then
                    p = { skill = src.zone, name = G.PROFESSIONS[src.zone], items = {} }
                    bySkill[src.zone] = p
                end
                p.items[#p.items + 1] = rec
            end
        end
    end
    crafts = {}
    for _, p in pairs(bySkill) do crafts[#crafts + 1] = p end
    table.sort(crafts, function(a, b) return a.name < b.name end)
    return crafts
end

-- The player's professions by name -> rank (the classic skill list), for "yours" in the crafting tab.
function G.myProfessions()
    local out = {}
    if not (GetNumSkillLines and GetSkillLineInfo) then return out end
    local ok, n = pcall(GetNumSkillLines)
    for i = 1, (ok and plain(n)) or 0 do
        local ok2, name, header, _, rank = pcall(GetSkillLineInfo, i)
        name, rank = ok2 and plain(name), ok2 and plain(rank)
        if type(name) == "string" and not header then out[name] = type(rank) == "number" and rank or 0 end
    end
    return out
end

-- Whether a quest is done (it then drops out of "to do" lists).
function G.questDone(id)
    if not id then return false end
    local fn = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if not fn then return false end
    local ok, done = pcall(fn, id)
    return ok and plain(done) == true
end

-- Rates a list of records for the plan, each in the slot it would take: ratings, best gain first.
function G.rateAll(ctx, recs)
    local out, worn = {}, wornIds()
    for _, rec in ipairs(recs) do
        local slots = G.SLOTS_OF[rec.loc or ""]
        local slot = slots and slots[1]
        if slot then
            -- The off hand behind a two-hander setup, or a two-hander under a one-hand setup, is still
            -- worth showing: rate it in the slot it would take regardless of the plan's setup.
            local r = G.rate(ctx, rec, slot)
            if r then
                r.slot = slot
                r.worn = worn[rec.id] ~= nil
                if r.worn then r.gain, r.pct = 0, 0 end
                out[#out + 1] = r
            end
        end
    end
    table.sort(out, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.rec.id < b.rec.id
    end)
    return out
end

-- Forgets parsed indexes (tests swap the catalogue).
function G.resetCatalog()
    records, zones, quests, all, dungeons, questZones, crafts, bags = {}, {}, {}, nil, nil, nil, nil, nil
end
