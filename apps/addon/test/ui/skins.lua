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

-- UICheckButtonTemplate: state textures, a checked texture, GetChecked/SetChecked.
local function checkbox(parent, key)
  local cb = CreateFrame("CheckButton", nil, parent)
  if key then parent[key] = cb end
  states(cb)
  local ct, dct = tex(cb), tex(cb)
  cb.GetCheckedTexture = function() return ct end
  cb.GetDisabledCheckedTexture = function() return dct end
  cb.GetChecked = function() return cb.on end
  cb.SetChecked = function(_, v) cb.on = v end
  cb.IsEnabled = function() return not cb.off end
  return cb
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

    local merchant = window("MerchantFrame", "Vendor", 2)
    local row = CreateFrame("Frame", "MerchantItem1", merchant)
    tex(row, "SlotTexture")
    row.ItemButton = item("MerchantItem1ItemButton", row)

    -- The Esc menu, as Blizzard_GameMenu builds it: a dialog border, a header, and on every open
    -- InitButtons releases its pool and acquires ThreeSliceButtonTemplate buttons (Left/Center/Right
    -- atlases, a highlight, re-atlased on enable) with layoutIndex and section topPadding, then lays
    -- them out. W.menuItems is what the next open shows.
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    menu:Hide()
    menu.Border = CreateFrame("Frame", nil, menu)
    menu.Header = CreateFrame("Frame", nil, menu)
    menu.Header.Text = text(menu.Header, nil, "Game Menu")
    local function slice(b)
      for _, k in ipairs({ "Left", "Center", "Right" }) do
        local t = b:CreateTexture(nil, "BACKGROUND")
        t:SetAtlas("128-RedButton-" .. k)
        b[k] = t
      end
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAtlas("128-RedButton-Highlight")
      b.GetHighlightTexture = function() return hl end
      b.Text = text(b, nil, "")
      b.GetFontString = function() return b.Text end
      b.GetText = function() return b.Text.text end
      b.SetText = function(_, s) b.Text.text = s end
      b.SetNormalFontObject = function(_, f) b.normalFont = f end
      -- ThreeSliceButtonMixin:UpdateButton, on enable and press.
      b.UpdateButton = function() for _, k in ipairs({ "Left", "Center", "Right" }) do b[k]:SetAtlas("128-RedButton-" .. k) end end
      b:SetSize(200, 35)
      return b
    end
    -- A three-slice button in a plain window: the walk finds it by its Center slice.
    W.charSlice = slice(CreateFrame("Button", nil, char))
    local active, free = {}, {}
    W.menuMade = 0
    menu.buttonPool = {
      EnumerateActive = function() local i = 0 return function() i = i + 1 return active[i] end end,
      ReleaseAll = function() for _, b in ipairs(active) do b:Hide() free[#free + 1] = b end active = {} end,
      Acquire = function()
        local b = table.remove(free)
        if not b then
          b = slice(CreateFrame("Button", nil, menu))
          W.menuMade = W.menuMade + 1
        end
        active[#active + 1] = b
        return b
      end,
    }
    W.menuItems = { { "Options" }, { "Shop" }, { "AddOns", 20 }, { "Macros" }, { "Log Out", 20 }, { "Return to Game", 20 } }
    menu.InitButtons = function(self)
      self.buttonPool:ReleaseAll()
      for i, item in ipairs(W.menuItems) do
        local b = self.buttonPool:Acquire()
        b:SetText(item[1])
        b.layoutIndex, b.topPadding = i, item[2]
        b:Show()
      end
    end
    menu.Layout = function() end
    menu:SetScript("OnShow", function(self) self:InitButtons() self:Layout() end)

    -- Polestar's button (Polestar/UI/GameMenu.lua): its own child from the menu's template, placed
    -- after InitButtons, mirroring its neighbour's texture alphas on OnShow and Layout and adding a
    -- flat inset (a child of textures) and a highlight when the neighbour looks skinned. It hooks at
    -- login, before any skin.
    local polestar
    local function mirror()
      if not polestar then return end
      for _, r in ipairs({ polestar:GetRegions() }) do if r:GetObjectType() == "Texture" then r:SetAlpha(1) end end
      if not polestar.look then
        polestar.look = CreateFrame("Frame", nil, polestar)
        polestar.look:CreateTexture(nil, "BACKGROUND"):SetColorTexture(0.1, 0.1, 0.1, 0.8)
        polestar:CreateTexture(nil, "HIGHLIGHT"):SetColorTexture(1, 1, 1, 0.1)
      end
      polestar.look:SetAlpha(1)
    end
    hooksecurefunc(menu, "InitButtons", function(self)
      if not polestar then
        polestar = slice(CreateFrame("Button", "PolestarGameMenuButton", UIParent))
        polestar:SetParent(self)
        self.children[#self.children + 1] = polestar
        polestar:SetText("Polestar")
      end
      polestar.layoutIndex, polestar.topPadding = 2.5, 20
      polestar:Show()
      mirror()
    end)
    menu:HookScript("OnShow", mirror)
    hooksecurefunc(menu, "Layout", mirror)
    menu:Show()
    menu:Hide()

    -- The retail Menu system: a manager whose OpenMenu acquires a pooled menu frame (a background
    -- atlas, entries with a hover bar and check art), and descriptions that call back as submenus
    -- are acquired.
    W.Obj.GetAtlas = function(self) return self.atlas end
    _G.InputUtil = { IsGamepadUIEnabled = function() return W.gamepad == true end }
    local function menuFrame()
      local m = CreateFrame("Frame", nil, UIParent)
      m.bg = m:CreateTexture(nil, "BACKGROUND")
      m.bg:SetAtlas("common-dropdown-bg")
      local e = CreateFrame("Button", nil, m)
      m.entry = { hl = e:CreateTexture(nil, "HIGHLIGHT"), mark = e:CreateTexture(nil, "ARTWORK"), empty = e:CreateTexture(nil, "ARTWORK") }
      m.entry.hl:SetAtlas("common-dropdown-a-button-hover")
      m.entry.mark:SetAtlas("common-dropdown-icon-checkmark-yellow-classic")
      m.entry.empty:SetAtlas("common-dropdown-ticksquare-classic")
      return m
    end
    -- Blizzard_Menu/Compositor.lua: while a menu is open its metatable is swapped so creating regions
    -- on it is "disallowed": the lookup itself reports to the error handler and hands back a function
    -- that reports again and returns nothing. AttachTexture is its sanctioned redirect. Writes land in
    -- a discard table, dropped when the menu closes. W.plainMenus opens menus with it off.
    local DISALLOWED = { SetForbidden = true, CreateTexture = true, CreateMaskTexture = true, CreateFontString = true, CreateAnimationGroup = true, CreateLine = true }
    W.disallowed = {}
    local function composite(m)
      local values = { AttachTexture = function(self) return W.Obj.CreateTexture(self) end }
      setmetatable(m, { __index = function(_, k)
        if DISALLOWED[k] then
          W.disallowed[#W.disallowed + 1] = k
          return function() W.disallowed[#W.disallowed + 1] = k end
        end
        local v = values[k]
        if v ~= nil then return v end
        return W.Obj.__index(m, k)
      end, __newindex = values })
    end
    local manager = {}
    W.menu = manager
    function manager:GetOpenMenu() return self.open end
    function manager:OpenMenu(owner, description)
      if self.open then setmetatable(self.open, W.Obj) end
      self.open = self.pooled or menuFrame()
      self.pooled = self.open
      if not W.plainMenus then composite(self.open) end
      self.description = description
    end
    _G.Menu = { GetManager = function() return manager end }
    W.openMenu = function(submenu, fresh)
      if submenu then
        local m = menuFrame()
        composite(m)
        for _, cb in ipairs(manager.description.callbacks) do cb(m) end
        return m
      end
      if fresh then manager.pooled = nil end
      local description = { callbacks = {} }
      function description:AddMenuAcquiredCallback(cb) table.insert(self.callbacks, cb) end
      manager:OpenMenu(UIParent, description)
      return manager.open
    end
    -- Legacy UIDropDownMenu: DropDownList1 with backdrops and a button's highlight and checks.
    local list = CreateFrame("Frame", "DropDownList1", UIParent)
    list:Hide()
    CreateFrame("Frame", "DropDownList1Backdrop", list)
    CreateFrame("Frame", "DropDownList1MenuBackdrop", list)
    local lb = CreateFrame("Button", "DropDownList1Button1", list)
    for _, k in ipairs({ "Highlight", "Check", "UnCheck" }) do _G["DropDownList1Button1" .. k] = lb:CreateTexture() end
    _G.ToggleDropDownMenu = function() end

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
    t.eq(W.charSlice.waiSkin, "button", "three-slice button found by the walk")
    t.eq(W.charSlice.Center.alpha, 0, "its Center slice hidden")
    t.eq(W.charSlice:GetHighlightTexture().alpha, 0, "its highlight hidden")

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

    -- The quest windows have their own suite (skins_quest.lua).

    -- Merchant rows.
    t.eq(_G.MerchantItem1.SlotTexture.alpha, 0, "merchant slot art hidden")
    t.eq(_G.MerchantItem1ItemButton.waiSkin, "item", "merchant item skinned")

    -- Game menu and popups.
    local menu = _G.GameMenuFrame
    t.eq(menu.waiSkin, "frame", "game menu skinned")
    t.eq(menu.Border.alpha, 0, "dialog border hidden")
    t.ok(same(menu.Header.Text.textColor, C.gold), "menu title gold")
    -- Every button, pooled or an addon's, is a full-width outline button with no Blizzard art left.
    local function bare(b, what)
      t.eq(b.waiSkin, "button", what .. " skinned")
      for _, r in ipairs({ b:GetRegions() }) do
        if r:GetObjectType() == "Texture" then
          if b.waiOwn[r] then
            t.eq(r.alpha, 1, what .. ": wai's box shown")
          else
            t.eq(r.alpha, 0, what .. ": Blizzard art hidden (" .. tostring(r.atlas or r.layer) .. ")")
          end
        end
      end
      for _, c in ipairs({ b:GetChildren() }) do t.eq(c.alpha, 0, what .. ": an addon's backdrop hidden") end
      local p1, p2 = b.waiBox.points[1], b.waiBox.points[2]
      t.ok(p1[1] == "TOPLEFT" and p1[2] == b and p1[4] == 0 and p2[1] == "BOTTOMRIGHT" and p2[2] == b and p2[4] == 0,
        what .. ": box spans the button's full width")
      t.eq(b.waiBox.points[1][5], -3, what .. ": box inset from the top, so stacked buttons don't merge")
      t.eq(b.normalFont, K.font("display", 12, C.text), what .. ": Friz")
    end
    local function check(when)
      local n = 0
      for b in menu.buttonPool:EnumerateActive() do
        n = n + 1
        bare(b, when .. " " .. b:GetText())
      end
      t.eq(n, #W.menuItems, when .. ": every pooled button")
      bare(_G.PolestarGameMenuButton, when .. " Polestar")
    end
    menu:Show()
    check("first open")
    -- Sections: a faded divider in each gap (AddOns, Log Out, Return to Game, and Polestar's).
    local shownDividers = 0
    for _, d in ipairs(menu.waiDividers) do if d[1]:IsShown() then shownDividers = shownDividers + 1 end end
    t.eq(shownDividers, 4, "a divider per section gap")
    -- Hover: hairline gold, text gold; Blizzard re-atlasing on enable doesn't bring the art back.
    local opt = menu.buttonPool:EnumerateActive()()
    opt.scripts.OnEnter(opt)
    t.ok(same(opt.waiBorder.edges[1].color, C.goldDim), "menu button hairline gold on hover")
    opt.scripts.OnLeave(opt)
    opt:UpdateButton()
    t.eq(opt.Center.alpha, 0, "re-atlased Center stays hidden")
    -- Reopen with one more button (an addon or a new client entry): the pool makes a new one.
    menu:Hide()
    local made = W.menuMade
    table.insert(W.menuItems, 4, { "Edit Mode" })
    menu:Show()
    t.eq(W.menuMade, made + 1, "the pool made a new button")
    check("reopen")
    menu:Hide()
    t.eq(_G.StaticPopup1.button1.waiSkin, "button", "popup button skinned")
    t.eq(_G.StaticPopup4.Border.alpha, 0, "popup border hidden")

    -- A frame that doesn't exist is skipped without error.
    t.eq(_G.PetStableFrame, nil, "no stable frame in this client")
    t.eq(M.try("stable"), "waiting", "missing frame waits")
    t.eq(M.try("nope"), "unknown", "unknown skin")

    -- A load-on-demand addon: skinned when its ADDON_LOADED fires.
    t.eq(M.try("binding"), "waiting", "binding UI not loaded yet")
    local binding = window("KeyBindingFrame", "Key Bindings", 2)
    W.addons = W.addons or {}
    W.addons.Blizzard_BindingUI = true
    W.fire("ADDON_LOADED", "Blizzard_BindingUI")
    t.eq(binding.waiSkin, "frame", "LoD frame skinned on ADDON_LOADED")
    t.eq(_G.KeyBindingFrameTab1.waiSkin, "tab", "LoD frame's tabs skinned")

    -- Kit primitives ----------------------------------------------------------------------------
    local host = CreateFrame("Frame", nil, UIParent)
    host:Hide()

    -- Check box, box look: Blizzard's check art hidden, a goldSoft mark that follows GetChecked
    -- without hooking SetChecked.
    local box = K.check(checkbox(host))
    t.eq(box:GetCheckedTexture().alpha, 0, "box: Blizzard check hidden")
    t.eq(box.waiStyle, "box", "box look by default")
    t.ok(not box.waiMark:IsShown(), "box: unchecked, no mark")
    box:SetChecked(true)
    W.tick(0.02)
    t.ok(box.waiMark:IsShown() and same(box.waiMark.color, C.goldSoft), "box: checked shows the goldSoft mark")
    t.ok(same(box.waiBorder.edges[1].color, C.goldSoft), "box: checked border goldSoft")
    box.off = true
    W.tick(0.02)
    t.ok(same(box.waiMark.color, C.subtle), "box: disabled mark subtle")

    -- Toggle look: track and knob like T.toggle; the knob eases across.
    local sw = K.check(checkbox(host), { style = "toggle" })
    t.eq(sw.waiStyle, "toggle", "toggle look")
    t.ok(same(sw.waiKnob.color, C.muted), "toggle off: muted knob")
    sw:SetChecked(true)
    W.tick(0.02, 20)
    t.ok(same(sw.waiKnob.color, C.ink), "toggle on: ink knob")
    local p = sw.waiKnob.points[#sw.waiKnob.points]
    t.eq(p[2], 19, "toggle on: knob slid to the right")

    -- Retail slider with steppers: chevrons, gold value, a fill that follows the thumb.
    local wrap = CreateFrame("Frame", nil, host)
    wrap.Slider = CreateFrame("Slider", nil, wrap)
    for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(wrap.Slider, k) end
    local thumb = tex(wrap.Slider)
    wrap.Slider.GetThumbTexture = function() return thumb end
    wrap.Back, wrap.Forward = CreateFrame("Button", nil, wrap), CreateFrame("Button", nil, wrap)
    states(wrap.Back)
    states(wrap.Forward)
    wrap.RightText = text(wrap, nil, "50")
    t.eq(K.kind(wrap, host), "slider", "slider-with-steppers found by shape")
    K.walk(host)
    t.eq(wrap.Slider.waiSkin, "slider", "inner slider skinned")
    t.eq(wrap.Slider.Middle.alpha, 0, "slider art hidden")
    t.eq(thumb.texture, T.CIRCLE, "round thumb")
    local fp = wrap.Slider.waiFill.points
    t.ok(fp[2][1] == "RIGHT" and fp[2][2] == thumb, "fill anchored to the thumb")
    t.eq(wrap.Back.waiSkin, "stepper", "back stepper")
    t.eq(wrap.Back:GetNormalTexture().alpha, 0, "stepper art hidden")
    t.ok(same(wrap.Back.waiArrow.color, C.goldSoft), "stepper chevron goldSoft")
    t.ok(same(wrap.RightText.textColor, C.gold), "slider value gold")

    -- Retail dropdown button: Blizzard art gone, wai's chevron, gold on hover.
    local dd = CreateFrame("DropdownButton", nil, host)
    dd.Background, dd.Arrow, dd.Text = tex(dd), tex(dd), text(dd, nil, "Normal")
    K.walk(host)
    t.eq(dd.waiSkin, "dropdown", "dropdown found by type")
    t.eq(dd.Background.alpha, 0, "dropdown background hidden")
    t.eq(dd.Arrow.alpha, 0, "Blizzard arrow hidden")
    t.eq(dd.waiArrow.texture, T.ARROW, "wai chevron")
    dd.scripts.OnEnter(dd)
    t.ok(same(dd.Text.textColor, C.gold) and same(dd.waiBorder.edges[1].color, C.goldDim), "dropdown gold on hover")
    dd.scripts.OnLeave(dd)

    -- Primary button and a stretch (key binding) button.
    local okay = K.button(button(host, nil, nil, "Okay"), { primary = true })
    t.ok(same(okay.waiBorder.fill.color, C.goldSoft) and same(okay.Text.textColor, C.ink), "primary: gold fill, ink text")
    local slot = CreateFrame("Button", nil, host)
    for _, k in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight", "TopMiddle", "BottomMiddle", "MiddleLeft", "MiddleRight", "MiddleMiddle" }) do
      slot[k] = slot:CreateTexture(nil, "BACKGROUND")
    end
    states(slot)
    K.walk(host)
    t.eq(slot.waiSkin, "button", "stretch button found by shape")
    t.eq(slot.MiddleMiddle.alpha, 0, "stretch art hidden")

    -- Walk options reach the skins: toggles in a Settings-like page.
    local page = CreateFrame("Frame", nil, host)
    local opt = checkbox(page)
    K.walk(page, { check = { style = "toggle" } })
    t.eq(opt.waiStyle, "toggle", "walk passes per-kind options")

    -- Labels: Blizzard's gold remapped to off-white as it's set; grey passes.
    local fs = text(host, nil, "Enable sound")
    fs:SetTextColor(1, 0.82, 0)
    K.label(fs)
    t.ok(same(fs.textColor, C.text), "label off-white")
    fs:SetTextColor(1, 0.82, 0)
    t.ok(same(fs.textColor, C.text), "gold remapped when Blizzard sets it")
    fs:SetTextColor(0.5, 0.5, 0.5)
    t.ok(same(fs.textColor, { 0.5, 0.5, 0.5 }), "grey (disabled) passes")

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

    -- Menus: the retail Menu manager's root menu on open, a submenu as it's acquired; the legacy
    -- DropDownList when it toggles. Nothing is written onto Blizzard's menu frames.
    local menu = W.menu
    W.openMenu(false)
    local root = menu.open
    t.eq(root.bg.alpha, 0, "menu: Blizzard background hidden")
    t.eq(rawget(root, "waiSkin"), nil, "menu: no fields on Blizzard's frame")
    local entryHl, mark, empty = root.entry.hl, root.entry.mark, root.entry.empty
    t.ok(same(entryHl.color, C.gold), "menu: hover bar a gold wash")
    t.ok(same(mark.color, C.goldSoft), "menu: checkmark goldSoft")
    t.ok(same(empty.color, C.muted), "menu: empty box muted")
    -- Blizzard's compositor locks every open menu: the panel goes on a child of ours beneath it.
    local function fills(f)
      local n = 0
      for _, r in ipairs({ f:GetRegions() }) do if r.alpha == 1 and same(r.color or {}, C.bg) then n = n + 1 end end
      return n
    end
    local function canvas(m)
      for _, c in ipairs({ m:GetChildren() }) do if fills(c) > 0 then return c end end
    end
    t.eq(#W.disallowed, 0, "menu: no region made on a locked menu: " .. table.concat(W.disallowed, ", "))
    local under = canvas(root)
    t.ok(under, "menu: the panel drawn on our own child")
    t.eq(fills(under), 1, "menu: one slate fill")
    t.eq(fills(root), 0, "menu: nothing drawn on Blizzard's frame")
    t.ok(under:GetFrameLevel() < root:GetFrameLevel() or root:GetFrameLevel() == 0, "menu: panel beneath the menu")
    root.bg.alpha = 1
    W.openMenu(false)
    t.eq(menu.open, root, "menu: pooled frame reused")
    t.eq(root.bg.alpha, 0, "menu: re-stripped on every open")
    t.eq(canvas(root), under, "menu: panel kept across opens")
    local sub = W.openMenu(true)
    t.eq(sub.bg.alpha, 0, "submenu skinned when acquired")
    t.eq(#W.disallowed, 0, "submenu: no region made on a locked menu")
    -- A menu with its compositor off still gets the panel, on itself.
    W.plainMenus = true
    local plain = W.openMenu(false, true)
    t.eq(plain.bg.alpha, 0, "unlocked menu: stripped")
    t.eq(fills(plain), 1, "unlocked menu: panel on the frame")
    W.plainMenus = false
    W.gamepad = true
    local pad = W.openMenu(false, true)
    t.eq(pad.bg.alpha, 1, "menus left alone with the gamepad UI on")
    W.gamepad = false
    ToggleDropDownMenu(1)
    t.eq(_G.DropDownList1Backdrop.alpha, 0, "legacy list backdrop hidden")
    t.ok(same(_G.DropDownList1Button1Check.color, C.goldSoft), "legacy check goldSoft")
    t.ok(same(_G.DropDownList1Button1Highlight.color, C.gold), "legacy highlight a gold wash")

    -- Hovering, selecting and skinning everything never reached a protected function.
    t.eq(#W.protected, 0, "protected calls: " .. table.concat(W.protected, ", "))
  end,
}
