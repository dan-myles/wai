-- The plate's cast bar, under the health bar: spell icon to the left of both bars, name at the left,
-- time at the right. Forever's cast times and interruptibility can be secret, so the fill runs on
-- the client's duration objects (SetTimerDuration) and the shield on *FromBoolean; readable times
-- fall back to a small OnUpdate that runs only while that plate casts.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.plates
local P = M.Plate
local secret, plain, ask, try = M.secret, M.plain, M.ask, M.try
local GAP = M.GAP

local RED = T.hex("D8433F")
local HOLD = 0.9 -- how long "Interrupted" stays up

function M.CreateCast(f)
    local cb = E.bar(f)
    cb:SetFrameLevel(f:GetFrameLevel() + 2)
    cb.bg:SetVertexColor(C.bg[1], C.bg[2], C.bg[3], 0.92)
    cb:Hide()
    cb.token = 0
    local fill = cb:GetStatusBarTexture()

    -- Grey over the fill while the cast can't be interrupted (alpha driven by a maybe-secret bool).
    cb.lock = cb:CreateTexture(nil, "ARTWORK", nil, 2)
    cb.lock:SetTexture(T.SOLID)
    cb.lock:SetAllPoints(fill)
    cb.lock:SetAlpha(0)
    cb.spark = cb:CreateTexture(nil, "OVERLAY", nil, 1)
    cb.spark:SetTexture(T.SOLID)
    cb.spark:SetVertexColor(1, 1, 1, 0.55)
    cb.spark:SetWidth(1)
    cb.spark:SetPoint("TOP", fill, "TOPRIGHT")
    cb.spark:SetPoint("BOTTOM", fill, "BOTTOMRIGHT")
    cb.flash = cb:CreateTexture(nil, "OVERLAY", nil, 3)
    cb.flash:SetTexture(T.SOLID)
    cb.flash:SetAllPoints()
    cb.flash:SetVertexColor(C.red[1], C.red[2], C.red[3], 1)
    cb.flash:SetAlpha(0)
    cb.fade = cb.flash:CreateAnimationGroup()
    local a = cb.fade:CreateAnimation("Alpha")
    if a then
        a:SetFromAlpha(0.8)
        a:SetToAlpha(0)
        a:SetDuration(0.45)
    end

    cb.icon = CreateFrame("Frame", nil, cb)
    E.border(cb.icon, M.BORDER, C.inset)
    cb.icon.tex = cb.icon:CreateTexture(nil, "ARTWORK")
    cb.icon.tex:SetPoint("TOPLEFT", T.px(), -T.px())
    cb.icon.tex:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    cb.icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local top = CreateFrame("Frame", nil, cb)
    top:SetAllPoints()
    top:SetFrameLevel(cb:GetFrameLevel() + 3)
    cb.shield = top:CreateTexture(nil, "OVERLAY")
    cb.shield:SetTexture(M.MEDIA .. "shield.tga")
    cb.shield:SetVertexColor(C.text[1], C.text[2], C.text[3], 1)
    cb.shield:SetPoint("CENTER", cb, "LEFT", 0, 0)
    cb.shield:SetAlpha(0)
    cb.spell = E.text(top, "display", 8, C.text)
    cb.time = E.text(top, "display", 8, C.text)
    cb.time:SetJustifyH("RIGHT")
    -- Who the spell is aimed at, under the bar's right end.
    cb.target = E.text(top, "display", 8, C.text)
    cb.target:SetJustifyH("RIGHT")
    cb.target:Hide()
    f.cast = cb
end

function P:LayoutCast()
    local db = M.db
    local cb, h = self.cast, db.cast.height
    cb:ClearAllPoints()
    cb:SetPoint("TOPLEFT", self.health, "BOTTOMLEFT", 0, -GAP)
    cb:SetPoint("TOPRIGHT", self.health, "BOTTOMRIGHT", 0, -GAP)
    cb:SetHeight(h)
    local size = db.health.height + GAP + h
    cb.icon:SetSize(size, size)
    cb.icon:ClearAllPoints()
    cb.icon:SetPoint("TOPRIGHT", self.health, "TOPLEFT", -GAP, 0)
    cb.shield:SetSize(h + 6, h + 6)
    local shielded = db.colors.shielded
    cb.lock:SetVertexColor(shielded[1], shielded[2], shielded[3], 1)
    M.font(cb.spell, db.cast.textSize)
    M.font(cb.time, db.cast.textSize)
    cb.time:ClearAllPoints()
    cb.time:SetPoint("RIGHT", cb, "RIGHT", -3, 0)
    cb.spell:ClearAllPoints()
    cb.spell:SetPoint("LEFT", cb, "LEFT", h / 2 + 4, 0)
    cb.spell:SetPoint("RIGHT", cb.time, "LEFT", -4, 0)
    M.font(cb.target, db.cast.textSize)
    cb.target:ClearAllPoints()
    cb.target:SetPoint("TOPRIGHT", cb, "BOTTOMRIGHT", 0, -1)
end

-- Shows whatever the unit is casting now (a plate that appears mid-cast), or hides the bar.
function P:Cast()
    if M.has((try(UnitCastingInfo, self.unit))) or M.has((try(UnitChannelInfo, self.unit))) then
        return self:CastStart()
    end
    self:CastHide()
end

function P:CastStart()
    local u, cb = self.unit, self.cast
    if not u or not M.db.cast.enabled or self.nameOnly then return self:CastHide() end
    local channel = false
    local name, _, icon, startMS, endMS, _, _, notInterruptible, spellID = try(UnitCastingInfo, u)
    if not M.has(name) then
        channel = true
        name, _, icon, startMS, endMS, _, notInterruptible, spellID = try(UnitChannelInfo, u)
    end
    if not M.has(name) then return self:CastHide() end
    cb.token = cb.token + 1
    cb.state = "casting"
    cb.channel = channel
    cb.stoppedAt = nil
    cb.flash:SetAlpha(0)
    cb.spark:Show()
    cb.icon.tex:SetTexture(icon)
    M.text(cb.spell, name)
    self:CastFill(startMS, endMS)
    self:CastColor(spellID, name)
    self:CastShield(nil, notInterruptible)
    cb:Show()
    self:CastTarget()
    self:Edges()
end

-- The caster's target while it casts: "YOU" in red when it's you, else the name in class colour.
-- UNIT_TARGET keeps it current (a caster switching to you mid-cast). Names may be secret: SetText.
function P:CastTarget()
    local cb, fs = self.cast, self.cast.target
    if cb.state ~= "casting" or not M.db.cast.target then return fs:Hide() end
    if self.targetOf ~= self.unit then
        self.targetOf = self.unit
        self.targetToken = self.unit .. "target"
    end
    local who = self.targetToken
    local name = try(UnitName, who)
    if not M.has(name) then return fs:Hide() end
    if ask(UnitIsUnit, who, "player") == true then
        fs:SetText(_G.YOU and _G.YOU:upper() or "YOU")
        fs:SetTextColor(RED[1], RED[2], RED[3], 1)
    else
        M.text(fs, name)
        local c = ask(UnitIsPlayer, who) and M.classColor(who) or C.muted
        fs:SetTextColor(c[1], c[2], c[3], 1)
    end
    fs:Show()
end

-- Prefers the client's duration objects (they work with secret times); readable times tick here.
function P:CastFill(startMS, endMS)
    local cb, u = self.cast, self.unit
    cb:SetScript("OnUpdate", nil)
    local source
    if cb.channel then source = UnitChannelDuration else source = UnitCastingDuration end
    local d = try(source, u)
    local dirs = Enum and Enum.StatusBarTimerDirection
    local modes = Enum and Enum.StatusBarInterpolation
    if M.has(d) and dirs and modes and pcall(cb.SetTimerDuration, cb, d, modes.Immediate,
            cb.channel and dirs.RemainingTime or dirs.ElapsedTime) then
        cb.timed = true
        return self:CastTime(d)
    end
    cb.timed = false
    if cb.binding then pcall(cb.binding.SetEnabled, cb.binding, false) end
    local s, e = plain(startMS), plain(endMS)
    if type(s) == "number" and type(e) == "number" and e > s then
        cb.start, cb.finish = s / 1000, e / 1000
        cb:SetMinMaxValues(0, cb.finish - cb.start)
        cb:SetScript("OnUpdate", M.castTick)
        M.castTick(cb)
        return
    end
    cb:SetMinMaxValues(0, 1)
    cb:SetValue(1)
    cb.time:SetText("")
end

M.castTick = ns.core.guard(function(cb)
    local left = cb.finish - GetTime()
    if left <= 0 then
        left = 0
        cb:SetScript("OnUpdate", nil)
    end
    cb:SetValue(cb.channel and left or (cb.finish - cb.start - left))
    cb.time:SetFormattedText("%.1f", left)
end)

-- One "1.2"-style formatter shared by every plate.
function M.formatter()
    if M.timeFormat ~= nil then return M.timeFormat or nil end
    local api = C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    local f = api and try(api)
    if f and not pcall(f.SetBreakpoints, f, { {
        threshold = 0, step = 0.1, format = "%.1f",
        rounding = Enum and Enum.NumericRuleFormatRounding and Enum.NumericRuleFormatRounding.Nearest,
    } }) then
        f = nil
    end
    M.timeFormat = f or false
    return f
end

-- Time text bound to the duration object, so the client counts it down without our OnUpdate.
function P:CastTime(d)
    local cb = self.cast
    local api = C_DurationUtil and C_DurationUtil.CreateDurationTextBinding
    if cb.binding == nil then
        cb.binding = api and try(api) or false
        if cb.binding and not pcall(cb.binding.SetFontString, cb.binding, cb.time) then cb.binding = false end
    end
    local b = cb.binding
    local ok = b and pcall(function()
        local f = M.formatter()
        if f then b:SetFormatter(f) end
        b:SetDuration(d)
        b:SetUpdateInterval(0.1)
        b:SetEnabled(true)
    end)
    if not ok then cb.time:SetText("") end
end

-- Interruptible casts in goldSoft, important ones (style filter or Blizzard's flag) hotter.
function P:CastColor(spellID, name)
    local cb, db = self.cast, M.db
    local base, hot = db.colors.cast, db.filters.castColor
    local important = M.castMatch(spellID, name)
    if not important and db.filters.important and M.has(spellID) then
        local api = C_Spell and C_Spell.IsSpellImportant
        if api then important = try(api, spellID) end
    end
    if secret(important) then
        local fill = cb:GetStatusBarTexture()
        if pcall(fill.SetVertexColorFromBoolean, fill, important, M.colorObject(hot), M.colorObject(base)) then return end
        important = false
    end
    local c = important and hot or base
    cb:SetStatusBarColor(c[1], c[2], c[3], 1)
end

-- Grey fill and a shield while the cast can't be interrupted. From the cast info, or from the
-- INTERRUPTIBLE / NOT_INTERRUPTIBLE events, which say it outright.
function P:CastShield(event, notInterruptible)
    local cb = self.cast
    if cb.state ~= "casting" then return end
    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then notInterruptible = false end
    if event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then notInterruptible = true end
    if secret(notInterruptible) then
        if pcall(cb.lock.SetAlphaFromBoolean, cb.lock, notInterruptible, 1, 0)
            and pcall(cb.shield.SetAlphaFromBoolean, cb.shield, notInterruptible, 1, 0) then
            return
        end
        notInterruptible = false
    end
    local a = notInterruptible and 1 or 0
    cb.lock:SetAlpha(a)
    cb.shield:SetAlpha(a)
end

function P:CastStop()
    local cb = self.cast
    if cb.state ~= "casting" then return end
    -- FAILED also fires for a second cast the unit couldn't start; keep showing the live one.
    if M.has((try(UnitCastingInfo, self.unit))) or M.has((try(UnitChannelInfo, self.unit))) then
        return self:CastStart()
    end
    self:CastHide()
    cb.stoppedAt = GetTime()
end

-- A red flash and "Interrupted" for a moment. STOP can arrive just before INTERRUPTED, so a cast
-- that ended a moment ago still counts.
function P:CastInterrupted()
    local cb = self.cast
    local recent = cb.stoppedAt and GetTime() - cb.stoppedAt < 0.3
    if cb.state ~= "casting" and not recent then return end
    if not M.db.cast.enabled or self.nameOnly then return end
    cb.token = cb.token + 1
    cb.state = "interrupted"
    cb:SetScript("OnUpdate", nil)
    if cb.binding then pcall(cb.binding.SetEnabled, cb.binding, false) end
    -- Otherwise the duration object keeps driving the now-red bar.
    if cb.ClearTimerDuration then pcall(cb.ClearTimerDuration, cb) end
    cb:SetMinMaxValues(0, 1)
    cb:SetValue(1)
    cb:SetStatusBarColor(RED[1], RED[2], RED[3], 1)
    cb.lock:SetAlpha(0)
    cb.shield:SetAlpha(0)
    cb.spark:Hide()
    cb.spell:SetText(_G.INTERRUPTED or "Interrupted")
    cb.time:SetText("")
    cb.target:Hide()
    cb.flash:SetAlpha(0)
    cb.fade:Stop()
    cb.fade:Play()
    cb:Show()
    self:Edges()
    local token = cb.token
    C_Timer.After(HOLD, ns.core.guard(function()
        if cb.token == token then self:CastHide() end
    end))
end

function P:CastHide()
    local cb = self.cast
    cb.state = nil
    cb.token = cb.token + 1
    cb:SetScript("OnUpdate", nil)
    if cb.binding then pcall(cb.binding.SetEnabled, cb.binding, false) end
    cb.target:Hide()
    if cb:IsShown() then
        cb:Hide()
        self:Edges()
    end
end
