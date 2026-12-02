-- System window skins: Settings (tabs, category list, every row type, key binding slots, addon
-- canvases left alone), the addon list, macros and the icon picker, popups, the clock and stopwatch,
-- and the colour picker, on retail-shaped stubs. No Blizzard art may be left, and
-- nothing protected is touched.

local function tex(parent, key, layer)
  local t = parent:CreateTexture(nil, layer)
  if key then parent[key] = t end
  return t
end

local function text(parent, key, s, color)
  local fs = parent:CreateFontString()
  fs.text = s or ""
  if color then fs:SetTextColor(unpack(color)) end
  if key then parent[key] = fs end
  return fs
end

local function states(b)
  local n, p, h, d = tex(b), tex(b), tex(b, nil, "HIGHLIGHT"), tex(b)
  b.GetNormalTexture = function() return n end
  b.GetPushedTexture = function() return p end
  b.GetHighlightTexture = function() return h end
  b.GetDisabledTexture = function() return d end
end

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

-- UIMenuButtonStretchTemplate: the key binding slots.
local function stretch(parent, key)
  local b = CreateFrame("Button", nil, parent)
  parent[key] = b
  for _, k in ipairs({ "TopLeft", "TopRight", "BottomLeft", "BottomRight", "TopMiddle", "BottomMiddle", "MiddleLeft", "MiddleRight", "MiddleMiddle" }) do
    tex(b, k, "BACKGROUND")
  end
  states(b)
  b.Text = text(b, nil, "SHIFT-1")
  b.GetFontString = function() return b.Text end
  return b
end

local function checkbox(parent, name, key)
  local cb = CreateFrame("CheckButton", name, parent)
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

local function edit(parent, name, key)
  local e = CreateFrame("EditBox", name, parent)
  if key then parent[key] = e end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(e, k) end
  return e
end

local function dropdown(parent, key)
  local dd = CreateFrame("DropdownButton", nil, parent)
  if key then parent[key] = dd end
  dd.Background, dd.Arrow, dd.Text = tex(dd), tex(dd), text(dd, nil, "High")
  return dd
end

local function stepper(parent, key)
  local b = CreateFrame("Button", nil, parent)
  parent[key] = b
  states(b)
  return b
end

local function scrollbar(parent)
  local sb = CreateFrame("Frame", nil, parent)
  sb.Track = CreateFrame("Frame", nil, sb)
  sb.Track.Thumb = CreateFrame("Button", nil, sb.Track)
  for _, k in ipairs({ "Begin", "Middle", "End" }) do tex(sb.Track.Thumb, k) tex(sb.Track, k) end
  sb.Back = stepper(sb, "Back")
  sb.Forward = stepper(sb, "Forward")
  parent.ScrollBar = sb
  return sb
end

-- A ScrollBox of pooled rows: rows appear as it updates.
local function scrollbox(parent)
  local box = CreateFrame("Frame", nil, parent)
  parent.ScrollBox = box
  box.ScrollTarget = CreateFrame("Frame", nil, box)
  box.rows = {}
  function box:ForEachFrame(fn) for _, r in ipairs(self.rows) do fn(r) end end
  function box:Update() end
  function box:add(build)
    local row = CreateFrame("Frame", nil, self.ScrollTarget)
    build(row)
    self.rows[#self.rows + 1] = row
    return row
  end
  return box
end

-- ButtonFrameTemplate / PortraitFrameTemplate.
local function window(name, title, ntabs)
  local f = CreateFrame("Frame", name, UIParent)
  f.NineSlice = CreateFrame("Frame", nil, f)
  f.Bg = tex(f)
  f.TitleContainer = CreateFrame("Frame", nil, f)
  f.TitleContainer.TitleText = text(f.TitleContainer, nil, title)
  f.CloseButton = CreateFrame("Button", nil, f)
  states(f.CloseButton)
  for i = 1, ntabs or 0 do
    local t = CreateFrame("Button", name .. "Tab" .. i, f)
    for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do tex(t, k) end
    states(t)
    t.Text = text(t, nil, "Tab " .. i)
    t.IsEnabled = function() return not t.off end
  end
  f:Hide()
  return f
end

-- Selector cells (macros, icons): an icon, slot art, a selection texture.
local function cell(row)
  row.Icon = tex(row, nil, "ARTWORK")
  row.SlotBackground = tex(row, nil, "BACKGROUND")
  row.Slot = tex(row, nil, "BORDER") -- an unnamed slot plate
  row.SelectedTexture = tex(row, nil, "OVERLAY")
  row.SelectedTexture:Hide()
  states(row)
end

local GOLD = { 1, 0.82, 0 }

return {
  stubs = function(W)
    -- SettingsPanel ----------------------------------------------------------------------------
    local sp = CreateFrame("Frame", "SettingsPanel", UIParent)
    sp:Hide()
    sp.NineSlice = CreateFrame("Frame", nil, sp)
    tex(sp.NineSlice, "TopEdge")
    sp.NineSlice.Text = text(sp.NineSlice, nil, "Options")
    sp.Bg = tex(sp)
    sp.ClosePanelButton = CreateFrame("Button", nil, sp)
    states(sp.ClosePanelButton)
    button(sp, nil, "CloseButton", "Close")
    button(sp, nil, "ApplyButton", "Apply")
    local search = edit(sp, nil, "SearchBox")
    search.searchIcon = tex(search)
    search.Instructions = text(search, nil, "Search")
    for _, k in ipairs({ "GameTab", "AddOnsTab" }) do
      local t = CreateFrame("Button", nil, sp)
      sp[k] = t
      for _, a in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do tex(t, a) end
      states(t)
      t.Text = text(t, nil, k == "GameTab" and "Game" or "AddOns")
    end
    sp.AddOnsTab.LeftActive:Hide() -- Game is selected

    local cats = CreateFrame("Frame", nil, sp)
    sp.CategoryList = cats
    tex(cats, "Bg")
    scrollbar(cats)
    local cbox = scrollbox(cats)
    W.catHeader = cbox:add(function(r)
      r.Background = tex(r)
      r.Label = text(r, nil, "Game", GOLD)
    end)
    W.catEntry = cbox:add(function(r)
      r.Texture = tex(r)
      r.Texture:SetAtlas("Options_List_Active")
      r.Label = text(r, nil, "Graphics", GOLD)
      r.Toggle = CreateFrame("Button", nil, r)
      states(r.Toggle)
      states(r)
    end)

    sp.Container = CreateFrame("Frame", nil, sp)
    tex(sp.Container, "Bg")
    local list = CreateFrame("Frame", nil, sp.Container)
    sp.Container.SettingsList = list
    list.Header = CreateFrame("Frame", nil, list)
    list.Header.Title = text(list.Header, nil, "Graphics", GOLD)
    tex(list.Header, "HorizontalDivider")
    button(list.Header, nil, "DefaultsButton", "Defaults")
    scrollbar(list)
    local box = scrollbox(list)
    W.settingsBox = box
    W.rowSection = box:add(function(r) r.Title = text(r, nil, "Display", GOLD) end)
    W.rowCheck = box:add(function(r)
      r.Text = text(r, nil, "Vertical sync", GOLD)
      checkbox(r, nil, "Checkbox")
    end)
    W.rowSlider = box:add(function(r)
      r.Text = text(r, nil, "Render scale", GOLD)
      local s = CreateFrame("Frame", nil, r)
      r.SliderWithSteppers = s
      s.Slider = CreateFrame("Slider", nil, s)
      for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(s.Slider, k) end
      local thumb = tex(s.Slider)
      s.Slider.GetThumbTexture = function() return thumb end
      stepper(s, "Back")
      stepper(s, "Forward")
      s.RightText = text(s, nil, "100%")
    end)
    W.rowDropdown = box:add(function(r)
      r.Text = text(r, nil, "Texture quality", GOLD)
      r.Control = CreateFrame("Frame", nil, r)
      dropdown(r.Control, "Dropdown")
      stepper(r.Control, "DecrementButton")
      stepper(r.Control, "IncrementButton")
    end)
    W.rowBinding = box:add(function(r)
      r.Label = text(r, nil, "Move forward", GOLD)
      stretch(r, "Button1")
      stretch(r, "Button2")
    end)
    W.rowButton = box:add(function(r)
      r.Text = text(r, nil, "Reset camera", GOLD)
      button(r, nil, "Button", "Reset")
    end)
    -- An addon's canvas page: its own widgets, never skinned.
    sp.Container.SettingsCanvas = CreateFrame("Frame", nil, sp.Container)
    W.canvasCheck = checkbox(sp.Container.SettingsCanvas)

    -- AddonList --------------------------------------------------------------------------------
    local al = window("AddonList", "AddOns", 0)
    checkbox(al, "AddonListForceLoad")
    button(al, "AddonListOkayButton", nil, "Okay")
    button(al, "AddonListCancelButton", nil, "Cancel")
    local abox = scrollbox(al)
    W.addonRow = abox:add(function(r)
      checkbox(r, nil, "Enabled")
      r.Title = text(r, nil, "Questie", GOLD)
      r.Status = text(r, nil, "Out of date", { 1, 0.1, 0.1 })
      button(r, nil, "LoadAddonButton", "Load")
      states(r)
    end)

    -- Clock and stopwatch ------------------------------------------------------------------------
    local tm = window("TimeManagerFrame", "Clock", 0)
    local sw = CreateFrame("CheckButton", "TimeManagerStopwatchCheck", tm)
    states(sw)
    local swChecked = tex(sw)
    sw.GetCheckedTexture = function() return swChecked end
    sw.GetChecked = function() return sw.on end
    checkbox(tm, "TimeManagerAlarmEnabledButton")
    edit(tm, "TimeManagerAlarmMessageEditBox")
    dropdown(tm, "HourDropdown")
    local stop = CreateFrame("Frame", "StopwatchFrame", UIParent)
    stop:Hide()
    tex(stop, "BackgroundLeft")
    local stab = CreateFrame("Frame", "StopwatchTabFrame", stop)
    for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(stab, k) end
    _G.StopwatchTitle = text(stab, nil, "Stopwatch")
    local sclose = CreateFrame("Button", "StopwatchCloseButton", stab)
    states(sclose)

    -- Colour picker (the stub's ColorPickerFrame): dialog border, header, content, footer.
    local cp = _G.ColorPickerFrame
    cp.Border = CreateFrame("Frame", nil, cp)
    cp.Header = CreateFrame("Frame", nil, cp)
    tex(cp.Header, "LeftBG")
    cp.Header.Text = text(cp.Header, nil, "Color Picker")
    cp.Content = CreateFrame("Frame", nil, cp)
    cp.Content.ColorPicker = CreateFrame("Frame", nil, cp.Content)
    W.wheel = tex(cp.Content.ColorPicker)
    edit(cp.Content, nil, "HexBox")
    cp.Footer = CreateFrame("Frame", nil, cp)
    button(cp.Footer, nil, "OkayButton", "Okay")
    button(cp.Footer, nil, "CancelButton", "Cancel")

    -- Help (a window) and the skip-cinematic dialog.
    window("HelpFrame", "Help", 0)
    local skip = CreateFrame("Frame", "CinematicFrameCloseDialog", UIParent)
    skip:Hide()
    skip.Border = CreateFrame("Frame", nil, skip)
    skip.Text = text(skip, nil, "Are you sure you want to skip this cinematic?")
    button(skip, "CinematicFrameCloseDialogConfirmButton", "ConfirmButton", "Yes")
    button(skip, "CinematicFrameCloseDialogResumeButton", "ResumeButton", "No")

    -- Quick Keybind mode.
    local qk = CreateFrame("Frame", "QuickKeybindFrame", UIParent)
    qk:Hide()
    qk.Header = CreateFrame("Frame", nil, qk)
    qk.Header.Text = text(qk.Header, nil, "Quick Keybind Mode")
    qk.InstructionText = text(qk, nil, "Hover over a button and press a key.")
    button(qk, nil, "OkayButton", "Okay")
    button(qk, nil, "CancelButton", "Cancel")
    checkbox(qk, nil, "UseCharacterBindingsButton")
  end,

  run = function(t)
    local E, W = t.E, t.W
    local T, C = E.T, E.C
    local M = E.modules.skins
    local function same(a, b) return a and b and math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01 end
    if not M.running then
      M:Initialize()
      M.running = true
      W.tick(0.1)
    end
    W.tick(0.02)

    -- Settings: chrome. The title lives in the NineSlice, which keeps its text but not its art.
    local sp = _G.SettingsPanel
    t.eq(sp.waiSkin, "frame", "settings skinned")
    t.eq(sp.Bg.alpha, 0, "settings Bg hidden")
    t.eq(sp.NineSlice.alpha, 1, "settings NineSlice kept for its title")
    t.eq(sp.NineSlice.TopEdge.alpha, 0, "settings NineSlice art hidden")
    t.ok(same(sp.NineSlice.Text.textColor, C.gold), "settings title gold")
    t.eq(sp.ClosePanelButton.waiSkin, "close", "settings ×")
    t.eq(sp.CloseButton.waiSkin, "button", "settings Close button")
    t.eq(sp.ApplyButton.waiSkin, "button", "settings Apply button")
    t.eq(sp.SearchBox.waiSkin, "edit", "settings search field")
    t.ok(same(sp.SearchBox.Instructions.textColor, C.subtle), "search placeholder subtle")
    t.ok(same(sp.SearchBox.searchIcon.color, C.muted), "search glass muted")

    -- Tabs: Game selected by its active art; switching follows the art, no PanelTemplates call.
    local game, addons = sp.GameTab, sp.AddOnsTab
    t.eq(game.waiSkin, "tab", "Game tab skinned")
    t.eq(game.LeftActive.alpha, 0, "tab art hidden")
    t.ok(game.waiLine:IsShown() and same(game.Text.textColor, C.gold), "Game tab active")
    t.ok(not addons.waiLine:IsShown() and same(addons.Text.textColor, C.muted), "AddOns tab inactive")
    game.LeftActive:Hide()
    addons.LeftActive:Show()
    W.tick(0.02)
    t.ok(addons.waiLine:IsShown() and not game.waiLine:IsShown(), "tab state follows the radio group")
    addons.LeftActive:Hide()
    game.LeftActive:Show()
    W.tick(0.02)

    -- Category list.
    t.eq(sp.CategoryList.Bg.alpha, 0, "category list art hidden")
    t.eq(sp.CategoryList.ScrollBar.waiSkin, "scroll", "category scroll bar")
    local head, entry = W.catHeader, W.catEntry
    t.eq(head.Background.alpha, 0, "category header plate hidden")
    t.ok(same(head.Label.textColor, C.goldDim), "category header goldDim")
    t.ok(same(entry.Texture.color, C.gold), "selection bar turned gold")
    t.ok(same(entry.Label.textColor, C.text), "category label off-white")
    entry.Label:SetTextColor(1, 0.82, 0)
    t.ok(same(entry.Label.textColor, C.text), "Blizzard's gold remapped as it's set")
    t.ok(same(entry.Toggle:GetNormalTexture().color, C.goldSoft), "expand arrow goldSoft")

    -- Settings list: header, every row type.
    local list = sp.Container.SettingsList
    t.ok(same(list.Header.Title.textColor, C.gold), "page title gold")
    t.eq(list.Header.HorizontalDivider.alpha, 0, "header divider art hidden")
    t.eq(list.Header.DefaultsButton.waiSkin, "button", "Defaults button")
    t.eq(list.ScrollBar.waiSkin, "scroll", "settings scroll bar")
    t.ok(same(W.rowSection.Title.textColor, C.gold), "section header gold")
    local cb = W.rowCheck.Checkbox
    t.eq(cb.waiStyle, "toggle", "settings check box is a wai switch")
    t.eq(cb:GetCheckedTexture().alpha, 0, "check art hidden")
    t.ok(same(W.rowCheck.Text.textColor, C.text), "row label off-white")
    cb:SetChecked(true)
    W.tick(0.02)
    t.ok(same(cb.waiKnob.color, C.ink), "switch follows Blizzard's SetChecked")
    local s = W.rowSlider.SliderWithSteppers
    t.eq(s.Slider.waiSkin, "slider", "slider skinned")
    t.eq(s.Slider.Left.alpha, 0, "slider art hidden")
    t.eq(s.Back.waiSkin, "stepper", "slider back stepper")
    t.eq(s.Forward.waiSkin, "stepper", "slider forward stepper")
    t.ok(same(s.RightText.textColor, C.gold), "slider value gold")
    local control = W.rowDropdown.Control
    t.eq(control.Dropdown.waiSkin, "dropdown", "dropdown skinned")
    t.eq(control.Dropdown.Arrow.alpha, 0, "dropdown arrow art hidden")
    t.eq(control.DecrementButton.waiSkin, "stepper", "dropdown decrement stepper")
    t.eq(control.IncrementButton.waiSkin, "stepper", "dropdown increment stepper")
    local bind = W.rowBinding
    t.eq(bind.Button1.waiSkin, "button", "binding slot 1")
    t.eq(bind.Button2.waiSkin, "button", "binding slot 2")
    t.eq(bind.Button1.MiddleMiddle.alpha, 0, "binding slot art hidden")
    t.ok(same(bind.Label.textColor, C.text), "binding label off-white")
    t.eq(W.rowButton.Button.waiSkin, "button", "row button")
    -- A row the pool makes later is skinned on the next update.
    local late = W.settingsBox:add(function(r) r.Text = text(r, nil, "Gamma", GOLD) checkbox(r, nil, "Checkbox") end)
    W.settingsBox:Update()
    t.eq(late.Checkbox.waiSkin, "check", "late row skinned on update")
    t.eq(W.canvasCheck.waiSkin, nil, "an addon's canvas page left alone")

    -- Addon list.
    local al = _G.AddonList
    t.eq(al.waiSkin, "frame", "addon list skinned")
    t.eq(_G.AddonListForceLoad.waiStyle, "box", "force-load box")
    t.ok(same(_G.AddonListOkayButton.waiBorder.fill.color, C.goldSoft), "Okay is the gold button")
    t.eq(_G.AddonListCancelButton.waiSkin, "button", "Cancel outline")
    local row = W.addonRow
    t.eq(row.Enabled.waiStyle, "box", "addon row box")
    t.eq(row.LoadAddonButton.waiSkin, "button", "Load button")
    t.ok(same(row.Title.textColor, C.text), "enabled title off-white")
    t.ok(same(row.Status.textColor, { 1, 0.1, 0.1 }), "error status keeps its red")
    t.ok(same(row:GetHighlightTexture().color, C.gold), "row hover a gold wash")

    -- Popups: the confirm button is gold, the rest outline.
    local p = _G.StaticPopup1
    t.ok(same(p.button1.waiBorder.fill.color, C.goldSoft), "popup confirm gold")
    t.ok(same(p.button2.waiBorder.fill.color, C.panel), "popup cancel outline")
    t.eq(_G.CinematicFrameCloseDialog.waiSkin, "frame", "skip-cinematic dialog skinned")
    t.ok(same(_G.CinematicFrameCloseDialogConfirmButton.waiBorder.fill.color, C.goldSoft), "skip confirm gold")
    t.eq(_G.CinematicFrameCloseDialogResumeButton.waiSkin, "button", "resume outline")

    -- Clock: the stopwatch toggle keeps its icon in a hairline; the rest are wai controls.
    local sw = _G.TimeManagerStopwatchCheck
    t.eq(sw.waiSkin, "iconCheck", "stopwatch toggle")
    t.eq(sw:GetNormalTexture().alpha, 1, "stopwatch icon kept")
    t.eq(sw:GetCheckedTexture().alpha, 0, "checked glow hidden")
    sw.on = true
    W.tick(0.02)
    t.ok(same(sw.waiBorder.edges[1].color, C.goldSoft), "checked stopwatch outlined goldSoft")
    t.eq(_G.TimeManagerAlarmEnabledButton.waiStyle, "box", "alarm box")
    t.eq(_G.TimeManagerAlarmMessageEditBox.waiSkin, "edit", "alarm message field")
    t.eq(_G.TimeManagerFrame.HourDropdown.waiSkin, "dropdown", "hour dropdown")
    t.eq(_G.StopwatchFrame.BackgroundLeft.alpha, 0, "stopwatch art hidden")
    t.eq(_G.StopwatchTabFrame.Middle.alpha, 0, "stopwatch tab art hidden")
    t.ok(same(_G.StopwatchTitle.textColor, C.gold), "stopwatch title gold")
    t.eq(_G.StopwatchCloseButton.waiSkin, "close", "stopwatch ×")

    -- Colour picker: chrome restyled, the wheel untouched.
    local cp = _G.ColorPickerFrame
    t.eq(cp.Border.alpha, 0, "picker border hidden")
    t.ok(same(cp.Header.Text.textColor, C.gold), "picker title gold")
    t.eq(W.wheel.alpha, 1, "colour wheel untouched")
    t.eq(cp.Content.HexBox.waiSkin, "edit", "hex field")
    t.ok(same(cp.Footer.OkayButton.waiBorder.fill.color, C.goldSoft), "picker Okay gold")

    -- Help and Quick Keybind.
    t.eq(_G.HelpFrame.waiSkin, "frame", "help skinned")
    local qk = _G.QuickKeybindFrame
    t.eq(qk.waiSkin, "frame", "quick keybind skinned")
    t.ok(same(qk.InstructionText.textColor, C.text), "instructions off-white")
    t.ok(same(qk.OkayButton.waiBorder.fill.color, C.goldSoft), "quick keybind Okay gold")
    t.eq(qk.UseCharacterBindingsButton.waiSkin, "check", "character bindings box")

    -- Macros (load-on-demand): window, grid, editor; then the icon picker.
    local mf = window("MacroFrame", "Macros", 2)
    tex(mf, "HorizontalBar")
    _G.MacroHorizontalBarLeft = mf.HorizontalBar
    local picked = CreateFrame("Button", "MacroFrameSelectedMacroButton", mf)
    picked.Icon = tex(picked)
    states(picked)
    _G.MacroFrameSelectedMacroName = text(mf, nil, "Mount")
    _G.MacroFrameCharLimitText = text(mf, nil, "12/255")
    local back = CreateFrame("Frame", "MacroFrameTextBackground", mf)
    back.NineSlice = CreateFrame("Frame", nil, back)
    tex(back, "Bg")
    _G.MacroFrameText = CreateFrame("EditBox", "MacroFrameText", mf)
    button(mf, "MacroSaveButton", nil, "Save")
    mf.MacroSelector = CreateFrame("Frame", nil, mf)
    local grid = scrollbox(mf.MacroSelector)
    local mcell = grid:add(cell)
    local pop = CreateFrame("Frame", "MacroPopupFrame", UIParent)
    pop:Hide()
    pop.Border = CreateFrame("Frame", nil, pop)
    local bb = CreateFrame("Frame", nil, pop)
    pop.BorderBox = bb
    tex(bb, "Art")
    bb.SelectedIconArea = CreateFrame("Frame", nil, bb)
    local sel = CreateFrame("Button", nil, bb.SelectedIconArea)
    bb.SelectedIconArea.SelectedIconButton = sel
    sel.Icon = tex(sel)
    states(sel)
    edit(bb, nil, "IconSelectorEditBox")
    button(bb, nil, "OkayButton", "Okay")
    button(bb, nil, "CancelButton", "Cancel")
    pop.IconSelector = CreateFrame("Frame", nil, pop)
    scrollbar(pop.IconSelector)
    local icons = scrollbox(pop.IconSelector)
    local icell = icons:add(cell)
    -- An old-style numbered macro button, outside any ScrollBox.
    local legacy = CreateFrame("CheckButton", "MacroButton1", mf)
    _G.MacroButton1Icon = tex(legacy, nil, "ARTWORK")
    tex(legacy, "Stone", "BACKGROUND")
    states(legacy)
    W.addons = W.addons or {}
    W.addons.Blizzard_MacroUI = true
    W.fire("ADDON_LOADED", "Blizzard_MacroUI")
    t.eq(mf.waiSkin, "frame", "macro window skinned")
    t.eq(_G.MacroFrameTab1.waiSkin, "tab", "macro tabs")
    t.eq(mf.HorizontalBar.alpha, 0, "macro bar art hidden")
    t.eq(picked.waiSkin, "item", "selected macro icon")
    t.ok(same(_G.MacroFrameSelectedMacroName.textColor, C.gold), "macro name gold")
    t.ok(same(_G.MacroFrameCharLimitText.textColor, C.muted), "char limit muted")
    t.eq(back.NineSlice.alpha, 0, "editor art hidden")
    t.eq(_G.MacroSaveButton.waiSkin, "button", "macro Save")
    t.eq(mcell.waiSkin, "item", "macro grid cell")
    t.eq(mcell.SlotBackground.alpha, 0, "cell slot art hidden")
    t.eq(mcell.Slot.alpha, 0, "any slot plate hidden")
    t.eq(mcell.Icon.alpha, 1, "cell icon kept")
    t.eq(mcell.SelectedTexture.alpha, 0, "Blizzard selection glow hidden")
    mcell.SelectedTexture:Show()
    W.tick(0.02)
    t.ok(same(mcell.waiBorder.edges[1].color, C.goldSoft), "selected cell outlined goldSoft")
    t.eq(pop.waiSkin, "frame", "icon picker skinned")
    t.eq(bb.Art.alpha, 0, "picker box art hidden")
    t.eq(sel.waiSkin, "item", "picked icon")
    t.eq(bb.IconSelectorEditBox.waiSkin, "edit", "macro name field")
    t.ok(same(bb.OkayButton.waiBorder.fill.color, C.goldSoft), "picker Okay gold")
    t.eq(icell.waiSkin, "item", "icon grid cell")
    t.eq(legacy.waiSkin, "item", "numbered macro button found outside a ScrollBox")
    t.eq(legacy.Stone.alpha, 0, "its slot art hidden")
    t.eq(_G.MacroButton1Icon.alpha, 1, "its icon kept")
    local later = CreateFrame("Button", nil, mf.MacroSelector)
    cell(later)
    mf:Hide()
    mf:Show()
    t.eq(later.waiSkin, "item", "a cell made later skinned when the window shows")
    t.eq(pop.IconSelector.ScrollBar.waiSkin, "scroll", "icon grid scroll bar")

    -- Nothing protected was reached.
    t.eq(#(W.protected or {}), 0, "protected calls: " .. table.concat(W.protected or {}, ", "))
    t.ok(T, "theme loaded")
  end,
}
