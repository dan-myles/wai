-- Gear: wai's own scoring (stats from the client, weights by class, spec and level, class rules,
-- percent stats, hands), the spec pick, tooltips, the paper doll, quest rewards (best pick), the
-- merchant, the loot window and roll cards, the threshold, a scoring error, and the `gear` query.
-- The stub's player is a level 34 hunter.

-- Items by id: { name, loc, classID, subID, req, price, stats }.
local ITEMS = {
  [500] = { "Owlbeard Bracers", "INVTYPE_WRIST", 4, 2, 30, 120, { ITEM_MOD_AGILITY_SHORT = 4, ITEM_MOD_STAMINA_SHORT = 3 } },
  [501] = { "Old Bracers", "INVTYPE_WRIST", 4, 2, 20, 40, { ITEM_MOD_AGILITY_SHORT = 3, ITEM_MOD_STAMINA_SHORT = 3 } },
  [600] = { "Tower Shield", "INVTYPE_SHIELD", 4, 6, 30, 300, { ITEM_MOD_STAMINA_SHORT = 9 } },
  [700] = { "Cloth Cap", "INVTYPE_HEAD", 4, 1, 25, 900, { ITEM_MOD_INTELLECT_SHORT = 2 } },
  [701] = { "Hunter's Cap", "INVTYPE_HEAD", 4, 2, 25, 50, { ITEM_MOD_AGILITY_SHORT = 5 } },
  [702] = { "Silk Hood", "INVTYPE_HEAD", 4, 1, 25, 1500, { ITEM_MOD_SPIRIT_SHORT = 1 } },
  [800] = { "Robe of Winter", "INVTYPE_CHEST", 4, 3, 40, 500, { ITEM_MOD_AGILITY_SHORT = 12 } },
  [900] = { "Band", "INVTYPE_FINGER", 4, 0, 20, 10, { ITEM_MOD_AGILITY_SHORT = 2 } },
  [910] = { "Eagle Eye Ring", "INVTYPE_FINGER", 4, 0, 20, 10, { ITEM_MOD_HIT_RATING_SHORT = 10 } },
  [970] = { "Short Sword", "INVTYPE_WEAPON", 2, 7, 20, 10, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 } },
  [971] = { "Dirk", "INVTYPE_WEAPONOFFHAND", 2, 15, 20, 10, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 8 } },
  [972] = { "Battle Axe", "INVTYPE_2HWEAPON", 2, 1, 30, 10, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20, ITEM_MOD_AGILITY_SHORT = 4 } },
  [980] = { "Fishing Pole", "INVTYPE_2HWEAPON", 2, 20, 1, 10, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 3 } },
}

return {
  stubs = function(W)
    -- Paper doll slots, quest reward tiles and merchant buttons the gear part marks.
    for _, s in ipairs({ "Wrist", "Finger0", "Finger1", "Head" }) do CreateFrame("Button", "Character" .. s .. "Slot", UIParent) end
    W.quest = { choice = {}, reward = {} }
    _G.QuestInfoRewardsFrame = CreateFrame("Frame", "QuestInfoRewardsFrame", UIParent)
    _G.QuestInfo_Display = _G.QuestInfo_Display or function() end
    _G.GetQuestItemLink = function(kind, i) return W.quest[kind][i] end
    _G.GetQuestLogItemLink = function(kind, i) return W.quest[kind][i] end
    _G.MERCHANT_ITEMS_PER_PAGE = 10
    W.merchant = {}
    _G.GetMerchantItemLink = function(i) return W.merchant[i] end
    _G.MerchantFrame_UpdateMerchantInfo = function() end
    _G.MerchantFrame_UpdateBuybackInfo = function() end
    _G.GetLootRollItemLink = function(i) return W.rollLinks and W.rollLinks[i] end
  end,

  run = function(t)
    local E, W, ns = t.E, t.W, t.ns
    local G = ns.gear
    local M = E.modules.gear
    t.ok(G and M and M.running, "gear part runs")
    -- Re-draw now rather than on the 0.1 s debounce: ticking the clock would fire other parts'
    -- login timers (the minimap's late-button sweep) before their own suites run.
    local function settle() G.refresh() end

    -- This suite's items, worn gear, bags and talents; handed back at the end (one world).
    local saved = {}
    local function swap(key, value)
      if saved[key] == nil then saved[key] = { rawget(_G, key) } end
      _G[key] = value
    end
    local function idOf(x)
      if type(x) == "number" then return x end
      for i, d in pairs(ITEMS) do if d[1] == x then return i end end -- by name, as the client does for cached items
      return tonumber(tostring(x):match("item:(%d+)"))
    end
    local cItem = {}
    for k, v in pairs(C_Item or {}) do cItem[k] = v end
    cItem.GetItemInfoInstant = function(x)
      local i = idOf(x)
      local d = ITEMS[i]
      if d then return i, "Armor", "", d[2], 134400, d[3], d[4] end
    end
    cItem.GetItemInfo = function(x)
      local i = idOf(x)
      local d = ITEMS[i]
      if d then return d[1], "item:" .. i, 2, 30, d[5], "", "", 1, d[2], 134400, d[6], d[3], d[4] end
    end
    cItem.GetItemStats = function(link)
      local d = ITEMS[idOf(link)]
      if not d then return nil end
      local out = {}
      for k, v in pairs(d[7]) do out[k] = v end
      return out
    end
    swap("C_Item", cItem)
    local worn = { [9] = "item:501", [1] = "item:701", [11] = "item:900" }
    swap("GetInventoryItemLink", function(_, slot) return worn[slot] end)
    local bag = { [0] = { "item:500", "item:700", "item:600" } }
    swap("C_Container", {
      GetContainerNumSlots = function(i) return bag[i] and #bag[i] or 0 end,
      GetContainerItemLink = function(i, s) return bag[i] and bag[i][s] end,
    })
    local tabs = { 0, 0, 0 }
    swap("GetNumTalentTabs", function() return #tabs end)
    swap("GetTalentTabInfo", function(i) return "Tree " .. i, "icon", tabs[i] end)
    G.forget()

    -- The spec: the levelling default, then talents, then the player's pick -------------------------------------
    t.eq(G.class(), "HUNTER", "a hunter")
    t.eq(G.spec(), "beastmastery", "no talents: the levelling spec")
    t.ok(E.option("gear.specs.HUNTER"), "a spec row for the player's class")
    tabs[2] = 5
    t.eq(G.spec(), "marksmanship", "from the biggest talent tree")
    t.ok(E.set("gear.specs.HUNTER", "survival"), "pick a spec")
    t.eq(G.spec(), "survival", "the pick wins")
    t.ok(not E.set("gear.specs.HUNTER", "fury"), "another class's spec is refused")
    E.set("gear.specs.HUNTER", "auto")
    tabs[2] = 0
    t.ok(M.banner().text:find("Beast Mastery"), "banner names the spec")

    -- Weights by level bracket, percent stats --------------------------------------------------------------------
    local w = G.weights()
    t.ok(w.agi and w.agi > 0 and w.rangedDps and w.rangedDps > 0, "hunter weights value agility and ranged DPS")
    t.ok(w.hitPct and w.hitPct > 0, "hit per 1% filled in")
    t.eq(G.stats("item:910").hitPct, 1, "Forever's +1% hit, reported as 10 rating")

    -- Class rules ---------------------------------------------------------------------------------------------
    t.eq(G.usable(G.itemInfo("item:600")), "no", "hunters don't carry shields")
    t.eq(G.usable(G.itemInfo("item:980")), "no", "a fishing pole isn't a weapon")
    local use, need = G.usable(G.itemInfo("item:800"))
    t.ok(use == "later" and need == 40, "mail from level 40")
    t.eq(G.usable(G.itemInfo("item:971")), "yes", "hunters dual wield from 20")
    t.ok(E.set("gear.armorType", true), "best armour type only")
    t.eq(G.usable(G.itemInfo("item:700")), "no", "cloth is lighter than a hunter's leather")
    E.set("gear.armorType", false)

    -- Gains -------------------------------------------------------------------------------------------------------
    local gain, pct, later = G.compare("item:500")
    local expect = 1 * w.agi
    t.ok(math.abs(gain - expect) < 1e-6, "gain is the weighted stat difference")
    t.ok(math.abs(pct - expect / (3 * w.agi + 3 * w.sta) * 100) < 1e-6, "as a percent of the worn item's score")
    t.eq(later, false, "wearable now")
    t.ok(G.compare("item:700") < 0, "a downgrade")
    local g0, p0 = G.compare("item:501")
    t.ok(g0 == 0 and p0 == 0, "the worn item gains nothing")
    t.eq(G.compare("item:600"), nil, "nothing for gear the class can't use")
    local rg, rp = G.compare("item:910")
    t.ok(rg > 0 and rp == nil, "a ring for the empty ring slot")
    worn[16], worn[17] = "item:970", "item:971"
    local _, _, _, _, d = G.compare("item:972")
    t.ok(math.abs(d.replaced - (G.score("item:970", "MainHand") + G.score("item:971", "SecondaryHand"))) < 1e-6, "two-hander vs both hands")
    t.ok(math.abs(G.score("item:971", "SecondaryHand") - 0.5 * G.score("item:971", "MainHand")) < 1e-6, "off-hand DPS counts half")
    worn[16], worn[17] = nil, nil
    t.ok(G.upgrade("item:500"), "an upgrade")
    t.ok(E.set("gear.threshold", 50), "a higher least gain")
    t.eq(G.upgrade("item:500"), nil, "under the threshold")
    t.ok(not E.set("gear.threshold", 80), "the threshold has limits")
    E.set("gear.threshold", 2)
    t.eq(G.upgrade("item:800"), nil, "later gear only when asked")
    t.ok(select(3, G.upgrade("item:800", { later = true })), "and then marked as later")

    -- Tooltips ----------------------------------------------------------------------------------------------------
    local function lines(tt)
      tt = tt or GameTooltip
      local out = {}
      for i = 2, tt:NumLines() do out[#out + 1] = _G[tt:GetName() .. "TextLeft" .. i]:GetText() .. "=" .. _G[tt:GetName() .. "TextRight" .. i]:GetText() end
      return table.concat(out, "\n")
    end
    GameTooltip:SetItemByID(500)
    t.ok(lines():find("Upgrade · Beast Mastery=%+%d+%%"), "upgrade line: " .. lines())
    GameTooltip:SetItemByID(700)
    t.ok(lines():find("Downgrade · Beast Mastery=%-%d+%%"), "downgrade line: " .. lines())
    GameTooltip:SetItemByID(501)
    t.ok(lines():find("You wear this · Beast Mastery", 1, true), "worn line: " .. lines())
    GameTooltip:SetItemByID(800)
    t.ok(lines():find("At level 40 · Beast Mastery=+", 1, true), "later line: " .. lines())
    GameTooltip:SetItemByID(600)
    t.eq(GameTooltip:NumLines(), 1, "nothing on gear the class can't use")
    E.set("gear.otherSpecs", true)
    GameTooltip:SetItemByID(500)
    t.ok(lines():find("Upgrade · Marksmanship", 1, true), "other specs' upgrade lines: " .. lines())
    E.set("gear.otherSpecs", false)
    E.set("gear.tooltip", false)
    GameTooltip:SetItemByID(500)
    t.eq(GameTooltip:NumLines(), 1, "tooltip lines off")
    E.set("gear.tooltip", true)
    ShoppingTooltip1:SetItemByID(500)
    t.eq(ShoppingTooltip1:NumLines(), 1, "comparison tooltips left alone")

    -- Paper doll: the best carried upgrade per slot ----------------------------------------------------------------
    local function markOf(frame)
      for _, c in ipairs(frame.children) do
        for _, r in ipairs(c.regions) do if r.texture == E.T.ARROW then return c, r end end
      end
    end
    CharacterFrame:Hide()
    CharacterFrame:Show()
    local _, warrow = markOf(_G.CharacterWristSlot)
    t.ok(warrow and warrow:IsShown(), "arrow on the wrist slot (bracers in the bags)")
    local _, harrow = markOf(_G.CharacterHeadSlot)
    t.ok(not (harrow and harrow:IsShown()), "none on the head (only a downgrade in the bags)")
    E.set("gear.character", false)
    settle()
    t.ok(not warrow:IsShown(), "paper doll arrows off")
    E.set("gear.character", true)
    settle()
    t.ok(warrow:IsShown(), "and back")
    CharacterFrame:Hide()

    -- Quest rewards and the best pick --------------------------------------------------------------------------------
    local rf = QuestInfoRewardsFrame
    local function tile(kind, i)
      local b = CreateFrame("Button", nil, rf)
      b.type, b.objectType = kind, "item"
      b:SetID(i)
      return b
    end
    local c1, c2, r1 = tile("choice", 1), tile("choice", 2), tile("reward", 1)
    rf.RewardButtons = { c1, c2, r1 }
    W.quest.choice = { "item:500", "item:700" }
    W.quest.reward = { "item:800" }
    QuestInfo_Display()
    local _, a1 = markOf(c1)
    t.ok(a1 and a1:IsShown(), "arrow on the bracers choice")
    t.ok(#W.texts("^BEST$") == 1, "best pick tagged")
    local _, a2 = markOf(c2)
    t.ok(a2 and not a2:IsShown(), "no arrow on the downgrade")
    local _, a3 = markOf(r1)
    t.ok(a3 and a3:IsShown(), "a blue arrow on later gear")
    W.quest.choice = { "item:700", "item:702" }
    QuestInfo_Display()
    t.ok(#W.texts("^BEST$") == 0 and #W.texts("^SELLS BEST$") == 1, "no upgrade: the one that sells for most")
    E.set("gear.best", false)
    settle()
    t.eq(#W.texts("SELLS BEST"), 0, "best pick off")
    E.set("gear.best", true)
    E.set("gear.quest", false)
    settle()
    t.eq(#W.texts("BEST"), 0, "quest marks off")
    E.set("gear.quest", true)
    rf:Hide()
    settle()

    -- Merchant -------------------------------------------------------------------------------------------------------
    local mb = _G.MerchantItem1ItemButton or CreateFrame("Button", "MerchantItem1ItemButton", MerchantFrame)
    MerchantFrame:Show()
    MerchantFrame.page, MerchantFrame.selectedTab = 1, 1
    W.merchant[1] = "item:500"
    MerchantFrame_UpdateMerchantInfo()
    local _, ma = markOf(mb)
    t.ok(ma and ma:IsShown(), "arrow on a vendor's bracers")
    MerchantFrame.selectedTab = 2
    MerchantFrame_UpdateBuybackInfo()
    t.ok(not ma:IsShown(), "nothing on the buyback tab")
    MerchantFrame.selectedTab = 1
    E.set("gear.merchant", false)
    MerchantFrame_UpdateMerchantInfo()
    t.ok(not ma:IsShown(), "vendor arrows off")
    E.set("gear.merchant", true)
    MerchantFrame:Hide()

    -- The loot prompt and roll cards (the misc part draws them with ns.gear.mark) ------------------------------------------
    if E.modules.misc.running and W.loot then
      W.loot = { { texture = 1, name = "Owlbeard Bracers" } }
      swap("GetLootSlotLink", function() return "item:500" end)
      W.fire("LOOT_OPENED")
      local row
      for _, c in ipairs(_G.WaiLootPrompt.children) do if c.upgrade and c:IsShown() then row = c end end
      t.ok(row and row.upgrade.arrow:IsShown(), "loot row arrow")
      t.ok(row.upgrade.text:GetText():find("^%+%d+%%$"), "loot row gain")
      W.fire("LOOT_CLOSED")
      W.loot = {}
      W.rollLinks = { [41] = "item:500", [42] = "item:500" }
      W.rolls[41] = { texture = 1, name = "Owlbeard Bracers" }
      W.rolls[42] = W.rolls[41]
      W.fire("START_LOOT_ROLL", 41, 60000)
      local card
      for _, f in ipairs(E.modules.misc.rollCards) do if f.roll == 41 then card = f end end
      t.ok(card and card.upgrade.arrow:IsShown(), "roll card arrow")
      E.set("gear.loot", false)
      W.fire("START_LOOT_ROLL", 42, 60000)
      for _, f in ipairs(E.modules.misc.rollCards) do
        if f.roll == 42 then t.ok(not f.upgrade.arrow:IsShown(), "roll arrows off") end
      end
      W.fire("CANCEL_ALL_LOOT_ROLLS")
      W.rolls[41], W.rolls[42], W.rollLinks = nil, nil, nil
      E.set("gear.loot", true)
    end

    -- The agent's query ------------------------------------------------------------------------------------------------
    local all = G.describe({})
    t.ok(all:find("Beast Mastery HUNTER (from their talents) at level 34", 1, true), "names the spec and level: " .. all)
    t.ok(all:find("Wrist: %[Old Bracers%] %(item 501%), score [%d.]+; carries an upgrade: %[Owlbeard Bracers%] %(item 500%) %+[%d.]+ %(%+%d+%%%)"), "slot report: " .. all)
    t.ok(all:find("gear.specs.HUNTER", 1, true), "how to change the spec")
    t.ok(not all:find("|", 1, true), "no escape codes for the agent")
    local one = G.describe({ id = 500 })
    t.ok(one:find("Beast Mastery %(scored for%): an UPGRADE"), "item verdict: " .. one)
    t.ok(one:find("- Marksmanship: an UPGRADE", 1, true), "every spec's verdict")
    t.ok(G.describe({ id = 700 }):find("DOWNGRADE"), "downgrade verdict")
    t.ok(G.describe({ id = 501 }):find("wears it already"), "worn verdict")
    t.ok(G.describe({ id = 600 }):find("can't use it"), "unusable verdict")
    t.ok(G.describe({ id = 800 }):find("once they reach level 40"), "later verdict")
    t.ok(G.describe({ name = "Owlbeard Bracers" }):find("item 500"), "by cached name")
    t.ok(G.describe({ name = "Nope" }):find("hasn't cached"), "unknown name")
    t.ok(G.describe({ name = "ring" }):find("Ring 1: %[Band%]"), "by slot")

    -- A scoring error shows nothing and throws nothing -------------------------------------------------------------------
    local errors = #W.errors
    G.forget()
    cItem.GetItemStats = function() error("broken") end
    GameTooltip:SetItemByID(500)
    t.ok(not lines():find("Upgrade"), "no upgrade line")
    t.eq(G.upgrade("item:500"), nil, "no upgrade")
    t.ok(G.describe({ id = 500 }), "the query still answers")
    t.eq(#W.errors, errors, "nothing thrown")

    -- Hand the world back.
    for key, v in pairs(saved) do _G[key] = v[1] end
    G.forget()
  end,
}
