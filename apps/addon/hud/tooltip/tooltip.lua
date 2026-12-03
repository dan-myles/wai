-- Tooltips in wai's style: a neutral slate panel with a hairline border (an item's quality colour on
-- its border), a slim health bar flush inside the bottom edge of unit tooltips, and tidied unit lines:
-- the name in its class or reaction colour, <guild>, "Level 35 Night Elf Druid" with the level in its
-- difficulty colour, who they target (only when it's someone else), and Blizzard's redundant class,
-- faction and PvP lines hidden. Items get their icon beside the name and the item level on the right.
--
-- Only tooltips skinned here are touched: TooltipDataProcessor post-calls fire for every tooltip,
-- including other addons' hidden scanning tooltips, which must keep Blizzard's lines. We rewrite or
-- hide Blizzard's own lines in place and only ever append after the rest, so lines other addons add
-- (and the gear part's upgrade lines, hud/gear) stay as they are.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local NAMES = {
    "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "ItemRefShoppingTooltip1",
    "ItemRefShoppingTooltip2", "EmbeddedItemTooltip", "WorldMapTooltip", "WorldMapCompareTooltip1", "WorldMapCompareTooltip2",
}

local M = E.module("tooltip", {
    label = "Tooltips",
    order = 60,
    defaults = {
        anchor = "mover",
        cursorOOC = false,
        hideCombat = "none",
        tint = true,
        healthBar = true,
        healthHeight = 3,
        header = 13,
        text = 12,
        small = 11,
        targeting = true,
        guildRank = false,
        hidePvP = true,
        itemIcon = true,
        itemLevel = true,
        itemID = false,
        spellID = false,
    },
    options = {
        { title = "Position", rows = {
            { key = "anchor", type = "select", values = { { "mover", "Fixed spot" }, { "cursor", "At the cursor" } }, label = "Anchor", hint = "Where tooltips for the world and unit frames appear. Move the fixed spot in edit mode." },
            { key = "cursorOOC", type = "toggle", label = "Cursor only out of combat", hint = "In combat, cursor tooltips go to the fixed spot so they don't cover the fight." },
            { key = "hideCombat", type = "select", values = { { "none", "Never" }, { "units", "Unit tooltips" }, { "all", "All tooltips" } }, label = "Hide in combat" },
        } },
        { title = "Look", rows = {
            { key = "tint", type = "toggle", label = "Quality border on items", hint = "Item tooltips take the item's quality colour on their border." },
            { key = "healthBar", type = "toggle", label = "Health bar", hint = "A slim bar along the bottom of unit tooltips." },
            { key = "healthHeight", type = "range", min = 2, max = 8, step = 1, label = "Health bar height" },
            { key = "header", type = "range", min = 10, max = 20, step = 1, label = "Title size" },
            { key = "text", type = "range", min = 9, max = 18, step = 1, label = "Text size" },
            { key = "small", type = "range", min = 8, max = 16, step = 1, label = "Small text size" },
        } },
        { title = "Units", rows = {
            { key = "targeting", type = "toggle", label = "Who they're targeting", hint = "Adds \"Targeting name\" when it's someone else, \"Targeting you\" in red from enemies." },
            { key = "guildRank", type = "toggle", label = "Guild rank", hint = "Show the rank beside the guild name." },
            { key = "hidePvP", type = "toggle", label = "Hide PvP and faction lines" },
        } },
        { title = "Items and spells", rows = {
            { key = "itemIcon", type = "toggle", label = "Item icon", hint = "The item's icon beside its name." },
            { key = "itemLevel", type = "toggle", label = "Item level", hint = "Beside the name, on gear that doesn't already show it." },
            { key = "itemID", type = "toggle", label = "Item ID" },
            { key = "spellID", type = "toggle", label = "Spell ID", hint = "On spells and auras." },
        } },
    },
})

local GUILD = T.hex("7FD08A")
local CLASSIFICATION = {
    elite = _G.ELITE or "Elite", rareelite = "Rare Elite", rare = "Rare", worldboss = _G.BOSS or "Boss",
}
-- WoW's own difficulty colours (QuestDifficultyColors), in case the client's table is missing.
local DIFFICULTY = {
    impossible = { 1, 0.1, 0.1 }, verydifficult = { 1, 0.5, 0.25 }, difficult = { 1, 0.82, 0 },
    standard = { 0.25, 0.75, 0.25 }, trivial = { 0.5, 0.5, 0.5 },
}

-- Secret first: even comparing a secret with nil can throw.
local function usable(v)
    if issecretvalue and issecretvalue(v) then return false end
    return v ~= nil
end

local function plain(v)
    if usable(v) then return v end
end

-- An API's first three results with secrets turned into nil (false stays false); nil if it throws.
local function safe(fn, ...)
    if not fn then return end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return end
    return plain(a), plain(b), plain(c)
end

local function hex(c)
    return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

local function line(tt, i, side)
    local name = tt:GetName()
    return name and _G[name .. (side or "TextLeft") .. i]
end

local function textOf(fs)
    local s = fs and fs:GetText()
    if usable(s) and type(s) == "string" then return s end
end

-- A line's words without colour codes, textures or a trailing "(Player)": what to compare against.
local function bare(s)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return (s:gsub("%s*%(.-%)%s*$", ""):match("^%s*(.-)%s*$"))
end

local function mutable(tt)
    if not (tt and tt.waiSkin) then return false end
    if tt.IsForbidden and tt:IsForbidden() then return false end
    return true
end

local function drop(fs)
    fs:SetText("")
    fs:Hide()
end

-- Skin ------------------------------------------------------------------------------------------------

local function nineSlice(tt)
    local n = tt.NineSlice
    if type(n) == "table" and n.SetAlpha then n:SetAlpha(0) end
end

local function resetBorder(tt)
    if tt.waiBorder then tt.waiBorder:SetBorder(C.line) end
end

local function hideInCombat(tt, units)
    local mode = M.db.hideCombat
    if mode == "none" or (mode == "units" and not units) then return false end
    if not InCombatLockdown() then return false end
    tt:Hide()
    return true
end

local unpad

local function skin(tt)
    if not tt or tt.waiSkin or (tt.IsForbidden and tt:IsForbidden()) then return end
    tt.waiSkin = true
    nineSlice(tt)
    if tt.SetBackdrop then pcall(tt.SetBackdrop, tt, nil) end
    E.shadow(tt)
    tt.waiBorder = E.border(tt, C.line)
    -- A quiet depth: the slate lifts a touch toward the top (VERTICAL runs bottom to top).
    local fill = tt:CreateTexture(nil, "BACKGROUND", nil, -7)
    fill:SetTexture(T.SOLID)
    fill:SetAllPoints()
    T.gradient(fill, "VERTICAL", T.alpha(C.bg, 0.96), T.alpha(C.panel, 0.96))
    tt.waiFill = fill
    -- Blizzard re-applies the NineSlice layout as tooltips change style.
    tt:HookScript("OnShow", ns.core.guard(function(self)
        nineSlice(self)
        if self == GameTooltip then hideInCombat(self, false) end
    end))
    tt:HookScript("OnHide", resetBorder)
    pcall(tt.HookScript, tt, "OnTooltipCleared", ns.core.guard(function(self)
        resetBorder(self)
        self.waiUnit, self.waiLevelSeen = nil, nil
        if self == GameTooltip then unpad() end
    end))
end
M.skin = skin

local function fonts()
    local db = M.db
    local function set(obj, size, header)
        if type(obj) ~= "table" or not obj.SetFont then return end
        local path, _, flags = obj:GetFont()
        -- STANDARD_TEXT_FONT is Friz on Latin clients and the right font everywhere else.
        obj:SetFont(header and STANDARD_TEXT_FONT or path or STANDARD_TEXT_FONT, size, flags or "")
        if obj.SetShadowOffset then
            obj:SetShadowOffset(1, -1)
            obj:SetShadowColor(0, 0, 0, 0.9)
        end
    end
    set(_G.GameTooltipHeaderText, db.header, true)
    set(_G.GameTooltipText, db.text)
    set(_G.Tooltip_Med, db.text)
    set(_G.GameTooltipTextSmall, db.small)
    set(_G.Tooltip_Small, db.small)
end

-- Health bar --------------------------------------------------------------------------------------------
-- Blizzard's GameTooltipStatusBar, laid flush along the inside of the bottom edge. The tooltip grows by
-- the bar's height and a little air (SetPadding) while it shows, so the bar never sits on text. Its value is secret on
-- Forever and is never read: Blizzard sets it, we only colour and place it.

local padded = false

local function pad()
    local bar = M.bar
    if not (bar and GameTooltip.SetPadding) then return end
    padded = true
    pcall(GameTooltip.SetPadding, GameTooltip, 0, M.db.healthHeight + 3)
end

function unpad()
    if not padded then return end
    padded = false
    if GameTooltip.SetPadding then pcall(GameTooltip.SetPadding, GameTooltip, 0, 0) end
end

local function placeBar()
    local bar = M.bar
    if not bar then return end
    local p = T.px()
    bar:ClearAllPoints()
    if GameTooltip.SetPadding then
        bar:SetPoint("BOTTOMLEFT", GameTooltip, "BOTTOMLEFT", p, p)
        bar:SetPoint("BOTTOMRIGHT", GameTooltip, "BOTTOMRIGHT", -p, p)
    else
        -- No padding on this client: hang it flush under the border instead.
        bar:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 0, p)
        bar:SetPoint("TOPRIGHT", GameTooltip, "BOTTOMRIGHT", 0, p)
    end
    bar:SetHeight(M.db.healthHeight)
end

local function healthBar()
    local bar = _G.GameTooltipStatusBar
    if not bar then return end
    M.bar = bar
    if not bar.waiStyled then
        bar.waiStyled = true
        bar:SetStatusBarTexture(E.media.bar)
        bar.waiBack = T.solid(bar, "BACKGROUND", T.alpha(C.inset, 0.95), -8)
        bar.waiBack:SetAllPoints()
        -- A hairline over the bar parts it from the text like a divider.
        bar.waiTop = T.solid(bar, "OVERLAY", C.line, 2)
        bar.waiTop:SetPoint("BOTTOMLEFT", bar, "TOPLEFT")
        bar.waiTop:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT")
        bar.waiTop:SetHeight(T.px())
        -- Blizzard recolours by health on every change; the value itself (secret) is never read.
        bar:HookScript("OnValueChanged", function(self)
            local c = self.waiColor
            if c then self:SetStatusBarColor(c[1], c[2], c[3]) end
        end)
        -- Blizzard shows and hides the bar as tooltips change: the padding follows it.
        bar:HookScript("OnShow", ns.core.guard(function(self)
            if GameTooltip.waiUnit and M.db.healthBar then pad() end
        end))
        bar:HookScript("OnHide", ns.core.guard(unpad))
    end
    placeBar()
    bar:SetAlpha(M.db.healthBar and 1 or 0)
    if not M.db.healthBar then unpad() end
end

-- Units -----------------------------------------------------------------------------------------------

-- The tooltip's unit token, unless the client keeps its identity secret.
local function unitOf(tt)
    if not tt.GetUnit then return end
    local ok, _, unit = pcall(tt.GetUnit, tt)
    if not ok or not usable(unit) or type(unit) ~= "string" then return end
    if C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret then
        local secret = C_Secrets.ShouldUnitIdentityBeSecret(unit)
        if not usable(secret) or secret then return end
    end
    return unit
end

-- Class colour for players, reaction for everything else; nil when the client won't say.
local function colorOf(unit)
    if safe(UnitIsPlayer, unit) then
        local _, class = safe(UnitClass, unit)
        return class and E.classColor(class) or nil
    end
    if safe(UnitIsTapDenied, unit) then return E.colors.tapped end
    local reaction = safe(UnitReaction, unit, "player")
    if reaction and E.colors.reaction[reaction] then return E.colors.reaction[reaction] end
    local hostile = safe(UnitCanAttack, "player", unit)
    if hostile ~= nil then return hostile and E.colors.reaction[2] or E.colors.reaction[5] end
end
M.colorOf = colorOf

-- Levels below this many under yours are grey (GetQuestGreenRange, else the Classic-era rule).
local function greenRange(me)
    local n = safe(GetQuestGreenRange)
    if type(n) == "number" then return n end
    if me <= 5 then return 5 elseif me <= 39 then return math.floor(me / 10) + 5 elseif me <= 59 then return math.floor(me / 5) + 1 end
    return 9
end

-- Worked out here from both levels rather than asked of the client, whose helpers changed shape
-- between engines.
local function difficulty(level)
    local colors = type(QuestDifficultyColors) == "table" and QuestDifficultyColors or {}
    local function pick(key)
        local c = colors[key]
        if type(c) == "table" and usable(c.r) then return { c.r, c.g, c.b } end
        return DIFFICULTY[key]
    end
    if level < 0 then return pick("impossible") end
    local me = safe(UnitLevel, "player")
    if type(me) ~= "number" then return C.text end
    local d = level - me
    if d >= 5 then return pick("impossible") end
    if d >= 3 then return pick("verydifficult") end
    if d >= -2 then return pick("difficult") end
    if -d <= greenRange(me) then return pick("standard") end
    return pick("trivial")
end
M.difficulty = difficulty

-- "Level 35 Elite Humanoid" / "Level 34 Night Elf Hunter": the level in its difficulty colour, the
-- rest in body text.
local function levelText(unit)
    local level = safe(UnitLevel, unit)
    if type(level) ~= "number" then return end
    local lead = hex(difficulty(level)) .. (_G.LEVEL or "Level") .. " " .. (level > 0 and tostring(level) or "??") .. "|r"
    local parts = { lead }
    if safe(UnitIsPlayer, unit) then
        parts[#parts + 1] = safe(UnitRace, unit)
        parts[#parts + 1] = (safe(UnitClass, unit))
    else
        local kind = safe(UnitClassification, unit)
        if kind and CLASSIFICATION[kind] then parts[#parts + 1] = hex(C.goldSoft) .. CLASSIFICATION[kind] .. "|r" end
        parts[#parts + 1] = safe(UnitCreatureType, unit)
    end
    return table.concat(parts, " ")
end
M.levelText = levelText

-- Blizzard's line under the level that only repeats the class ("Druid", or a spec and the class).
local function classLine(text, className)
    if not className then return false end
    if text == className then return true end
    local tail = " " .. className
    return #text > #tail and text:sub(-#tail) == tail and select(2, text:gsub("%S+", "")) <= 3
end

local function targetLine(tt, unit)
    local target = unit .. "target"
    if not safe(UnitExists, target) then return end
    -- Targeting themselves (or nothing we can name) says nothing worth a line.
    if safe(UnitIsUnit, target, unit) then return end
    if safe(UnitIsUnit, target, "player") then
        local c = safe(UnitCanAttack, "player", unit) and C.red or C.goldSoft
        tt:AddLine("Targeting you", c[1], c[2], c[3])
        return
    end
    local who = safe(UnitName, target)
    if type(who) ~= "string" then return end
    local c = colorOf(target) or C.text
    tt:AddLine("Targeting " .. hex(c) .. who .. "|r", C.muted[1], C.muted[2], C.muted[3])
end

-- A line of Blizzard's that says nothing new: the class again under the level line, or (with the
-- option on) the faction and PvP lines. `afterLevel`: the level line has been seen.
local function trash(unit, text, afterLevel)
    if afterLevel and safe(UnitIsPlayer, unit) and classLine(text, (safe(UnitClass, unit))) then return true end
    if not M.db.hidePvP then return false end
    local faction, factionName = safe(UnitFactionGroup, unit)
    return text == (_G.PVP or "PvP") or text == faction or text == factionName
end

local function isLevel(text)
    return text:find(_G.LEVEL or "Level", 1, true) == 1
end

-- Line pre-call: returning true keeps Blizzard from adding the line at all. Hiding a line after the
-- fact leaves an empty row in the tooltip, so this is the way that doesn't; unitLines still hides
-- what gets through (a client without pre-calls, a line seen before its unit was known).
local function onLine(tt, data)
    if not (mutable(tt) and type(data) == "table") then return false end
    local raw = data.leftText
    if not (usable(raw) and type(raw) == "string") then return false end
    local unit = unitOf(tt)
    if not unit then return false end
    local text = bare(raw)
    if text == "" then return false end
    if isLevel(text) then
        tt.waiLevelSeen = true
        return false
    end
    return trash(unit, text, tt.waiLevelSeen) and true or false
end
M.onLine = onLine

local function unitLines(tt, unit)
    local db = M.db
    local color = colorOf(unit)
    local name = line(tt, 1)
    if name and color then name:SetTextColor(color[1], color[2], color[3]) end

    local player = safe(UnitIsPlayer, unit)
    local guild, rank = nil, nil
    if player then guild, rank = safe(GetGuildInfo, unit) end
    local guildDone, levelDone = false, false
    for i = 2, tt:NumLines() do
        local fs = line(tt, i)
        local raw = textOf(fs) -- secret lines are skipped, never compared
        local text = raw and bare(raw)
        if text and text ~= "" then
            if not levelDone and isLevel(text) then
                levelDone = true
                local s = levelText(unit)
                if s then
                    fs:SetText(s)
                    fs:SetTextColor(C.text[1], C.text[2], C.text[3])
                end
            elseif guild and not guildDone and (text == guild or text == "<" .. guild .. ">" or text:find(guild, 1, true)) then
                guildDone = true
                fs:SetText("<" .. guild .. ">" .. (db.guildRank and rank and ("  " .. hex(C.muted) .. rank .. "|r") or ""))
                fs:SetTextColor(GUILD[1], GUILD[2], GUILD[3])
            elseif trash(unit, text, levelDone) then
                drop(fs)
            end
        end
    end

    if db.targeting then targetLine(tt, unit) end

    local bar = M.bar
    if bar and tt == GameTooltip then
        tt.waiUnit = true
        placeBar()
        bar.waiColor = E.colors.health
        bar:SetStatusBarColor(bar.waiColor[1], bar.waiColor[2], bar.waiColor[3])
        if db.healthBar and bar:IsShown() then pad() end
    end
end

local function onUnit(tt)
    if not mutable(tt) then return end
    if hideInCombat(tt, true) then return end
    local unit = unitOf(tt)
    if unit then unitLines(tt, unit) end
end

-- Items and spells ---------------------------------------------------------------------------------------

local function idLine(tt, label, id)
    tt:AddDoubleLine(label, tostring(id), C.muted[1], C.muted[2], C.muted[3], C.text[1], C.text[2], C.text[3])
end

local function quality(item)
    local q = safe(C_Item and C_Item.GetItemQualityByID, item)
    if q then return q end
    return select(3, safe(GetItemInfo, item))
end

local function qualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c and usable(c.r) then return { c.r, c.g, c.b } end
    local r, g, b = safe(C_Item and C_Item.GetItemQualityColor, q)
    if r then return { r, g, b } end
end

local function shows(tt, prefix)
    for i = 2, tt:NumLines() do
        local text = textOf(line(tt, i))
        if text and bare(text):find(prefix, 1, true) == 1 then return true end
    end
    return false
end

-- The line holding the item's name: the first, or the second under a comparison's
-- "Currently Equipped" header.
local function nameLine(tt, name)
    for i = 1, math.min(2, tt:NumLines()) do
        local fs = line(tt, i)
        local text = textOf(fs)
        if text and (not name or bare(text) == name) then return fs, i end
    end
end

local function onItem(tt, data)
    if not mutable(tt) then return end
    if hideInCombat(tt, false) then return end
    local db = M.db
    local id = data and usable(data.id) and data.id or nil
    local name, link
    if tt.GetItem then
        local n, l, i = safe(tt.GetItem, tt)
        name, link, id = n, l, id or i
    end
    local item = link or id
    if not item then return end
    local q = quality(item)
    if db.tint and q and q >= 2 then
        local c = qualityColor(q)
        if c and tt.waiBorder then tt.waiBorder:SetBorder(T.alpha(c, 0.85)) end
    end
    local fs, i = nameLine(tt, type(name) == "string" and name ~= "" and name or nil)
    local relayout = false
    if fs and db.itemIcon then
        local icon = safe(C_Item and C_Item.GetItemIconByID, id or item) or safe(GetItemIcon, id or item)
        local text = textOf(fs)
        if icon and text and not text:find("|T", 1, true) then
            local size = db.header + 3
            fs:SetText(("|T%s:%d:%d:0:0:64:64:5:59:5:59|t  %s"):format(tostring(icon), size, size, text))
            relayout = true
        end
    end
    if db.itemLevel and fs then
        local equip = safe(C_Item and C_Item.IsEquippableItem or IsEquippableItem, item)
        local ilvl = safe(C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo, item)
        -- Blizzard's own "Item Level %d" line, if this client already shows one.
        local label = (_G.ITEM_LEVEL or "Item Level %d"):match("^(.-)%s*%%d") or "Item Level"
        local right = line(tt, i, "TextRight")
        if right and equip and type(ilvl) == "number" and ilvl > 1 and not shows(tt, label) then
            right:SetText(hex(C.muted) .. (_G.ITEM_LEVEL_ABBR or "iLvl") .. "|r " .. ilvl)
            right:SetTextColor(C.text[1], C.text[2], C.text[3])
            right:Show()
            relayout = true
        end
    end
    if db.itemID and id then idLine(tt, "Item ID", id) end
    -- Lines changed in place don't resize the tooltip until it lays out again.
    if relayout and tt:IsShown() then tt:Show() end
end

local function onSpell(tt, data)
    if not mutable(tt) then return end
    if hideInCombat(tt, false) then return end
    local id = data and usable(data.id) and data.id or nil
    if M.db.spellID and id then idLine(tt, "Spell ID", id) end
end

-- Anchor ---------------------------------------------------------------------------------------------

local anchor

local function onDefaultAnchor(tt, parent)
    if not tt or (tt.IsForbidden and tt:IsForbidden()) then return end
    local db = M.db
    if db.anchor == "cursor" and not (db.cursorOOC and InCombatLockdown()) then
        -- Up and right of the pointer, clear of the cursor art.
        if not pcall(tt.SetOwner, tt, parent, "ANCHOR_CURSOR_RIGHT", 14, 6) then tt:SetOwner(parent, "ANCHOR_CURSOR") end
        return
    end
    -- Grow away from the mover's corner, so a tooltip at the top-left still opens on screen.
    local m = E.movers.Tooltip
    local point = m and m.pos and m.pos[1] or "BOTTOMRIGHT"
    tt:ClearAllPoints()
    tt:SetPoint(point, anchor, point, 0, 0)
end

-- Module -------------------------------------------------------------------------------------------------

local function hooks()
    local types = Enum and Enum.TooltipDataType
    local processor = TooltipDataProcessor
    if processor and processor.AddTooltipPostCall and types then
        local function add(kind, fn)
            if kind ~= nil then processor.AddTooltipPostCall(kind, ns.core.guard(fn)) end
        end
        add(types.Unit, onUnit)
        add(types.Item, onItem)
        add(types.Spell, onSpell)
        add(types.UnitAura, onSpell)
        -- Line pre-calls must answer, so they can't go through ns.core.guard (which drops results).
        if processor.AddLinePreCall then
            local function pre(tt, data)
                local ok, skip = pcall(onLine, tt, data)
                if not ok then ns.core.report(skip) return false end
                return skip
            end
            local lines = Enum.TooltipDataLineType
            -- Unit lines other than the name come through as plain lines; AllTypes covers clients that
            -- type them differently.
            if lines and lines.None ~= nil then processor.AddLinePreCall(lines.None, pre) end
            if processor.AllTypes ~= nil then processor.AddLinePreCall(processor.AllTypes, pre) end
        end
        return
    end
    -- Older clients: the per-type tooltip scripts.
    for _, name in ipairs(NAMES) do
        local tt = _G[name]
        if tt then
            pcall(tt.HookScript, tt, "OnTooltipSetUnit", ns.core.guard(onUnit))
            pcall(tt.HookScript, tt, "OnTooltipSetItem", ns.core.guard(function(self) onItem(self) end))
            pcall(tt.HookScript, tt, "OnTooltipSetSpell", ns.core.guard(function(self)
                local _, id = safe(self.GetSpell, self)
                onSpell(self, { id = id })
            end))
        end
    end
end

function M:Initialize()
    for _, name in ipairs(NAMES) do skin(_G[name]) end
    if SharedTooltip_SetBackdropStyle then
        hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tt) if tt and tt.waiSkin then nineSlice(tt) end end)
    end
    hooks()

    anchor = CreateFrame("Frame", "WaiTooltipAnchor", UIParent)
    anchor:SetSize(220, 60)
    -- The fixed spot: the right edge, above the damage meter that sits on the minimap.
    E.mover(anchor, "Tooltip", "Tooltip", { "BOTTOMRIGHT", "BOTTOMRIGHT", -24, E.compact and 416 or 470 })
    self.anchor = anchor
    hooksecurefunc("GameTooltip_SetDefaultAnchor", ns.core.guard(onDefaultAnchor))
    self:Update()
end

function M:Update()
    fonts()
    healthBar()
    for _, name in ipairs(NAMES) do
        local tt = _G[name]
        if tt and tt.waiSkin then resetBorder(tt) end
    end
end
