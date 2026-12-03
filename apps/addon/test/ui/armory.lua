-- The character armory: it follows Blizzard's CharacterFrame (opens and closes with it, shows its own
-- page for the sheet's, lifts other panels and the bags over itself, closes only through Blizzard's
-- own close button), lays out the gear cards (best in slot in gold), runs the player's own clicks
-- (tooltip, links, equipping from the cursor, drag), moves the camera to a picked piece, draws
-- weapons (a gun is held), turns and zooms, shows stats (secret ones as "–"), its own pages (whose
-- tabs never touch Blizzard's sheet), and the pet standing beside you. The stub's player is a level 34 Night Elf hunter.

-- A ModelScene whose actors record what's done to them, sized like a human (the first is you, the
-- second your pet).
local function modelScene(W)
  local create = _G.CreateFrame
  _G.CreateFrame = function(kind, name, parent, template)
    local f = create(kind, name, parent, template)
    if kind == "ModelScene" then
      f.camera = {}
      f.SetCameraPosition = function(self, x, y, z) self.camera.pos = { x, y, z } end
      f.SetCameraOrientationByYawPitchRoll = function(self, yaw, pitch) self.camera.yaw, self.camera.pitch = yaw, pitch end
      f.CreateActor = function(self)
        local a = { calls = {}, yaw = 0, sheathed = true, anim = 0, shown = true }
        W.actors = W.actors or {}
        W.actors[#W.actors + 1] = a
        W.actor, W.petActor = W.actors[1], W.actors[2]
        a.Show = function() a.shown = true end
        a.Hide = function() a.shown = false end
        local function rec(n) return function(_, ...) a.calls[#a.calls + 1] = { n, ... } end end
        a.SetModelByUnit = function(_, unit) a.unit = unit; a.calls[#a.calls + 1] = { "SetModelByUnit", unit } end
        a.SetYaw = function(_, y) a.yaw = y end
        a.SetAnimation = function(_, id) a.anim = id end
        a.SetSheathed = function(_, s) a.sheathed = s end
        a.TryOn = rec("TryOn")
        a.Dress = rec("Dress")
        a.UndressSlot = rec("UndressSlot")
        a.SetUseCenterForOrigin, a.SetPosition, a.SetScript = rec("SetUseCenterForOrigin"), rec("SetPosition"), rec("SetScript")
        a.IsLoaded = function() return true end
        a.GetActiveBoundingBox = function() return { x = -0.4, y = -0.3, z = 0 }, { x = 0.4, y = 0.3, z = 2.2 } end
        self.actor = a
        return a
      end
    end
    return f
  end
end

local function has(list, pattern)
  for _, s in ipairs(list) do if s:find(pattern) then return true end end
  return false
end

return {
  stubs = function(W)
    modelScene(W)
    _G.PaperDollFrame = _G.PaperDollFrame or CreateFrame("Frame", "PaperDollFrame", _G.CharacterFrame)
    for _, n in ipairs({ "ReputationFrame", "SkillsFrame", "PVPRankFrame", "SpellBookFrame", "ContainerFrame2" }) do
      _G[n] = _G[n] or CreateFrame("Frame", n, UIParent)
    end
    W.panels = {}
    _G.ShowUIPanel = _G.ShowUIPanel or function(f) W.panels[#W.panels + 1] = f; f:Show() end
    _G.HideUIPanel = _G.HideUIPanel or function(f) f:Hide() end
    _G.UpdateUIPanelPositions = _G.UpdateUIPanelPositions or function() end
    _G.CharacterFrameCloseButton = CreateFrame("Button", "CharacterFrameCloseButton", _G.CharacterFrame)
    CharacterFrameCloseButton.Click = function() HideUIPanel(CharacterFrame) end
  end,

  run = function(t)
    local W, ns, E = t.W, t.ns, t.E
    local A = ns.armory
    local S, P, St = A.scene, A.slots, A.stats
    t.ok(E.modules.armory.running and A.frame, "the armory is built at login")
    t.eq(S.kind, "scene", "a ModelScene with an actor")
    local sheetWasShown = CharacterFrame:IsShown()

    -- The client, as this suite needs it ---------------------------------------------------------------------
    local saved = {}
    local function swap(name, v) if saved[name] == nil then saved[name] = rawget(_G, name) or false end _G[name] = v end
    local ITEMS = {
      [1] = { "Ranger Cap", 3, 135, "item:101:0" }, [5] = { "Deep Jerkin", 2, 136, "item:105:1887" },
      [16] = { "Ironpatch Blade", 3, 137, "item:116:0" }, [18] = { "Hunting Rifle", 2, 138, "item:118:0" },
      [0] = { "Heavy Shot", 1, 139, "item:200:0" },
    }
    local worn = {}
    for id, it in pairs(ITEMS) do worn[id] = ("|cff0070dd|H%s::::::::::::|h[%s]|h|r"):format(it[4], it[1]) end
    local SLOT_IDS = { HeadSlot = 1, NeckSlot = 2, ShoulderSlot = 3, ShirtSlot = 4, ChestSlot = 5, WaistSlot = 6, LegsSlot = 7, FeetSlot = 8,
      WristSlot = 9, HandsSlot = 10, Finger0Slot = 11, Finger1Slot = 12, Trinket0Slot = 13, Trinket1Slot = 14, BackSlot = 15,
      MainHandSlot = 16, SecondaryHandSlot = 17, RangedSlot = 18, TabardSlot = 19, AmmoSlot = 0 }
    swap("GetInventorySlotInfo", function(name) return SLOT_IDS[name], 136500 + (SLOT_IDS[name] or 0) end)
    swap("GetInventoryItemLink", function(_, id) return worn[id] end)
    swap("GetInventoryItemTexture", function(_, id) return worn[id] and ITEMS[id][3] or nil end)
    swap("GetInventoryItemQuality", function(_, id) return worn[id] and ITEMS[id][2] or nil end)
    swap("IsInventoryItemLocked", function() return false end)
    swap("UnitUsesAmmo", function() return true end)
    swap("GetInventoryItemCount", function(_, id) return id == 0 and 200 or 1 end)
    local picked, handled = {}, {}
    swap("PickupInventoryItem", function(id) picked[#picked + 1] = id end)
    swap("CursorHasItem", function() return W.cursorItem == true end)
    swap("IsModifiedClick", function() return W.shift == true end)
    swap("HandleModifiedItemClick", function(link) handled[#handled + 1] = link; return true end)
    swap("GetAverageItemLevel", function() return 33.6, 33.4 end)
    swap("GetGuildInfo", function() return "Wardens of Ashenvale" end)
    swap("UnitFactionGroup", function() return "Alliance", "Alliance" end)
    swap("UnitStat", function(_, i) return 50, 60 + i, i == 2 and 10 or 0, 0 end)
    swap("UnitArmor", function() return 900, 1240, 1240, 0, 0 end)
    swap("UnitRangedDamage", function() return 2.9, 61.2, 88.7 end)
    swap("UnitRangedAttackPower", function() return 300, 40, 0 end)
    swap("GetRangedCritChance", function() return 7.25 end)
    swap("GetDodgeChance", function() return 6.1 end)
    swap("UnitResistance", function(_, school) return 0, school * 5 end)
    swap("HasPetUI", function() return W.petUI end)
    local FACTIONS = {
      { name = "Alliance", isHeader = true, isCollapsed = false },
      { name = "Darnassus", reaction = 7, currentReactionThreshold = 21000, nextReactionThreshold = 42000, currentStanding = 25200, factionID = 69, description = "The night elves' capital." },
      { name = "Stormwind", reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 4000, factionID = 72, isWatched = true },
      { name = "Steamwheedle Cartel", isHeader = true, isCollapsed = true },
    }
    swap("C_Reputation", {
      GetNumFactions = function() return #FACTIONS end,
      GetFactionDataByIndex = function(i) return FACTIONS[i] end,
      SetWatchedFactionByIndex = function(i) W.watched = i end,
      CollapseFactionHeader = function(i) W.collapsed = i end,
      ExpandFactionHeader = function(i) W.expanded = i end,
    })
    local SKILLS = {
      { name = "Professions", isHeader = true, skillID = 11 },
      { name = "Skinning", rank = 142, maxRank = 150, skillLineCategoryID = 11, modifier = 0, skillID = 393, parentSkillLineID = 0 },
      { name = "Skinning", rank = 142, maxRank = 150, skillLineCategoryID = 11, modifier = 0, skillID = 2557, parentSkillLineID = 393 },
      { name = "Leatherworking", rank = 130, maxRank = 150, skillLineCategoryID = 11, modifier = 5, skillID = 165, parentSkillLineID = 0 },
      { name = "Dragonscale Leatherworking", rank = 1, maxRank = 1, skillLineCategoryID = 11, skillID = 2001, parentSkillLineID = 165 },
      { name = "Armor Proficiencies", isHeader = true, skillID = 8 },
      { name = "Mail", rank = 1, maxRank = 1, skillLineCategoryID = 8 },
      { name = "Class Skills", isHeader = true, skillID = 7 },
      { name = "Hidden Class", rank = 1, maxRank = 1, skillLineCategoryID = 7 },
    }
    swap("C_SkillInfo", { GetNumSkillLines = function() return #SKILLS end, GetSkillLineInfo = function(i) return SKILLS[i] end })
    swap("C_MajorFactions", { GetMajorFactionProgressionInfo = function(id)
      if id == 2800 then return { renownLevel = 3, renownReputationEarned = 1200, renownLevelThreshold = 3000, maxLevel = 14, currentWeekProgressiveMaxLevel = 5 } end
    end })
    swap("GetCurrentArenaSeason", function() return 2 end)
    swap("C_SeasonInfo", { GetTimeUntilCurrentPVPSeasonEnd = function() return 5 * 86400 + 3600 end })
    swap("GetPVPLifetimeStats", function() return 1523, 2, 4 end)
    local cItem = {}
    for k, v in pairs(_G.C_Item or {}) do cItem[k] = v end
    cItem.GetItemInfoInstant = function(link)
      if type(link) == "string" and link:find("item:118") then return 118, "Weapon", "Guns", "INVTYPE_RANGEDRIGHT", 138, 2, 3 end
      if type(link) == "string" and link:find("item:116") then return 116, "Weapon", "One-Handed Swords", "INVTYPE_WEAPON", 137, 2, 7 end
      return 1, "Armor", "Leather", "INVTYPE_HEAD", 1, 4, 2
    end
    swap("C_Item", cItem)
    swap("C_TooltipInfo", { GetInventoryItem = function(_, id)
      if id == 5 then return { lines = { { leftText = "Deep Jerkin", type = 0 }, { leftText = "+4 Agility", type = 15 } } } end
    end })
    swap("Enum", setmetatable({ TooltipDataLineType = { ItemEnchantmentPermanent = 15 } }, { __index = saved.Enum or Enum }))
    local tabs = {}
    local SUB = { "PaperDollFrame", "ReputationFrame", "SkillsFrame", "PVPRankFrame" }
    swap("ToggleCharacter", function(tab, onlyShow)
      tabs[#tabs + 1] = tab
      local sub = _G[tab]
      if CharacterFrame:IsShown() and sub:IsShown() then
        if not onlyShow then HideUIPanel(CharacterFrame) end
        return
      end
      for _, n in ipairs(SUB) do if n ~= tab then _G[n]:Hide() end end
      sub:Show()
      if not CharacterFrame:IsShown() then ShowUIPanel(CharacterFrame) end
    end)
    for _, n in ipairs(SUB) do _G[n]:SetParent(CharacterFrame) end
    -- The skins suite builds its own dressing room later: this one is only for this suite.
    swap("DressUpFrame", CreateFrame("Frame", nil, UIParent))

    local function settle() W.tick(0.1, 12) end

    -- Closed at login; opens with the character sheet ------------------------------------------------------
    CharacterFrame:Hide()
    settle()
    t.ok(not A.frame:IsShown(), "closed while the sheet is")
    ToggleCharacter("PaperDollFrame")
    settle()
    t.ok(A.frame:IsShown() and A.shown, "C opens the armory")
    t.eq(A.mode, "doll", "on the character")
    t.eq(CharacterFrame:GetAlpha(), 0, "Blizzard's sheet stays underneath, invisible")
    t.eq(A.frame:GetFrameStrata(), "HIGH", "over the HUD")
    t.eq(W.actor.unit, "player", "the player's model")
    t.ok(W.actor.sheathed, "weapons sheathed at rest")
    t.ok(math.abs(S.cur.at - S.goal.at) < 0.05, "the camera settles on the whole character")
    t.ok(A.frame.scripts.OnUpdate ~= nil, "one driver for motion")

    -- Header ----------------------------------------------------------------------------------------------------
    t.ok(has(W.texts(".*"), "^Sylvaeth$"), "the name")
    t.ok(has(W.texts("Level"), "^Level 34 Night Elf Hunter"), "level, race and class")
    t.ok(has(W.texts("Wardens"), "<Wardens of Ashenvale>"), "the guild")
    t.eq(A.header.ilvl:GetText(), "33", "average item level")
    t.eq(A.header.crest.art:GetTexture(), "Interface\\ICONS\\INV_SideTab_Honor_Alliance_c60", "the faction crest")

    -- Cards -------------------------------------------------------------------------------------------------------
    local head, chest, neck = P.cards.Head, P.cards.Chest, P.cards.Neck
    t.eq(head.title:GetText(), "Ranger Cap", "a worn item's name")
    t.eq(neck.title:GetText(), "Neck", "an empty slot says what goes there")
    t.ok(chest.detail:GetText():find("+4 Agility", 1, true), "the enchant line")
    t.ok(P.cards.Ammo:IsShown() and P.cards.Ammo.detail:GetText() == "×200", "ammo for a class that uses it, with its count")
    t.eq(head.rest[1], "TOPLEFT", "head on the left")
    t.eq(P.cards.Hands.rest[1], "TOPRIGHT", "hands on the right")
    t.eq(P.cards.MainHand.rest[1], "BOTTOMLEFT", "weapons in the row at the bottom")
    t.ok(P.cards.MainHand.rest[4] < P.cards.Ranged.rest[4], "main hand, off hand, ranged left to right")

    -- Stats ---------------------------------------------------------------------------------------------------------
    t.ok(St.left[1]:IsShown() and St.offence.ranged:IsShown() and St.resist:IsShown(), "a hunter's margins: attributes, defence, ranged, resistances")
    t.ok(not St.offence.spell:IsShown(), "no spell panel for a hunter")
    t.eq(St.left[1].rows[2].value:GetText(), "62", "agility")
    t.eq(St.left[1].rows[2].value.textColor[2], E.C.uncommon[2], "a buffed stat is green")
    t.eq(St.offence.ranged.rows[1].value:GetText(), "61 – 89", "ranged damage")
    t.eq(St.offence.ranged.rows[5].value:GetText(), "7.3%", "ranged crit")
    t.eq(St.resist.marks[2].value:GetText(), "10", "fire resistance")
    swap("UnitStat", function() return W.secret(50), W.secret(55), W.secret(0), W.secret(0) end)
    St.refresh("doll")
    t.eq(St.left[1].rows[1].value:GetText(), "–", "a secret stat shows a dash, not an error")
    swap("UnitStat", function(_, i) return 50, 60 + i, 0, 0 end)

    -- Picking a piece -----------------------------------------------------------------------------------------------
    head.scripts.OnEnter(head)
    t.ok(head.wash:IsShown(), "hover lights the card")
    head.scripts.OnLeave(head)
    head.scripts.OnClick(head, "LeftButton")
    settle()
    t.eq(A.selected, "Head", "a click picks the piece")
    t.eq(S.goal.at, S.VIEWS.Head.at, "the camera goes to the head")
    t.ok(S.cur.span < 0.5, "and closes in")
    t.ok(P.focus:IsShown(), "the focus card")
    t.eq(P.focus.label:GetText(), "HEAD", "for the head")
    t.ok(not St.left[1]:IsShown(), "it takes the left margin")
    t.ok(St.resist:IsShown(), "the other margin keeps its stats")
    t.ok(P.cards.Feet:GetAlpha() < 1, "other cards step back")
    local yaw = W.actor.yaw
    W.tick(0.1, 20)
    t.ok(W.actor.yaw > yaw + 0.3, "the piece turns slowly")
    head.scripts.OnClick(head, "LeftButton")
    settle()
    t.eq(A.selected, nil, "clicking it again steps back")
    t.ok(not P.focus:IsShown(), "the focus card goes")
    t.ok(St.left[1]:IsShown(), "the stats come back")

    -- Weapons: drawn, and a gun is held -----------------------------------------------------------------------
    local ranged = P.cards.Ranged
    ranged.scripts.OnClick(ranged, "LeftButton")
    settle()
    t.eq(W.actor.anim, S.ANIM.rifle, "a gun: the rifle stance")
    t.ok(not W.actor.sheathed, "drawn")
    local tried
    for _, c in ipairs(W.actor.calls) do if c[1] == "TryOn" then tried = c end end
    t.ok(tried and tried[2] == worn[18] and tried[3] == "MAINHANDSLOT", "the gun goes in the hand")
    t.ok(P.focus.rest[1] == "TOPRIGHT", "a weapon's card takes the right margin")
    local main = P.cards.MainHand
    main.scripts.OnClick(main, "LeftButton")
    settle()
    t.eq(W.actor.anim, S.ANIM.ready1h, "a sword: the one-hand stance")
    local dressed = false
    for _, c in ipairs(W.actor.calls) do if c[1] == "Dress" then dressed = true end end
    t.ok(dressed, "the worn gear is put back")

    -- Empty space: a click steps back, a drag turns, the wheel zooms ------------------------------------------------
    local catcher = A.catcher
    catcher.scripts.OnMouseDown(catcher, "LeftButton")
    catcher.scripts.OnMouseUp(catcher, "LeftButton")
    settle()
    t.eq(A.selected, nil, "a click on the stage: the whole character")
    t.ok(W.actor.sheathed and W.actor.anim == 0, "weapons away, standing")
    local cursor = { 100 }
    swap("GetCursorPosition", function() return cursor[1], 300 end)
    catcher.scripts.OnMouseDown(catcher, "LeftButton")
    cursor[1] = 160
    W.tick(0.05, 1)
    catcher.scripts.OnMouseUp(catcher, "LeftButton")
    t.ok(S.dragged and math.abs(S.offset) > 0.3, "a drag turns the character")
    local zoom = S.goal.zoom
    catcher.scripts.OnMouseWheel(catcher, 1)
    t.ok(S.goal.zoom < zoom, "the wheel zooms in")

    -- The player's own clicks ---------------------------------------------------------------------------------------
    head.scripts.OnEnter(head)
    head.scripts.OnLeave(head)
    W.shift = true
    head.scripts.OnClick(head, "LeftButton")
    W.shift = false
    t.eq(handled[1], worn[1], "shift-click links it (Blizzard's modified click)")
    W.cursorItem = true
    neck.scripts.OnClick(neck, "LeftButton")
    W.cursorItem = false
    t.eq(picked[1], 2, "an item on the cursor goes in the clicked slot")
    neck.scripts.OnReceiveDrag(neck)
    t.eq(picked[2], 2, "dropping an item on a card equips it there")
    head.scripts.OnDragStart(head)
    t.eq(picked[3], 1, "dragging a card picks the item up")
    neck.scripts.OnDragStart(neck)
    t.eq(#picked, 3, "an empty slot has nothing to pick up")
    local opened
    local G = ns.gear
    local open = G.openFromAnywhere
    G.openFromAnywhere = function(tab, slot) opened = { tab, slot } end
    P.cards.Finger1.scripts.OnClick(P.cards.Finger1, "RightButton")
    G.openFromAnywhere = open
    t.ok(opened and opened[1] == "bis" and opened[2] == "Finger0", "right-click opens the gear window on that slot")

    -- Lifted windows ---------------------------------------------------------------------------------------------------
    t.eq(ContainerFrame2:GetFrameStrata(), "DIALOG", "bags go over the armory, for dragging")

    -- The stage floats: three fifths of the screen's height, on its own mover ---------------------------------------------
    t.ok(math.abs(A.frame:GetHeight() - UIParent:GetHeight() * 0.6) < 1, "a floating stage, not the whole screen")
    t.ok(A.frame:GetWidth() < UIParent:GetWidth(), "narrower than the screen")
    t.ok(E.movers.Armory ~= nil, "on its own mover")

    -- Tabs: the armory's own pages, the character aside ----------------------------------------------------------------------
    local function tab(key) for _, tb in ipairs(A.TABS) do if tb.key == key then return tb end end end
    t.ok(tab("rep").button:IsShown() and tab("skills").button:IsShown() and tab("honor").button:IsShown(), "reputation, skills and honor tabs")
    t.eq(tab("gear"), nil, "no gear tab (it opened another window)")
    local pet = tab("pet").button
    t.eq(pet.line:GetPoint(1), "BOTTOM", "the underline is centred under the label")
    t.eq(pet.line:GetWidth(), pet:GetWidth(), "as wide as the tab, which is as wide as its label")
    t.ok(not tab("pet").button:IsShown(), "no pet tab without a pet")
    local Pg = A.pages
    local asked = #tabs
    tab("rep").button.scripts.OnClick(tab("rep").button)
    settle()
    t.eq(#tabs, asked, "the tab never switches Blizzard's sheet (that would leave its state tainted)")
    t.ok(PaperDollFrame:IsShown(), "Blizzard's sheet stays on its own page")
    t.eq(A.mode, "rep", "the armory's reputation page")
    t.eq(CharacterFrame:GetAlpha(), 0, "Blizzard's sheet stays invisible")
    t.ok(Pg.rep.frame:IsShown(), "the page")
    t.ok(not head:IsShown() and not St.left[1]:IsShown(), "gear and stats make way")
    t.eq(S.goal.side, S.VIEWS.aside.side, "the character steps aside")
    t.ok(has(W.texts("Darnassus"), "^Darnassus$") and has(W.texts("Revered"), "^Revered$"), "a faction and its standing")
    t.ok(has(W.texts("ALLIANCE"), "^ALLIANCE$"), "a group header")
    t.ok(has(W.texts("/"), "^4,200 / 21,000$"), "progress in the standing")
    local row = Pg.rep.rows[1]
    t.eq(row.faction.name, "Darnassus", "the first faction")
    t.ok(row.ticks[7].fill:IsShown() and row.ticks[6].fill:IsShown() and not row.ticks[8].fill:IsShown(), "the tier track fills to revered")
    row.scripts.OnClick(row)
    t.eq(W.watched, 2, "a click watches it")
    Pg.rep.heads[1].scripts.OnClick(Pg.rep.heads[1])
    t.eq(W.collapsed, 1, "a group title folds it")

    tab("skills").button.scripts.OnClick(tab("skills").button)
    settle()
    t.eq(A.mode, "skills", "the skills page")
    t.ok(not Pg.rep.frame:IsShown() and Pg.skills_.frame:IsShown(), "one page at a time")
    t.ok(has(W.texts("PROFESSIONS"), "^PROFESSIONS$") and has(W.texts("Skinning"), "^Skinning$"), "professions as tiles")
    t.ok(has(W.texts("142"), "^142 / 150$"), "rank and cap")
    t.ok(has(W.texts("Journeyman"), "^Journeyman"), "the rank's title")
    t.ok(has(W.texts("Dragonscale"), "Dragonscale Leatherworking"), "a specialisation under its profession")
    t.eq(#W.texts("^Skinning$"), 1, "a skill's child line isn't listed again")
    t.eq(Pg.skills_.tiles[1].icon:GetTexture(), "Interface\\Icons\\INV_Misc_Pelt_Wolf_01", "the profession's icon")
    t.ok(not has(W.texts("Hidden Class"), "Hidden Class"), "class skills stay hidden, as Forever's page does")
    t.ok(has(W.texts("ARMOUR"), "^ARMOUR$") and has(W.texts("^Mail$"), "^Mail$"), "armour as one line")

    tab("honor").button.scripts.OnClick(tab("honor").button)
    settle()
    t.eq(A.mode, "honor", "the honor page")
    t.ok(has(W.texts("Rank 3"), "^Rank 3 of 14$"), "the season rank")
    t.ok(has(W.texts("to the next rank"), "^1,200 / 3,000 to the next rank$"), "progress to the next rank")
    t.ok(has(W.texts("days left"), "Season 2  ·  5 days left"), "the season")
    t.eq(Pg.honor_.cards.kills.rows[3].value:GetText(), "1,523", "lifetime kills")

    -- A page only Blizzard's sheet has: shown under the header.
    _G.TokenFrame = CreateFrame("Frame", "TokenFrame", CharacterFrame)
    for _, n in ipairs(SUB) do _G[n]:Hide() end
    TokenFrame:Show()
    A.sync()
    settle()
    t.eq(A.mode, "page", "Blizzard's own page")
    t.eq(CharacterFrame:GetAlpha(), 1, "the sheet shows")
    t.eq(CharacterFrame:GetFrameStrata(), "DIALOG", "over the armory")
    TokenFrame:Hide()
    _G.TokenFrame = nil
    PaperDollFrame:Show()
    tab("doll").button.scripts.OnClick(tab("doll").button)
    settle()
    t.eq(A.mode, "doll", "back to the character")
    t.eq(CharacterFrame:GetAlpha(), 0, "the sheet hides again")
    t.eq(CharacterFrame:GetFrameStrata(), "MEDIUM", "at its own strata")
    t.ok(head:IsShown(), "the gear is back")
    t.eq(S.goal.side, 0, "the character back in the middle")

    -- Best in slot: gold ------------------------------------------------------------------------------------------------------------
    local G = ns.gear
    local overview = G.overview
    G.overview = function() return { Head = { link = worn[1], best = { worn = true } }, Chest = { link = worn[5], best = { worn = false }, pctOfBest = 0.6 } } end
    P.computeBest()
    P.refresh()
    G.overview = overview
    t.ok(P.best.Head and not P.best.Chest, "the head is the best you can wear, the chest isn't")
    t.eq(head.border.edges[1].color[1], E.C.gold[1], "its icon has a gold edge")
    t.ok(head.halo:IsShown(), "and a gold glow")
    t.ok(not chest.halo:IsShown(), "the chest doesn't")

    -- The pet: beside you, and the pet tab crosses the camera to it -------------------------------------------------------------
    W.petUI = true
    W.fire("UNIT_PET", "player")
    settle()
    t.ok(W.petActor and W.petActor.shown and W.petActor.unit == "pet", "your pet stands beside you")
    t.eq(W.actor.unit, "player", "you stay")
    A.refreshTabs()
    t.ok(tab("pet").button:IsShown(), "a pet tab with a pet")
    tab("pet").button.scripts.OnClick(tab("pet").button)
    settle()
    local px, py = S.petPosition()
    t.ok(py < 0 and px < -1, "it stands behind you, on the left (pages and stats take the right)")
    tab("rep").button.scripts.OnClick(tab("rep").button)
    settle()
    t.ok(W.petActor.shown, "beside a page it stays, with you in the left pane")
    tab("pet").button.scripts.OnClick(tab("pet").button)
    settle()
    t.eq(A.mode, "pet", "the pet")
    t.eq(S.subject, "pet", "the camera looks at it")
    t.ok(S.cur.cy < -0.5, "over to where it stands")
    t.ok(St.pet:IsShown() and not head:IsShown(), "its card floats in, the gear steps out")
    t.ok(has(W.texts("Shadowclaw"), "Shadowclaw"), "its name")
    tab("doll").button.scripts.OnClick(tab("doll").button)
    settle()
    t.eq(S.subject, "player", "back to you")
    t.ok(math.abs(S.cur.cy) < 0.2, "the camera crosses back")
    W.petUI = nil
    W.fire("UNIT_PET", "player")
    settle()
    t.ok(not W.petActor.shown, "no pet, nobody beside you")

    -- Closing ------------------------------------------------------------------------------------------------------------------
    ToggleCharacter("PaperDollFrame")
    settle()
    t.ok(not A.frame:IsShown() and not A.shown, "C again closes it")
    t.eq(CharacterFrame:GetAlpha(), 1, "the sheet's alpha is put back")
    t.eq(ContainerFrame2:GetFrameStrata(), "MEDIUM", "bags back to their own strata")
    ToggleCharacter("PaperDollFrame")
    settle()
    ShowUIPanel(SpellBookFrame)
    settle()
    t.ok(A.frame:IsShown() and SpellBookFrame:GetFrameStrata() == "DIALOG", "another panel goes over it (closing the sheet from here would run tainted)")
    ShowUIPanel(DressUpFrame)
    settle()
    t.ok(A.frame:IsShown() and DressUpFrame:GetFrameStrata() == "DIALOG", "the dressing room too")
    W.combat(true)
    settle()
    t.ok(A.frame:IsShown(), "a fight leaves it open: only the player's own Esc or C closes the sheet")
    W.combat(false)
    ToggleCharacter("PaperDollFrame")
    settle()
    t.eq(SpellBookFrame:GetFrameStrata(), "MEDIUM", "panels back to their own strata on close")
    ToggleCharacter("PaperDollFrame")
    settle()
    -- The x is a secure click on Blizzard's own close button, over the header's.
    local close = A.secureClose
    t.ok(close and close:GetAttribute("type") == "click" and close:GetAttribute("clickbutton") == CharacterFrameCloseButton, "a secure click on Blizzard's close")
    t.eq(close:GetParent(), CharacterFrame, "it hides with the sheet")
    t.eq(A.header.close:GetAlpha(), 0, "the plain x stands aside")
    local relTo = select(2, close:GetPoint(1))
    t.eq(relTo, UIParent, "placed against the screen, not anchored to the armory")
    A.header.close.scripts.OnClick(A.header.close, "LeftButton")
    settle()
    t.ok(not A.shown and not CharacterFrame:IsShown(), "the close button closes the sheet too")

    -- Later suites show the character sheet for their own reasons: the armory stands down.
    E.modules.armory.running = false
    for name, v in pairs(saved) do _G[name] = v or nil end
    CharacterFrame:Show()
    t.eq(CharacterFrame:GetAlpha(), 1, "a stopped armory leaves the sheet alone")
    CharacterFrame:SetShown(sheetWasShown)
  end,
}
