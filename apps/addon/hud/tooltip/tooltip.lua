-- Tooltips in wai's style (ElvUI Tooltip parity): slate panels with a 1px border tinted by item
-- quality or unit class/reaction, a thin health bar under unit tooltips, rewritten unit lines (class
-- colour, "Level 35 Elite Humanoid", guild, who it's targeting), optional item/spell IDs and item
-- level, and an anchor on a mover or at the cursor.
--
-- Only tooltips skinned here are touched: TooltipDataProcessor post-calls fire for every tooltip,
-- including other addons' hidden scanning tooltips, which must keep Blizzard's lines. We rewrite the
-- name, level, guild and PvP lines and only ever append after the rest, so lines other addons add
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
        healthHeight = 4,
        header = 13,
        text = 12,
        small = 11,
        targeting = true,
        guildRank = false,
        hidePvP = true,
        itemLevel = true,
        itemID = false,
        spellID = false,
    },
    options = {
        { title = "Position", rows = {
            { key = "anchor", type = "select", values = { { "mover", "Bottom right" }, { "cursor", "At the cursor" } }, label = "Anchor", hint = "Where tooltips for the world and unit frames appear. Move the bottom-right spot in Edit layout." },
            { key = "cursorOOC", type = "toggle", label = "Cursor only out of combat", hint = "In combat, cursor tooltips go back to their fixed spot so they don't cover the fight." },
            { key = "hideCombat", type = "select", values = { { "none", "Never" }, { "units", "Unit tooltips" }, { "all", "All tooltips" } }, label = "Hide in combat" },
        } },
        { title = "Look", rows = {
            { key = "tint", type = "toggle", label = "Coloured border", hint = "Tint the border by item quality, or by class or reaction for units." },
            { key = "healthBar", type = "toggle", label = "Health bar", hint = "A thin bar under unit tooltips." },
            { key = "healthHeight", type = "range", min = 2, max = 12, step = 1, label = "Health bar height" },
            { key = "header", type = "range", min = 10, max = 20, step = 1, label = "Title size" },
            { key = "text", type = "range", min = 9, max = 18, step = 1, label = "Text size" },
            { key = "small", type = "range", min = 8, max = 16, step = 1, label = "Small text size" },
        } },
        { title = "Units", rows = {
            { key = "targeting", type = "toggle", label = "Who they're targeting", hint = "Adds \"Targeting: name\", or \"Targeting you\" in red." },
            { key = "guildRank", type = "toggle", label = "Guild rank", hint = "Show the rank beside the guild name." },
            { key = "hidePvP", type = "toggle", label = "Hide PvP and faction lines" },
        } },
        { title = "Items and spells", rows = {
            { key = "itemLevel", type = "toggle", label = "Item level", hint = "On gear that doesn't already show it." },
            { key = "itemID", type = "toggle", label = "Item ID" },
            { key = "spellID", type = "toggle", label = "Spell ID", hint = "On spells and auras." },
        } },
    },
})

local GUILD = T.hex("40E060")
local CLASSIFICATION = {
    elite = _G.ELITE or "Elite", rareelite = "Rare Elite", rare = "Rare", worldboss = _G.BOSS or "Boss",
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

local function line(tt, i)
    local name = tt:GetName()
    return name and _G[name .. "TextLeft" .. i]
end

local function textOf(fs)
    local s = fs and fs:GetText()
    if usable(s) and type(s) == "string" then return s end
end

local function mutable(tt)
    if not (tt and tt.waiSkin) then return false end
    if tt.IsForbidden and tt:IsForbidden() then return false end
    return true
end

-- Skin ------------------------------------------------------------------------------------------------

local function nineSlice(tt)
    local n = tt.NineSlice
    if type(n) == "table" and n.SetAlpha then n:SetAlpha(0) end
end

local function resetBorder(tt)
    if tt.waiBorder then tt.waiBorder:SetBorder(C.line) end
end

local function tint(tt, color)
    if color and M.db.tint and tt.waiBorder then tt.waiBorder:SetBorder(color) end
end

local function hideInCombat(tt, units)
    local mode = M.db.hideCombat
    if mode == "none" or (mode == "units" and not units) then return false end
    if not InCombatLockdown() then return false end
    tt:Hide()
    return true
end

local function skin(tt)
    if not tt or tt.waiSkin or (tt.IsForbidden and tt:IsForbidden()) then return end
    tt.waiSkin = true
    nineSlice(tt)
    if tt.SetBackdrop then pcall(tt.SetBackdrop, tt, nil) end
    E.shadow(tt)
    tt.waiBorder = E.border(tt, C.line, T.alpha(C.bg, 0.94))
    -- Blizzard re-applies the NineSlice layout as tooltips change style.
    tt:HookScript("OnShow", ns.core.guard(function(self)
        nineSlice(self)
        if self == GameTooltip then hideInCombat(self, false) end
    end))
    tt:HookScript("OnHide", resetBorder)
    pcall(tt.HookScript, tt, "OnTooltipCleared", resetBorder)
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

local function healthBar()
    local bar = _G.GameTooltipStatusBar
    if not bar then return end
    if not bar.waiStyled then
        bar.waiStyled = true
        bar:SetStatusBarTexture(E.media.bar)
        bar.waiBack = T.solid(bar, "BACKGROUND", T.alpha(C.inset, 0.9), -8)
        bar.waiBack:SetAllPoints()
        bar.waiBorder = E.border(bar, T.alpha(C.shadow, 0.9))
        for _, t in ipairs(bar.waiBorder.edges) do t:SetDrawLayer("OVERLAY", 2) end
        -- Blizzard recolours by health on every change; the value itself (secret) is never read.
        bar:HookScript("OnValueChanged", function(self)
            local c = self.waiColor
            if c then self:SetStatusBarColor(c[1], c[2], c[3]) end
        end)
    end
    local db = M.db
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 0, -3)
    bar:SetPoint("TOPRIGHT", GameTooltip, "BOTTOMRIGHT", 0, -3)
    bar:SetHeight(db.healthHeight)
    bar:SetAlpha(db.healthBar and 1 or 0)
    M.bar = bar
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

local function difficulty(level)
    if level < 0 then return E.colors.reaction[1] end
    local c = safe(GetCreatureDifficultyColor, level) or safe(GetQuestDifficultyColor, level)
    if type(c) == "table" and usable(c.r) then return { c.r, c.g, c.b } end
    return C.text
end

-- "Level 35 Elite Humanoid" / "Level 34 Night Elf Hunter", coloured by difficulty.
local function levelText(unit)
    local level = safe(UnitLevel, unit)
    if not level then return end
    local parts = { _G.LEVEL or "Level", level > 0 and tostring(level) or "??" }
    if safe(UnitIsPlayer, unit) then
        parts[#parts + 1] = safe(UnitRace, unit)
        local className, class = safe(UnitClass, unit)
        if className then parts[#parts + 1] = (class and hex(E.classColor(class)) or "") .. className .. "|r" end
    else
        local kind = safe(UnitClassification, unit)
        parts[#parts + 1] = kind and CLASSIFICATION[kind]
        parts[#parts + 1] = safe(UnitCreatureType, unit)
    end
    local out = {}
    for i = 1, 4 do if parts[i] then out[#out + 1] = parts[i] end end
    return table.concat(out, " "), difficulty(level)
end
M.levelText = levelText

local function unitLines(tt, unit)
    local db = M.db
    local color = colorOf(unit)
    local name = line(tt, 1)
    if name and color then name:SetTextColor(color[1], color[2], color[3]) end

    local level = _G.LEVEL or "Level"
    local faction = select(2, safe(UnitFactionGroup, unit))
    local pvp = _G.PVP or "PvP"
    local guild, rank = nil, nil
    if safe(UnitIsPlayer, unit) then guild, rank = safe(GetGuildInfo, unit) end
    local guildDone = false
    for i = 2, tt:NumLines() do
        local fs = line(tt, i)
        local text = textOf(fs) -- secret lines are skipped, never compared
        if text then
            if text:find(level, 1, true) == 1 then
                local s, c = levelText(unit)
                if s then
                    fs:SetText(s)
                    fs:SetTextColor(c[1], c[2], c[3])
                end
            elseif guild and not guildDone and (text == guild or text == "<" .. guild .. ">") then
                guildDone = true
                fs:SetText("<" .. guild .. ">" .. (db.guildRank and rank and ("  |cff9298a3" .. rank .. "|r") or ""))
                fs:SetTextColor(GUILD[1], GUILD[2], GUILD[3])
            elseif db.hidePvP and (text == pvp or (faction and text == faction)) then
                fs:SetText("")
                fs:Hide()
            end
        end
    end

    if db.targeting then
        local target = unit .. "target"
        if safe(UnitExists, target) then
            if safe(UnitIsUnit, target, "player") then
                tt:AddLine("Targeting you", C.red[1], C.red[2], C.red[3])
            else
                local who = safe(UnitName, target)
                if who then
                    local c = colorOf(target) or C.text
                    tt:AddLine("Targeting: " .. hex(c) .. who .. "|r", C.muted[1], C.muted[2], C.muted[3])
                end
            end
        end
    end

    tint(tt, color)
    local bar = M.bar
    if bar and tt == GameTooltip then
        bar.waiColor = color or E.colors.health
        bar:SetStatusBarColor(bar.waiColor[1], bar.waiColor[2], bar.waiColor[3])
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
        if text and text:find(prefix, 1, true) == 1 then return true end
    end
    return false
end

local function onItem(tt, data)
    if not mutable(tt) then return end
    if hideInCombat(tt, false) then return end
    local db = M.db
    local id = data and usable(data.id) and data.id or nil
    local link
    if tt.GetItem then
        local _, l, i = safe(tt.GetItem, tt)
        link, id = l, id or i
    end
    local item = link or id
    if not item then return end
    local q = quality(item)
    if q and q >= 2 then tint(tt, qualityColor(q)) end
    if db.itemLevel then
        local equip = safe(C_Item and C_Item.IsEquippableItem or IsEquippableItem, item)
        local ilvl = safe(C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo, item)
        -- Blizzard's own "Item Level %d" line, if this client already shows one.
        local label = (_G.ITEM_LEVEL or "Item Level %d"):match("^(.-)%s*%%d") or "Item Level"
        if equip and type(ilvl) == "number" and ilvl > 1 and not shows(tt, label) then
            tt:AddLine(("%s %d"):format(label, ilvl), C.gold[1], C.gold[2], C.gold[3])
        end
    end
    if db.itemID and id then idLine(tt, "Item ID", id) end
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
        tt:SetOwner(parent, "ANCHOR_CURSOR")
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
    -- Above the docked wai chat window, so tooltips never cover it.
    E.mover(anchor, "Tooltip", "Tooltip", { "BOTTOMRIGHT", "BOTTOMRIGHT", -24, 470 })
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
