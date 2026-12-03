-- The pet and stance bars' own look. They're Blizzard's buttons (so they bind, page and cast
-- securely), but none of Blizzard's art shows: no autocast corner brackets, no gold checked squares.
-- The active pet command or stance gets a gold hairline; an ability on autocast a breathing gold
-- glow, one that could autocast but doesn't a dim dot. States come from GetPetActionInfo and
-- GetShapeshiftFormInfo, so they don't depend on Blizzard's art staying put.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bars
local guard = ns.core.guard

-- Blizzard's pet and stance art (retail and classic names).
local ART = { "AutoCastable", "AutoCastShine", "AutoCastOverlay", "AutoCastFrame", "CheckedTexture", "SpellHighlightTexture", "Shine" }

local function hideArt(b)
    for _, key in ipairs(ART) do
        local r = M.part(b, key)
        if r and r.SetAlpha then r:SetAlpha(0) end
        if r and r.Hide and key:find("Shine") then r:Hide() end
    end
    local checked = b.GetCheckedTexture and b:GetCheckedTexture()
    if checked and checked.SetAlpha then checked:SetAlpha(0) end
end

local function dot(parent, size, color, layer)
    local t = T.dot(parent, size, color, layer or "OVERLAY")
    return t
end

-- Adds the pet and stance pieces to a skinned button (called from M.skin).
function M.skinSmall(b, s)
    if s.kind ~= "pet" and s.kind ~= "stance" then return end
    hideArt(b)
    s.active = E.border(s.overlay, C.gold, nil, "OVERLAY")
    s.active:SetShown(false)
    if s.kind == "pet" then
        -- Autocast: a gold dot with a dark rim in the bottom-left corner.
        s.autoRim = dot(s.overlay, 7, T.alpha(C.shadow, 0.9))
        s.autoRim:SetPoint("BOTTOMLEFT", 2, 2)
        s.auto = dot(s.overlay, 5, C.gold)
        s.auto:SetPoint("CENTER", s.autoRim, "CENTER")
        s.autoRim:Hide()
        s.auto:Hide()
        -- Autocast on: a gold edge with a soft halo that breathes, in place of Blizzard's sparkles.
        local g = CreateFrame("Frame", nil, s.overlay)
        g:SetPoint("TOPLEFT", -1, 1)
        g:SetPoint("BOTTOMRIGHT", 1, -1)
        E.border(g, C.gold, nil, "OVERLAY")
        T.shape(g, "BACKGROUND", -1, -4, 5):SetColor(T.alpha(C.gold, 0.28))
        local pulse = g:CreateAnimationGroup()
        local a = pulse:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.4)
        a:SetDuration(0.9)
        pulse:SetLooping("BOUNCE")
        g.pulse = pulse
        g:Hide()
        s.autoGlow = g
    end
    for _, method in ipairs({ "Update", "UpdateButtonArt", "SetChecked" }) do
        if type(b[method]) == "function" then hooksecurefunc(b, method, guard(function() hideArt(b); M.smallState(b) end)) end
    end
end

-- What a pet slot holds: active (the current command or stance), autocast allowed and on.
local function petInfo(i)
    if not GetPetActionInfo then return nil end
    local ok, name, _, _, active, allowed, enabled = pcall(GetPetActionInfo, i)
    if not ok then return nil end
    return name, active, allowed, enabled
end

local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

function M.smallState(b)
    local s = M.state[b]
    if not (s and s.active) then return end
    local active
    if s.kind == "pet" then
        local name, on, allowed, enabled = petInfo(s.index)
        active = plain(on) and true or false
        local auto = name and plain(allowed) and true or false
        local on = auto and plain(enabled) and true or false
        -- On: the breathing gold glow. Could be on but isn't: a dim dot, so you know it can.
        s.autoGlow:SetShown(on)
        if on then s.autoGlow.pulse:Play() else s.autoGlow.pulse:Stop() end
        s.autoRim:SetShown(auto and not on)
        s.auto:SetShown(auto and not on)
        if auto and not on then
            local c = T.alpha(C.muted, 0.6)
            s.auto:SetVertexColor(c[1], c[2], c[3], c[4])
        end
    else
        local ok, _, isActive = false, nil, nil
        if GetShapeshiftFormInfo then ok, _, isActive = pcall(GetShapeshiftFormInfo, s.index) end
        active = ok and plain(isActive) and true or false
    end
    s.active:SetShown(active)
    s.border:SetBorder(active and C.goldDim or C.lineStrong)
end

function M.smallStates()
    for b, s in pairs(M.state) do
        if s.active then M.smallState(b) end
    end
end

for _, ev in ipairs({ "PET_BAR_UPDATE", "PET_BAR_UPDATE_COOLDOWN", "UNIT_PET", "PET_UI_UPDATE", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_ENTERING_WORLD" }) do
    E.on(ev, function() if M.built then M.smallStates() end end)
end
