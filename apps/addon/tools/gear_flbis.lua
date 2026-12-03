-- Builds the gear window's catalogue (hud/gear/items.lua) from Forever Leveling BiS's Forever item
-- data, at the player's direction: FLBiS by Thunder (CurseForge project 1719370) keeps the best
-- curated list of Forever's gear, its sources and Forever's own zones and dungeons. Only its data is
-- read (Data/Items.lua, Zones.lua, Quests.lua, Tables.lua); none of its code is used, and the output
-- is wai's own format, scored by wai's own scorer. Credited in README.md and in the window's footer.
--
-- Usage (from apps/addon): luajit tools/gear_flbis.lua <path to the unpacked ForeverLevelingBiS folder>
-- Get the folder from CurseForge (the -forever.zip file) and unpack it outside the repo.

local dir = assert(arg[1], "usage: luajit tools/gear_flbis.lua <ForeverLevelingBiS folder>")
local OUT = arg[2] or "hud/gear/items.lua"

local src = {}
for _, f in ipairs({ "Data/Items.lua", "Data/Zones.lua", "Data/Quests.lua", "Data/Tables.lua" }) do
  -- Each data file is `local _, ns = ...` plus table assignments into ns: run it with a table as ns
  -- and nothing else in reach.
  local chunk = assert(loadfile(dir .. "/" .. f))
  setfenv(chunk, {})
  chunk("ForeverLevelingBiS", src)
end
local version = "?"
for line in io.lines(dir .. "/ForeverLevelingBiS.toc") do
  version = line:match("^## Version:%s*(%S+)") or version
end

-- Stat keys -> score.lua's (FLBiS already gives Forever's flat percentages as *Pct).
local STAT = {
  str = "str", agi = "agi", sta = "sta", int = "int", spi = "spi", armor = "armor", armorbonus = "armor",
  atkpwr = "atkpwr", rgdatkpwr = "rgdatkpwr", feratkpwr = "feratkpwr", splpwr = "splpwr", spldmg = "spldmg",
  splheal = "splheal", arcsplpwr = "arcsplpwr", firsplpwr = "firsplpwr", frosplpwr = "frosplpwr",
  holsplpwr = "holsplpwr", natsplpwr = "natsplpwr", shasplpwr = "shasplpwr", defrtng = "defrtng", block = "block",
  manargn = "manargn", healthrgn = "healthrgn", hitPct = "hitPct", rhitPct = "hitPct", critPct = "critPct",
  expPct = "expPct", dodgePct = "dodgePct", parryPct = "parryPct", blockPct = "blockPct",
}
local PROFESSION = { Blacksmithing = 164, Leatherworking = 165, Tailoring = 197, Engineering = 202, Enchanting = 333,
  Alchemy = 171, Jewelcrafting = 755, Mining = 186, Herbalism = 182, Skinning = 393, Cooking = 185, ["First Aid"] = 129,
  Fishing = 356 }

local function clean(s) return (tostring(s or ""):gsub("[|~;\n]", " ")) end
local function num(v)
  local s = ("%.2f"):format(v):gsub("0+$", ""):gsub("%.$", "")
  return s
end
local function q(s) return ('"%s"'):format(s:gsub("\\", "\\\\"):gsub('"', '\\"')) end

local zonesUsed, questsUsed = {}, {}

local function sources(it)
  local out, sides, classes, allClassQuests = {}, {}, 0, true
  for _, s in ipairs(it.sources or {}) do
    local t = s.type
    if t == "quest" then
      out[#out + 1] = ("q~%s~%s~%s"):format(clean(s.name), s.id or "", s.zoneId or "")
      questsUsed[s.id or 0] = true
      if s.zoneId then zonesUsed[s.zoneId] = true end
      sides[#sides + 1] = s.side or 3
      if s.reqClass then classes = bit.bor(classes, s.reqClass) else allClassQuests = false end
    else
      allClassQuests = false
      if t == "drop" or (t == "boe" and s.npc) then
        out[#out + 1] = ("d~%s~%s~%s"):format(clean(s.npc), s.npcId or "", s.zoneId or "")
        if s.zoneId then zonesUsed[s.zoneId] = true end
        sides[#sides + 1] = 3
      elseif t == "boe" then
        out[#out + 1] = "w"
        sides[#sides + 1] = 3
      elseif t == "crafted" then
        out[#out + 1] = ("c~%s~%s~%s"):format(clean(s.profession), s.skill or "", PROFESSION[s.profession or ""] or "")
        sides[#sides + 1] = 3
      elseif t == "vendor" then
        out[#out + 1] = ("v~%s~%s~%s"):format(clean(s.npc), s.npcId or "", s.zoneId or "")
        if s.zoneId then zonesUsed[s.zoneId] = true end
        sides[#sides + 1] = s.side or 3
      end
    end
  end
  -- Whose it is: one faction when every source is that faction's.
  local side
  for _, s in ipairs(sides) do
    if side == nil then side = s elseif side ~= s then side = 3 end
  end
  return out, side or 3, (allClassQuests and #out > 0) and classes or 0
end

local SLOTS = { [1] = 1, [2] = 1, [3] = 1, [5] = 1, [6] = 1, [7] = 1, [8] = 1, [9] = 1, [10] = 1, [11] = 1, [12] = 1,
  [13] = 1, [14] = 1, [15] = 1, [16] = 1, [17] = 1, [20] = 1, [21] = 1, [22] = 1, [23] = 1, [25] = 1, [26] = 1, [28] = 1 }

-- Dungeon zone -> its lowest level, for drops with no required level.
local dungeonMin = {}
for _, z in ipairs(src.Zones or {}) do if z.dungeon or z.raid then dungeonMin[z.id] = z.minLevel end end
for _, d in ipairs(src.Dungeons or {}) do dungeonMin[d.zoneId] = dungeonMin[d.zoneId] or d.minLevel end

-- The level an item is in reach from. Quest rewards and many drops carry no required level (0): the
-- quest gates them, so use the lowest level any of its quests can be taken at (else the quest's level
-- less a few), a dungeon's lowest level, or its item level less five.
local function reach(it)
  if (it.reqLevel or 0) > 0 then return it.reqLevel end
  local best
  for _, s in ipairs(it.sources or {}) do
    local at
    if s.type == "quest" then
      at = (s.reqLevel and s.reqLevel > 0) and s.reqLevel or (s.minLevel or (s.level and s.level - 3))
    elseif s.zoneId and dungeonMin[s.zoneId] then
      at = dungeonMin[s.zoneId]
    end
    if at and (not best or at < best) then best = at end
  end
  return math.max(1, best or ((it.itemLevel or 1) - 5))
end

local ids = {}
for id in pairs(src.Items) do ids[#ids + 1] = id end
table.sort(ids)
local rows = {}
for _, id in ipairs(ids) do
  local it = src.Items[id]
  if SLOTS[it.slot] and (it.class == 2 or it.class == 4) and (it.quality or 0) >= 1 then
    local stats = {}
    local keys = {}
    for k, v in pairs(it.stats or {}) do
      local key = STAT[k]
      if key and type(v) == "number" then keys[key] = (keys[key] or 0) + v end
    end
    if it.weapon and it.weapon.dps then keys.dps = it.weapon.dps end
    local names = {}
    for k in pairs(keys) do names[#names + 1] = k end
    table.sort(names)
    for _, k in ipairs(names) do stats[#stats + 1] = k .. "=" .. num(keys[k]) end
    local list, side, questClasses = sources(it)
    if #list > 0 then
      local mask = it.classMask or 0
      if mask == 0 then mask = questClasses end
      local fields = { clean(it.name), it.slot, reach(it), it.itemLevel or 0, it.quality, it.class,
        it.subclass or 0, side, table.concat(stats, ","), table.concat(list, ";"), mask, it.rand and 1 or 0 }
      rows[#rows + 1] = ("    [%d] = %s,"):format(id, q(table.concat(fields, "|")))
    end
  end
end

-- Zones: FLBiS's zone list (types and level ranges), then any other zone a source names.
local zones, zoneRows = {}, {}
for _, z in ipairs(src.Zones or {}) do
  zones[z.id] = { name = z.name, type = z.raid and "Raid" or z.dungeon and "Dungeon" or z.city and "City" or "Zone", lo = z.minLevel, hi = z.maxLevel }
end
for _, d in ipairs(src.Dungeons or {}) do
  local z = zones[d.zoneId] or { name = d.name, type = "Dungeon" }
  z.lo, z.hi = z.lo or d.minLevel, z.hi or d.maxLevel
  if z.type == "Zone" then z.type = "Dungeon" end
  zones[d.zoneId] = z
end
for id in pairs(zonesUsed) do
  if not zones[id] and src.ZoneNames and src.ZoneNames[id] then zones[id] = { name = src.ZoneNames[id], type = "Zone" } end
end
local zids = {}
for id in pairs(zones) do zids[#zids + 1] = id end
table.sort(zids)
for _, id in ipairs(zids) do
  local z = zones[id]
  zoneRows[#zoneRows + 1] = ("    [%d] = %s,"):format(id, q(("%s|%s|%s|%s|"):format(clean(z.name), z.type, z.lo or "", z.hi or "")))
end

-- Quests: level, and where they start (for the waypoint on a quest's header).
local questRows = {}
local qids = {}
for id in pairs(questsUsed) do if src.Quests[id] then qids[#qids + 1] = id end end
table.sort(qids)
for _, id in ipairs(qids) do
  local qd = src.Quests[id]
  local st = qd.start or {}
  local start = (st.x and st.zoneId) and ("%s|%s|%s|%s"):format(clean(st.name), st.zoneId, num(st.x), num(st.y)) or ""
  if st.zoneId and not zones[st.zoneId] and src.ZoneNames and src.ZoneNames[st.zoneId] then
    zoneRows[#zoneRows + 1] = ("    [%d] = %s,"):format(st.zoneId, q(clean(src.ZoneNames[st.zoneId]) .. "|Zone|||"))
    zones[st.zoneId] = { name = src.ZoneNames[st.zoneId] }
  end
  questRows[#questRows + 1] = ("    [%d] = %s,"):format(id, q(("%s|%s"):format(qd.level or "", start)))
end

-- Dungeons in levelling order, their bosses with levels and each item's drop chance.
local dungeonRows = {}
for _, d in ipairs(src.Dungeons or {}) do
  local bosses = {}
  for _, b in ipairs(d.bosses or {}) do
    if not b.quest then
      local items = {}
      for _, i in ipairs(b.items or {}) do items[#items + 1] = ("%d:%s"):format(i.id, i.pct and num(i.pct) or "") end
      bosses[#bosses + 1] = q(("%s|%s|%s"):format(clean(b.name), b.level or "", table.concat(items, ",")))
    end
  end
  dungeonRows[#dungeonRows + 1] = ("    { zone = %d, bosses = { %s } },"):format(d.zoneId, table.concat(bosses, ", "))
end

local f = assert(io.open(OUT, "w"))
f:write(([[
-- Generated by tools/gear_flbis.lua from Forever Leveling BiS %s's Forever data (Thunder, CurseForge
-- project 1719370), used at the player's direction and credited in README.md; don't edit.
-- One string per item, read by catalog.lua: name|inventory type|required level|item level|quality|
-- class|subclass|faction (1 Alliance, 2 Horde, 3 both)|stats in score.lua's keys|sources|class mask
-- (0: any)|random suffix (1: its stats vary). A source is kind~name~id~zone: d drop (npc), w world drop,
-- q quest (quest id, zone), v vendor (npc id, zone), c crafted (profession~skill~skill line).

local _, ns = ...
local G = ns.gear

G.CATALOG_SOURCE = "Forever Leveling BiS %s by Thunder"

G.ITEMS = {
%s
}

-- Zone id -> name|type|lowest level|highest level|.
G.ZONES = {
%s
}

-- Quest id -> level|giver|giver's zone id|x|y (map percent).
G.QUESTS = {
%s
}

-- Dungeons in levelling order: their bosses as name|level|itemId:drop%%,...
G.DUNGEONS = {
%s
}
]]):format(version, version, table.concat(rows, "\n"), table.concat(zoneRows, "\n"), table.concat(questRows, "\n"), table.concat(dungeonRows, "\n")))
f:close()
print(("wrote %s: %d items, %d zones, %d quests, %d dungeons (FLBiS %s)"):format(OUT, #rows, #zoneRows, #questRows, #dungeonRows, version))
