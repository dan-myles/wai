-- What colour a plate is and whether it's special: reaction, class, tapped and threat colours, the
-- colour curves (execute range, debuff types) that read secret percents without comparing them,
-- the style filters' name/ID lists, and quest mobs from tooltip data.

local _, ns = ...
local E = ns.E
local C = E.C
local M = E.modules.plates
local secret, plain, ask, try = M.secret, M.plain, M.ask, M.try

-- Unit colours -------------------------------------------------------------------------------------

-- "hostile" | "neutral" | "friendly". UnitReaction can be secret; the yes/no APIs back it up.
function M.reaction(u)
    local r = ask(UnitReaction, u, "player")
    if type(r) == "number" then
        if r <= 3 then return "hostile" end
        return r == 4 and "neutral" or "friendly"
    end
    if ask(UnitIsEnemy, "player", u) then return "hostile" end
    if ask(UnitIsFriend, "player", u) then return "friendly" end
    local attack = ask(UnitCanAttack, "player", u)
    if attack == true then return "neutral" end
    if attack == false then return "friendly" end
    -- Nothing readable: identities go secret around enemies, so treat it as one.
    return "hostile"
end

-- A player's class colour as { r, g, b }, plus whether it's readable. A secret class token can't
-- index RAID_CLASS_COLORS, but C_ClassColor takes it and hands back (secret) components.
function M.classColor(u)
    local class = select(2, M.try(UnitClass, u))
    if type(class) == "nil" then return nil end -- not `== nil`: the class may be secret
    if not secret(class) then
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return { c.r, c.g, c.b }, true end
        return nil
    end
    local api = C_ClassColor and C_ClassColor.GetClassColor
    local col = api and try(api, class)
    if col == nil or secret(col) then return nil end
    local ok, r, g, b = pcall(col.GetRGB, col)
    if ok then return { r, g, b }, false end
end

-- UnitThreatSituation: 3 tanking securely, 2 tanking but losing it, 1 about to pull, 0 not tanking.
local TANK = { [3] = "threatGood", [2] = "threatWarn", [1] = "threatWarn", [0] = "threatBad" }
local DPS = { [3] = "threatBad", [2] = "threatBad", [1] = "threatWarn", [0] = "threatGood" }

-- The health bar's colour before style filters: a { r, g, b } and whether its parts are readable.
-- Tapped beats everything; players use class colours; hostile NPCs use threat when it's on and
-- they have a threat table with you; everything else is its reaction.
function M.baseColor(u)
    local db = M.db
    local colors = db.colors
    if ask(UnitIsTapDenied, u) and not ask(UnitPlayerControlled, u) then return colors.tapped, true end
    local player = ask(UnitIsPlayer, u)
    if player and db.classColors then
        local c, readable = M.classColor(u)
        if c then return c, readable end
    end
    local kind = M.reaction(u)
    if not player and kind ~= "friendly" and db.threat.mode ~= "off" then
        local status = ask(UnitThreatSituation, "player", u)
        local key = type(status) == "number" and (db.threat.mode == "tank" and TANK or DPS)[status]
        if key then return colors[key], true end
    end
    return colors[kind], true
end

-- Curves ---------------------------------------------------------------------------------------------

-- A step colour curve from { { x, colour }, ... }, or nil when the client has no curves.
local function curve(points)
    local api = C_CurveUtil
    if not (api and api.CreateColorCurve and CreateColor) then return nil end
    local ok, k = pcall(function()
        local k = api.CreateColorCurve()
        local types = Enum and Enum.LuaCurveType
        if types and types.Step then k:SetType(types.Step) end
        for _, p in ipairs(points) do k:AddPoint(p[1], M.colorObject(p[2])) end
        return k
    end)
    if ok then return k end
end
M.curve = curve

-- Execute range: the base colour above the threshold, the execute colour under it. Evaluated by
-- UnitHealthPercent itself, so the secret percent is never compared here.
function M.executeCurve(c)
    local f = M.db.filters
    local key = ("%.3f,%.3f,%.3f"):format(c[1], c[2], c[3])
    local k = M.curves[key]
    if k == nil then
        k = curve({ { 0, f.executeColor }, { f.execute / 100, c } }) or false
        M.curves[key] = k
    end
    return k or nil
end

-- Debuff borders by dispel type, keyed like the client's enum (0 none, 1 Magic, 2 Curse, 3 Disease,
-- 4 Poison; 9 Enrage, 11 Bleed). Buffs with no type get a quiet hairline instead of red.
local TYPES = { [1] = "Magic", [2] = "Curse", [3] = "Disease", [4] = "Poison", [9] = "none", [11] = "none" }
local dispel = {}
function M.dispelCurve(kind)
    if dispel[kind] == nil then
        local none = kind == "buff" and C.lineStrong or E.colors.debuff.none
        local points = { { 0, none } }
        for i, name in pairs(TYPES) do points[#points + 1] = { i, E.colors.debuff[name] or none } end
        table.sort(points, function(a, b) return a[1] < b[1] end)
        dispel[kind] = curve(points) or false
    end
    return dispel[kind] or nil
end

-- Style filters ----------------------------------------------------------------------------------------
-- Lists are option strings ("Hogger, 448"), so the agent and the profile string can carry them.

local lists = {}
function M.list(text)
    text = type(text) == "string" and text or ""
    local l = lists[text]
    if l then return l end
    l = { names = {}, ids = {}, empty = true }
    for part in text:gmatch("[^,;]+") do
        local v = strtrim(part)
        if v ~= "" then
            l.empty = false
            local id = tonumber(v)
            if id then l.ids[id] = true else l.names[v:lower()] = true end
        end
    end
    lists[text] = l
    return l
end

-- Creature-0-[server]-[instance]-[zone]-[npcID]-[spawn]
function M.npcID(u)
    local guid = ask(UnitGUID, u)
    if type(guid) ~= "string" then return nil end
    return tonumber(guid:match("^%a+%-%x+%-%x+%-%x+%-%x+%-(%d+)"))
end

-- Whether a unit is on the highlight list. Secret names and GUIDs simply don't match.
function M.unitMatch(u)
    local l = M.list(M.db.filters.units)
    if l.empty then return false end
    local name = ask(UnitName, u)
    if type(name) == "string" and l.names[name:lower()] then return true end
    local id = M.npcID(u)
    return id ~= nil and l.ids[id] == true
end

function M.castMatch(spellID, name)
    local l = M.list(M.db.filters.casts)
    if l.empty then return false end
    local id = plain(spellID)
    if type(id) == "number" and l.ids[id] then return true end
    name = plain(name)
    return type(name) == "string" and l.names[name:lower()] == true
end

-- Quest mobs ---------------------------------------------------------------------------------------------
-- The unit's tooltip lists the quest objectives it counts for. Only unfinished ones count; a line
-- without a count ("Slay the Thistlefur chief") counts while it's there.

local function unfinished(text)
    if secret(text) or type(text) ~= "string" then return true end
    local cur, max = text:match("(%d+)%s*/%s*(%d+)")
    if cur then return tonumber(cur) < tonumber(max) end
    local pct = text:match("(%d+)%%")
    return not pct or tonumber(pct) < 100
end

function M.questUnit(u)
    local tip = C_TooltipInfo
    local types = Enum and Enum.TooltipDataLineType
    if not (tip and tip.GetUnit and types and types.QuestObjective) then return false end
    local data = try(tip.GetUnit, u)
    if secret(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return false end
    for _, line in ipairs(data.lines) do
        local kind = line.type
        if secret(kind) then return false end
        if kind == types.QuestObjective and unfinished(line.leftText) then return true end
    end
    return false
end
