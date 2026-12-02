-- Skins: the kit on retail-shaped stub frames, the registry's timing (login, ADDON_LOADED, other
-- parts running), options, and that nothing protected is ever called or touched.

-- Retail-shaped builders --------------------------------------------------------------------------
local function tex(parent, key)
  local t = parent:CreateTexture()
  if key then parent[key] = t end
  return t
end

local function text(parent, key, s)
  local fs = parent:CreateFontString()
  fs.text = s or ""
  if key then parent[key] = fs end
  return fs
end

local function states(b)
  local n, p, h, d = tex(b), tex(b), tex(b), tex(b)
  b.GetNormalTexture = function() return n end
  b.GetPushedTexture = function() return p end
  b.GetHighlightTexture = function() return h end
  b.GetDisabledTexture = function() return d end
end

-- UIPanelButtonTemplate: Left/Middle/Right art, a caption, enable state.
local function button(parent, name, key, caption)
  local b = CreateFrame("Button", name, parent)
  if key then parent[key] = b end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(b, k) end
  states(b)
  b.Text = text(b, nil, caption or "Okay")
  b.GetFontString = function() return b.Text end
  b.GetText = function() return b.Text.text end
  b.IsEnabled = function() return not b.off end
  return b
end

local function close(parent)
  local b = CreateFrame("Button", nil, parent)
  parent.CloseButton = b
  states(b)
  b.GetText = function() return nil end
  return b
end

-- PanelTabButtonTemplate: three art sets and a caption; the selected tab is disabled.
local function tab(parent, name, caption)
  local t = CreateFrame("Button", name, parent)
  for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do tex(t, k) end
  states(t)
  t.Text = text(t, nil, caption)
  t.IsEnabled = function() return not t.off end
  return t
end

-- MinimalScrollBar: Track with a Thumb, Back and Forward arrows.
local function scrollbar(parent)
  local sb = CreateFrame("Frame", nil, parent)
  sb.Track = CreateFrame("Frame", nil, sb)
  sb.Track.Thumb = CreateFrame("Button", nil, sb.Track)
  for _, k in ipairs({ "Begin", "Middle", "End" }) do tex(sb.Track.Thumb, k) tex(sb.Track, k) end
  sb.Back = CreateFrame("Button", nil, sb)
  sb.Forward = CreateFrame("Button", nil, sb)
  states(sb.Back)
  states(sb.Forward)
  parent.ScrollBar = sb
  return sb
end

-- ButtonFrameTemplate / PortraitFrameTemplate: NineSlice, Bg, portrait, title, ×, inset, tabs.
local function window(name, title, ntabs)
  local f = CreateFrame("Frame", name, UIParent)
  f.NineSlice = CreateFrame("Frame", nil, f)
  f.Bg = tex(f)
  f.TopTileStreaks = tex(f)
  f.PortraitContainer = CreateFrame("Frame", nil, f)
  f.PortraitContainer.portrait = tex(f.PortraitContainer)
  f.TitleContainer = CreateFrame("Frame", nil, f)
  f.TitleContainer.TitleText = text(f.TitleContainer, nil, title)
  close(f)
  f.Inset = CreateFrame("Frame", nil, f)
  f.Inset.Bg = tex(f.Inset)
  f.Inset.NineSlice = CreateFrame("Frame", nil, f.Inset)
  for i = 1, ntabs or 0 do tab(f, name .. "Tab" .. i, "Tab " .. i) end
  scrollbar(f)
  f:Hide() -- closed, like the client's, so other suites' text searches don't see it
  return f
end

-- ItemButtonTemplate: icon, slot art, a quality border Blizzard colours.
local function item(name, parent)
  local b = CreateFrame("Button", name, parent)
  b.icon = tex(b)
  b.IconBorder = tex(b)
  states(b)
  return b
end

local PROTECTED = { "CastSpellByName", "CastSpellByID", "UseAction", "RunMacroText", "TargetUnit", "AttackTarget",
  "AcceptQuest", "DeclineQuest", "CompleteQuest", "GetQuestReward", "BuyMerchantItem", "SellCursor", "AcceptTrade",
  "SendMail", "TakeInboxItem", "Logout", "Quit", "RepopMe", "LootSlot", "ConfirmLootSlot", "PickupContainerItem",
  "UseContainerItem", "PlaceAuctionBid", "JumpOrAscendStart" }

return {
  stubs = function(W)
    -- Sentinels: a protected function reached from skin code records the call (other parts' own
    -- player-clicked calls, like a loot button's LootSlot, aren't ours to judge).
    W.protected = {}
    for _, n in ipairs(PROTECTED) do
      local old = _G[n]
      _G[n] = function(...)
        if debug.traceback():find("hud/skins/") then table.insert(W.protected, n) end
        if old then return old(...) end
      end
    end

    -- Blizzard's tab helpers, so the kit's post-hooks have something to hook.
    _G.PanelTemplates_SelectTab = function(t) t.off = true end
    _G.PanelTemplates_DeselectTab = function(t) t.off = false end

    local char = window("CharacterFrame", "Character", 3)
    _G.CharacterFrameTab1.off = true -- the selected tab
    item("CharacterHeadSlot", char)
    item("CharacterChestSlot", char)
    button(char, "PaperDollFrameEquipSet", nil, "Equip")
    -- A secure button inside a skinned window: the walk must leave it alone.
    W.secureChild = CreateFrame("Button", "SkinsSecureProbe", char, "SecureActionButtonTemplate")
    for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(W.secureChild, k) end
    W.secureChild.GetFontString = function() return text(W.secureChild) end

    local quest = window("QuestFrame", "A Quest", 0)
    button(quest, "QuestFrameAcceptButton", nil, "Accept")
    _G.QuestFrameDetailPanel = CreateFrame("Frame", "QuestFrameDetailPanel", quest)
    tex(_G.QuestFrameDetailPanel, "SealMaterialBG")
    _G.QuestInfoTitleHeader = text(quest, nil, "Wanted: Gnolls")
    _G.QuestInfoDescriptionText = text(quest, nil, "Kill them.")
    _G.QuestInfo_Display = function() end

    local merchant = window("MerchantFrame", "Vendor", 2)
    local row = CreateFrame("Frame", "MerchantItem1", merchant)
    tex(row, "SlotTexture")
    row.ItemButton = item("MerchantItem1ItemButton", row)

    -- The Esc menu: dialog border, header text, pooled buttons.
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    menu:Hide()
    menu.Border = CreateFrame("Frame", nil, menu)
    menu.Header = CreateFrame("Frame", nil, menu)
    menu.Header.Text = text(menu.Header, nil, "Game Menu")
    local pooled = { button(menu, nil, nil, "Options"), button(menu, nil, nil, "Log Out") }
    menu.buttonPool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return pooled[i] end end }
    menu.InitButtons = function() end

    for i = 1, 4 do
      local p = CreateFrame("Frame", "StaticPopup" .. i, UIParent)
      p:Hide()
      p.Border = CreateFrame("Frame", nil, p)
      p.button1 = button(p, nil, nil, "Accept")
      p.button2 = button(p, nil, nil, "Cancel")
    end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local T, C = E.T, E.C
    local K = t.ns.skinKit
    local M = E.modules.skins
    local function same(a, b) return a and b and math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01 end
    t.ok(M and K, "skins module and kit loaded")
    -- Login runs every part in order; one that throws before ours stops the rest, so make sure
    -- this suite tests skins either way.
    if not M.running then
      M:Initialize()
      M.running = true
      W.tick(0.1)
    end

    -- Login applied the skins to frames that existed (after the deferred tick).
    local char = _G.CharacterFrame
    t.eq(char.waiSkin, "frame", "character window skinned at login")
    t.eq(char.NineSlice.alpha, 0, "NineSlice hidden")
    t.eq(char.Bg.alpha, 0, "Bg hidden")
    t.eq(char.TopTileStreaks.alpha, 0, "title streaks hidden")
    t.ok(char.waiPanel and char.waiPanel.fill, "wai panel applied")
    t.ok(same(char.TitleContainer.TitleText.textColor, C.gold), "title in gold")
    t.eq(char.CloseButton.waiSkin, "close", "close button is a ghost ×")
    t.eq(char.CloseButton.waiLabel.text, "×", "× glyph")
    t.eq(char.Inset.waiSkin, "inset", "inset recessed")
    t.eq(char.Inset.NineSlice.alpha, 0, "inset art hidden")
    t.ok(char.waiRing, "portrait in a ring")
    t.eq(char.PortraitContainer.portrait.alpha, 1, "portrait art kept")

    -- Tabs: the selected one paints gold with its underline; selecting another moves it.
    local tab1, tab2 = _G.CharacterFrameTab1, _G.CharacterFrameTab2
    t.eq(tab1.waiSkin, "tab", "tab skinned")
    t.eq(tab1.LeftActive.alpha, 0, "tab art hidden")
    t.ok(tab1.waiLine:IsShown(), "active tab underlined")
    t.ok(same(tab1.Text.textColor, C.gold), "active tab gold")
    t.ok(not tab2.waiLine:IsShown(), "inactive tab not underlined")
    t.ok(same(tab2.Text.textColor, C.muted), "inactive tab muted")
    PanelTemplates_DeselectTab(tab1)
    PanelTemplates_SelectTab(tab2)
    t.ok(tab2.waiLine:IsShown() and same(tab2.Text.textColor, C.gold), "select hook paints the new tab")
    t.ok(not tab1.waiLine:IsShown() and same(tab1.Text.textColor, C.muted), "deselect hook clears the old one")
    tab1.scripts.OnEnter(tab1)
    t.ok(same(tab1.Text.textColor, C.gold), "inactive tab gold on hover")
    tab1.scripts.OnLeave(tab1)

    -- Buttons: outline look, gold on hover, subtle when disabled.
    local equip = _G.PaperDollFrameEquipSet
    t.eq(equip.waiSkin, "button", "panel button skinned by the walk")
    t.eq(equip.Left.alpha, 0, "button art hidden")
    t.ok(same(equip.Text.textColor, C.text), "button text off-white")
    equip.scripts.OnEnter(equip)
    t.ok(same(equip.Text.textColor, C.gold), "button text gold on hover")
    t.ok(same(equip.waiBorder.edges[1].color, C.goldDim), "button hairline gold on hover")
    equip.scripts.OnLeave(equip)
    t.ok(same(equip.waiBorder.edges[1].color, C.line), "hairline back on leave")
    equip.off = true
    equip.waiPaint()
    t.ok(same(equip.Text.textColor, C.subtle), "disabled button subtle")

    -- Scroll bar: thin track, gold thumb, arrows gone.
    local sb = char.ScrollBar
    t.eq(sb.waiSkin, "scroll", "scroll bar skinned")
    t.eq(sb.Track.Thumb.Middle.alpha, 0, "thumb art hidden")
    t.ok(sb.waiThumb and same(sb.waiThumb.color, C.goldDim), "thumb goldDim")

    -- Item slots: cropped icon, border mirrors Blizzard's quality colour.
    local head = _G.CharacterHeadSlot
    t.eq(head.waiSkin, "item", "slot skinned")
    t.eq(head.IconBorder.alpha, 0, "Blizzard quality border hidden")
    head.IconBorder:SetVertexColor(0.64, 0.21, 0.93)
    t.ok(same(head.waiBorder.edges[1].color, { 0.64, 0.21, 0.93 }), "epic border mirrored")
    head.IconBorder:Hide()
    t.ok(same(head.waiBorder.edges[1].color, C.line), "no quality, plain hairline")

    -- The secure child was skipped: no art hidden, no textures added, no attributes.
    local probe = W.secureChild
    t.eq(probe.waiSkin, nil, "secure button not skinned")
    K.button(probe)
    K.item(probe)
    t.eq(probe.waiSkin, nil, "the kit refuses secure buttons outright")
    t.eq(probe.Left.alpha, 1, "secure button art untouched")
    t.eq(next(probe.attrs), nil, "no attributes set")

    -- Quest dialog: parchment gone, text recoloured, buttons skinned.
    t.eq(_G.QuestFrame.waiSkin, "frame", "quest frame skinned")
    t.eq(_G.QuestFrameDetailPanel.SealMaterialBG.alpha, 0, "quest material hidden")
    t.ok(same(_G.QuestInfoTitleHeader.textColor, C.gold), "quest title gold")
    t.ok(same(_G.QuestInfoDescriptionText.textColor, C.text), "quest text off-white")
    t.eq(_G.QuestFrameAcceptButton.waiSkin, "button", "accept button skinned")

    -- Merchant rows.
    t.eq(_G.MerchantItem1.SlotTexture.alpha, 0, "merchant slot art hidden")
    t.eq(_G.MerchantItem1ItemButton.waiSkin, "item", "merchant item skinned")

    -- Game menu and popups.
    local menu = _G.GameMenuFrame
    t.eq(menu.waiSkin, "frame", "game menu skinned")
    t.eq(menu.Border.alpha, 0, "dialog border hidden")
    t.ok(same(menu.Header.Text.textColor, C.gold), "menu title gold")
    for b in menu.buttonPool:EnumerateActive() do t.eq(b.waiSkin, "button", "menu button skinned") end
    t.eq(_G.StaticPopup1.button1.waiSkin, "button", "popup button skinned")
    t.eq(_G.StaticPopup4.Border.alpha, 0, "popup border hidden")

    -- A frame that doesn't exist is skipped without error.
    t.eq(_G.PetStableFrame, nil, "no stable frame in this client")
    t.eq(M.try("stable"), "waiting", "missing frame waits")
    t.eq(M.try("nope"), "unknown", "unknown skin")

    -- A load-on-demand addon: skinned when its ADDON_LOADED fires.
    t.eq(M.try("macro"), "waiting", "macro UI not loaded yet")
    local macro = window("MacroFrame", "Macros", 2)
    W.addons = W.addons or {}
    W.addons.Blizzard_MacroUI = true
    W.fire("ADDON_LOADED", "Blizzard_MacroUI")
    t.eq(macro.waiSkin, "frame", "LoD frame skinned on ADDON_LOADED")
    t.eq(_G.MacroFrameTab1.waiSkin, "tab", "LoD frame's tabs skinned")

    -- The bank skin stands down while the bags part runs.
    local realBank, realBags = _G.BankFrame, E.modules.bags
    E.modules.bags = { running = true }
    _G.BankFrame = window("BankFrame", "Bank", 0)
    M.done.BankFrame = nil
    t.eq(M.try("bank"), "skipped", "bank skipped with bags running")
    t.eq(_G.BankFrame.waiSkin, nil, "bank untouched")
    E.modules.bags.running = false
    t.eq(M.try("bank"), "done", "bank skinned without bags")
    t.eq(_G.BankFrame.waiSkin, "frame", "bank skinned")
    _G.BankFrame, E.modules.bags = realBank, realBags

    -- Options: a skin turned off stays off; turned back on it applies (after the reload that
    -- turning one off needs).
    local row = E.option("skins.blizzard.trade")
    t.ok(row and row.type == "toggle" and row.reload, "trade toggle, needs a reload")
    t.ok(E.option("skins.addons.openmap"), "OpenMap toggle")
    t.eq(E.get("skins.addons.flbis"), false, "addon skins off by default")
    t.eq(E.get("skins.blizzard.merchant"), true, "Blizzard skins on by default")
    t.ok(E.set("skins.blizzard.trade", false), "turn trade off")
    local trade = window("TradeFrame", "Trade", 0)
    M.applyAll()
    t.eq(M.try("trade"), "off", "trade off")
    t.eq(trade.waiSkin, nil, "trade not skinned while off")
    t.ok(E.set("skins.blizzard.trade", true), "turn trade on")
    t.eq(trade.waiSkin, "frame", "trade skinned once on")
    t.ok(E.set("skins.portrait", "hide"), "portraits hidden")
    local dress = window("DressUpFrame", "Dressing Room", 0)
    M.applyAll()
    t.eq(dress.PortraitContainer.portrait.alpha, 0, "portrait hidden by option")
    E.set("skins.portrait", "ring")

    -- Combat: skins wait for it to end.
    local inspect = window("InspectFrame", "Inspect", 0)
    W.combat(true)
    t.eq(M.try("inspect"), "combat", "waits in combat")
    t.eq(inspect.waiSkin, nil, "nothing touched in combat")
    W.combat(false)
    t.eq(inspect.waiSkin, "frame", "skinned after combat")

    -- Addon skins: off by default, skipped when the addon isn't there, found by the poll when its
    -- window is built lazily.
    t.eq(M.try("openmap"), "off", "OpenMap skin off by default")
    E.set("skins.addons.openmap", true)
    t.eq(M.try("openmap"), "skipped", "skipped without OpenMap")
    W.addons.OpenMap = true
    M.applyAll()
    t.eq(M.try("openmap"), "waiting", "waits for its menu")
    local ticker = W.tickers and W.tickers[#W.tickers]
    t.ok(ticker and not ticker.cancelled, "polling")
    local om = CreateFrame("Frame", "OpenMapMenu", UIParent)
    om:Hide()
    local nine = CreateFrame("Frame", nil, om)
    nine.TopLeftCorner, nine.TopRightCorner = tex(nine), tex(nine)
    ticker.fn()
    t.eq(nine.alpha, 0, "OpenMap's nine-slice hidden")
    t.ok(ticker.cancelled, "poll stops once found")
    E.set("skins.addons.openmap", false)

    -- Hovering, selecting and skinning everything never reached a protected function.
    t.eq(#W.protected, 0, "protected calls: " .. table.concat(W.protected, ", "))
  end,
}
