-- The agent's `gear` game query (query.lua -> ns.gear.describe): wai's own gear scores as plain text.
-- No arguments: the spec and level scored for, and per gear slot what the player wears (with its
-- score), the best upgrade they carry and the best they can get at their level (the gear window's
-- catalogue, with where it comes from). With an item (id, or a name the client has cached) or a
-- slot name: that item's verdict for every spec of their class, or that slot with its top picks.

local _, ns = ...
local G = ns.gear

local ORDER = { "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
    "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }
local LABEL = { Finger0 = "Ring 1", Finger1 = "Ring 2", Trinket0 = "Trinket 1", Trinket1 = "Trinket 2",
    MainHand = "Main hand", SecondaryHand = "Off hand", Shoulder = "Shoulders" }
-- What a player might call a slot -> slot names.
local ASK = {
    head = { "Head" }, helm = { "Head" }, neck = { "Neck" }, necklace = { "Neck" }, amulet = { "Neck" },
    shoulder = { "Shoulder" }, shoulders = { "Shoulder" }, back = { "Back" }, cloak = { "Back" }, cape = { "Back" },
    chest = { "Chest" }, wrist = { "Wrist" }, wrists = { "Wrist" }, bracers = { "Wrist" }, hands = { "Hands" },
    gloves = { "Hands" }, waist = { "Waist" }, belt = { "Waist" }, legs = { "Legs" }, pants = { "Legs" },
    feet = { "Feet" }, boots = { "Feet" }, ring = { "Finger0", "Finger1" }, rings = { "Finger0", "Finger1" },
    finger = { "Finger0", "Finger1" }, trinket = { "Trinket0", "Trinket1" }, trinkets = { "Trinket0", "Trinket1" },
    ["main hand"] = { "MainHand" }, mainhand = { "MainHand" }, weapon = { "MainHand" }, ["off hand"] = { "SecondaryHand" },
    offhand = { "SecondaryHand" }, shield = { "SecondaryHand" }, ranged = { "Ranged" }, wand = { "Ranged" },
    bow = { "Ranged" }, gun = { "Ranged" }, relic = { "Ranged" }, idol = { "Ranged" }, libram = { "Ranged" }, totem = { "Ranged" },
}

-- "[Owlbeard Bracers] (item 1234)": no escape codes, so the agent can quote it.
local function named(link)
    local info = G.itemInfo(link)
    local id = info and info.id or tostring(link):match("item:(%d+)") or tostring(link)
    local name = info and info.name or tostring(link):match("%[(.-)%]")
    return ("[%s] (item %s)"):format(name or ("item " .. id), id)
end

local function num(n)
    return ("%.1f"):format(n)
end

local function pct(p)
    return p and (" (%s%d%%)"):format(p >= 0 and "+" or "-", math.floor(math.abs(p) + 0.5)) or ""
end

local function label(spec)
    return G.SPEC_LABEL[spec] or tostring(spec)
end

-- One spec's verdict on an item.
local function verdict(link, spec)
    local gain, p, later, loading, d = G.compare(link, spec)
    if loading then return "still loading; ask again in a moment" end
    if gain == nil then return "can't use it (its class can't wear that type, or it isn't gear)" end
    local s = ("score %s vs %s worn in %s"):format(num(d.score), num(d.replaced), LABEL[d.slot] or d.slot)
    if gain == 0 and p == 0 then return "wears it already (" .. s .. ")" end
    local at = later and (" once they reach level " .. tostring(d.need)) or ""
    if G.passes(gain, p) then return "an UPGRADE" .. at .. ": +" .. num(gain) .. pct(p) .. "; " .. s end
    if gain > 0 then return "about the same" .. at .. ": +" .. num(gain) .. pct(p) .. ", under the player's least gain; " .. s end
    return "a DOWNGRADE" .. at .. ": " .. num(gain) .. pct(p) .. "; " .. s
end

local function itemReport(link, class, mine)
    local lines = { named(link) .. ":" }
    lines[#lines + 1] = ("- %s (scored for): %s"):format(label(mine), verdict(link, mine))
    for _, spec in ipairs(G.SPECS[class] or {}) do
        if spec ~= mine then lines[#lines + 1] = ("- %s: %s"):format(label(spec), verdict(link, spec)) end
    end
    return table.concat(lines, "\n")
end

-- "[Ranger Cap] (item 1001), Drops from Boss A · Test Deeps, +12%" for a catalogue rating.
local function pick(r)
    local src = r.rec.sources[1]
    local gain = r.worn and "worn" or ((r.gain >= 0 and "+" or "") .. num(r.gain) .. pct(r.pct))
    local at = r.later and (", from level " .. r.need) or ""
    return ("[%s] (item %d), %s, %s%s"):format(r.rec.name, r.rec.id, G.sourceText(src), gain, at)
end

local function slotReport(slot, best, over, top)
    local worn = G.wornLink(slot)
    local text = (LABEL[slot] or slot) .. ": "
    if worn then
        local score = G.score(worn, slot)
        text = text .. named(worn) .. (score and (", score " .. num(score)) or "")
    else
        text = text .. "empty"
    end
    local u = best[slot]
    if u then text = text .. "; carries an upgrade: " .. named(u.link) .. " +" .. num(u.gain) .. pct(u.pct) end
    local o = over and over[slot]
    if o and o.best and not o.best.worn then text = text .. "; best at their level: " .. pick(o.best) end
    if o and o.next then text = text .. "; better soon: " .. pick(o.next) end
    for i, r in ipairs(top or {}) do text = text .. "\n  " .. i .. ". " .. pick(r) end
    return text
end

local function find(a)
    local item = tonumber(a.id) or a.name
    local info = G.itemInfo(item)
    if not info then return nil end
    local full = C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok, _, link = pcall(full, item)
    link = ok and G.plain(link)
    return type(link) == "string" and link or ("item:" .. info.id)
end

-- a: { name, id } from the game tool.
function G.describe(a)
    a = a or {}
    local class = G.class()
    local spec = class and G.spec(class)
    if not spec then return "wai can't score gear for this character's class." end
    local db = G.module.db or {}
    local how = (db.specs and db.specs[class] == "auto") and "from their talents" or "picked in /wai > Gear"
    local out = { ("wai scores gear for %s %s (%s) at level %d: stat weights per class, spec and level, compared with what they wear. Change the spec with [[layout:gear.specs.%s=<spec>]] (%s, or auto)."):format(
        label(spec), class, how, G.level(), class, table.concat(G.SPECS[class], ", ")) }
    local ask = a.name and strtrim(tostring(a.name)):lower() or nil
    local slots = ask and ASK[ask]
    if a.id or (ask and not slots) then
        local link = find(a)
        if not link then
            out[#out + 1] = ("The game hasn't cached %s. Pass its item id (search Wowhead for it); the game loads it on the first ask, so ask again if it says loading."):format(a.id and ("item " .. tostring(a.id)) or ("an item called " .. tostring(a.name)))
        else
            out[#out + 1] = itemReport(link, class, spec)
        end
    else
        local best = G.bagUpgrades()
        local ok, ctx = pcall(G.context)
        local over = ok and #G.items() > 0 and G.overview(ctx) or nil
        out[#out + 1] = slots and "Slot (worn, then its top picks at their level, best first):"
            or "Gear by slot (worn, the best upgrade carried in the bags, and the best they can get at their level from wai's catalogue):"
        for _, slot in ipairs(slots or ORDER) do
            local top
            if slots and over and not G.PAIR[slot] then
                top = {}
                for i, r in ipairs(G.ranked(ctx, slot)) do
                    if i > 5 then break end
                    top[#top + 1] = r
                end
            end
            out[#out + 1] = "- " .. slotReport(slot, best, over, top)
        end
    end
    out[#out + 1] = "The player can browse all of this in the gear window (/wai gear): per-slot lists by source, dungeons by boss, quest rewards by zone, crafted gear and their wishlist. For an item the catalogue lacks, check it here by id."
    return table.concat(out, "\n")
end
