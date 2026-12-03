-- Loot feed and prompt, loot rolls, AFK screen, error filter, raid tools and Blizzard frame movers.
local function find(parent, test)
  for _, c in ipairs(parent.children) do
    if test(c) then return c end
  end
end

local function click(b, button) b.scripts.OnClick(b, button or "LeftButton") end

return {
  stubs = function(W)
    local function frame(name)
      if not _G[name] then _G[name] = W.new("Frame", UIParent, name) end
      return _G[name]
    end
    for _, n in ipairs({ "DurabilityFrame", "VehicleSeatIndicator", "UIWidgetTopCenterContainerFrame", "UIWidgetBelowMinimapContainerFrame",
      "TicketStatusFrame", "ObjectiveTrackerFrame", "BNToastFrame", "MirrorTimer1", "MirrorTimer2", "MirrorTimer3", "MirrorTimerContainer",
      "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3", "GroupLootFrame4", "GroupLootContainer", "AlertFrame" }) do
      frame(n)
    end
    -- The talking head listens for NPC dialogue.
    frame("TalkingHeadFrame"):RegisterEvent("TALKINGHEAD_REQUESTED")
    -- Equipped durability by slot: { current, max }.
    W.durability = { [1] = { 60, 60 }, [5] = { 100, 100 }, [7] = { 75, 75 } }
    _G.GetInventoryItemDurability = function(slot)
      local d = W.durability[slot]
      if d then return d[1], d[2] end
    end
    -- The error frame shows what reaches its own handler.
    W.errorsShown = {}
    local errors = frame("UIErrorsFrame")
    errors.w, errors.h = 512, 60
    errors:SetScript("OnEvent", function(_, _, _, msg) table.insert(W.errorsShown, msg) end)
    errors:RegisterEvent("UI_ERROR_MESSAGE")
    _G.ERR_OUT_OF_RANGE = _G.ERR_OUT_OF_RANGE or "Out of range."

    -- Loot
    W.loot, W.looted, W.lootClosed = {}, {}, 0
    _G.GetNumLootItems = function() return #W.loot end
    _G.GetLootSlotInfo = function(slot)
      local l = W.loot[slot]
      if l then return l.texture, l.name, l.count or 1, nil, l.quality or 1, l.locked or false, false end
    end
    _G.GetLootSlotLink = function(slot) return W.loot[slot] and "|Hitem:1|h[" .. W.loot[slot].name .. "]|h" end
    _G.LootSlotHasItem = function(slot) return W.loot[slot] ~= nil end
    _G.LootSlot = function(slot) table.insert(W.looted, slot) end
    _G.CloseLoot = function() W.lootClosed = W.lootClosed + 1 end
    -- The client's loot strings (enUS) and item data for the feed.
    _G.LOOT_ITEM_SELF = "You receive loot: %s."
    _G.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
    _G.LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
    _G.LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
    _G.LOOT_ITEM = "%s receives loot: %s."
    _G.YOU_LOOT_MONEY = "You loot %s"
    _G.LOOT_MONEY_SPLIT = "Your share of the loot is %s."
    _G.GOLD_AMOUNT, _G.SILVER_AMOUNT, _G.COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
    _G.CURRENCY_GAINED = "You receive currency: %s."
    _G.CURRENCY_GAINED_MULTIPLE = "You receive currency: %s x%d."
    -- Forever's roll strings (the retail engine's): a loot history link, then the message.
    local H = "|HlootHistory:%d|h[Loot]|h: "
    _G.LOOT_ROLL_ROLLED_NEED = H .. "Need Roll - %d for %s by %s"
    _G.LOOT_ROLL_ROLLED_GREED = H .. "Greed Roll - %d for %s by %s"
    _G.LOOT_ROLL_WON = H .. "%s won: %s"
    _G.LOOT_ROLL_YOU_WON = H .. "You won: %s"
    _G.LOOT_ROLL_ALL_PASSED = H .. "Everyone passed on: %s"
    _G.LOOT_ROLL_NEED_SELF = H .. "You have selected Need for: %s"
    _G.LOOT_ROLL_GREED_SELF = H .. "You have selected Greed for: %s"
    _G.LOOT_ROLL_PASSED_SELF = H .. "You passed on: %s"
    _G.LOOT_ROLL_PASSED_SELF_AUTO = H .. "%s automatically passed on: %s because he cannot loot that item."
    _G.LOOT_ROLL_INELIGIBLE_REASON2 = "You can't use this item."
    W.items = {}
    local function byLink(link) return W.items[(link or ""):match("%[(.-)%]")] end
    _G.C_Item = _G.C_Item or {}
    C_Item.GetItemInfo = function(link)
      local i = byLink(link)
      if i then return i.name, link, i.quality or 1 end
    end
    C_Item.GetItemInfoInstant = function(link)
      local i = byLink(link)
      if i then return 1, "", "", "", i.icon or 134400, i.class or 15 end
    end
    W.link = function(name) return "|cffffffff|Hitem:" .. (W.items[name] and W.items[name].id or 1) .. "::::::::|h[" .. name .. "]|h|r" end

    -- Rolls
    W.rolls, W.rolled, W.rollLeft = {}, {}, 60000
    _G.GetLootRollItemInfo = function(id)
      local r = W.rolls[id]
      if r then return r.texture, r.name, 1, r.quality or 3, r.bop or false, r.need ~= false, r.greed ~= false, r.de or false, r.need == false and 2 or 0, 0, 0 end
    end
    _G.GetLootRollTimeLeft = function() return W.rollLeft end
    _G.GetLootRollItemLink = function(id)
      if W.rollLinks then return W.rollLinks[id] end
      return W.rolls[id] and W.link(W.rolls[id].name)
    end
    _G.RollOnLoot = function(id, kind) table.insert(W.rolled, { id, kind }) end

    -- AFK, guild, group tools
    local afk = UnitIsAFK
    _G.UnitIsAFK = function(u) if u == "player" and W.afk ~= nil then return W.afk end return afk(u) end
    _G.GetGuildInfo = _G.GetGuildInfo or function() return "Wardens of Ashenvale", "Member", 3 end
    W.calls = {}
    _G.DoReadyCheck = function() table.insert(W.calls, "ready") end
    _G.InitiateRolePoll = function() table.insert(W.calls, "roles") end
    _G.SetRaidTarget = function(unit, i) table.insert(W.calls, "mark " .. unit .. " " .. i) end
    _G.C_PartyInfo = _G.C_PartyInfo or {}
    C_PartyInfo.ConvertToRaid = function() table.insert(W.calls, "raid") end
    C_PartyInfo.ConvertToParty = function() table.insert(W.calls, "party") end
    _G.GetMirrorTimerInfo = function() return "UNKNOWN", 0, 0, 0, 0, "" end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local M = E.modules.misc
    t.ok(M and M.running, "misc module runs")
    for _, p in ipairs(M.parts) do t.ok(p.ready, "part ready: " .. p.name) end

    -- Movers
    for _, name in ipairs({ "LootFeed", "LootRoll", "Errors", "RaidUtility", "MirrorTimers", "Durability", "VehicleSeats",
      "WidgetTop", "WidgetSide", "Ticket", "Quests", "Toasts", "Alerts" }) do
      t.ok(E.movers[name], "mover " .. name)
    end
    t.eq(select(5, E.movers.LootRoll:GetPoint(1)), -200, "loot rolls at the top")
    t.eq(E.movers.Quests:GetPoint(1), "TOPRIGHT", "quests top right")
    t.eq(select(5, E.movers.MirrorTimers:GetPoint(1)), -120, "breath bars")
    t.eq(select(4, E.movers.RaidUtility:GetPoint(1)), -300, "raid tools")

    -- Blizzard frames: replaced ones are gone, kept ones sit on holders and stay there
    t.eq(LootFrame:GetParent(), E.hidden, "LootFrame killed")
    t.eq(GroupLootFrame3:GetParent(), E.hidden, "GroupLootFrame killed")
    t.eq(MirrorTimer1:GetParent(), E.hidden, "mirror timers killed")
    t.eq(select(2, VehicleSeatIndicator:GetPoint(1)), _G.WaiHoldVehicleSeats, "vehicle seats on their mover")
    VehicleSeatIndicator:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -300)
    t.eq(select(2, VehicleSeatIndicator:GetPoint(1)), _G.WaiHoldVehicleSeats, "put back after Blizzard moves it")
    t.eq(VehicleSeatIndicator:GetNumPoints(), 1, "one anchor")
    t.eq(select(2, AlertFrame:GetPoint(1)), _G.WaiHoldAlerts, "alerts on their mover")
    t.eq(select(2, UIErrorsFrame:GetPoint(1)), _G.WaiHoldErrors, "errors on their mover")

    -- The armour card replaces the figure, and shows only once gear is worn.
    t.eq(DurabilityFrame:GetParent(), E.hidden, "armour figure gone")
    local card = M.armourCard()
    t.ok(card and not card:IsShown(), "card hidden while gear is fine")
    t.eq(select(2, card:GetPoint(1)), E.movers.Durability, "card on the Durability mover")
    t.eq(E.movers.Durability.keys[1], "armour", "inspector shows the armour options")
    W.durability[5] = { 18, 100 }
    W.durability[7] = { 15, 75 }
    W.fire("UPDATE_INVENTORY_DURABILITY")
    t.ok(card:IsShown(), "card shows when something is worn")
    t.eq(card.pct.text, "18%", "most worn piece's percent")
    t.ok(card.list.text:find("Chest") and card.list.text:find("Legs"), "worn pieces named: " .. card.list.text)
    t.eq(card.bar:GetValue(), 18, "bar")
    W.durability[5] = { 0, 100 }
    W.fire("UPDATE_INVENTORY_DURABILITY")
    t.eq(card.pct.text, "BROKEN", "broken gear")
    t.ok(E.set("misc.armourAt", 5), "threshold option")
    W.durability[5] = { 10, 100 }
    W.fire("UPDATE_INVENTORY_DURABILITY")
    t.ok(not card:IsShown(), "above the threshold: hidden")
    E.set("misc.armourAt", 25)
    t.ok(E.set("misc.durability", 1.2), "size option")
    t.eq(card:GetWidth(), 176 * 1.2, "card sized")
    t.eq(card.body:GetScale(), 1.2, "body scaled")
    W.durability[5] = { 100, 100 }
    W.durability[7] = { 75, 75 }
    W.fire("UPDATE_INVENTORY_DURABILITY")
    t.ok(not card:IsShown(), "repaired: hidden")
    E.set("misc.durability", 1)

    -- The talking head is off by default.
    t.ok(not TalkingHeadFrame:IsShown(), "talking head hidden")
    t.ok(not TalkingHeadFrame:IsEventRegistered("TALKINGHEAD_REQUESTED"), "talking head stops listening")

    -- No loot window: Blizzard's is gone, and with auto loot nothing of wai's opens either.
    local prompt = _G.WaiLootPrompt
    W.loot = {
      { texture = 133345, name = "Thistlefur Ring", quality = 3 },
      { texture = 133970, name = "Thick Furbolg Hide", count = 5, quality = 1 },
    }
    W.fire("LOOT_OPENED", true, false)
    t.ok(not prompt:IsShown(), "auto loot gets a moment first")
    W.loot = {}
    W.tick(0.5)
    t.ok(not prompt:IsShown(), "auto loot took everything: no prompt")
    W.fire("LOOT_CLOSED")

    -- What auto loot leaves (bags full) waits in the prompt; a click on a slot is the only way it's taken.
    W.loot = {
      { texture = 133345, name = "Thistlefur Ring", quality = 3 },
      { texture = 133970, name = "Thick Furbolg Hide", count = 5, quality = 1 },
      { texture = 133784, name = "12 Silver", quality = 0 },
    }
    W.fire("LOOT_OPENED", true, false)
    W.tick(0.5)
    t.ok(prompt:IsShown(), "leftovers offered")
    t.eq(select(2, prompt:GetPoint(1)), _G.WaiLootFeed, "at the feed's foot")
    t.eq(#W.texts("^5$"), 1, "stack count")
    t.eq(#W.texts("^LOOT$"), 1, "small header")
    t.eq(#W.looted, 0, "nothing looted on its own")
    local slot = find(prompt, function(c) return c.slot == 2 end)
    click(slot)
    t.eq(W.looted[1], 2, "click loots that slot")
    t.eq(#W.looted, 1, "one click, one slot")
    W.fire("LOOT_SLOT_CLEARED", 2)
    t.ok(not slot:IsShown() or slot.slot ~= 2, "cleared slot gone")
    W.fire("LOOT_CLOSED")
    t.ok(not prompt:IsShown(), "closes with loot")
    t.eq(W.lootClosed, 0, "LOOT_CLOSED doesn't close loot again")
    -- Auto loot off: everything shows at once; closing the prompt ends looting.
    W.fire("LOOT_OPENED", false, false)
    t.ok(prompt:IsShown(), "shown straight away without auto loot")
    prompt:Hide()
    t.eq(W.lootClosed, 1, "closing the prompt ends looting")
    W.fire("LOOT_CLOSED")
    -- Taking the last slot lets the client close loot itself.
    W.loot = { { texture = 133345, name = "Thistlefur Ring", quality = 3 } }
    W.fire("LOOT_OPENED", false, false)
    W.fire("LOOT_SLOT_CLEARED", 1)
    t.ok(not prompt:IsShown(), "empty prompt hides")
    t.eq(W.lootClosed, 1, "without closing loot")
    W.fire("LOOT_CLOSED")
    W.loot = {}

    -- The auto loot switch is the player's game setting, flipped only from the page's banner.
    W.cvars = W.cvars or {}
    W.cvars.autoLootDefault = "0"
    t.ok(M.banner().text:find("Auto Loot is off"), "banner says it's off")
    M.banner().onClick()
    t.eq(W.cvars.autoLootDefault, "1", "button turns it on")
    t.ok(M.banner().button:find("off"), "then offers to turn it off")

    -- The loot feed: the player's own loot only, newest at the bottom.
    W.items["Thistlefur Ring"] = { id = 5, quality = 3, icon = 133345 }
    W.items["Thick Furbolg Hide"] = { id = 6, quality = 1, icon = 133970 }
    W.items["Bathran's Hair"] = { id = 7, quality = 1, icon = 133971, class = 12 }
    W.items["Broken Fang"] = { id = 8, quality = 0, icon = 133972 }
    local feed = M.feedRows
    W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link("Thistlefur Ring") .. ".")
    t.eq(#feed, 1, "a line")
    t.eq(feed[1].title:GetText(), "Thistlefur Ring", "item name")
    t.eq(feed[1].count:GetText(), "", "no count for one")
    t.ok(feed[1].plus:IsShown(), "the plus")
    W.fire("CHAT_MSG_LOOT", "Brannock receives loot: " .. W.link("Thick Furbolg Hide") .. ".")
    t.eq(#feed, 1, "other people's loot stays out")
    W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link("Thick Furbolg Hide") .. "x2.")
    W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link("Thick Furbolg Hide") .. "x3.")
    t.eq(#feed, 2, "same item adds up")
    t.eq(feed[2].count:GetText(), "×5", "count")
    W.fire("CHAT_MSG_LOOT", "You receive item: " .. W.link("Bathran's Hair") .. ".")
    t.eq(feed[3].detail:GetText(), "Quest item", "quest items marked")
    W.fire("CHAT_MSG_LOOT", W.secret("You receive loot: " .. W.link("Broken Fang") .. "."))
    t.eq(#feed, 3, "secret messages skipped")
    E.set("misc.feedQuality", 1)
    W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link("Broken Fang") .. ".")
    t.eq(#feed, 3, "below the smallest quality")
    E.set("misc.feedQuality", 0)
    -- Money adds up on one line.
    W.fire("CHAT_MSG_MONEY", "You loot 1 Silver, 4 Copper")
    W.fire("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold, 2 Copper.")
    t.eq(#feed, 4, "one money line")
    t.eq(feed[4].amount, 10106, "copper added up")
    t.ok(feed[4].title:GetText():find("^1|T.-GoldIcon.-|t  1|T.-SilverIcon.-|t  6|T.-CopperIcon"), "coins: " .. feed[4].title:GetText())
    -- Motion: slides in, stacks upward, then floats away.
    W.tick(0.05, 10)
    t.eq(feed[4]:GetAlpha(), 1, "faded in")
    t.eq(select(5, feed[4]:GetPoint(1)) < 1, true, "newest at the bottom")
    t.ok(select(5, feed[1]:GetPoint(1)) > 80, "older lines stacked above")
    -- Too many: the oldest leaves first.
    E.set("misc.feedLines", 3)
    W.fire("CHAT_MSG_CURRENCY", "You receive currency: |cffffffff|Hcurrency:1|h[Honor]|h|r x3.")
    t.ok(feed[1].leaving and feed[2].leaving, "the oldest leave")
    t.eq(feed[#feed].count:GetText(), "×3", "currency line")
    E.set("misc.feedLines", 6)
    W.tick(0.1, 80)
    t.eq(#feed, 0, "everything floats away")

    -- Loot rolls: a card with icon buttons; a roll only on a click.
    W.rolls[7] = { texture = 135274, name = "Furbolg Medicine Pouch", need = true, greed = true }
    W.fire("START_LOOT_ROLL", 7, 60000)
    local roll = _G.WaiLootRoll1
    t.ok(roll:IsShown(), "roll card")
    t.eq(#W.texts("Furbolg Medicine Pouch"), 1, "item name")
    t.ok(not roll.disenchant:IsShown(), "no disenchant roll here")
    t.ok(roll.need.glyph.texture:find("need%.tga"), "need glyph")
    t.ok(roll.pass.glyph.texture:find("pass%.tga"), "pass glyph")
    t.eq(#W.rolled, 0, "no roll until a click")
    roll.need.scripts.OnEnter(roll.need)
    t.ok(roll.need.hot, "hover lights the button")
    roll.need.scripts.OnLeave(roll.need)
    click(roll.need)
    t.eq(W.rolled[1][1], 7, "rolled on that item")
    t.eq(W.rolled[1][2], 1, "need")
    t.ok(roll.need.chosen, "the pick shows")
    t.ok(roll.greed.disabled, "one roll per item")
    click(roll.pass)
    t.eq(#W.rolled, 1, "no second roll")
    W.tick(0.1, 10)
    t.ok(not roll:IsShown(), "card fades once rolled")
    -- Need off with the client's reason in the tooltip; disenchant where offered.
    W.rolls[8] = { texture = 135274, name = "Ring", need = false, de = true }
    W.fire("START_LOOT_ROLL", 8, 60000)
    t.ok(roll.need.disabled, "need off when you can't")
    t.eq(roll.need.reason, "You can't use this item.", "why")
    t.ok(roll.disenchant:IsShown(), "disenchant when offered")
    click(roll.greed)
    t.eq(W.rolled[2][2], 2, "greed")
    W.fire("CANCEL_LOOT_ROLL", 8)
    t.ok(not roll:IsShown(), "card closes when the roll ends")
    -- Bind on pickup: the popup can be cancelled, so the card waits for the client's word.
    W.rolls[9] = { texture = 135274, name = "Thistlefur Ring", bop = true }
    W.fire("START_LOOT_ROLL", 9, 60000)
    t.eq(#W.texts("Bind on pickup"), 1, "binds shown")
    click(roll.need)
    W.tick(0.1, 10)
    t.ok(roll:IsShown(), "waits for the confirm")
    click(roll.need)
    t.eq(#W.rolled, 4, "can roll again after cancelling the popup")
    W.fire("CHAT_MSG_LOOT", "|HlootHistory:41|h[Loot]|h: You have selected Need for: " .. W.link("Thistlefur Ring"))
    W.tick(0.1, 10)
    t.ok(not roll:IsShown(), "confirmed: card fades")
    -- The timer.
    W.rolls[10] = { texture = 135274, name = "Ring" }
    W.fire("START_LOOT_ROLL", 10, 60000)
    W.rollLeft = 30000
    W.tick(0.2)
    t.eq(roll.bar:GetValue(), 30000, "timer bar")
    t.eq(roll.time:GetText(), "30s", "seconds left")
    W.rollLeft = 0
    W.tick(0.2)
    t.ok(not roll:IsShown(), "closes when time's up")
    W.rollLeft = 60000

    -- Parsing: the loot history prefix and positional arguments.
    local function H(id, text) return "|HlootHistory:" .. id .. "|h[Loot]|h: " .. text end
    local who, link = M.parse("LOOT_ROLL_WON", H(37406210, "Yailin Lamasviral won: " .. W.link("Thick Furbolg Hide")))
    t.eq(who, "Yailin Lamasviral", "winner, not the history id")
    t.eq(link, W.link("Thick Furbolg Hide"), "item link")
    local n, l2, by = M.parse("LOOT_ROLL_ROLLED_NEED", H(7, "Need Roll - 87 for " .. W.link("Ring") .. " by Elune"))
    t.eq(n .. "|" .. l2 .. "|" .. by, "87|" .. W.link("Ring") .. "|Elune", "roll, item, who")
    local classic = _G.LOOT_ROLL_WON
    _G.LOOT_ROLL_WON = "%s won: %s"
    t.eq(select(2, M.parse("LOOT_ROLL_WON", "Elune won: " .. W.link("Ring"))), W.link("Ring"), "classic strings still parse")
    _G.LOOT_ROLL_WON = "|HlootHistory:%1$d|h[Loot]|h: %3$s gewinnt %2$s"
    who, link = M.parse("LOOT_ROLL_WON", H(9, W.link("Ring") .. " gewinnt Elune"))
    t.eq(who, "Elune", "positional arguments in argument order")
    t.eq(link, W.link("Ring"), "positional link")
    _G.LOOT_ROLL_WON = classic

    -- Roll results: only the player's own outcome by default.
    local hide = W.link("Thick Furbolg Hide")
    local function loot(msg) W.fire("CHAT_MSG_LOOT", msg) end
    loot(H(1, "Need Roll - 42 for " .. hide .. " by Brannock"))
    loot(H(1, "Yailin Lamasviral won: " .. hide))
    t.eq(#feed, 0, "someone else's win on an item you didn't roll on stays out")
    loot(H(1, "Everyone passed on: " .. hide))
    t.eq(#feed, 0, "so does everyone passing")
    -- You rolled and lost: who beat you, with what.
    loot(H(2, "You have selected Greed for: " .. hide))
    loot(H(2, "Greed Roll - 12 for " .. hide .. " by Sylvaeth"))
    loot(H(2, "Need Roll - 87 for " .. hide .. " by Elune"))
    loot(H(2, "Elune won: " .. hide))
    t.eq(#feed, 1, "your loss shows")
    t.eq(feed[1].detail:GetText(), "Lost to Elune · Need 87", "who beat you and with what")
    t.ok(feed[1].glyph:IsShown() and not feed[1].plus:IsShown(), "a die, not a plus")
    t.ok(feed[1].icon.icon.texture ~= 134400, "the item's own icon")
    -- You passed: nothing.
    loot(H(3, "You passed on: " .. hide))
    loot(H(3, "Elune won: " .. hide))
    t.eq(#feed, 1, "passed items stay out")
    -- You won: the item line says so when it lands.
    local ring = W.link("Thistlefur Ring")
    loot(H(4, "Greed Roll - 64 for " .. ring .. " by Sylvaeth"))
    loot(H(4, "You won: " .. ring))
    t.eq(#feed, 1, "your win waits for the item")
    loot("You receive loot: " .. ring .. ".")
    t.eq(feed[2].detail:GetText(), "Won · Greed 64", "your win on the item")
    -- Group roll results, opted in.
    E.set("misc.feedRolls", true)
    loot(H(5, "Need Roll - 55 for " .. hide .. " by Brannock"))
    loot(H(5, "Brannock won: " .. hide))
    t.eq(feed[3].detail:GetText(), "Brannock · Need 55", "everyone's results when asked for")
    loot(H(6, "Everyone passed on: " .. W.link("Broken Fang")))
    t.eq(feed[4].detail:GetText(), "Everyone passed", "all passed")
    E.set("misc.feedRolls", false)
    -- Clicking a roll card counts as rolling on it.
    W.rolls[11] = { texture = 135274, name = "Ironpatch Blade" }
    W.items["Ironpatch Blade"] = { id = 9, quality = 3, icon = 135321 }
    W.fire("START_LOOT_ROLL", 11, 60000)
    click(roll.greed)
    loot(H(7, "Brannock won: " .. W.link("Ironpatch Blade")))
    t.eq(feed[#feed].detail:GetText(), "Lost to Brannock", "a lost roll from the card")
    W.fire("CANCEL_LOOT_ROLL", 11)
    E.set("misc.feed", false)
    t.eq(#feed, 0, "feed off clears it")
    W.fire("CHAT_MSG_LOOT", "You receive loot: " .. W.link("Thistlefur Ring") .. ".")
    t.eq(#feed, 0, "and stays quiet")
    E.set("misc.feed", true)

    -- AFK screen
    W.afk = true
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    local afk = _G.WaiAFK
    t.ok(afk and afk:IsShown(), "AFK screen")
    -- Unit frames show the name too; check the AFK card's own line.
    t.eq(afk.who:GetText(), "Sylvaeth", "name")
    t.eq(#W.texts("Wardens of Ashenvale"), 1, "guild")
    t.eq(#W.texts("wai is here when you're back"), 1, "wai line")
    W.tick(1, 3)
    t.eq(afk.time:GetText(), "00:03", "counts up")
    afk.scripts.OnKeyDown(afk, "W")
    t.ok(not afk:IsShown(), "any key hides it")
    t.eq(W.afk, true, "still AFK")
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    t.ok(not afk:IsShown(), "stays hidden while still away")
    W.afk = false
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    W.afk = true
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    t.ok(afk:IsShown(), "back for the next AFK")
    afk.scripts.OnMouseDown(afk, "LeftButton")
    t.ok(not afk:IsShown(), "a click hides it")
    W.afk = false
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    E.set("misc.afk", false)
    W.afk = true
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    t.ok(not afk:IsShown(), "option off")
    E.set("misc.afk", true)
    W.afk = W.secret(true)
    W.fire("PLAYER_FLAGS_CHANGED", "player")
    t.ok(not afk:IsShown(), "secret AFK flag is ignored")
    W.afk = nil

    -- Error filter
    t.ok(not UIErrorsFrame:IsEventRegistered("UI_ERROR_MESSAGE"), "we take the event")
    W.fire("UI_ERROR_MESSAGE", 1, "Not enough mana")
    t.eq(W.errorsShown[#W.errorsShown], "Not enough mana", "passes out of combat")
    W.combat(true)
    local n = #W.errorsShown
    W.fire("UI_ERROR_MESSAGE", 1, "Not enough mana")
    W.fire("UI_ERROR_MESSAGE", 1, "Out of range.")
    W.fire("UI_ERROR_MESSAGE", 1, "Spell is not ready yet.")
    W.fire("UI_ERROR_MESSAGE", 1, "You have no target.")
    W.fire("UI_ERROR_MESSAGE", 1, "Another action is in progress")
    t.eq(#W.errorsShown, n, "noise blocked in combat")
    W.fire("UI_ERROR_MESSAGE", 1, "Inventory is full.")
    t.eq(W.errorsShown[#W.errorsShown], "Inventory is full.", "real errors still show")
    W.fire("UI_ERROR_MESSAGE", 1, W.secret("Not enough mana"))
    t.eq(#W.errorsShown, n + 2, "secret messages pass untouched")
    E.set("misc.errors", false)
    W.fire("UI_ERROR_MESSAGE", 1, "Not enough mana")
    t.eq(#W.errorsShown, n + 3, "filter off")
    E.set("misc.errors", true)
    W.combat(false)

    -- Raid tools
    local raid = _G.WaiRaidUtility
    t.ok(not raid:IsShown(), "hidden solo")
    W.group, W.groupSize = "party", 3
    W.units.player.leader = true
    W.units.target = W.units.target or { name = "Thistlefur Shaman" }
    W.fire("GROUP_ROSTER_UPDATE")
    t.ok(raid:IsShown(), "shown for the leader")
    t.ok(not M.raid.panel:IsShown(), "collapsed")
    click(M.raid.tab)
    t.ok(M.raid.panel:IsShown(), "expands")
    click(M.raid.ready)
    t.eq(W.calls[#W.calls], "ready", "ready check")
    local skull = find(M.raid.panel, function(c) return c.index == 8 end)
    click(skull)
    t.eq(W.calls[#W.calls], "mark target 8", "marks the target")
    t.eq(M.raid.convert.label:GetText(), "Convert to raid", "convert label")
    click(M.raid.convert)
    t.eq(W.calls[#W.calls], "raid", "converts")
    W.units.player.leader = nil
    W.fire("PARTY_LEADER_CHANGED")
    t.ok(not raid:IsShown(), "hidden when not leading")
    W.group, W.groupSize = nil, nil

    -- Breath bar
    W.fire("MIRROR_TIMER_START", "BREATH", 60000, 60000, -1, 0, "Breath")
    local breath = M.mirrorBars.BREATH
    t.ok(breath and breath:IsShown(), "breath bar")
    t.eq(#W.texts("^Breath$"), 1, "label")
    W.tick(1, 2)
    t.ok(math.abs(breath:GetValue() - 58000) < 1, "drains: " .. tostring(breath:GetValue()))
    t.eq(breath.time:GetText(), "58s", "seconds left")
    W.fire("MIRROR_TIMER_PAUSE", "BREATH", 1)
    W.tick(1, 2)
    t.ok(math.abs(breath:GetValue() - 58000) < 1, "paused")
    W.fire("MIRROR_TIMER_STOP", "BREATH")
    t.ok(not breath:IsShown(), "stops")

    -- Options page
    E.options("misc")
    t.eq(#W.texts("Quiet errors in combat"), 1, "options page")
    _G.WaiSettings:Hide()
  end,
}
