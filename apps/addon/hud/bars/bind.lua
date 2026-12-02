-- Keybind mode (/wui bind or /waibind): point at any action, stance or pet button and press a key
-- (with modifiers, a mouse button or the wheel) to bind it; Esc clears its keys. A plain frame
-- follows the pointer over the hovered button and takes the key, so nothing secure is touched.
-- Bindings save to the current set as you go. Out of combat only: the client locks bindings then.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bars
local guard = ns.core.guard

local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true }
-- Left and right click stay clicks; binding them would make the buttons unclickable.
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local panel, catcher

local function combo(key)
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

local function actionName(command)
    return _G["BINDING_NAME_" .. command] or command
end

local function say(text)
    if panel then panel.status:SetText(text) end
end

-- Binds `key` to a button's command; "ESCAPE" clears every key it has. Returns ok, message.
function M.bindKey(b, key)
    local s = M.state[b]
    if not (s and s.command) then return false, "That button can't take a key." end
    if InCombatLockdown() then return false, "Key bindings can't change in combat." end
    local name = actionName(s.command)
    local message
    if key == "ESCAPE" then
        for _, old in ipairs({ GetBindingKey(s.command) }) do SetBinding(old) end
        message = "Cleared " .. name
    else
        SetBinding(key, s.command)
        message = M.shortKey(key) .. " now uses " .. name
    end
    SaveBindings(GetCurrentBindingSet())
    M.keys()
    return true, message
end

local function press(key)
    local b = catcher.button
    if not b or MODIFIERS[key] then return end
    local _, message = M.bindKey(b, key == "ESCAPE" and key or combo(key))
    say(message)
    M.hovered(b)
end

local function build()
    panel = CreateFrame("Frame", "WaiBindPanel", UIParent)
    panel:SetSize(380, 96)
    panel:SetPoint("TOP", 0, -120)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:EnableMouse(true)
    T.panel(panel, 10)
    local title = E.text(panel, "display", 13, C.gold)
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Key bindings")
    local hint = E.text(panel, "regular", 11, C.muted)
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    hint:SetText("Point at a button and press a key. Esc clears it.")
    panel.status = E.text(panel, "regular", 11, C.text)
    panel.status:SetPoint("BOTTOMLEFT", 16, 14)
    panel.status:SetPoint("RIGHT", -96, 0)
    local done = T.button(panel, "gold", "Done", { height = 26, onClick = function() M.bind(false) end })
    done:SetPoint("BOTTOMRIGHT", -12, 10)
    panel:SetScript("OnHide", guard(function() if M.binding then M.bind(false) end end))
    -- Esc closes the panel when the pointer isn't on a button (there, Esc clears the key).
    tinsert(UISpecialFrames, "WaiBindPanel")
    panel:Hide()

    catcher = CreateFrame("Button", "WaiBindCatcher", UIParent)
    catcher:SetFrameStrata("TOOLTIP")
    catcher:EnableMouse(true)
    catcher:EnableMouseWheel(true)
    E.border(catcher, C.gold, T.alpha(C.goldSoft, 0.25), "OVERLAY")
    catcher:SetScript("OnKeyDown", guard(function(_, key) press(key) end))
    catcher:SetScript("OnMouseDown", guard(function(_, mouse) if MOUSE[mouse] then press(MOUSE[mouse]) end end))
    catcher:SetScript("OnMouseWheel", guard(function(_, delta) press(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end))
    catcher:SetScript("OnLeave", guard(function(self)
        self.button = nil
        self:EnableKeyboard(false)
        self:Hide()
        GameTooltip:Hide()
    end))
    catcher:Hide()
end

-- Called from every skinned button's OnEnter: in keybind mode, cover it and listen for a key.
function M.hovered(b)
    if not M.binding then return end
    local s = M.state[b]
    if not (s and s.command) then return end
    catcher.button = b
    catcher:ClearAllPoints()
    catcher:SetAllPoints(b)
    catcher:Show()
    catcher:EnableKeyboard(true)
    if catcher.SetPropagateKeyboardInput then catcher:SetPropagateKeyboardInput(false) end
    local keys = {}
    for _, key in ipairs({ GetBindingKey(s.command) }) do keys[#keys + 1] = M.shortKey(key) end
    T.tooltip(catcher, actionName(s.command), #keys > 0 and ("Keys: " .. table.concat(keys, ", ")) or "No key yet")
end

function M.bind(on)
    if on and not M.built then return E.print("Turn on the wai action bars to bind keys on them.") end
    if on and InCombatLockdown() then return E.print("Bind keys after combat.") end
    if not panel then build() end
    M.binding = on and true or false
    if not on then
        catcher.button = nil
        catcher:EnableKeyboard(false)
        catcher:Hide()
        if panel:IsShown() then panel:Hide() end
    else
        say("")
        panel:Show()
    end
    M.fadeAll()
end

E.on("PLAYER_REGEN_DISABLED", function()
    if not M.binding then return end
    M.bind(false)
    E.print("Keybind mode closed for combat.")
end)

SLASH_WAIBIND1 = "/waibind"
SlashCmdList.WAIBIND = guard(function() M.bind(not M.binding) end)

-- "/wui bind" too: wrap the options command, which would otherwise open the options window.
local wui = SlashCmdList.WAIUI
if wui then
    SlashCmdList.WAIUI = function(msg)
        local word = strtrim(msg or ""):lower()
        if word == "bind" or word == "kb" or word == "keybind" then return guard(function() M.bind(not M.binding) end)() end
        return wui(msg)
    end
end
