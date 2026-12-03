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

local ROW, PAD_TOP = 21, 38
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
St.SCHOOLS = {
    { 6, "Arcane", T.hex("C8A2FF") }, { 2, "Fire", T.hex("FF7A3C") }, { 4, "Frost", T.hex("7CC8FF") },
    { 3, "Nature", T.hex("6CD86A") }, { 5, "Shadow", T.hex("A884D8") },
}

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
        m:SetSize(w, 34)
        m:SetPoint("TOPLEFT", 14 + (i - 1) * w, -36)
        m.dot = T.dot(m, 10, s[3])
        m.dot:SetPoint("TOP", 0, -2)
        m.value = E.text(m, "display", 13, C.text)
        m.value:SetPoint("TOP", m.dot, "BOTTOM", 0, -4)
        m.value:SetJustifyH("CENTER")
        m:EnableMouse(true)
        m:SetScript("OnEnter", function(self) T.tooltip(self, s[2] .. " resistance", "Lessens " .. s[2]:lower() .. " damage taken.") end)
        m:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.marks[i] = m
    end
    f:SetHeight(84)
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
    f.title = E.text(f, "display", 20, C.gold)
    f.title:SetPoint("TOPLEFT", 14, -14)
    f.title:SetWidth(A.PANEL_W - 28)
    f.info = E.text(f, "regular", 12, C.muted)
    f.info:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
    f.mood = T.dot(f, 8, GREEN)
    f.mood:SetPoint("TOPLEFT", f.info, "BOTTOMLEFT", 0, -9)
    f.moodText = E.text(f, "regular", 12, C.text)
    f.moodText:SetPoint("LEFT", f.mood, "RIGHT", 6, 0)
    f.loyalty = E.text(f, "regular", 12, C.muted)
    f.loyalty:SetPoint("TOPLEFT", f.mood, "BOTTOMLEFT", 0, -8)
    f.xp = E.bar(f, { color = C.goldSoft, sheen = false })
    f.xp:SetHeight(4)
    f.xp:SetPoint("TOPLEFT", f.loyalty, "BOTTOMLEFT", 0, -10)
    f.xp:SetPoint("RIGHT", -14, 0)
    f.xpText = E.text(f, "regular", 11, C.muted)
    f.xpText:SetPoint("TOPLEFT", f.xp, "BOTTOMLEFT", 0, -5)
    f:SetHeight(150)
    return f
end

function St.fillPet(f)
    local name = plain(call(UnitName, "pet"))
    f.title:SetText(name or "Your pet")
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
