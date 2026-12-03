-- One wai plate: health bar, name line (raid icon, class icon or elite/rare marker, level, name,
-- health text), target glow and arrows, mouseover wash, quest marker. Built once per Blizzard plate (manager.lua) and refreshed
-- whenever that plate shows a new unit. cast.lua and auras.lua add their parts to the same frame.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.plates
local P = M.Plate
local secret, ask, try = M.secret, M.ask, M.try
local GAP = M.GAP

local SILVER = E.T.hex("C7CDD6")
local FOCUS = E.T.hex("8FB8FF")
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local CLASSES = "Interface\\WorldStateFrame\\Icons-Classes"
-- Retail's own plate markers: the gold dragon reads as "elite" to anyone who has seen a plate.
local MARKS = {
    elite = { "nameplates-icon-elite-gold", C.gold },
    rareelite = { "nameplates-icon-elite-silver", SILVER },
    rare = { "nameplates-icon-star", SILVER },
}
local STRATA = { BACKGROUND = "LOW", LOW = "MEDIUM" }

function M.Create(plate)
    local f = CreateFrame("Frame", nil, plate)
    f:SetPoint("CENTER", plate, "CENTER")
    f:Hide()
    f.plate = plate
    for k, fn in pairs(P) do f[k] = fn end
    local level = f:GetFrameLevel()

    -- A soft shadow lifts the bar off busy ground; the glow sits between it and the bar.
    f.back = CreateFrame("Frame", nil, f)
    f.back:SetFrameLevel(level)
    E.shadow(f.back, 0.8)
    f.glow = CreateFrame("Frame", nil, f)
    f.glow:SetFrameLevel(level + 1)
    f.glow.shapes = {}
    for i, a in ipairs({ 0.34, 0.16, 0.07 }) do
        local spread = i * 2 + 1
        local s = T.shape(f.glow, "BACKGROUND", 4 - i, -spread, spread + 2)
        s:SetColor(T.alpha(C.goldSoft, a))
        f.glow.shapes[i] = s
    end
    f.glow:Hide()

    f.health = E.bar(f)
    f.health:SetFrameLevel(level + 2)
    f.health.bg:SetVertexColor(C.bg[1], C.bg[2], C.bg[3], 0.92)
    f.back:SetAllPoints(f.health)
    f.glow:SetAllPoints(f.health)
    f.wash = f.health:CreateTexture(nil, "OVERLAY", nil, -2)
    f.wash:SetTexture(T.SOLID)
    f.wash:SetAllPoints(f.health:GetStatusBarTexture())
    f.wash:SetBlendMode("ADD")
    f.wash:SetVertexColor(1, 1, 1, 0.14)
    f.wash:Hide()

    -- Text lives on a frame above the bars so the cast icon and glow never cover it.
    f.over = CreateFrame("Frame", nil, f)
    f.over:SetAllPoints(f)
    f.over:SetFrameLevel(level + 6)
    f.raid = f.over:CreateTexture(nil, "OVERLAY")
    f.raid:SetTexture(RAID_ICONS)
    f.raid:Hide()
    -- Elite/rare marker, boss skull or (hostile players) class icon, left of the level.
    f.mark = f.over:CreateTexture(nil, "OVERLAY")
    f.mark:Hide()
    f.badge = E.text(f.over, "display", 9, C.text)
    f.label = E.text(f.over, "display", 10, C.text)
    f.hp = E.text(f.over, "display", 9, C.text)
    f.hp:SetJustifyH("RIGHT")
    -- The health value left of the percent ("1.7K  39%"): its own string, since either may be
    -- secret and joining them would mean touching both.
    f.hv = E.text(f.over, "display", 9, C.muted)
    f.hv:SetJustifyH("RIGHT")
    f.hv:Hide()
    f.quest = E.text(f.over, "display", 14, C.gold)
    f.quest:SetText("!")
    f.quest:Hide()

    f.arrowL = f.over:CreateTexture(nil, "OVERLAY")
    f.arrowR = f.over:CreateTexture(nil, "OVERLAY")
    for i, a in ipairs({ f.arrowL, f.arrowR }) do
        a:SetTexture(M.MEDIA .. "arrow.tga")
        a:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
        if i == 2 then a:SetTexCoord(1, 0, 0, 1) end
        a:Hide()
    end

    -- What the client hit-tests and stacks with: the bar plus the name line.
    f.hit = CreateFrame("Frame", nil, f)

    M.CreateCast(f)
    M.CreateAuras(f)
    f:SetScript("OnEvent", M.onEvent)
    f:Layout()
    return f
end

-- Sizes and fonts from the options. Runs at creation and on every option change.
function P:Layout()
    local db = M.db
    self:SetSize(db.width, db.health.height)
    self.health:ClearAllPoints()
    self.health:SetAllPoints(self)
    M.font(self.label, db.name.size)
    M.font(self.badge, math.max(7, db.name.size - 1))
    M.font(self.hp, db.health.textSize)
    M.font(self.hv, db.health.textSize)
    self.hv:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
    M.font(self.quest, db.health.height + 6)
    self.raid:SetSize(db.name.size + 4, db.name.size + 4)
    self.mark:SetSize(db.name.size + 2, db.name.size + 2)
    local h = db.health.height + 6
    self.arrowL:SetSize(math.floor(h * 0.6 + 0.5), h)
    self.arrowR:SetSize(math.floor(h * 0.6 + 0.5), h)
    self.quest:ClearAllPoints()
    self.quest:SetPoint("LEFT", self.health, "RIGHT", GAP + 1, 0)
    self:LayoutCast()
    self:LayoutAuras()
    self:Mode()
end

-- Full plates versus name-only (friendly units when that's on).
function P:Mode()
    local db = M.db
    local full = not self.nameOnly
    self.health:SetShown(full)
    self.back:SetShown(full)
    if not full then
        self.glow:Hide()
        self.hp:Hide()
        self.hv:Hide()
        self.badge:Hide()
        self.mark:Hide()
        self.quest:Hide()
        self.arrowL:Hide()
        self.arrowR:Hide()
        self:CastHide()
        self:ClearAuras()
    end
    self.hit:ClearAllPoints()
    if full then
        self.hit:SetPoint("BOTTOM", self.health, "BOTTOM")
        self.hit:SetSize(db.width, db.health.height + db.name.size + GAP * 2)
    else
        self.hit:SetPoint("CENTER", self.label, "CENTER")
        self.hit:SetSize(db.width * 0.8, db.name.size + 8)
    end
    self:NameLine()
end

-- Raid icon, level and name in one line above the bar's left edge; health text at its right.
function P:NameLine()
    local name, badge, raid, mark = self.label, self.badge, self.raid, self.mark
    name:ClearAllPoints()
    badge:ClearAllPoints()
    raid:ClearAllPoints()
    mark:ClearAllPoints()
    if self.nameOnly then
        name:SetJustifyH("CENTER")
        name:SetPoint("CENTER", self, "CENTER", 0, 0)
        raid:SetPoint("RIGHT", name, "LEFT", -3, 0)
        return
    end
    name:SetJustifyH("LEFT")
    local anchor, point, x, y = self.health, "TOPLEFT", 0, GAP
    if raid:IsShown() then
        raid:SetPoint("BOTTOMLEFT", self.health, "TOPLEFT", 0, GAP - 2)
        anchor, point, x, y = raid, "BOTTOMRIGHT", 2, 2
    end
    if mark:IsShown() then
        mark:SetPoint("BOTTOMLEFT", anchor, point, x, y - 1)
        anchor, point, x, y = mark, "BOTTOMRIGHT", 2, 1
    end
    if badge:IsShown() then
        badge:SetPoint("BOTTOMLEFT", anchor, point, x, y)
        anchor, point, x, y = badge, "BOTTOMRIGHT", 3, 0
    end
    name:SetPoint("BOTTOMLEFT", anchor, point, x, y)
    self.hp:ClearAllPoints()
    self.hp:SetPoint("BOTTOMRIGHT", self.health, "TOPRIGHT", 0, GAP)
    self.hv:ClearAllPoints()
    self.hv:SetPoint("BOTTOMRIGHT", self.hp, "BOTTOMLEFT", -4, 0)
    -- The name runs up to the health text, however wide that is (its width may be secret, so the
    -- anchor measures it, not us).
    local stop = self.hv:IsShown() and self.hv or self.hp:IsShown() and self.hp or nil
    if stop then
        name:SetPoint("BOTTOMRIGHT", stop, "BOTTOMLEFT", -6, 0)
    else
        name:SetPoint("BOTTOMRIGHT", self.health, "TOPRIGHT", 0, GAP)
    end
end

-- Everything about the unit, for a new unit or after an option change.
function P:Refresh()
    local u = self.unit
    if not u then return end
    local db = M.db
    self.player = ask(UnitIsPlayer, u) == true
    -- Pets, totems and guardians: smaller, no level, so the real enemies stand out.
    self.minion = not self.player and ask(UnitPlayerControlled, u) == true
    -- Unknown (secret) attackability counts as hostile: a full plate is the safe default.
    self.hostile = ask(UnitCanAttack, "player", u) ~= false
    self.nameOnly = not self.hostile and ((self.player and db.friendly.players) or (not self.player and db.friendly.npcs)) or false
    self.match = M.unitMatch(u)
    self:Mode()
    self:Name()
    self:Level()
    self:Raid()
    self:Health()
    self:Color()
    self:Quest()
    self:Cast()
    self:Auras()
    self:Emphasis()
end

function P:Name()
    M.text(self.label, try(UnitName, self.unit))
    self:NameColor()
end

function P:NameColor()
    local fs = self.label
    if self.nameOnly then
        local c = self.player and M.classColor(self.unit)
        if not c then c = M.db.colors[M.reaction(self.unit)] end
        fs:SetTextColor(c[1], c[2], c[3], 1)
        return
    end
    local c = self.isTarget and C.gold or C.text
    fs:SetTextColor(c[1], c[2], c[3], 1)
end

local function difficulty(level)
    for _, name in ipairs({ "GetCreatureDifficultyColor", "GetQuestDifficultyColor" }) do
        local c = try(_G[name], level)
        if not secret(c) and type(c) == "table" and type(c.r) == "number" then return { c.r, c.g, c.b } end
    end
    return C.muted
end

-- An atlas when this client has it.
local function atlas(tex, name)
    local info = C_Texture and C_Texture.GetAtlasInfo and ask(C_Texture.GetAtlasInfo, name)
    if not info then return false end
    return pcall(tex.SetAtlas, tex, name) == true
end

-- A small diamond in `c`: the marker when the client has no atlas for it.
local function diamond(tex, c)
    tex:SetTexture(T.SOLID)
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetVertexColor(c[1], c[2], c[3], 1)
    if tex.SetRotation then tex:SetRotation(math.pi / 4) end
end

local function plainMark(tex)
    tex:SetVertexColor(1, 1, 1, 1)
    if tex.SetRotation then tex:SetRotation(0) end
end

-- The marker left of the level: a hostile player's class, a boss skull, or elite/rare. Returns
-- whether one is shown.
function P:Mark(kind, level)
    local tex = self.mark
    if self.player then
        if not (self.hostile and M.db.pvp.classIcons) then return false end
        local class = M.plain(select(2, try(UnitClass, self.unit)))
        if type(class) ~= "string" then return false end
        plainMark(tex)
        if atlas(tex, "classicon-" .. class:lower()) then return true end
        local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if not coords then return false end
        tex:SetTexture(CLASSES)
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        return true
    end
    if level < 0 or kind == "worldboss" then
        plainMark(tex)
        tex:SetTexture(SKULL)
        tex:SetTexCoord(0, 1, 0, 1)
        return true
    end
    local m = MARKS[kind]
    if not m then return false end
    plainMark(tex)
    if not atlas(tex, m[1]) then diamond(tex, m[2]) end
    tex.kind = kind
    return true
end

-- "35" in difficulty colour; the marker before it says elite (gold dragon), rare (silver) or boss
-- (a skull in place of the level).
function P:Level()
    local fs = self.badge
    local level = not self.nameOnly and ask(UnitLevel, self.unit)
    local kind = type(level) == "number" and ask(UnitClassification, self.unit)
    local marked = type(level) == "number" and self:Mark(kind, level)
    self.mark:SetShown(marked or false)
    if not marked then self.mark.kind = nil end
    local boss = type(level) == "number" and (level < 0 or kind == "worldboss")
    if type(level) ~= "number" or boss or self.minion or not M.db.name.level then
        fs:Hide()
        return self:NameLine()
    end
    fs:SetText(M.code(difficulty(level)) .. level .. "|r")
    fs:Show()
    self:NameLine()
end

function P:Raid()
    local tex = self.raid
    local i = ask(GetRaidTargetIndex, self.unit)
    if type(i) ~= "number" or i < 1 or i > 8 then
        tex:Hide()
        return self:NameLine()
    end
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    tex:SetTexCoord(col * 0.25, (col + 1) * 0.25, row * 0.25, (row + 1) * 0.25)
    tex.index = i
    tex:Show()
    self:NameLine()
end

function P:Quest()
    local show = M.db.quest and not self.player and not self.nameOnly and M.questUnit(self.unit)
    self.quest:SetShown(show and true or false)
    self:Edges()
end

-- Health --------------------------------------------------------------------------------------------

function P:Health()
    local u = self.unit
    if not u or self.nameOnly then return end
    local bar = self.health
    local cur, max = UnitHealth(u), UnitHealthMax(u)
    if not secret(max) then max = math.max(tonumber(max) or 1, 1) end
    bar:SetMinMaxValues(0, max)
    -- A plate that just changed units jumps straight to its health instead of sliding there.
    local modes = Enum and Enum.StatusBarInterpolation
    local mode = modes and (self.fresh and modes.Immediate or modes.ExponentialEaseOut)
    if mode ~= nil then bar:SetValue(cur, mode) else bar:SetValue(cur) end
    self:HealthText()
    if M.db.filters.execute > 0 then self:Color() end
end

-- "41%" from the secret percent through the client's formatter, never through our maths.
function M.percent(u)
    local scale = CurveConstants and CurveConstants.ScaleTo100
    local pct
    if scale then pct = try(UnitHealthPercent, u, true, scale) end
    if not secret(pct) then
        if pct == nil then
            local cur, max = UnitHealth(u), UnitHealthMax(u)
            if secret(cur) or secret(max) then return nil end
            pct = max > 0 and cur / max * 100 or 0
        end
        return ("%d%%"):format(math.floor(pct + 0.5))
    end
    local round = C_StringUtil and C_StringUtil.RoundToNearestString
    local s = round and try(round, pct)
    if not M.has(s) then return nil end
    return M.suffix(s, "%")
end

-- Appends plain text to a maybe-secret string: WrapString where it exists, `..` where allowed.
function M.suffix(s, tail)
    local wrap = C_StringUtil and C_StringUtil.WrapString
    local r = wrap and try(wrap, s, "", tail)
    if M.has(r) then return r end
    local ok, joined = pcall(function() return s .. tail end)
    if ok then return joined end
    return s
end

-- Your target's plate can show more than the rest (by default its health value too).
function P:HealthMode()
    local h = M.db.health
    return self.isTarget and h.targetText or h.text
end

function P:HealthText()
    local fs, mode = self.hp, self:HealthMode()
    if mode ~= self.hpMode then
        self.hpMode = mode
        if fs:IsShown() then self:NameLine() end
    end
    local u = self.unit
    if not u or self.nameOnly or mode == "none" then
        self.hv:Hide()
        if fs:IsShown() then
            fs:Hide()
            self:NameLine()
        end
        return
    end
    local value = mode ~= "percent" and try(AbbreviateNumbers, UnitHealth(u)) or nil
    if mode == "current" then
        M.text(fs, value)
    else
        M.text(fs, M.percent(u))
    end
    local both = mode == "both" and M.has(value)
    if both then M.text(self.hv, value) end
    if both ~= self.hv:IsShown() then
        self.hv:SetShown(both)
        if fs:IsShown() then self:NameLine() end
    end
    if not fs:IsShown() then
        fs:Show()
        self:NameLine()
    end
end

function P:Color()
    if not self.unit then return end
    if self.nameOnly then return self:NameColor() end
    local bar = self.health
    local c, readable = M.baseColor(self.unit)
    if readable and M.db.filters.execute > 0 then
        local k = M.executeCurve(c)
        local col = k and try(UnitHealthPercent, self.unit, true, k)
        if not secret(col) and type(col) == "table" and col.GetRGBA
            and pcall(function() bar:SetStatusBarColor(col:GetRGBA()) end) then
            return
        end
    end
    bar:SetStatusBarColor(c[1], c[2], c[3], 1)
end

-- Target, mouseover, highlight ---------------------------------------------------------------------

function P:Emphasis()
    local db = M.db
    local target, match = self.isTarget, self.match
    local full = not self.nameOnly
    self:SetScale(db.scale * (target and db.targetScale or 1) * (match and db.filters.scale or 1) * (self.minion and db.minionScale or 1))
    -- Your target draws over the plates around it (one stratum up, never into the HUD's).
    local base = self.strata
    if base == nil then
        base = self.plate:GetFrameStrata()
        self.strata = base
    end
    local want = target and STRATA[base] or base
    if self:GetFrameStrata() ~= want then self:SetFrameStrata(want) end
    self:SetAlpha((M.hasTarget and not target) and db.alpha or 1)
    self.glow:SetShown(full and target and db.target.glow or false)
    -- A highlighted mob keeps its filter colour even as the target; the gold glow still marks it.
    local border = M.BORDER
    if match then
        border = db.filters.color
    elseif target and db.target.glow then
        border = C.goldSoft
    elseif self.isFocus then
        border = FOCUS
    elseif self.isMouse then
        border = C.goldDim
    end
    self.health.border:SetBorder(border)
    self.wash:SetShown(full and self.isMouse or false)
    local arrows = full and target and db.target.arrows or false
    self.arrowL:SetShown(arrows)
    self.arrowR:SetShown(arrows)
    self:NameColor()
    -- Only a target change switches the health text's mode; mouseover alone leaves it.
    if self:HealthMode() ~= self.hpMode then self:HealthText() end
    self:Edges()
end

-- The arrows sit outside whatever else is at the plate's edges (cast icon, quest marker).
function P:Edges()
    if not self.arrowL:IsShown() then return end
    local db = M.db
    local left = 3
    if self.cast:IsShown() then left = left + db.health.height + GAP * 2 + db.cast.height end
    local right = 3
    if self.quest:IsShown() then right = right + db.health.height end
    self.arrowL:ClearAllPoints()
    self.arrowL:SetPoint("RIGHT", self.health, "LEFT", -left, 0)
    self.arrowR:ClearAllPoints()
    self.arrowR:SetPoint("LEFT", self.health, "RIGHT", right, 0)
end
