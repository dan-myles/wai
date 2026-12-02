-- Bags: the combined bag window, Blizzard's bag API hooks, item slots (quality, item level, junk,
-- quest, new, cooldown, locked), search, the merchant buttons, the bank and Forever Leveling BiS.

-- A small bag world: B.sizes[bag] = slots, B.items[bag][slot] = item, B.db[link] = item data.
local function world(W)
  local B = {
    sizes = { [0] = 16, [1] = 10, [2] = 10, [3] = 0, [4] = 14, [-2] = 4, [-1] = 24, [5] = 12 },
    key = true, used = {}, reads = {}, blizz = false,
    db = {
      ["item:100"] = { name = "Thistlefur Blade", q = 4, ilvl = 42, type = "Weapon", sub = "One-Handed Swords", loc = "INVTYPE_WEAPON", class = 2 },
      ["item:200"] = { name = "Freshly Baked Bread", q = 1, ilvl = 5, type = "Consumable", sub = "Food & Drink", loc = "", class = 0 },
      ["item:300"] = { name = "Broken Fang", q = 0, ilvl = 1, type = "Junk", sub = "Junk", loc = "", class = 15, price = 15 },
      ["item:301"] = { name = "Worn Token", q = 0, ilvl = 1, type = "Junk", sub = "Junk", loc = "", class = 15, price = 0 },
      ["item:400"] = { name = "Raene's Letter", q = 1, ilvl = 1, type = "Quest", sub = "Quest", loc = "", class = 12 },
      ["item:500"] = { name = "Owlbeard Bracers", q = 2, ilvl = 30, type = "Armor", sub = "Leather", loc = "INVTYPE_WRIST", class = 4 },
      ["item:600"] = { name = "Linen Cloth", q = 1, ilvl = 5, type = "Trade Goods", sub = "Cloth", loc = "", class = 7 },
      ["item:700"] = { name = "Cloth Cap", q = 1, ilvl = 5, type = "Armor", sub = "Cloth", loc = "INVTYPE_HEAD", class = 4 },
      ["item:800"] = { name = "Robe of Winter", q = 3, ilvl = 50, type = "Armor", sub = "Cloth", loc = "INVTYPE_CHEST", class = 4 },
    },
  }
  B.items = {
    [0] = {
      [1] = { link = "item:100" },
      [2] = { link = "item:200", count = 20, cd = 30 },
      [3] = { link = "item:300", count = 3 },
      [4] = { link = "item:301", noValue = true },
      [5] = { link = "item:400", quest = true },
    },
    [1] = { [1] = { link = "item:500", new = true }, [2] = { link = "item:600", locked = true, count = 5 } },
    [2] = { [1] = { link = "item:700" } },
    [-1] = { [1] = { link = "item:800" } },
  }
  local function at(bag, slot) return B.items[bag] and B.items[bag][slot] end
  local function used(bag)
    local n = 0
    for _ in pairs(B.items[bag] or {}) do n = n + 1 end
    return n
  end
  local quality = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 } }

  -- Every stubbed API, by table ("_G" for globals). install() puts them in place and returns what was
  -- there, so the suite can hand the world back to the other suites when it's done.
  B.apis = {
    _G = {
      NUM_BAG_SLOTS = 4, NUM_BANKBAGSLOTS = 6, NUM_CONTAINER_FRAMES = 13,
      BACKPACK_CONTAINER = 0, BANK_CONTAINER = -1, KEYRING_CONTAINER = -2, INVTYPE_HEAD = "Head",
      HasKey = function() return B.key end,
      ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end },
      CanMerchantRepair = function() return B.canRepair end,
      GetRepairAllCost = function() return B.repairCost or 0, (B.repairCost or 0) > 0 end,
      RepairAllItems = function() B.repaired = (B.repaired or 0) + 1 end,
      CloseBankFrame = function() B.bankClosed = (B.bankClosed or 0) + 1 end,
      GetNumBankSlots = function() return B.bankSlots or 1, false end,
      GetBankSlotCost = function() return 100000 end,
      StaticPopupDialogs = { CONFIRM_BUY_BANK_SLOT = {} },
      StaticPopup_Show = function(name) B.popup = name end,
      GetInventoryItemTexture = function(_, inv) return inv == 20 and 133628 or nil end,
      GetInventoryItemQuality = function(_, inv) return inv == 20 and 1 or nil end,
      CursorHasItem = function() return false end,
      PickupBagFromSlot = function(inv) B.pickedBag = inv end,
      PutItemInBag = function(inv) B.putBag = inv end,
      ForeverLevelingBiS_API = {
        version = 4, UPGRADE_GAIN = 0.05,
        GetGain = function(link)
          if link == "item:500" then return 1.2 end
          if link == "item:700" then return -1 end
        end,
        ScoreItem = function(link) if link == "item:500" then return 11.2 end end,
        OnChanged = function(fn) B.flbisListener = fn end,
      },
    },
    C_Container = {
      GetContainerNumSlots = function(bag) return B.sizes[bag] or 0 end,
      GetContainerNumFreeSlots = function(bag) return (B.sizes[bag] or 0) - used(bag), 0 end,
      GetContainerItemInfo = function(bag, slot)
        B.reads[bag] = (B.reads[bag] or 0) + 1
        local it = at(bag, slot)
        if not it then return nil end
        local d = B.db[it.link]
        return { iconFileID = 134400 + (slot or 0), stackCount = it.count or 1, isLocked = it.locked or false, quality = d.q,
          hyperlink = it.link, hasNoValue = it.noValue or false, itemID = tonumber(it.link:match("%d+")), isReadable = false, isBound = false }
      end,
      GetContainerItemQuestInfo = function(bag, slot)
        local it = at(bag, slot)
        return { isQuestItem = it and it.quest or false, questID = nil, isActive = false }
      end,
      GetContainerItemCooldown = function(bag, slot)
        local it = at(bag, slot)
        if it and it.cd then return W.now, it.cd, 1 end
        return 0, 0, 0
      end,
      SortBags = function() B.sorted = (B.sorted or 0) + 1 end,
      SortBankBags = function() B.bankSorted = (B.bankSorted or 0) + 1 end,
      UseContainerItem = function(bag, slot) table.insert(B.used, { bag, slot }) end,
      ContainerIDToInventoryID = function(bag) return 19 + bag end,
    },
    C_Item = {
      GetItemInfo = function(link)
        local d = B.db[link]
        if not d then return nil end
        return d.name, link, d.q, d.ilvl, 1, d.type, d.sub, 20, d.loc, 134400, d.price or 0, d.class
      end,
      GetItemInfoInstant = function(link)
        local d = B.db[link]
        if not d then return nil end
        return tonumber(link:match("%d+")), d.type, d.sub, d.loc, 134400, d.class, 0
      end,
      GetCurrentItemLevel = function(loc)
        local it = at(loc.bag, loc.slot)
        return it and B.db[it.link].ilvl
      end,
      GetDetailedItemLevelInfo = function(link) return B.db[link] and B.db[link].ilvl end,
      GetItemQualityColor = function(q) local c = quality[q] or quality[1]; return c[1], c[2], c[3] end,
    },
    C_NewItems = {
      IsNewItem = function(bag, slot) local it = at(bag, slot); return it and it.new or false end,
      RemoveNewItem = function(bag, slot) local it = at(bag, slot); if it then it.new = false end end,
    },
  }
  -- Blizzard's bag functions, with its own open/closed state like the client's: the toggles call the
  -- open and close functions inside, and ToggleBag(0) calls ToggleBackpack. Installed once, before
  -- the addon hooks them.
  B.blizzard = {
    OpenBackpack = function() B.blizz = true end,
    CloseBackpack = function() B.blizz = false end,
    OpenBag = function() end,
    CloseBag = function() end,
    OpenAllBags = function() OpenBackpack(); for i = 1, 4 do OpenBag(i) end end,
    CloseAllBags = function() CloseBackpack(); for i = 1, 4 do CloseBag(i) end end,
    ToggleAllBags = function()
      if B.blizz then
        CloseBackpack()
        for i = 1, 4 do CloseBag(i) end
      else
        OpenBackpack()
        for i = 1, 4 do OpenBag(i) end
      end
    end,
    ToggleBackpack = function() if B.blizz then CloseBackpack() else OpenBackpack() end end,
    ToggleBag = function(id) if id == 0 then ToggleBackpack() end end,
  }
  return B
end

local function install(B)
  local saved = {}
  for group, fields in pairs(B.apis) do
    local target = group == "_G" and _G or _G[group]
    if not target then
      target = {}
      _G[group] = target
    end
    saved[group] = {}
    for k, v in pairs(fields) do
      saved[group][k] = { rawget(target, k) }
      target[k] = v
    end
  end
  return saved
end

local function restore(saved)
  for group, fields in pairs(saved) do
    local target = group == "_G" and _G or _G[group]
    for k, old in pairs(fields) do target[k] = old[1] end
  end
end

return {
  stubs = function(W)
    W.bagsWorld = world(W)
    install(W.bagsWorld)
    for k, v in pairs(W.bagsWorld.blizzard) do _G[k] = v end
    _G.ContainerFrameCombinedBags = W.new("Frame", UIParent, "ContainerFrameCombinedBags")
    for i = 2, 13 do _G["ContainerFrame" .. i] = W.new("Frame", UIParent, "ContainerFrame" .. i) end
    _G.BankFrame = _G.BankFrame or W.new("Frame", UIParent, "BankFrame")
    -- What the item button template brings: icon, count, cooldown and Blizzard's overlays.
    W.templates.ContainerFrameItemButtonTemplate = function(f)
      f.icon = f:CreateTexture(nil, "BORDER")
      f.Count = f:CreateFontString(nil, "ARTWORK")
      f.IconBorder = f:CreateTexture(nil, "OVERLAY")
      f.JunkIcon = f:CreateTexture(nil, "OVERLAY")
      f.IconQuestTexture = f:CreateTexture(nil, "OVERLAY")
      f.NewItemTexture = f:CreateTexture(nil, "OVERLAY")
      f.Cooldown = CreateFrame("Cooldown", nil, f)
      f.SetHasItem = function(self, tex) self.hasItem = tex ~= nil end
    end
  end,

  run = function(t)
    local W, E = t.W, t.E
    local B = W.bagsWorld
    local saved = install(B)
    local M = E.modules.bags
    t.ok(M and M.running, "bags module runs")
    local L = t.ns.bags -- the bag files' shared helpers and windows
    local bags, bank = L.bags, L.bank

    local function btn(w, bag, slot) return w.holders[bag] and w.holders[bag].buttons[slot] end
    local function shown(w)
      local n = 0
      for _, h in pairs(w.holders) do
        for _, b in pairs(h.buttons) do if b:IsShown() then n = n + 1 end end
      end
      return n
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    local function border(b) return b.bg.edges[1].color end
    local function click(b) b.scripts.OnClick(b, "LeftButton") end
    local function frame() W.tick(0.05) end -- a new frame, so GetTime moves on
    -- Item data refreshes are batched a little after the event.
    local function settle() W.tick(0.2) end

    -- Mover and Blizzard's frames
    local mover = E.movers.Bags
    t.ok(mover, "Bags mover exists")
    t.eq(mover:GetPoint(1), "RIGHT", "Bags mover at the right")
    t.eq(select(4, mover:GetPoint(1)), -24, "Bags mover x")
    t.eq(select(5, mover:GetPoint(1)), 40, "Bags mover y")
    t.eq(bags.frame:GetPoint(1), "RIGHT", "bag window follows its mover")
    t.ok(E.movers.Bank, "Bank mover exists")
    t.eq(ContainerFrame1:GetParent(), E.hidden, "ContainerFrame1 hidden")
    t.eq(ContainerFrame13:GetParent(), E.hidden, "every container frame hidden")
    t.eq(ContainerFrameCombinedBags:GetParent(), E.hidden, "combined bag frame hidden")
    t.ok(not ContainerFrame1:IsShown(), "Blizzard's backpack not shown")
    t.ok(B.flbisListener, "listens to Forever Leveling BiS changes")

    -- The combined bag: backpack 16 + bags 10, 10, (empty slot), 14 + keyring 4
    t.ok(not bags.frame:IsShown(), "bags start closed")
    t.eq(shown(bags), 54, "combined bag slot count")
    t.eq(bags.frame:GetWidth(), 12 * 34 + 11 * 3 + 20, "width from columns, size and spacing")

    -- The B key and bag buttons
    ToggleAllBags()
    t.ok(bags.frame:IsShown(), "ToggleAllBags opens wai's bags")
    t.ok(not ContainerFrame1:IsVisible(), "Blizzard's bag stays invisible")
    frame()
    ToggleAllBags()
    t.ok(not bags.frame:IsShown(), "ToggleAllBags closes them")
    frame()
    ToggleBackpack()
    t.ok(bags.frame:IsShown(), "ToggleBackpack opens")
    frame()
    click(bags.close)
    t.ok(not bags.frame:IsShown(), "× closes")
    frame()
    ToggleAllBags() -- Blizzard still thinks its bags are open and closes them
    t.ok(bags.frame:IsShown(), "the next key press opens again after ×")
    frame()
    ToggleAllBags()
    t.ok(not bags.frame:IsShown(), "and the next closes")
    frame()
    ToggleBag(0)
    t.ok(bags.frame:IsShown(), "ToggleBag(0) opens once (nested toggle ignored)")
    frame()
    ToggleBag(0)
    t.ok(not bags.frame:IsShown(), "ToggleBag(0) closes")
    frame()
    ToggleBag(3)
    t.ok(not bags.frame:IsShown(), "an empty bag slot opens nothing")
    OpenAllBags()
    t.ok(bags.frame:IsShown(), "OpenAllBags opens (merchant, mail, trade)")
    CloseAllBags()
    t.ok(not bags.frame:IsShown(), "CloseAllBags closes")
    frame()
    t.ok(UISpecialFrames[1] == "WaiBags" or table.concat(UISpecialFrames, ","):find("WaiBags"), "Escape closes the bags")

    OpenAllBags()
    -- Header: free slots (keyring not counted) and gold
    t.ok(#W.texts("^42 free of 50$") == 1, "free of total: " .. tostring(bags.free:GetText()))
    t.ok(#W.texts("14g") >= 1 and bags.money:GetText():find("14g"), "gold in the header")
    t.ok(bags.money:GetText():find("32s"), "silver in the header")

    -- Quality borders and item levels
    local sword, bread, junk, token, letter = btn(bags, 0, 1), btn(bags, 0, 2), btn(bags, 0, 3), btn(bags, 0, 4), btn(bags, 0, 5)
    local bracers, cloth, cap = btn(bags, 1, 1), btn(bags, 1, 2), btn(bags, 2, 1)
    local empty = btn(bags, 0, 9)
    t.ok(near(border(sword)[1], 0.64) and near(border(sword)[3], 0.93), "epic border")
    t.ok(near(border(bracers)[2], 1) and near(border(bracers)[1], 0.12), "uncommon border")
    t.ok(near(border(cap)[1], E.C.lineStrong[1]), "white items keep a muted border")
    t.ok(near(border(junk)[1], E.C.lineStrong[1]), "grey items keep a muted border")
    t.ok(near(border(empty)[1], E.C.line[1]), "empty slots are plain")
    t.eq(sword.level:GetText(), "42", "item level on gear")
    t.ok(sword.level:IsShown(), "item level shown")
    t.eq(bracers.level:GetText(), "30", "item level on armour")
    t.ok(not bread.level:IsShown(), "no item level on food")
    t.eq(bread.count:GetText(), "20", "stack count")
    t.ok(not sword.count:IsShown(), "no count on a single item")
    t.eq(sword.waiIcon:GetTexture(), 134401, "icon drawn")
    t.ok(sword.hasItem, "the template knows it holds an item")
    t.eq(sword:GetID(), 1, "slot ID on the button")
    t.eq(sword:GetParent():GetID(), 0, "bag ID on the button's parent (the template's GetBagID)")
    t.eq(btn(bags, -2, 1):GetParent():GetID(), -2, "keyring slots have the keyring's bag ID")

    -- Markers: junk, quest, new, cooldown, locked
    t.ok(junk.junk:IsShown(), "junk coin on a grey item")
    t.ok(not token.junk:IsShown(), "no coin when a merchant won't buy it")
    t.ok(not sword.junk:IsShown(), "no coin on an epic")
    t.ok(letter.quest:IsShown(), "quest marker")
    t.ok(near(border(letter)[1], E.C.goldSoft[1]), "quest items get a gold border")
    t.ok(not sword.quest:IsShown(), "no quest marker on gear")
    t.ok(bracers.glow:IsShown(), "new item glows")
    t.ok(not sword.glow:IsShown(), "old items don't")
    bracers.scripts.OnEnter(bracers)
    t.ok(not bracers.glow:IsShown(), "pointing at it clears the glow")
    t.eq(B.items[1][1].new, false, "and tells the game it's been seen")
    t.ok(bread.cd.cooldown and bread.cd.cooldown[2] == 30, "cooldown swirl")
    t.ok(not sword.cd.cooldown, "no swirl without a cooldown")
    t.eq(cloth.waiIcon:GetAlpha(), 0.45, "locked items dim")
    t.eq(sword.waiIcon:GetAlpha(), 1, "others don't")
    B.items[1][2].locked = false
    W.fire("ITEM_LOCK_CHANGED", 1, 2)
    t.eq(cloth.waiIcon:GetAlpha(), 1, "unlocking redraws that slot")

    -- Search: by name, by type, cleared
    local edit = bags.search.edit
    edit:SetText("bread")
    t.eq(bread:GetAlpha(), 1, "match stays bright")
    t.ok(sword:GetAlpha() < 1, "non-match dims")
    t.ok(empty:GetAlpha() < 1, "empty slots dim while searching")
    edit:SetText("Armor")
    t.eq(bracers:GetAlpha(), 1, "type search: armour")
    t.eq(cap:GetAlpha(), 1, "type search: another armour")
    t.ok(bread:GetAlpha() < 1, "type search dims food")
    edit:SetText("head")
    t.eq(cap:GetAlpha(), 1, "slot search")
    edit:SetText("")
    t.eq(sword:GetAlpha(), 1, "clearing the search restores every slot")
    t.eq(empty:GetAlpha(), 1, "including empty ones")

    -- Junk option
    t.ok(E.set("bags.junk", false), "junk marker off")
    t.ok(not junk.junk:IsShown(), "junk coin hidden")
    E.set("bags.junk", true)
    t.ok(junk.junk:IsShown(), "junk coin back")

    -- Forever Leveling BiS: nothing while it isn't loaded, an arrow and the gain once it is
    t.ok(not bracers.arrow:IsShown(), "no upgrade arrow without the addon")
    W.addons = W.addons or {}
    W.addons.ForeverLevelingBiS = true
    B.flbisListener()
    settle()
    t.ok(bracers.arrow:IsShown(), "upgrade arrow from FLBiS")
    t.eq(bracers.gain:GetText(), "+12%", "upgrade gain as a percent")
    t.ok(not cap.arrow:IsShown(), "no arrow on a downgrade")
    t.ok(not bread.arrow:IsShown(), "no arrow on food")
    t.ok(E.set("bags.upgrades", false), "upgrade arrows off")
    t.ok(not bracers.arrow:IsShown(), "arrow hidden when off")
    E.set("bags.upgrades", true)
    local api = ForeverLevelingBiS_API
    ForeverLevelingBiS_API = { version = 4, GetGain = function() error("broken") end }
    E.update(M)
    t.ok(not bracers.arrow:IsShown(), "a broken API shows nothing")
    ForeverLevelingBiS_API = api
    W.addons.ForeverLevelingBiS = nil
    E.update(M)
    t.ok(not bracers.arrow:IsShown(), "arrow gone when the addon is")

    -- Only changed bags are read again
    B.reads = {}
    W.fire("BAG_UPDATE", 2)
    W.fire("BAG_UPDATE_DELAYED")
    t.eq(B.reads[2], 10, "bag 2 redrawn")
    t.eq(B.reads[0], nil, "backpack not re-read")
    t.eq(B.reads[1], nil, "bag 1 not re-read")
    -- A new bag re-lays out
    B.sizes[3] = 8
    W.fire("BAG_UPDATE", 3)
    W.fire("BAG_UPDATE_DELAYED")
    t.eq(shown(bags), 62, "new bag adds its slots")
    B.sizes[3] = 0
    W.fire("BAG_UPDATE", 3)
    W.fire("BAG_UPDATE_DELAYED")
    t.eq(shown(bags), 54, "removed bag drops them")
    local pooled = bags.holders[3].buttons[1]
    B.sizes[3] = 8
    W.fire("BAG_UPDATE", 3)
    W.fire("BAG_UPDATE_DELAYED")
    t.eq(bags.holders[3].buttons[1], pooled, "buttons are pooled")
    B.sizes[3] = 0
    W.fire("BAG_UPDATE", 3)
    W.fire("BAG_UPDATE_DELAYED")

    -- Sort and bag slots
    t.ok(bags.sort, "sort button when the game can sort")
    click(bags.sort)
    t.eq(B.sorted, 1, "Sort asks the game to sort")
    local height = bags.frame:GetHeight()
    click(bags.slotsButton)
    t.ok(bags.strip:IsShown(), "bag slots shown")
    t.eq(#bags.strip.slots, 4, "four equipped bag slots")
    t.eq(bags.frame:GetHeight(), height + 36, "window grows for the bag slots")
    t.eq(bags.strip.slots[1].icon:GetTexture(), 133628, "equipped bag's icon")
    click(bags.strip.slots[1])
    t.eq(B.pickedBag, 20, "clicking a bag slot picks the bag up")
    bags.strip.slots[2].scripts.OnEnter(bags.strip.slots[2])
    t.ok(btn(bags, 0, 1):GetAlpha() < 1 and btn(bags, 2, 1):GetAlpha() == 1, "pointing at a bag lights up its items")
    bags.strip.slots[2].scripts.OnLeave(bags.strip.slots[2])
    t.eq(btn(bags, 0, 1):GetAlpha(), 1, "and leaving restores them")
    click(bags.slotsButton)
    t.eq(bags.frame:GetHeight(), height, "and shrinks back")

    -- Merchant: Sell junk and Repair only on click
    B.canRepair, B.repairCost = true, 32000
    W.fire("MERCHANT_SHOW")
    OpenAllBags()
    W.fire("BAG_UPDATE", 0)
    W.fire("BAG_UPDATE_DELAYED")
    t.ok(bags.foot:IsShown(), "merchant buttons shown")
    t.eq(#B.used, 0, "nothing sold without a click")
    t.eq(B.repaired, nil, "nothing repaired without a click")
    t.ok(#W.texts("^Sell junk · ") == 1, "Sell junk shows the value")
    t.ok(#W.texts("45c") == 1, "three fangs at 15c each")
    t.ok(#W.texts("^Repair · ") == 1, "Repair shows the cost")
    t.ok(#W.texts("3g") >= 1, "repair cost in gold")
    click(bags.sell)
    t.eq(#B.used, 1, "one grey item sold")
    t.ok(B.used[1][1] == 0 and B.used[1][2] == 3, "the grey with a value, not the worthless one")
    C_MerchantFrame = C_MerchantFrame or {}
    C_MerchantFrame.SellAllJunkItems = function() B.sellAll = (B.sellAll or 0) + 1 end
    click(bags.sell)
    t.eq(B.sellAll, 1, "the game's own junk sale when it has one")
    t.eq(#B.used, 1, "and no item by item selling then")
    C_MerchantFrame.SellAllJunkItems = nil
    click(bags.fix)
    t.eq(B.repaired, 1, "Repair on click")
    B.repairCost = 0
    bags:Header()
    t.ok(bags.fix.disabled, "nothing to repair: disabled")
    click(bags.fix)
    t.eq(B.repaired, 1, "and a disabled Repair does nothing")
    W.fire("MERCHANT_CLOSED")
    t.ok(not bags.foot:IsShown(), "merchant buttons hidden after")
    L.sellJunk()
    t.eq(#B.used, 1, "no selling away from a merchant")
    CloseAllBags()
    frame()

    -- Options re-apply
    t.ok(E.set("bags.columns", 10), "columns")
    t.eq(bags.frame:GetWidth(), 10 * 34 + 9 * 3 + 20, "width follows columns")
    t.eq(select(4, btn(bags, 0, 11):GetPoint(1)), 0, "11th slot starts the second row")
    t.ok(E.set("bags.size", 30), "size")
    t.eq(sword:GetWidth(), 30, "slot size")
    t.ok(E.set("bags.spacing", 0), "spacing")
    t.eq(select(4, btn(bags, 0, 2):GetPoint(1)), 30, "spacing applied")
    local combined = bags.frame:GetHeight()
    t.ok(E.set("bags.layout", "separate"), "separate bags")
    t.ok(bags.frame:GetHeight() > combined, "separate bags take more rows")
    t.eq(select(4, btn(bags, 1, 1):GetPoint(1)), 0, "each bag starts its own row")
    t.ok(not E.set("bags.layout", "stacked"), "unknown layout refused")
    E.set("bags.layout", "combined")
    t.ok(E.set("bags.reverse", true), "reverse")
    t.eq(select(4, btn(bags, -2, 4):GetPoint(1)), 0, "last slot first")
    t.eq(select(5, btn(bags, -2, 4):GetPoint(1)), 0, "at the top")
    E.set("bags.reverse", false)
    t.eq(select(5, btn(bags, 0, 1):GetPoint(1)), 0, "backpack first again")
    OpenAllBags()
    t.ok(E.set("bags.itemLevelMin", 10), "item level threshold")
    t.ok(not cap.level:IsShown(), "below the threshold: hidden")
    t.ok(sword.level:IsShown(), "above it: shown")
    t.ok(E.set("bags.itemLevel", false), "item level off")
    t.ok(not sword.level:IsShown(), "item levels hidden")
    t.ok(E.set("bags.qualityBorders", false), "quality borders off")
    t.ok(near(border(sword)[1], E.C.lineStrong[1]), "plain border when off")
    t.ok(E.set("bags.newGlow", false), "new glow off")
    t.ok(not E.set("bags.columns", 99), "out of range refused")
    -- Back to the defaults one by one (a whole-profile reset re-applies every part of the UI).
    for key, value in pairs(E.defaults.bags) do t.ok(E.set("bags." .. key, value), "reset " .. key) end
    t.eq(sword.level:GetText(), "42", "reset brings item levels back")
    t.ok(near(border(sword)[1], 0.64), "and quality borders")
    t.eq(bags.frame:GetWidth(), 12 * 34 + 11 * 3 + 20, "and the width")
    CloseAllBags()
    frame()

    -- Bank
    t.ok(not bank.frame:IsShown(), "bank closed away from it")
    W.fire("BANKFRAME_OPENED")
    t.ok(bank.frame:IsShown(), "bank window on BANKFRAME_OPENED")
    t.ok(bags.frame:IsShown(), "bags open with it")
    t.eq(shown(bank), 24 + 12, "bank slots plus bank bags")
    t.ok(BankFrame:IsShown(), "Blizzard's bank panel stays shown (keeps the bank open)")
    t.ok(BankFrame:GetParent() ~= UIParent, "but tucked away")
    t.eq(btn(bank, -1, 1):GetParent():GetID(), -1, "bank slots carry the bank's ID")
    t.eq(btn(bank, -1, 1).level:GetText(), "50", "bank items are styled too")
    t.ok(bank.title:IsVisible() and bank.title:GetText() == "Bank", "bank title")
    t.ok(#W.texts("^Buy bag slot · ") == 1, "purchase-slot button")
    click(bank.buy)
    t.eq(B.popup, "CONFIRM_BUY_BANK_SLOT", "buying asks the game to confirm")
    click(bank.sort)
    t.eq(B.bankSorted, 1, "bank sort")
    click(bank.close)
    t.eq(B.bankClosed, 1, "closing wai's bank ends the visit")
    W.fire("BANKFRAME_CLOSED")
    t.ok(not bank.frame:IsShown(), "bank hidden")
    W.fire("BANKFRAME_OPENED")
    W.fire("BANKFRAME_CLOSED")
    t.ok(not bank.frame:IsShown(), "walking away closes the bank window")
    t.eq(B.bankClosed, 1, "without asking the game to close it again")
    OpenBag(5)
    t.ok(not bank.frame:IsShown(), "bank bags don't open away from the bank")

    -- Hand the world back
    CloseAllBags()
    bags.frame:Hide()
    bank.frame:Hide()
    restore(saved)
  end,
}
