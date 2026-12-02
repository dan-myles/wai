-- Action bars: Blizzard's buttons reparented into wai bars, Blizzard's bars retired, the layout
-- maths, combat deferral, tints, procs, visibility, keybind mode and movers.

-- Key bindings the client keeps: key -> command. Re-installed in run(), in case a later suite's
-- stubs replace these globals.
local function bindingStubs(W)
  W.bindings = W.bindings or {}
  _G.GetBindingKey = function(command)
    local keys = {}
    for key, cmd in pairs(W.bindings) do if cmd == command then keys[#keys + 1] = key end end
    table.sort(keys)
    return unpack(keys)
  end
  _G.SetBinding = function(key, command) W.bindings[key] = command end
  _G.SaveBindings = function(set) W.savedBindings = set end
  _G.GetCurrentBindingSet = function() return 2 end
  _G.GetBindingAction = function(key) return W.bindings[key] or "" end
end

-- A retail-style action button: the regions and mixin methods the module touches.
local function button(W, name, parent, id)
  local b = CreateFrame("CheckButton", name, parent, "SecureActionButtonTemplate")
  b:SetSize(45, 45)
  b:SetID(id)
  b.action = id
  b.icon = b:CreateTexture(name .. "Icon", "BACKGROUND")
  b.HotKey = b:CreateFontString(name .. "HotKey", "ARTWORK")
  b.HotKey:SetText("s-" .. id)
  b.Count = b:CreateFontString(name .. "Count", "ARTWORK")
  b.Name = b:CreateFontString(name .. "Name", "ARTWORK")
  b.cooldown = CreateFrame("Cooldown", name .. "Cooldown", b, "CooldownFrameTemplate")
  b.NormalTexture = b:CreateTexture(nil, "OVERLAY")
  b.IconMask = b:CreateMaskTexture()
  for _, k in ipairs({ "Border", "SlotArt", "SlotBackground", "FloatingBG", "Flash" }) do b[k] = b:CreateTexture(nil, "OVERLAY") end
  function b:GetNormalTexture() return self.NormalTexture end
  function b:SetHighlightTexture(t) self.highlight = t end
  function b:GetHighlightTexture() return self.highlight end
  function b:SetPushedTexture(t) self.pushed = t end
  function b:SetCheckedTexture(t) self.checked = t end
  -- What Blizzard's refreshes do: put the art back and rewrite the hotkey.
  function b:UpdateButtonArt() self.NormalTexture:SetAlpha(1); self.SlotArt:SetAlpha(1) end
  function b:UpdateHotkeys() self.HotKey:SetAlpha(1); self.HotKey:SetText("s-" .. self:GetID()) end
  function b:UpdateUsable() self.icon:SetVertexColor(1, 1, 1) end
  function b.icon:SetVertexColorFromBoolean(v, yes, no) self.fromBoolean = { v, yes, no } end
  return b
end

return {
  stubs = function(W)
    bindingStubs(W)
    W.usable = {}
    W.forms = 3
    _G.IsUsableAction = function(slot) local u = W.usable[slot]; if u then return u[1], u[2] end return true, false end
    _G.HasAction = function(slot) return slot ~= 12 end
    _G.GetNumShapeshiftForms = function() return W.forms end
    _G.BINDING_NAME_ACTIONBUTTON3 = "Action Button 3"
    -- Blizzard's globals the module hooks.
    _G.ActionButton_UpdateRangeIndicator = function(b, checks, inRange) b.HotKey:SetVertexColor(inRange == false and 1 or 0.6, 0, 0) end
    _G.ActionButton_ShowOverlayGlow = function(b) b.SpellActivationAlert = rawget(b, "SpellActivationAlert") or W.new("Frame", b) end
    _G.ActionButton_HideOverlayGlow = function() end
    _G.MainMenuBarVehicleLeaveButton = CreateFrame("Button", "MainMenuBarVehicleLeaveButton", UIParent)

    -- Retail bars: the main bar's Edit Mode re-layout re-anchors its buttons to itself.
    _G.MainActionBar = CreateFrame("Frame", "MainActionBar", UIParent)
    _G.MultiBar5 = CreateFrame("Frame", "MultiBar5", UIParent)
    local bars = {
      { MainActionBar, "ActionButton", 12 }, { MultiBarBottomLeft, "MultiBarBottomLeftButton", 12 },
      { MultiBarBottomRight, "MultiBarBottomRightButton", 12 }, { MultiBarRight, "MultiBarRightButton", 12 },
      { MultiBarLeft, "MultiBarLeftButton", 12 }, { MultiBar5, "MultiBar5Button", 12 },
      { StanceBar, "StanceButton", 10 }, { PetActionBar, "PetActionButton", 10 },
    }
    -- MultiBars hold their page; their buttons read it through useparent-actionpage, like the client.
    MultiBarBottomLeft:SetAttribute("actionpage", 6)
    MultiBarRight:SetAttribute("actionpage", 3)
    for _, def in ipairs(bars) do
      local bar, prefix = def[1], def[2]
      bar.actionButtons = {}
      for i = 1, def[3] do
        bar.actionButtons[i] = button(W, prefix .. i, bar, i)
        if bar ~= MainActionBar then bar.actionButtons[i]:SetAttribute("useparent-actionpage", true) end
      end
      function bar:UpdateGridLayout()
        for i, b in ipairs(self.actionButtons) do b:ClearAllPoints(); b:SetPoint("LEFT", self, "LEFT", i * 50, 0) end
      end
    end
    _G.EditModeManagerFrame = CreateFrame("Frame", "EditModeManagerFrame", UIParent)
    function EditModeManagerFrame:ExitEditMode() MultiBarBottomLeft:UpdateGridLayout() end

    -- Retail micro menu and bags: containers holding their buttons.
    _G.MicroMenu = CreateFrame("Frame", "MicroMenu", UIParent)
    MicroMenu:SetSize(230, 30)
    _G.CharacterMicroButton = CreateFrame("Button", "CharacterMicroButton", MicroMenu)
    _G.BagsBar = CreateFrame("Frame", "BagsBar", UIParent)
    BagsBar:SetSize(180, 40)
    for _, n in ipairs({ "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterBag1Slot" }) do
      local b = CreateFrame("Button", n, BagsBar)
      b.icon = b:CreateTexture(n .. "IconTexture")
    end
    _G.StatusTrackingBarManager = CreateFrame("Frame", "StatusTrackingBarManager", UIParent)
  end,

  run = function(t)
    local E, W, ok, eq = t.E, t.W, t.ok, t.eq
    bindingStubs(W)
    local M = E.modules.bars
    ok(M.running, "bars module running")
    ok(M.built, "bars built at login")

    -- Buttons live in wai bars ------------------------------------------------------------------------
    -- Bar 1's buttons page through Blizzard's main bar, so the bar moves into ours with them.
    eq(ActionButton1:GetParent(), MainActionBar, "main buttons stay on the main bar")
    eq(MainActionBar:GetParent(), WaiBar1, "main bar inside Bar 1")
    eq(MainActionBar:GetAlpha(), 1, "main bar visible (its buttons inherit alpha)")
    eq(select(2, ActionButton1:GetPoint(1)), WaiBar1, "main buttons laid out on Bar 1")
    eq(MultiBarBottomLeftButton12:GetParent(), WaiBar2, "bottom left in Bar 2")
    eq(MultiBarBottomRightButton1:GetParent(), WaiBar3, "bottom right in Bar 3")
    eq(MultiBarRightButton1:GetParent(), WaiBar4, "right in Bar 4")
    eq(MultiBarLeftButton1:GetParent(), WaiBar5, "left in Bar 5")
    eq(MultiBarBottomLeftButton3:GetAttribute("actionpage"), 6, "bar 2 keeps its page after the move")
    eq(MultiBarRightButton1:GetAttribute("actionpage"), 3, "bar 4 keeps its page")
    eq(ActionButton1:GetAttribute("actionpage"), nil, "bar 1 still pages natively")
    eq(MultiBar5Button1:GetParent(), WaiBar6, "MultiBar5 in Bar 6 when it exists")
    eq(StanceButton1:GetParent(), WaiStanceBar, "stance buttons in the stance bar")
    eq(PetActionButton1:GetParent(), WaiPetBar, "pet buttons in the pet bar")
    eq(MicroMenu:GetParent(), WaiMicroBar, "micro menu adopted")
    eq(BagsBar:GetParent(), WaiBagBar, "bag bar adopted")
    eq(MainMenuBarVehicleLeaveButton:GetParent(), WaiVehicleExit, "vehicle exit adopted")
    ok(not E.defaults.bars.bar7, "bars that don't exist get no options")

    -- Blizzard's bars retired ------------------------------------------------------------------------------
    for _, name in ipairs({ "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5", "StanceBar", "MainMenuBarArtFrame", "MicroButtonAndBagsBar" }) do
      eq(_G[name]:GetParent(), E.hidden, name .. " parked")
    end
    eq(PetActionBar:GetAlpha(), 0, "pet bar kept running, see-through")
    ok(PetActionBar:GetParent() ~= E.hidden, "pet bar not parked (its OnUpdate drives the buttons)")
    eq(StatusTrackingBarManager:GetParent(), E.hidden, "XP/rep bars killed")

    -- Flat skin ---------------------------------------------------------------------------------------------------
    local s = M.state[ActionButton1]
    eq(ActionButton1.NormalTexture:GetAlpha(), 0, "normal texture stripped")
    eq(ActionButton1.SlotArt:GetAlpha(), 0, "slot art stripped")
    eq(ActionButton1.Border:GetAlpha(), 0, "border stripped")
    eq(ActionButton1.HotKey:GetAlpha(), 0, "Blizzard's hotkey hidden")
    ok(ActionButton1.highlight ~= nil, "gold hover state set")
    ActionButton1:UpdateButtonArt()
    eq(ActionButton1.NormalTexture:GetAlpha(), 0, "art re-stripped after Blizzard redraws it")
    ActionButton1:UpdateHotkeys()
    eq(ActionButton1.HotKey:GetAlpha(), 0, "hotkey hidden again after Blizzard rewrites it")
    eq(ActionButton1:GetWidth(), 31, "buttons resized")
    eq(s.command, "ACTIONBUTTON1", "binding command")
    eq(M.state[MultiBarBottomLeftButton2].command, "MULTIACTIONBAR1BUTTON2", "bar 2 command")
    eq(M.state[StanceButton3].command, "SHAPESHIFTBUTTON3", "stance command")
    eq(M.state[PetActionButton4].command, "BONUSACTIONBUTTON4", "pet command")

    -- Key labels ---------------------------------------------------------------------------------------------------
    eq(M.shortKey("SHIFT-1"), "S1", "shift")
    eq(M.shortKey("CTRL-SHIFT-Q"), "CSQ", "two modifiers")
    eq(M.shortKey("ALT-BUTTON4"), "AM4", "mouse button")
    eq(M.shortKey("MOUSEWHEELUP"), "WU", "wheel")
    eq(M.shortKey("NUMPAD3"), "N3", "numpad")
    eq(M.shortKey("SHIFT--"), "S-", "shift minus")
    eq(M.shortKey("="), "=", "equals")
    eq(M.shortKey("NUMPADMINUS"), "N-", "numpad minus")
    -- A main-keyboard key wins over a numpad one bound to the same button (the client may list the
    -- numpad key first, as the stub does here).
    W.bindings["NUMPADPLUS"] = "ACTIONBUTTON11"
    W.bindings["Z"] = "ACTIONBUTTON11"
    W.fire("UPDATE_BINDINGS")
    eq(M.state[ActionButton11].key:GetText(), "Z", "the real key over its numpad twin")
    W.bindings["Z"] = nil
    W.fire("UPDATE_BINDINGS")
    eq(M.state[ActionButton11].key:GetText(), "N+", "numpad alone keeps its short form")
    W.bindings["NUMPADPLUS"] = nil
    eq(M.shortKey(nil), "", "unbound")
    W.bindings["SHIFT-1"] = "MULTIACTIONBAR1BUTTON1"
    W.bindings["Q"] = "MULTIACTIONBAR1BUTTON7"
    W.fire("UPDATE_BINDINGS")
    eq(M.state[MultiBarBottomLeftButton1].key:GetText(), "S1", "S1 label")
    eq(M.state[MultiBarBottomLeftButton7].key:GetText(), "Q", "Q label")
    E.set("bars.hotkeys", false)
    eq(M.state[MultiBarBottomLeftButton1].key:GetText(), "", "labels off")
    E.set("bars.hotkeys", true)

    -- Layout maths -------------------------------------------------------------------------------------------------
    local points, w, h = M.grid(12, 12, 31, 3, 198)
    eq(w, 600, "split row width")
    eq(h, 31, "one row")
    eq(points[6][1], 170, "button 6 left of the gap")
    eq(points[7][1] - (points[6][1] + 31), 198, "split gap between 6 and 7")
    points, w, h = M.grid(12, 6, 31, 3, 0)
    eq(w, 6 * 31 + 5 * 3, "two rows of six")
    eq(h, 65, "two rows high")
    eq(points[7][2], -34, "button 7 starts row two")
    points, w, h = M.grid(12, 1, 31, 3, 198)
    eq(w, 31, "split ignored on a column")
    eq(h, 405, "column of twelve")
    eq(WaiBar1:GetWidth(), 600, "Bar 1 split around the ring")
    eq(select(4, ActionButton7:GetPoint(1)), 399, "button 7 right of the ring")
    -- Four bars round the ring, none on the screen's edges: each a split row, stacked 34 apart,
    -- bar 1 on top; on each row buttons 1-6 sit left of the ring and 7-12 right, in order.
    local ys = {}
    for i = 1, 4 do
      local bar = _G["WaiBar" .. i]
      ok(bar:IsShown(), "bar " .. i .. " shown by default")
      eq(bar:GetWidth(), 600, "bar " .. i .. " split around the ring")
      local point, _, rel, x, y = E.movers["Bar" .. i]:GetPoint(1)
      eq(point .. rel, "BOTTOMBOTTOM", "bar " .. i .. " at the bottom")
      eq(x, 0, "bar " .. i .. " centred")
      ys[i] = y
    end
    ok(ys[1] - ys[2] == 34 and ys[2] - ys[3] == 34 and ys[3] - ys[4] == 34, "rows stacked 34 apart, bar 1 on top")
    for _, m in pairs(E.movers) do
      local point = m:GetPoint(1)
      if m.frame and m.frame.GetName and tostring(m.frame:GetName()):match("^WaiBar") then
        ok(not tostring(point):find("RIGHT") and not tostring(point):find("LEFT"), m.name .. " not on a screen edge")
      end
    end
    for _, prefix in ipairs({ "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton" }) do
      local last = -1
      for i = 1, 12 do
        local x = select(4, _G[prefix .. i]:GetPoint(1))
        ok(x > last, prefix .. i .. " right of " .. prefix .. (i - 1))
        last = x
        if i <= 6 then ok(x + 31 <= 201, prefix .. i .. " left of the ring") else ok(x >= 399, prefix .. i .. " right of the ring") end
      end
    end
    -- Bars 3 and 4 keep their own pages and bindings.
    eq(MultiBarRightButton1:GetAttribute("actionpage"), 3, "bar 4 keeps its page")
    eq(M.state[MultiBarBottomRightButton1].command, "MULTIACTIONBAR2BUTTON1", "bar 3 binds as MULTIACTIONBAR2")
    eq(M.state[MultiBarRightButton1].command, "MULTIACTIONBAR3BUTTON1", "bar 4 binds as MULTIACTIONBAR3")
    eq(WaiStanceBar:GetWidth(), 3 * 24 + 2 * 3, "stance bar sized to known forms")
    eq(WaiPetBar:GetWidth(), 5 * 24 + 4 * 3, "pet bar two rows of five, inside the gap over the ring")
    eq(StanceButton4:GetParent(), E.hidden, "unused stance slots parked")
    ok(E.set("bars.bar1.split", 0), "split off")
    eq(WaiBar1:GetWidth(), 12 * 31 + 11 * 3, "no split")
    ok(E.set("bars.bar1.buttons", 10), "fewer buttons")
    eq(ActionButton11:GetParent(), E.hidden, "extra buttons parked")
    E.set("bars.bar1.buttons", 12)
    E.set("bars.bar1.split", 198)
    eq(ActionButton11:GetParent(), MainActionBar, "buttons come back")

    -- Blizzard re-laying out a parked bar is undone --------------------------------------------------------------
    MultiBarBottomLeft:UpdateGridLayout()
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), WaiBar2, "grid layout hook restores our anchor")
    EditModeManagerFrame:ExitEditMode()
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), WaiBar2, "Edit Mode exit restores our anchor")

    -- Options wait for combat ---------------------------------------------------------------------------------------
    W.combat(true)
    ok(E.set("bars.bar2.size", 36), "set in combat")
    eq(MultiBarBottomLeftButton1:GetWidth(), 31, "not applied in combat")
    MultiBarBottomLeft:UpdateGridLayout()
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), MultiBarBottomLeft, "Blizzard's combat layout waits too")
    W.combat(false)
    eq(MultiBarBottomLeftButton1:GetWidth(), 36, "applied after combat")
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), WaiBar2, "layout restored after combat")
    E.set("bars.bar2.size", 31)

    -- Visibility -------------------------------------------------------------------------------------------------------
    E.set("bars.bar2.visibility", "hidden")
    ok(not WaiBar2:IsShown(), "hidden")
    E.set("bars.bar2.visibility", "combat")
    eq(WaiBar2.drivers.visibility, "[combat] show; hide", "combat driver")
    eq(WaiPetBar.drivers.visibility, "[pet] show; hide", "pet bar follows the pet")
    E.set("bars.pet.visibility", "combat")
    eq(WaiPetBar.drivers.visibility, "[combat,pet] show; hide", "pet in combat")
    E.set("bars.pet.visibility", "always")
    E.set("bars.bar2.visibility", "mouseover")
    eq(WaiBar2.drivers.visibility, nil, "driver dropped")
    ok(WaiBar2:IsShown(), "shown for mouseover")
    eq(WaiBar2:GetAlpha(), 0, "invisible until pointed at")
    MultiBarBottomLeftButton4.scripts.OnEnter(MultiBarBottomLeftButton4)
    eq(WaiBar2:GetAlpha(), 1, "appears on mouseover")
    MultiBarBottomLeftButton4.scripts.OnLeave(MultiBarBottomLeftButton4)
    W.tick(0.1)
    eq(WaiBar2:GetAlpha(), 0, "gone once the pointer leaves")
    W.fire("ACTIONBAR_SHOWGRID")
    eq(WaiBar2:GetAlpha(), 1, "shown while dragging a spell")
    W.fire("ACTIONBAR_HIDEGRID")
    E.set("bars.bar2.visibility", "always")
    E.set("bars.bar5.enabled", false)
    ok(not WaiBar5:IsShown(), "disabled bar hidden")
    E.set("bars.fade", true)
    eq(WaiBar1:GetAlpha(), 0.35, "faded out of combat")
    W.combat(true)
    eq(WaiBar1:GetAlpha(), 1, "full in combat")
    W.combat(false)
    E.set("bars.fade", false)
    eq(WaiBar1:GetAlpha(), 1, "fade off")
    W.forms = 0
    W.fire("UPDATE_SHAPESHIFT_FORMS")
    ok(not WaiStanceBar:IsShown(), "no forms, no stance bar")
    W.forms = 3
    W.fire("UPDATE_SHAPESHIFT_FORMS")
    ok(WaiStanceBar:IsShown(), "stance bar back")
    eq(WaiMicroBar:GetAlpha(), 0, "micro menu hidden until mouseover")

    -- Range, power and proc tints -----------------------------------------------------------------------------------
    local red, blue = E.get("bars.rangeColor"), E.get("bars.manaColor")
    ActionButton_UpdateRangeIndicator(ActionButton2, true, false)
    eq(ActionButton2.icon.color[1], red[1], "out of range is red")
    ActionButton_UpdateRangeIndicator(ActionButton2, true, true)
    eq(ActionButton2.icon.color[1], 1, "in range is white")
    W.usable[3] = { false, true }
    ActionButton3:UpdateUsable()
    eq(ActionButton3.icon.color[3], blue[3], "no mana is blue")
    W.usable[3] = { W.secret(true), W.secret(false) }
    ActionButton_UpdateRangeIndicator(ActionButton3, W.secret(true), W.secret(false))
    ok(ActionButton3.icon.fromBoolean ~= nil, "secret range goes to the client")
    W.usable[3] = nil
    ActionButton_ShowOverlayGlow(ActionButton5)
    ok(M.state[ActionButton5].glow:IsShown(), "gold proc glow")
    ok(M.state[ActionButton5].glow.pulse:IsPlaying(), "glow pulses")
    eq(ActionButton5.SpellActivationAlert:GetAlpha(), 0, "Blizzard's alert hidden")
    ActionButton_HideOverlayGlow(ActionButton5)
    ok(not M.state[ActionButton5].glow:IsShown(), "glow off")

    -- Empty slots -------------------------------------------------------------------------------------------------------
    ok(bit.band(ActionButton12:GetAttribute("showgrid") or 0, 1024) > 0, "grid shown by default")
    ok(ActionButton12:IsShown(), "empty slot visible")
    E.set("bars.showGrid", false)
    eq(ActionButton12:GetAttribute("showgrid"), 0, "grid reason cleared")
    ok(not ActionButton12:IsShown(), "empty slot hidden without the grid")
    E.set("bars.showGrid", true)

    -- Keybind mode -------------------------------------------------------------------------------------------------------
    SlashCmdList.WAIUI("bind")
    ok(M.binding, "/wui bind opens keybind mode")
    ok(WaiBindPanel:IsShown(), "hint panel shown")
    ActionButton3.scripts.OnEnter(ActionButton3)
    ok(WaiBindCatcher:IsShown(), "catcher covers the hovered button")
    W.shift = true
    WaiBindCatcher.scripts.OnKeyDown(WaiBindCatcher, "3")
    W.shift = nil
    eq(W.bindings["SHIFT-3"], "ACTIONBUTTON3", "SetBinding with modifiers")
    eq(W.savedBindings, 2, "saved to the current set")
    eq(M.state[ActionButton3].key:GetText(), "S3", "label follows")
    WaiBindCatcher.scripts.OnKeyDown(WaiBindCatcher, "LSHIFT")
    WaiBindCatcher.scripts.OnMouseWheel(WaiBindCatcher, 1)
    eq(W.bindings.MOUSEWHEELUP, "ACTIONBUTTON3", "wheel binds")
    WaiBindCatcher.scripts.OnKeyDown(WaiBindCatcher, "ESCAPE")
    eq(W.bindings["SHIFT-3"], nil, "Esc clears")
    eq(W.bindings.MOUSEWHEELUP, nil, "Esc clears every key")
    eq(M.state[ActionButton3].key:GetText(), "", "label cleared")
    W.combat(true)
    ok(not M.binding, "combat closes keybind mode")
    ok(not WaiBindPanel:IsShown(), "panel closed")
    SlashCmdList.WAIBIND()
    ok(not M.binding, "no keybind mode in combat")
    W.combat(false)
    SlashCmdList.WAIBIND()
    ok(M.binding, "/waibind toggles on")
    SlashCmdList.WAIBIND()
    ok(not M.binding, "and off")

    -- Movers -------------------------------------------------------------------------------------------------------------
    for _, name in ipairs({ "Bar1", "Bar2", "Bar3", "Bar4", "Bar5", "Bar6", "StanceBar", "PetBar", "MicroBar", "BagBar", "VehicleExit" }) do
      ok(E.movers[name], "mover " .. name)
    end
    local m = E.movers.Bar1
    eq(m.default[1], "BOTTOM", "Bar1 point")
    eq(m.default[4], 110, "Bar1 height")
    eq(E.movers.Bar2.default[4], 76, "Bar2 under it")
    eq(E.movers.Bar3.default[4], 42, "Bar3 under bar 2")
    eq(E.movers.Bar4.default[4], 8, "Bar4 at the bottom")
    eq(E.movers.PetBar.default[4], 218, "pet bar above the cast bar")
    eq(E.movers.PetBar.default[3], 0, "pet bar centred, clear of the pet's plate")
    eq(E.movers.StanceBar.default[4], 276, "stance bar above the pet bar")
    ok(E.set("movers.Bar1", { "BOTTOM", "BOTTOM", 0, 100 }), "agent moves Bar1")
    eq(WaiBar1:GetPoint(1), "BOTTOM", "Bar1 follows its mover")
    E.set("movers.Bar1", false)

    -- The options page and what the agent reads ----------------------------------------------------------------------
    E.options("bars")
    ok(#W.texts("Show key bindings") == 1, "general options drawn")
    ok(#W.texts("Middle gap") >= 2, "per-bar options drawn")
    _G.WaiUIOptions:Hide()
    ok(E.describe("bars"):find("bars.bar1.split"), "agent sees the split option")
    E.resetProfile("bars")
    eq(WaiBar1:GetWidth(), 600, "reset restores the default layout")
  end,
}
