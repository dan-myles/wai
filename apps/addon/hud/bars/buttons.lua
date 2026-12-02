-- The flat button look: Blizzard's art stripped, a cropped icon in a 1px hairline square, gold
-- hover/pushed/checked states, our own key label (Blizzard's is hidden: it re-writes its text on
-- every update), tints for range and power, and a gold pulse for procs. Everything here hooks after
-- Blizzard's own code (hooksecurefunc), so the buttons stay untainted and keep working in combat.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bars
local guard = ns.core.guard

-- Per-button state lives here, not on Blizzard's frames, so we never write fields they own.
local state = setmetatable({}, { __mode = "k" })
M.state = state

local STRIP = { "Border", "SlotArt", "SlotBackground", "FloatingBG", "NewActionTexture", "SpellHighlightTexture", "BottomDivider", "RightDivider" }
local WHITE = { 1, 1, 1 }
-- Blizzard ORs reasons into the "showgrid" attribute; ours is the addon one.
local GRID_REASON = ACTION_BUTTON_SHOW_GRID_REASON_ADDON or 1024

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- A button's piece by key, or by its global name (older templates only name them). Only regions
-- and frames count: a method of the same name isn't a piece.
function M.part(b, key, suffix)
    local r = b[key]
    if type(r) == "table" then return r end
    local name = b.GetName and b:GetName()
    r = name and _G[name .. (suffix or key)]
    return type(r) == "table" and r or nil
end
local part = M.part

local function hideArt(b)
    for _, key in ipairs(STRIP) do
        local r = part(b, key)
        if r and r.SetAlpha then r:SetAlpha(0) end
    end
    local normal = part(b, "NormalTexture") or (b.GetNormalTexture and b:GetNormalTexture())
    if normal and normal.SetAlpha then normal:SetAlpha(0) end
    local hotkey = part(b, "HotKey")
    if hotkey then hotkey:SetAlpha(0) end
end

-- Key labels -------------------------------------------------------------------------------------------

local MODS = { ALT = "A", CTRL = "C", SHIFT = "S", META = "Cm" }
local KEYS = {
    MOUSEWHEELUP = "WU", MOUSEWHEELDOWN = "WD", MIDDLEMOUSE = "M3", SPACE = "Sp", BACKSPACE = "Bs",
    ESCAPE = "Esc", INSERT = "Ins", DELETE = "Del", HOME = "Hm", END = "End", PAGEUP = "PU",
    PAGEDOWN = "PD", CAPSLOCK = "Cap", TAB = "Tab", ENTER = "Ent", MINUS = "-", EQUALS = "=",
    PLUS = "+", UP = "Up", DOWN = "Dn", LEFT = "Lt", RIGHT = "Rt", BACKQUOTE = "`",
    NUMPADPLUS = "N+", NUMPADMINUS = "N-", NUMPADMULTIPLY = "N*", NUMPADDIVIDE = "N/", NUMPADDECIMAL = "N.",
}

-- "SHIFT-1" -> "S1", "ALT-CTRL-BUTTON4" -> "ACM4", "NUMPAD3" -> "N3": the concept's tiny labels.
function M.shortKey(key)
    if type(key) ~= "string" or key == "" then return "" end
    local mods, rest = "", key
    while true do
        local mod, tail = rest:match("^(%u+)%-(.+)$")
        if not (mod and MODS[mod]) then break end
        mods, rest = mods .. MODS[mod], tail
    end
    local base = KEYS[rest] or rest:match("^BUTTON(%d+)$") and "M" .. rest:match("%d+")
        or rest:match("^NUMPAD(%d)$") and "N" .. rest:match("%d") or rest
    return mods .. base
end

-- The first key bound, but a main-keyboard key over a numpad one: the client can list a numpad
-- twin first, and "N+" then hides the "-" you actually press.
local function pick(...)
    local first
    for i = 1, select("#", ...) do
        local k = select(i, ...)
        if type(k) == "string" and k ~= "" then
            if not k:find("NUMPAD") then return k end
            first = first or k
        end
    end
    return first
end

local function keyFor(b, s)
    if not (GetBindingKey and s.command) then return nil end
    local key = pick(GetBindingKey(s.command))
    if not key and b.GetName and b:GetName() then key = pick(GetBindingKey("CLICK " .. b:GetName() .. ":LeftButton")) end
    return key
end

function M.keys()
    if not M.db then return end
    for b, s in pairs(state) do
        if s.key then s.key:SetText(M.db.hotkeys and M.shortKey(keyFor(b, s)) or "") end
    end
end

-- Range and power tints ----------------------------------------------------------------------------------

-- Out of range wins over no power, which wins over unusable. Range can arrive secret: then the
-- client picks between the two colours itself (SetVertexColorFromBoolean).
function M.tint(b)
    local s = state[b]
    if not (s and s.icon and M.db and b.action) then return end
    local usable, nomana
    if IsUsableAction then usable, nomana = IsUsableAction(b.action) end
    local db = M.db
    local c
    if s.out then
        c = db.rangeColor
    elseif secret(usable) or secret(nomana) then
        c = nil -- Blizzard already coloured it; we can't tell how
    elseif nomana then
        c = db.manaColor
    elseif usable == false then
        c = db.unusableColor
    else
        c = WHITE
    end
    if c then s.icon:SetVertexColor(c[1], c[2], c[3]) end
    if s.secretRange ~= nil and s.icon.SetVertexColorFromBoolean and CreateColor then
        local base, red = c or WHITE, db.rangeColor
        pcall(s.icon.SetVertexColorFromBoolean, s.icon, s.secretRange, CreateColor(base[1], base[2], base[3], 1), CreateColor(red[1], red[2], red[3], 1))
    end
end

local function range(b, checks, inRange)
    local s = state[b]
    if not s then return end
    if secret(inRange) then
        s.out, s.secretRange = nil, inRange
    else
        s.secretRange = nil
        s.out = inRange == false and (secret(checks) or checks) and true or false
    end
    M.tint(b)
end

-- Proc glow --------------------------------------------------------------------------------------------------

local function glowFrame(s)
    local g = CreateFrame("Frame", nil, s.overlay)
    g:SetPoint("TOPLEFT", -1, 1)
    g:SetPoint("BOTTOMRIGHT", 1, -1)
    E.border(g, C.gold, nil, "OVERLAY")
    T.shape(g, "BACKGROUND", -1, -3, 4):SetColor(T.alpha(C.gold, 0.22))
    local pulse = g:CreateAnimationGroup()
    local a = pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(0.55)
    pulse:SetLooping("BOUNCE")
    g.pulse = pulse
    g:Hide()
    s.glow = g
end

function M.glow(b, on)
    local s = state[b]
    if not (s and M.db) then return end
    -- Blizzard's alert frame is made on first use, so hide it here rather than up front.
    local alert = part(b, "SpellActivationAlert") or part(b, "overlay")
    if alert and alert.SetAlpha then alert:SetAlpha(M.db.procGlow and 0 or 1) end
    if not M.db.procGlow then return end
    if on then
        s.glow:Show()
        s.glow.pulse:Play()
    else
        s.glow.pulse:Stop()
        s.glow:Hide()
    end
end

-- Empty slots ----------------------------------------------------------------------------------------------

-- Like Blizzard's own grid code, which only runs securely: set our reason bit, then show the button
-- if it has an action or any reason to show. Out of combat only.
local function grid(b, on)
    if InCombatLockdown() or not (b.GetAttribute and bit) then return end
    local old = tonumber(b:GetAttribute("showgrid")) or 0
    local v = on and bit.bor(old, GRID_REASON) or bit.band(old, bit.bnot(GRID_REASON))
    if v == old then return end
    b:SetAttribute("showgrid", v)
    if b:GetAttribute("statehidden") then return end
    local has = b.action and HasAction and HasAction(b.action)
    if secret(has) then has = true end
    b:SetShown(v > 0 or has and true or false)
end

-- Skin -----------------------------------------------------------------------------------------------------

-- Restyles a button once and keeps it styled through Blizzard's art refreshes.
function M.skin(b, bar, index)
    if state[b] then return state[b] end
    local s = { bar = bar, index = index, kind = bar.def.id, action = bar.def.action }
    s.command = bar.def.command and bar.def.command .. index
    state[b] = s
    local px = T.px()

    hideArt(b)
    s.icon = part(b, "icon", "Icon") or part(b, "Icon")
    if s.icon then
        local mask = part(b, "IconMask")
        if mask and s.icon.RemoveMaskTexture then pcall(s.icon.RemoveMaskTexture, s.icon, mask) end
        s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        s.icon:ClearAllPoints()
        s.icon:SetPoint("TOPLEFT", px, -px)
        s.icon:SetPoint("BOTTOMRIGHT", -px, px)
    end
    s.border = E.border(b, C.line, C.inset)
    E.buttonStates(b)
    -- Blizzard's auto-attack flash, kept (it says you're swinging) but as a flat red wash.
    local flash = part(b, "Flash")
    if flash and flash.SetTexture then
        flash:SetTexture(T.SOLID)
        flash:SetVertexColor(C.red[1], C.red[2], C.red[3], 0.3)
        flash:ClearAllPoints()
        flash:SetPoint("TOPLEFT", px, -px)
        flash:SetPoint("BOTTOMRIGHT", -px, px)
    end

    -- Text and glow sit on a frame above the cooldown swipe, so the swipe never dims them.
    s.overlay = CreateFrame("Frame", nil, b)
    s.overlay:SetAllPoints()
    s.overlay:SetFrameLevel((b:GetFrameLevel() or 1) + 4)
    s.key = E.text(s.overlay, "display", 9, C.muted, { outline = true, layer = "OVERLAY" })
    s.key:SetPoint("TOPRIGHT", -2, -2)
    s.key:SetJustifyH("RIGHT")
    glowFrame(s)

    s.cooldown = part(b, "cooldown", "Cooldown")
    if s.cooldown then
        s.cooldown:ClearAllPoints()
        s.cooldown:SetPoint("TOPLEFT", px, -px)
        s.cooldown:SetPoint("BOTTOMRIGHT", -px, px)
        if s.cooldown.SetDrawEdge then s.cooldown:SetDrawEdge(false) end
        if s.cooldown.SetSwipeColor then s.cooldown:SetSwipeColor(0, 0, 0, 0.65) end
    end
    s.count = part(b, "Count")
    s.name = part(b, "Name")

    -- Blizzard re-applies its art and hotkey text on many updates; strip again right after.
    local function restrip() hideArt(b) end
    for _, method in ipairs({ "UpdateButtonArt", "UpdateHotkeys", "UpdateFlyout" }) do
        if type(b[method]) == "function" then hooksecurefunc(b, method, guard(restrip)) end
    end
    if s.action and type(b.UpdateUsable) == "function" then hooksecurefunc(b, "UpdateUsable", guard(M.tint)) end
    b:HookScript("OnEnter", guard(function() if M.hovered then M.hovered(b) end end))
    return s
end

-- Size-dependent pieces and option-driven ones; runs in Update (out of combat).
function M.restyle(b, size)
    local s = state[b]
    if not s then return end
    local db = M.db
    s.key:SetFont(E.media.font, math.max(8, math.floor(size * 0.3)), "OUTLINE")
    if s.count and s.count.SetFont then
        s.count:SetFont(E.media.font, math.max(9, math.floor(size * 0.36)), "OUTLINE")
        s.count:SetShadowOffset(0, 0)
        s.count:SetTextColor(C.text[1], C.text[2], C.text[3])
        s.count:ClearAllPoints()
        s.count:SetPoint("BOTTOMRIGHT", -1, 2)
        s.count:SetJustifyH("RIGHT")
    end
    if s.name and s.name.SetFont then
        s.name:SetFont(E.media.font, math.max(7, math.floor(size * 0.26)), "OUTLINE")
        s.name:SetShadowOffset(0, 0)
        s.name:ClearAllPoints()
        s.name:SetPoint("BOTTOMLEFT", 1, 2)
        s.name:SetPoint("BOTTOMRIGHT", -1, 2)
        s.name:SetAlpha(db.macros and 1 or 0)
    end
    if s.cooldown then
        if db.cooldownText then
            E.cooldownText(s.cooldown, math.max(9, math.floor(size * 0.42)))
        elseif s.cooldown.SetHideCountdownNumbers then
            s.cooldown:SetHideCountdownNumbers(true)
        end
    end
    if not db.procGlow and s.glow:IsShown() then
        s.glow.pulse:Stop()
        s.glow:Hide()
    end
    if s.action then
        grid(b, db.showGrid)
        M.tint(b)
    end
end

-- Global hooks, once: range, usable (older clients call the global), and both proc alert APIs.
function M.hook()
    if type(ActionButton_UpdateRangeIndicator) == "function" then
        hooksecurefunc("ActionButton_UpdateRangeIndicator", guard(range))
    end
    if type(ActionButton_UpdateUsable) == "function" then
        hooksecurefunc("ActionButton_UpdateUsable", guard(M.tint))
    end
    if type(ActionButton_ShowOverlayGlow) == "function" then
        hooksecurefunc("ActionButton_ShowOverlayGlow", guard(function(b) M.glow(b, true) end))
    end
    if type(ActionButton_HideOverlayGlow) == "function" then
        hooksecurefunc("ActionButton_HideOverlayGlow", guard(function(b) M.glow(b, false) end))
    end
    local alerts = ActionButtonSpellAlertManager
    if type(alerts) == "table" then
        if type(alerts.ShowAlert) == "function" then hooksecurefunc(alerts, "ShowAlert", guard(function(_, b) M.glow(b, true) end)) end
        if type(alerts.HideAlert) == "function" then hooksecurefunc(alerts, "HideAlert", guard(function(_, b) M.glow(b, false) end)) end
    end
end
