-- Mail and trade. The inbox is a list (sender in gold Friz while unread, muted once read), the send
-- form recessed fields over a recessed letter, attachments cropped icons in quality borders. Trade is
-- two columns of cards; the green glow Blizzard shows when a side accepts becomes a green hairline,
-- so that signal stays.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins
local S = ns.skinShop

local alpha = T.alpha
local call, plain = S.call, S.plain

-- Mail -------------------------------------------------------------------------------------------------

local INBOX_ROWS = 7

local function inboxRow(i)
    local n = "MailItem" .. i
    local r = _G[n]
    if not r or r.waiSkin then return end
    r.waiSkin = "mail"
    K.strip(r)
    local b = K.key(r, "Button") or _G[n .. "Button"]
    if b then
        K.hide(_G[n .. "ButtonSlot"])
        K.item(b)
    end
    S.listRow(r, b)
    S.font(_G[n .. "Sender"], 12, C.gold, "display")
    S.font(_G[n .. "Subject"], 12, C.text)
    local expire = _G[n .. "ExpireTime"]
    if expire and expire.GetObjectType and expire:GetObjectType() == "FontString" then
        S.font(expire, 10)
    elseif expire then
        S.font((expire.GetFontString and expire:GetFontString()) or _G[n .. "ExpireTimeText"], 10)
    end
end

-- After every inbox page: unread mail gold and bright, read mail muted.
local function inboxPaint()
    local inbox = _G.InboxFrame
    local page = tonumber(inbox and inbox.pageNum) or 1
    local per = tonumber(INBOXITEMS_TO_DISPLAY) or INBOX_ROWS
    for i = 1, per do
        local n = "MailItem" .. i
        local r = _G[n]
        if r and r.waiSkin == "mail" then
            local read = plain(select(9, call(GetInboxHeaderInfo, (page - 1) * per + i)))
            K.paint(_G[n .. "Sender"], read and C.muted or C.gold)
            K.paint(_G[n .. "Subject"], read and C.muted or C.text)
        end
    end
end

-- Letters are written on stationery: it goes, and their text turns off-white on a recessed panel.
-- OpenMailBodyText is a SimpleHTML: colour and font are per text type, and Forever's SetTextColor is
-- (textType, color[, a]) with a Color (a FontString's r, g, b throws). Older clients take r, g, b.
local function body(html)
    if not html then return end
    if not (html.GetObjectType and html:GetObjectType() == "SimpleHTML") then return K.paint(html, C.text) end
    local c = C.text
    if not (CreateColor and pcall(html.SetTextColor, html, "P", CreateColor(c[1], c[2], c[3], 1))) then
        pcall(html.SetTextColor, html, "P", c[1], c[2], c[3])
    end
    pcall(html.SetFontObject, html, "P", T.font("regular", 13))
end

local function letters()
    body(_G.OpenMailBodyText)
    K.ink({ "SendMailBodyEditBox", "OpenMailInvoiceItemLabel", "OpenMailSubject" }, C.text)
    K.ink({ "OpenMailSender.Name" }, C.gold)
    for _, n in ipairs({ "OpenStationeryBackgroundLeft", "OpenStationeryBackgroundRight", "SendStationeryBackgroundLeft",
        "SendStationeryBackgroundRight" }) do K.hide(_G[n]) end
end

local function letterPane(scroll)
    if not scroll then return end
    S.pane(scroll)
    K.scroll(K.key(scroll, "ScrollBar") or (scroll.GetName and scroll:GetName() and _G[scroll:GetName() .. "ScrollBar"]))
end

local function inbox()
    local f = _G.InboxFrame
    if f then K.strip(f) end
    K.hide(_G.InboxFrameBg)
    for i = 1, INBOX_ROWS do inboxRow(i) end
    K.stepper(_G.InboxPrevPageButton, "left")
    K.stepper(_G.InboxNextPageButton, "right")
    S.font(_G.InboxCurrentPage, 11, C.muted)
    S.font(_G.InboxTooMuchMail, 11, C.muted)
    K.hook("InboxFrame_Update", inboxPaint)
    inboxPaint()
end

local function send()
    local f = _G.SendMailFrame
    if f then K.strip(f) end
    for i = 1, 16 do K.item(_G["SendMailAttachment" .. i]) end
    letterPane(_G.SendMailScrollFrame)
    for _, n in ipairs({ "SendMailMoneyBg", "SendMailMoneyInset", "SendMailHorizontalBarLeft", "SendMailHorizontalBarLeft2",
        "SendMailHorizontalBarRight", "SendMailHorizontalBarRight2" }) do
        S.plate(_G[n])
    end
    S.money(_G.SendMailCostMoneyFrame)
    for _, n in ipairs({ "SendMailSendMoneyButton", "SendMailCODButton" }) do
        local b = _G[n]
        if b then
            K.check(b)
            S.font(_G[n .. "Text"] or (b.GetFontString and b:GetFontString()), 12, C.text)
        end
    end
    S.font(_G.SendMailMoneyText, 12, C.muted)
    S.primary(_G.SendMailMailButton)
end

local function openMail(f)
    letterPane(_G.OpenMailScrollFrame)
    for i = 1, 16 do K.item(_G["OpenMailAttachmentButton" .. i]) end
    K.item(_G.OpenMailLetterButton)
    K.item(_G.OpenMailMoneyButton)
    K.hide(_G.OpenMailArithmeticLine)
    local sender = K.key(f, "OpenMailSender") or _G.OpenMailSender
    S.font(sender and K.key(sender, "Name"), 13, C.gold, "display")
    S.font(_G.OpenMailSubject, 12, C.text)
    S.font(_G.OpenMailFromLabel, 11, C.muted)
    S.font(_G.OpenMailSubjectLabel, 11, C.muted)
end

M.add("mail", {
    label = "Mail",
    hint = "Inbox list, the send form and open letters, without the stationery",
    frames = { "MailFrame", "OpenMailFrame" },
    apply = function(_, f, path)
        K.frame(f)
        K.tabs(f)
        if path == "MailFrame" then
            inbox()
            send()
        else
            openMail(f)
        end
        letters()
        K.hook("OpenMail_Update", letters)
        K.walk(f)
    end,
})

-- Trade ------------------------------------------------------------------------------------------------

local SIDES = { Player = "TradePlayer", Recipient = "TradeRecipient" }

local function tradeRow(r)
    if not r or r.waiSkin then return end
    r.waiSkin = "ware"
    K.strip(r)
    local n = r.GetName and r:GetName()
    local btn = K.key(r, "ItemButton") or (n and _G[n .. "ItemButton"])
    K.item(btn)
    S.card(r, btn)
    S.font(n and _G[n .. "Name"], 11, C.text)
end

-- Accepted: Blizzard shows these frames; ours is a green hairline and a faint wash on them.
local function accepted(h)
    if not h or h.waiSkin then return end
    h.waiSkin = "accepted"
    K.strip(h)
    h.waiBorder = K.border(h, nil, alpha(C.uncommon, 0.8), alpha(C.uncommon, 0.06), "ARTWORK")
end

local function tradePaint(id, side)
    local n = SIDES[side] .. "Item" .. id
    local link = call(side == "Player" and GetTradePlayerItemLink or GetTradeTargetItemLink, id)
    S.paintItem(_G[n .. "Name"], link)
end

M.add("trade", {
    label = "Trade",
    hint = "Both sides as cards, a green line when a side accepts",
    frames = { "TradeFrame" },
    apply = function(_, f)
        K.frame(f)
        for i = 1, 7 do
            for _, side in pairs(SIDES) do tradeRow(_G[side .. "Item" .. i]) end
        end
        for _, n in ipairs({ "TradeHighlightPlayer", "TradeHighlightRecipient", "TradeHighlightPlayerEnchant",
            "TradeHighlightRecipientEnchant" }) do
            accepted(_G[n])
        end
        for _, n in ipairs({ "TradeRecipientMoneyBg", "TradeRecipientMoneyInset", "TradePlayerInputMoneyInset",
            "TradePlayerItemsInset", "TradeRecipientItemsInset", "TradePlayerEnchantInset", "TradeRecipientEnchantInset",
            "TradeRecipientBG" }) do
            S.plate(_G[n])
        end
        S.money(_G.TradeRecipientMoneyFrame, 12)
        S.font(_G.TradeFramePlayerNameText, 13, C.gold, "display")
        S.font(_G.TradeFrameRecipientNameText, 13, C.gold, "display")
        S.primary(_G.TradeFrameTradeButton)
        K.hook("TradeFrame_UpdatePlayerItem", function(id) tradePaint(id, "Player") end)
        K.hook("TradeFrame_UpdateTargetItem", function(id) tradePaint(id, "Recipient") end)
        K.walk(f)
    end,
})
