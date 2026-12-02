-- Pieces the character, spell book, talent, inspect and stable skins share, on top of the kit. They
-- follow Forever's own frames (the Camelot flavour of Blizzard_UIPanels_Game, Blizzard_PlayerSpells
-- and Blizzard_SharedXML): side mode tabs, ColoredProgressBar bars, side detail panes, ScrollBox
-- lists. Same rules as the kit: textures, fonts and colours only, post-hooks only, no protected calls.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit

local H = {}
ns.charSkin = H

local guard = function(fn) return ns.core.guard(fn) end
local key, hide, alpha = K.key, K.hide, T.alpha
H.guard = guard

-- Fonts only: Blizzard colours some of these per row (standing, at war), and those colours mean something.
function H.font(fs, face, size)
    if not fs or not fs.SetFontObject then return end
    fs:SetFontObject(T.font(face, size))
    if face == "display" and fs.SetShadowOffset then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.9)
    end
end

-- Decorative art Blizzard animates (talent clouds, activation bursts) or re-atlases: alpha alone would
-- come back with an alpha animation, so the texture goes too, and stays gone after any SetAtlas.
function H.erase(r)
    if type(r) ~= "table" or not r.SetAlpha or r.waiErased then return end
    r.waiErased = true
    r:SetAlpha(0)
    if r.SetTexture then pcall(r.SetTexture, r, nil) end
    if r.SetAtlas then hooksecurefunc(r, "SetAtlas", guard(function(t) t:SetTexture(nil) end)) end
end

function H.eraseAll(list)
    for _, r in ipairs(list or {}) do H.erase(r) end
end

-- Hides the textures of a frame's plain child frames (dividers, scroll lines), one level down.
function H.stripChildren(f)
    if not f or not f.GetChildren then return end
    for _, c in ipairs({ f:GetChildren() }) do
        if c.GetObjectType and c:GetObjectType() == "Frame" and not c.waiSkip then K.strip(c) end
    end
end

-- A gold hairline fading out at both ends (DESIGN: never a hard full-width rule).
function H.rule(parent, c)
    local line = T.fadedLine(parent, c or alpha(C.goldDim, 0.9))
    line.waiSkip = true
    return line
end

-- The vertical twin of T.fadedLine, between panes and talent trees.
function H.vrule(parent, c)
    c = c or alpha(C.goldDim, 0.7)
    local f = CreateFrame("Frame", nil, parent)
    f.waiSkip = true
    f:SetWidth(T.px())
    local top, bottom = T.solid(f, "ARTWORK", C.clear), T.solid(f, "ARTWORK", C.clear)
    top:SetPoint("TOPLEFT")
    top:SetPoint("BOTTOMRIGHT", f, "RIGHT")
    bottom:SetPoint("TOPLEFT", f, "LEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    T.gradient(top, "VERTICAL", c, alpha(c, 0))
    T.gradient(bottom, "VERTICAL", alpha(c, 0), c)
    return f
end

-- A ghost glyph button (pagers, maximise): Blizzard's art goes, a goldSoft glyph takes its place,
-- gold on hover, subtle when disabled.
function H.glyph(b, text, size)
    if not b or b.waiSkin or K.secure(b) then return b end
    b.waiSkin = "glyph"
    K.strip(b)
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if b[g] then hide(b[g](b)) end
    end
    local label = T.label(b, "regular", size or 16, C.goldSoft)
    label:SetPoint("CENTER", 0, 1)
    label:SetJustifyH("CENTER")
    label:SetText(text)
    b.waiLabel = label
    local function paint()
        local on = not b.IsEnabled or b:IsEnabled() ~= false
        K.paint(label, not on and C.subtle or b.waiHover and C.gold or C.goldSoft)
    end
    b.waiPaint = paint
    b:HookScript("OnEnter", guard(function() b.waiHover = true paint() end))
    b:HookScript("OnLeave", guard(function() b.waiHover = false paint() end))
    b:HookScript("OnEnable", guard(paint))
    b:HookScript("OnDisable", guard(paint))
    paint()
    return b
end

-- MaximizeMinimizeButtonFrameTemplate: two ghost glyphs.
function H.maxmin(f)
    if not f then return end
    H.glyph(key(f, "MaximizeButton"), "+", 16)
    H.glyph(key(f, "MinimizeButton"), "–", 16)
end

-- PagingControls (the spell book's): ‹ page 1 / 3 ›.
function H.pager(f)
    if not f or f.waiSkin then return end
    f.waiSkin = "pager"
    K.strip(f)
    local prev, next = key(f, "PrevPageButton"), key(f, "NextPageButton")
    H.glyph(prev, "‹", 18)
    H.glyph(next, "›", 18)
    K.text(key(f, "PageText"), "regular", 11, C.muted)
end

-- LargeSideTabButtonTemplate (the character sheet's and inspect's mode tabs): a slate tile with a
-- hairline; the selected one gets a goldSoft border, a 7% gold wash and a 2px bar on its inner edge.
function H.sideTab(tab)
    if not tab or tab.waiSkin then return end
    tab.waiSkin = "sidetab"
    for _, k in ipairs({ "Background", "SelectedTexture", "TabGlow", "HighlightTexture" }) do hide(key(tab, k)) end
    local box = K.rect(tab, nil, 3, -3, -3, 3)
    tab.waiBorder = K.border(tab, box, C.line, C.panel)
    tab.waiWash = T.solid(tab, "BACKGROUND", alpha(C.gold, 0.07), -5)
    tab.waiWash:SetPoint("TOPLEFT", box, "TOPLEFT")
    tab.waiWash:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT")
    tab.waiLine = T.solid(tab, "ARTWORK", C.goldSoft, 7)
    tab.waiLine:SetWidth(2)
    tab.waiLine:SetPoint("TOPLEFT", box, "TOPLEFT")
    tab.waiLine:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT")
    local function paint()
        local on = tab.waiChecked
        tab.waiWash:SetShown(on and true or false)
        tab.waiLine:SetShown(on and true or false)
        tab.waiBorder:SetBorder(on and C.goldSoft or tab.waiHover and C.goldDim or C.line)
    end
    tab.waiPaint = paint
    if tab.SetChecked then
        hooksecurefunc(tab, "SetChecked", guard(function(_, on)
            tab.waiChecked = on and true or false
            paint()
        end))
    end
    tab:HookScript("OnEnter", guard(function() tab.waiHover = true paint() end))
    tab:HookScript("OnLeave", guard(function() tab.waiHover = false paint() end))
    if tab.GetChecked then tab.waiChecked = tab:GetChecked() and true or false end
    paint()
end

function H.sideTabs(f)
    local tabs = f and key(f, "ModeTabs")
    local list = tabs and key(tabs, "Tabs")
    if not list then return end
    for _, tab in ipairs(list) do H.sideTab(tab) end
end

-- A TabSystem's tabs, including ones it adds later (spell book categories appear as they load).
function H.tabSystem(ts)
    if not ts or ts.waiSkin then return end
    ts.waiSkin = "tabsystem"
    local function each()
        if type(rawget(ts, "tabs")) == "table" then for _, tab in ipairs(ts.tabs) do K.tab(tab) end end
    end
    if ts.AddTab then hooksecurefunc(ts, "AddTab", guard(each)) end
    each()
end

-- Status bars ---------------------------------------------------------------------------------------
-- Forever's ColoredProgressBarTemplate (reputation, skills, pet experience): a FillArea with a
-- stat-bar backplate and a masked Fill whose atlas says the colour. It becomes a flat fill in an inset
-- track; reputation keeps the standing colour Blizzard tints it, skills map red/green/blue to wai's.

local COLOR_TYPE = { [1] = C.red, [2] = T.hex("4CC26A"), [3] = C.rare, [4] = C.goldSoft }

local function unmask(t)
    if not (t.GetNumMaskTextures and t.GetMaskTexture and t.RemoveMaskTexture) then return end
    for i = t:GetNumMaskTextures(), 1, -1 do
        local m = t:GetMaskTexture(i)
        if m then t:RemoveMaskTexture(m) end
    end
end

function H.bar(b)
    if not b or b.waiSkin then return b end
    local area, fill = key(b, "FillArea"), key(b, "Fill")
    if not (area and fill) then return K.bar(b) end
    b.waiSkin = "bar"
    K.strip(area, { [fill] = true })
    K.strip(b, { [fill] = true })
    pcall(unmask, fill)
    fill:SetTexture(T.SOLID)
    -- SetAtlas would bring the art back: keep the fill flat (vertex colour survives it).
    hooksecurefunc(fill, "SetAtlas", guard(function(t) t:SetTexture(T.SOLID) end))
    if b.SetFillTextureByColorType then
        hooksecurefunc(b, "SetFillTextureByColorType", guard(function(_, kind)
            local c = COLOR_TYPE[kind]
            if c and kind ~= 4 then E.paint(fill, c) end
        end))
    end
    b.waiBorder = K.border(b, K.rect(b, area, -1, 1, 1, -1), C.line, C.inset)
    K.text(key(b, "Text"), "regular", 11, C.text)
    return b
end

-- Lists ---------------------------------------------------------------------------------------------
-- Reputation, skills and currency rows (ScrollBox elements): headers are gold Friz over a faded
-- rule, entries are Geist names over a soft gold hover wash, bars are wai bars.

local function wash(row, hl)
    for _, r in ipairs(key(hl, "TextureRegions") or {}) do hide(r) end
    for _, r in ipairs({ hl:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" then hide(r) end
    end
    -- Blizzard drives the frame's alpha on hover and selection; our wash rides on it.
    local w = T.solid(hl, "BACKGROUND", alpha(C.gold, 0.12))
    w:SetAllPoints(hl)
    row.waiWash = w
    if row.RefreshBackgroundHighlightColor then
        hooksecurefunc(row, "RefreshBackgroundHighlightColor", guard(function(self)
            local war = self.IsAtWar and self:IsAtWar()
            E.paint(w, war and alpha(C.red, 0.18) or alpha(C.gold, 0.12))
        end))
    end
end

function H.listRow(row)
    local content = key(row, "Content")
    if not content then
        -- A header (Button with Name + StateIcon) or a sub-header (Text + ToggleCollapseButton).
        local state = key(row, "StateIcon")
        K.strip(row, state and { [state] = true })
        if state then E.paint(state, C.goldSoft) end
        hide(row.GetHighlightTexture and row:GetHighlightTexture())
        K.text(key(row, "Name"), "display", 12, C.gold)
        K.text(key(row, "Text"), "display", 12, C.gold)
        local toggle = key(row, "ToggleCollapseButton")
        if toggle then
            for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture" }) do
                local t = toggle[g] and toggle[g](toggle)
                if t then
                    if t.SetDesaturated then t:SetDesaturated(true) end
                    E.paint(t, C.goldSoft)
                end
            end
            hide(toggle.GetHighlightTexture and toggle:GetHighlightTexture())
        end
        if key(row, "Name") or key(row, "StateIcon") then
            local rule = H.rule(row, alpha(C.goldDim, 0.8))
            rule:SetPoint("BOTTOMLEFT", 4, 1)
            rule:SetPoint("BOTTOMRIGHT", -4, 1)
        end
        return
    end
    local hl = key(content, "BackgroundHighlight")
    if hl then wash(row, hl) end
    H.font(key(content, "Name"), "regular", 12)
    H.bar(key(content, "ReputationBar"))
    H.bar(key(content, "SkillsBar"))
    local icon = key(content, "CurrencyIcon")
    if icon then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        K.border(content, K.rect(content, icon, -1, 1, 1, -1), C.line, nil, "OVERLAY")
    end
    K.text(key(content, "Count"), "display", 12, C.text)
    -- A sub-header is an entry with a collapse toggle.
    if key(row, "ToggleCollapseButton") then
        K.text(key(content, "Name"), "display", 12, C.gold)
    end
end

-- A list window (ReputationFrame, SkillsFrame, TokenFrame): scroll lines go, rows restyle as they
-- appear, the filter dropdown and scroll bar take the kit's look.
function H.list(f)
    local box = key(f, "ScrollBox")
    if box then
        H.stripChildren(box)
        K.list(box, H.listRow)
    end
    K.scroll(key(f, "ScrollBar"))
end

-- CharacterFrameSidePaneTemplate (the detail panes beside reputation, skills, currency and PvP):
-- title in Friz over a faded rule, rows in Geist, categories as gold labels. Blizzard colours titles
-- and rows per entry (standing, at war), so only fonts change there.
local function paneRow(row)
    if row.waiSkin then return end
    row.waiSkin = "panerow"
    local bg = key(row, "Background")
    if bg then
        hide(bg)
        K.text(key(row, "Label"), "display", 10, C.goldDim)
        local rule = H.rule(row, alpha(C.goldDim, 0.6))
        rule:SetPoint("BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", 0, 0)
        return
    end
    H.font(key(row, "Label"), "regular", 12)
    H.font(key(row, "Value"), "display", 12)
    hide(key(row, "IconSlot"))
    local icon = key(row, "Icon")
    if icon then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        K.border(row, K.rect(row, icon, -1, 1, 1, -1), C.line, nil, "OVERLAY")
    end
end

function H.sidePane(p)
    if not p or p.waiSkin then return end
    p.waiSkin = "pane"
    K.strip(p)
    H.font(key(p, "Title"), "display", 15)
    H.font(key(p, "Subtitle"), "regular", 12)
    K.text(key(p, "EmptyText"), "regular", 12, C.subtle)
    local divider = key(p, "Divider")
    if divider then
        local rule = H.rule(p)
        rule:SetPoint("LEFT", divider, "LEFT")
        rule:SetPoint("RIGHT", divider, "RIGHT")
    end
    K.scroll(key(p, "DescriptionScrollBar"))
    local content = key(p, "Content")
    local function rows()
        if not content then return end
        for _, c in ipairs({ content:GetChildren() }) do paneRow(c) end
    end
    if p.LayoutRows then hooksecurefunc(p, "LayoutRows", guard(rows)) end
    rows()
    H.bar(key(p, "StandingBar"))
    H.bar(key(p, "RankBar"))
end

-- Model stages ---------------------------------------------------------------------------------------
-- Behind a character or pet model: a recessed slate with a soft rise of light and a gold floor line,
-- in place of the race backdrops.
function H.stage(scene)
    if not scene or scene.waiStage then return end
    local back = T.solid(scene, "BACKGROUND", C.inset, -8)
    back:SetAllPoints()
    local glow = T.solid(scene, "BACKGROUND", C.clear, -7)
    glow:SetAllPoints()
    T.gradient(glow, "VERTICAL", alpha(C.goldSoft, 0.07), alpha(C.panel, 0))
    local floor = H.rule(scene, alpha(C.goldDim, 0.7))
    floor:SetPoint("BOTTOMLEFT", 24, 18)
    floor:SetPoint("BOTTOMRIGHT", -24, 18)
    scene.waiStage = K.border(scene, nil, C.line, nil, "BORDER")
end

-- Item level ------------------------------------------------------------------------------------------
-- The worn item's level on a paper doll slot, bottom right in its quality colour (the gear advisor's
-- arrow takes the top left).

local NO_LEVEL = { ShirtSlot = true, TabardSlot = true, AmmoSlot = true }

function H.itemLevel(unit, slot)
    if not (GetInventorySlotInfo and GetInventoryItemLink) then return nil end
    local ok, id = pcall(GetInventorySlotInfo, slot)
    if not ok or type(id) ~= "number" then return nil end
    local link = GetInventoryItemLink(unit, id)
    if not link then return nil end
    local level
    if unit == "player" and C_Item and C_Item.GetCurrentItemLevel and ItemLocation and ItemLocation.CreateFromEquipmentSlot then
        local ok, loc = pcall(ItemLocation.CreateFromEquipmentSlot, ItemLocation, id)
        if ok and loc then
            local ok2, v = pcall(C_Item.GetCurrentItemLevel, loc)
            if ok2 then level = v end
        end
    end
    if not level and C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, v = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok then level = v end
    end
    if type(level) ~= "number" or level <= 1 then return nil end
    local quality = GetInventoryItemQuality and GetInventoryItemQuality(unit, id)
    return level, quality
end

function H.levelText(b)
    if b.waiLevel then return b.waiLevel end
    local over = CreateFrame("Frame", nil, b)
    over.waiSkip = true
    over:SetAllPoints()
    over:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 1) + 4)
    local fs = E.text(over, "display", 10, C.text, { outline = true, layer = "OVERLAY" })
    fs:SetPoint("BOTTOMRIGHT", -2, 2)
    fs:SetJustifyH("RIGHT")
    b.waiLevel = fs
    return fs
end

function H.paintLevel(b, slot, unit)
    if NO_LEVEL[slot] then return end
    local fs = H.levelText(b)
    local level, quality = H.itemLevel(unit or "player", slot)
    if not level then
        fs:SetText("")
        return
    end
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c and c.r then fs:SetTextColor(c.r, c.g, c.b, 1) else K.paint(fs, C.text) end
    fs:SetText(tostring(level))
end
