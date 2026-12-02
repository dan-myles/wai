-- The datatexts. Each is { glyph, events, every (seconds), value(db) -> text[, colour], tooltip(owner),
-- click(owner, button), init(), onEvent(event, ...) }. Values come from the player's own state, which
-- the client doesn't make secret, but anything that could be is checked before maths or matching.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.info
local D = M.texts

local GREEN, RED, ORANGE, BLUE = T.hex("4FBF6A"), T.hex("FF5A5A"), T.hex("E0733A"), T.hex("3FA0FF")

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function num(v) return not secret(v) and type(v) == "number" end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end

-- 1234567 -> "1,234,567"
local function group(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
M.group = group

-- Copper as "14g 32s", "32s 5c" or "5c"; negative amounts keep their sign.
function M.money(copper)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return ("%s%sg %ds"):format(sign, group(g), s) end
    if s > 0 then return ("%s%ds %dc"):format(sign, s, c) end
    return ("%s%dc"):format(sign, c)
end

local function plural(n, word) return ("%d %s%s"):format(n, word, n == 1 and "" or "s") end

local function need(addon)
    local loader = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    if loader then pcall(loader, addon) end
end

-- Gold ------------------------------------------------------------------------------------------------

local session = { start = nil }

-- Per-character gold for the account total. Kept in WaiDB on this computer only.
local function characters()
    WaiDB.hudGold = WaiDB.hudGold or {}
    local realm = GetRealmName() or "?"
    WaiDB.hudGold[realm] = WaiDB.hudGold[realm] or {}
    return WaiDB.hudGold[realm]
end

local function saveMoney()
    local name = UnitName("player")
    if not name or secret(name) then return end
    local _, class = UnitClass("player")
    characters()[name] = { money = GetMoney(), class = class }
end

-- Money gained (or lost, negative) since login.
function M.goldSession()
    return GetMoney() - (session.start or GetMoney())
end

D.gold = {
    glyph = "coin",
    events = { "PLAYER_MONEY", "PLAYER_ENTERING_WORLD" },
    init = function()
        session.start = GetMoney()
        saveMoney()
    end,
    onEvent = saveMoney,
    value = function() return M.money(GetMoney()) end,
    tooltip = function(owner)
        local delta = M.goldSession()
        local rows = { { "This session", (delta >= 0 and "+" or "") .. M.money(delta), delta >= 0 and GREEN or RED } }
        local list, total = {}, 0
        for name, c in pairs(characters()) do
            list[#list + 1] = { name, c }
            total = total + (c.money or 0)
        end
        table.sort(list, function(a, b) return (a[2].money or 0) > (b[2].money or 0) end)
        if #list > 0 then rows[#rows + 1] = " " end
        for _, e in ipairs(list) do rows[#rows + 1] = { e[1], M.money(e[2].money or 0), E.classColor(e[2].class) } end
        rows[#rows + 1] = { "Total on " .. (GetRealmName() or "this realm"), M.money(total), C.gold }
        rows[#rows + 1] = "Click to open your bags."
        M.tip(owner, "Gold", rows)
    end,
    click = function() if ToggleAllBags then ToggleAllBags() end end,
}

-- Durability ------------------------------------------------------------------------------------------

local GEAR = { 1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18 }

-- { slot, fraction } for every equipped item that wears down; worst first.
function M.durability()
    local out = {}
    if not GetInventoryItemDurability then return out end
    for _, slot in ipairs(GEAR) do
        local cur, max = GetInventoryItemDurability(slot)
        if num(cur) and num(max) and max > 0 then out[#out + 1] = { slot, cur / max } end
    end
    table.sort(out, function(a, b) return a[2] < b[2] end)
    return out
end

D.durability = {
    glyph = "gear",
    events = { "UPDATE_INVENTORY_DURABILITY", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" },
    value = function()
        local worst = M.durability()[1]
        local pct = worst and worst[2] or 1
        return ("%d%%"):format(math.floor(pct * 100 + 0.5)), pct < 0.25 and RED or nil
    end,
    tooltip = function(owner)
        local rows = {}
        for _, e in ipairs(M.durability()) do
            local link = GetInventoryItemLink and GetInventoryItemLink("player", e[1])
            local name = type(link) == "string" and link:match("%[(.-)%]") or ("Slot " .. e[1])
            rows[#rows + 1] = { name, ("%d%%"):format(math.floor(e[2] * 100 + 0.5)), e[2] < 0.25 and RED or e[2] < 0.5 and ORANGE or C.text }
        end
        if #rows == 0 then rows[1] = "Nothing equipped wears down." end
        rows[#rows + 1] = "Click to open your character sheet."
        M.tip(owner, "Durability", rows)
    end,
    click = function()
        if ToggleCharacter then ToggleCharacter("PaperDollFrame") elseif CharacterFrame then CharacterFrame:SetShown(not CharacterFrame:IsShown()) end
    end,
}

-- System: fps · latency, addon memory ---------------------------------------------------------------------

-- { title, kilobytes } for every loaded addon, biggest first. Asks the client to measure, which is
-- slow, so only on hover or click, and never in combat.
local function memory()
    if InCombatLockdown() or not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return nil end
    UpdateAddOnMemoryUsage()
    local count = (C_AddOns and C_AddOns.GetNumAddOns or GetNumAddOns or function() return 0 end)()
    local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    local out = {}
    for i = 1, count do
        local kb = GetAddOnMemoryUsage(i)
        if num(kb) and kb > 0 then
            local name, title = call(info, i)
            out[#out + 1] = { type(title) == "string" and title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or name or "?", kb }
        end
    end
    table.sort(out, function(a, b) return a[2] > b[2] end)
    return out
end

local function size(kb)
    if kb >= 1024 then return ("%.1f MB"):format(kb / 1024) end
    return ("%d KB"):format(kb)
end

local list -- the click-open addon memory panel
local function memoryPanel()
    if not list then
        list = CreateFrame("Frame", "WaiInfoMemory", UIParent)
        list:SetSize(260, 300)
        list:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -24, 34)
        list:SetFrameStrata("DIALOG")
        list:EnableMouse(true)
        tinsert(UISpecialFrames, "WaiInfoMemory")
        E.panel(list, "panel", T.alpha(C.goldDim, 0.85))
        list.title = E.text(list, "display", 13, C.gold)
        list.title:SetPoint("TOPLEFT", 12, -10)
        list.title:SetText("Addon memory")
        list.names = E.text(list, "regular", 11, C.text)
        list.names:SetPoint("TOPLEFT", 12, -34)
        list.names:SetWordWrap(true)
        list.names:SetSpacing(3)
        list.values = E.text(list, "regular", 11, C.muted)
        list.values:SetPoint("TOPRIGHT", -12, -34)
        list.values:SetJustifyH("RIGHT")
        list.values:SetWordWrap(true)
        list.values:SetSpacing(3)
        local close = T.button(list, "ghost", "×", { width = 22, height = 22, size = 15, onClick = function() list:Hide() end })
        close:SetPoint("TOPRIGHT", -4, -4)
        list:Hide()
    end
    local mem = memory()
    local names, values, total = {}, {}, 0
    for i, e in ipairs(mem or {}) do
        total = total + e[2]
        if i <= 15 then
            names[#names + 1] = e[1]
            values[#values + 1] = size(e[2])
        end
    end
    list.names:SetText(mem and table.concat(names, "\n") or "Memory is measured out of combat.")
    list.values:SetText(table.concat(values, "\n"))
    list.title:SetText(mem and ("Addon memory · " .. size(total)) or "Addon memory")
    list:Show()
    return list
end
M.memoryPanel = memoryPanel

D.system = {
    glyph = "pulse",
    every = 1,
    value = function()
        local fps = math.floor((GetFramerate() or 0) + 0.5)
        local _, _, home = GetNetStats()
        local color = fps < 20 and RED or nil
        return ("%d fps · %dms"):format(fps, num(home) and home or 0), color
    end,
    tooltip = function(owner)
        local _, _, home, world = GetNetStats()
        local rows = { { "Home latency", ("%d ms"):format(num(home) and home or 0) }, { "World latency", ("%d ms"):format(num(world) and world or 0) } }
        local mem = memory()
        if mem then
            local total = 0
            for _, e in ipairs(mem) do total = total + e[2] end
            rows[#rows + 1] = { "Addon memory", size(total), C.gold }
            for i = 1, math.min(8, #mem) do rows[#rows + 1] = { mem[i][1], size(mem[i][2]) } end
        end
        rows[#rows + 1] = "Click for the full addon memory list."
        M.tip(owner, "Performance", rows)
    end,
    click = function()
        if list and list:IsShown() then return list:Hide() end
        memoryPanel()
    end,
}

-- Bags -------------------------------------------------------------------------------------------------------

-- free, total across the backpack and bags (special bags like quivers don't count).
function M.bagSpace()
    local container = C_Container or {}
    local freeOf = container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    local slotsOf = container.GetContainerNumSlots or GetContainerNumSlots
    if not freeOf then return 0, 0 end
    local free, total = 0, 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local n, family = freeOf(bag)
        if num(n) and (family == 0 or family == nil) then
            free = free + n
            total = total + ((slotsOf and slotsOf(bag)) or 0)
        end
    end
    return free, total
end

D.bags = {
    glyph = "bag",
    events = { "BAG_UPDATE", "PLAYER_ENTERING_WORLD" },
    value = function()
        local free = M.bagSpace()
        return ("%d free"):format(free), free == 0 and RED or nil
    end,
    tooltip = function(owner)
        local free, total = M.bagSpace()
        M.tip(owner, "Bags", { { "Free", ("%d of %d"):format(free, total) }, "Click to open your bags." })
    end,
    click = function() if ToggleAllBags then ToggleAllBags() end end,
}

-- Clock -----------------------------------------------------------------------------------------------------

local function clock(db, realm)
    local h, m
    if realm then
        h, m = GetGameTime()
    else
        local t = date("*t")
        h, m = t.hour, t.min
    end
    if db.clock.hours24 then return ("%02d:%02d"):format(h, m) end
    return ("%d:%02d %s"):format((h - 1) % 12 + 1, m, h < 12 and "AM" or "PM")
end

D.clock = {
    glyph = "clock",
    every = 1,
    value = function(db) return clock(db, db.clock.realm) end,
    tooltip = function(owner)
        M.tip(owner, "Time", { { "Local", clock(M.db, false) }, { "Realm", clock(M.db, true) }, "Click for the stopwatch and alarm." })
    end,
    click = function()
        need("Blizzard_TimeManager")
        if TimeManager_Toggle then TimeManager_Toggle() end
    end,
}

-- Location -------------------------------------------------------------------------------------------------

function M.coords()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and call(C_Map.GetPlayerMapPosition, map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not (num(x) and num(y)) or (x == 0 and y == 0) then return nil end
    return x * 100, y * 100
end

-- wai's world map when it runs (hud/worldmap), otherwise the game's.
local function worldMap()
    if ns.worldmap then return ns.worldmap.toggle() end
    if ToggleWorldMap then ToggleWorldMap() end
end

D.coords = {
    glyph = "pin",
    every = 0.25,
    value = function()
        local x, y = M.coords()
        if not x then return "–" end
        return ("%.1f, %.1f"):format(x, y)
    end,
    tooltip = function(owner) M.tip(owner, GetZoneText() or "Location", { GetSubZoneText() or "", "Click to open the map." }) end,
    click = worldMap,
}

local PVP = { sanctuary = BLUE, friendly = GREEN, hostile = RED, contested = ORANGE }
D.zone = {
    glyph = "pin",
    events = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" },
    value = function()
        local kind = GetZonePVPInfo and GetZonePVPInfo()
        return GetMinimapZoneText() or "", PVP[kind]
    end,
    tooltip = function(owner) M.tip(owner, GetZoneText() or "Zone", { GetSubZoneText() or "", "Click to open the map." }) end,
    click = worldMap,
}

-- Experience -------------------------------------------------------------------------------------------------

function M.maxLevel()
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or MAX_PLAYER_LEVEL
    return num(cap) and UnitLevel("player") >= cap
end

-- cur, max, rested; nil when there's nothing to show.
function M.xp()
    if not (UnitXP and UnitXPMax) or M.maxLevel() then return nil end
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if not (num(cur) and num(max)) or max <= 0 then return nil end
    local rested = GetXPExhaustion and GetXPExhaustion() or 0
    return cur, max, num(rested) and rested or 0
end

D.xp = {
    glyph = "star",
    events = { "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION" },
    value = function()
        local cur, max, rested = M.xp()
        if not cur then return "Max level" end
        local text = ("XP %d%%"):format(math.floor(cur / max * 100))
        if rested > 0 then text = text .. (" · R %d%%"):format(math.floor(rested / max * 100)) end
        return text
    end,
    tooltip = function(owner)
        local cur, max, rested = M.xp()
        if not cur then return M.tip(owner, "Experience", { "You're at the level cap." }) end
        M.tip(owner, "Experience", {
            { "Level " .. UnitLevel("player"), ("%s / %s"):format(group(cur), group(max)) },
            { "To level", group(max - cur) },
            { "Rested", rested > 0 and ("%s (%d%%)"):format(group(rested), math.floor(rested / max * 100)) or "none", E.colors.rested },
        })
    end,
}

-- Social -------------------------------------------------------------------------------------------------------

local function friends()
    local out = {}
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local f = C_FriendList.GetFriendInfoByIndex(i)
            if f and f.connected and not secret(f.name) then out[#out + 1] = f end
        end
    end
    return out
end

D.friends = {
    glyph = "people",
    events = { "FRIENDLIST_UPDATE", "PLAYER_ENTERING_WORLD" },
    value = function() return plural(#friends(), "friend") end,
    tooltip = function(owner)
        local rows = {}
        for _, f in ipairs(friends()) do
            rows[#rows + 1] = { ("%s  %s"):format(f.name or "?", f.level and ("|cff9298a3" .. f.level .. "|r") or ""), f.area or "" }
        end
        if #rows == 0 then rows[1] = "No friends online." end
        rows[#rows + 1] = "Click to open your friends list."
        M.tip(owner, "Friends", rows)
    end,
    click = function() if ToggleFriendsFrame then ToggleFriendsFrame(1) end end,
}

local lastRoster = 0
local function roster()
    if not (IsInGuild and IsInGuild()) then return nil end
    local total, online = GetNumGuildMembers()
    return num(online) and online or 0, num(total) and total or 0
end

D.guild = {
    glyph = "people",
    events = { "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "PLAYER_ENTERING_WORLD" },
    value = function()
        local online = roster()
        if not online then return "No guild" end
        return ("Guild %d"):format(online)
    end,
    tooltip = function(owner)
        -- The roster only refreshes on request; the server throttles it, so do too.
        if GetTime() - lastRoster > 15 then
            lastRoster = GetTime()
            call(C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster)
        end
        local online, total = roster()
        if not online then return M.tip(owner, "Guild", { "You're not in a guild." }) end
        local rows = { { "Online", ("%d of %d"):format(online, total) } }
        local shown = 0
        for i = 1, total do
            local name, _, _, level, _, zone, _, _, isOnline, _, class = GetGuildRosterInfo(i)
            if isOnline and not secret(name) and shown < 20 then
                shown = shown + 1
                local short = Ambiguate and Ambiguate(name, "guild") or name
                rows[#rows + 1] = { ("%s  |cff9298a3%s|r"):format(short, level or ""), zone or "", E.classColor(class) }
            end
        end
        rows[#rows + 1] = "Click to open the guild window."
        M.tip(owner, GetGuildInfo and GetGuildInfo("player") or "Guild", rows)
    end,
    click = function()
        if ToggleGuildFrame then ToggleGuildFrame() elseif ToggleFriendsFrame then ToggleFriendsFrame(3) end
    end,
}

-- Talents -------------------------------------------------------------------------------------------------------

-- Points per tree, plus unspent. GetTalentTabInfo's return list differs between client builds:
-- newer ones lead with the tree's id.
function M.talents()
    if not (GetNumTalentTabs and GetTalentTabInfo) then return nil end
    local trees = {}
    for i = 1, GetNumTalentTabs() or 0 do
        local r = { call(GetTalentTabInfo, i) }
        local spent = type(r[1]) == "number" and r[5] or r[3]
        trees[#trees + 1] = num(spent) and spent or 0
    end
    local unspent = UnitCharacterPoints and UnitCharacterPoints("player") or 0
    return trees, num(unspent) and unspent or 0
end

D.talents = {
    glyph = "star",
    events = { "CHARACTER_POINTS_CHANGED", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" },
    value = function()
        local trees, unspent = M.talents()
        if not trees or #trees == 0 then return "Talents" end
        local text = table.concat(trees, "/")
        if unspent > 0 then return text .. (" +%d"):format(unspent), C.gold end
        return text
    end,
    tooltip = function(owner)
        local _, unspent = M.talents()
        M.tip(owner, "Talents", { { "Unspent points", tostring(unspent or 0), (unspent or 0) > 0 and C.gold or nil }, "Click to open your talents." })
    end,
    click = function()
        need("Blizzard_TalentUI")
        if ToggleTalentFrame then ToggleTalentFrame() end
    end,
}

-- Time played: the client only says when asked, and asking prints to chat, so it's only asked on click.
local played = {}
local function duration(s)
    local d, h, m = math.floor(s / 86400), math.floor(s / 3600) % 24, math.floor(s / 60) % 60
    if d > 0 then return ("%dd %dh"):format(d, h) end
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(m)
end

D.played = {
    glyph = "clock",
    events = { "TIME_PLAYED_MSG" },
    every = 30,
    onEvent = function(_, total, level)
        if num(total) then played.total, played.level, played.at = total, level, GetTime() end
    end,
    value = function()
        if not played.total then return "Played ?" end
        return "Played " .. duration(played.total + GetTime() - played.at)
    end,
    tooltip = function(owner)
        if not played.total then return M.tip(owner, "Time played", { "Click to ask the game." }) end
        local extra = GetTime() - played.at
        M.tip(owner, "Time played", { { "Total", duration(played.total + extra) }, { "This level", duration((played.level or 0) + extra) } })
    end,
    click = function() if RequestTimePlayed then RequestTimePlayed() end end,
}

-- Reputation ------------------------------------------------------------------------------------------------------

-- name, standing (1-8), barMin, barMax, value for the watched faction; nil when none.
function M.watched()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local d = call(C_Reputation.GetWatchedFactionData)
        if type(d) == "table" and d.name and d.name ~= "" then
            return d.name, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding
        end
    end
    if GetWatchedFactionInfo then
        local name, standing, low, high, value = GetWatchedFactionInfo()
        if name then return name, standing, low, high, value end
    end
end

function M.standing(i) return _G["FACTION_STANDING_LABEL" .. tostring(i)] or "" end

D.rep = {
    glyph = "star",
    events = { "UPDATE_FACTION", "PLAYER_ENTERING_WORLD" },
    value = function()
        local name, _, low, high, value = M.watched()
        if not name then return "No faction" end
        local span = (high or 0) - (low or 0)
        return ("%s %d%%"):format(name, span > 0 and math.floor((value - low) / span * 100) or 100)
    end,
    tooltip = function(owner)
        local name, standing, low, high, value = M.watched()
        if not name then return M.tip(owner, "Reputation", { "Watch a faction in the reputation tab to see it here." }) end
        M.tip(owner, name, { { M.standing(standing), ("%s / %s"):format(group(value - low), group(high - low)) }, "Click to open your reputation." })
    end,
    click = function() if ToggleCharacter then ToggleCharacter("ReputationFrame") end end,
}

-- Ammo and soul shards: a Classic touch, for hunters and warlocks ---------------------------------------------------

local SHARD = 6265

function M.ammo()
    local _, class = UnitClass("player")
    if class == "HUNTER" then
        local slot = INVSLOT_AMMO or 0
        local n = GetInventoryItemCount and GetInventoryItemCount("player", slot) or 0
        -- With no ammo equipped the client reports 1 for the empty slot.
        if GetInventoryItemTexture and not GetInventoryItemTexture("player", slot) then n = 0 end
        return "Ammo", num(n) and n or 0, 200
    end
    if class == "WARLOCK" then
        local count = C_Item and C_Item.GetItemCount or GetItemCount
        local n = count and call(count, SHARD) or 0
        return "Shards", num(n) and n or 0, 1
    end
end

D.ammo = {
    glyph = "arrow",
    events = { "BAG_UPDATE", "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" },
    value = function()
        local label, n, low = M.ammo()
        if not label then return "–" end
        return ("%s %s"):format(label, group(n)), n < low and RED or nil
    end,
    tooltip = function(owner)
        local label, n = M.ammo()
        if not label then return M.tip(owner, "Ammo", { "Only hunters (ammo) and warlocks (soul shards) use this." }) end
        M.tip(owner, label == "Ammo" and "Ammo" or "Soul shards", { { "Carried", group(n) } })
    end,
    click = function() if ToggleAllBags then ToggleAllBags() end end,
}

-- Fishing: skill and its cap; the tooltip adds pole, lure and the session. Reads fishing.lua, which
-- never acts for the player. Click turns fishing mode on or off.
local function fishingSkill()
    local f = ns.fishing
    return f and f.skill and f.skill()
end

D.fishing = {
    glyph = "fish",
    events = { "SKILL_LINES_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED" },
    every = 10,
    value = function()
        local s = fishingSkill()
        if not s then return "No fishing" end
        return ("Fishing %d/%d"):format(s.rank, s.max), s.rank >= s.max and ORANGE or nil
    end,
    tooltip = function(owner)
        local f = ns.fishing
        local s = fishingSkill()
        if not s then return M.tip(owner, "Fishing", { "Not learned yet. A Fishing trainer teaches it." }) end
        local rows = { { "Skill", ("%d / %d"):format(s.rank, s.max) .. (s.mod > 0 and (" (+" .. s.mod .. ")") or "") } }
        if s.rank >= s.max then rows[#rows + 1] = { "At your cap", "train the next rank", ORANGE } end
        local pole, isPole = f.pole()
        rows[#rows + 1] = { "Pole", isPole and pole or "none equipped", not isPole and RED or nil }
        if isPole then
            local lure = f.lure()
            rows[#rows + 1] = { "Lure", lure and f.clock(lure) or "none" }
        end
        local se = WaiCharDB.fishing and WaiCharDB.fishing.session
        if se and se.casts > 0 then rows[#rows + 1] = { "This session", ("%d catches, %d casts"):format(se.catches, se.casts) } end
        rows[#rows + 1] = f.on() and "Click to turn fishing mode off." or "Click to turn fishing mode on."
        M.tip(owner, "Fishing", rows)
    end,
    click = function()
        if ns.fishing then ns.fishing.setMode(not ns.fishing.on()) end
    end,
}
