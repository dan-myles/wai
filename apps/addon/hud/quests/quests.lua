-- Quests: wai's own objective tracker in place of Blizzard's (ObjectiveTrackerFrame on this client,
-- QuestWatchFrame or WatchFrame on older ones). This file reads the quest log; tracker.lua draws it
-- and card.lua is the quest card a click opens.
--
-- The classic quest log API (GetQuestLogTitle, GetQuestLogLeaderBoard) is what Forever is known to
-- answer (context.lua and ask.lua read it every message); C_QuestLog is used only where it adds
-- something (watches, distance, waypoints) and every call is pcall'd, since either family can be
-- missing or return secrets on this client.
--
-- No quest item buttons: they'd have to be secure action buttons, which make the whole tracker
-- protected in combat (no collapsing, no re-layout). Quest items are used from the bags.

local _, ns = ...
local E = ns.E

local M = E.module("quests", {
    label = "Quest tracker",
    order = 47,
    defaults = {
        show = "watched", group = "zone", maxQuests = 12, combat = "keep",
        width = 240, height = E.compact and 280 or 380, size = 12, levels = true, dimDone = true,
    },
    options = {
        { title = "Tracker", rows = {
            { key = "show", type = "select", values = { { "watched", "Tracked" }, { "all", "All" } },
                label = "Quests", hint = "Only the quests you track, or everything in your log." },
            { key = "group", type = "select", values = { { "zone", "Zone" }, { "distance", "Nearest" }, { "none", "None" } },
                label = "Group by", hint = "Your log's zones (where you are first), or nearest first." },
            { key = "maxQuests", type = "range", min = 1, max = 25, step = 1, label = "Most quests shown" },
            { key = "combat", type = "select", values = { { "keep", "Keep" }, { "collapse", "Collapse" }, { "hide", "Hide" } },
                label = "In combat", hint = "Fold the tracker to its header, or hide it, while you fight." },
        } },
        { title = "Look", rows = {
            { key = "width", type = "range", min = 180, max = 360, step = 2, label = "Width" },
            { key = "height", type = "range", min = 120, max = 700, step = 10, label = "Height", hint = "Quests past this fold into \"more\"." },
            { key = "size", type = "range", min = 10, max = 15, step = 1, label = "Text size" },
            { key = "levels", type = "toggle", label = "Quest levels", hint = "A [24] before each title, coloured by difficulty." },
            { key = "dimDone", type = "toggle", label = "Dim finished objectives" },
        } },
    },
})

-- Client calls --------------------------------------------------------------------------------------

local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) if not secret(v) and type(v) == "number" then return v end end
local function str(v) if not secret(v) and type(v) == "string" and v ~= "" then return v end end
local function truthy(v) return not secret(v) and v ~= nil and v ~= false and v ~= 0 end

local function pass(ok, ...) if ok then return ... end end
local function call(fn, ...)
    if type(fn) == "function" then return pass(pcall(fn, ...)) end
end
M.call, M.num, M.str = call, num, str

local function QL(name) return C_QuestLog and C_QuestLog[name] end

-- Watched quests by ID (C_QuestLog) and by log index (the classic API). Both are read because this
-- client has both families and it isn't known which one the game's own watch list feeds.
local function watches()
    local ids, indexes = {}, {}
    local count, byIndex = QL("GetNumQuestWatches"), QL("GetQuestIDForQuestWatchIndex")
    if count and byIndex then
        for i = 1, num(call(count)) or 0 do
            local id = num(call(byIndex, i))
            if id then ids[id] = true end
        end
    end
    if GetNumQuestWatches and GetQuestIndexForWatch then
        for i = 1, num(call(GetNumQuestWatches)) or 0 do
            local index = num(call(GetQuestIndexForWatch, i))
            if index then indexes[index] = true end
        end
    end
    return ids, indexes
end

local function watched(q, ids, indexes)
    if (q.id and ids[q.id]) or indexes[q.index] then return true end
    if IsQuestWatched and truthy(call(IsQuestWatched, q.index)) then return true end
    local byID = QL("IsQuestWatched")
    return q.id ~= nil and byID ~= nil and truthy(call(byID, q.id))
end

-- "Gnoll Paw: 3/8" -> name and count, so the count can sit right-aligned.
local function objective(text, done)
    local name, have, need = text:match("^(.-):%s*(%d+)%s*/%s*(%d+)%s*$")
    return { text = name or text, have = tonumber(have), need = tonumber(need),
        count = have and (have .. "/" .. need), done = truthy(done) }
end

function M.objectives(q)
    local out = {}
    local n = num(call(GetNumQuestLeaderBoards, q.index))
    if n then
        for j = 1, n do
            local text, _, done = call(GetQuestLogLeaderBoard, j, q.index)
            if str(text) then out[#out + 1] = objective(text, done) end
        end
        return out
    end
    local list = q.id and call(QL("GetQuestObjectives"), q.id)
    if type(list) ~= "table" or secret(list) then return out end
    for _, o in ipairs(list) do
        if type(o) == "table" and str(o.text) then out[#out + 1] = objective(o.text, o.finished) end
    end
    return out
end

-- Every quest in the log (headers become each quest's zone).
function M.read()
    local ids, indexes = watches()
    local list, zone = {}, nil
    for i = 1, num(call(GetNumQuestLogEntries)) or 0 do
        local title, level, _, isHeader, _, isComplete, _, id = call(GetQuestLogTitle, i)
        if str(title) then
            if truthy(isHeader) then
                zone = title
            else
                local state = not secret(isComplete) and isComplete or nil
                local q = { index = i, id = num(id), title = title, level = num(level), zone = zone,
                    complete = state == 1 or state == true, failed = state == -1 }
                q.key = q.id or title
                q.watched = watched(q, ids, indexes)
                list[#list + 1] = q
            end
        end
    end
    return list
end

local function distance(q)
    local d = q.id and num(call(QL("GetDistanceSqToQuest"), q.id))
    return d and d >= 0 and d or nil
end

-- What the tracker shows: { { title (nil: no header), key, quests = { ... } } }, and the count.
function M.sections()
    local db = M.db
    local quests = {}
    for _, q in ipairs(M.read()) do
        if db.show == "all" or q.watched then quests[#quests + 1] = q end
    end
    local sections = {}
    if db.group == "zone" then
        local here = str(call(GetZoneText))
        local byZone = {}
        for _, q in ipairs(quests) do
            local zone = q.zone or "Other"
            if not byZone[zone] then
                byZone[zone] = { title = zone, key = "zone:" .. zone, quests = {} }
                -- Where the player is goes first; the rest keep the log's order.
                if zone == here then table.insert(sections, 1, byZone[zone]) else sections[#sections + 1] = byZone[zone] end
            end
            local s = byZone[zone]
            s.quests[#s.quests + 1] = q
        end
    else
        if db.group == "distance" then
            for i, q in ipairs(quests) do q.order, q.dist = i, distance(q) end
            table.sort(quests, function(a, b)
                if a.dist and b.dist then return a.dist < b.dist end
                if a.dist or b.dist then return a.dist ~= nil end
                return a.order < b.order
            end)
        end
        sections[1] = { title = db.group == "distance" and "Nearest" or nil, key = "all", quests = quests }
    end
    -- Objectives only for what can be shown: each costs a client call per line.
    local left = db.maxQuests
    for _, s in ipairs(sections) do
        for i, q in ipairs(s.quests) do
            if left <= 0 then
                s.quests[i] = nil
            else
                left = left - 1
                q.objectives = M.objectives(q)
            end
        end
    end
    return sections, db.maxQuests - left
end

-- Tracking --------------------------------------------------------------------------------------------

-- Player clicks only. Both API families are called: each ignores what it doesn't know.
function M.track(q, on)
    local byID = QL(on and "AddQuestWatch" or "RemoveQuestWatch")
    if byID and q.id then call(byID, q.id) end
    local byIndex = on and AddQuestWatch or RemoveQuestWatch
    if byIndex then call(byIndex, q.index) end
    M.refresh()
end

function M.isWatched(q)
    local ids, indexes = watches()
    return watched(q, ids, indexes)
end

-- Where a quest's next step is: the client's own waypoint, else its marker on the player's map.
-- Returns mapID, x, y (0-1) or nil.
function M.where(q)
    if not q.id then return end
    local map, x, y = call(QL("GetNextWaypoint"), q.id)
    if num(map) and num(x) and num(y) then return map, x, y end
    map = C_Map and num(call(C_Map.GetBestMapForUnit, "player"))
    local list = map and call(QL("GetQuestsOnMap"), map)
    if type(list) ~= "table" or secret(list) then return end
    for _, p in ipairs(list) do
        if type(p) == "table" and num(p.questID) == q.id and num(p.x) and num(p.y) then return map, p.x, p.y end
    end
end

-- The log's description for a quest. Selecting an entry is how the classic API reads it; the
-- player's own selection is put back.
function M.description(q)
    if not (SelectQuestLogEntry and GetQuestLogQuestText) then return end
    local previous = num(call(GetQuestLogSelection)) or 0
    call(SelectQuestLogEntry, q.index)
    local text = call(GetQuestLogQuestText)
    call(SelectQuestLogEntry, previous)
    return str(text)
end

-- Refreshing -----------------------------------------------------------------------------------------

-- Quest events come in bursts (one kill fires several); redraw once per burst.
local pending = false
function M.refresh()
    if pending or not M.running then return end
    pending = true
    C_Timer.After(0.1, ns.core.guard(function()
        pending = false
        M.render()
        if M.refreshCard then M.refreshCard() end
    end))
end

local EVENTS = {
    "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "QUEST_WATCH_UPDATE", "UNIT_QUEST_LOG_CHANGED",
    "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "ZONE_CHANGED_NEW_AREA",
}

-- Blizzard's tracker is parked, not unregistered, so the game's own watch bookkeeping keeps running.
-- It can hold secure quest item buttons, which make it protected in combat: move it out of combat.
local BLIZZARD = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" }
local function park(frame)
    E.afterCombat("quests:park:" .. tostring(frame:GetName()), function() E.kill(frame, true) end)
end

function M:Initialize()
    M.build()
    for _, name in ipairs(BLIZZARD) do
        local f = _G[name]
        if f then
            park(f)
            -- The retail managed-frame container re-parents its frames on layout.
            if f.SetParent then
                hooksecurefunc(f, "SetParent", ns.core.guard(function(self, parent)
                    if parent ~= E.hidden then park(self) end
                end))
            end
        end
    end
    for _, event in ipairs(EVENTS) do E.on(event, M.refresh) end
    E.on("PLAYER_REGEN_DISABLED", function() M.fighting = true; M.render() end)
    E.on("PLAYER_REGEN_ENABLED", function() M.fighting = false; M.render() end)
    self:Update()
end

function M:Update()
    M.layout()
    M.render()
end
