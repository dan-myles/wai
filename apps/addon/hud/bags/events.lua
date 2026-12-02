-- Wires the bag and bank windows to the client: hides Blizzard's container frames, follows the bag
-- API (B key, bag buttons, merchant/mail/bank opening bags), redraws only the bags that changed,
-- keeps the bank interaction alive under wai's bank window, and builds the merchant footer.
-- Selling and repairing only ever happen on the player's click.

local _, ns = ...
local E = ns.E
local T = E.T
local M = E.modules.bags
local B = ns.bags
local guard = ns.core.guard

local bags, bank

-- Opening and closing ---------------------------------------------------------------------------
-- Blizzard's container frames still open and close inside the hidden parent (EnhanceQoLBags does
-- the same), and Blizzard's toggles call OpenBag/CloseBag themselves. So: open and close hooks
-- follow Blizzard; a toggle hook flips the window only when nothing else moved it during this call
-- (GetTime() is constant within a frame). That flips it on every key press even when Blizzard's
-- idea of "open" and ours drift apart (the window closed with its ×).
local moved = -1

local function open(w)
    if w.frame:IsShown() or (w == bank and not B.atBank) then return end
    w.frame:Show()
    moved = GetTime()
end

local function close(w)
    if not w.frame:IsShown() then return end
    w.frame:Hide()
    moved = GetTime()
end

local function toggle(w)
    local now = GetTime()
    if moved == now then return end
    if w.frame:IsShown() then close(w) else open(w) end
    moved = now
end

function B.open() open(bags) end
function B.close() close(bags) end
function B.toggle() toggle(bags) end

-- Bank bag IDs belong to the bank window, which follows BANKFRAME_OPENED/CLOSED instead.
local HOOKS = {
    OpenBag = function(id) if not B.isBank(id) then open(bags) end end,
    OpenBackpack = function() open(bags) end,
    OpenAllBags = function() open(bags) end,
    CloseBag = function(id) if not B.isBank(id) then close(bags) end end,
    CloseBackpack = function() close(bags) end,
    CloseAllBags = function() close(bags) end,
    ToggleBag = function(id)
        if B.isBank(id) then return end
        -- An empty bag slot's button does nothing (ElvUI's rule).
        if id ~= B.BACKPACK and id ~= B.KEYRING and B.slots(id) == 0 then return end
        toggle(bags)
    end,
    ToggleBackpack = function() toggle(bags) end,
    ToggleAllBags = function() toggle(bags) end,
    ToggleKeyRing = function() toggle(bags) end,
}

local function hook()
    for name, fn in pairs(HOOKS) do
        if type(_G[name]) == "function" then hooksecurefunc(name, guard(fn)) end
    end
end

local function hideBlizzard()
    -- Keep their events: Blizzard's own open/closed bookkeeping still runs in the hidden parent.
    for i = 1, NUM_CONTAINER_FRAMES or 13 do E.kill(_G["ContainerFrame" .. i], true) end
    E.kill(_G.ContainerFrameCombinedBags, true)
end

-- Bank ------------------------------------------------------------------------------------------------
-- Blizzard's bank panel must stay shown or the bank closes (its OnHide calls CloseBankFrame), so it
-- moves into a frame scaled to nothing, as Bagnon does (BagBrother uiOverrides.lua, "Tiny").
local tiny
local function tuck()
    local f = _G.BankFrame
    if not f then return end
    if not tiny then
        tiny = CreateFrame("Frame", nil, UIParent)
        tiny:SetScale(0.001)
        tiny:SetAlpha(0)
        tiny:SetSize(1, 1)
        tiny:SetPoint("BOTTOMLEFT")
    end
    if f:GetParent() ~= tiny then pcall(f.SetParent, f, tiny) end
end

local function closeBank()
    local f = (C_Bank and C_Bank.CloseBankFrame) or CloseBankFrame
    if f then pcall(f) end
end

-- Buying a bank bag slot: Blizzard's own purchase button sits invisibly over ours when it exists
-- (Bagnon's proxy), so the purchase runs in Blizzard's code; otherwise its confirmation popup.
local function buySlot()
    if not B.atBank then return end
    if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.CONFIRM_BUY_BANK_SLOT then
        StaticPopup_Show("CONFIRM_BUY_BANK_SLOT")
    elseif PurchaseSlot then
        PurchaseSlot()
    end
end

local function slotCost()
    if not (B.atBank and GetNumBankSlots and GetBankSlotCost) then return nil end
    local ok, n, full = pcall(GetNumBankSlots)
    n, full = ok and B.plain(n), ok and B.plain(full)
    if type(n) ~= "number" or full then return nil end
    local ok2, cost = pcall(GetBankSlotCost, n)
    cost = ok2 and B.plain(cost)
    return type(cost) == "number" and cost or nil
end

local function bankFooter(w)
    local cost = slotCost()
    local show = cost ~= nil
    if show then
        if not w.buy then
            w.buy = T.button(w.foot, "outline", "Buy bag slot", { height = 24, size = 11, onClick = buySlot })
            w.buy:SetPoint("LEFT")
            local proxy = _G.BankFramePurchaseButton
            if proxy and not InCombatLockdown() then
                pcall(function()
                    proxy:SetParent(w.buy)
                    proxy:ClearAllPoints()
                    proxy:SetAllPoints(w.buy)
                    proxy:SetAlpha(0)
                    proxy:SetFrameLevel(w.buy:GetFrameLevel() + 2)
                end)
            end
        end
        B.relabel(w.buy, "Buy bag slot · " .. B.money(cost))
    end
    if w.foot:IsShown() ~= show then
        w.foot:SetShown(show)
        w:Size()
    end
end

-- Merchant --------------------------------------------------------------------------------------------

-- Grey items a merchant buys: list of { bag, slot, locked }, and their total value in copper.
function B.junk()
    local list, value = {}, 0
    for _, bag in ipairs(B.bagIDs()) do
        if bag ~= B.KEYRING then
            for slot = 1, B.slots(bag) do
                local info = B.info(bag, slot)
                if info and B.plain(info.quality) == 0 and not B.plain(info.hasNoValue) then
                    local item = B.item(info.hyperlink)
                    local price = item and B.plain(item.price) or 0
                    local count = B.plain(info.stackCount) or 1
                    list[#list + 1] = { bag = bag, slot = slot, locked = B.plain(info.isLocked) }
                    value = value + (type(price) == "number" and price or 0) * count
                end
            end
        end
    end
    return list, value
end

-- Only from the Sell junk button: the game's own junk sale when it has one, else each grey item.
function B.sellJunk()
    if not B.merchant then return end
    local api = C_MerchantFrame
    if api and api.SellAllJunkItems and (not api.IsSellAllJunkEnabled or api.IsSellAllJunkEnabled()) then
        pcall(api.SellAllJunkItems)
        return
    end
    local use = (C_Container and C_Container.UseContainerItem) or UseContainerItem
    if not use then return end
    for _, j in ipairs(B.junk()) do
        if not j.locked then use(j.bag, j.slot) end
    end
end

-- Copper to repair everything here, or nil when this merchant can't repair.
function B.repairCost()
    if not (CanMerchantRepair and GetRepairAllCost) then return nil end
    local ok, can = pcall(CanMerchantRepair)
    if not (ok and B.plain(can)) then return nil end
    local ok2, cost = pcall(GetRepairAllCost)
    cost = ok2 and B.plain(cost)
    return type(cost) == "number" and cost or 0
end

function B.repair()
    if not (B.merchant and RepairAllItems) then return end
    if (B.repairCost() or 0) > 0 then RepairAllItems() end
end

local function hoverHint(b, title, text)
    b:SetScript("OnEnter", function(self)
        self.Paint(true)
        T.tooltip(self, title, text)
    end)
    b:SetScript("OnLeave", function(self)
        self.Paint(false)
        GameTooltip:Hide()
    end)
end

local function merchantFooter(w)
    local show = B.merchant and true or false
    if show then
        if not w.sell then
            w.sell = T.button(w.foot, "outline", "Sell junk", { height = 24, size = 11, onClick = B.sellJunk })
            w.sell:SetPoint("LEFT")
            hoverHint(w.sell, "Sell junk", "Sell every grey item to this merchant.")
            w.fix = T.button(w.foot, "outline", "Repair", { height = 24, size = 11, onClick = B.repair })
            w.fix:SetPoint("LEFT", w.sell, "RIGHT", 6, 0)
            hoverHint(w.fix, "Repair", "Repair all your gear with your own gold.")
        end
        local junk, value = B.junk()
        B.relabel(w.sell, #junk > 0 and ("Sell junk · " .. B.money(value)) or "No junk")
        w.sell:SetDisabled(#junk == 0)
        local cost = B.repairCost()
        w.fix:SetShown(cost ~= nil)
        if cost then
            B.relabel(w.fix, cost > 0 and ("Repair · " .. B.money(cost)) or "Nothing to repair")
            w.fix:SetDisabled(cost <= 0)
        end
    end
    if w.foot:IsShown() ~= show then
        w.foot:SetShown(show)
        w:Size()
    end
end

-- Updates ------------------------------------------------------------------------------------------------

local function windowOf(bag)
    if type(bag) ~= "number" then return nil end
    return B.isBank(bag) and bank or bags
end

-- BAG_UPDATE names bags; BAG_UPDATE_DELAYED redraws just those (or re-lays out when a bag's size
-- changed). Hidden windows only remember to redraw when they next open.
local function flush()
    for _, w in ipairs({ bags, bank }) do
        if next(w.dirty) then
            if not w.frame:IsShown() then
                w.stale = true
            else
                local resized = false
                for bag in pairs(w.dirty) do
                    if B.slots(bag) ~= (w.counts[bag] or 0) then resized = true end
                end
                if resized then
                    w:Layout()
                else
                    for bag in pairs(w.dirty) do w:Refresh(bag) end
                    w:Header()
                end
            end
            wipe(w.dirty)
        end
    end
end

-- Many events at once (item data arriving, quest log churn) redraw once, shortly after.
local pending, relayout
function B.soon(again)
    relayout = relayout or again
    if pending then return end
    pending = true
    C_Timer.After(0.15, guard(function()
        pending = false
        local full = relayout
        relayout = nil
        for _, w in ipairs({ bags, bank }) do
            if full then
                w:Layout()
            elseif w.frame:IsShown() then
                w:Refresh()
                w:Header()
            else
                w.stale = true
            end
        end
    end))
end

local flbisHooked
local function listenFLBiS()
    local api = _G.ForeverLevelingBiS_API
    if flbisHooked or type(api) ~= "table" or type(api.OnChanged) ~= "function" then return end
    flbisHooked = true
    pcall(api.OnChanged, guard(function() B.soon() end))
end

local function listen()
    E.on("BAG_UPDATE", function(_, bag)
        local w = windowOf(bag)
        if w then w.dirty[bag] = true end
    end)
    E.on("BAG_UPDATE_DELAYED", flush)
    E.on("ITEM_LOCK_CHANGED", function(_, bag, slot)
        if slot == nil then return end -- an equipped item
        local w = windowOf(bag)
        local h = w and w.holders[bag]
        local b = h and h.buttons[slot]
        if b and b:IsShown() and w.frame:IsShown() then B.paint(b) end
    end)
    E.on("BAG_UPDATE_COOLDOWN", function()
        for _, w in ipairs({ bags, bank }) do
            if w.frame:IsShown() then w:Cooldowns() end
        end
    end)
    for _, event in ipairs({ "BAG_NEW_ITEMS_UPDATED", "GET_ITEM_INFO_RECEIVED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP" }) do
        E.on(event, function() B.soon() end)
    end
    for _, event in ipairs({ "BAG_CONTAINER_UPDATE", "PLAYERBANKBAGSLOTS_CHANGED" }) do
        E.on(event, function() B.soon(true) end)
    end
    E.on("PLAYERBANKSLOTS_CHANGED", function()
        bank.dirty[B.BANK] = true
        flush()
    end)
    E.on("PLAYER_MONEY", function()
        if bags.frame:IsShown() then bags:Header() end
        if bank.frame:IsShown() then bank:Header() end
    end)
    E.on("MERCHANT_SHOW", function()
        B.merchant = true
        bags:Header()
    end)
    E.on("MERCHANT_CLOSED", function()
        B.merchant = false
        bags:Header()
    end)
    E.on("UPDATE_INVENTORY_DURABILITY", function()
        if B.merchant then bags:Header() end
    end)
    E.on("BANKFRAME_OPENED", function()
        B.atBank = true
        tuck()
        bank.stale = true
        open(bank)
        open(bags)
    end)
    E.on("BANKFRAME_CLOSED", function()
        B.atBank = false
        bank.frame:Hide()
    end)
    E.on("ADDON_LOADED", function(_, name)
        if name ~= "ForeverLevelingBiS" then return end
        listenFLBiS()
        B.soon()
    end)
end

-- Module -------------------------------------------------------------------------------------------------

function M:Initialize()
    bags, bank = B.window("bags"), B.window("bank")
    B.bags, B.bank = bags, bank
    bags.dirty, bank.dirty = {}, {}
    bags.footer, bank.footer = merchantFooter, bankFooter
    -- Closing wai's bank window ends the bank visit, like closing Blizzard's would.
    bank.onHide = function() if B.atBank then closeBank() end end
    E.mover(bags.frame, "Bags", "Bags", { "RIGHT", "RIGHT", -24, 40 })
    E.mover(bank.frame, "Bank", "Bank", { "LEFT", "LEFT", 24, 40 })
    hideBlizzard()
    hook()
    listen()
    listenFLBiS()
    self:Update()
end

function M:Update()
    if not bags then return end
    bags:Layout()
    bank:Layout()
end
