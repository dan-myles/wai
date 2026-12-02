-- The loot window: a slate panel of item rows (icon, quality-coloured name, count). Clicking a row
-- loots that slot; that click is the player's, and nothing here loots on its own. Auto-loot stays
-- Blizzard's: with it on, the client empties the window itself and rows drop out as slots clear.
-- Bind-on-pickup confirmations are Blizzard's popup (UIParent handles LOOT_BIND_CONFIRM).
-- Gear that beats the player's gets the gear part's upgrade mark (ns.gear).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

local WIDTH, ROW, PAD = 230, 30, 8
local frame, holder
local rows = {}
local cleared = {}
local closing -- LOOT_CLOSED hides the window; don't ask the client to close loot again

local function quality(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return { c.r, c.g, c.b, 1 } end
    return C.text
end

local function row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, frame)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", PAD, -(30 + (i - 1) * (ROW + 2)))
    r:SetPoint("TOPRIGHT", -PAD, -(30 + (i - 1) * (ROW + 2)))
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.hover = T.solid(r, "BACKGROUND", T.alpha(C.gold, 0.08))
    r.hover:SetAllPoints()
    r.hover:Hide()
    r.icon = E.icon(r, ROW - 4)
    r.icon:SetPoint("LEFT", 2, 0)
    r.item = E.text(r, "display", 12, C.text)
    r.item:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.item:SetPoint("RIGHT", -40, 0)
    r.upgrade = ns.gear.mark(r, { point = "RIGHT", size = 10, text = 10 })
    r:SetScript("OnClick", ns.core.guard(function(self)
        local link = GetLootSlotLink and GetLootSlotLink(self.slot)
        if link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick and HandleModifiedItemClick(link) then return end
        LootSlot(self.slot)
    end))
    r:SetScript("OnEnter", ns.core.guard(function(self)
        self.hover:Show()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not (LootSlotHasItem and LootSlotHasItem(self.slot) and pcall(GameTooltip.SetLootItem, GameTooltip, self.slot)) then
            GameTooltip:SetText(self.item:GetText() or "")
        end
        GameTooltip:Show()
    end))
    r:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    rows[i] = r
    return r
end

-- Rows for every slot still holding something.
local function fill()
    local shown = 0
    for slot = 1, GetNumLootItems() or 0 do
        local texture, name, count, _, q, locked = GetLootSlotInfo(slot)
        if texture and not cleared[slot] then
            shown = shown + 1
            local r = row(shown)
            r.slot = slot
            r.icon.icon:SetTexture(texture)
            r.icon.icon:SetDesaturated(locked and true or false)
            r.icon.count:SetText(type(count) == "number" and count > 1 and tostring(count) or "")
            r.icon:SetBorderColor(q and q > 1 and quality(q) or C.line)
            local c = locked and C.subtle or quality(q)
            r.item:SetText(name or "")
            r.item:SetTextColor(c[1], c[2], c[3])
            local link = ns.gear.on("loot") and GetLootSlotLink and GetLootSlotLink(slot)
            ns.gear.show(r.upgrade, ns.gear.plain(link) or nil, { later = true })
            r:Show()
        end
    end
    for i = shown + 1, #rows do rows[i]:Hide() end
    frame.empty:SetShown(shown == 0)
    frame:SetHeight(30 + math.max(shown, 1) * (ROW + 2) + PAD)
end

local function place()
    frame:ClearAllPoints()
    if not M.db.lootCursor then return frame:SetPoint("TOPLEFT", holder, "TOPLEFT") end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale - 40, y / scale + 16)
end

local function build()
    holder = CreateFrame("Frame", "WaiLootHolder", UIParent)
    holder:SetSize(WIDTH, 80)
    E.mover(holder, "Loot", "Loot window", { "LEFT", "LEFT", 300, 80 }, { keys = { "loot", "lootCursor" } })

    frame = CreateFrame("Frame", "WaiLootFrame", UIParent)
    frame:SetSize(WIDTH, 80)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    E.panel(frame)
    frame.title = E.text(frame, "display", 12, C.gold)
    frame.title:SetPoint("TOPLEFT", PAD + 2, -9)
    frame.title:SetText("Loot")
    local close = T.button(frame, "ghost", nil, { width = 20, height = 20, radius = 10, onClick = function() frame:Hide() end })
    close:SetPoint("TOPRIGHT", -4, -4)
    close.label = T.label(close, "regular", 14, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    frame.empty = E.text(frame, "regular", 11, C.muted)
    frame.empty:SetPoint("TOPLEFT", PAD + 2, -38)
    frame.empty:SetText("Nothing left to loot")
    -- Esc closes it like any window; closing the window ends looting.
    tinsert(UISpecialFrames, "WaiLootFrame")
    frame:Hide()
    frame:SetScript("OnHide", ns.core.guard(function()
        wipe(cleared)
        if not closing and CloseLoot then CloseLoot() end
        closing = false
    end))
end

M.part("loot", function()
    if not M.db.loot then return end
    build()
    E.kill(LootFrame)
    E.on("LOOT_OPENED", function()
        wipe(cleared)
        fill()
        place()
        frame:Show()
    end)
    E.on("LOOT_SLOT_CLEARED", function(_, slot)
        if not frame:IsShown() then return end
        cleared[slot] = true
        fill()
    end)
    E.on("LOOT_SLOT_CHANGED", function()
        if frame:IsShown() then fill() end
    end)
    E.on("LOOT_CLOSED", function()
        if not frame:IsShown() then return end
        closing = true
        frame:Hide()
    end)
end)
