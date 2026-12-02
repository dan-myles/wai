-- Buying, selling and swapping: the shared look of wai's commerce windows, and the merchant.
-- Grids (merchant wares, trade slots) are slate cards around a cropped icon in a quality border, the
-- name in its quality colour and the price in Geist beside Blizzard's coin glyphs. Lists (mail, the
-- auction house, trainers, recipes) are flat rows with hairline separators and a gold wash on hover
-- and selection. Each window's main action (Buy, Send, Trade, Post, Train, Create) is the gold
-- button. Buying, selling, sending, bidding and training stay Blizzard's own buttons: everything
-- here is textures, fonts and post-hooks.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end
local alpha = T.alpha

local S = {}
ns.skinShop = S

-- Plain values only: anything secret (or missing) reads as nil.
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
S.plain = plain

-- Calls a client API that may be missing or throw; nil when it does.
function S.call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d, e, f, g, h, i
end
local call = S.call

-- Quality --------------------------------------------------------------------------------------------

function S.quality(link)
    if type(link) ~= "string" then return nil end
    local q = C_Item and call(C_Item.GetItemQualityByID, link)
    if q == nil then q = select(3, call(GetItemInfo, link)) end
    q = plain(q)
    return type(q) == "number" and q or nil
end

-- A quality's colour; common and unknown items read as body text.
function S.qualityColor(q)
    if type(q) ~= "number" or q == 1 then return C.text end
    local r, g, b
    if C_Item then r, g, b = call(C_Item.GetItemQualityColor, q) end
    if type(r) == "number" then return { r, g, b, 1 } end
    local qc = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if qc and qc.r then return { qc.r, qc.g, qc.b, 1 } end
    return C.text
end

function S.paintItem(fs, link)
    K.paint(fs, S.qualityColor(S.quality(link)))
end

-- Surfaces ------------------------------------------------------------------------------------------

-- A Blizzard backdrop of any kind: a texture goes, an inset frame turns recessed, a frame is stripped.
function S.plate(x)
    if type(x) ~= "table" then return end
    if x.GetObjectType and x:GetObjectType() == "Texture" then return K.hide(x) end
    if K.key(x, "NineSlice") or K.key(x, "Bg") then return K.inset(x) end
    K.strip(x)
end

-- A content pane (AuctionHouseBackgroundTemplate and kin): its NineSlice and Background go, a
-- recessed slate panel with a hairline takes their place.
function S.pane(f, fill)
    if not f or f.waiPane then return f end
    f.waiPane = true
    K.strip(f)
    for _, k in ipairs({ "NineSlice", "BackgroundNineSlice", "Background", "Bg", "Border" }) do
        local r = K.key(f, k)
        if r then
            if r.GetObjectType and r:GetObjectType() == "Texture" then K.hide(r) else K.strip(r) K.hide(r) end
        end
    end
    f.waiBorder = K.border(f, nil, C.line, fill or C.inset)
    return f
end

-- Turns a highlight / selection texture into a flat wash. Blizzard re-atlases some on select, so the
-- wash is put back after every SetAtlas of its own.
function S.wash(t, c)
    if not t or not t.SetTexture or t.waiWash then return t end
    t.waiWash = c
    local busy
    local function apply()
        if busy then return end
        busy = true
        t:SetTexture(T.SOLID)
        if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end
        if t.SetBlendMode then t:SetBlendMode("BLEND") end
        if t.SetDesaturated then t:SetDesaturated(false) end
        E.paint(t, t.waiWash)
        busy = false
    end
    apply()
    hooksecurefunc(t, "SetAtlas", guard(apply))
    return t
end

-- A list's selection, as in every wai list: a 10% gold wash and a 2px goldSoft bar on the row's left
-- edge that shows and hides with Blizzard's selection texture.
function S.selected(t, row)
    if not t or t.waiWash then return t end
    S.wash(t, alpha(C.gold, 0.10))
    row = row or (t.GetParent and t:GetParent())
    if not row or not row.CreateTexture then return t end
    local bar = T.solid(row, "ARTWORK", C.goldSoft, 7)
    bar:SetWidth(2)
    bar:SetPoint("TOPLEFT", row, "TOPLEFT")
    bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT")
    t.waiBar = bar
    local function sync() bar:SetShown(t:IsShown() and true or false) end
    for _, m in ipairs({ "Show", "Hide", "SetShown" }) do hooksecurefunc(t, m, guard(sync)) end
    sync()
    return t
end

-- A row in a list: a hairline under it, a gold wash on hover. `on` is the frame whose hover counts.
function S.listRow(r, on)
    if not r or r.waiListRow then return end
    r.waiListRow = true
    local line = T.solid(r, "BACKGROUND", C.line, -4)
    line:SetHeight(T.px())
    line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 2, 0)
    line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 0)
    r.waiLine = line
    local wash = T.solid(r, "BACKGROUND", alpha(C.gold, 0.06), -5)
    wash:SetAllPoints(r)
    wash:Hide()
    r.waiHoverWash = wash
    on = on or r
    if on.HookScript then
        on:HookScript("OnEnter", guard(function() wash:Show() end))
        on:HookScript("OnLeave", guard(function() wash:Hide() end))
    end
end

-- A card in a grid: slate with a hairline around the row (`r`) and its item button. Hover lights the
-- hairline gold; `r.waiBad` (can't use or afford) turns it red.
local function drawCard(r)
    local card = r.waiCard
    if not card then return end
    card:SetFill(r.waiBad and C.redBg or r.waiHover and C.panelHover or C.panel)
    card:SetBorder(r.waiHover and C.goldDim or r.waiBad and C.redLine or C.line)
end
S.drawCard = drawCard

function S.card(r, button)
    if not r or r.waiCard then return end
    r.waiCard = K.border(r, K.rect(r, nil, -3, 3, 3, 2), C.line, C.panel)
    if button and button.HookScript then
        button:HookScript("OnEnter", guard(function() r.waiHover = true drawCard(r) end))
        button:HookScript("OnLeave", guard(function() r.waiHover = false drawCard(r) end))
    end
    drawCard(r)
end

-- Text -----------------------------------------------------------------------------------------------

local function textOf(b, n, suffix)
    local fs = b and ((b.GetFontString and b:GetFontString()) or K.key(b, "Text"))
    if fs then return fs end
    n = n or (b and b.GetName and b:GetName())
    return n and _G[n .. (suffix or "Text")] or nil
end

-- SmallMoneyFrameTemplate / MoneyFrameTemplate (Gold/Silver/CopperButton) and the auction house's
-- MoneyDisplayFrameTemplate (Gold/Silver/CopperDisplay): Blizzard's coin glyphs stay, the numbers
-- turn Geist. Blizzard still colours them (red when it's more than you have).
function S.money(mf, size)
    if not mf or mf.waiMoney then return end
    mf.waiMoney = true
    size = size or 11
    local n = mf.GetName and mf:GetName()
    for _, d in ipairs({ "Gold", "Silver", "Copper" }) do
        local b = K.key(mf, d .. "Button") or (n and _G[n .. d .. "Button"])
        if b then
            if b.SetNormalFontObject then b:SetNormalFontObject(K.font("regular", size, C.text)) end
            local fs = textOf(b, n and n .. d .. "Button")
            if fs and fs.SetFontObject then fs:SetFontObject(T.font("regular", size)) end
        end
        local shown = K.key(mf, d .. "Display")
        if shown then S.font(K.key(shown, "Text"), size) end
    end
end

-- Body text in Geist; colour stays Blizzard's unless given.
function S.font(fs, size, c, face)
    if not fs or not fs.SetFontObject then return end
    if c then return K.text(fs, face or "regular", size, c) end
    fs:SetFontObject(T.font(face or "regular", size))
end

-- Buttons --------------------------------------------------------------------------------------------

-- The window's main action (Buy, Send, Trade, Post, Train, Create): the kit's gold button.
local PRIMARY = { primary = true }
function S.primary(b)
    return K.button(b, PRIMARY)
end

-- An icon button (repair, sell junk, guild bank tabs): Blizzard's icon in a recessed square, the
-- slot art gone, a gold wash on hover. When the icon is the button's normal texture (the repair
-- sprite) it stays. Icons are cropped only with `crop`: the repair and junk icons are sprite and
-- atlas regions that new tex coords would break.
function S.iconButton(b, crop)
    if not b or b.waiSkin or K.secure(b) then return b end
    b.waiSkin = "iconbutton"
    local n = b.GetName and b:GetName()
    -- MerchantRepairAllButton's icon is MerchantRepairAllIcon.
    local icon = K.icon(b) or (n and _G[(n:gsub("Button$", "")) .. "Icon"])
    if type(icon) ~= "table" then icon = nil end
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    local own = { [icon or false] = true, [normal or false] = not icon }
    for _, r in ipairs({ b:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and not own[r] then
            local layer = r.GetDrawLayer and r:GetDrawLayer()
            if layer == "BACKGROUND" or layer == "BORDER" then K.hide(r) end
        end
    end
    if icon then
        K.hide(normal)
        K.hide(b.GetPushedTexture and b:GetPushedTexture())
        K.hide(b.GetDisabledTexture and b:GetDisabledTexture())
        if crop and icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    end
    K.hide(K.key(b, "Border"))
    b.waiBorder = K.border(b, nil, C.line, C.inset)
    for g, c in pairs({ GetHighlightTexture = alpha(C.gold, 0.14), GetCheckedTexture = alpha(C.goldSoft, 0.3) }) do
        local t = b[g] and b[g](b)
        if t then
            S.wash(t, c)
            t:ClearAllPoints()
            t:SetAllPoints(b)
        end
    end
    b:HookScript("OnEnter", guard(function() b.waiBorder:SetBorder(C.goldDim) end))
    b:HookScript("OnLeave", guard(function() b.waiBorder:SetBorder(C.line) end))
    return b
end

-- Merchant -------------------------------------------------------------------------------------------
-- Forever's MerchantFrame is the Mainline one: ten wares a page (twelve on buyback) as
-- MerchantItemTemplate rows (slot art, a name plate, ItemButton, MoneyFrame, AltCurrencyFrame), the
-- last sold item, repair and sell-junk icon buttons, page arrows and the money bar. The gear advisor
-- marks upgrades on the item buttons itself (hud/gear/surfaces.lua).

local function merchantRow(r)
    if not r or r.waiSkin then return end
    r.waiSkin = "ware"
    K.strip(r)
    local n = r.GetName and r:GetName()
    local btn = K.key(r, "ItemButton") or K.part(r, "ItemButton")
    K.item(btn)
    S.card(r, btn)
    S.font(K.part(r, "Name"), 11, C.text)
    S.money(K.part(r, "MoneyFrame"))
    local alt = K.part(r, "AltCurrencyFrame")
    if alt then
        for i = 1, 3 do
            local item = K.key(alt, "Item" .. i) or (n and _G[n .. "AltCurrencyFrameItem" .. i])
            S.font(textOf(item), 11)
        end
    end
end

local function rowName(i)
    local r = _G["MerchantItem" .. i]
    return r, r and K.part(r, "Name")
end

-- After every page: names in their quality colour, wares you can't use or afford on a red card.
local function merchantPaint()
    local f = _G.MerchantFrame
    if not f then return end
    local buyback = f.selectedTab == 2
    local per = tonumber(MERCHANT_ITEMS_PER_PAGE) or 10
    local page = tonumber(f.page) or 1
    for i = 1, 12 do
        local r, fs = rowName(i)
        if r and r.waiCard then
            local link, bad
            if buyback then
                link = call(GetBuybackItemLink, i)
            elseif i <= per then
                local index = (page - 1) * per + i
                link = call(GetMerchantItemLink, index)
                local info = C_MerchantFrame and call(C_MerchantFrame.GetItemInfo, index)
                if type(info) == "table" then
                    local price, usable = plain(info.price), plain(info.isUsable)
                    bad = usable == false or (type(price) == "number" and price > (plain(call(GetMoney)) or math.huge))
                end
            end
            r.waiBad = bad and true or false
            drawCard(r)
            if fs then S.paintItem(fs, link) end
        end
    end
    local bb = _G.MerchantBuyBackItem
    if bb and bb.waiCard then
        local count = plain(call(GetNumBuybackItems)) or 0
        S.paintItem(K.part(bb, "Name"), count > 0 and call(GetBuybackItemLink, count) or nil)
    end
end
S.merchantPaint = merchantPaint

M.add("merchant", {
    label = "Merchant",
    hint = "Wares as cards in quality colours, buyback, repair and the money bar",
    frames = { "MerchantFrame" },
    apply = function(_, f)
        K.frame(f)
        K.tabs(f)
        for i = 1, 12 do merchantRow(_G["MerchantItem" .. i]) end
        merchantRow(_G.MerchantBuyBackItem)
        for _, n in ipairs({ "MerchantRepairItemButton", "MerchantRepairAllButton", "MerchantGuildBankRepairButton",
            "MerchantSellAllJunkButton" }) do
            S.iconButton(_G[n])
        end
        S.font(_G.MerchantRepairText, 11, C.muted)
        K.stepper(_G.MerchantPrevPageButton, "left")
        K.stepper(_G.MerchantNextPageButton, "right")
        S.font(_G.MerchantPageText, 11, C.muted)
        for _, n in ipairs({ "MerchantMoneyBg", "MerchantMoneyInset", "MerchantExtraCurrencyBg", "MerchantExtraCurrencyInset" }) do
            S.plate(_G[n])
        end
        S.money(_G.MerchantMoneyFrame, 12)
        K.hook("MerchantFrame_UpdateMerchantInfo", merchantPaint)
        K.hook("MerchantFrame_UpdateBuybackInfo", merchantPaint)
        merchantPaint()
        K.walk(f)
    end,
})
