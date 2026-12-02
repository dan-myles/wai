-- Edit mode: Blizzard's Edit Mode ways in (Esc menu button, /editmode, its key binding, anything
-- else) open wai's instead without calling Blizzard's enter/exit; the inspector shows the selected
-- piece's own options; undo, snap and grid; nothing takes the keyboard.

local function find(parent, test)
  for _, c in ipairs(parent.children) do
    if test(c) then return c end
  end
end

local function chip(toolbar, text)
  return find(toolbar, function(c) return c.label and c.label.text == text end)
end

return {
  stubs = function(W)
    _G.HUD_EDIT_MODE_MENU = "Edit Mode"
    _G.HideUIPanel = _G.HideUIPanel or function(f) f:Hide() end
    _G.ShowUIPanel = _G.ShowUIPanel or function(f) f:Show() end
    -- Blizzard's /editmode, which must never run while the wai UI is on.
    _G.SLASH_EDITMODE1 = "/editmode"
    SlashCmdList.EDITMODE = function() W.blizzardSlash = true end
    W.bindings = W.bindings or {}
    W.bindings["CTRL-E"] = "TOGGLEEDITMODE"
    W.overrides = W.overrides or {}
    _G.SetOverrideBinding = function(_, _, key, command) W.overrides[key] = command end
    _G.SetOverrideBindingClick = _G.SetOverrideBindingClick or function(_, _, key, button) W.overrides[key] = button end
  end,
  run = function(t)
    local E, W = t.E, t.W

    -- Blizzard's manager (the bars suite makes the frame): entering is recorded, never called by wai.
    local manager = _G.EditModeManagerFrame
    if not manager then
      manager = CreateFrame("Frame", "EditModeManagerFrame", UIParent)
    end
    W.entered = 0
    if not manager.EnterEditMode then
      function manager:EnterEditMode() W.entered = W.entered + 1 end
      manager:Hide()
      -- Hooked at login when the frame existed; ADDON_LOADED hooks a manager that loads late.
      W.fire("ADDON_LOADED", "Blizzard_EditMode")
    end

    -- 1. The Esc menu's Edit Mode button opens wai's edit mode.
    -- Swapped in for an existing entry, so the shared menu's pool doesn't grow (the skins suite counts it).
    local swapped = W.menuItems[2]
    W.menuItems[2] = { "Edit Mode" }
    GameMenuFrame:Show()
    local blizzard
    for b in GameMenuFrame.buttonPool:EnumerateActive() do if b:GetText() == "Edit Mode" then blizzard = b end end
    t.ok(blizzard, "menu has Blizzard's Edit Mode button")
    local cover = _G.WaiEditModeMenuCover
    t.ok(cover and cover:IsShown(), "wai's cover is over the button")
    t.eq(cover:GetPoint(1), "ALL", "cover fills the button")
    t.eq(select(2, cover:GetPoint(1)), blizzard, "cover sits on Edit Mode")
    t.ok(cover:GetFrameLevel() > blizzard:GetFrameLevel(), "cover is above it")
    t.eq(blizzard.scripts.OnClick, nil, "Blizzard's button is untouched")
    cover.scripts.OnClick(cover, "LeftButton")
    t.ok(not GameMenuFrame:IsShown(), "menu closes")
    t.ok(E.unlocked(), "wai's edit mode opens")
    t.eq(W.entered, 0, "Blizzard's Edit Mode never entered")
    t.ok(#W.texts("^Edit mode$") == 1, "wai's toolbar")
    E.unlock(false)
    t.ok(not E.unlocked(), "closed")
    -- The menu reuses pooled buttons: the cover follows whichever is Edit Mode now.
    W.menuItems[2] = swapped
    GameMenuFrame:Hide()
    GameMenuFrame:Show()
    t.ok(not cover:IsShown(), "no Edit Mode button, no cover")
    GameMenuFrame:Hide()

    -- 2. /editmode
    SlashCmdList.EDITMODE("")
    t.ok(E.unlocked(), "/editmode opens wai's")
    t.ok(not W.blizzardSlash, "Blizzard's /editmode didn't run")
    SlashCmdList.EDITMODE("")
    t.ok(not E.unlocked(), "/editmode again closes it")

    -- 3. The key bound to Edit Mode clicks wai's button.
    W.fire("UPDATE_BINDINGS")
    t.eq(W.overrides["CTRL-E"], "WaiEditModeButton", "Edit Mode key overridden")
    _G.WaiEditModeButton.scripts.OnClick(_G.WaiEditModeButton)
    t.ok(E.unlocked(), "key opens wai's")
    E.unlock(false)

    -- 4. Anything else that opens Blizzard's is closed and wai's opens.
    manager:Show()
    manager:EnterEditMode()
    W.tick(0.01, 2)
    t.ok(not manager:IsShown(), "Blizzard's Edit Mode closed")
    t.ok(E.unlocked(), "wai's opened instead")
    E.unlock(false)

    -- Combat: no edit mode.
    W.combat(true)
    SlashCmdList.EDITMODE("")
    t.ok(not E.unlocked(), "not in combat")
    W.combat(false)

    -- The inspector: a part with two movers, each showing its own options.
    local probe = E.module("inspect", {
      label = "Inspect probe",
      defaults = { alpha = { size = 10, on = true }, beta = { size = 5 }, shared = 1 },
      options = {
        { title = "Alpha", rows = {
          { key = "alpha.size", type = "range", min = 4, max = 40, step = 1, label = "Alpha size" },
          { key = "alpha.on", type = "toggle", label = "Alpha on" },
        } },
        { title = "Beta", rows = { { key = "beta.size", type = "range", min = 1, max = 9, step = 1, label = "Beta size" } } },
        { title = "Shared", rows = { { key = "shared", type = "range", min = 1, max = 3, step = 1, label = "Shared thing" } } },
      },
    })
    probe.running = true
    E.resetProfile("inspect")
    local fa = CreateFrame("Frame", nil, UIParent)
    fa:SetSize(100, 30)
    local alpha = E.mover(fa, "InspectAlpha", "Alpha piece", { "CENTER", "CENTER", -200, 0 }, { module = "inspect", keys = { "alpha" } })
    local fb = CreateFrame("Frame", nil, UIParent)
    fb:SetSize(100, 30)
    local beta = E.mover(fb, "Beta", "Beta piece", { "CENTER", "CENTER", 200, 0 }, { module = "inspect" })
    t.eq(alpha.module, "inspect", "mover knows its part")

    E.unlock(true)
    alpha.scripts.OnClick(alpha, "LeftButton")
    local inspector = E.inspector()
    t.ok(inspector and inspector:IsShown(), "inspector opens on click")
    t.ok(#W.texts("^Alpha size$") == 1, "its own option shown")
    t.ok(#W.texts("^Beta size$") == 0, "another piece's option hidden")
    t.ok(#W.texts("^Alpha piece$") >= 1, "titled with the piece")
    t.ok(alpha:IsKeyboardEnabled() and alpha:GetPropagateKeyboardInput(), "selected mover passes keys on")

    beta.scripts.OnClick(beta, "LeftButton")
    t.ok(#W.texts("^Beta size$") == 1, "beta's options by name")
    t.ok(#W.texts("^Alpha size$") == 0, "alpha's gone")
    t.ok(not alpha:IsKeyboardEnabled(), "deselected mover lets go of the keyboard")

    -- Changing an option through the inspector, then undoing it.
    local row = inspector.pages.Beta.rows[1]
    row.slider.scripts.OnValueChanged(row.slider, 7)
    t.eq(E.get("inspect.beta.size"), 7, "inspector sets the option")
    t.ok(E.canUndo(), "undo available")
    E.undo()
    t.eq(E.get("inspect.beta.size"), 5, "undo puts it back")

    -- Dragging, then undo.
    beta.scripts.OnDragStart(beta)
    beta.left = 900
    beta.scripts.OnDragStop(beta)
    t.ok(E.db.movers.Beta, "drag saved a position")
    E.undo()
    t.eq(E.db.movers.Beta, nil, "undo puts it back to its default")

    -- Arrow keys nudge (one undo step for a burst); other keys go on to the game.
    beta.scripts.OnKeyDown(beta, "UP")
    beta.scripts.OnKeyDown(beta, "UP")
    t.ok(E.db.movers.Beta, "nudged")
    beta.scripts.OnKeyDown(beta, "W")
    t.ok(beta:GetPropagateKeyboardInput(), "W reaches the game")
    E.undo()
    t.eq(E.db.movers.Beta, nil, "one undo for the nudges")

    -- Reset its settings, undoable.
    E.set("inspect.beta.size", 8)
    inspector.resetPart.scripts.OnClick(inspector.resetPart, "LeftButton")
    t.eq(E.get("inspect.beta.size"), 5, "part reset")
    E.undo()
    t.eq(E.get("inspect.beta.size"), 8, "reset undone")

    -- Snap and grid are the player's own switches.
    local toolbar = _G.WaiLayoutToolbar
    local snap = chip(toolbar, "Snap")
    t.ok(snap, "snap chip")
    snap.scripts.OnClick(snap)
    t.eq(WaiDB.hud.global.editSnap, false, "snap off")
    snap.scripts.OnClick(snap)
    t.eq(WaiDB.hud.global.editSnap, true, "snap on")
    local grid = chip(toolbar, "Grid")
    grid.scripts.OnClick(grid)
    t.eq(WaiDB.hud.global.editGrid, false, "grid off")
    grid.scripts.OnClick(grid)

    -- A piece with no options of its own still gets the inspector, with a note.
    local fc = CreateFrame("Frame", nil, UIParent)
    fc:SetSize(40, 40)
    local bare = E.mover(fc, "Bare", "Bare piece", { "TOP", "TOP", 0, -40 }, { module = "nothing" })
    bare.scripts.OnClick(bare, "LeftButton")
    t.ok(#W.texts("ask wai") == 1, "no-options note")

    -- Esc (UISpecialFrames hides the toolbar) closes edit mode and the inspector.
    local listed = false
    for _, name in ipairs(UISpecialFrames) do if name == "WaiLayoutToolbar" then listed = true end end
    t.ok(listed, "Esc closes edit mode")
    toolbar:Hide()
    t.ok(not E.unlocked(), "edit mode closed")
    t.ok(not inspector:IsShown(), "inspector closed")
    t.ok(not E.canUndo(), "history cleared")
    t.ok(not bare:IsKeyboardEnabled(), "keyboard released")
  end,
}
