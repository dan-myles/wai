-- Commerce skins: merchant, mail, trade, the auction house, trainer, professions and the guild bank
-- on retail-shaped stubs. Every Blizzard art texture is marked (`art`), and each window is swept to
-- check none is left showing; layouts, quality colours, primary buttons and the post-hooks that keep
-- pooled rows skinned are asserted per window. The windows are built in `run` (the skins suite owns
-- the login-time frames of the same names), then skinned with M.try.

local SOLID = "Interface\\Buttons\\WHITE8X8"

-- Retail-shaped builders ---------------------------------------------------------------------------
local function art(parent, key, layer, name)
  local t = parent:CreateTexture(name, layer or "BACKGROUND")
  t:SetAtlas("blizzard-art")
  t.art = true
  if key then parent[key] = t end
  if name then _G[name] = t end
  return t
end

local function content(parent, key, layer, name)
  local t = parent:CreateTexture(name, layer or "ARTWORK")
  if key then parent[key] = t end
  if name then _G[name] = t end
  return t
end

local function fs(parent, key, name, s)
  local f = parent:CreateFontString(name)
  f.text = s or ""
  if key then parent[key] = f end
  if name then _G[name] = f end
  return f
end

local function nineSlice(parent, key)
  local n = CreateFrame("Frame", nil, parent)
  n.artFrame = true
  parent[key or "NineSlice"] = n
  return n
end

local function states(b)
  local n, p, h, d = art(b, nil, "ARTWORK"), art(b, nil, "ARTWORK"), art(b, nil, "HIGHLIGHT"), art(b, nil, "ARTWORK")
  b.GetNormalTexture = function() return n end
  b.GetPushedTexture = function() return p end
  b.GetHighlightTexture = function() return h end
  b.GetDisabledTexture = function() return d end
end

local function enable(b)
  b.IsEnabled = function() return not b.off end
  b.Disable = function() b.off = true if b.scripts.OnDisable then b.scripts.OnDisable(b) end end
  b.Enable = function() b.off = false if b.scripts.OnEnable then b.scripts.OnEnable(b) end end
end

-- UIPanelButtonTemplate.
local function button(parent, name, key, caption)
  local b = CreateFrame("Button", name, parent)
  if key then parent[key] = b end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do art(b, k) end
  states(b)
  b.Text = fs(b, nil, nil, caption or "Okay")
  b.GetFontString = function() return b.Text end
  b.GetText = function() return b.Text.text end
  enable(b)
  return b
end

-- ItemButtonTemplate: icon, slot art and a quality border Blizzard colours.
local function item(parent, name, key)
  local b = CreateFrame("Button", name, parent)
  if key then parent[key] = b end
  b.icon = content(b, nil, "BORDER", name and name .. "IconTexture")
  b.IconBorder = art(b, nil, "OVERLAY")
  local n = art(b, nil, "ARTWORK")
  b.GetNormalTexture = function() return n end
  return b
end

-- SmallMoneyFrameTemplate: three denominations, each a number and a coin glyph.
local function money(parent, name, key)
  local m = CreateFrame("Frame", name, parent)
  if key then parent[key] = m end
  for _, d in ipairs({ "Gold", "Silver", "Copper" }) do
    local b = CreateFrame("Button", name and name .. d .. "Button", m)
    m[d .. "Button"] = b
    b.Text = fs(b, nil, nil, "1")
    b.GetFontString = function() return b.Text end
    b.coin = content(b)
    b.SetNormalFontObject = function(self, f) self.normalFont = f end
  end
  return m
end

-- InputBoxTemplate / MoneyInputFrame boxes: Left/Middle/Right art around an edit box.
local function edit(parent, name, key)
  local e = CreateFrame("EditBox", name, parent)
  if key then parent[key] = e end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do art(e, k) end
  return e
end

local function tab(parent, name, caption)
  local t = CreateFrame("Button", name, parent)
  for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do art(t, k) end
  local h = art(t, nil, "HIGHLIGHT")
  t.GetHighlightTexture = function() return h end
  t.Text = fs(t, nil, nil, caption)
  enable(t)
  return t
end

-- ButtonFrameTemplate: NineSlice, Bg, portrait, title, ×, inset.
local function window(name, title, ntabs)
  local f = CreateFrame("Frame", name, UIParent)
  nineSlice(f)
  art(f, "Bg")
  art(f, "TopTileStreaks")
  f.PortraitContainer = CreateFrame("Frame", nil, f)
  f.PortraitContainer.portrait = content(f.PortraitContainer)
  f.TitleContainer = CreateFrame("Frame", nil, f)
  f.TitleContainer.TitleText = fs(f.TitleContainer, nil, nil, title)
  f.CloseButton = CreateFrame("Button", nil, f)
  states(f.CloseButton)
  f.Inset = CreateFrame("Frame", nil, f)
  art(f.Inset, "Bg")
  nineSlice(f.Inset)
  for i = 1, ntabs or 0 do tab(f, name .. "Tab" .. i, "Tab " .. i) end
  f:Hide()
  return f
end

-- A ScrollBox with rows made by `make`.
local function scrollBox(parent, key, make, n)
  local box = CreateFrame("Frame", nil, parent)
  parent[key or "ScrollBox"] = box
  box.rows = {}
  for i = 1, n or 3 do box.rows[i] = make(box, i) end
  box.ForEachFrame = function(self, fn) for _, r in ipairs(self.rows) do fn(r) end end
  box.Update = function() end
  return box
end

local function pager(name, parent)
  local b = CreateFrame("Button", name, parent)
  states(b)
  enable(b)
  return b
end

return {
  stubs = function(W)
    -- Blizzard's update functions the skins post-hook. Hooks are installed once (K.hook), at login,
    -- so these must exist before it.
    for _, n in ipairs({ "InboxFrame_Update", "OpenMail_Update", "TradeFrame_UpdatePlayerItem", "TradeFrame_UpdateTargetItem" }) do
      _G[n] = _G[n] or function() end
    end
    _G.MerchantFrame_UpdateMerchantInfo = _G.MerchantFrame_UpdateMerchantInfo or function() end
    _G.MerchantFrame_UpdateBuybackInfo = _G.MerchantFrame_UpdateBuybackInfo or function() end
    _G.MERCHANT_ITEMS_PER_PAGE = 10
  end,

  run = function(t)
    local E, W = t.E, t.W
    local T, C = E.T, E.C
    local K = t.ns.skinKit
    local S = t.ns.skinShop
    local M = E.modules.skins
    local function same(a, b)
      return a and b and math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01
    end
    t.ok(S, "commerce helpers loaded")

    -- APIs swapped in for this suite and put back at the end.
    local saved = {}
    local function swap(k, v) if saved[k] == nil then saved[k] = { _G[k] } end _G[k] = v end
    local QUALITY = { ["item:1"] = 4, ["item:2"] = 1, ["item:3"] = 2, ["item:4"] = 2, ["item:9"] = 3 }
    local COLORS = { [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 } }
    local cItem = {}
    for k, v in pairs(C_Item or {}) do cItem[k] = v end
    cItem.GetItemQualityByID = function(link) return QUALITY[link] end
    cItem.GetItemQualityColor = function(q) local c = COLORS[q] or { 1, 1, 1 } return c[1], c[2], c[3] end
    swap("C_Item", cItem)

    -- Every marked Blizzard texture under `f` is hidden or turned into a wai wash.
    local function noArt(f, what, seen)
      seen = seen or {}
      if seen[f] then return end
      seen[f] = true
      for _, r in ipairs(f.regions) do
        if r.art and not (r.alpha == 0 or r.texture == SOLID) then
          t.ok(false, what .. ": Blizzard art left on " .. tostring(f.name or f.kind) .. " (" .. tostring(r.name or r.layer) .. ")")
        end
      end
      for _, c in ipairs(f.children) do
        if c.artFrame and c.alpha ~= 0 then t.ok(false, what .. ": NineSlice left on " .. tostring(f.name or f.kind)) end
        noArt(c, what, seen)
      end
    end
    local function skin(key, path)
      M.done[path] = nil
      return M.try(key)
    end
    local function hover(b, on) b.scripts[on and "OnEnter" or "OnLeave"](b) end

    -- A primary (gold) button: gold fill with ink text, brighter on hover, slate when disabled.
    local function primary(b, what)
      t.eq(b.waiSkin, "button", what .. " skinned")
      t.ok(same(b.waiBorder.fill.color, C.goldSoft), what .. ": the gold button")
      t.ok(same(b.Text.textColor, C.ink), what .. ": ink text")
      hover(b, true)
      t.ok(not same(b.waiBorder.fill.color, C.goldSoft) and same(b.Text.textColor, C.ink), what .. ": brighter on hover")
      hover(b, false)
      b:Disable()
      t.ok(same(b.waiBorder.fill.color, C.panel) and same(b.Text.textColor, C.subtle), what .. ": slate when disabled")
      b:Enable()
      t.ok(same(b.waiBorder.fill.color, C.goldSoft), what .. ": gold again when enabled")
    end

    -- Merchant ---------------------------------------------------------------------------------------
    local mf = window("MerchantFrame", "Merchant", 2)
    mf.selectedTab, mf.page = 1, 1
    local function ware(n)
      local r = CreateFrame("Frame", n, mf)
      art(r, "SlotTexture", "BORDER", n .. "SlotTexture")
      art(r, "NameFrame", "BORDER", n .. "NameFrame")
      fs(r, "Name", n .. "Name", n)
      r.ItemButton = item(r, n .. "ItemButton")
      r.MoneyFrame = money(r, n .. "MoneyFrame")
      r.AltCurrencyFrame = CreateFrame("Frame", n .. "AltCurrencyFrame", r)
      return r
    end
    for i = 1, 12 do ware("MerchantItem" .. i) end
    ware("MerchantBuyBackItem")
    -- Repair all: a separate icon over quick-slot art; repair one: the icon is the normal texture.
    local all = CreateFrame("Button", "MerchantRepairAllButton", mf)
    states(all)
    content(all, nil, "ARTWORK", "MerchantRepairAllIcon")
    local one = CreateFrame("Button", "MerchantRepairItemButton", mf)
    local oneIcon = content(one)
    one.GetNormalTexture = function() return oneIcon end
    local oneHl = art(one, nil, "HIGHLIGHT")
    one.GetHighlightTexture = function() return oneHl end
    local junk = CreateFrame("Button", "MerchantSellAllJunkButton", mf)
    states(junk)
    content(junk, "Icon")
    art(junk, nil, "BACKGROUND")
    fs(mf, nil, "MerchantRepairText", "Repair")
    pager("MerchantPrevPageButton", mf)
    pager("MerchantNextPageButton", mf)
    fs(mf, nil, "MerchantPageText", "Page 1 of 2")
    art(mf, nil, "BACKGROUND", "MerchantMoneyBg")
    local moneyInset = CreateFrame("Frame", "MerchantMoneyInset", mf)
    nineSlice(moneyInset)
    art(moneyInset, "Bg")
    money(mf, "MerchantMoneyFrame")
    button(mf, nil, nil, "Filter")

    local links = { "item:1", "item:2", "item:3", "item:4" }
    local infos = { {}, {}, { isUsable = false }, { price = GetMoney() + 1 } }
    swap("GetMerchantItemLink", function(i) return links[i] end)
    C_MerchantFrame = C_MerchantFrame or {}
    local getInfo = C_MerchantFrame.GetItemInfo
    C_MerchantFrame.GetItemInfo = function(i) return infos[i] end
    swap("GetBuybackItemLink", function(i) return i == 1 and "item:9" or nil end)
    swap("GetNumBuybackItems", function() return 1 end)

    t.eq(skin("merchant", "MerchantFrame"), "done", "merchant skinned")
    t.eq(mf.waiSkin, "frame", "merchant window in the wai panel")
    t.eq(_G.MerchantFrameTab1.waiSkin, "tab", "merchant tabs")
    local r1 = _G.MerchantItem1
    t.eq(r1.SlotTexture.alpha, 0, "slot art hidden")
    t.eq(r1.NameFrame.alpha, 0, "name plate hidden")
    t.ok(r1.waiCard, "ware on a card")
    t.eq(r1.ItemButton.waiSkin, "item", "ware icon skinned")
    t.eq(r1.Name.font, T.font("regular", 11), "ware name in Geist")
    t.eq(r1.MoneyFrame.GoldButton.Text.font, T.font("regular", 11), "price in Geist")
    t.eq(r1.MoneyFrame.GoldButton.coin.alpha, 1, "coin glyphs stay")
    _G.MerchantFrame_UpdateMerchantInfo()
    t.ok(same(r1.Name.textColor, COLORS[4]), "epic ware name in epic purple")
    t.ok(same(_G.MerchantItem2.Name.textColor, C.text), "common ware name in body text")
    t.ok(same(_G.MerchantItem3.waiCard.fill.color, C.redBg), "unusable ware on a red card")
    t.ok(same(_G.MerchantItem4.waiCard.fill.color, C.redBg), "unaffordable ware on a red card")
    t.ok(same(r1.waiCard.fill.color, C.panel), "usable ware on slate")
    t.ok(same(_G.MerchantBuyBackItem.Name.textColor, COLORS[3]), "last sold item in its quality colour")
    hover(r1.ItemButton, true)
    t.ok(same(r1.waiCard.edges[1].color, C.goldDim), "card hairline gold on hover")
    hover(r1.ItemButton, false)
    t.ok(same(r1.waiCard.edges[1].color, C.line), "card hairline back on leave")
    mf.selectedTab = 2
    _G.MerchantFrame_UpdateBuybackInfo()
    t.ok(same(r1.Name.textColor, COLORS[3]), "buyback names by quality")
    t.ok(same(_G.MerchantItem3.waiCard.fill.color, C.panel), "buyback cards never red")
    mf.selectedTab = 1
    t.eq(all.waiSkin, "iconbutton", "repair all is an icon button")
    t.eq(all:GetNormalTexture().alpha, 0, "repair all's slot art hidden")
    t.eq(_G.MerchantRepairAllIcon.alpha, 1, "repair all's icon kept")
    t.eq(all:GetHighlightTexture().texture, SOLID, "repair all's highlight is a wash")
    t.eq(oneIcon.alpha, 1, "repair one's icon (its normal texture) kept")
    t.eq(junk.Icon.alpha, 1, "sell junk's icon kept")
    local prev = _G.MerchantPrevPageButton
    t.eq(prev.waiSkin, "stepper", "page arrows are the kit's steppers")
    prev:Disable()
    t.ok(same(prev.waiArrow.color, C.subtle), "disabled page arrow subtle")
    prev:Enable()
    t.ok(same(prev.waiArrow.color, C.goldSoft), "page arrow goldSoft")
    t.ok(same(_G.MerchantPageText.textColor, C.muted), "page text muted")
    t.eq(moneyInset.waiSkin, "inset", "money bar recessed")
    t.eq(_G.MerchantMoneyFrame.GoldButton.Text.font, T.font("regular", 12), "your money in Geist")
    noArt(mf, "merchant")
    C_MerchantFrame.GetItemInfo = getInfo

    -- Mail -------------------------------------------------------------------------------------------
    local mail = window("MailFrame", "Mail", 2)
    local inbox = CreateFrame("Frame", "InboxFrame", mail)
    inbox.pageNum = 1
    art(inbox, nil, "BACKGROUND", "InboxFrameBg")
    for i = 1, 7 do
      local n = "MailItem" .. i
      local r = CreateFrame("Frame", n, inbox)
      art(r)
      local b = item(r, n .. "Button")
      content(b, nil, "BORDER", n .. "ButtonIcon")
      art(b, nil, "BACKGROUND", n .. "ButtonSlot")
      fs(r, nil, n .. "Sender", "Sender " .. i)
      fs(r, nil, n .. "Subject", "Subject " .. i)
      fs(r, nil, n .. "ExpireTime", "29 days")
    end
    pager("InboxPrevPageButton", inbox)
    pager("InboxNextPageButton", inbox)
    button(inbox, "OpenAllMail", nil, "Open All")
    local send = CreateFrame("Frame", "SendMailFrame", mail)
    art(send)
    for i = 1, 12 do item(send, "SendMailAttachment" .. i) end
    local body = CreateFrame("ScrollFrame", "SendMailScrollFrame", send)
    art(body)
    CreateFrame("EditBox", "SendMailBodyEditBox", body)
    art(send, nil, "BACKGROUND", "SendStationeryBackgroundLeft")
    edit(send, "SendMailNameEditBox")
    local sendMoney = CreateFrame("Frame", "SendMailMoneyFrame", send)
    edit(sendMoney, "SendMailMoneyGold")
    local radio = CreateFrame("CheckButton", "SendMailSendMoneyButton", send)
    states(radio)
    local checked = art(radio, nil, "ARTWORK")
    radio.GetCheckedTexture = function() return checked end
    fs(radio, nil, "SendMailSendMoneyButtonText", "Send Money")
    money(send, "SendMailCostMoneyFrame")
    button(send, "SendMailMailButton", nil, "Send")
    button(send, "SendMailCancelButton", nil, "Cancel")

    local letter = window("OpenMailFrame", "Letter", 0)
    local scroll = CreateFrame("ScrollFrame", "OpenMailScrollFrame", letter)
    art(scroll)
    -- The letter body is a SimpleHTML: like Forever's, SetTextColor is (textType, color[, a]) and
    -- throws on anything else (a FontString's r, g, b).
    local html = CreateFrame("SimpleHTML", "OpenMailBodyText", scroll)
    html.colors = {}
    html.SetTextColor = function(self, kind, c)
      if type(kind) ~= "string" or type(c) ~= "table" then error("Usage: self:SetTextColor(textType, color [, a])") end
      self.colors[kind] = { c.r, c.g, c.b }
    end
    art(letter, nil, "BACKGROUND", "OpenStationeryBackgroundLeft")
    letter.OpenMailSender = CreateFrame("Frame", "OpenMailSender", letter)
    fs(letter.OpenMailSender, "Name", nil, "Brannoc")
    for i = 1, 3 do item(letter, "OpenMailAttachmentButton" .. i) end
    button(letter, "OpenMailReplyButton", nil, "Reply")
    button(letter, "OpenMailDeleteButton", nil, "Delete")

    swap("GetInboxHeaderInfo", function(i)
      return nil, nil, "Sender " .. i, "Subject " .. i, 0, 0, 29, 1, i == 2
    end)
    M.done.OpenMailFrame = nil
    t.eq(skin("mail", "MailFrame"), "done", "mail and the open letter skinned")
    local m1 = _G.MailItem1
    t.eq(m1.waiSkin, "mail", "inbox row skinned")
    t.eq(_G.MailItem1Button.waiSkin, "item", "inbox icon skinned")
    t.eq(_G.MailItem1ButtonSlot.alpha, 0, "inbox slot art hidden")
    t.ok(m1.waiLine, "inbox rows divided by a hairline")
    hover(_G.MailItem1Button, true)
    t.ok(m1.waiHoverWash:IsShown(), "inbox row washed on hover")
    hover(_G.MailItem1Button, false)
    _G.InboxFrame_Update()
    t.ok(same(_G.MailItem1Sender.textColor, C.gold), "unread mail: sender gold")
    t.ok(same(_G.MailItem2Sender.textColor, C.muted) and same(_G.MailItem2Subject.textColor, C.muted), "read mail muted")
    t.eq(_G.InboxPrevPageButton.waiSkin, "stepper", "inbox page arrows")
    t.eq(_G.OpenAllMail.waiSkin, "button", "Open All is an outline button")
    t.eq(_G.SendMailAttachment1.waiSkin, "item", "attachments skinned")
    t.eq(_G.SendStationeryBackgroundLeft.alpha, 0, "stationery gone")
    t.ok(_G.SendMailScrollFrame.waiPane, "the letter on a recessed panel")
    t.eq(_G.SendMailNameEditBox.waiSkin, "edit", "recipient field inset")
    t.eq(_G.SendMailMoneyGold.waiSkin, "edit", "money input inset")
    t.eq(radio.waiSkin, "check", "send money / COD radio skinned")
    primary(_G.SendMailMailButton, "Send")
    t.eq(_G.SendMailCancelButton.waiSkin, "button", "Cancel is an outline button")
    t.ok(same(html.colors.P, C.text), "letter text off-white (SimpleHTML P)")
    t.ok(same(letter.OpenMailSender.Name.textColor, C.gold), "sender gold")
    t.eq(_G.OpenMailAttachmentButton1.waiSkin, "item", "letter attachments skinned")
    noArt(mail, "mail")
    noArt(letter, "letter")

    -- Trade ------------------------------------------------------------------------------------------
    local trade = window("TradeFrame", "Trade", 0)
    for _, side in ipairs({ "TradePlayer", "TradeRecipient" }) do
      for i = 1, 7 do
        local n = side .. "Item" .. i
        local r = CreateFrame("Frame", n, trade)
        art(r, nil, "BORDER", n .. "SlotTexture")
        art(r, nil, "BORDER", n .. "NameFrame")
        fs(r, nil, n .. "Name", "")
        item(r, n .. "ItemButton")
      end
    end
    for _, n in ipairs({ "TradeHighlightPlayer", "TradeHighlightRecipient" }) do
      local h = CreateFrame("Frame", n, trade)
      art(h, nil, "ARTWORK", n .. "Top")
      art(h, nil, "ARTWORK", n .. "Middle")
      h:Hide()
    end
    fs(trade, nil, "TradeFramePlayerNameText", "Sylvaeth")
    money(trade, "TradeRecipientMoneyFrame")
    local tradeInput = CreateFrame("Frame", "TradePlayerInputMoneyFrame", trade)
    edit(tradeInput, "TradePlayerInputMoneyFrameGold")
    button(trade, "TradeFrameTradeButton", nil, "Trade")
    button(trade, "TradeFrameCancelButton", nil, "Cancel")
    swap("GetTradePlayerItemLink", function(i) return i == 1 and "item:1" or nil end)
    t.eq(skin("trade", "TradeFrame"), "done", "trade skinned")
    t.ok(_G.TradePlayerItem1.waiCard and _G.TradeRecipientItem7.waiCard, "both sides as cards")
    t.eq(_G.TradePlayerItem1ItemButton.waiSkin, "item", "trade slot icon skinned")
    local glow = _G.TradeHighlightPlayer
    t.eq(_G.TradeHighlightPlayerTop.alpha, 0, "accept glow art hidden")
    t.ok(glow.waiBorder and same(glow.waiBorder.edges[1].color, C.uncommon), "accepted: a green hairline instead")
    t.ok(not glow:IsShown(), "the accept signal stays Blizzard's to show")
    _G.TradeFrame_UpdatePlayerItem(1)
    t.ok(same(_G.TradePlayerItem1Name.textColor, COLORS[4]), "trade item name in its quality colour")
    t.ok(same(_G.TradeFramePlayerNameText.textColor, C.gold), "trader names gold")
    t.eq(_G.TradePlayerInputMoneyFrameGold.waiSkin, "edit", "money offer inset")
    primary(_G.TradeFrameTradeButton, "Trade")
    noArt(trade, "trade")

    -- Auction house ----------------------------------------------------------------------------------
    local ah = window("AuctionHouseFrame", "Auction House", 0)
    ah.Tabs = { tab(ah, nil, "Buy"), tab(ah, nil, "Sell"), tab(ah, nil, "Auctions") }
    ah.SearchBar = CreateFrame("Frame", nil, ah)
    edit(ah.SearchBar, nil, "SearchBox")
    button(ah.SearchBar, nil, "SearchButton", "Search")
    ah.CategoriesList = CreateFrame("Frame", nil, ah)
    nineSlice(ah.CategoriesList)
    art(ah.CategoriesList, "Background")
    scrollBox(ah.CategoriesList, nil, function(box)
      local b = CreateFrame("Button", nil, box)
      art(b, "NormalTexture", "BORDER")
      art(b, "HighlightTexture", "HIGHLIGHT")
      art(b, "SelectedTexture", "ARTWORK")
      art(b, "Lines", "BACKGROUND")
      fs(b, "Text", nil, "Weapons")
      return b
    end)
    local function list(parent, key)
      local l = CreateFrame("Frame", nil, parent)
      parent[key or "ItemList"] = l
      nineSlice(l)
      art(l, "Background")
      l.HeaderContainer = CreateFrame("Frame", nil, l)
      for _, h in ipairs({ "Name", "Price" }) do
        local b = CreateFrame("Button", nil, l.HeaderContainer)
        for _, k in ipairs({ "Left", "Middle", "Right" }) do art(b, k) end
        content(b, "Arrow")
        fs(b, "Text", nil, h)
      end
      scrollBox(l, nil, function(box)
        local r = CreateFrame("Button", nil, box)
        art(r, "NormalTexture", "BACKGROUND")
        art(r, "HighlightTexture", "HIGHLIGHT")
        art(r, "SelectedHighlight", "ARTWORK")
        local cell = CreateFrame("Frame", nil, r)
        content(cell, "Icon")
        art(cell, "IconBorder", "OVERLAY")
        fs(cell, "Text", nil, "Copper Ore")
        return r
      end)
      return l
    end
    ah.BrowseResultsFrame = CreateFrame("Frame", nil, ah)
    list(ah.BrowseResultsFrame)
    local function display(parent)
      local d = CreateFrame("Frame", nil, parent)
      parent.ItemDisplay = d
      nineSlice(d)
      art(d, "Background")
      item(d, nil, "ItemButton")
      return d
    end
    ah.ItemSellFrame = CreateFrame("Frame", nil, ah)
    nineSlice(ah.ItemSellFrame)
    art(ah.ItemSellFrame, "Background")
    display(ah.ItemSellFrame)
    local price = CreateFrame("Frame", nil, ah.ItemSellFrame)
    ah.ItemSellFrame.PriceInput = price
    edit(price, nil, "GoldBox")
    button(ah.ItemSellFrame, nil, "PostButton", "Post")
    ah.CommoditiesBuyFrame = CreateFrame("Frame", nil, ah)
    list(ah.CommoditiesBuyFrame)
    ah.CommoditiesBuyFrame.BuyDisplay = CreateFrame("Frame", nil, ah.CommoditiesBuyFrame)
    nineSlice(ah.CommoditiesBuyFrame.BuyDisplay)
    display(ah.CommoditiesBuyFrame.BuyDisplay)
    button(ah.CommoditiesBuyFrame.BuyDisplay, nil, "BuyButton", "Buy Now")
    ah.MoneyFrameBorder = CreateFrame("Frame", nil, ah)
    art(ah.MoneyFrameBorder)
    money(ah.MoneyFrameBorder, nil, "MoneyFrame")

    t.eq(skin("auction", "AuctionHouseFrame"), "waiting", "auction house skinned (no classic frame here)")
    t.eq(ah.Tabs[2].waiSkin, "tab", "auction tabs")
    t.eq(ah.SearchBar.SearchBox.waiSkin, "edit", "search field inset")
    local cat = ah.CategoriesList.ScrollBox.rows[1]
    t.eq(cat.NormalTexture.alpha, 0, "category button art hidden")
    t.eq(cat.SelectedTexture.texture, SOLID, "selected category is a gold wash")
    cat.SelectedTexture:SetAtlas("auctionhouse-nav-button-select")
    t.eq(cat.SelectedTexture.texture, SOLID, "re-atlased selection stays a wash")
    local row = ah.BrowseResultsFrame.ItemList.ScrollBox.rows[1]
    t.eq(row.NormalTexture.alpha, 0, "result row stripes hidden")
    t.eq(row.SelectedHighlight.texture, SOLID, "selected result is a gold wash")
    local edgeBar = row.SelectedHighlight.waiBar
    t.ok(edgeBar and same(edgeBar.color, C.goldSoft) and edgeBar:IsShown(), "selected result has the goldSoft edge")
    row.SelectedHighlight:Hide()
    t.ok(not edgeBar:IsShown(), "the edge follows Blizzard's selection")
    row.SelectedHighlight:Show()
    t.ok(row.waiLine, "results divided by hairlines")
    local cell = row.children[1]
    t.eq(cell.waiSkin, "item", "result icon in a quality border")
    cell.IconBorder:SetVertexColor(0.64, 0.21, 0.93)
    t.ok(same(cell.waiBorder.edges[1].color, COLORS[4]), "result quality mirrored")
    t.eq(cell.Text.font, T.font("regular", 12), "result text in Geist")
    -- A row the ScrollBox makes later is skinned on its next Update.
    local late = ah.BrowseResultsFrame.ItemList.ScrollBox
    late.rows[#late.rows + 1] = (function()
      local r = CreateFrame("Button", nil, late)
      art(r, "NormalTexture", "BACKGROUND")
      return r
    end)()
    late:Update()
    t.eq(late.rows[#late.rows].NormalTexture.alpha, 0, "pooled rows skinned as they appear")
    t.eq(ah.BrowseResultsFrame.ItemList.HeaderContainer.children[1].waiSkin, "header", "column headers flat")
    t.eq(ah.ItemSellFrame.ItemDisplay.ItemButton.waiSkin, "item", "sell item display skinned")
    t.eq(price.GoldBox.waiSkin, "edit", "price input inset")
    primary(ah.ItemSellFrame.PostButton, "Post")
    primary(ah.CommoditiesBuyFrame.BuyDisplay.BuyButton, "Buy Now")
    t.eq(ah.MoneyFrameBorder.MoneyFrame.GoldButton.Text.font, T.font("regular", 12), "auction money in Geist")
    noArt(ah, "auction house")

    -- Trainer ----------------------------------------------------------------------------------------
    local trainer = window("ClassTrainerFrame", "Trainer", 0)
    trainer.BottomInset = CreateFrame("Frame", nil, trainer)
    nineSlice(trainer.BottomInset)
    art(trainer.BottomInset, "Bg")
    local function skill(parent, name)
      local b = CreateFrame("Button", name, parent)
      -- The row's `name` key is its FontString; in the stub that field also backs GetName.
      b.GetName = function() return name end
      content(b, "icon")
      fs(b, "name", nil, "Aimed Shot")
      fs(b, "subText", nil, "Rank 2")
      money(b, nil, "money")
      art(b, "selectedTex", "ARTWORK")
      art(b, "disabledBG", "BACKGROUND")
      local n = art(b, nil, "BACKGROUND")
      b.GetNormalTexture = function() return n end
      local h = art(b, nil, "HIGHLIGHT")
      b.GetHighlightTexture = function() return h end
      return b
    end
    scrollBox(trainer, nil, function(box) return skill(box) end)
    skill(trainer, "ClassTrainerFrameSkillStepButton")
    local bar = CreateFrame("StatusBar", "ClassTrainerStatusBar", trainer)
    art(bar, "Border", "OVERLAY")
    art(trainer, nil, "BACKGROUND", "ClassTrainerFrameMoneyBg")
    money(trainer, "ClassTrainerFrameMoneyFrame")
    button(trainer, "ClassTrainerTrainButton", nil, "Train")
    t.eq(skin("trainer", "ClassTrainerFrame"), "done", "trainer skinned")
    local sk = trainer.ScrollBox.rows[1]
    t.ok(sk.waiIcon, "skill icon bordered")
    t.eq(sk.selectedTex.texture, SOLID, "selected skill washed gold")
    t.ok(same(sk.disabledBG.color, T.alpha(C.red, 0.07)), "unavailable skill washed red")
    t.eq(sk:GetNormalTexture().alpha, 0, "skill row art hidden")
    t.eq(sk.money.GoldButton.Text.font, T.font("regular", 11), "skill cost in Geist")
    local step = _G.ClassTrainerFrameSkillStepButton
    t.ok(step.waiCard, "selected skill on a card")
    t.eq(step.selectedTex.alpha, 0, "its highlight art hidden")
    t.eq(bar.waiSkin, "bar", "skill bar flat")
    primary(_G.ClassTrainerTrainButton, "Train")
    noArt(trainer, "trainer")

    -- Professions ------------------------------------------------------------------------------------
    local prof = window("ProfessionsFrame", "Professions", 0)
    local page = CreateFrame("Frame", nil, prof)
    prof.CraftingPage = page
    page.RecipeList = CreateFrame("Frame", nil, page)
    nineSlice(page.RecipeList, "BackgroundNineSlice")
    art(page.RecipeList, "Background")
    scrollBox(page.RecipeList, nil, function(box, i)
      local r = CreateFrame("Button", nil, box)
      if i == 1 then
        for _, k in ipairs({ "LeftPiece", "RightPiece", "CenterPiece" }) do art(r, k) end
      else
        art(r, "SelectedOverlay", "ARTWORK")
        art(r, "HighlightOverlay", "HIGHLIGHT")
      end
      fs(r, "Label", nil, i == 1 and "Smelting" or "Smelt Copper")
      return r
    end)
    local form = CreateFrame("Frame", nil, page)
    page.SchematicForm = form
    art(form, "Background")
    nineSlice(form)
    item(form, nil, "OutputIcon")
    form.Details = CreateFrame("Frame", nil, form)
    art(form.Details, "BackgroundTop")
    form.reagentSlots = {}
    form.Init = function(self)
      local slot = CreateFrame("Frame", nil, self)
      slot.Button = item(slot)
      art(slot.Button, "SlotBackground")
      fs(slot, "Name", nil, "Copper Ore")
      self.reagentSlots[1] = { slot }
    end
    item(page, nil, "Prof0ToolSlot")
    page.RankBar = CreateFrame("Frame", nil, page)
    art(page.RankBar, "Border", "OVERLAY")
    art(page.RankBar, "Background")
    page.RankBar.Fill = CreateFrame("StatusBar", nil, page.RankBar)
    button(page, nil, "CreateButton", "Create")
    button(page, nil, "CreateAllButton", "Create All")
    t.eq(skin("professions", "ProfessionsFrame"), "waiting", "professions skinned")
    local catRow, recipe = page.RecipeList.ScrollBox.rows[1], page.RecipeList.ScrollBox.rows[2]
    t.eq(catRow.CenterPiece.alpha, 0, "category header art hidden")
    t.ok(same(catRow.Label.textColor, C.goldDim), "category header a dim gold label")
    t.eq(recipe.SelectedOverlay.texture, SOLID, "selected recipe washed gold")
    t.eq(form.OutputIcon.waiSkin, "item", "output icon skinned")
    form:Init()
    t.eq(form.reagentSlots[1][1].Button.waiSkin, "item", "reagents skinned after Init")
    t.eq(page.Prof0ToolSlot.waiSkin, "item", "tool slot skinned")
    t.eq(page.RankBar.Fill.waiSkin, "bar", "skill bar flat")
    primary(page.CreateButton, "Create")
    t.eq(page.CreateAllButton.waiSkin, "button", "Create All an outline button")
    noArt(prof, "professions")

    -- Guild bank -------------------------------------------------------------------------------------
    local gb = window("GuildBankFrame", "Guild Bank", 0)
    gb.Columns = {}
    for i = 1, 7 do
      local col = CreateFrame("Frame", nil, gb)
      art(col, "Background")
      col.Buttons = {}
      for j = 1, 14 do col.Buttons[j] = item(col) end
      gb.Columns[i] = col
    end
    local gtab = CreateFrame("Frame", "GuildBankTab1", gb)
    art(gtab)
    local gbtn = CreateFrame("CheckButton", "GuildBankTab1Button", gtab)
    states(gbtn)
    content(gbtn, nil, "ARTWORK", "GuildBankTab1ButtonIconTexture")
    local gchecked = art(gbtn, nil, "ARTWORK")
    gbtn.GetCheckedTexture = function() return gchecked end
    money(gb, "GuildBankMoneyFrame")
    t.eq(skin("guildbank", "GuildBankFrame"), "done", "guild bank skinned")
    t.eq(gb.Columns[7].Buttons[14].waiSkin, "item", "guild bank slots skinned")
    t.eq(gbtn.waiSkin, "iconbutton", "guild bank tab an icon button")
    t.eq(_G.GuildBankTab1ButtonIconTexture.alpha, 1, "its icon kept")
    t.eq(gchecked.texture, SOLID, "the open tab washed gold")
    noArt(gb, "guild bank")

    -- Never a protected call, and the APIs this suite swapped go back.
    t.eq(#W.protected, 0, "protected calls: " .. table.concat(W.protected, ", "))
    for k, v in pairs(saved) do _G[k] = v[1] end
  end,
}
