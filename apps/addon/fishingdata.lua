-- Fishing facts for WoW: Forever, written for wai from Wowhead's public Forever fishing guide
-- (https://www.wowhead.com/forever/guide/professions/fishing/overview-leveling, patch 1.60.1, read
-- 2026-12-02): zone skill ranges, lure and pole bonuses, the levelling route and how each rank is
-- learned. The idea of bundling zone ranges in game is inspired by Forever Fishing (Hamish336, the
-- Forever Addon Family); none of its code or data is used. Read by fishing.lua.

local _, ns = ...
local data = {}
ns.fishingData = data

data.SOURCE = "Wowhead's Forever fishing guide (patch 1.60.1)"

-- { minimum skill to fish, skill for a 100% catch rate, zones }. Skill means effective skill: base
-- plus pole, lure, food and gear.
local TIERS = {
    { 1, 25, { "Dun Morogh", "Durotar", "Elwynn Forest", "Mulgore", "Teldrassil", "Tirisfal Glades", "Zephras Isle" } },
    { 1, 75, { "The Barrens", "Blackfathom Deeps", "Darkshore", "Darnassus", "The Deadmines", "Ironforge", "Loch Modan",
        "Orgrimmar", "Silverpine Forest", "Stormwind City", "Thunder Bluff", "Undercity", "Wailing Caverns", "Westfall" } },
    { 55, 150, { "Ashenvale", "Duskwood", "Hillsbrad Foothills", "Redridge Mountains", "Stonetalon Mountains", "Wetlands" } },
    { 130, 225, { "Alterac Mountains", "Arathi Highlands", "Desolace", "Dustwallow Marsh", "Scarlet Monastery",
        "Stranglethorn Vale", "Swamp of Sorrows", "Thousand Needles" } },
    { 205, 300, { "Azshara", "Felwood", "Feralas", "The Hinterlands", "Maraudon", "Moonglade", "Tanaris",
        "The Temple of Atal'Hakkar", "Un'Goro Crater", "Western Plaguelands" } },
    { 330, 425, { "Burning Steppes", "Deadwind Pass", "Eastern Plaguelands", "Scholomance", "Silithus", "Stratholme",
        "Winterspring", "Zul'Gurub" } },
}

-- Subzones that differ from their zone.
local SUBZONES = {
    ["Jaguero Isle"] = { 205, 300 },
    ["Bay of Storms"] = { 330, 425 },
    ["Hetaera's Clutch"] = { 330, 425 },
    ["Scalebeard's Cave"] = { 330, 425 },
    ["Jademir Lake"] = { 330, 425 },
}

-- The client's names where they differ from the guide's.
local ALIASES = { ["The Wailing Caverns"] = "Wailing Caverns", ["Sunken Temple"] = "The Temple of Atal'Hakkar" }

local ZONES = {}
for _, tier in ipairs(TIERS) do
    for _, name in ipairs(tier[3]) do ZONES[name] = { tier[1], tier[2] } end
end

-- min, full (or nil when the guide doesn't list the place): a subzone's own range first.
function data.range(zone, sub)
    local r = (sub and SUBZONES[sub]) or ZONES[ALIASES[zone] or zone]
    if r then return r[1], r[2] end
end

-- Every listed zone as { name, min, full }, for "where can I fish at N?".
function data.zones()
    local out = {}
    for _, tier in ipairs(TIERS) do
        for _, name in ipairs(tier[3]) do out[#out + 1] = { name = name, min = tier[1], full = tier[2] } end
    end
    for name, r in pairs(SUBZONES) do out[#out + 1] = { name = name, min = r[1], full = r[2], sub = true } end
    return out
end

-- Lures: item ID -> { name, skill bonus, minimum skill to use }.
data.LURES = {
    [6529] = { "Shiny Bauble", 25, 1 },
    [6530] = { "Nightcrawlers", 50, 50 },
    [6811] = { "Aquadynamic Fish Lens", 50, 50 },
    [291005] = { "Camper's Lure", 60, 50 },
    [6532] = { "Bright Baubles", 75, 100 },
    [7307] = { "Flesh Eating Worm", 75, 100 },
    [6533] = { "Aquadynamic Fish Attractor", 100, 100 },
}

-- Where to fish while levelling, by base skill: { from, to, advice }.
data.ROUTE = {
    { 1, 75, "any starter zone; use a Shiny Bauble [item 6529] below 25" },
    { 75, 150, "a capital city (Alliance: Darnassus, Ironforge or Stormwind; Horde: Orgrimmar, Thunder Bluff or Undercity); 100% catch rate without lures" },
    { 150, 225, "Dustwallow Marsh (easier for Alliance) or Stranglethorn Vale (better for Horde); 225 for a 100% catch rate, so use lures until then" },
    { 225, 300, "Dustwallow Marsh, or Tanaris (Raw Summer Bass or Raw Winter Squid by season); 300 for a 100% catch rate there" },
}

-- What lifts each cap.
data.CAPS = {
    [75] = "Journeyman (to 150) from a Fishing trainer",
    [150] = "Expert (to 225) from the book Expert Fishing - The Bass and You [item 16083], sold for 1g by Old Man Heming [npc 2626] in Booty Bay, Stranglethorn Vale (27.4, 77.0)",
    [225] = "Artisan (to 300) from the quest [quest 6607] from Nat Pagle [npc 12919] in Dustwallow Marsh (58.6, 60.0), at character level 35",
}

-- The same, short enough for the panel.
data.CAP_SHORT = {
    [75] = "train Journeyman at a Fishing trainer",
    [150] = "Expert comes from a book sold in Booty Bay",
    [225] = "Artisan comes from Nat Pagle's quest in Dustwallow Marsh",
}

data.PACE = "Skill-ups depend only on how many fish are caught, not on the zone."
