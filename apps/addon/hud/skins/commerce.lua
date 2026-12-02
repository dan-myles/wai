-- Buying, selling and swapping: merchant, mail, trade, the auction house, bank, trainers and
-- professions. Item buttons get square icons in quality borders; the slot and name-plate art goes.

local _, ns = ...
local E = ns.E
local C = E.C
local K = ns.skinKit
local M = E.modules.skins

-- A merchant / buyback row: its slot and name plate go, the item button gets the wai icon.
local function row(r)
    if not r then return end
    K.strip(r)
    K.item(K.key(r, "ItemButton") or K.part(r, "ItemButton"))
end

M.add("merchant", {
    label = "Merchant",
    hint = "Items, buyback, repair and tabs",
    frames = { "MerchantFrame" },
    apply = M.window(function()
        for i = 1, 12 do row(_G["MerchantItem" .. i]) end
        row(_G.MerchantBuyBackItem)
        for _, n in ipairs({ "MerchantRepairItemButton", "MerchantRepairAllButton", "MerchantGuildBankRepairButton",
            "MerchantSellAllJunkButton" }) do
            local b = _G[n]
            if b and not b.waiSkin then
                b.waiSkin = "icon"
                b.waiBorder = K.border(b, nil, C.line)
            end
        end
        for _, n in ipairs({ "MerchantMoneyBg", "MerchantMoneyInset", "MerchantExtraCurrencyBg", "MerchantExtraCurrencyInset" }) do
            local p = _G[n]
            if p then K.strip(p) end
        end
    end),
})

-- Letters are written on stationery: it goes, and their text turns off-white.
local function letters()
    K.ink({ "OpenMailBodyText", "SendMailBodyEditBox", "OpenMailInvoiceItemLabel", "OpenMailSender.Name",
        "OpenMailSubject" }, C.text)
    for _, n in ipairs({ "OpenStationeryBackgroundLeft", "OpenStationeryBackgroundRight", "SendStationeryBackgroundLeft",
        "SendStationeryBackgroundRight" }) do K.hide(_G[n]) end
end

M.add("mail", {
    label = "Mail",
    hint = "Inbox, sending and open letters",
    frames = { "MailFrame", "OpenMailFrame" },
    apply = function(_, f, path)
        K.frame(f)
        K.tabs(f)
        if path == "MailFrame" then
            for i = 1, 7 do
                local item = _G["MailItem" .. i]
                if item then
                    K.strip(item)
                    K.item(K.key(item, "Button") or _G["MailItem" .. i .. "Button"])
                end
            end
            for i = 1, 16 do K.item(_G["SendMailAttachment" .. i]) end
            local send = _G.SendMailFrame
            if send then K.strip(send) end
            K.inset(_G.InboxFrameInset or _G.MailFrameInset)
        else
            for i = 1, 16 do K.item(_G["OpenMailAttachmentButton" .. i]) end
            K.item(_G.OpenMailLetterButton)
            K.item(_G.OpenMailMoneyButton)
            local scroll = _G.OpenMailScrollFrame
            if scroll then K.strip(scroll) end
        end
        letters()
        K.hook("OpenMail_Update", letters)
        K.walk(f)
    end,
})

M.add("trade", {
    label = "Trade",
    frames = { "TradeFrame" },
    apply = M.window(function()
        for i = 1, 7 do
            for _, side in ipairs({ "Player", "Recipient" }) do
                local slot = _G["Trade" .. side .. "Item" .. i]
                if slot then
                    K.strip(slot)
                    K.item(_G["Trade" .. side .. "Item" .. i .. "ItemButton"])
                end
            end
        end
        for _, n in ipairs({ "TradeHighlightPlayer", "TradeHighlightRecipient", "TradeHighlightPlayerEnchant",
            "TradeHighlightRecipientEnchant", "TradeRecipientMoneyBg", "TradePlayerInputMoneyInset" }) do
            local p = _G[n]
            if p then K.strip(p) end
        end
    end),
})

-- Forever ships the Mainline auction house (Blizzard_AuctionHouseUI); the classic AuctionFrame is
-- covered too. Item lists are ScrollBoxes and keep their own rows.
M.add("auction", {
    label = "Auction house",
    frames = { "AuctionHouseFrame", "AuctionFrame" },
    apply = M.window(function(_, f)
        local bar = K.key(f, "SearchBar")
        if bar then
            K.edit(K.key(bar, "SearchBox"))
            K.button(K.key(bar, "SearchButton"))
            K.button(K.key(bar, "FilterButton"))
        end
        for _, k in ipairs({ "ItemSellFrame", "CommoditiesSellFrame" }) do
            local sell = K.key(f, k)
            if sell and K.key(sell, "ItemDisplay") then K.item(K.key(K.key(sell, "ItemDisplay"), "ItemButton")) end
        end
    end),
})

-- The bags part draws its own bank; then Blizzard's is never shown.
M.add("bank", {
    label = "Bank",
    hint = "Only when the wai bags aren't running",
    frames = { "BankFrame" },
    when = function() return not M.active("bags") end,
    apply = M.window(function()
        for i = 1, 28 do K.item(_G["BankFrameItem" .. i]) end
        for i = 1, 7 do K.item(_G["BankSlotsFrame"] and _G.BankSlotsFrame["Bag" .. i]) end
    end),
})

M.add("guildbank", {
    label = "Guild bank",
    frames = { "GuildBankFrame" },
    apply = M.window(),
})

-- Trainer rows are pooled in a ScrollBox: their icons get cropped as they appear.
M.add("trainer", {
    label = "Trainer",
    frames = { "ClassTrainerFrame" },
    apply = M.window(function(_, f)
        K.item(_G.ClassTrainerFrameSkillStepButton, { wide = true })
        K.inset(K.key(f, "BottomInset"))
        K.list(K.key(f, "ScrollBox"), function(r)
            local icon = r.icon or K.key(r, "Icon")
            if icon and icon.SetTexCoord then
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                K.border(r, K.rect(r, icon, -1, 1, 1, -1), C.line)
            end
        end)
    end),
})

M.add("professions", {
    label = "Professions",
    frames = { "ProfessionsFrame", "ProfessionsBookFrame", "TradeSkillFrame", "CraftFrame" },
    apply = M.window(),
})
