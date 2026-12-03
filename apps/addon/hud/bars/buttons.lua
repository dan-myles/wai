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

-- Modifiers as capitals, then the key: "S1", "C=", "A-". Keys get short, readable names ("CWU" is
-- Ctrl + wheel up, "MWU" Cmd + wheel up). ASCII only: the client draws arrow glyphs as empty boxes
-- here. Kept to about four characters so a label fits a button's corner.
local MODS = { ALT = "A", CTRL = "C", SHIFT = "S", META = "M" }
local KEYS = {
    MOUSEWHEELUP = "WU", MOUSEWHEELDOWN = "WD", MIDDLEMOUSE = "M3", SPACE = "Spc", BACKSPACE = "Bks",
    ESCAPE = "Esc", INSERT = "Ins", DELETE = "Del", HOME = "Home", END = "End", PAGEUP = "PgUp",
    PAGEDOWN = "PgDn", CAPSLOCK = "Caps", TAB = "Tab", ENTER = "Ent", MINUS = "-", EQUALS = "=",
    PLUS = "+", UP = "Up", DOWN = "Dn", LEFT = "Lt", RIGHT = "Rt", BACKQUOTE = "`", NUMLOCK = "NmLk",
    PRINTSCREEN = "PrSc", NUMPADPLUS = "N+", NUMPADMINUS = "N-", NUMPADMULTIPLY = "N*",
    NUMPADDIVIDE = "N/", NUMPADDECIMAL = "N.",
}

-- "SHIFT-1" -> "S1", "CTRL-MOUSEWHEELUP" -> "CWU", "ALT-BUTTON4" -> "AM4", "NUMPAD3" -> "N3".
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

-- The key bound to a skinned button, or nil.
function M.keyOf(b)
    local s = state[b]
    return s and keyFor(b, s) or nil
end

function M.keys()
    if not M.db then return end
    for b, s in pairs(state) do
        if s.key then
            s.key:SetText(M.db.hotkeys and M.shortKey(keyFor(b, s)) or "")
            M.fitKey(b, s)
        end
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

-- Restyles a button once and keeps it styled through Blizzard's art refreshes: a cropped icon in a
-- hairline square with an inner shadow and a faint top sheen, a gold hairline on hover.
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
    E.shadow(b, 0.55)
    s.border = E.border(b, C.lineStrong, C.inset)
    s.depth = E.depth(b, px, 4, 0.5)
    E.buttonStates(b)
    E.hover(b)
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
    -- Key labels in Geist Medium: crisp at 9px where Friz smears.
    s.key = E.text(s.overlay, "medium", 9, C.text, { layer = "OVERLAY" })
    s.key:SetShadowOffset(1, -1)
    s.key:SetShadowColor(0, 0, 0, 1)
    s.key:SetPoint("TOPRIGHT", -3, -3)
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
    if s.action and type(b.Update) == "function" then hooksecurefunc(b, "Update", guard(function(self) M.empty(self) end)) end
    if M.skinSmall then M.skinSmall(b, s) end
    b:HookScript("OnEnter", guard(function() if M.hovered then M.hovered(b) end end))
    return s
end

-- Empty slots ------------------------------------------------------------------------------------------------

-- An empty slot is a faint outline, not a dark square; while you drag a spell it lights up gold so
-- you can see where it can go.
function M.empty(b)
    local s = state[b]
    if not (s and s.action and M.db) then return end
    local has = b.action and HasAction and HasAction(b.action)
    if secret(has) then has = true end
    s.isEmpty = not has
    local on = not s.isEmpty
    if on then
        s.border:SetBorder(C.lineStrong)
        s.border:SetFill(C.inset)
    elseif M.dragging then
        s.border:SetBorder(T.alpha(C.goldDim, 0.8))
        s.border:SetFill(T.alpha(C.goldSoft, 0.06))
    else
        s.border:SetBorder(T.alpha(C.lineStrong, 0.45))
        s.border:SetFill(T.alpha(C.inset, 0.3))
    end
    for _, t in ipairs(s.depth) do t:SetShown(on) end
    s.key:SetAlpha(on and 0.9 or 0.4)
end

function M.empties()
    for b in pairs(state) do M.empty(b) end
end

-- A label too wide for the button's corner drops a size or two rather than spill into the next
-- button.
function M.fitKey(b, s)
    local size = s.keySize or 9
    local room = (b:GetWidth() or 32) - 6
    for sz = size, math.max(6, size - 3), -1 do
        s.key:SetFontObject(T.font("medium", sz))
        local w = s.key:GetStringWidth()
        if issecretvalue and issecretvalue(w) then return end
        if (tonumber(w) or 0) <= room then return end
    end
end

-- Size-dependent pieces and option-driven ones; runs in Update (out of combat).
function M.restyle(b, size)
    local s = state[b]
    if not s then return end
    local db = M.db
    s.keySize = math.max(8, math.floor(size * 0.28 + 0.5))
    s.key:SetFontObject(T.font("medium", s.keySize))
    M.fitKey(b, s)
    if s.count and s.count.SetFont then
        s.count:SetFont(E.media.font, math.max(9, math.floor(size * 0.36)), "OUTLINE")
        s.count:SetShadowOffset(0, 0)
        s.count:SetTextColor(C.text[1], C.text[2], C.text[3])
        s.count:ClearAllPoints()
        s.count:SetPoint("BOTTOMRIGHT", -2, 3)
        s.count:SetJustifyH("RIGHT")
    end
    if s.name and s.name.SetFont then
        s.name:SetFont(E.media.font, math.max(7, math.floor(size * 0.26)), "OUTLINE")
        s.name:SetShadowOffset(0, 0)
        s.name:ClearAllPoints()
        s.name:SetPoint("BOTTOMLEFT", 2, 3)
        s.name:SetPoint("BOTTOMRIGHT", -2, 3)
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
        M.empty(b)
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
