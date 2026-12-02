-- A bag window (the bags, or the bank): wai panel, header with title, free slots and gold, an inset
-- search field, Sort and Slots buttons, the equipped-bag strip, the item grid, and a footer (Sell junk
-- and Repair at a merchant; buying a bank bag slot). Item buttons are pooled per bag and slot and
-- only re-read for the bags that changed.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bags
local B = ns.bags
local guard = ns.core.guard

local PAD = 10
local HEAD = 70      -- title row and search row
local STRIP = 36     -- equipped-bag strip, when shown
local FOOT = 34      -- footer, when shown
local MINW = 300     -- the header needs this much
local BAGSIZE = 28

local W = {}
W.__index = W

-- Relabels a T.button and fits its width to the new text.
local function relabel(b, text)
    b.label:SetText(text)
    b:SetWidth(math.ceil(b.label:GetStringWidth()) + 24)
end

-- The inset input (ui.lua's composer, smaller): recessed field, gold border and glow on focus.
local function searchBox(parent, onChange)
    local box = CreateFrame("Frame", nil, parent)
    box:SetHeight(24)
    local halo = T.shape(box, "BACKGROUND", 0, -2, 8)
    halo:SetColor(C.clear)
    box.bg = T.box(box, 6, C.inset, C.line, "BORDER")
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 8, 0)
    edit:SetPoint("BOTTOMRIGHT", -8, 0)
    edit:SetFontObject(T.font("regular", 12))
    edit:SetTextColor(C.text[1], C.text[2], C.text[3])
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(60)
    local hint = T.label(edit, "regular", 12, C.subtle)
    hint:SetPoint("LEFT", 0, 0)
    hint:SetText("Search by name or type")
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusGained", function()
        box.bg:SetBorder(C.goldSoft)
        halo:SetColor(T.alpha(C.goldSoft, 0.14))
    end)
    edit:SetScript("OnEditFocusLost", function()
        box.bg:SetBorder(C.line)
        halo:SetColor(C.clear)
    end)
    edit:SetScript("OnTextChanged", guard(function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        onChange(strtrim(text):lower())
    end))
    box.edit = edit
    return box
end

local function invSlot(bag)
    local f = (C_Container and C_Container.ContainerIDToInventoryID) or ContainerIDToInventoryID
    if not f then return nil end
    local ok, id = pcall(f, bag)
    if ok then return id end
end

-- One equipped-bag slot: drop a bag on it to equip, drag it off, hover to light up its items.
local function bagSlot(w, parent, bag, index)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(BAGSIZE, BAGSIZE)
    s.bag, s.index = bag, index
    s.border = E.border(s, C.line, C.inset)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", T.px(), -T.px())
    s.icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    E.buttonStates(s)
    s:RegisterForDrag("LeftButton")
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function place()
        local inv = invSlot(s.bag)
        if not inv then return end
        if CursorHasItem and CursorHasItem() then
            if PutItemInBag then PutItemInBag(inv) end
        elseif PickupBagFromSlot then
            PickupBagFromSlot(inv)
        end
    end
    s:SetScript("OnClick", guard(place))
    s:SetScript("OnReceiveDrag", guard(place))
    s:SetScript("OnDragStart", guard(function()
        local inv = invSlot(s.bag)
        if inv and PickupBagFromSlot then PickupBagFromSlot(inv) end
    end))
    s:SetScript("OnEnter", guard(function(self)
        w:Focus(self.bag)
        local inv = invSlot(self.bag)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.locked then
            GameTooltip:SetText("Bank bag slot", C.gold[1], C.gold[2], C.gold[3])
            GameTooltip:AddLine("Buy it with the button below.", C.muted[1], C.muted[2], C.muted[3], true)
        elseif not (inv and GameTooltip.SetInventoryItem and GameTooltip:SetInventoryItem("player", inv)) then
            GameTooltip:SetText(w.bank and "Bank bag slot" or "Bag slot", C.gold[1], C.gold[2], C.gold[3])
            GameTooltip:AddLine("Drop a bag here to equip it.", C.muted[1], C.muted[2], C.muted[3], true)
        end
        GameTooltip:Show()
    end))
    s:SetScript("OnLeave", function()
        w:Focus(nil)
        GameTooltip:Hide()
    end)
    return s
end

function B.window(kind)
    local w = setmetatable({ kind = kind, bank = kind == "bank", holders = {}, counts = {}, query = "", stale = true }, W)
    local f = CreateFrame("Frame", kind == "bank" and "WaiBank" or "WaiBags", UIParent)
    w.frame = f
    f:SetSize(MINW + PAD * 2, HEAD + PAD)
    f:SetFrameStrata("MEDIUM")
    if f.SetToplevel then f:SetToplevel(true) end
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()
    E.panel(f, "panel", T.alpha(C.goldDim, 0.85))
    -- Header sheen: a 7% gold wash falling from the top edge (DESIGN.md).
    local sheen = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    sheen:SetTexture(T.SOLID)
    sheen:SetPoint("TOPLEFT", 1, -1)
    sheen:SetPoint("TOPRIGHT", -1, -1)
    sheen:SetHeight(40)
    T.gradient(sheen, "VERTICAL", T.alpha(C.gold, 0), T.alpha(C.gold, 0.07))
    tinsert(UISpecialFrames, f:GetName())

    w.title = E.text(f, "display", 15, C.gold)
    w.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    w.title:SetText(w.bank and "Bank" or "Bags")
    w.free = E.text(f, "regular", 11, C.muted)
    w.free:SetPoint("BOTTOMLEFT", w.title, "BOTTOMRIGHT", 8, 1)

    local close = T.button(f, "ghost", nil, { width = 22, height = 22, radius = 11, onClick = function() f:Hide() end })
    close:SetPoint("TOPRIGHT", -PAD + 4, -PAD + 2)
    close.label = T.label(close, "regular", 15, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    w.close = close

    if not w.bank then
        w.money = E.text(f, "display", 12, C.text)
        w.money:SetPoint("RIGHT", close, "LEFT", -6, 0)
        w.money:SetJustifyH("RIGHT")
    end

    local slotsButton = T.button(f, "outline", "Slots", { height = 24, size = 11, onClick = function() w:ToggleStrip() end })
    slotsButton:SetPoint("TOPRIGHT", -PAD, -PAD - 30)
    slotsButton:SetScript("OnEnter", function(self)
        self.Paint(true)
        T.tooltip(self, w.bank and "Bank bags" or "Equipped bags", "Show the bag slots: drop a bag on one to equip it.")
    end)
    slotsButton:SetScript("OnLeave", function(self)
        self.Paint(false)
        GameTooltip:Hide()
    end)
    w.slotsButton = slotsButton

    -- Only the game's own sort: wai never moves items itself.
    local sort = C_Container and (w.bank and C_Container.SortBankBags or not w.bank and C_Container.SortBags)
    local right = slotsButton
    if sort then
        w.sort = T.button(f, "outline", "Sort", { height = 24, size = 11, onClick = function()
            if InCombatLockdown() then return end
            local s = w.bank and C_Container.SortBankBags or C_Container.SortBags
            if s then s() end
        end })
        w.sort:SetPoint("RIGHT", slotsButton, "LEFT", -6, 0)
        w.sort:SetScript("OnEnter", function(self)
            self.Paint(true)
            T.tooltip(self, "Sort", w.bank and "Let the game sort your bank." or "Let the game sort your bags.")
        end)
        w.sort:SetScript("OnLeave", function(self)
            self.Paint(false)
            GameTooltip:Hide()
        end)
        right = w.sort
    end

    w.search = searchBox(f, function(text) w:Filter(text) end)
    w.search:SetPoint("TOPLEFT", PAD, -PAD - 30)
    w.search:SetPoint("RIGHT", right, "LEFT", -6, 0)

    local line = T.fadedLine(f, T.alpha(C.goldDim, 0.6))
    line:SetPoint("TOPLEFT", PAD, -HEAD + 6)
    line:SetPoint("TOPRIGHT", -PAD, -HEAD + 6)

    w.strip = CreateFrame("Frame", nil, f)
    w.strip:SetHeight(BAGSIZE)
    w.strip:SetPoint("TOPLEFT", PAD, -HEAD)
    w.strip:SetPoint("TOPRIGHT", -PAD, -HEAD)
    w.strip:Hide()
    w.strip.slots = {}

    w.grid = CreateFrame("Frame", nil, f)
    w.grid:SetPoint("TOP", 0, -HEAD)

    w.foot = CreateFrame("Frame", nil, f)
    w.foot:SetHeight(24)
    w.foot:SetPoint("BOTTOMLEFT", PAD, PAD)
    w.foot:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    w.foot:Hide()

    f:SetScript("OnShow", guard(function()
        if w.stale then
            w:Layout() -- draws the items too
        else
            w:Refresh()
            w:Header()
        end
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN then pcall(PlaySound, SOUNDKIT.IG_BACKPACK_OPEN) end
    end))
    f:SetScript("OnHide", guard(function()
        w.search.edit:ClearFocus()
        if w.onHide then w.onHide(w) end
    end))
    return w
end

function W:Bags()
    return self.bank and B.bankIDs() or B.bagIDs()
end

function W:Holder(bag)
    local h = self.holders[bag]
    if not h then
        h = B.holder(self.grid, bag)
        self.holders[bag] = h
    end
    return h
end

-- Buttons are made outside combat only (the template's click path is secure); a layout that needs
-- new ones in combat finishes after it.
function W:Button(h, slot)
    local b = h.buttons[slot]
    if b then return b end
    if InCombatLockdown() then
        E.afterCombat("bags:" .. self.kind, function() self:Layout() end)
        return nil
    end
    b = B.button(h, slot, self)
    h.buttons[slot] = b
    return b
end

-- Places every slot; reads slot counts, not items. Refresh draws the items.
function W:Layout()
    local db = M.db
    if not db then return end
    local size, gap = db.size, db.spacing
    local cols = self.bank and db.bankColumns or db.columns
    local groups = {}
    for _, bag in ipairs(self:Bags()) do
        local n = (not self.bank or B.atBank) and B.slots(bag) or 0
        local h = self:Holder(bag)
        self.counts[bag] = n
        local list = {}
        for slot = 1, n do list[#list + 1] = self:Button(h, slot) end
        for slot, b in pairs(h.buttons) do
            if slot > n then b:Hide() end
        end
        if #list > 0 then groups[#groups + 1] = list end
    end
    if db.reverse then
        local flipped = {}
        for i = #groups, 1, -1 do
            local list, out = groups[i], {}
            for j = #list, 1, -1 do out[#out + 1] = list[j] end
            flipped[#flipped + 1] = out
        end
        groups = flipped
    end
    local step = size + gap
    local col, y = 0, 0
    local separate = db.layout == "separate"
    for i, list in ipairs(groups) do
        if separate and i > 1 then
            if col > 0 then
                col = 0
                y = y + step
            end
            y = y + 4 -- a little air between bags
        end
        for _, b in ipairs(list) do
            b:SetSize(size, size)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", self.grid, "TOPLEFT", col * step, -y)
            b:Show()
            col = col + 1
            if col >= cols then
                col = 0
                y = y + step
            end
        end
    end
    local height = col > 0 and y + size or math.max(0, y - gap)
    self.gridW = cols * size + (cols - 1) * gap
    self.gridH = height
    self.grid:SetSize(self.gridW, math.max(height, 1))
    self.stale = false
    self:Size()
    if self.frame:IsShown() then
        self:Refresh()
        self:Header()
    end
end

function W:Size()
    local strip = self.strip:IsShown() and STRIP or 0
    local foot = self.foot:IsShown() and FOOT or 0
    self.grid:ClearAllPoints()
    self.grid:SetPoint("TOP", self.frame, "TOP", 0, -HEAD - strip)
    local width = math.max(self.gridW or 0, MINW) + PAD * 2
    self.frame:SetSize(width, HEAD + strip + (self.gridH or 0) + foot + PAD)
end

-- Redraws one bag's slots, or all of them. The caller redraws the header once after.
function W:Refresh(bag)
    for id, h in pairs(self.holders) do
        if bag == nil or id == bag then
            for _, b in pairs(h.buttons) do
                if b:IsShown() then B.paint(b) end
            end
        end
    end
end

function W:Cooldowns()
    for _, h in pairs(self.holders) do
        for _, b in pairs(h.buttons) do
            if b:IsShown() then B.cooldown(b) end
        end
    end
end

function W:Header()
    local free, total = 0, 0
    for bag, n in pairs(self.counts) do
        if bag ~= B.KEYRING and n > 0 then
            total = total + n
            free = free + B.free(bag)
        end
    end
    self.free:SetText(("%d free of %d"):format(free, total))
    if self.money then self.money:SetText(B.money(GetMoney and GetMoney() or 0)) end
    if self.strip:IsShown() then self:PaintStrip() end
    if self.footer then self.footer(self) end
end

function W:Filter(text)
    self.query = text or ""
    self:Fade()
end

function W:Focus(bag)
    self.focus = bag
    self:Fade()
end

function W:Fade()
    for _, h in pairs(self.holders) do
        for _, b in pairs(h.buttons) do
            if b:IsShown() then B.fade(b) end
        end
    end
end

-- Equipped bags (bags 1-4), or the bank's bag slots.
function W:StripBags()
    local ids = {}
    if self.bank then
        for i, bag in ipairs(B.bankIDs()) do
            if i > 1 then ids[#ids + 1] = bag end
        end
    else
        for bag = 1, B.BAGSLOTS do ids[#ids + 1] = bag end
    end
    return ids
end

function W:ToggleStrip()
    self.strip:SetShown(not self.strip:IsShown())
    if self.strip:IsShown() then self:PaintStrip() end
    self:Size()
end

function W:PaintStrip()
    local bought = math.huge
    if self.bank and GetNumBankSlots then
        local ok, n = pcall(GetNumBankSlots)
        bought = ok and tonumber(B.plain(n)) or bought
    end
    for i, bag in ipairs(self:StripBags()) do
        local s = self.strip.slots[i]
        if not s then
            s = bagSlot(self, self.strip, bag, i)
            s:SetPoint("LEFT", (i - 1) * (BAGSIZE + 4), 0)
            self.strip.slots[i] = s
        end
        local inv = invSlot(bag)
        local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
        s.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
        s.locked = i > bought
        local q = inv and GetInventoryItemQuality and B.plain(GetInventoryItemQuality("player", inv))
        local qc = type(q) == "number" and q >= 2 and B.qualityColor(q)
        s.border:SetBorder(s.locked and C.redLine or qc or (tex and C.lineStrong or C.line))
        s.icon:SetAlpha(s.locked and 0.35 or 1)
        s:Show()
    end
end

B.relabel = relabel
