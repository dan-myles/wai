-- The gear window and its catalogue: parsing items.lua rows, ranking a slot for the plan (class,
-- faction, level and look-ahead, sources, search, hidden), the overview (best now, better later,
-- rings' runner-up), weapon setups, the dungeon/quest/profession indexes, owned items, the wishlist
-- (and its "got it"), the tabs, the level stepper, row clicks, tooltip extras, the tracker and the
-- ways in (/wai gear, the key, the General page). The stub's player is a level 34 hunter.

-- A tiny catalogue in items.lua's format: name|inv|req|ilvl|quality|class|subclass|side|stats|sources|classes|random.
local ITEMS = {
  [1001] = "Ranger Cap|1|30|35|3|4|2|3|agi=10,sta=5|d~Boss A~1~100",
  [1002] = "Scout Hood|1|28|30|2|4|2|3|agi=6|q~Hood Quest~500~200",
  [1003] = "Horde Helm|1|30|35|3|4|2|2|agi=20|q~Horde Quest~501~200",
  [1004] = "Future Helm|1|36|40|3|4|2|3|agi=30|v~Helm Seller~9~200",
  [1005] = "Far Helm|1|50|55|4|4|2|3|agi=50|w",
  [1006] = "Plate Helm|1|30|35|3|4|4|3|agi=40|w",
  [1007] = "Warrior Helm|1|30|35|3|4|2|3|agi=45|q~Warrior Quest~503~200|1|0",
  [1010] = "Ring A|11|30|35|3|4|0|3|agi=8|w",
  [1011] = "Ring B|11|30|35|2|4|0|3|agi=6|w",
  [1020] = "Big Axe|17|30|35|3|2|1|3|agi=4,dps=20|c~~~164",
  [1021] = "Short Sword|13|30|35|3|2|7|3|dps=12|d~Boss B~2~100",
  [1022] = "Parry Dagger|22|30|35|3|2|15|3|dps=10|d~Boss B~2~100",
  [1030] = "Deep Jerkin|5|33|38|3|4|2|3|agi=12|q~Chest Quest~502~100",
}
local ZONES = { [100] = "Test Deeps|Dungeon|30|38|Test Vale", [200] = "Test Vale|Zone|28|35|" }
local QUESTS = { [500] = "29|Hood Giver|200|40.5|50", [501] = "30||||", [502] = "33||||", [503] = "30||||" }
local DUNGEONS = { { zone = 100, bosses = { "Boss A|31|1001:25.5", "Boss B|33|1021:10,1022:50" } } }

return {
  stubs = function(W)
    _G.PaperDollFrame = _G.PaperDollFrame or CreateFrame("Frame", "PaperDollFrame", _G.CharacterFrame or UIParent)
  end,

  run = function(t)
    local E, W, ns = t.E, t.W, t.ns
    local G = ns.gear
    local M = E.modules.gear
    local win = G.win
    t.ok(M.running and win.frame, "the gear window is built")

    local saved = { ITEMS = G.ITEMS, ZONES = G.ZONES, QUESTS = G.QUESTS, DUNGEONS = G.DUNGEONS, link = _G.GetInventoryItemLink, container = _G.C_Container, faction = _G.UnitFactionGroup }
    _G.UnitFactionGroup = function() return W.faction or "Alliance", W.faction or "Alliance" end
    G.ITEMS, G.ZONES, G.QUESTS, G.DUNGEONS = ITEMS, ZONES, QUESTS, DUNGEONS
    G.resetCatalog()
    local worn = { [1] = "item:1002" }
    _G.GetInventoryItemLink = function(_, slot) return worn[slot] end
    local bag = {}
    _G.C_Container = {
      GetContainerNumSlots = function(i) return i == 0 and #bag or 0 end,
      GetContainerItemLink = function(i, s) return i == 0 and bag[s] or nil end,
    }
    WaiCharDB = WaiCharDB or {}
    WaiCharDB.gear = nil
    E.set("gear.ahead", 2)

    -- Parsing -------------------------------------------------------------------------------------------------
    local cap = G.item(1001)
    t.eq(cap.name, "Ranger Cap", "name")
    t.eq(cap.loc, "INVTYPE_HEAD", "slot from Wowhead's inventory type")
    t.eq(cap.stats.agi, 10, "stats")
    t.eq(cap.kind, "dungeon", "a drop in a dungeon zone")
    t.eq(G.item(1002).kind, "quest", "a quest reward")
    t.eq(G.item(1005).kind, "world", "a world drop")
    t.eq(G.item(1020).kind, "crafted", "crafted")
    t.eq(G.sourceText(G.item(1002).sources[1]), "Quest · Hood Quest (29) · Test Vale", "quest source text")
    t.eq(G.sourceText(cap.sources[1]), "Drops from Boss A · Test Deeps", "drop source text")
    t.eq(G.sourceText(G.item(1020).sources[1]), "Crafted · Blacksmithing", "crafted source text")
    t.eq(G.item(9999), nil, "unknown items are nil")
    t.eq(G.item(1007).classes, 1, "a class mask")
    local giver = G.questInfo(500)
    t.ok(giver.level == 29 and giver.giver == "Hood Giver" and giver.zone == 200 and giver.x == 40.5, "where a quest starts")
    t.eq(win.linkQuality("|cnIQ4:|Hitem:9999::::|h[Epic Thing]|h|r"), 4, "Forever's quality tags in links")
    t.eq(win.linkQuality("|cff0070dd|Hitem:9998::::|h[Blue Thing]|h|r"), 3, "hex-coloured links")

    -- Ranking a slot -------------------------------------------------------------------------------------------
    local function ids(list)
      local out = {}
      for _, r in ipairs(list) do out[#out + 1] = r.rec.id end
      return table.concat(out, ",")
    end
    local ctx = G.context()
    t.eq(ctx.level, 34, "plans for your level")
    t.eq(ids(G.ranked(ctx, "Head")), "1004,1001,1002", "best first; no Horde gear, no plate, no warrior-only gear, nothing past the look-ahead")
    local head = G.ranked(ctx, "Head")
    t.ok(head[1].later and head[1].need == 36, "look-ahead gear is marked later")
    t.ok(head[3].worn and head[3].gain == 0, "the worn piece gains nothing")
    t.ok(head[2].gain > 0 and head[2].pct > 0, "a gain over what's worn")
    E.set("gear.ahead", 0)
    t.eq(ids(G.ranked(G.context(), "Head")), "1001,1002", "no look-ahead")
    E.set("gear.ahead", 2)
    t.eq(ids(G.ranked(G.context({ level = 50 }), "Head")), "1005,1004,1001,1002", "planning for level 50 (still no plate for a hunter)")
    W.faction = "Horde"
    t.ok(ids(G.ranked(G.context(), "Head")):find("1003"), "the Horde helm for a Horde player")
    W.faction = nil
    E.set("gear.sources.dungeon", false)
    t.eq(ids(G.ranked(G.context(), "Head")), "1004,1002", "a source switched off")
    E.set("gear.sources.dungeon", true)
    t.eq(ids(G.ranked(G.context(), "Head", { search = "ranger" })), "1001", "search by name")
    t.eq(ids(G.ranked(G.context(), "Head", { upgrades = true })), "1004,1001", "upgrades only")
    G.hide(1001, true)
    t.eq(ids(G.ranked(G.context(), "Head")), "1004,1002", "hidden items drop out")
    t.ok(ids(G.ranked(G.context(), "Head", { hidden = true })):find("1001"), "unless shown")
    t.eq(G.hiddenCount(), 1, "one hidden")
    G.hide(1001, false)

    -- Worn gear is scored from the catalogue's stats, like the candidates, even when the client reports
    -- less (Forever's GetItemStats leaves out base armour).
    local savedItem = _G.C_Item
    _G.C_Item = setmetatable({ GetItemStats = function() return { ITEM_MOD_STAMINA_SHORT = 1 } end }, { __index = savedItem })
    G.forget()
    local wctx = G.context()
    t.eq(G.wornScoreIn(wctx, "Head"), G.scoreStats(G.item(1002).stats, "Head", wctx.spec, wctx.class, wctx.level), "worn scored like the candidates")
    _G.C_Item = savedItem
    G.forget()
    local wts = G.weights(wctx.spec, wctx.class, wctx.level)
    t.ok(math.abs(G.scoreStats({ atkpwr = 10 }, "Waist", wctx.spec, wctx.class, wctx.level) - 10 * (wts.atkpwr + wts.rgdatkpwr)) < 1e-6,
      "attack power counts for ranged too")
    t.eq(win.gainText({ score = 40, gain = 30, pct = 300 }), "×4.0", "a huge percent reads as times")
    t.eq(win.gainText({ score = 12, gain = 3, pct = 33.3 }), "+33%", "a normal one as a percent")
    t.eq(win.gainText({ score = 5, gain = 5 }), "+5.0", "an empty slot as points")

    -- The overview -------------------------------------------------------------------------------------------------
    local over = G.overview(G.context())
    t.eq(over.Head.best.rec.id, 1001, "best wearable now")
    t.eq(over.Head.next.rec.id, 1004, "a better one a level or two on")
    t.ok(over.Head.pctOfBest > 0 and over.Head.pctOfBest < 1, "how close the worn piece is")
    t.eq(over.Finger0.best.rec.id, 1010, "best ring")
    t.eq(over.Finger1.best.rec.id, 1011, "the second ring is the runner-up")

    -- Weapon setups -------------------------------------------------------------------------------------------------
    t.eq(G.setup(), "2h", "a hunter's default: a two-hander")
    t.eq(ids(G.ranked(G.context(), "MainHand")), "1020", "two-handers for the main hand")
    t.eq(#G.ranked(G.context(), "SecondaryHand"), 0, "nothing for the off hand behind a two-hander")
    E.set("gear.weapons.HUNTER", "dual")
    t.eq(ids(G.ranked(G.context(), "MainHand")), "1021", "one-handers when dual wielding")
    t.eq(ids(G.ranked(G.context(), "SecondaryHand")), "1021,1022", "one-handers and off-hand weapons for the off hand")
    t.ok(not E.set("gear.weapons.HUNTER", "shield"), "hunters can't pick a shield")
    E.set("gear.weapons.HUNTER", "auto")

    -- Indexes -------------------------------------------------------------------------------------------------------
    local d = G.dungeons()[1]
    t.eq(d.zone.name, "Test Deeps", "a dungeon")
    t.eq(#d.bosses, 2, "its bosses")
    t.ok(d.bosses[1].name == "Boss A" and d.bosses[1].level == 31 and d.bosses[1].pct[1001] == 25.5, "from the curated table, with levels and drop chances")
    t.eq(d.quests[1].name, "Chest Quest", "the quest filed under it")
    local vale
    for _, z in ipairs(G.questZones()) do if z.zone.name == "Test Vale" then vale = z end end
    t.ok(vale and #vale.quests == 3, "quests by zone (the warrior quest too: the zone lists every quest)")
    t.eq(vale.quests[1].level, 29, "lowest level first")
    t.eq(G.crafts()[1].name, "Blacksmithing", "crafted by profession")

    -- Owned and the wishlist ----------------------------------------------------------------------------------------------
    t.eq(G.owned(1002), "worn", "worn")
    bag[1] = "item:1010"
    G.scanBags()
    t.eq(G.owned(1010), "bags", "in the bags")
    t.eq(G.owned(1001), nil, "not owned")
    t.ok(G.wish(1001), "starred")
    t.ok(G.wished(1001), "on the wishlist")
    t.eq(#G.wishlist(), 1, "one wish")
    W.printed = {}
    bag[2] = "item:1001"
    W.fire("BAG_UPDATE_DELAYED")
    t.ok(not G.wished(1001), "it leaves the list once you have it")
    t.ok(table.concat(W.printed, "\n"):find("off your wishlist", 1, true), "and says so")
    bag = {}
    G.scanBags()

    -- The window ---------------------------------------------------------------------------------------------------------
    t.ok(UISpecialFrames and table.concat(UISpecialFrames, ","):find("WaiGear", 1, true), "Esc closes it")
    E.tools.gear()
    t.ok(_G.WaiGear:IsShown(), "the gear tool (/wai gear, the General page) opens it")
    E.tools.gear()
    t.ok(not _G.WaiGear:IsShown(), "and closes it")
    WaiGearToggle()
    t.ok(_G.WaiGear:IsShown(), "the key toggles it")
    G.open("bis", "Head")
    W.tick(0.2, 2)
    t.ok(#W.texts("^Ranger Cap$") > 0, "the head's candidates are listed")
    t.ok(#W.texts("^Head$") > 0, "the slot's title")
    t.ok(#W.texts("^DUNGEON DROPS$") > 0 and #W.texts("^QUESTS$") > 0, "grouped by source")
    t.ok(#W.texts("^Scout Hood$") > 0, "the left column shows what you wear")
    t.ok(#W.texts("of the best you can get at 34") > 0, "your progress")
    t.ok(#W.texts("^%+%d+%%$") > 0, "gains")
    t.ok(#W.texts("^Lv 36$") > 0, "the level a later piece needs")

    -- Rows: star, hide, modifiers.
    local function rowFor(id)
      for _, f in ipairs(W.frames) do
        if f.entry and f.entry.r and f.entry.r.rec.id == id and f:IsVisible() then return f end
      end
    end
    local row = rowFor(1001)
    t.ok(row, "a row for the cap")
    row.star.scripts.OnClick(row.star, "LeftButton")
    t.ok(G.wished(1001), "the star adds it to the wishlist")
    row = rowFor(1001)
    row.scripts.OnClick(row, "RightButton")
    t.ok(G.hidden(1001), "right-click hides it")
    t.eq(rowFor(1001), nil, "and it drops out")
    G.hide(1001, false)
    win.refresh()
    local linked
    local oldHandle = _G.HandleModifiedItemClick
    _G.HandleModifiedItemClick = function(link) linked = link return true end
    row = rowFor(1001)
    row.scripts.OnClick(row, "LeftButton")
    t.ok(linked and linked:find("item:1001", 1, true), "a click goes through the game's modified-click handler")
    _G.HandleModifiedItemClick = oldHandle

    -- Search, one list, the level stepper.
    win.search.edit:SetText("future")
    t.ok(#W.texts("^Future Helm$") > 0 and #W.texts("^Ranger Cap$") == 0, "search filters the list")
    win.search.edit:SetText("")
    E.set("gear.oneList", true)
    W.tick(0.2, 1)
    t.eq(#W.texts("^DUNGEON DROPS$"), 0, "one list: no source groups")
    E.set("gear.oneList", false)
    W.tick(0.2, 1)
    win.level = 50
    win.refresh()
    t.ok(#W.texts("^Level 50$") > 0, "planning ahead")
    t.ok(#W.texts("^Far Helm$") > 0, "gear for that level")
    win.level = nil
    win.refresh()

    -- The other tabs.
    win.setTab("dungeons")
    t.ok(#W.texts("^Test Deeps$") > 0, "dungeons listed")
    t.ok(#W.texts("^BOSS A  ·  31$") > 0, "loot by boss, with its level")
    t.ok(#W.texts("26%% drop") > 0, "drop chances")
    t.ok(#W.texts("Test Deeps") > 0 and #W.texts("·  Test Vale") > 0, "where the dungeon is")
    local opened
    local savedMap = ns.worldmap
    ns.worldmap = { openZone = function(zone) opened = zone return true end }
    for _, f in ipairs(W.frames) do
      if f.label and f.label.text == "Show on map" and f:IsVisible() then f.scripts.OnClick(f, "LeftButton") end
    end
    t.eq(opened, "Test Vale", "Show on map opens the zone the dungeon is in")
    win.setTab("quests")
    t.ok(#W.texts("^Quests for you now$") > 0, "quest suggestions")
    t.ok(#W.texts("Chest Quest") > 0, "a quest whose reward beats your gear")
    opened = nil
    for _, f in ipairs(W.frames) do
      if f.entry and f.entry.header and f.entry.header:find("Chest Quest", 1, true) and f:IsVisible() then f.scripts.OnClick(f, "LeftButton") end
    end
    t.eq(opened, "Test Vale", "a quest with no known giver shows its zone on the map")
    local way
    local savedWay = ns.way
    ns.way = { setByZone = function(zone, x, y, label) way = { zone, x, y, label } return true end }
    win.questZone = 200
    win.refresh()
    for _, f in ipairs(W.frames) do
      if f.entry and f.entry.header and f.entry.header:find("Hood Quest", 1, true) and f:IsVisible() then f.scripts.OnClick(f, "LeftButton") end
    end
    t.ok(way and way[1] == "Test Vale" and way[2] == 40.5 and way[3] == 50 and way[4] == "Hood Giver", "a quest header sets a waypoint on its giver")
    ns.way, ns.worldmap = savedWay, savedMap
    win.questZone = nil
    win.setTab("crafting")
    t.ok(#W.texts("^Blacksmithing$") > 0, "professions")
    t.ok(#W.texts("^Big Axe$") > 0, "what it makes")
    win.setTab("wishlist")
    t.ok(#W.texts("^Ranger Cap$") > 0, "the wishlist")
    t.ok(#W.texts("1 starred") > 0, "its count")
    win.setTab("bis")

    -- Tooltip extras ---------------------------------------------------------------------------------------------------
    GameTooltip:SetItemByID(1002)
    local text = {}
    for i = 1, GameTooltip:NumLines() do text[#text + 1] = _G["GameTooltipTextLeft" .. i]:GetText() end
    text = table.concat(text, "\n")
    t.ok(text:find("Quest · Hood Quest (29) · Test Vale", 1, true), "where it comes from: " .. text)
    GameTooltip:SetItemByID(1001)
    text = {}
    for i = 1, GameTooltip:NumLines() do text[#text + 1] = _G["GameTooltipTextLeft" .. i]:GetText() end
    t.ok(table.concat(text, "\n"):find("On your wishlist", 1, true), "starred items say so")
    E.set("gear.tooltipSource", false)
    E.set("gear.tooltipWish", false)
    GameTooltip:SetItemByID(1001)
    text = {}
    for i = 1, GameTooltip:NumLines() do text[#text + 1] = _G["GameTooltipTextLeft" .. i]:GetText() end
    t.ok(not table.concat(text, "\n"):find("Drops from", 1, true), "source lines off")
    E.set("gear.tooltipSource", true)
    E.set("gear.tooltipWish", true)

    -- The tracker ------------------------------------------------------------------------------------------------------
    E.set("gear.tracker", true)
    W.tick(0.2, 1)
    t.ok(_G.WaiGearWishlist:IsShown(), "the wishlist on screen")
    t.ok(#W.texts("^WISHLIST") > 0, "its title")
    E.set("gear.tracker", false)
    W.tick(0.2, 1)
    t.ok(not _G.WaiGearWishlist:IsShown(), "and off")

    -- The character sheet's button --------------------------------------------------------------------------------------
    if _G.CharacterFrame then
      CharacterFrame:Hide()
      CharacterFrame:Show()
      local helm
      for _, f in ipairs(W.frames) do
        if f.icon and f.icon.texture == "Interface\\Icons\\INV_Helmet_25" and f:IsVisible() then helm = f end
      end
      t.ok(helm, "a helm button on the character sheet")
      helm.scripts.OnClick(helm, "LeftButton")
      t.ok(_G.WaiGear:IsShown(), "it opens the gear window")
      CharacterFrame:Hide()
    end

    -- The agent's query names the best the player can get, and a slot's top picks.
    local all = G.describe({})
    t.ok(all:find("best at their level: [Ranger Cap] (item 1001), Drops from Boss A · Test Deeps, +", 1, true), "best per slot: " .. all)
    t.ok(all:find("better soon: [Future Helm] (item 1004)", 1, true), "and what's coming")
    local one = G.describe({ name = "head" })
    t.ok(one:find("1. [Future Helm] (item 1004)", 1, true) and one:find("2. [Ranger Cap]", 1, true), "a slot's top picks: " .. one)
    t.ok(not all:find("|", 1, true), "no escape codes for the agent")

    _G.WaiGear:Hide()
    -- Hand the world back.
    G.wish(1001, false)
    WaiCharDB.gear = nil
    G.ITEMS, G.ZONES, G.QUESTS, G.DUNGEONS = saved.ITEMS, saved.ZONES, saved.QUESTS, saved.DUNGEONS
    _G.GetInventoryItemLink, _G.C_Container, _G.UnitFactionGroup = saved.link, saved.container, saved.faction
    G.resetCatalog()
  end,
}
