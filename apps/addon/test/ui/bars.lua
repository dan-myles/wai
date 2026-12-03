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
    -- Pet actions: 1 is the active command, 4 autocasts, 5 could autocast but doesn't.
    _G.GetPetActionInfo = function(i)
      if i == 1 then return "PET_ACTION_ATTACK", "PET_ATTACK_TEXTURE", true, true, false, false end
      if i == 4 then return "Growl", 132270, false, false, true, true end
      if i == 5 then return "Claw", 132140, false, false, true, false end
      return nil
    end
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
    eq(MicroMenu:GetParent(), E.hidden, "Blizzard's micro menu parked")
    eq(BagsBar:GetParent(), E.hidden, "Blizzard's bag bar parked")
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
    eq(ActionButton1:GetWidth(), 32, "buttons resized")
    eq(s.command, "ACTIONBUTTON1", "binding command")
    eq(M.state[MultiBarBottomLeftButton2].command, "MULTIACTIONBAR1BUTTON2", "bar 2 command")
    eq(M.state[StanceButton3].command, "SHAPESHIFTBUTTON3", "stance command")
    eq(M.state[PetActionButton4].command, "BONUSACTIONBUTTON4", "pet command")

    -- Key labels ---------------------------------------------------------------------------------------------------
    eq(M.shortKey("SHIFT-1"), "S1", "shift")
    eq(M.shortKey("CTRL-SHIFT-Q"), "CSQ", "two modifiers")
    eq(M.shortKey("ALT-BUTTON4"), "AM4", "mouse button")
    eq(M.shortKey("MOUSEWHEELUP"), "WU", "wheel up")
    eq(M.shortKey("CTRL-MOUSEWHEELDOWN"), "CWD", "ctrl wheel down")
    eq(M.shortKey("META-MOUSEWHEELUP"), "MWU", "command, short")
    eq(M.shortKey("MINUS"), "-", "minus key")
    eq(M.shortKey("SHIFT-EQUALS"), "S=", "shift equals")
    eq(M.shortKey("PAGEDOWN"), "PgDn", "page down")
    eq(M.shortKey("UP"), "Up", "arrow key")
    for _, k in ipairs({ "MOUSEWHEELUP", "CTRL-MOUSEWHEELDOWN", "UP", "LEFT", "META-SHIFT-PAGEDOWN" }) do
      ok(not M.shortKey(k):find("[\128-\255]"), k .. ": ASCII only, the client boxes other glyphs")
      ok(#M.shortKey(k) <= 6, k .. ": short enough for a button's corner (fitKey shrinks the rest)")
    end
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
    local points, w, h = M.grid(12, 12, 32, 4)
    eq(w, 12 * 32 + 11 * 4, "one row of twelve")
    eq(h, 32, "one row high")
    eq(points[12][1], 11 * 36, "button 12 last")
    points, w, h = M.grid(12, 6, 32, 4)
    eq(w, 6 * 32 + 5 * 4, "two rows of six")
    eq(h, 68, "two rows high")
    eq(points[7][2], -36, "button 7 starts row two")
    eq(points[7][1], 0, "under button 1")
    points, w, h = M.grid(12, 1, 32, 4)
    eq(w, 32, "a column")
    eq(h, 12 * 32 + 11 * 4, "column of twelve")

    -- Each 12-button bar is a whole 6x2 block on one side of the ring, 1-6 over 7-12: bar 1 left and
    -- bar 2 right on top, bar 3 under bar 1 and bar 4 under bar 2.
    local CL = E.cluster
    local sides = { Bar1 = { "BOTTOMRIGHT", -CL.side, CL.row1 }, Bar2 = { "BOTTOMLEFT", CL.side, CL.row1 }, Bar3 = { "BOTTOMRIGHT", -CL.side, CL.row2 }, Bar4 = { "BOTTOMLEFT", CL.side, CL.row2 } }
    for name, want in pairs(sides) do
      local point, _, rel, x, y = E.movers[name]:GetPoint(1)
      eq(point, want[1], name .. " beside the ring")
      eq(rel, "BOTTOM", name .. " at the bottom")
      eq(x, want[2], name .. " clear of the ring")
      eq(y, want[3], name .. " row")
      eq(_G["Wai" .. name]:GetWidth(), CL.width, name .. " six wide")
      eq(_G["Wai" .. name]:GetHeight(), CL.height, name .. " two rows")
      ok(_G["Wai" .. name]:IsShown(), name .. " shown")
    end
    eq(CL.row1 - CL.row2, CL.height + CL.layer, "bar 1's block just above bar 3's")
    ok(CL.row1 + CL.height <= CL.margin + CL.map, "the blocks stand within the minimap's height")
    -- By slot: Blizzard's button numbers, 1-6 over 7-12.
    E.set("bars.order", "slots")
    for _, prefix in ipairs({ "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton" }) do
      for i = 1, 12 do
        local _, rel, _, x, y = _G[prefix .. i]:GetPoint(1)
        eq(x, ((i - 1) % 6) * 36, prefix .. i .. " in order, left to right")
        eq(y, i <= 6 and 0 or -36, prefix .. i .. (i <= 6 and " on the top row" or " on the second row"))
        ok(rel and rel:GetName():match("^WaiBar"), prefix .. i .. " on its wai bar")
      end
    end
    -- By key (the default): the player's own bindings decide. These are the real ones that read as
    -- "scrambled" in game: keys bound by position under Blizzard's bottom-up Edit Mode grid, so key 1
    -- points at button 7 and SHIFT-1 at bar 2's button 9.
    E.set("bars.order", "keys")
    local saved = {}
    for k, v in pairs(W.bindings) do saved[k] = v end
    for k in pairs(W.bindings) do W.bindings[k] = nil end
    local real = { "7", "8", "9", "10", "11", "12", "1", "2", "3", "4", "5", "6" }
    local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "NUMPADPLUS", "NUMPADMINUS" }
    local shift = { "9", "10", "11", "12", "5", "6", "7", "8", "1", "2", "3", "4" }
    for i, key in ipairs(keys) do
      W.bindings[key] = "ACTIONBUTTON" .. real[i]
      W.bindings["SHIFT-" .. key] = "MULTIACTIONBAR1BUTTON" .. shift[i]
    end
    W.fire("UPDATE_BINDINGS")
    W.tick(0.01)
    for i, key in ipairs(keys) do
      local x, y = ((i - 1) % 6) * 36, i <= 6 and 0 or -36
      local b = _G["ActionButton" .. real[i]]
      eq(select(4, b:GetPoint(1)), x, "key " .. key .. " at column " .. ((i - 1) % 6 + 1))
      eq(select(5, b:GetPoint(1)), y, "key " .. key .. " on row " .. (i <= 6 and 1 or 2))
      local s2 = _G["MultiBarBottomLeftButton" .. shift[i]]
      eq(select(4, s2:GetPoint(1)), x, "SHIFT-" .. key .. " at column " .. ((i - 1) % 6 + 1))
      eq(select(5, s2:GetPoint(1)), y, "SHIFT-" .. key .. " on row " .. (i <= 6 and 1 or 2))
    end
    eq(M.state[ActionButton7].key:GetText(), "1", "and the label still says the key")
    eq(M.keyRank("SHIFT-0"), 10, "0 after 9")
    eq(M.keyRank("MINUS"), 11, "- eleventh")
    eq(M.keyRank("EQUALS"), 12, "= twelfth")
    ok(M.keyRank("Q") > 12, "letters after the number row")
    for k in pairs(W.bindings) do W.bindings[k] = nil end
    for k, v in pairs(saved) do W.bindings[k] = v end
    W.fire("UPDATE_BINDINGS")
    W.tick(0.01)
    E.set("bars.order", "slots")

    -- Bars 5 and 6: columns on the right edge, shown on mouseover.
    for _, name in ipairs({ "Bar5", "Bar6" }) do
      local point, _, rel = E.movers[name]:GetPoint(1)
      eq(point .. rel, "TOPRIGHTTOPRIGHT", name .. " on the right edge")
      eq(_G["Wai" .. name]:GetWidth(), 32, name .. " a column")
      eq(E.get("bars." .. name:lower() .. ".visibility"), "mouseover", name .. " hover only")
      eq(_G["Wai" .. name]:GetAlpha(), 0, name .. " invisible at rest")
    end
    eq(select(4, E.movers.Bar6:GetPoint(1)), -48, "bar 6 beside bar 5")
    eq(_G.MultiBarLeftButton12:GetPoint(1), "TOPLEFT", "bar 5's buttons placed")
    eq(select(5, _G.MultiBarLeftButton12:GetPoint(1)), -11 * 36, "bar 5 reads top to bottom")
    -- Bars 3 and 4 keep their own pages and bindings.
    eq(MultiBarRightButton1:GetAttribute("actionpage"), 3, "bar 4 keeps its page")
    eq(M.state[MultiBarBottomRightButton1].command, "MULTIACTIONBAR2BUTTON1", "bar 3 binds as MULTIACTIONBAR2")
    eq(M.state[MultiBarRightButton1].command, "MULTIACTIONBAR3BUTTON1", "bar 4 binds as MULTIACTIONBAR3")
    eq(WaiStanceBar:GetWidth(), 2 * 22 + 3, "stance bar two columns")
    eq(WaiPetBar:GetWidth(), 2 * 22 + 3, "pet bar two columns")
    eq(WaiPetBar:GetHeight(), 5 * 22 + 4 * 3, "five rows: it stands under the pet's portrait")
    eq(E.get("bars.pet.visibility"), "always", "the pet bar is always there")
    eq(StanceButton4:GetParent(), E.hidden, "unused stance slots parked")
    ok(E.set("bars.bar1.perRow", 12), "one row of twelve")
    eq(select(4, ActionButton7:GetPoint(1)), 6 * 36, "button 7 after button 6")
    E.set("bars.bar1.perRow", 6)
    ok(E.set("bars.bar1.buttons", 10), "fewer buttons")
    eq(ActionButton11:GetParent(), E.hidden, "extra buttons parked")
    E.set("bars.bar1.buttons", 12)
    eq(ActionButton11:GetParent(), MainActionBar, "buttons come back")
    -- One bar each side: bars 3 and 4 off.
    E.set("bars.bar3.enabled", false)
    ok(not WaiBar3:IsShown(), "bar 3 off")
    E.set("bars.bar3.enabled", true)

    -- Whatever re-anchors a button (Blizzard's grid layout in its Edit Mode row order, a re-parent),
    -- the next frame puts it back.
    ActionButton1:ClearAllPoints()
    ActionButton1:SetPoint("BOTTOMLEFT", MainActionBar, "BOTTOMLEFT", 3 * 36, 36)
    W.tick(0.01)
    eq(select(2, ActionButton1:GetPoint(1)), WaiBar1, "foreign anchor undone")
    eq(select(4, ActionButton1:GetPoint(1)), 0, "button 1 back first")
    MultiBarBottomLeftButton9:SetParent(MultiBarBottomLeft)
    W.tick(0.01)
    eq(MultiBarBottomLeftButton9:GetParent(), WaiBar2, "foreign parent undone")
    eq(MainActionBar:GetPoint(1), "ALL", "main bar pinned over Bar 1")
    -- Re-anchored onto something else wholesale (a button container), or by nothing we hooked:
    local container = CreateFrame("Frame", nil, MainActionBar)
    ActionButton2:ClearAllPoints()
    ActionButton2:SetAllPoints(container)
    W.tick(0.01)
    eq(select(2, ActionButton2:GetPoint(1)), WaiBar1, "SetAllPoints onto a container undone")
    ActionButton3.points = { { "BOTTOMLEFT", MainActionBar, "BOTTOMLEFT", 0, 0 } } -- moved behind our back
    M.verify()
    W.tick(0.01)
    eq(select(4, ActionButton3:GetPoint(1)), 2 * 36, "the once-a-second check puts it back")

    -- Blizzard re-laying out a parked bar is undone --------------------------------------------------------------
    MultiBarBottomLeft:UpdateGridLayout()
    W.tick(0.01)
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), WaiBar2, "grid layout hook restores our anchor")
    EditModeManagerFrame:ExitEditMode()
    W.tick(0.01)
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), WaiBar2, "Edit Mode exit restores our anchor")

    -- Options wait for combat ---------------------------------------------------------------------------------------
    W.combat(true)
    ok(E.set("bars.bar2.size", 36), "set in combat")
    eq(MultiBarBottomLeftButton1:GetWidth(), 32, "not applied in combat")
    MultiBarBottomLeft:UpdateGridLayout()
    W.tick(0.01)
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), MultiBarBottomLeft, "Blizzard's combat layout waits too")
    W.combat(false)
    eq(MultiBarBottomLeftButton1:GetWidth(), 36, "applied after combat")
    eq(select(2, MultiBarBottomLeftButton3:GetPoint(1)), WaiBar2, "layout restored after combat")
    E.set("bars.bar2.size", 32)

    -- Visibility -------------------------------------------------------------------------------------------------------
    E.set("bars.bar2.visibility", "hidden")
    ok(not WaiBar2:IsShown(), "hidden")
    E.set("bars.bar2.visibility", "combat")
    eq(WaiBar2.drivers.visibility, "[combat] show; hide", "combat driver")
    eq(WaiPetBar.drivers.visibility, "[pet] show; hide", "pet bar follows the pet")
    E.set("bars.pet.visibility", "combat")
    eq(WaiPetBar.drivers.visibility, "[combat,pet] show; hide", "pet in combat")
    E.set("bars.pet.visibility", "mouseover")
    W.tick(0.1, 3)
    eq(WaiPetBar:GetAlpha(), 0, "pet bar hidden until pointed at")
    WaiUnitPet.scripts.OnEnter(WaiUnitPet)
    eq(WaiPetBar:GetAlpha(), 1, "pointing at the pet shows its bar")
    WaiUnitPet.scripts.OnLeave(WaiUnitPet)
    W.tick(0.1, 3)
    eq(WaiPetBar:GetAlpha(), 0, "and it fades once the pointer leaves")
    E.set("bars.bar2.visibility", "mouseover")
    eq(WaiBar2.drivers.visibility, nil, "driver dropped")
    ok(WaiBar2:IsShown(), "shown for mouseover")
    W.tick(0.1, 3)
    eq(WaiBar2:GetAlpha(), 0, "invisible until pointed at, after a short fade")
    MultiBarBottomLeftButton4.scripts.OnEnter(MultiBarBottomLeftButton4)
    eq(WaiBar2:GetAlpha(), 1, "appears on mouseover")
    MultiBarBottomLeftButton4.scripts.OnLeave(MultiBarBottomLeftButton4)
    W.tick(0.1, 3)
    eq(WaiBar2:GetAlpha(), 0, "gone once the pointer leaves")
    W.fire("ACTIONBAR_SHOWGRID")
    eq(WaiBar2:GetAlpha(), 1, "shown while dragging a spell")
    W.fire("ACTIONBAR_HIDEGRID")
    E.set("bars.bar2.visibility", "always")
    E.set("bars.bar5.enabled", false)
    ok(not WaiBar5:IsShown(), "disabled bar hidden")
    E.set("bars.fade", true)
    W.tick(0.1, 3)
    eq(WaiBar1:GetAlpha(), 0.35, "faded out of combat")
    W.combat(true)
    eq(WaiBar1:GetAlpha(), 1, "full in combat")
    W.combat(false)
    E.set("bars.fade", false)
    W.tick(0.1, 3)
    eq(WaiBar1:GetAlpha(), 1, "fade off")
    W.forms = 0
    W.fire("UPDATE_SHAPESHIFT_FORMS")
    W.tick(0.01)
    ok(not WaiStanceBar:IsShown(), "no forms, no stance bar")
    W.forms = 3
    W.fire("UPDATE_SHAPESHIFT_FORMS")
    W.tick(0.01)
    ok(WaiStanceBar:IsShown(), "stance bar back")
    eq(WaiMicroBar:GetAlpha(), 0, "micro menu hidden until mouseover")
    eq(WaiBagBar:GetAlpha(), 0, "bag bar hidden until mouseover")

    -- wai's own micro menu and bag bar ----------------------------------------------------------------------------
    local micro = M.menus.micro
    eq(#micro.buttons, #M.MICRO, "a button per panel")
    local char = micro.buttons[1]
    ok(char.template:find("SecureActionButtonTemplate"), "character opens through a secure click")
    eq(char:GetAttribute("type"), "click", "clicks Blizzard's button")
    eq(char:GetAttribute("clickbutton"), CharacterMicroButton, "the character button")
    local map
    for _, b in ipairs(micro.buttons) do if b.item.key == "map" then map = b end end
    ok(map and map:GetScript("OnClick"), "the map button opens wai's map")
    eq(#M.menus.bags.slots, 4, "four bag slots")
    ok(M.menus.bags.backpack, "and the backpack")

    -- Pet bar: no Blizzard art, wai's own states -----------------------------------------------------------------
    M.smallStates()
    local p1, p4, p5 = M.state[PetActionButton1], M.state[PetActionButton4], M.state[PetActionButton5]
    ok(p1.active.edges[1]:IsShown(), "the active command has a gold line")
    ok(p4.autoGlow:IsShown() and p4.autoGlow.pulse:IsPlaying(), "autocast on: a breathing gold glow")
    ok(not p4.auto:IsShown(), "no dot while it glows")
    ok(p5.auto:IsShown() and p5.auto.color[4] < 1, "a dim dot when it could autocast")
    ok(not p5.autoGlow:IsShown(), "and no glow")
    ok(not p1.auto:IsShown(), "no dot on commands")
    local checked = PetActionButton1:GetCheckedTexture()
    ok(not checked or checked:GetAlpha() == 0, "no gold checked square")

    -- Empty slots are faint outlines --------------------------------------------------------------------------------
    M.empties()
    ok(M.state[ActionButton12].isEmpty, "slot 12 is empty")
    ok(M.state[ActionButton12].border.edges[1].color[4] < 0.6, "faint outline")
    ok(not M.state[ActionButton1].isEmpty, "slot 1 has an action")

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
    E.tools.bind()
    ok(M.binding, "/wai bind opens keybind mode")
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
    eq(E.movers.PetBar.default[3], -CL.outer - 12, "pet bar outside the left blocks")
    eq(E.movers.PetBar.default[4], CL.margin, "standing on the margin")
    eq(E.movers.StanceBar.default[3], CL.outer + 12, "stances mirrored right")
    eq(E.movers.MicroBar.default[1], "TOPRIGHT", "micro menu top right")
    ok(E.set("movers.Bar1", { "BOTTOM", "BOTTOM", 0, 100 }), "agent moves Bar1")
    eq(WaiBar1:GetPoint(1), "BOTTOM", "Bar1 follows its mover")
    E.set("movers.Bar1", false)

    -- The options page and what the agent reads ----------------------------------------------------------------------
    E.options("bars")
    ok(#W.texts("Show key bindings") == 1, "general options drawn")
    ok(#W.texts("Buttons per row") >= 2, "per-bar options drawn")
    _G.WaiSettings:Hide()
    ok(E.describe("bars"):find("bars.bar1.perRow"), "agent sees the layout options")
    E.resetProfile("bars")
    eq(WaiBar1:GetWidth(), CL.width, "reset restores the default layout")
  end,
}
