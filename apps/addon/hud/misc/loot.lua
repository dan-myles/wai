-- No loot window. Blizzard's LootFrame is gone; loot shows in the feed (feed.lua) as it reaches the
-- bags. Taking loot stays the game's and the player's: the client's own Auto Loot setting
-- (`autoLootDefault`, flipped only from the misc page's banner, misc.lua) empties a corpse by itself,
-- and nothing here ever loots on its own.
--
-- What auto loot can't take (bags full, bind-on-pickup, loot that isn't yours yet) or everything,
-- when auto loot is off or Shift flips it, waits in the loot prompt: a small slate strip over the
-- feed (at its foot; the feed's lines rise above it) with one icon per slot. A click on a slot is the player's click and loots that slot. Esc or
-- the x closes it, which ends looting like Blizzard's window. Bind-on-pickup confirmations stay
-- Blizzard's popup (UIParent handles LOOT_BIND_CONFIRM).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

local SLOT, GAP, PAD, HEAD, PER = 34, 6, 8, 20, 6
-- How long auto loot gets to empty a corpse before what's left is offered.
local SETTLE = 0.4
local frame
local slots = {}
local cleared = {}
local open, closing

local function button(i)
    if slots[i] then return slots[i] end
    local b = E.icon(frame, SLOT, { button = true })
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.timer:Hide()
    E.depth(b)
    E.hover(b)
    b.upgrade = ns.gear.mark(b, { size = 10, text = 9 })
    b:SetScript("OnClick", ns.core.guard(function(self)
        local link = GetLootSlotLink and GetLootSlotLink(self.slot)
        if link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick and HandleModifiedItemClick(link) then return end
        LootSlot(self.slot)
    end))
    b:SetScript("OnEnter", ns.core.guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if not (LootSlotHasItem and LootSlotHasItem(self.slot) and pcall(GameTooltip.SetLootItem, GameTooltip, self.slot)) then
            GameTooltip:SetText(self.label or "")
        end
        GameTooltip:Show()
    end))
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    slots[i] = b
    return b
end

-- One slot per loot slot still holding something; returns how many.
local function fill()
    local shown = 0
    for slot = 1, GetNumLootItems() or 0 do
        local texture, name, count, _, q, locked = GetLootSlotInfo(slot)
        if texture and not cleared[slot] then
            shown = shown + 1
            local b = button(shown)
            b.slot, b.label = slot, name
            b:ClearAllPoints()
            local col, row = (shown - 1) % PER, math.floor((shown - 1) / PER)
            b:SetPoint("TOPLEFT", PAD + col * (SLOT + GAP), -(HEAD + PAD + row * (SLOT + GAP)))
            b.icon:SetTexture(texture)
            b.icon:SetDesaturated(locked and true or false)
            b:SetAlpha(locked and 0.55 or 1)
            b.count:SetText(type(count) == "number" and count > 1 and tostring(count) or "")
            b:SetBorderColor(q and q > 1 and M.quality(q) or C.line)
            local link = ns.gear.on("loot") and GetLootSlotLink and GetLootSlotLink(slot)
            ns.gear.show(b.upgrade, ns.gear.plain(link) or nil, { later = true })
            b:Show()
        end
    end
    for i = shown + 1, #slots do slots[i]:Hide() end
    local cols = math.min(math.max(shown, 1), PER)
    local rows = math.max(1, math.ceil(shown / PER))
    frame:SetSize(math.max(PAD * 2 + cols * SLOT + (cols - 1) * GAP, 150), HEAD + PAD * 2 + rows * SLOT + (rows - 1) * GAP)
    if frame:IsShown() and M.feedRoom then M.feedRoom(frame:GetHeight()) end
    return shown
end

local function offer()
    if not open then return end
    if fill() == 0 then return end
    if not frame:IsShown() then
        frame:Show()
        T.fadeIn(frame, 0.15)
        if M.feedRoom then M.feedRoom(frame:GetHeight()) end
    end
end

local function build()
    frame = CreateFrame("Frame", "WaiLootPrompt", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    E.panel(frame, "transparent")
    if M.feedHolder then
        frame:SetPoint("BOTTOMLEFT", M.feedHolder, "BOTTOMLEFT", 0, 0)
    else
        -- The feed's default spot, when feed.lua isn't loaded yet (an update before a restart).
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", E.cluster.outer + 50, E.cluster.auras + 20)
    end
    frame.title = E.text(frame, "display", 10, C.goldDim)
    frame.title:SetPoint("TOPLEFT", PAD, -7)
    frame.title:SetText("LOOT")
    frame.hint = E.text(frame, "regular", 10, C.subtle)
    frame.hint:SetPoint("LEFT", frame.title, "RIGHT", 8, 0)
    frame.hint:SetText("Click to take")
    local close = T.button(frame, "ghost", nil, { width = 18, height = 18, radius = 9, onClick = function() frame:Hide() end })
    close:SetPoint("TOPRIGHT", -3, -3)
    close.icon = close:CreateTexture(nil, "ARTWORK")
    close.icon:SetTexture(M.glyphs.pass)
    close.icon:SetSize(8, 8)
    close.icon:SetPoint("CENTER")
    close.Paint(false)
    frame.close = close
    -- Esc closes it like any window; closing ends looting, as Blizzard's window does.
    tinsert(UISpecialFrames, "WaiLootPrompt")
    frame:Hide()
    frame:SetScript("OnHide", ns.core.guard(function()
        if M.feedRoom then M.feedRoom(0) end
        if open and not closing and CloseLoot then CloseLoot() end
        closing = false
    end))
end

-- Whether the client is emptying this corpse by itself: the event says so, else the setting
-- (flipped by the Auto Loot modifier, Shift by default).
local function auto(flag)
    if type(flag) == "boolean" then return flag end
    local on = GetCVarBool and GetCVarBool("autoLootDefault") or false
    if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then on = not on end
    return on
end

M.part("loot", function()
    if not M.db.loot then return end
    build()
    E.kill(LootFrame)
    E.on("LOOT_OPENED", function(_, autoLoot)
        wipe(cleared)
        open = true
        if auto(autoLoot) then return C_Timer.After(SETTLE, ns.core.guard(offer)) end
        offer()
    end)
    E.on("LOOT_SLOT_CLEARED", function(_, slot)
        cleared[slot] = true
        if frame:IsShown() and fill() == 0 then
            closing = true
            frame:Hide()
        end
    end)
    E.on("LOOT_SLOT_CHANGED", function()
        if frame:IsShown() then fill() end
    end)
    E.on("LOOT_CLOSED", function()
        open = false
        wipe(cleared)
        if not frame:IsShown() then return end
        closing = true
        frame:Hide()
    end)
end)
