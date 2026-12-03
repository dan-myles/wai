-- The quest tracker: renders the watched quests from the classic quest log API, follows updates,
-- untracks on shift-click, opens wai's quest card, folds in combat, and survives secret titles.
local function click(b, button) b.scripts.OnClick(b, button or "LeftButton") end

return {
  stubs = function(W)
    if not _G.ObjectiveTrackerFrame then _G.ObjectiveTrackerFrame = W.new("Frame", UIParent, "ObjectiveTrackerFrame") end
    W.questLog = {
      { header = "Ashenvale" },
      { title = "Bathran's Hair", level = 22, id = 1001, objectives = { { "Bathran's Hair: 2/5", false } } },
      { title = "The Ruins of Stardust", level = 24, id = 1002, complete = true, objectives = { { "Handful of Stardust: 5/5", true } } },
      { header = "Darkshore" },
      { title = "Beached Sea Creature", level = 18, id = 2001, objectives = { { "Sea Creature Bones", false }, { "Grizzled Scalp: 1/3", false } } },
      { title = "Untracked One", level = 20, id = 2002, objectives = {} },
    }
    W.questWatches = { 2, 3, 5 }
    W.questSelected = 0
    local function entry(i) return W.questLog[i] end
    _G.GetNumQuestLogEntries = function() return #W.questLog end
    _G.GetQuestLogTitle = function(i)
      local e = entry(i)
      if not e then return end
      if e.header then return e.header, 0, nil, true end
      return e.title, e.level, nil, false, nil, e.complete and 1 or nil, nil, e.id
    end
    _G.GetNumQuestLeaderBoards = function(i) local e = entry(i); return e and e.objectives and #e.objectives or 0 end
    _G.GetQuestLogLeaderBoard = function(j, i)
      local o = entry(i) and entry(i).objectives[j]
      if o then return o[1], "monster", o[2] end
    end
    _G.GetNumQuestWatches = function() return #W.questWatches end
    _G.GetQuestIndexForWatch = function(i) return W.questWatches[i] end
    _G.RemoveQuestWatch = function(index)
      W.removedWatch = index
      for i, w in ipairs(W.questWatches) do if w == index then table.remove(W.questWatches, i) break end end
    end
    _G.AddQuestWatch = function(index) table.insert(W.questWatches, index) end
    _G.GetQuestLogSelection = function() return W.questSelected end
    _G.SelectQuestLogEntry = function(i) W.questSelected = i end
    _G.GetQuestLogQuestText = function()
      local e = entry(W.questSelected)
      return e and e.title and ("Description of " .. e.title), "objectives"
    end
    _G.GetQuestDifficultyColor = function() return { r = 0.25, g = 0.75, b = 0.25 } end
    _G.C_QuestLog = _G.C_QuestLog or {}
  end,

  run = function(t)
    local E, W, ns = t.E, t.W, t.ns
    local M = E.modules.quests
    t.ok(M and M.running, "quests module runs")
    local function settle() W.tick(0.2, 2) end
    local function count(pattern) return #W.texts(pattern) end
    local function blockFor(title)
      for _, b in ipairs(M.blocks) do if b:IsShown() and b.quest and b.quest.title == title then return b end end
    end

    -- Blizzard's tracker is parked; ours sits on the Quests mover
    t.eq(ObjectiveTrackerFrame:GetParent(), E.hidden, "Blizzard tracker hidden")
    t.ok(E.movers.Quests and E.movers.Quests.frame == _G.WaiQuestTracker, "tracker on the Quests mover")
    ObjectiveTrackerFrame:SetParent(UIParent)
    t.eq(ObjectiveTrackerFrame:GetParent(), E.hidden, "re-parked when Blizzard re-parents it")

    -- Watched quests, zone sections (where the player is first), objectives with counts
    t.eq(count("^Bathran's Hair$"), 2, "title and objective")
    t.eq(count("^2/5$"), 1, "objective count right-aligned")
    t.eq(count("^Ready to turn in$"), 1, "complete quest")
    t.eq(count("^Beached Sea Creature$"), 1, "other zone")
    t.eq(count("^Untracked One$"), 0, "untracked quest left out")
    t.eq(count("^ASHENVALE$"), 1, "zone section")
    t.eq(count("^%[22%]$"), 1, "level tag")
    local ash, dark = blockFor("Bathran's Hair"), blockFor("Beached Sea Creature")
    t.ok(select(3, ash:GetPoint(1)) > select(3, dark:GetPoint(1)), "player's zone first")

    -- Updates follow the log
    W.questLog[2].objectives[1][1] = "Bathran's Hair: 4/5"
    W.fire("QUEST_LOG_UPDATE")
    settle()
    t.eq(count("^4/5$"), 1, "objective progress updated")

    -- Show everything; group by distance
    t.ok(E.set("quests.show", "all"), "show all")
    t.eq(count("^Untracked One$"), 1, "untracked quest shown with show=all")
    C_QuestLog.GetDistanceSqToQuest = function(id) return id == 2001 and 100 or id == 1001 and 900 or nil end
    t.ok(E.set("quests.group", "distance"), "group by distance")
    t.eq(count("^NEAREST$"), 1, "nearest section")
    t.ok(select(3, blockFor("Beached Sea Creature"):GetPoint(1)) > select(3, blockFor("Bathran's Hair"):GetPoint(1)), "nearest first")
    C_QuestLog.GetDistanceSqToQuest = nil
    E.set("quests.group", "zone")
    E.set("quests.show", "watched")

    -- Shift-click untracks
    W.shift = true
    click(blockFor("Beached Sea Creature"))
    W.shift = false
    t.eq(W.removedWatch, 5, "untracked by log index")
    settle()
    t.eq(count("^Beached Sea Creature$"), 0, "untracked quest gone")
    AddQuestWatch(5)

    -- Right-click folds one quest's objectives
    click(blockFor("Bathran's Hair"), "RightButton")
    t.eq(count("^4/5$"), 0, "objectives folded")
    click(blockFor("Bathran's Hair"), "RightButton")
    t.eq(count("^4/5$"), 1, "objectives back")

    -- Click opens wai's quest card with the log's description, and its buttons do their thing
    local asked, way, opened
    local real = { ns.ask, ns.way, ns.worldmap }
    ns.ask = { questLog = function(i) asked = i end }
    ns.way = { set = function(map, x, y, label) way = { map, x, y, label }; return true end }
    ns.worldmap = { open = function(map, x, y) opened = { map, x, y } end }
    C_QuestLog.GetNextWaypoint = function(id) if id == 1001 then return 1440, 0.5, 0.6 end end
    W.questSelected = 3
    click(blockFor("Bathran's Hair"))
    local card = _G.WaiQuestCard
    t.ok(card and card:IsShown(), "card open")
    t.eq(count("^Description of Bathran's Hair$"), 1, "description")
    t.eq(W.questSelected, 3, "player's log selection put back")
    click(card.way)
    t.eq(way and way[1], 1440, "waypoint set")
    t.eq(way[4], "Bathran's Hair", "waypoint label")
    click(card.map)
    t.eq(opened and opened[2], 50, "shown on wai's map")
    click(card.ask)
    t.eq(asked, 2, "asked wai with the log index")
    t.ok(not card:IsShown(), "asking closes the card")
    local onMap = C_QuestLog.GetQuestsOnMap
    C_QuestLog.GetQuestsOnMap = function() return {} end
    click(blockFor("The Ruins of Stardust"))
    t.ok(card:IsShown(), "card for another quest")
    t.ok(not card.way:IsShown(), "no waypoint button without coordinates")
    C_QuestLog.GetQuestsOnMap = onMap
    click(card.track)
    settle()
    t.ok(not card:IsShown() or card.track.label:GetText() == "Track", "untracked from the card")
    AddQuestWatch(3)
    card:Hide()
    ns.ask, ns.way, ns.worldmap = real[1], real[2], real[3]
    C_QuestLog.GetNextWaypoint = nil
    settle()

    -- Combat: collapse to the header, or hide
    t.ok(E.set("quests.combat", "collapse"), "collapse in combat")
    W.combat(true)
    t.eq(count("^Bathran's Hair$"), 0, "folded in combat")
    t.eq(count("^QUESTS$"), 1, "header stays")
    W.combat(false)
    t.eq(count("^Bathran's Hair$"), 2, "back after combat")
    E.set("quests.combat", "hide")
    W.combat(true)
    t.eq(count("^QUESTS$"), 0, "hidden in combat")
    W.combat(false)
    t.eq(count("^QUESTS$"), 1, "shown after combat")
    E.set("quests.combat", "keep")

    -- The header folds everything
    click(M.header)
    t.eq(count("^Bathran's Hair$"), 0, "header folds the tracker")
    click(M.header)

    -- Secret titles are skipped, not compared
    W.questLog[2].title = W.secret("Bathran's Hair")
    W.fire("QUEST_LOG_UPDATE")
    settle()
    t.eq(count("^Ready to turn in$"), 1, "the rest still render")
    W.questLog[2].title = "Bathran's Hair"

    -- Nothing tracked: nothing on screen
    local saved = W.questWatches
    W.questWatches = {}
    W.fire("QUEST_WATCH_LIST_CHANGED")
    settle()
    t.eq(count("^QUESTS$"), 0, "empty tracker hidden")
    W.questWatches = saved
    W.fire("QUEST_WATCH_LIST_CHANGED")
    settle()
    t.eq(count("^QUESTS$"), 1, "back when something is tracked")
  end,
}
