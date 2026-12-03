-- The armory's floating stats: small slate cards in the margins either side of the gear. The left
-- margin has your attributes and defences, the right your attack (melee, ranged or spells, by
-- class; hybrids get both) and resistances. With the pet tab, the pet's card and stats instead.
-- Values come from the same client calls Forever's own stats pane makes (UnitStat, UnitArmor,
-- GetCritChance...), each one guarded and secret-checked: a value the client hides shows "–".

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local A = ns.armory
local alpha = T.alpha
local plain, call = A.plain, A.call

local St = {}
A.stats = St

local ROW, PAD_TOP = 19, 36
local GREEN, RED = C.uncommon, C.red
local DASH = "–"

-- Formatting -----------------------------------------------------------------------------------------------

local function n(v) v = plain(v); return type(v) == "number" and v or nil end
local function int(v) v = n(v); return v and tostring(math.floor(v + 0.5)) or DASH end
local function pct(v) v = n(v); return v and ("%.1f%%"):format(v) or DASH end

-- A value with its buffs: green when raised, red when lowered.
local function buffed(total, pos, neg)
    pos, neg = n(pos) or 0, n(neg) or 0
    return int(total), neg < 0 and RED or pos > 0 and GREEN or nil
end

-- Stat lists -----------------------------------------------------------------------------------------------
-- Each returns { { label, value, color? }, ... }.

local NAMES = { "Strength", "Agility", "Stamina", "Intellect", "Spirit" }

function St.attributes(unit)
    local out = {}
    for i = 1, 5 do
        local _, eff, pos, neg = call(UnitStat, unit, i)
        local v, c = buffed(eff, pos, neg)
        out[#out + 1] = { _G["SPELL_STAT" .. i .. "_NAME"] or NAMES[i], v, c }
    end
    return out
end

function St.defence(unit)
    local out = {}
    local base, eff, _, pos, neg = call(UnitArmor, unit)
    local v, c = buffed(n(eff) or n(base), pos, neg)
    out[#out + 1] = { "Armour", v, c }
    if unit == "player" then
        local skill, mod = call(UnitDefenseSkill, unit)
        if n(skill) then
            local v2, c2 = buffed((n(skill) or 0) + (n(mod) or 0), math.max(n(mod) or 0, 0), math.min(n(mod) or 0, 0))
            out[#out + 1] = { "Defence", v2, c2 }
        end
        out[#out + 1] = { "Dodge", pct(call(GetDodgeChance)) }
        local parry, block = n(call(GetParryChance)), n(call(GetBlockChance))
        if parry and parry > 0 then out[#out + 1] = { "Parry", pct(parry) } end
        if block and block > 0 then out[#out + 1] = { "Block", pct(block) } end
    elseif unit == "pet" then
        out[#out + 1] = { "Dodge", pct(call(GetPetDodgeChance)) }
    end
    return out
end

local function rating(index)
    return n(call(GetCombatRatingBonus, index)) or 0
end

function St.melee(unit)
    local out = {}
    local lo, hi = call(UnitDamage, unit)
    lo, hi = n(lo), n(hi)
    out[#out + 1] = { "Damage", lo and hi and ("%d – %d"):format(math.floor(lo + 0.5), math.floor(hi + 0.5)) or DASH }
    local speed = n(call(UnitAttackSpeed, unit))
    out[#out + 1] = { "Speed", speed and ("%.2f"):format(speed) or DASH }
    local base, pos, neg = call(UnitAttackPower, unit)
    local v, c = buffed((n(base) or 0) + (n(pos) or 0) + (n(neg) or 0), pos, neg)
    out[#out + 1] = { "Attack power", n(base) and v or DASH, c }
    if unit == "player" then
        out[#out + 1] = { "Hit", pct((n(call(GetHitModifier)) or 0) + rating(CR_HIT_MELEE or 6)) }
        out[#out + 1] = { "Critical strike", pct(call(GetCritChance)) }
    end
    return out
end

function St.ranged(unit)
    local out = {}
    local speed, lo, hi = call(UnitRangedDamage, unit)
    speed, lo, hi = n(speed), n(lo), n(hi)
    out[#out + 1] = { "Damage", lo and hi and lo > 0 and ("%d – %d"):format(math.floor(lo + 0.5), math.floor(hi + 0.5)) or DASH }
    out[#out + 1] = { "Speed", speed and speed > 0 and ("%.2f"):format(speed) or DASH }
    local base, pos, neg = call(UnitRangedAttackPower, unit)
    local v, c = buffed((n(base) or 0) + (n(pos) or 0) + (n(neg) or 0), pos, neg)
    out[#out + 1] = { "Attack power", n(base) and v or DASH, c }
    out[#out + 1] = { "Hit", pct((n(call(GetRangedHitModifier)) or 0) + rating(CR_HIT_RANGED or 7)) }
    out[#out + 1] = { "Critical strike", pct(call(GetRangedCritChance)) }
    return out
end

function St.spell(unit)
    local out = {}
    local power, crit = nil, nil
    for school = 2, 7 do
        local p = n(call(GetSpellBonusDamage, school))
        if p and (not power or p > power) then power = p end
        local cc = n(call(GetSpellCritChance, school))
        if cc and (not crit or cc > crit) then crit = cc end
    end
    out[#out + 1] = { "Spell power", int(power) }
    out[#out + 1] = { "Healing", int(call(GetSpellBonusHealing)) }
    out[#out + 1] = { "Hit", pct((n(call(GetSpellHitModifier)) or 0) + rating(CR_HIT_SPELL or 8)) }
    out[#out + 1] = { "Critical strike", pct(crit) }
    local regen, casting = call(GetManaRegen)
    regen, casting = n(regen), n(casting)
    local _, token = call(UnitPowerType, unit)
    if regen and plain(token) == "MANA" then
        out[#out + 1] = { "Mana regen", ("%d / 5s"):format(math.floor(regen * 5 + 0.5)) }
        if casting then out[#out + 1] = { "While casting", ("%d / 5s"):format(math.floor(casting * 5 + 0.5)) } end
    end
    return out
end

-- Resistance schools (UnitResistance's index) and their colours.
-- Resistance schools: UnitResistance's index, the name, Forever's character-sheet atlas and a spell
-- icon where the atlas is missing.
St.SCHOOLS = {
    { 6, "Arcane", "UI-Character-Info-Resistance-Arcane", "Interface\\Icons\\Spell_Nature_StarFall" },
    { 2, "Fire", "UI-Character-Info-Resistance-Fire", "Interface\\Icons\\Spell_Fire_FireArmor" },
    { 4, "Frost", "UI-Character-Info-Resistance-Frost", "Interface\\Icons\\Spell_Frost_FrostWard" },
    { 3, "Nature", "UI-Character-Info-Resistance-Nature", "Interface\\Icons\\Spell_Nature_ResistNature" },
    { 5, "Shadow", "UI-Character-Info-Resistance-Shadow", "Interface\\Icons\\Spell_Shadow_AntiShadow" },
}

-- An atlas the client has, else a cropped icon.
function St.art(tex, atlas, icon)
    local known = atlas and C_Texture and C_Texture.GetAtlasInfo and call(C_Texture.GetAtlasInfo, atlas)
    if known and tex.SetAtlas and pcall(tex.SetAtlas, tex, atlas) then return end
    tex:SetTexture(icon)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

-- What a class reads first: hunters shoot, casters cast, hybrids do both.
local OFFENCE = {
    HUNTER = { "ranged" }, WARRIOR = { "melee" }, ROGUE = { "melee" },
    MAGE = { "spell" }, PRIEST = { "spell" }, WARLOCK = { "spell" },
    PALADIN = { "melee", "spell" }, SHAMAN = { "melee", "spell" }, DRUID = { "melee", "spell" },
}
local TITLES = { attributes = "Attributes", defence = "Defence", melee = "Melee", ranged = "Ranged", spell = "Spells" }

-- Panels -------------------------------------------------------------------------------------------------

function St.panel(parent, key)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(A.PANEL_W)
    E.panel(f, "transparent", alpha(C.line, 0.9))
    f.key = key
    f.title = E.text(f, "display", 10, C.goldDim)
    f.title:SetPoint("TOPLEFT", 14, -13)
    f.title:SetText((TITLES[key] or key):upper())
    local rule = T.fadedLine(f, alpha(C.goldDim, 0.6))
    rule:SetPoint("TOPLEFT", 10, -29)
    rule:SetPoint("TOPRIGHT", -10, -29)
    f.rows = {}
    return f
end

local function row(f, i)
    local r = f.rows[i]
    if r then return r end
    r = {}
    r.label = E.text(f, "regular", 12, C.muted)
    r.label:SetPoint("TOPLEFT", 14, -(PAD_TOP + (i - 1) * ROW))
    r.value = E.text(f, "display", 13, C.text)
    r.value:SetPoint("TOPRIGHT", -14, -(PAD_TOP + (i - 1) * ROW) + 1)
    r.value:SetJustifyH("RIGHT")
    f.rows[i] = r
    return r
end

function St.fill(f, list)
    for i, item in ipairs(list) do
        local r = row(f, i)
        r.label:SetText(item[1])
        r.value:SetText(item[2])
        local c = item[3] or C.text
        r.value:SetTextColor(c[1], c[2], c[3])
        r.label:Show()
        r.value:Show()
    end
    for i = #list + 1, #f.rows do
        f.rows[i].label:Hide()
        f.rows[i].value:Hide()
    end
    f:SetHeight(PAD_TOP + #list * ROW + 8)
end

-- Resistances: five coloured marks with their numbers, in one row.
function St.resistPanel(parent)
    local f = St.panel(parent, "Resistances")
    f.title:SetText("RESISTANCES")
    f.marks = {}
    local w = (A.PANEL_W - 28) / 5
    for i, s in ipairs(St.SCHOOLS) do
        local m = CreateFrame("Frame", nil, f)
        m:SetSize(w, 44)
        m:SetPoint("TOPLEFT", 14 + (i - 1) * w, -34)
        local frame = CreateFrame("Frame", nil, m)
        frame:SetSize(22, 22)
        frame:SetPoint("TOP", 0, -2)
        E.border(frame, alpha(C.goldDim, 0.7), C.inset)
        m.icon = frame:CreateTexture(nil, "ARTWORK")
        m.icon:SetPoint("TOPLEFT", 1, -1)
        m.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        St.art(m.icon, s[3], s[4])
        m.value = E.text(m, "display", 12, C.text)
        m.value:SetPoint("TOP", frame, "BOTTOM", 0, -5)
        m.value:SetJustifyH("CENTER")
        m:EnableMouse(true)
        m:SetScript("OnEnter", function(self) T.tooltip(self, s[2] .. " resistance", "Lessens " .. s[2]:lower() .. " damage taken.") end)
        m:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.marks[i] = m
    end
    f:SetHeight(90)
    return f
end

function St.fillResist(f, unit)
    for i, s in ipairs(St.SCHOOLS) do
        local _, total = call(UnitResistance, unit, s[1])
        f.marks[i].value:SetText(int(total))
    end
end

-- The pet's card -------------------------------------------------------------------------------------------
-- Name, family and level, happiness (a coloured mark, as on the pet frame), loyalty, experience.

local HAPPY = { { "Unhappy", C.red }, { "Content", C.gold }, { "Happy", GREEN } }

function St.petCard(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(A.PANEL_W)
    E.panel(f, "transparent", alpha(C.goldDim, 0.55))
    f.portrait = T.portrait(f, 46, function(tex) tex:SetTexture(134400) end)
    f.portrait:SetPoint("TOPLEFT", 14, -14)
    f.title = E.text(f, "display", 18, C.gold)
    f.title:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 12, -4)
    f.title:SetWidth(A.PANEL_W - 86)
    f.info = E.text(f, "regular", 12, C.muted)
    f.info:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -5)
    f.rule = T.fadedLine(f, alpha(C.goldDim, 0.6))
    f.rule:SetPoint("TOPLEFT", 10, -72)
    f.rule:SetPoint("TOPRIGHT", -10, -72)
    f.mood = T.dot(f, 8, GREEN)
    f.mood:SetPoint("TOPLEFT", 14, -86)
    f.moodText = E.text(f, "regular", 12, C.text)
    f.moodText:SetPoint("LEFT", f.mood, "RIGHT", 7, 0)
    f.loyalty = E.text(f, "regular", 12, C.muted)
    f.loyalty:SetPoint("TOPLEFT", 14, -104)
    f.loyalty:SetWidth(A.PANEL_W - 28)
    f.diet = E.text(f, "regular", 12, C.muted)
    f.diet:SetPoint("TOPLEFT", 14, -122)
    f.diet:SetWidth(A.PANEL_W - 28)
    f.training = E.text(f, "regular", 12, C.muted)
    f.training:SetPoint("TOPLEFT", 14, -140)
    f.xp = E.bar(f, { color = C.goldSoft, sheen = false })
    f.xp:SetHeight(4)
    f.xp:SetPoint("TOPLEFT", 14, -164)
    f.xp:SetPoint("RIGHT", -14, 0)
    f.xpText = E.text(f, "regular", 11, C.muted)
    f.xpText:SetPoint("TOPLEFT", f.xp, "BOTTOMLEFT", 0, -6)
    f:SetHeight(196)
    return f
end

function St.fillPet(f)
    local name = plain(call(UnitName, "pet"))
    f.title:SetText(name or "Your pet")
    local icon = plain(call(GetPetIcon))
    if icon then f.portrait.art:SetTexture(icon) end
    local level = n(call(UnitLevel, "pet"))
    local family = plain(call(UnitCreatureFamily, "pet"))
    local info = (level and ("Level " .. level) or "") .. (family and (" " .. family) or "")
    f.info:SetText((info:gsub("^ ", "")))
    local happy = n(call(GetPetHappiness))
    local h = happy and HAPPY[happy]
    f.mood:SetShown(h ~= nil)
    f.moodText:SetText(h and h[1] or "")
    if h then E.paint(f.mood, h[2]) end
    local loyalty = plain(call(GetPetLoyalty))
    f.loyalty:SetText(type(loyalty) == "string" and loyalty or "")
    -- What it eats (GetPetFoodTypes returns each type).
    local foods = { call(GetPetFoodTypes) }
    local eats = {}
    for _, food in ipairs(foods) do if type(plain(food)) == "string" then eats[#eats + 1] = food end end
    f.diet:SetText(#eats > 0 and ("Eats " .. table.concat(eats, ", "):lower()) or "")
    local total, spent = call(GetPetTrainingPoints)
    total, spent = n(total), n(spent)
    f.training:SetText(total and (("%d training points free"):format(math.max(0, total - (spent or 0)))) or "")
    local cur, max = call(GetPetExperience)
    cur, max = n(cur), n(max)
    if cur and max and max > 0 then
        f.xp:SetMinMaxValues(0, max)
        f.xp:SetValue(cur)
        f.xp:Show()
        f.xpText:SetText(("%d / %d experience"):format(cur, max))
    else
        f.xp:Hide()
        f.xpText:SetText("")
    end
end

-- Building and laying out ----------------------------------------------------------------------------------

function St.build(parent)
    St.left = { St.panel(parent, "attributes"), St.panel(parent, "defence") }
    St.offence = { melee = St.panel(parent, "melee"), ranged = St.panel(parent, "ranged"), spell = St.panel(parent, "spell") }
    St.resist = St.resistPanel(parent)
    St.pet = St.petCard(parent)
    St.all = { St.left[1], St.left[2], St.offence.melee, St.offence.ranged, St.offence.spell, St.resist, St.pet }
    for _, f in ipairs(St.all) do f:Hide() end
end

-- Which panels show in each margin for a mode ("doll" or "pet").
function St.columns(mode)
    if mode == "pet" then
        return { St.pet, St.left[1] }, { St.offence.melee, St.left[2], St.resist }
    end
    local _, class = call(UnitClass, "player")
    local right = {}
    for _, key in ipairs(OFFENCE[plain(class)] or { "melee" }) do right[#right + 1] = St.offence[key] end
    right[#right + 1] = St.resist
    return { St.left[1], St.left[2] }, right
end

function St.refresh(mode)
    local unit = mode == "pet" and "pet" or "player"
    St.fill(St.left[1], St.attributes(unit))
    St.fill(St.left[2], St.defence(unit))
    St.fill(St.offence.melee, St.melee(unit))
    if unit == "player" then
        St.fill(St.offence.ranged, St.ranged(unit))
        St.fill(St.offence.spell, St.spell(unit))
    end
    St.fillResist(St.resist, unit)
    if mode == "pet" then St.fillPet(St.pet) end
end

-- Stacks a margin's panels, centred on the model's middle. side: "left" or "right".
local function stack(frame, list, side, top, avail)
    local gap = 14
    local total = -gap
    for _, f in ipairs(list) do total = total + f:GetHeight() + gap end
    local y = top + math.max(0, (avail - total) / 2)
    for _, f in ipairs(list) do
        if side == "left" then
            A.place(f, "TOPLEFT", frame, "TOPLEFT", A.MARGIN, -y)
        else
            A.place(f, "TOPRIGHT", frame, "TOPRIGHT", -A.MARGIN, -y)
        end
        y = y + f:GetHeight() + gap
    end
end

-- Shows a mode's panels (drifting in from the margins), hides the rest. hideSide: a margin the
-- focus card has taken.
function St.show(frame, mode, top, avail, hideSide, arriving)
    local on = A.module.db and A.module.db.stats ~= false
    local left, right = St.columns(mode)
    St.refresh(mode)
    stack(frame, left, "left", top, avail)
    stack(frame, right, "right", top, avail)
    local want = {}
    if on then
        if hideSide ~= "left" then for i, f in ipairs(left) do want[f] = { -28, i } end end
        if hideSide ~= "right" then for i, f in ipairs(right) do want[f] = { 28, i } end end
    end
    for _, f in ipairs(St.all) do
        local w = want[f]
        if w then
            if not f:IsShown() or arriving then
                A.drift(f, "stat:" .. tostring(f), 1, { dx = w[1], delay = (arriving and 0.18 or 0.05) + w[2] * 0.07, duration = 0.5 })
            else
                A.drift(f, "stat:" .. tostring(f), 1, { duration = 0.25 })
            end
        elseif f:IsShown() then
            A.drift(f, "stat:" .. tostring(f), 0, { dx = f.rest and (f.rest[1] == "TOPLEFT" and -20 or 20) or 0, away = true, duration = 0.25 })
        end
    end
end

function St.hideAll()
    for _, f in ipairs(St.all or {}) do
        A.tweens["stat:" .. tostring(f)] = nil
        f:Hide()
    end
end

-- The floating: each shown panel bobs a few pixels on its own slow beat.
function St.float(t)
    if not A.motion() then return end
    for i, f in ipairs(St.all or {}) do
        if f:IsShown() and f.rest and not A.tweens["stat:" .. tostring(f)] then
            local r = f.rest
            f:ClearAllPoints()
            f:SetPoint(r[1], r[2], r[3], r[4], r[5] + math.sin(t * 0.55 + i * 1.7) * 2.5)
        end
    end
end

-- Pages ------------------------------------------------------------------------------------------------
-- The armory's own pages for the Reputation, Skills and Honor tabs. The character steps to the left
-- third of the stage (scene.lua's "aside" view) and the page fills the rest, in the stage's own
-- language: no boxes round rows, gold caps over faded rules, slate cards for groups.
--
-- Reputation: factions by group, each its name, its standing, and a tier track (eight marks, one per
-- standing, filled to where you are). Click a faction to watch it on the experience bar; a group's title folds it.
-- Skills: a card per group (professions, weapons, armour, languages) with a bar per skill.
-- Honor: Forever's season rank (C_MajorFactions, faction 2800) with the rank's badge, progress to the
-- next rank and the season, beside cards for the season and kills.
-- Data comes from the client calls Forever's own pages make (Camelot ReputationFrame, SkillsFrame,
-- PVPRankFrame), each guarded. The only things a click changes are the player's own: which faction
-- is watched, and which groups are folded.
-- They live in this file (not their own) so they arrived with a /reload, not a client restart.

do
local guard = ns.core.guard
local Pg = {}
A.pages = Pg

local function n(v) v = plain(v); return type(v) == "number" and v or nil end
local function big(v)
    v = n(v)
    if not v then return "–" end
    local s = tostring(math.floor(v + 0.5))
    while true do
        local r, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        s = r
        if k == 0 then break end
    end
    return s
end
Pg.big = big

-- A scrolling area: rows go in `content`; the wheel moves it.
local function scroller(parent)
    local clip = CreateFrame("Frame", nil, parent)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    clip:EnableMouseWheel(true)
    local content = CreateFrame("Frame", nil, clip)
    content:SetPoint("TOPLEFT")
    content:SetPoint("TOPRIGHT")
    content:SetHeight(1)
    clip.content, clip.offset, clip.total = content, 0, 0
    function clip:Scroll(to)
        local h = plain(self:GetHeight()) or 0
        self.offset = math.max(0, math.min(to, math.max(0, self.total - h)))
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", 0, self.offset)
        content:SetPoint("TOPRIGHT", 0, self.offset)
        if self.more then self.more:SetShown(self.offset + h < self.total - 4) end
    end
    function clip:SetTotal(total)
        self.total = total
        content:SetHeight(math.max(1, total))
        self:Scroll(self.offset)
    end
    clip:SetScript("OnMouseWheel", guard(function(self, delta) self:Scroll(self.offset - delta * 60) end))
    -- A faded foot when there's more below.
    clip.more = T.solid(parent, "OVERLAY", C.clear)
    clip.more:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT")
    clip.more:SetPoint("BOTTOMRIGHT", clip, "BOTTOMRIGHT")
    clip.more:SetHeight(36)
    T.gradient(clip.more, "VERTICAL", alpha(T.hex("05070A"), 0.9), alpha(T.hex("05070A"), 0))
    clip.more:Hide()
    return clip
end

-- A page's body: the page's own size (set by Pg.layout) under its title.
function Pg.bodySize(f)
    local w, h = plain(f:GetWidth()) or 0, plain(f:GetHeight()) or 0
    return w > 0 and w or 760, (h > 44 and h - 44) or 480
end

-- A page: a title, a line under it, and its body.
local function page(parent, title, line)
    local f = CreateFrame("Frame", nil, parent)
    f:Hide()
    f.heading = E.text(f, "display", 17, C.gold)
    f.heading:SetPoint("TOPLEFT", 0, 0)
    f.heading:SetText(title)
    f.line = E.text(f, "regular", 12, C.muted)
    f.line:SetPoint("TOPLEFT", f.heading, "BOTTOMLEFT", 0, -6)
    f.line:SetText(line)
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT", 0, -44)
    f.body:SetPoint("BOTTOMRIGHT")
    return f
end

local function caps(parent, size)
    return E.text(parent, "display", size or 10, C.goldDim)
end

-- Reputation ------------------------------------------------------------------------------------------------

local STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local STANDING_COLOR = {
    T.hex("CC2222"), T.hex("FF3A3A"), T.hex("EE6622"), T.hex("E3C64B"),
    T.hex("4FBF4A"), T.hex("33C9A0"), T.hex("3FA0FF"), T.hex("B266FF"),
}
Pg.STANDING_COLOR = STANDING_COLOR

local function standingName(r)
    return _G["FACTION_STANDING_LABEL" .. tostring(r)] or STANDING[r] or ""
end

-- Every line of the faction list: { header = true, name, index, collapsed } or a faction.
function Pg.factions()
    local out = {}
    local R = C_Reputation
    local count = n(call(R and R.GetNumFactions)) or n(call(GetNumFactions)) or 0
    for i = 1, count do
        local d = R and R.GetFactionDataByIndex and call(R.GetFactionDataByIndex, i)
        if type(d) ~= "table" and GetFactionInfo then
            local name, desc, standing, bottom, top, earned, war, _, header, collapsed, hasRep, watched, child, id = call(GetFactionInfo, i)
            if name then
                d = { name = name, description = desc, reaction = standing, currentReactionThreshold = bottom,
                    nextReactionThreshold = top, currentStanding = earned, atWarWith = war, isHeader = header,
                    isCollapsed = collapsed, isHeaderWithRep = hasRep, isWatched = watched, isChild = child, factionID = id }
            end
        end
        if type(d) == "table" and plain(d.name) then
            local e = { index = i, name = plain(d.name), description = plain(d.description), watched = plain(d.isWatched) == true,
                war = plain(d.atWarWith) == true, collapsed = plain(d.isCollapsed) == true, child = plain(d.isChild) == true }
            if plain(d.isHeader) == true and plain(d.isHeaderWithRep) ~= true then
                e.header = true
            else
                e.reaction = n(d.reaction) or 4
                local lo, hi, at = n(d.currentReactionThreshold) or 0, n(d.nextReactionThreshold) or 0, n(d.currentStanding) or 0
                e.cur, e.max = math.max(0, at - lo), math.max(0, hi - lo)
                e.groupHeader = plain(d.isHeader) == true
            end
            out[#out + 1] = e
        end
    end
    return out
end

local ROW_H, HEAD_H = 44, 30

local function factionRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(ROW_H)
    r:RegisterForClicks("LeftButtonUp")
    r.wash = T.solid(r, "BACKGROUND", C.clear, -6)
    r.wash:SetAllPoints()
    T.gradient(r.wash, "HORIZONTAL", alpha(C.gold, 0.08), alpha(C.gold, 0))
    r.wash:Hide()
    r.mark = T.solid(r, "ARTWORK", C.goldSoft)
    r.mark:SetWidth(2)
    r.mark:SetPoint("TOPLEFT", 0, -8)
    r.mark:SetPoint("BOTTOMLEFT", 0, 8)
    r.label = E.text(r, "display", 12, C.text)
    r.label:SetPoint("TOPLEFT", 10, -7)
    r.label:SetPoint("RIGHT", -96, 0)
    r.standing = E.text(r, "display", 11, C.text)
    r.standing:SetPoint("TOPRIGHT", -6, -7)
    r.standing:SetJustifyH("RIGHT")
    r.ticks = {}
    for i = 1, 8 do
        r.ticks[i] = { back = T.solid(r, "ARTWORK", alpha(C.line, 1)), fill = T.solid(r, "OVERLAY", C.text) }
    end
    r.numbers = E.text(r, "regular", 10, C.muted)
    r.numbers:SetPoint("BOTTOMRIGHT", -6, 8)
    r.numbers:SetJustifyH("RIGHT")
    r:SetScript("OnEnter", guard(function(self)
        self.wash:Show()
        local e = self.faction
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(e.name, 1, 0.82, 0)
        if e.description and e.description ~= "" then GameTooltip:AddLine(e.description, C.text[1], C.text[2], C.text[3], true) end
        GameTooltip:AddLine(e.watched and "Click to stop watching it." or "Click to watch it on your experience bar.", C.muted[1], C.muted[2], C.muted[3])
        GameTooltip:Show()
    end))
    r:SetScript("OnLeave", guard(function(self)
        self.wash:Hide()
        GameTooltip:Hide()
    end))
    r:SetScript("OnClick", guard(function(self)
        local e = self.faction
        if not e then return end
        -- The player's own choice of watched faction, as Blizzard's checkbox sets it.
        local R = C_Reputation
        if R and R.SetWatchedFactionByIndex then
            call(R.SetWatchedFactionByIndex, e.watched and 0 or e.index)
        elseif SetWatchedFactionIndex then
            call(SetWatchedFactionIndex, e.watched and 0 or e.index)
        end
        A.soon("rep", Pg.rep.refresh)
    end))
    return r
end

local function paintFaction(r, e, width)
    r.faction = e
    local c = STANDING_COLOR[e.reaction] or C.text
    r.label:SetText(e.name)
    local nc = e.war and C.red or e.groupHeader and C.gold or C.text
    r.label:SetTextColor(nc[1], nc[2], nc[3])
    r.standing:SetText(e.war and ("At war · " .. standingName(e.reaction)) or standingName(e.reaction))
    r.standing:SetTextColor(c[1], c[2], c[3])
    r.mark:SetShown(e.watched)
    -- The tier track: one mark per standing, full up to yours, yours filled as far as you've come.
    local left, gap = 10, 3
    local w = (width - left - 96 - gap * 7) / 8
    local frac = e.max > 0 and math.min(1, e.cur / e.max) or 1
    for i, t in ipairs(r.ticks) do
        t.back:ClearAllPoints()
        t.back:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", left + (i - 1) * (w + gap), 11)
        t.back:SetSize(w, 4)
        local f = i < e.reaction and 1 or i == e.reaction and frac or 0
        t.fill:ClearAllPoints()
        t.fill:SetPoint("TOPLEFT", t.back, "TOPLEFT")
        t.fill:SetSize(math.max(0.01, w * f), 4)
        t.fill:SetShown(f > 0)
        local tc = i == e.reaction and c or alpha(STANDING_COLOR[i], 0.55)
        t.fill:SetVertexColor(tc[1], tc[2], tc[3], tc[4] or 1)
    end
    r.numbers:SetText(e.max > 0 and (big(e.cur) .. " / " .. big(e.max)) or "")
end

local function headerRow(parent)
    local h = CreateFrame("Button", nil, parent)
    h:SetHeight(HEAD_H)
    h.label = caps(h, 11)
    h.label:SetPoint("BOTTOMLEFT", 8, 10)
    h.fold = E.text(h, "display", 14, C.goldSoft)
    h.fold:SetPoint("BOTTOMRIGHT", -6, 8)
    h.fold:SetJustifyH("RIGHT")
    h.rule = T.fadedLine(h, alpha(C.goldDim, 0.6))
    h.rule:SetPoint("BOTTOMLEFT", 4, 4)
    h.rule:SetPoint("BOTTOMRIGHT", -4, 4)
    h:SetScript("OnEnter", function(self) self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end)
    h:SetScript("OnLeave", function(self) self.label:SetTextColor(C.goldDim[1], C.goldDim[2], C.goldDim[3]) end)
    h:SetScript("OnClick", guard(function(self)
        local e = self.faction
        local R = C_Reputation
        if not (e and R) then return end
        call(e.collapsed and R.ExpandFactionHeader or R.CollapseFactionHeader, e.index)
        A.soon("rep", Pg.rep.refresh)
    end))
    return h
end

local rep = {}
Pg.rep = rep

function rep.build(parent)
    local f = page(parent, "Reputation", "Where you stand with the factions you've met. Click one to watch it on your experience bar.")
    rep.frame = f
    rep.scroll = scroller(f.body)
    rep.scroll:SetAllPoints()
    rep.rows, rep.heads = {}, {}
    return f
end

-- Two columns: groups flow down the first, then the second.
function rep.refresh()
    local f = rep.frame
    if not f then return end
    local list = Pg.factions()
    local width, height = Pg.bodySize(f)
    local colW = (width - 36) / 2
    local total = 0
    for _, e in ipairs(list) do total = total + (e.header and HEAD_H or ROW_H) end
    -- Balanced over two columns (one, if a single group is all there is).
    local groups = 0
    for _, e in ipairs(list) do if e.header then groups = groups + 1 end end
    local split = (groups > 1 or total > height) and total / 2 or math.huge
    local content = rep.scroll.content
    local x, y, col, ri, hi, tallest = 0, 0, 1, 0, 0, 0
    for i, e in ipairs(list) do
        local h = e.header and HEAD_H or ROW_H
        -- The second column starts at the first group title past the halfway mark: groups stay whole.
        if col == 1 and y > 0 and y + h > split and e.header then
            tallest, col, x, y = y, 2, colW + 36, 0
        end
        local r
        if e.header then
            hi = hi + 1
            r = rep.heads[hi] or headerRow(content)
            rep.heads[hi] = r
            r.faction = e
            r.label:SetText(e.name:upper())
            r.fold:SetText(e.collapsed and "+" or "–")
        else
            ri = ri + 1
            r = rep.rows[ri] or factionRow(content)
            rep.rows[ri] = r
            paintFaction(r, e, colW)
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", content, "TOPLEFT", x + (e.child and 12 or 0), -y)
        r:SetWidth(colW - (e.child and 12 or 0))
        r:Show()
        y = y + h
    end
    for i = ri + 1, #rep.rows do rep.rows[i]:Hide() end
    for i = hi + 1, #rep.heads do rep.heads[i]:Hide() end
    rep.scroll:SetTotal(math.max(tallest, y))
    f.empty = f.empty or E.text(f.body, "regular", 13, C.muted)
    f.empty:SetPoint("TOPLEFT", 0, -8)
    f.empty:SetText(#list == 0 and "You haven't met any factions yet." or "")
end

-- Skills -------------------------------------------------------------------------------------------------------
-- Professions and secondary skills as tiles (icon, name, rank title, a bar to the rank's cap, the
-- specialisation under it), weapon skills as a compact three-column grid, armour and languages as one
-- line each.

-- Skill categories (skillLineCategoryID) the page hides, as Forever's own does: class skills.
local HIDDEN = { [7] = true }
local KIND = { [11] = "professions", [9] = "secondary", [6] = "weapons", [8] = "armour", [10] = "languages" }
local KIND_TITLE = { professions = "Professions", secondary = "Secondary skills", weapons = "Weapon skills",
    armour = "Armour", languages = "Languages" }
local ICON = "Interface\\Icons\\"
-- Profession icons by skill line ID (Classic's IDs, which Forever keeps), then by name.
local SKILL_ICON = {
    [171] = "Trade_Alchemy", [164] = "Trade_BlackSmithing", [333] = "Trade_Engraving", [202] = "Trade_Engineering",
    [182] = "Spell_Nature_NatureTouchGrow", [165] = "INV_Misc_ArmorKit_17", [186] = "Trade_Mining",
    [393] = "INV_Misc_Pelt_Wolf_01", [197] = "Trade_Tailoring", [356] = "Trade_Fishing", [185] = "INV_Misc_Food_15",
    [129] = "Spell_Holy_SealOfSacrifice", [755] = "INV_Misc_Gem_01",
}
local NAME_ICON = { alchemy = 171, blacksmithing = 164, enchanting = 333, engineering = 202, herbalism = 182,
    leatherworking = 165, mining = 186, skinning = 393, tailoring = 197, fishing = 356, cooking = 185,
    ["first aid"] = 129, jewelcrafting = 755 }
-- The rank you're training towards, by its cap.
local RANK = { [75] = "Apprentice", [150] = "Journeyman", [225] = "Expert", [300] = "Artisan", [375] = "Master" }

function Pg.skillIcon(id, name)
    local file = SKILL_ICON[id or -1] or SKILL_ICON[NAME_ICON[(name or ""):lower()] or -1]
    return file and (ICON .. file) or (ICON .. "INV_Misc_QuestionMark")
end

function Pg.skills()
    local S = C_SkillInfo
    local count = n(call(S and S.GetNumSkillLines)) or n(call(GetNumSkillLines)) or 0
    local groups, group, byID = {}, nil, {}
    for i = 1, count do
        local d = S and S.GetSkillLineInfo and call(S.GetSkillLineInfo, i)
        if type(d) ~= "table" and GetSkillLineInfo then
            local name, header, expanded, rank, temp, mod, max = call(GetSkillLineInfo, i)
            if name then d = { name = name, isHeader = header, isCollapsed = not expanded, rank = rank, tempPoints = temp, modifier = mod, maxRank = max } end
        end
        if type(d) == "table" and plain(d.name) then
            local parent = n(d.parentSkillLineID) or 0
            if plain(d.isHeader) == true then
                group = nil
                if not HIDDEN[n(d.skillID) or -1] then
                    group = { name = plain(d.name), index = i, collapsed = plain(d.isCollapsed) == true, skills = {} }
                    groups[#groups + 1] = group
                end
            elseif parent ~= 0 then
                -- A skill's child line: its specialisation, when it's named apart from the skill.
                local owner = byID[parent]
                if owner and plain(d.name) ~= owner.name then owner.special = plain(d.name) end
            elseif group and not HIDDEN[n(d.skillLineCategoryID) or -1] then
                group.kind = group.kind or KIND[n(d.skillLineCategoryID) or -1]
                local skill = { id = n(d.skillID), name = plain(d.name), rank = n(d.rank) or 0, max = n(d.maxRank) or 0,
                    mod = n(d.modifier) or 0, description = plain(d.description) }
                if skill.id then byID[skill.id] = skill end
                group.skills[#group.skills + 1] = skill
            end
        end
    end
    return groups
end

local skills = {}
Pg.skills_ = skills

local function section(parent, text)
    local l = caps(parent, 10)
    l:SetText(text:upper())
    l.rule = T.fadedLine(parent, alpha(C.goldDim, 0.5))
    l.rule:SetPoint("LEFT", l, "RIGHT", 8, 0)
    l.rule:SetWidth(200)
    return l
end

local function valueText(s)
    local mod = s.mod ~= 0 and ((s.mod > 0 and " |cff1eff00+" or " |cffff5a5a") .. s.mod .. "|r") or ""
    return s.rank .. mod .. " / " .. s.max
end

local function bar(parent, color)
    local track = T.solid(parent, "ARTWORK", alpha(C.inset, 0.95))
    track:SetHeight(4)
    local fill = T.solid(parent, "OVERLAY", color)
    fill:SetPoint("TOPLEFT", track, "TOPLEFT")
    fill:SetHeight(4)
    return track, fill
end

local function tile(parent)
    local t = CreateFrame("Frame", nil, parent)
    t:SetHeight(58)
    t:EnableMouse(true)
    E.panel(t, "transparent", alpha(C.line, 0.9))
    local frame = CreateFrame("Frame", nil, t)
    frame:SetSize(36, 36)
    frame:SetPoint("LEFT", 11, 0)
    E.border(frame, alpha(C.goldDim, 0.8), C.inset)
    t.icon = frame:CreateTexture(nil, "ARTWORK")
    t.icon:SetPoint("TOPLEFT", 1, -1)
    t.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t.label = E.text(t, "display", 13, C.text)
    t.label:SetPoint("TOPLEFT", 57, -8)
    t.rank = E.text(t, "regular", 11, C.muted)
    t.rank:SetPoint("TOPLEFT", 57, -26)
    t.value = E.text(t, "display", 12, C.text)
    t.value:SetPoint("TOPRIGHT", -11, -10)
    t.value:SetJustifyH("RIGHT")
    t.track, t.fill = bar(t, C.goldSoft)
    -- Name, then the rank title, then the bar along the tile's foot.
    t.track:SetPoint("BOTTOMLEFT", 57, 9)
    t.track:SetPoint("BOTTOMRIGHT", -11, 9)
    t:SetScript("OnEnter", function(self)
        local sk = self.skill
        if sk and sk.description and sk.description ~= "" then T.tooltip(self, sk.name, sk.description) end
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return t
end

local function fillTile(t, sk, width)
    t.skill = sk
    t:SetWidth(width)
    t.icon:SetTexture(Pg.skillIcon(sk.id, sk.name))
    t.label:SetText(sk.name)
    local rank = RANK[sk.max]
    local line = {}
    if rank then line[#line + 1] = rank end
    if sk.special then line[#line + 1] = "|cffc9a24b" .. sk.special .. "|r" end
    t.rank:SetText(table.concat(line, "  ·  "))
    t.value:SetText(valueText(sk))
    local w = width - 11 - 36 - 10 - 11
    t.fill:SetWidth(math.max(0.01, w * (sk.max > 0 and math.min(1, sk.rank / sk.max) or 0)))
    t.fill:SetShown(sk.rank > 0)
end

local function cell(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(28)
    c:EnableMouse(true)
    c.label = E.text(c, "regular", 12, C.text)
    c.label:SetPoint("TOPLEFT", 0, -2)
    c.value = E.text(c, "display", 11, C.muted)
    c.value:SetPoint("TOPRIGHT", 0, -2)
    c.value:SetJustifyH("RIGHT")
    c.track, c.fill = bar(c, T.hex("8C9AAE"))
    c.track:SetPoint("TOPLEFT", 0, -19)
    c.track:SetPoint("TOPRIGHT", 0, -19)
    c.track:SetHeight(3)
    c.fill:SetHeight(3)
    return c
end

function skills.build(parent)
    local f = page(parent, "Skills", "Your professions, weapons, armour and languages.")
    skills.frame = f
    skills.scroll = scroller(f.body)
    skills.scroll:SetAllPoints()
    local content = skills.scroll.content
    skills.heads, skills.tiles, skills.cells, skills.lines = {}, {}, {}, {}
    for _, kind in ipairs({ "professions", "secondary", "weapons", "armour", "languages" }) do
        skills.heads[kind] = section(content, KIND_TITLE[kind])
    end
    return f
end

function skills.refresh()
    local f = skills.frame
    if not f then return end
    local byKind, other = {}, {}
    for _, g in ipairs(Pg.skills()) do
        if g.kind and not byKind[g.kind] then byKind[g.kind] = g else other[#other + 1] = g end
    end
    local width = Pg.bodySize(f)
    local content = skills.scroll.content
    local y, ti, ci, li = 8, 0, 0, 0
    local function head(kind)
        local h = skills.heads[kind]
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        h.rule:SetWidth(math.max(20, width - (plain(h:GetStringWidth()) or 80) - 12))
        h:Show()
        h.rule:Show()
        y = y + 20
    end
    for kind, h in pairs(skills.heads) do
        h:Hide()
        h.rule:Hide()
    end
    -- Professions and secondary skills: tiles, three to a row.
    for _, kind in ipairs({ "professions", "secondary" }) do
        local g = byKind[kind]
        if g and #g.skills > 0 then
            head(kind)
            local cols, gap = 3, 10
            local tw = (width - gap * (cols - 1)) / cols
            for i, sk in ipairs(g.skills) do
                ti = ti + 1
                local t = skills.tiles[ti] or tile(content)
                skills.tiles[ti] = t
                fillTile(t, sk, tw)
                local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", content, "TOPLEFT", col * (tw + gap), -(y + row * 66))
                t:Show()
            end
            y = y + math.ceil(#g.skills / cols) * 66 + 8
        end
    end
    -- Weapon skills: three columns of name, value and a thin bar.
    local weapons = byKind.weapons
    if weapons and #weapons.skills > 0 then
        head("weapons")
        local cols, gap = 3, 22
        local cw = (width - gap * (cols - 1)) / cols
        for i, sk in ipairs(weapons.skills) do
            ci = ci + 1
            local c = skills.cells[ci] or cell(content)
            skills.cells[ci] = c
            c:SetWidth(cw)
            c.label:SetText(sk.name)
            c.value:SetText(valueText(sk))
            c.fill:SetWidth(math.max(0.01, cw * (sk.max > 0 and math.min(1, sk.rank / sk.max) or 0)))
            c.fill:SetShown(sk.rank > 0)
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", content, "TOPLEFT", col * (cw + gap), -(y + row * 30))
            c:Show()
        end
        y = y + math.ceil(#weapons.skills / cols) * 30 + 8
    end
    -- Armour and languages: one line each.
    for _, kind in ipairs({ "armour", "languages" }) do
        local g = byKind[kind]
        if g and #g.skills > 0 then
            head(kind)
            li = li + 1
            local l = skills.lines[li] or E.text(content, "regular", 12, C.text)
            skills.lines[li] = l
            local names = {}
            for _, sk in ipairs(g.skills) do names[#names + 1] = (sk.name:gsub("^Language: ", "")) end
            l:SetWidth(width)
            l:SetWordWrap(true)
            l:SetJustifyH("LEFT")
            l:ClearAllPoints()
            l:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            l:SetText(table.concat(names, "  ·  "))
            l:Show()
            y = y + 26
        end
    end
    for i = ti + 1, #skills.tiles do skills.tiles[i]:Hide() end
    for i = ci + 1, #skills.cells do skills.cells[i]:Hide() end
    for i = li + 1, #skills.lines do skills.lines[i]:Hide() end
    skills.scroll:SetTotal(y)
end

-- Honor ----------------------------------------------------------------------------------------------------------

local PVP_FACTION = 2800

function Pg.honor()
    local info = call(C_MajorFactions and C_MajorFactions.GetMajorFactionProgressionInfo, PVP_FACTION)
    local h = { faction = plain(call(UnitFactionGroup, "player")) }
    if type(info) == "table" then
        h.rank = n(info.renownLevel) or 0
        h.points, h.next = n(info.renownReputationEarned) or 0, n(info.renownLevelThreshold) or 0
        h.max, h.weekCap = n(info.maxLevel), n(info.currentWeekProgressiveMaxLevel)
    else
        local rank = n(call(UnitPVPRank, "player"))
        h.rank = rank and rank >= 5 and rank - 4 or 0
    end
    h.season = n(call(GetCurrentArenaSeason))
    h.left = n(call(C_SeasonInfo and C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd))
    local hk, dk, highest = call(GetPVPLifetimeStats)
    h.hk, h.dk, h.highest = n(hk), n(dk), n(highest)
    local todayHK, todayHonor = call(GetPVPSessionStats)
    h.todayHK, h.todayHonor = n(todayHK), n(todayHonor)
    return h
end

-- "Sergeant": the rank's title for the player's faction and sex, as Forever's page names it.
function Pg.rankTitle(rank)
    if not rank or rank <= 0 then return _G.PVP_RANK_0_NAME or "Unranked" end
    local base = Enum and Enum.PvPRanks and Enum.PvPRanks.Rank_1
    local faction = plain(call(UnitFactionGroup, "player")) == "Alliance" and 1 or 0
    if base and GetText then
        local t = plain(call(GetText, "PVP_RANK_" .. tostring(base + rank - 1) .. "_" .. faction, plain(call(UnitSex, "player"))))
        if type(t) == "string" and t ~= "" then return t end
    end
    return "Rank " .. rank
end

local function days(sec)
    if not sec or sec <= 0 then return nil end
    local d = math.floor(sec / 86400)
    if d >= 1 then return d == 1 and "1 day left" or (d .. " days left") end
    local h = math.max(1, math.floor(sec / 3600))
    return h == 1 and "1 hour left" or (h .. " hours left")
end

local honor = {}
Pg.honor_ = honor

function honor.build(parent)
    local f = page(parent, "Honor", "Your rank this season, and what it takes to climb.")
    honor.frame = f
    local hero = CreateFrame("Frame", nil, f.body)
    hero:SetPoint("TOPLEFT", 0, -4)
    hero:SetPoint("TOPRIGHT", 0, -4)
    hero:SetHeight(116)
    honor.hero = hero
    hero.glow = hero:CreateTexture(nil, "BACKGROUND", nil, -8)
    hero.glow:SetTexture(A.MEDIA .. "glow.tga")
    hero.glow:SetSize(190, 190)
    hero.ring = hero:CreateTexture(nil, "BORDER")
    hero.ring:SetTexture(T.RING)
    hero.ring:SetSize(104, 104)
    hero.ring:SetPoint("LEFT", 4, 0)
    hero.glow:SetPoint("CENTER", hero.ring, "CENTER")
    E.paint(hero.ring, alpha(C.goldSoft, 0.9))
    hero.disc = T.dot(hero, 100, C.inset, "BACKGROUND")
    hero.disc:SetPoint("CENTER", hero.ring, "CENTER")
    hero.badge = hero:CreateTexture(nil, "ARTWORK")
    hero.badge:SetSize(76, 76)
    hero.badge:SetPoint("CENTER", hero.ring, "CENTER")
    hero.rank = E.text(hero, "display", 21, C.gold)
    hero.rank:SetPoint("TOPLEFT", hero.ring, "TOPRIGHT", 20, -12)
    hero.sub = E.text(hero, "regular", 12, C.muted)
    hero.sub:SetPoint("TOPLEFT", hero.rank, "BOTTOMLEFT", 0, -6)
    hero.bar = E.bar(hero, { color = C.goldSoft, sheen = false })
    hero.bar:SetSize(240, 5)
    hero.bar:SetPoint("TOPLEFT", hero.sub, "BOTTOMLEFT", 0, -12)
    hero.progress = E.text(hero, "display", 12, C.text)
    hero.progress:SetPoint("LEFT", hero.bar, "RIGHT", 12, 0)
    hero.season = E.text(hero, "regular", 12, C.muted)
    hero.season:SetPoint("TOPLEFT", hero.bar, "BOTTOMLEFT", 0, -10)
    honor.cards = { season = St.panel(f.body, "This season"), kills = St.panel(f.body, "Kills") }
    honor.cards.season.title:SetText("THIS SEASON")
    honor.cards.kills.title:SetText("KILLS")
    honor.cards.season:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 0, -16)
    honor.cards.kills:SetPoint("TOPLEFT", honor.cards.season, "TOPRIGHT", 16, 0)
    return f
end

local function badge(tex, h)
    local atlas = h.rank > 0 and ("UI-Character-Info-Honor-Icon-" .. h.rank)
        or ("UI-Character-Info-Honor-Icon-" .. (h.faction == "Horde" and "Horde" or "Alliance"))
    -- Forever's rank badges (and the faction's, unranked); the honor icon where the atlas is missing.
    local known = C_Texture and C_Texture.GetAtlasInfo and call(C_Texture.GetAtlasInfo, atlas)
    if known and tex.SetAtlas and pcall(tex.SetAtlas, tex, atlas) then return end
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetTexture(h.faction == "Horde" and "Interface\\ICONS\\INV_SideTab_Honor_Horde_c60" or "Interface\\ICONS\\INV_SideTab_Honor_Alliance_c60")
end

function honor.refresh()
    local hero = honor.hero
    if not hero then return end
    local h = Pg.honor()
    -- The cards share the page's width, side by side, so it fits any stage.
    local width = Pg.bodySize(honor.frame)
    for _, c in pairs(honor.cards) do c:SetWidth(math.floor((width - 16) / 2)) end
    badge(hero.badge, h)
    E.paint(hero.glow, alpha(h.faction == "Horde" and T.hex("D8432F") or T.hex("4A86E8"), 0.25))
    hero.rank:SetText(Pg.rankTitle(h.rank))
    hero.sub:SetText(h.rank > 0 and ("Rank " .. h.rank .. (h.max and (" of " .. h.max) or "")) or "Win battlegrounds and fight the other faction to rank up.")
    local next = h.next or 0
    hero.bar:SetShown(next > 0)
    hero.progress:SetShown(next > 0)
    if next > 0 then
        hero.bar:SetMinMaxValues(0, next)
        hero.bar:SetValue(math.min(h.points or 0, next))
        hero.progress:SetText(big(h.points) .. " / " .. big(next) .. " to the next rank")
    end
    local season = {}
    if h.season and h.season > 0 then season[#season + 1] = "Season " .. h.season end
    if days(h.left) then season[#season + 1] = days(h.left) end
    hero.season:SetText(table.concat(season, "  ·  "))

    St.fill(honor.cards.season, {
        { "Rank", h.rank > 0 and tostring(h.rank) or "–" },
        { "Rank points", big(h.points) },
        { "Highest rank this week", h.weekCap and tostring(h.weekCap) or "–" },
        { "Highest rank this season", h.max and tostring(h.max) or "–" },
    })
    St.fill(honor.cards.kills, {
        { "Honourable kills today", big(h.todayHK) },
        { "Honour today", big(h.todayHonor) },
        { "Honourable kills", big(h.hk) },
        { "Dishonourable kills", big(h.dk), (h.dk or 0) > 0 and C.red or nil },
    })
end

-- Pages -----------------------------------------------------------------------------------------------------------

Pg.list = { rep = rep, skills = skills, honor = honor }

function Pg.build(parent)
    for _, p in pairs(Pg.list) do p.build(parent) end
end

-- Places every page in the stage's right two thirds.
function Pg.layout(parent, w, h, top, bottom)
    local left = math.floor(w * 0.37)
    for _, p in pairs(Pg.list) do
        local f = p.frame
        A.place(f, "TOPLEFT", parent, "TOPLEFT", left, -(top + 6))
        f:SetSize(w - left - A.MARGIN, h - top - bottom - 6)
    end
end

-- Shows one page (or none), drifting it in from the right.
function Pg.show(key)
    for k, p in pairs(Pg.list) do
        local f = p.frame
        if k == key then
            p.refresh()
            if not f:IsShown() then A.drift(f, "page", 1, { dx = 30, duration = 0.4, delay = 0.08 }) end
        elseif f:IsShown() then
            A.tweens["page:" .. k] = nil
            f:Hide()
        end
    end
end

function Pg.refresh(key)
    local p = Pg.list[key]
    if p and p.frame and p.frame:IsShown() then p.refresh() end
end

end
