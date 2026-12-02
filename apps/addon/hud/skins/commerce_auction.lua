-- The auction house. Forever loads the Mainline one (Blizzard_AuctionHouseUI, AuctionHouseFrame):
-- a category list, a search bar and ScrollBox result tables, buy and sell panes with an item display,
-- and the money bar. Tables become flat rows with hairlines and gold washes; panes are recessed slate;
-- Buy, Buyout and Post are the gold buttons. The classic AuctionFrame is covered more lightly in case
-- a client has it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins
local S = ns.skinShop

local alpha = T.alpha

-- Mainline -------------------------------------------------------------------------------------------

-- A result row: the stripes go, hover and selection are washes, item cells get bordered icons.
local function resultRow(r)
    K.hide(r.GetNormalTexture and r:GetNormalTexture())
    K.hide(K.key(r, "NormalTexture"))
    S.wash(K.key(r, "HighlightTexture") or (r.GetHighlightTexture and r:GetHighlightTexture()), alpha(C.gold, 0.06))
    S.selected(K.key(r, "SelectedHighlight"), r)
    S.listRow(r)
    if not r.GetChildren then return end
    for _, cell in ipairs({ r:GetChildren() }) do
        if K.key(cell, "Icon") and K.key(cell, "IconBorder") then K.item(cell, { wide = true }) end
        S.font(K.key(cell, "Text"), 12)
    end
end

local function itemList(list)
    if not list or list.waiSkin then return end
    list.waiSkin = "list"
    S.pane(list)
    local head = K.key(list, "HeaderContainer")
    if head then
        local line = T.solid(head, "BACKGROUND", C.line)
        line:SetHeight(T.px())
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
    end
    K.scroll(K.key(list, "ScrollBar"))
    K.list(K.key(list, "ScrollBox"), resultRow)
    S.font(K.key(list, "ResultsText"), 12, C.muted)
    -- Marked skinned, so the window's walk passes it by: its column headers are walked here.
    K.walk(list)
end

-- The category tree: flat rows, the selected one washed gold.
local function categoryRow(r)
    K.hide(K.key(r, "NormalTexture"))
    K.hide(r.GetNormalTexture and r:GetNormalTexture())
    K.hide(K.key(r, "Lines"))
    S.wash(K.key(r, "HighlightTexture") or (r.GetHighlightTexture and r:GetHighlightTexture()), alpha(C.gold, 0.06))
    S.selected(K.key(r, "SelectedTexture"), r)
end

local function itemDisplay(d)
    if not d then return end
    S.pane(d, C.panel)
    K.item(K.key(d, "ItemButton"))
end

-- A buy or sell pane and its item display.
local function pane(p)
    if not p then return end
    S.pane(p)
    itemDisplay(K.key(p, "ItemDisplay"))
    for _, k in ipairs({ "TotalPrice", "UnitPrice", "Deposit" }) do
        local price = K.key(p, k)
        S.money(price and (K.key(price, "MoneyDisplayFrame") or price))
    end
end

local function mainline(f)
    local bar = K.key(f, "SearchBar")
    if bar then
        K.edit(K.key(bar, "SearchBox"))
        K.button(K.key(bar, "SearchButton"))
    end
    local cats = K.key(f, "CategoriesList")
    if cats then
        S.pane(cats)
        K.scroll(K.key(cats, "ScrollBar"))
        K.list(K.key(cats, "ScrollBox"), categoryRow)
    end
    itemList(K.key(K.key(f, "BrowseResultsFrame"), "ItemList"))
    for _, k in ipairs({ "ItemSellList", "CommoditiesSellList" }) do itemList(K.key(f, k)) end

    local cbuy = K.key(f, "CommoditiesBuyFrame")
    if cbuy then
        itemList(K.key(cbuy, "ItemList"))
        local display = K.key(cbuy, "BuyDisplay")
        pane(display)
        S.primary(K.key(display, "BuyButton"))
    end
    local ibuy = K.key(f, "ItemBuyFrame")
    if ibuy then
        itemList(K.key(ibuy, "ItemList"))
        itemDisplay(K.key(ibuy, "ItemDisplay"))
        S.primary(K.key(K.key(ibuy, "BuyoutFrame"), "BuyoutButton"))
    end
    for _, k in ipairs({ "ItemSellFrame", "CommoditiesSellFrame" }) do
        local sell = K.key(f, k)
        pane(sell)
        S.primary(K.key(sell, "PostButton"))
    end
    local mine = K.key(f, "AuctionsFrame")
    if mine then
        for _, k in ipairs({ "SummaryList", "AllAuctionsList", "BidsList", "ItemList", "CommoditiesList" }) do
            local list = K.key(mine, k)
            if list and K.key(list, "HeaderContainer") then itemList(list) elseif list then
                S.pane(list)
                K.scroll(K.key(list, "ScrollBar"))
                K.list(K.key(list, "ScrollBox"), resultRow)
            end
        end
        itemDisplay(K.key(mine, "ItemDisplay"))
        S.primary(K.key(K.key(mine, "BuyoutFrame"), "BuyoutButton"))
    end
    local border = K.key(f, "MoneyFrameBorder")
    if border then
        S.pane(border)
        S.money(K.key(border, "MoneyFrame"), 12)
    end
    S.plate(K.key(f, "MoneyFrameInset"))
    local dialog = K.key(f, "BuyDialog")
    if dialog then
        K.frame(dialog)
        K.walk(dialog)
    end
end

-- Classic ----------------------------------------------------------------------------------------------

local function classicRows(prefix, n)
    for i = 1, n do
        local r = _G[prefix .. i]
        if r and not r.waiSkin then
            r.waiSkin = "row"
            K.strip(r)
            S.listRow(r)
            K.item(_G[prefix .. i .. "Item"])
            S.wash(r.GetHighlightTexture and r:GetHighlightTexture(), alpha(C.gold, 0.06))
        end
    end
end

local function classic()
    for _, n in ipairs({ "AuctionFrameBrowse", "AuctionFrameBid", "AuctionFrameAuctions" }) do K.strip(_G[n]) end
    classicRows("BrowseButton", 8)
    classicRows("BidButton", 9)
    classicRows("AuctionsButton", 9)
    K.item(_G.AuctionsItemButton)
    S.primary(_G.BrowseBuyoutButton)
    S.primary(_G.AuctionsCreateAuctionButton)
    S.money(_G.AuctionFrameMoneyFrame, 12)
end

M.add("auction", {
    label = "Auction house",
    hint = "Categories, result tables, buy and sell panes and the money bar",
    frames = { "AuctionHouseFrame", "AuctionFrame" },
    apply = function(_, f, path)
        K.frame(f)
        K.tabs(f)
        if path == "AuctionHouseFrame" then mainline(f) else classic() end
        K.walk(f)
    end,
})
