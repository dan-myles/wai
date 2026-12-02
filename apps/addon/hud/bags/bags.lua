-- Bags: one wai window for the backpack, the equipped bags and the keyring, and one for the bank,
-- in place of Blizzard's container frames (ElvUI Bags, in wai's look). This file declares the module
-- and the item queries the other bag files share; item.lua draws a slot, window.lua a window and
-- events.lua wires them to the client. Item buttons are Blizzard's ContainerFrameItemButtonTemplate,
-- so clicking, dragging, using and splitting stay Blizzard's own (secure) code.

local _, ns = ...
local E = ns.E

E.module("bags", {
    label = "Bags",
    order = 50,
    defaults = {
        columns = 12, size = 34, spacing = 3, layout = "combined", reverse = false,
        bankColumns = 16,
        itemLevel = true, itemLevelMin = 1, qualityBorders = true, junk = true, newGlow = true,
        upgrades = true,
    },
    options = {
        { title = "Bag window", rows = {
            { key = "columns", type = "range", min = 6, max = 24, step = 1, label = "Columns", hint = "How many item slots across the bag window." },
            { key = "size", type = "range", min = 24, max = 48, step = 1, label = "Slot size", hint = "Size of each item slot, in the bag and bank windows." },
            { key = "spacing", type = "range", min = 0, max = 8, step = 1, label = "Spacing", hint = "Gap between item slots." },
            { key = "layout", type = "select", values = { { "combined", "Combined" }, { "separate", "Separate bags" } }, label = "Bag layout", hint = "One grid for all bags, or each bag starting its own row." },
            { key = "reverse", type = "toggle", label = "Reverse order", hint = "Show the last bag first, so the backpack sits at the bottom." },
        } },
        { title = "Bank", rows = {
            { key = "bankColumns", type = "range", min = 6, max = 30, step = 1, label = "Bank columns", hint = "How many item slots across the bank window." },
        } },
        { title = "Item details", rows = {
            { key = "itemLevel", type = "toggle", label = "Item level", hint = "Show the item level on weapons and armour." },
            { key = "itemLevelMin", type = "range", min = 1, max = 100, step = 1, label = "Item level from", hint = "Only show item levels at or above this one." },
            { key = "qualityBorders", type = "toggle", label = "Quality borders", hint = "Colour each slot's border by item quality, from green up." },
            { key = "junk", type = "toggle", label = "Junk marker", hint = "A gold coin on grey items a merchant buys." },
            { key = "newGlow", type = "toggle", label = "New item glow", hint = "A soft gold glow on items you just got, until you point at them." },
        } },
        { title = "Upgrades", rows = {
            { key = "upgrades", type = "toggle", label = "Upgrade arrows", hint = "With Forever Leveling BiS installed: a green arrow and the gain on gear that beats yours." },
        } },
    },
})

-- The bag files share their helpers here rather than on the module table, which belongs to the
-- engine (name, db, running...).
local B = {}
ns.bags = B

local BagIndex = Enum and Enum.BagIndex or {}
B.BACKPACK = BagIndex.Backpack or BACKPACK_CONTAINER or 0
B.KEYRING = KEYRING_CONTAINER or BagIndex.Keyring or -2
B.BANK = BANK_CONTAINER or BagIndex.Bank or -1
-- Equipped bags as Bagnon counts them on Forever: the 12.x engine may report a reagent bag slot,
-- which simply has no slots on Classic content.
B.NUMBAGS = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
B.BAGSLOTS = NUM_BAG_SLOTS or 4

-- Secret values (FOREVER-API.md) can't be compared; item fields shouldn't be, but a nil is safe.
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
B.plain = plain

function B.bagIDs()
    local ids = {}
    for bag = B.BACKPACK, B.NUMBAGS do ids[#ids + 1] = bag end
    if HasKey then ids[#ids + 1] = B.KEYRING end
    return ids
end

-- The bank slots, then its bags: classic numbering right after the equipped bags (Bagnon's).
function B.bankIDs()
    local ids = { B.BANK }
    local n = NUM_BANKBAGSLOTS or (Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumCharacterBankSlots) or 6
    for bag = B.NUMBAGS + 1, B.NUMBAGS + n do ids[#ids + 1] = bag end
    return ids
end

function B.isBank(bag)
    if bag == B.BANK then return true end
    return type(bag) == "number" and bag > B.NUMBAGS
end

function B.slots(bag)
    if bag == B.KEYRING and not (HasKey and HasKey()) then return 0 end
    local f = C_Container and C_Container.GetContainerNumSlots
    if not f then return 0 end
    local ok, n = pcall(f, bag)
    n = ok and plain(n)
    return type(n) == "number" and n or 0
end

function B.free(bag)
    local f = C_Container and C_Container.GetContainerNumFreeSlots
    if not f then return 0 end
    local ok, n = pcall(f, bag)
    n = ok and plain(n)
    return type(n) == "number" and n or 0
end

-- C_Container.GetContainerItemInfo's table: iconFileID, stackCount, isLocked, quality, isReadable,
-- hyperlink, hasNoValue, itemID, isBound.
function B.info(bag, slot)
    local f = C_Container and C_Container.GetContainerItemInfo
    if not f then return nil end
    local ok, info = pcall(f, bag, slot)
    if ok and type(info) == "table" then return info end
end

function B.questInfo(bag, slot)
    local f = C_Container and C_Container.GetContainerItemQuestInfo
    if not f then return nil end
    local ok, q = pcall(f, bag, slot)
    if ok and type(q) == "table" then return q end
end

-- GetItemInfo's values as a table (C_Item first, the global as fallback).
function B.item(link)
    if not link then return nil end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local r = { pcall(f, link) }
    if not r[1] or r[2] == nil then return nil end
    return { name = r[2], quality = r[4], type = r[7], subType = r[8], equipLoc = r[10], price = r[12] }
end

function B.instant(link)
    if not link then return nil end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not f then return nil end
    local r = { pcall(f, link) }
    if not r[1] or r[2] == nil then return nil end
    return { type = r[3], subType = r[4], equipLoc = r[5], classID = r[7] }
end

-- Slots that carry an item level worth reading (not bags, ammo, shirts or tabards).
local NOT_GEAR = {
    [""] = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BAG = true,
    INVTYPE_QUIVER = true, INVTYPE_AMMO = true, INVTYPE_BODY = true, INVTYPE_TABARD = true,
}
function B.gear(link)
    local i = B.instant(link)
    local loc = i and i.equipLoc
    return type(loc) == "string" and not NOT_GEAR[loc]
end

-- The level the item really has (scaling and upgrades included), else the link's.
function B.level(bag, slot, link)
    if C_Item and C_Item.GetCurrentItemLevel and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, loc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        if ok and loc then
            local ok2, lvl = pcall(C_Item.GetCurrentItemLevel, loc)
            lvl = ok2 and plain(lvl)
            if type(lvl) == "number" and lvl > 0 then return lvl end
        end
    end
    local f = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if f and link then
        local ok, lvl = pcall(f, link)
        lvl = ok and plain(lvl)
        if type(lvl) == "number" and lvl > 0 then return lvl end
    end
end

local qualityCache = {}
function B.qualityColor(q)
    if type(q) ~= "number" then return nil end
    if qualityCache[q] then return qualityCache[q] end
    local c
    if C_Item and C_Item.GetItemQualityColor then
        local ok, r, g, b = pcall(C_Item.GetItemQualityColor, q)
        if ok and type(r) == "number" then c = { r, g, b, 1 } end
    end
    if not c and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] then
        local qc = ITEM_QUALITY_COLORS[q]
        c = { qc.r, qc.g, qc.b, 1 }
    end
    qualityCache[q] = c
    return c
end

-- Money in WoW's coin colours, compact: "1,432g 32s" (copper only under a gold).
local COIN = { g = "|cffffd100", s = "|cffc7c7cf", c = "|cffeda55f" }
function B.money(copper)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = COIN.g .. tostring(BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. "g|r" end
    if s > 0 then parts[#parts + 1] = COIN.s .. s .. "s|r" end
    if c > 0 and g == 0 then parts[#parts + 1] = COIN.c .. c .. "c|r" end
    if #parts == 0 then return COIN.c .. "0c|r" end
    return table.concat(parts, " ")
end

-- Forever Leveling BiS (optional): its public ForeverLevelingBiS_API (API.md, API.lua). GetGain is
-- the score the item gains the player's main spec over the gear it replaces, the tooltip's green
-- number; ScoreItem is the item's own score, so the replaced score is their difference.
function B.flbis()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    if not loaded then return nil end
    local ok, on = pcall(loaded, "ForeverLevelingBiS")
    if not (ok and on) then return nil end
    local api = _G.ForeverLevelingBiS_API
    if type(api) ~= "table" or (tonumber(api.version) or 1) < 2 or type(api.GetGain) ~= "function" then return nil end
    return api
end

-- gain, percent for gear that beats what the player wears; nil otherwise. Percent is nil when the
-- slot is empty (nothing to compare with).
function B.upgrade(link)
    local api = link and B.flbis()
    if not api then return nil end
    local ok, gain = pcall(api.GetGain, link, nil, { carried = true })
    gain = ok and plain(gain)
    if type(gain) ~= "number" then return nil end
    local least = tonumber(api.UPGRADE_GAIN) or 0.05
    if gain < least then return nil end
    local pct
    if type(api.ScoreItem) == "function" then
        local ok2, score = pcall(api.ScoreItem, link)
        score = ok2 and plain(score)
        if type(score) == "number" and score - gain > 0 then pct = gain / (score - gain) * 100 end
    end
    return gain, pct
end
