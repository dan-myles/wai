-- The pieces every unit frame is made of: the secure button itself, then health, power, name,
-- portrait, heal prediction, cast bar, auras and the small indicators. Layouts (frames.lua,
-- group.lua) create the widgets they want and set them on the button (b.health, b.healthValue,
-- b.nameText...); the updaters here fill whichever exist, so one code path serves every frame.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.units
local plain, secret, try, guard = M.plain, M.secret, M.try, M.guard

-- The button ---------------------------------------------------------------------------------------

local function dispatch(self, event, unit, ...)
    local list = self.handlers[event]
    if not list then return end
    local want = self.eventUnit[event]
    if want and unit ~= want then return end
    for i = 1, #list do list[i](self, event, unit, ...) end
end

-- Registers a handler. UNIT_ events are for this button's unit unless `unit` names another (the
-- pet frame listens to UNIT_PET for the player). Registration is pcall'd: an event this client
-- doesn't have must not take the frame down.
local function on(self, event, fn, unit)
    if not self.handlers[event] then
        self.handlers[event] = {}
        if event:match("^UNIT_") then
            self.eventUnit[event] = unit or self.unit
            pcall(self.RegisterUnitEvent, self, event, unit or self.unit)
        else
            pcall(self.RegisterEvent, self, event)
        end
    end
    table.insert(self.handlers[event], fn)
end
M.on = on

-- Every piece updates on its own: one that throws (a secret the client hands back where it didn't
-- before) must not leave the rest showing the previous unit.
local function refresh(self)
    if not self.always and not plain(UnitExists(self.unit)) then return end
    for i = 1, #self.updates do
        local ok, err = pcall(self.updates[i], self)
        if not ok then ns.core.report("ui units " .. tostring(self.key) .. " #" .. i .. ": " .. tostring(err)) end
    end
end

local function enter(self)
    if not GameTooltip then return end
    if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) else GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT") end
    GameTooltip:SetUnit(self.unit)
    GameTooltip:Show()
end
local function leave() if GameTooltip then GameTooltip:Hide() end end

-- A clickable unit frame: left-click targets, right-click opens the unit menu. Attributes only, no
-- secure snippets (the client can't compile them).
function M.button(key, unit, name, parent, highlight)
    local b = CreateFrame("Button", name, parent or UIParent, "SecureUnitButtonTemplate")
    b.key, b.unit = key, unit
    b:SetAttribute("unit", unit)
    b:SetAttribute("*type1", "target")
    b:SetAttribute("*type2", "togglemenu")
    b:RegisterForClicks("AnyUp")
    b.updates, b.handlers, b.eventUnit = {}, {}, {}
    b.on, b.Refresh = on, refresh
    b.conf = function(self) return M.db[self.key] end
    b:SetScript("OnEvent", guard(dispatch))
    b:HookScript("OnShow", guard(refresh))
    b:HookScript("OnEnter", guard(enter))
    b:HookScript("OnLeave", leave)
    if highlight ~= false then
        -- HIGHLIGHT textures show on mouseover by themselves.
        b.highlight = b:CreateTexture(nil, "HIGHLIGHT")
        b.highlight:SetTexture(T.SOLID)
        b.highlight:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.07)
        b.highlight:SetAllPoints()
    end
    M.objects[#M.objects + 1] = b
    return b
end

function M.update(b, fn, events, unit)
    b.updates[#b.updates + 1] = fn
    for _, ev in ipairs(events or {}) do b:on(ev, fn, unit) end
end

-- Shows or hides a secure frame by unit existence (RegisterUnitWatch), or not at all.
function M.watch(b, on)
    if on then
        if RegisterUnitWatch then RegisterUnitWatch(b) end
        return
    end
    if UnregisterUnitWatch then UnregisterUnitWatch(b) end
    b:Hide()
end

-- A frame over `above` (a bar) for text that must draw on top of it.
function M.overlay(parent, above)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel((above or parent):GetFrameLevel() + 3)
    return f
end

function M.font(fs, size, face)
    fs:SetFontObject(T.font(face or "display", size))
end

-- Health ---------------------------------------------------------------------------------------------

local function prediction(b)
    local p, u = b.prediction, b.unit
    local heal, absorb
    if CreateUnitHealPredictionCalculator and UnitGetDetailedHealPrediction then
        if b.calc == nil then b.calc = try(CreateUnitHealPredictionCalculator) or false end
        if b.calc and pcall(UnitGetDetailedHealPrediction, u, "player", b.calc) then
            if b.calc.GetIncomingHeals then heal = try(b.calc.GetIncomingHeals, b.calc) end
            if b.calc.GetTotalDamageAbsorbs then absorb = try(b.calc.GetTotalDamageAbsorbs, b.calc) end
        end
    end
    if type(heal) == "nil" and UnitGetIncomingHeals then heal = try(UnitGetIncomingHeals, u) end
    if type(absorb) == "nil" and UnitGetTotalAbsorbs then absorb = try(UnitGetTotalAbsorbs, u) end
    if type(heal) == "nil" then heal = 0 end
    if type(absorb) == "nil" then absorb = 0 end
    local max = UnitHealthMax(u)
    M.setBar(p.heal, heal, max, false)
    M.setBar(p.absorb, absorb, max, false)
end

-- Incoming heals and absorbs as bars that start where health ends; the health bar clips them.
function M.addPrediction(b)
    local h = b.health
    local function overlay(anchor, color)
        local bar = CreateFrame("StatusBar", nil, h)
        bar:SetStatusBarTexture(E.media.bar)
        bar:SetStatusBarColor(color[1], color[2], color[3], color[4])
        bar:SetPoint("TOPLEFT", anchor, "TOPRIGHT")
        bar:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT")
        bar:SetFrameLevel(h:GetFrameLevel())
        return bar
    end
    local heal = overlay(h:GetStatusBarTexture(), { 0.31, 0.85, 0.48, 0.45 })
    local absorb = overlay(heal:GetStatusBarTexture(), { 1, 1, 1, 0.3 })
    if h.SetClipsChildren then h:SetClipsChildren(true) end
    b.prediction = { heal = heal, absorb = absorb }
end

function M.sizePrediction(b, w, h)
    if not b.prediction then return end
    b.prediction.heal:SetSize(w, h)
    b.prediction.absorb:SetSize(w, h)
end

function M.health(b)
    local u, conf = b.unit, b:conf()
    if b.health then
        M.setBar(b.health, UnitHealth(u), UnitHealthMax(u), M.db.smooth)
        M.paint(b.health, b.healthColor and b:healthColor() or M.healthColor(u))
    end
    if b.healthValue then b.healthValue:SetText(M.text(u, b.healthMode or conf.healthText)) end
    if b.healthPercent then
        local p = not M.status(u) and M.percent(u)
        if type(p) ~= "string" and not secret(p) then p = "" end
        b.healthPercent:SetText(p)
    end
    if b.prediction then prediction(b) end
    if b.onHealth then b:onHealth() end
end

M.HEALTH = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_FACTION", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" }

-- Power ------------------------------------------------------------------------------------------------

-- "mana", "rage"... for the "72% mana" line.
function M.powerLabel(unit)
    local _, token = UnitPowerType(unit)
    token = plain(token)
    local name = token and _G[token]
    if type(name) ~= "string" then return "" end
    return name:lower()
end

function M.power(b)
    local u = b.unit
    local color = M.powerColor(u)
    if b.power then
        local max = UnitPowerMax(u)
        M.setBar(b.power, UnitPower(u), max, M.db.smooth)
        M.paint(b.power, color)
        local m = plain(max)
        -- A unit with no power (most creatures with no mana) shows no empty strip; a vital bar hides
        -- with its rim.
        if b.powerHides then (b.power.rim or b.power):SetShown(not (m and m <= 0) and M.db[b.key].powerHeight ~= 0) end
    end
    if b.powerValue then
        b.powerValue:SetText(M.text(u, b.powerMode and b:powerMode() or "current-max", true))
        -- On a power-coloured bar the numbers are plain text; floating, they take the power colour,
        -- unless the block labels them in it instead ("72% mana").
        local c = (b.powerPercentColored or (b.power and b.power:IsShown())) and C.text or color
        b.powerValue:SetTextColor(c[1], c[2], c[3])
    end
    -- "MANA", "RAGE"... inside a labelled power bar.
    if b.powerTag then b.powerTag:SetText(M.powerLabel(u):upper()) end
    if b.powerPercent then
        local ok, s = pcall(function()
            local p = M.percent(u, true)
            if type(p) == "nil" then return "" end
            if b.powerPercentBare then return p end
            return p .. " " .. M.powerLabel(u)
        end)
        if not ok then s = "" end
        b.powerPercent:SetText(s)
        if b.powerPercentColored and not b.powerPercentBare then b.powerPercent:SetTextColor(color[1], color[2], color[3]) end
    end
end

M.POWER = { "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }

-- Name, level, classification -----------------------------------------------------------------------------

local SILVER = { 0.78, 0.8, 0.85, 1 }
local CLASSIFICATION = {
    elite = { "ELITE", C.goldSoft }, rareelite = { "RARE ELITE", SILVER }, rare = { "RARE", SILVER }, worldboss = { "BOSS", C.red },
}

-- A FontString's width, never secret: the client can hand back a secret width (a label anchored near
-- a secret name, in instances), and maths on it throws. Then a fair estimate from the text.
function M.textWidth(fs, text)
    local ok, w = pcall(fs.GetStringWidth, fs)
    if ok and type(w) == "number" and not secret(w) then return math.ceil(w) end
    local size = select(2, fs:GetFont()) or 10
    if secret(size) or type(size) ~= "number" then size = 10 end
    return math.ceil(#tostring(text or "") * size * 0.6)
end

-- A small rounded label: the gold ELITE tag, the red Combat badge.
function M.chip(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f.box = T.box(f, 7, T.alpha(C.goldSoft, 0.12), C.goldSoft, "ARTWORK")
    f.text = E.text(f, "display", size or 8, C.goldSoft)
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetJustifyH("CENTER")
    f:SetSize(30, (size or 8) + 7)
    function f:Set(text, color, fill)
        self.text:SetText(text)
        self.text:SetTextColor(color[1], color[2], color[3])
        self.box:SetBorder(T.alpha(color, 0.9))
        self.box:SetFill(fill or T.alpha(color, 0.12))
        self:SetWidth(M.textWidth(self.text, text) + 12)
    end
    f:Hide()
    return f
end

function M.title(b)
    local u = b.unit
    if b.nameText then
        b.nameText:SetText((UnitName(u)))
        if b.nameClass then
            local c = M.unitClassColor(u) or (b.nameReaction and not M.isPlayer(u) and M.reactionColor(u)) or C.gold
            b.nameText:SetTextColor(c[1], c[2], c[3])
        end
    end
    if b.levelText then
        local level = plain(UnitLevel(u))
        b.levelText:SetText((level and level > 0) and tostring(level) or "??")
        if b.levelDifficulty then b.levelText:SetTextColor(M.levelColor(level)) end
    end
    if b.classChip then
        local kind = CLASSIFICATION[plain(UnitClassification(u)) or "normal"]
        if kind then b.classChip:Set(kind[1], kind[2]) end
        b.classChip:SetShown(kind ~= nil)
    end
end

M.NAME = { "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED" }

-- Portraits ---------------------------------------------------------------------------------------------

local CLASSES = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local ROLES = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"

-- Fills a T.portrait's art: "portrait" (the unit's face), "class" (players' class icon) or "role".
function M.portrait(b, mode)
    local p = b.portrait
    if not p then return end
    local u, art = b.unit, p.art
    local class = M.isPlayer(u) and plain((select(2, UnitClass(u))))
    if mode == "role" then
        local role = plain(UnitGroupRolesAssigned and UnitGroupRolesAssigned(u))
        if role and role ~= "NONE" and GetTexCoordsForRoleSmallCircle then
            art:SetTexture(ROLES)
            art:SetTexCoord(GetTexCoordsForRoleSmallCircle(role))
            return
        end
        mode = "class"
    end
    if mode == "class" and class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
        local c = CLASS_ICON_TCOORDS[class]
        art:SetTexture(CLASSES)
        art:SetTexCoord(c[1], c[2], c[3], c[4])
        return
    end
    art:SetTexCoord(0, 1, 0, 1)
    if SetPortraitTexture then SetPortraitTexture(art, u) end
end

-- Cast bars --------------------------------------------------------------------------------------------------

local tenths
local function tenthsFormatter()
    if tenths ~= nil then return tenths or nil end
    tenths = false
    if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
        local ok, f = pcall(function()
            local f = C_StringUtil.CreateNumericRuleFormatter()
            local round = Enum and Enum.NumericRuleFormatRounding and Enum.NumericRuleFormatRounding.Nearest or 0
            f:SetBreakpoints({ { threshold = 0, step = 0.1, rounding = round, format = "%.1f" } })
            return f
        end)
        if ok then tenths = f end
    end
    return tenths or nil
end

-- Drives a FontString from a duration object (secret-safe, no OnUpdate). False if the client can't.
local function bind(owner, fs, d, formatter)
    if not (C_DurationUtil and C_DurationUtil.CreateDurationTextBinding) then return false end
    return pcall(function()
        owner.binding = owner.binding or C_DurationUtil.CreateDurationTextBinding()
        local b = owner.binding
        b:SetFontString(fs)
        b:SetDuration(d)
        if b.SetUpdateInterval then b:SetUpdateInterval(0.1) end
        if formatter and b.SetFormatter then b:SetFormatter(formatter) end
        if b.SetZeroDurationText then b:SetZeroDurationText("") end
        b:SetEnabled(true)
    end)
end
local function unbind(owner)
    if owner.binding then pcall(owner.binding.SetEnabled, owner.binding, false) end
end

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE",
}

local Cast = {}

-- Whether a cast or channel is going on; type() because the name may be secret.
local function casting(unit)
    local name = UnitCastingInfo(unit)
    return type(name) ~= "nil"
end
local function channeling(unit)
    if not UnitChannelInfo then return false end
    local name = UnitChannelInfo(unit)
    return type(name) ~= "nil"
end

-- Shows whatever the unit is casting now, or hides. Times come from a duration object when the
-- client has them (they may be secret); otherwise from UnitCastingInfo when readable.
function Cast:Start()
    local conf = self.conf()
    if not conf.enabled then return self:Hide() end
    local u = self.unit
    local name, text, icon, startMS, endMS, _, notInterruptible, channel
    name, text, icon, startMS, endMS, _, _, notInterruptible = UnitCastingInfo(u)
    channel = false
    if type(name) == "nil" and UnitChannelInfo then
        name, text, icon, startMS, endMS, _, notInterruptible = UnitChannelInfo(u)
        channel = true
    end
    if type(name) == "nil" then return self:Stop() end
    self.token = (self.token or 0) + 1
    self.channel, self.casting = channel, true
    if type(text) == "nil" then text = name end
    self.name:SetText(text)
    self.name:SetTextColor(C.text[1], C.text[2], C.text[3])
    self.icon:SetTexture(icon)
    self.start, self.finish = nil, nil
    self.time:SetText("")
    unbind(self)
    local bar = self.bar
    local durFn = channel and UnitChannelDuration or UnitCastingDuration
    local d = durFn and bar.SetTimerDuration and try(durFn, u)
    local timed = false
    if d then
        local I, D = Enum.StatusBarInterpolation, Enum.StatusBarTimerDirection
        timed = pcall(bar.SetTimerDuration, bar, d, I and I.Immediate, D and (channel and D.RemainingTime or D.ElapsedTime))
        if timed then bind(self, self.time, d, tenthsFormatter()) end
    end
    local s, f = plain(startMS), plain(endMS)
    if not timed then
        if s and f and f > s then
            self.start, self.finish = s / 1000, f / 1000
            bar:SetMinMaxValues(0, self.finish - self.start)
        else
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(1)
        end
    end
    self:SetScript("OnUpdate", self.start and self.Tick or nil)
    self:Interruptible(notInterruptible)
    self:Latency(s, f)
    self:Show()
    if self.start then self:Tick(0) end
end

function Cast:Tick()
    if not self.start then return end
    local now = GetTime()
    local total = self.finish - self.start
    local left = math.max(0, self.finish - now)
    self.bar:SetValue(self.channel and left or math.min(total, now - self.start))
    self.time:SetText(("%.1f"):format(left))
end

function Cast:Interruptible(flag)
    local db = M.db.colors
    local tex = self.bar:GetStatusBarTexture()
    if secret(flag) then
        if self.shield.SetAlphaFromBoolean then pcall(self.shield.SetAlphaFromBoolean, self.shield, flag, 1, 0) end
        if tex and tex.SetVertexColorFromBoolean and CreateColor then
            local a, b = db.uninterruptible, db.cast
            pcall(tex.SetVertexColorFromBoolean, tex, flag, CreateColor(a[1], a[2], a[3], 1), CreateColor(b[1], b[2], b[3], 1))
        else
            M.paint(self.bar, db.cast)
        end
        return
    end
    self.shield:SetAlpha(flag and 1 or 0)
    M.paint(self.bar, flag and db.uninterruptible or db.cast)
end

-- Shades the part of the bar lag eats: the player can't act on it. Only with readable times.
function Cast:Latency(s, f)
    local conf = self.conf()
    if not (conf.latency and s and f and f > s and GetNetStats) then return self.lag:Hide() end
    local _, _, home, world = GetNetStats()
    local lag = ((world or 0) > 0 and world or home or 0) / 1000
    local ratio = math.min(1, lag / ((f - s) / 1000))
    if ratio <= 0 then return self.lag:Hide() end
    self.lag:ClearAllPoints()
    self.lag:SetPoint("TOP")
    self.lag:SetPoint("BOTTOM")
    self.lag:SetPoint(self.channel and "LEFT" or "RIGHT")
    self.lag:SetWidth(math.max(1, self.bar:GetWidth() * ratio))
    self.lag:Show()
end

function Cast:Stop()
    self.casting = nil
    self.start = nil
    self.stoppedAt = GetTime()
    self:SetScript("OnUpdate", nil)
    unbind(self)
    -- STOP can follow INTERRUPTED; let the red flash finish.
    if self.failedAt and GetTime() - self.failedAt < 0.6 then return end
    self:Hide()
end

-- Interrupted or failed: a beat of red with the reason, then gone.
function Cast:Fail(reason)
    -- STOP can arrive just before INTERRUPTED, so a cast that ended a moment ago still counts.
    local recent = self.stoppedAt and GetTime() - self.stoppedAt < 0.3
    if not self.casting and not recent then return end
    -- A failed cast can be a second attempt while the first cast or channel goes on.
    if casting(self.unit) or channeling(self.unit) then return end
    self.failedAt = GetTime()
    self:Show()
    self.casting = nil
    self.start = nil
    self:SetScript("OnUpdate", nil)
    unbind(self)
    if self.bar.ClearTimerDuration then pcall(self.bar.ClearTimerDuration, self.bar) end
    self.bar:SetMinMaxValues(0, 1)
    self.bar:SetValue(1)
    M.paint(self.bar, M.db.colors.interrupted)
    self.shield:SetAlpha(0)
    self.lag:Hide()
    self.name:SetText(reason)
    self.name:SetTextColor(C.red[1], C.red[2], C.red[3])
    self.time:SetText("")
    local token = self.token
    C_Timer.After(0.6, function()
        if self.token == token and not self.casting then self:Hide() end
    end)
end

function Cast:Refresh()
    if plain(UnitExists(self.unit)) then self:Start() else self:Stop() end
end

local function castEvent(self, event, unit)
    if event:match("^UNIT_") and unit ~= self.unit then return end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_DELAYED"
        or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        return self:Start()
    end
    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then return self:Interruptible(false) end
    if event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then return self:Interruptible(true) end
    if event == "UNIT_SPELLCAST_INTERRUPTED" then return self:Fail("Interrupted") end
    if event == "UNIT_SPELLCAST_FAILED" then return self:Fail("Failed") end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        -- A new cast may already have started (STOP for the old one arrives after START).
        if casting(self.unit) or channeling(self.unit) then return self:Start() end
        return self:Stop()
    end
    -- Target, focus or roster changed: whoever the token means now.
    self:Refresh()
end

-- Re-applies size and style. style: "above" (name and time over a thin bar), "inside" (in a
-- thicker bar), "bare" (just the bar, for party rows).
function Cast:Layout()
    local conf = self.conf()
    local style = conf.style or "above"
    local w, h = conf.width, conf.height
    local textH = style == "above" and 15 or 0
    self:SetSize(w, h + textH)
    self.bar:ClearAllPoints()
    self.bar:SetPoint("BOTTOMLEFT")
    self.bar:SetPoint("BOTTOMRIGHT")
    self.bar:SetHeight(h)
    self.name:ClearAllPoints()
    self.time:ClearAllPoints()
    self.iconFrame:ClearAllPoints()
    self.name:SetShown(style ~= "bare")
    self.time:SetShown(style ~= "bare")
    local iconOn = conf.icon and style ~= "bare"
    self.iconFrame:SetShown(iconOn and true or false)
    if style == "above" then
        local size = 12
        self.iconFrame:SetSize(size, size)
        self.iconFrame:SetPoint("TOPLEFT", 0, 0)
        self.name:SetPoint("TOPLEFT", iconOn and size + 4 or 0, -1)
        self.time:SetPoint("TOPRIGHT", 0, -1)
    else
        self.iconFrame:SetSize(h, h)
        self.iconFrame:SetPoint("RIGHT", self.bar, "LEFT", -4, 0)
        self.name:SetPoint("LEFT", self.bar, "LEFT", 5, 0)
        self.time:SetPoint("RIGHT", self.bar, "RIGHT", -5, 0)
    end
    self.name:SetPoint("RIGHT", self.time, "LEFT", -6, 0)
    if not conf.enabled then self:Stop() end
end

-- A cast bar for `unit`. conf() returns its options table { enabled, width, height, icon, style, latency }.
function M.castbar(unit, parent, conf)
    local f = CreateFrame("Frame", nil, parent or UIParent)
    for k, v in pairs(Cast) do f[k] = v end
    f.unit, f.conf = unit, conf
    f.bar = E.bar(f, { sheen = false })
    f.spark = f.bar:CreateTexture(nil, "OVERLAY")
    f.spark:SetTexture(T.SOLID)
    f.spark:SetVertexColor(1, 0.95, 0.8, 0.9)
    f.spark:SetWidth(2)
    f.spark:SetPoint("TOP", f.bar:GetStatusBarTexture(), "TOPRIGHT")
    f.spark:SetPoint("BOTTOM", f.bar:GetStatusBarTexture(), "BOTTOMRIGHT")
    f.lag = f.bar:CreateTexture(nil, "ARTWORK", nil, 2)
    f.lag:SetTexture(T.SOLID)
    f.lag:SetVertexColor(0.85, 0.26, 0.25, 0.45)
    f.lag:Hide()
    -- The "can't interrupt" cue, beside the grey fill: a light hairline round the bar.
    f.shield = CreateFrame("Frame", nil, f.bar)
    f.shield:SetAllPoints()
    E.border(f.shield, T.alpha(C.text, 0.8), nil, "OVERLAY")
    f.shield:SetAlpha(0)
    f.iconFrame = CreateFrame("Frame", nil, f)
    f.iconFrame:SetSize(12, 12)
    f.icon = f.iconFrame:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- Text sits on its own layer so it reads over the bar in the "inside" style.
    local texts = M.overlay(f, f.bar)
    f.name = E.text(texts, "display", 11, C.text)
    f.time = E.text(texts, "display", 10, C.muted)
    f.time:SetJustifyH("RIGHT")
    for _, ev in ipairs(CAST_EVENTS) do pcall(f.RegisterUnitEvent, f, ev, unit) end
    if unit == "target" then f:RegisterEvent("PLAYER_TARGET_CHANGED") end
    if unit == "focus" then pcall(f.RegisterEvent, f, "PLAYER_FOCUS_CHANGED") end
    if unit:match("^party") or unit:match("^boss") then
        f:RegisterEvent("GROUP_ROSTER_UPDATE")
        pcall(f.RegisterEvent, f, "INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    end
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:SetScript("OnEvent", guard(castEvent))
    f:Hide()
    f:Layout()
    return f
end

-- Auras --------------------------------------------------------------------------------------------------

local FILTERS = { debuffs = { "HARMFUL" }, buffs = { "HELPFUL" }, all = { "HARMFUL", "HELPFUL" }, dispellable = { "HARMFUL|RAID" } }

-- "9s", "1:42", "12m", "2h" for a readable number of seconds.
function M.clock(s)
    if s < 60 then return ("%ds"):format(math.ceil(s)) end
    if s < 180 then return ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60)) end
    if s < 3600 then return ("%dm"):format(math.ceil(s / 60)) end
    return ("%dh"):format(math.ceil(s / 3600))
end

local function auraEnter(self)
    if not (GameTooltip and self.id) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    if GameTooltip.SetUnitAuraByAuraInstanceID then
        pcall(GameTooltip.SetUnitAuraByAuraInstanceID, GameTooltip, self.unit, self.id)
    elseif GameTooltip.SetUnitAura then
        pcall(GameTooltip.SetUnitAura, GameTooltip, self.unit, self.index, self.filter)
    end
    GameTooltip:Show()
end

-- A unit's auras, or none while the client keeps them secret: in instances it refuses addon reads
-- ("Auras cannot be accessed when secret"), and asking anyway throws on every UNIT_AURA. Rows stay
-- empty until the auras are readable again; the player's own buffs (the auras module) are drawn by
-- the client and keep showing.
local function hidden()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local ok, on = pcall(C_Secrets.ShouldAurasBeSecret)
    return ok and on == true
end
M.aurasSecret = hidden

local function scan(unit, filters, max)
    local out = {}
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get or hidden() then return out end
    for _, filter in ipairs(filters) do
        for i = 1, 40 do
            if #out >= max then return out end
            local ok, a = pcall(get, unit, i, filter)
            if not ok then return out end
            if type(a) ~= "table" or secret(a) then break end
            out[#out + 1] = { data = a, index = i, filter = filter }
        end
    end
    return out
end
M.scan = scan

local function setIcon(holder, icon, entry, timers)
    local unit, a = holder.unit, entry.data
    icon.unit, icon.id, icon.index, icon.filter = unit, a.auraInstanceID, entry.index, entry.filter
    icon.icon:SetTexture(a.icon)
    -- Stacks: the client's display string handles secret counts (the 4th argument is required).
    local count
    if a.auraInstanceID and C_UnitAuras.GetAuraApplicationDisplayCount then
        count = try(C_UnitAuras.GetAuraApplicationDisplayCount, unit, a.auraInstanceID, 2, 1000)
    end
    if type(count) == "nil" then
        local n = plain(a.applications)
        count = (n and n > 1) and tostring(n) or ""
    end
    icon.count:SetText(count)
    if entry.filter:find("HARMFUL") then icon:SetBorderColor(M.dispelColor(unit, a)) else icon:SetBorderColor(C.line) end
    -- Countdown: a duration object when the client has one, readable times otherwise.
    icon.expires = nil
    unbind(icon)
    icon.timer:SetText("")
    local cd = icon.cooldown
    local d = a.auraInstanceID and C_UnitAuras.GetAuraDuration and try(C_UnitAuras.GetAuraDuration, unit, a.auraInstanceID)
    local swirl = false
    if d and cd.SetCooldownFromDurationObject then swirl = pcall(cd.SetCooldownFromDurationObject, cd, d) end
    local dur, exp = plain(a.duration), plain(a.expirationTime)
    if not swirl then
        if dur and exp and dur > 0 then
            cd:SetCooldown(exp - dur, dur)
            swirl = true
        else
            cd:Clear()
        end
    end
    if dur and exp and dur > 0 then icon.expires = exp end
    local inside = timers == "inside"
    if timers == "below" and not icon.expires then
        -- Secret times: let the client write them, under the icon or failing that on it.
        if not (swirl and d and bind(icon, icon.timer, d)) then inside = swirl end
    end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(not inside) end
    icon.timer:SetShown(timers == "below")
end

local function auraTick(self, elapsed)
    self.wait = (self.wait or 0) - (elapsed or 0)
    if self.wait > 0 then return end
    self.wait = 0.2
    local now = GetTime()
    for _, icon in ipairs(self.icons) do
        if icon:IsShown() and icon.expires and icon.timer:IsShown() then
            icon.timer:SetText(M.clock(math.max(0, icon.expires - now)))
        end
    end
end

local function auraUpdate(self)
    local conf = self.conf()
    local list = (conf.enabled and plain(UnitExists(self.unit))) and scan(self.unit, self.filters(conf), conf.max) or {}
    local size, gap = conf.size, 4
    local below = conf.timers == "below"
    local rowH = size + (below and 13 or 0) + 2
    local perRow = math.max(1, math.floor(((self.width or 200) + gap) / (size + gap)))
    local rows = math.ceil(#list / perRow)
    for i, entry in ipairs(list) do
        local icon = self.icons[i]
        if not icon then
            icon = E.icon(self, size)
            icon:EnableMouse(true)
            icon:SetScript("OnEnter", guard(auraEnter))
            icon:SetScript("OnLeave", leave)
            self.icons[i] = icon
        end
        icon:SetSize(size, size)
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        local inRow = math.min(perRow, #list - row * perRow)
        local x = col * (size + gap)
        local y = row * rowH
        icon:ClearAllPoints()
        if self.grow == "LEFT" then
            icon:SetPoint(self.up and "BOTTOMRIGHT" or "TOPRIGHT", -x, self.up and y + (below and 13 or 0) or -y)
        elseif self.grow == "CENTER" then
            local offset = x - (inRow * (size + gap) - gap) / 2 + size / 2
            icon:SetPoint(self.up and "BOTTOM" or "TOP", offset, self.up and y + (below and 13 or 0) or -y)
        else
            icon:SetPoint(self.up and "BOTTOMLEFT" or "TOPLEFT", x, self.up and y + (below and 13 or 0) or -y)
        end
        setIcon(self, icon, entry, conf.timers)
        icon:Show()
    end
    for i = #list + 1, #self.icons do self.icons[i]:Hide() end
    self:SetHeight(math.max(1, rows * rowH))
    self.count = #list
end

-- An aura row for `unit`. conf() returns { enabled, size, max, kind, onlyMine, timers }.
-- layout: { grow = "LEFT" | "RIGHT" | "CENTER", up = bool, width }.
function M.auras(parent, unit, conf, layout)
    local f = CreateFrame("Frame", nil, parent)
    f.unit, f.conf, f.icons = unit, conf, {}
    f.grow, f.up, f.width = layout.grow or "RIGHT", layout.up, layout.width
    f:SetSize(layout.width or 200, 1)
    f.filters = function(c)
        local base = FILTERS[c.kind] or FILTERS.debuffs
        if not c.onlyMine then return base end
        local out = {}
        for i, flt in ipairs(base) do out[i] = flt .. "|PLAYER" end
        return out
    end
    f.Update = guard(auraUpdate)
    pcall(f.RegisterUnitEvent, f, "UNIT_AURA", unit)
    f:SetScript("OnEvent", function(self, _, u) if u == self.unit then self.Update(self) end end)
    f:SetScript("OnUpdate", guard(auraTick))
    return f
end

-- The first dispellable (or any) debuff on a unit, for highlights and markers.
function M.firstDebuff(unit, dispellable)
    local list = scan(unit, dispellable and FILTERS.dispellable or FILTERS.debuffs, 1)
    return list[1] and list[1].data
end

-- Indicators ------------------------------------------------------------------------------------------------

-- Raid target icon (skull, cross...).
function M.addMark(b, parent, size)
    local t = (parent or b):CreateTexture(nil, "OVERLAY", nil, 3)
    t:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    t:SetSize(size, size)
    t:Hide()
    b.mark = t
    M.update(b, function(self)
        local i = plain(GetRaidTargetIndex(self.unit))
        if i and SetRaidTargetIconTexture then SetRaidTargetIconTexture(self.mark, i) end
        self.mark:SetShown(i ~= nil and SetRaidTargetIconTexture ~= nil)
    end, { "RAID_TARGET_UPDATE" })
    return t
end

function M.addLeader(b, parent, size)
    local t = (parent or b):CreateTexture(nil, "OVERLAY", nil, 3)
    t:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    t:SetSize(size, size)
    t:Hide()
    b.leader = t
    M.update(b, function(self)
        self.leader:SetShown(plain(UnitIsGroupLeader(self.unit)) == true)
    end, { "PARTY_LEADER_CHANGED", "GROUP_ROSTER_UPDATE" })
    return t
end

local READY = {
    ready = "Interface\\RaidFrame\\ReadyCheck-Ready", notready = "Interface\\RaidFrame\\ReadyCheck-NotReady",
    waiting = "Interface\\RaidFrame\\ReadyCheck-Waiting",
}
function M.addReady(b, parent, size)
    local t = (parent or b):CreateTexture(nil, "OVERLAY", nil, 4)
    t:SetSize(size, size)
    t:Hide()
    b.ready = t
    local function update(self, event)
        local status = GetReadyCheckStatus and plain(GetReadyCheckStatus(self.unit))
        if event == "READY_CHECK_FINISHED" then
            C_Timer.After(5, function() self.ready:Hide() end)
            return
        end
        if not (status and READY[status]) then return self.ready:Hide() end
        self.ready:SetTexture(_G["READY_CHECK_" .. status:upper() .. "_TEXTURE"] or READY[status])
        self.ready:Show()
    end
    b:on("READY_CHECK", update)
    b:on("READY_CHECK_CONFIRM", update)
    b:on("READY_CHECK_FINISHED", update)
    return t
end

-- Threat: 0 none, 1-3 rising. Secret or missing means no glow.
function M.threat(unit, mob)
    if not UnitThreatSituation then return nil end
    local s = plain(try(UnitThreatSituation, unit, mob))
    if not s or s < 1 then return nil end
    if GetThreatStatusColor then
        local r, g, bl = GetThreatStatusColor(s)
        if r then return { r, g, bl, 1 } end
    end
    return s >= 3 and { 0.85, 0.26, 0.25, 1 } or { 0.95, 0.6, 0.2, 1 }
end

-- Party and raid fade out of range. UnitInRange may be secret: then the client applies it.
function M.range(b, on)
    if not on or plain(UnitIsUnit(b.unit, "player")) then return b:SetAlpha(1) end
    local inRange, checked = UnitInRange(b.unit)
    local low = M.db.rangeAlpha
    if secret(inRange) then
        if b.SetAlphaFromBoolean then pcall(b.SetAlphaFromBoolean, b, inRange, 1, low) end
        return
    end
    if plain(checked) == false then return b:SetAlpha(1) end
    b:SetAlpha(inRange and 1 or low)
end
