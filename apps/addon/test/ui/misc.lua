-- Loot window, loot rolls, AFK screen, error filter, raid tools and Blizzard frame movers.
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

    -- Rolls
    W.rolls, W.rolled, W.rollLeft = {}, {}, 60000
    _G.GetLootRollItemInfo = function(id)
      local r = W.rolls[id]
      if r then return r.texture, r.name, 1, r.quality or 3, false, r.need ~= false, r.greed ~= false, r.de or false end
    end
    _G.GetLootRollTimeLeft = function() return W.rollLeft end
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
    for _, name in ipairs({ "Loot", "LootRoll", "Errors", "RaidUtility", "MirrorTimers", "Durability", "VehicleSeats",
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

    -- Loot window
    W.loot = {
      { texture = 133345, name = "Thistlefur Ring", quality = 3 },
      { texture = 133970, name = "Thick Furbolg Hide", count = 5, quality = 1 },
      { texture = 133784, name = "12 Silver", quality = 0 },
    }
    W.fire("LOOT_OPENED", false, false)
    local loot = _G.WaiLootFrame
    t.ok(loot:IsShown(), "loot window opens")
    t.eq(#W.texts("^Thistlefur Ring$"), 1, "item row")
    t.eq(#W.texts("^5$"), 1, "stack count")
    t.eq(loot:GetPoint(1), "TOPLEFT", "at the cursor")
    t.eq(select(2, loot:GetPoint(1)), UIParent, "cursor position")
    local hide = find(loot, function(c) return c.slot == 2 end)
    click(hide)
    t.eq(W.looted[1], 2, "click loots that slot")
    t.eq(#W.looted, 1, "nothing looted on its own")
    W.fire("LOOT_SLOT_CLEARED", 2)
    t.eq(#W.texts("Thick Furbolg Hide"), 0, "cleared row gone")
    t.eq(#W.texts("12 Silver"), 1, "others stay")
    W.fire("LOOT_CLOSED")
    t.ok(not loot:IsShown(), "closes with loot")
    t.eq(W.lootClosed, 0, "LOOT_CLOSED doesn't close loot again")
    E.set("misc.lootCursor", false)
    W.fire("LOOT_OPENED", false, false)
    t.eq(select(2, loot:GetPoint(1)), _G.WaiLootHolder, "at its mover")
    loot:Hide()
    t.eq(W.lootClosed, 1, "closing the window ends looting")
    E.set("misc.lootCursor", true)

    -- Loot rolls
    W.rolls[7] = { texture = 135274, name = "Furbolg Medicine Pouch", need = true, greed = true }
    W.fire("START_LOOT_ROLL", 7, 60000)
    local roll = _G.WaiLootRoll1
    t.ok(roll:IsShown(), "roll card")
    t.eq(#W.texts("Furbolg Medicine Pouch"), 1, "item name")
    t.ok(not roll.de:IsShown(), "no disenchant roll here")
    t.ok(#W.rolled == 0, "no roll until a click")
    click(roll.need)
    t.eq(W.rolled[1][1], 7, "rolled on that item")
    t.eq(W.rolled[1][2], 1, "need")
    t.ok(roll.greed.disabled, "one roll per item")
    click(roll.pass)
    t.eq(#W.rolled, 1, "no second roll")
    W.fire("CANCEL_LOOT_ROLL", 7)
    t.ok(not roll:IsShown(), "card closes")
    W.rolls[8] = { texture = 135274, name = "Ring", need = false, de = true }
    W.fire("START_LOOT_ROLL", 8, 60000)
    t.ok(roll.need.disabled, "need off when you can't")
    t.ok(roll.de:IsShown(), "disenchant when offered")
    click(roll.greed)
    t.eq(W.rolled[2][2], 2, "greed")
    W.rollLeft = 30000
    W.tick(0.2)
    t.eq(roll.bar:GetValue(), 30000, "timer bar")
    W.rollLeft = 0
    W.tick(0.2)
    t.ok(not roll:IsShown(), "closes when time's up")
    W.rollLeft = 60000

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
    _G.WaiUIOptions:Hide()
  end,
}
