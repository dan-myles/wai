-- The armory's gear: a card per slot down both sides of the model (icon in its quality hairline,
-- the name in its quality colour, item level and enchant), the weapons in a row at its feet, and
-- the focus card for the piece you pick (what you wear, the best you can get now and next, from the
-- gear advisor). Cards are wai's own buttons, not Blizzard's slots: hovering shows the item, shift
-- links it, ctrl tries it on, alt asks wai, dragging picks it up, dropping an item on a card equips
-- it there (PickupInventoryItem, as the paper doll does on the player's own click), and right-click
-- opens the gear window on that slot. Using an item (a trinket) stays on Blizzard's action bars.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local A = ns.armory
local S = A.scene
local guard = ns.core.guard
local alpha = T.alpha
local plain, call = A.plain, A.call

local P = {}
A.slots = P

P.LEFT = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }
P.RIGHT = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
P.BOTTOM = { "MainHand", "SecondaryHand", "Ranged", "Ammo" }
P.LABEL = { Head = "Head", Neck = "Neck", Shoulder = "Shoulders", Back = "Back", Chest = "Chest", Shirt = "Shirt",
    Tabard = "Tabard", Wrist = "Wrists", Hands = "Hands", Waist = "Waist", Legs = "Legs", Feet = "Feet",
    Finger0 = "Ring", Finger1 = "Ring", Trinket0 = "Trinket", Trinket1 = "Trinket", MainHand = "Main hand",
    SecondaryHand = "Off hand", Ranged = "Ranged", Ammo = "Ammo" }
local IDS = { Ammo = 0, Head = 1, Neck = 2, Shoulder = 3, Shirt = 4, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrist = 9,
    Hands = 10, Finger0 = 11, Finger1 = 12, Trinket0 = 13, Trinket1 = 14, Back = 15, MainHand = 16,
    SecondaryHand = 17, Ranged = 18, Tabard = 19 }
local NO_LEVEL = { Shirt = true, Tabard = true, Ammo = true }

P.CARD_W, P.CARD_H, P.ICON = 214, 40, 34
local GLOW = "Interface\\AddOns\\wai\\hud\\worldmap\\media\\glow.tga"
local GREEN = C.uncommon

P.cards = {}

-- Reading a slot ------------------------------------------------------------------------------------------

local function slotInfo(slot)
    local id, empty = call(GetInventorySlotInfo, slot .. "Slot")
    return plain(id) or IDS[slot], plain(empty)
end

function P.link(card)
    return plain(call(GetInventoryItemLink, "player", card.id))
end

local enchants = {}
-- The permanent enchant's line on a worn item ("+5 Agility"), read from its tooltip data. Cached per
-- link: the link changes when the enchant does.
local function enchant(id, link)
    if not link then return nil end
    local ench = link:match("item:%d+:(%d*)")
    if not ench or ench == "" or ench == "0" then return nil end
    if enchants[link] ~= nil then return enchants[link] or nil end
    local found = false
    local data = call(C_TooltipInfo and C_TooltipInfo.GetInventoryItem, "player", id)
    local want = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent
    if type(data) == "table" and type(data.lines) == "table" then
        for _, line in ipairs(data.lines) do
            local text = plain(line.leftText)
            if type(text) == "string" and want and plain(line.type) == want then
                found = (text:gsub("^Enchanted: ", ""))
                break
            end
        end
        -- Older data has no line types: the enchant is a green line among the stats, before "Equip:".
        if not found and not want then
            for _, line in ipairs(data.lines) do
                local text, c = plain(line.leftText), line.leftColor
                if type(text) == "string" and (text:find("^Equip:") or text:find("^Use:")) then break end
                if type(text) == "string" and not text:find(":") and type(c) == "table" and (plain(c.g) or 0) > 0.9 and (plain(c.r) or 1) < 0.2 then
                    found = text
                    break
                end
            end
        end
    end
    enchants[link] = found
    return found or nil
end

-- Building a card -------------------------------------------------------------------------------------------

-- Best in slot: the gear advisor's best for your level is what you wear here. The card's icon takes a
-- gold edge and glow, so a glance down the columns shows what's done.
local function paintCard(card)
    local on = A.selected == card.slot
    local best = P.best and P.best[card.slot] and card.quality ~= nil
    local lit = on or card.hover
    card.wash:SetShown(lit)
    card.halo:SetShown(on or best)
    E.paint(card.halo, best and not on and alpha(C.gold, 0.5) or alpha(C.goldSoft, 0.4))
    local q = card.quality
    local qc = q and q >= 2 and A.quality(q) or C.lineStrong
    card.border:SetBorder(on and C.goldSoft or best and C.gold or card.hover and C.goldDim or qc)
    local dim = A.selected and not on and not card.hover
    card:SetAlpha(card.hidden and 0 or dim and 0.42 or 1)
end
P.paint = paintCard

local function tooltip(card)
    local right = card.side == "right"
    GameTooltip:SetOwner(card, right and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    local has = A.method(GameTooltip, "SetInventoryItem", "player", card.id)
    if has and P.best and P.best[card.slot] then
        GameTooltip:AddLine("Best in slot for you at this level", C.gold[1], C.gold[2], C.gold[3])
    end
    if not has then
        GameTooltip:SetText(P.LABEL[card.slot] or card.slot)
        GameTooltip:AddLine("Drop an item here to equip it.", C.muted[1], C.muted[2], C.muted[3])
    end
    GameTooltip:Show()
end

local function click(card, button)
    local link = P.link(card)
    if link and IsModifiedClick and IsModifiedClick() then
        -- Alt asks wai about it, as everywhere wai shows items; shift links it, ctrl tries it on.
        if IsAltKeyDown and IsAltKeyDown() and ns.core.askAbout then return ns.core.askAbout(link) end
        if HandleModifiedItemClick then HandleModifiedItemClick(link) end
        return
    end
    if CursorHasItem and CursorHasItem() then
        -- The player dropped what they hold on this slot: equip it there (their click, their item).
        return PickupInventoryItem(card.id)
    end
    if button == "RightButton" then return A.openGear(card.slot) end
    A.select(card.slot)
end

-- side: "left" (icon, then text), "right" (text, then icon) or "bottom" (as left).
function P.card(parent, slot, side)
    local id, empty = slotInfo(slot)
    local b = CreateFrame("Button", nil, parent)
    b.slot, b.id, b.side, b.empty = slot, id, side, empty or 136516
    b:SetSize(P.CARD_W, P.CARD_H)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local right = side == "right"

    -- Hover and pick: a gold wash fading away from the icon's side.
    b.wash = T.solid(b, "BACKGROUND", C.clear, -6)
    b.wash:SetAllPoints()
    T.gradient(b.wash, "HORIZONTAL", right and alpha(C.gold, 0) or alpha(C.gold, 0.09), right and alpha(C.gold, 0.09) or alpha(C.gold, 0))
    b.wash:Hide()

    local icon = CreateFrame("Frame", nil, b)
    icon:SetSize(P.ICON, P.ICON)
    icon:SetPoint(right and "RIGHT" or "LEFT", 0, 0)
    b.halo = icon:CreateTexture(nil, "BACKGROUND", nil, -8)
    b.halo:SetTexture(GLOW)
    b.halo:SetSize(P.ICON * 2.2, P.ICON * 2.2)
    b.halo:SetPoint("CENTER")
    E.paint(b.halo, alpha(C.goldSoft, 0.4))
    b.halo:Hide()
    b.border = E.border(icon, C.lineStrong, alpha(C.inset, 0.9))
    b.icon = icon:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- An inner shade so bright icons sit in the hairline.
    local shade = icon:CreateTexture(nil, "OVERLAY", nil, -1)
    shade:SetTexture(T.SOLID)
    shade:SetPoint("TOPLEFT", 1, -1)
    shade:SetPoint("BOTTOMRIGHT", -1, 1)
    T.gradient(shade, "VERTICAL", alpha(C.shadow, 0.35), alpha(C.shadow, 0))
    b.iconFrame = icon

    local text = CreateFrame("Frame", nil, b)
    text:SetPoint("TOPLEFT", right and 0 or P.ICON + 10, 0)
    text:SetPoint("BOTTOMRIGHT", right and -(P.ICON + 10) or 0, 0)
    b.title = E.text(text, "display", 12, C.text)
    b.title:SetPoint(right and "BOTTOMRIGHT" or "BOTTOMLEFT", text, right and "RIGHT" or "LEFT", 0, 2)
    b.title:SetWidth(P.CARD_W - P.ICON - 10)
    b.title:SetJustifyH(right and "RIGHT" or "LEFT")
    b.detail = E.text(text, "regular", 10, C.muted)
    b.detail:SetPoint(right and "TOPRIGHT" or "TOPLEFT", text, right and "RIGHT" or "LEFT", 0, -4)
    b.detail:SetWidth(P.CARD_W - P.ICON - 10)
    b.detail:SetJustifyH(right and "RIGHT" or "LEFT")

    b:SetScript("OnEnter", guard(function(self)
        self.hover = true
        paintCard(self)
        tooltip(self)
    end))
    b:SetScript("OnLeave", guard(function(self)
        self.hover = false
        paintCard(self)
        GameTooltip:Hide()
    end))
    b:SetScript("OnClick", guard(click))
    b:SetScript("OnDragStart", guard(function(self)
        if call(GetInventoryItemTexture, "player", self.id) then PickupInventoryItem(self.id) end
    end))
    b:SetScript("OnReceiveDrag", guard(function(self) PickupInventoryItem(self.id) end))
    P.cards[slot] = b
    return b
end

-- Drawing -----------------------------------------------------------------------------------------------------

local function hexOf(c) return ("ff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end

function P.draw(card)
    local link = P.link(card)
    local tex = plain(call(GetInventoryItemTexture, "player", card.id))
    local locked = plain(call(IsInventoryItemLocked, card.id))
    if tex then
        card.icon:SetTexture(tex)
        card.icon:SetAlpha(1)
        card.icon:SetDesaturated(locked and true or false)
    else
        card.icon:SetTexture(card.empty)
        card.icon:SetAlpha(0.32)
        card.icon:SetDesaturated(true)
    end
    card.quality = link and plain(call(GetInventoryItemQuality, "player", card.id)) or nil
    if not link then
        card.title:SetText(P.LABEL[card.slot])
        card.title:SetTextColor(C.subtle[1], C.subtle[2], C.subtle[3])
        card.detail:SetText("")
    else
        local qc = A.quality(card.quality)
        card.title:SetText(link:match("%[(.-)%]") or P.LABEL[card.slot])
        card.title:SetTextColor(qc[1], qc[2], qc[3])
        local parts = {}
        if card.slot == "Ammo" then
            local n = plain(call(GetInventoryItemCount, "player", card.id))
            if type(n) == "number" and n > 0 then parts[#parts + 1] = "×" .. n end
        elseif not NO_LEVEL[card.slot] then
            local level = ns.charSkin and ns.charSkin.itemLevel and ns.charSkin.itemLevel("player", card.slot .. "Slot")
            if level then parts[#parts + 1] = "Item level " .. level end
        end
        local e = enchant(card.id, link)
        if e then parts[#parts + 1] = "|c" .. hexOf(GREEN) .. e .. "|r" end
        card.detail:SetText(table.concat(parts, "  ·  "))
    end
    -- The gear advisor's arrow: an upgrade in the bags for this slot.
    local G = ns.gear
    if G and G.on and G.on("character") and G.SLOT_ID and G.SLOT_ID[card.slot] then
        card.mark = card.mark or G.mark(card.iconFrame, { size = 11, text = 10, point = card.side == "right" and "TOPRIGHT" or "TOPLEFT" })
        local u = P.upgrades and P.upgrades[card.slot]
        G.paint(card.mark, u and u.gain, u and u.pct)
    elseif card.mark and G then
        G.paint(card.mark, nil)
    end
    paintCard(card)
end

-- Which worn pieces are the advisor's best for your level (from its overview of every slot). Worked
-- out when the armory opens and when gear or scores change, not on every bag update.
function P.computeBest()
    local G = ns.gear
    P.best = {}
    if not (G and G.module and G.module.running and G.overview and G.context) then return end
    local ok, view = pcall(G.overview, G.context())
    if not ok or type(view) ~= "table" then return end
    for slot, e in pairs(view) do
        if type(e) == "table" and e.link and ((e.best and e.best.worn) or (e.pctOfBest and e.pctOfBest >= 0.999)) then
            P.best[slot] = true
        end
    end
end

function P.refresh()
    local G = ns.gear
    P.upgrades = G and G.on and G.on("character") and G.bagUpgrades and select(2, pcall(G.bagUpgrades)) or nil
    if type(P.upgrades) ~= "table" then P.upgrades = nil end
    for _, card in pairs(P.cards) do P.draw(card) end
    if P.focus and P.focus:IsShown() and A.selected then P.fillFocus(A.selected) end
end

function P.paintAll()
    for _, card in pairs(P.cards) do paintCard(card) end
end

-- Layout -------------------------------------------------------------------------------------------------------

-- Columns hug the model; weapons sit in a row at its feet (ammo only for classes that use it).
function P.layout(frame, w, h, top, bottom)
    local cx = w / 2
    -- Columns hug the model; the margins' panels sit just outside them.
    local x = math.max(A.PANEL_W + A.MARGIN + 18, cx - 430)
    local avail = h - top - bottom
    local step = math.min(52, avail / 8)
    local y0 = top + (avail - step * 8) / 2
    for i, slot in ipairs(P.LEFT) do
        A.place(P.cards[slot], "TOPLEFT", frame, "TOPLEFT", x, -(y0 + (i - 1) * step))
    end
    for i, slot in ipairs(P.RIGHT) do
        A.place(P.cards[slot], "TOPRIGHT", frame, "TOPRIGHT", -x, -(y0 + (i - 1) * step))
    end
    local row = {}
    for _, slot in ipairs(P.BOTTOM) do
        local card = P.cards[slot]
        local show = slot ~= "Ammo" or plain(call(UnitUsesAmmo, "player")) == true
        card.hidden = not show
        if show then row[#row + 1] = card end
    end
    local gap, cw = 14, P.CARD_W - 20
    local total = #row * cw + (#row - 1) * gap
    for i, card in ipairs(row) do
        card:SetWidth(cw)
        A.place(card, "BOTTOMLEFT", frame, "BOTTOMLEFT", cx - total / 2 + (i - 1) * (cw + gap), 16)
    end
end

-- Showing ----------------------------------------------------------------------------------------------------------

-- Cards slide in toward the model, one after another down each side.
function P.arrive()
    local i = 0
    for _, list in ipairs({ P.LEFT, P.RIGHT, P.BOTTOM }) do
        for n, slot in ipairs(list) do
            local card = P.cards[slot]
            if not card.hidden then
                local dx = list == P.LEFT and -18 or list == P.RIGHT and 18 or 0
                local dy = list == P.BOTTOM and -14 or 0
                A.drift(card, "card:" .. slot, 1, { dx = dx, dy = dy, delay = 0.08 + n * 0.035 + i * 0.02, duration = 0.42,
                    done = function() paintCard(card) end })
            end
        end
        i = i + 1
    end
end

function P.setShown(on)
    for _, card in pairs(P.cards) do
        if on and not card.hidden then
            card:Show()
            paintCard(card)
        else
            card:Hide()
        end
    end
    if not on and P.focus then P.focus:Hide() end
end

-- The focus card ----------------------------------------------------------------------------------------------------
-- What you wear in the picked slot, and what the gear advisor would put there: the best you can wear
-- now and the best within the look-ahead. Sits in the margin on the slot's side.

local FOCUS_W = A.PANEL_W

local function caps(parent, text)
    local fs = E.text(parent, "display", 10, C.goldDim)
    fs:SetText(text:upper())
    return fs
end

local function adviceRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(FOCUS_W - 28, 38)
    row.wash = T.solid(row, "BACKGROUND", alpha(C.gold, 0.06))
    row.wash:SetAllPoints()
    row.wash:Hide()
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(30, 30)
    box:SetPoint("LEFT", 0, 0)
    row.border = E.border(box, C.line, C.inset)
    row.icon = box:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", 1, -1)
    row.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.title = E.text(row, "display", 12, C.text)
    row.title:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, -1)
    row.title:SetPoint("RIGHT", -52, 0)
    row.gain = E.text(row, "display", 12, GREEN)
    row.gain:SetPoint("TOPRIGHT", 0, -1)
    row.gain:SetJustifyH("RIGHT")
    row.source = E.text(row, "regular", 11, C.muted)
    row.source:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 10, 1)
    row.source:SetPoint("RIGHT", 0, 0)
    row:SetScript("OnEnter", guard(function(self)
        self.wash:Show()
        local W = ns.gear and ns.gear.win
        if self.id and W then W.tooltip(self, self.id) end
    end))
    row:SetScript("OnLeave", guard(function(self)
        self.wash:Hide()
        GameTooltip:Hide()
    end))
    row:SetScript("OnClick", guard(function(self)
        local W = ns.gear and ns.gear.win
        if self.id and W and W.modifiedClick(self.id) then return end
        A.openGear(A.selected)
    end))
    return row
end

function P.buildFocus(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(FOCUS_W, 200)
    E.panel(f, "transparent", alpha(C.goldDim, 0.55))
    f:EnableMouse(true)
    f.label = caps(f, "Head")
    f.label:SetPoint("TOPLEFT", 14, -14)
    f.rule = T.fadedLine(f, alpha(C.goldDim, 0.7))
    f.rule:SetPoint("TOPLEFT", 10, -30)
    f.rule:SetPoint("TOPRIGHT", -10, -30)
    f.title = E.text(f, "display", 16, C.text)
    f.title:SetPoint("TOPLEFT", 14, -40)
    f.title:SetWidth(FOCUS_W - 28)
    f.title:SetWordWrap(true)
    f.title:SetJustifyH("LEFT")
    f.info = E.text(f, "regular", 12, C.muted)
    f.info:SetWidth(FOCUS_W - 28)
    f.info:SetJustifyH("LEFT")
    f.nowLabel = caps(f, "Best for you now")
    f.now = adviceRow(f)
    f.nextLabel = caps(f, "Next")
    f.next = adviceRow(f)
    f.note = E.text(f, "regular", 12, C.muted)
    f.note:SetWidth(FOCUS_W - 28)
    f.note:SetWordWrap(true)
    f.note:SetJustifyH("LEFT")
    f.open = T.button(f, "outline", "Open in the gear window", { width = FOCUS_W - 28, height = 26, size = 11, onClick = function() A.openGear(A.selected) end })
    f.back = T.button(f, "ghost", "Whole character", { width = FOCUS_W - 28, height = 24, size = 11, onClick = function() A.select(nil) end })
    f:Hide()
    P.focus = f
    return f
end

-- The advisor's picks for a slot: the best wearable now and the best within the look-ahead, if
-- it beats that. Rings and trinkets share one list.
local function advice(slot)
    local G = ns.gear
    if not (G and G.module and G.module.running and G.ranked and G.context and G.SLOT_ID) then return nil end
    local key = G.PAIR and G.PAIR[slot] or slot
    if not G.SLOT_ID[key] then return nil end
    local ok, list = pcall(G.ranked, G.context(), key)
    if not ok or type(list) ~= "table" then return nil end
    local now, later
    for _, r in ipairs(list) do
        if not r.later and not now then now = r end
        if r.later and not later and (not now or r.score > now.score) then later = r end
        if now and later then break end
    end
    return { now = now, later = later }
end

local function fillRow(row, r)
    local G = ns.gear
    local W = G.win
    row.id = r.rec.id
    row.icon:SetTexture(W.icon(r.rec.id))
    local qc = A.quality(r.rec.quality)
    row.title:SetText(r.rec.name)
    row.title:SetTextColor(qc[1], qc[2], qc[3])
    row.border:SetBorder(alpha(qc, 0.8))
    local text, color = W.gainText(r)
    row.gain:SetText(text)
    row.gain:SetTextColor(color[1], color[2], color[3])
    local src = r.rec.sources and r.rec.sources[1]
    row.source:SetText(src and G.sourceText(src, true) or "")
end

function P.fillFocus(slot)
    local f = P.focus
    local card = P.cards[slot]
    if not (f and card) then return end
    f.label:SetText((P.LABEL[slot] or slot):upper())
    local link = P.link(card)
    local y = 40
    if link then
        local qc = A.quality(card.quality)
        f.title:SetText(link:match("%[(.-)%]") or "")
        f.title:SetTextColor(qc[1], qc[2], qc[3])
    else
        f.title:SetText("Nothing worn")
        f.title:SetTextColor(C.subtle[1], C.subtle[2], C.subtle[3])
    end
    y = y + math.max(20, (A.plain(f.title:GetStringHeight()) or 18)) + 4
    local info = {}
    if link then
        local d = card.detail:GetText()
        if type(d) == "string" and d ~= "" then info[#info + 1] = d end
        -- The item's kind ("Mail", "Bow"); "Miscellaneous" (rings, necks) says nothing.
        local _, _, kind = call(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, link)
        kind = plain(kind)
        if type(kind) == "string" and kind ~= "" and kind ~= "Miscellaneous" then info[#info + 1] = kind end
    else
        info[#info + 1] = "Drop an item on its card to wear it."
    end
    f.info:SetText(table.concat(info, "\n"))
    f.info:ClearAllPoints()
    f.info:SetPoint("TOPLEFT", 14, -y)
    y = y + #info * 16 + 12

    local a = advice(slot)
    f.nowLabel:Hide()
    f.now:Hide()
    f.nextLabel:Hide()
    f.next:Hide()
    f.note:SetText("")
    if a then
        if a.now then
            f.nowLabel:ClearAllPoints()
            f.nowLabel:SetPoint("TOPLEFT", 14, -y)
            f.nowLabel:SetText(a.now.worn and "YOU WEAR THE BEST FOR YOUR LEVEL" or "BEST FOR YOU NOW")
            f.nowLabel:Show()
            y = y + 16
            f.now:ClearAllPoints()
            f.now:SetPoint("TOPLEFT", 14, -y)
            fillRow(f.now, a.now)
            f.now:Show()
            y = y + 44
        end
        if a.later then
            f.nextLabel:ClearAllPoints()
            f.nextLabel:SetPoint("TOPLEFT", 14, -y)
            f.nextLabel:SetText("COMING UP")
            f.nextLabel:Show()
            y = y + 16
            f.next:ClearAllPoints()
            f.next:SetPoint("TOPLEFT", 14, -y)
            fillRow(f.next, a.later)
            f.next:Show()
            y = y + 44
        end
        if not a.now and not a.later then
            f.note:SetText("Nothing in the gear catalogue for this slot at your level.")
        end
    elseif not (ns.gear and ns.gear.module and ns.gear.module.running) then
        f.note:SetText("Turn on the gear part (/wai, Interface) to see the best you can get here.")
    end
    if (f.note:GetText() or "") ~= "" then
        f.note:ClearAllPoints()
        f.note:SetPoint("TOPLEFT", 14, -y)
        y = y + 34
    end
    f.open:ClearAllPoints()
    f.open:SetPoint("TOPLEFT", 14, -y - 4)
    f.back:ClearAllPoints()
    f.back:SetPoint("TOPLEFT", f.open, "BOTTOMLEFT", 0, -4)
    f.open:SetShown(ns.gear and ns.gear.module and ns.gear.module.running and ns.gear.SLOT_ID and ns.gear.SLOT_ID[ns.gear.PAIR and ns.gear.PAIR[slot] or slot] and true or false)
    if not f.open:IsShown() then
        f.back:ClearAllPoints()
        f.back:SetPoint("TOPLEFT", 14, -y - 4)
    end
    f:SetHeight(y + (f.open:IsShown() and 70 or 42))
end
