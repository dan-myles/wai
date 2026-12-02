-- The character sheet. Forever's is its own (Blizzard_UIPanels_Game/Camelot): a portrait window with
-- a left pane (paper doll, reputation, skills, PvP, currency, statistics), a collapsible right pane
-- (the stats list) and a column of mode tabs on its right edge. Every pane loses Blizzard's art and
-- is rebuilt from wai pieces: slate panes split by a faded rule, gold section labels, Geist stat rows,
-- wai bars, quality-ringed slots with their item level. Equipment slots stay Blizzard's buttons.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local H = ns.charSkin
local M = E.modules.skins
-- character_kit.lua is a file added in 0.9.4-nightly.17: a client running since before then loads
-- this file's new content on /reload but not the kit until a full restart. Stand down until then.
if not H then return end

local key, hide, alpha, guard = K.key, K.hide, T.alpha, H.guard

local SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist", "Legs",
    "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged", "Ammo" }
H.SLOTS = SLOTS

-- Equipment slots: the kit's quality hairline, Blizzard's slot frame gone.
function H.slots(prefix)
    local out = {}
    for _, s in ipairs(SLOTS) do
        local b = _G[prefix .. s .. "Slot"]
        if b then
            K.item(b)
            hide(key(b, "BorderFrame"))
            out[s .. "Slot"] = b
        end
    end
    return out
end

local doll = {}

local function levels()
    local frame = rawget(_G, "CharacterFrame")
    if not (frame and frame.IsShown and frame:IsShown()) then return end
    for slot, b in pairs(doll) do H.paintLevel(b, slot, "player") end
end

-- Stats ------------------------------------------------------------------------------------------------
-- The stats ScrollBox's rows: category rows become a gold Friz label over a faded rule, stat rows a
-- muted Geist label and a Friz value on a faint zebra.

local function statRow(row)
    local title, label = key(row, "Title"), key(row, "Label")
    if title and not label then
        hide(key(row, "Background"))
        K.text(title, "display", 11, C.gold)
        title:ClearAllPoints()
        title:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 8, 6)
        local rule = H.rule(row)
        rule:SetPoint("BOTTOMLEFT", 6, 2)
        rule:SetPoint("BOTTOMRIGHT", -6, 2)
        return
    end
    local bg = key(row, "Background")
    if bg then
        -- Blizzard only shows or hides it (every other row); the look is ours.
        bg:SetTexture(T.SOLID)
        E.paint(bg, alpha(C.text, 0.035))
        bg:ClearAllPoints()
        bg:SetAllPoints(row)
    end
    K.text(label, "regular", 12, C.muted)
    K.text(key(row, "Value"), "display", 12, C.text)
    local icon = key(row, "Icon")
    if icon and icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
end

local function statsBox(f)
    if not f then return end
    K.strip(f) -- the inside-frame border, the class backdrop, the scroll line
    K.scroll(key(f, "ScrollBar"))
    K.list(key(f, "ScrollBox"), statRow)
end

-- The old fixed stats pane: its category bars and the item level plate.
local function statsPane(pane)
    if not pane then return end
    for _, k in ipairs({ "ItemLevelCategory", "AttributesCategory", "EnhancementsCategory" }) do
        local cat = key(pane, k)
        if cat then statRow(cat) end
    end
    local il = key(pane, "ItemLevelFrame")
    if il then
        hide(key(il, "Background"))
        K.text(key(il, "Value"), "display", 15, C.gold)
    end
end

-- Paper doll ---------------------------------------------------------------------------------------------

-- PaperDollSidebarTabs (stats, titles, equipment sets): icon tiles with a hairline, gold when checked.
local function sidebar()
    for i = 1, 4 do
        local tab = _G["PaperDollSidebarTab" .. i]
        if tab and not tab.waiSkin then
            tab.waiSkin = "sidebar"
            local icon = key(tab, "Icon")
            K.strip(tab, icon and { [icon] = true })
            for _, k in ipairs({ "TabBg", "Hider", "Highlight" }) do hide(key(tab, k)) end
            if icon and icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
            tab.waiBorder = K.border(tab, icon and K.rect(tab, icon, -1, 1, 1, -1), C.line, C.inset)
            E.buttonStates(tab)
        end
    end
end

-- Title and equipment set rows.
local function managerRow(row)
    local icon = key(row, "icon")
    local keep = icon and { [icon] = true } or nil
    K.strip(row, keep)
    hide(row.GetHighlightTexture and row:GetHighlightTexture())
    for _, k in ipairs({ "Stripe", "SelectedBar", "HighlightBar", "BgTop", "BgMiddle", "BgBottom", "IconBorder", "SpecRing" }) do hide(key(row, k)) end
    local check = key(row, "Check")
    if check then
        check:SetAlpha(1)
        E.paint(check, C.goldSoft)
    end
    if icon then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        K.border(row, K.rect(row, icon, -1, 1, 1, -1), C.line, nil, "OVERLAY")
    end
    local text = key(row, "text") or (row.GetFontString and row:GetFontString())
    H.font(text, "regular", 12)
    local w = T.solid(row, "HIGHLIGHT", alpha(C.gold, 0.08))
    w:SetAllPoints()
end

local function managerPane(p)
    if not p then return end
    K.strip(p)
    H.stripChildren(p)
    K.scroll(key(p, "ScrollBar"))
    K.list(key(p, "ScrollBox"), managerRow)
end

local function paperDoll(f)
    sidebar()
    managerPane(key(f, "TitleManagerPane"))
    managerPane(key(f, "EquipmentManagerPane"))
    local strip = key(f, "TopBackgroundStripHost")
    if strip then K.strip(strip) end
    for _, k in ipairs({ "TopBackgroundStrip", "TopBackgroundStripBottomEdge" }) do hide(key(f, k)) end

    local scene = _G.CharacterModelScene or key(f, "CharacterModelScene") or _G.CharacterModelFrame
    if scene then
        for _, k in ipairs({ "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft", "BackgroundBotRight", "BackgroundOverlay", "PetOverlay" }) do
            hide(key(scene, k))
        end
        H.stage(scene)
        H.bar(_G.PetPaperDollFrameExpBar or key(scene, "PetPaperDollFrameExpBar"))
    end
    for _, n in ipairs({ "CharacterModelFrameBackgroundTopLeft", "CharacterModelFrameBackgroundTopRight",
        "CharacterModelFrameBackgroundBotLeft", "CharacterModelFrameBackgroundBotRight", "CharacterModelFrameBackgroundOverlay" }) do
        hide(_G[n])
    end
    K.text(_G.CharacterLevelText, "regular", 12, C.muted)
    K.text(_G.PetCharacterLevelText, "regular", 12, C.muted)
end

-- PvP ------------------------------------------------------------------------------------------------------
-- PVPRankFrame (and inspect's InspectPVPFrame): season label, rank in gold, a ring of progress in place
-- of the honor medallion art.
function H.pvp(f)
    if not f or f.waiPvp then return end
    f.waiPvp = true
    K.strip(f)
    K.text(key(f, "SeasonTimerField"), "regular", 11, C.muted)
    local main = key(f, "MainInfoFrame")
    if main then
        K.strip(main)
        K.text(key(main, "CurrentSeasonField"), "display", 10, C.goldDim)
        K.text(key(main, "CurrentRankField"), "display", 17, C.gold)
        for _, k in ipairs({ "CurrentRankProgressField", "HonorableKillsField", "LifetimeHKsField", "TodayHKsField" }) do
            K.text(key(main, k), "regular", 12, C.muted)
        end
        local ring = key(main, "RankProgressBarDisplay")
        if ring then
            local badge = key(ring, "FactionBadge")
            K.strip(ring, badge and { [badge] = true })
            local track = ring:CreateTexture(nil, "BACKGROUND")
            track:SetTexture(T.RING)
            track:SetAllPoints()
            E.paint(track, C.line)
            if ring.SetSwipeColor then ring:SetSwipeColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3], 1) end
        end
    end
    H.sidePane(key(f, "DetailFrame"))
end

-- The window -----------------------------------------------------------------------------------------------

local function panes(f)
    local left, right = key(f, "LeftPaneHost"), key(f, "RightPaneHost")
    if left then
        K.strip(left)
        H.stripChildren(left)
    end
    if right then
        K.strip(right)
        H.stripChildren(right)
        -- The stats pane: a recessed card split from the doll by a faded gold rule.
        right.waiCard = K.border(right, K.rect(right, nil, 6, -6, -6, 6), C.line, alpha(C.inset, 0.55))
        local rule = H.vrule(f)
        rule:SetPoint("TOPRIGHT", right, "TOPLEFT", 0, -16)
        rule:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 16)
        rule:SetFrameLevel((right.GetFrameLevel and right:GetFrameLevel() or 1) + 2)
    end
    -- The collapse toggle: a ghost chevron that points where the pane goes.
    local toggle = key(f, "RightPaneToggleButton")
    if toggle then
        H.glyph(toggle, "‹", 18)
        local function point()
            if not toggle.waiLabel then return end
            local collapsed = f.IsRightPaneCollapsed and f:IsRightPaneCollapsed()
            toggle.waiLabel:SetText(collapsed and "›" or "‹")
        end
        if f.UpdateRightPaneToggleButton then hooksecurefunc(f, "UpdateRightPaneToggleButton", guard(point)) end
        point()
    end
end

-- The title is gold Friz; the window recolours it per tab (white for the player's name), so repaint.
local function title(f)
    local fs = K.titleText(f)
    if not fs then return end
    local function gold() K.paint(fs, C.gold) end
    for _, m in ipairs({ "SetTitleColor", "UpdateTitle" }) do
        if f[m] then hooksecurefunc(f, m, guard(gold)) end
    end
    gold()
end

local function window(f)
    K.frame(f)
    title(f)
    K.inset(_G.CharacterFrameInsetRight or key(f, "InsetRight"))
    K.inset(_G.CharacterFrameInsetLeft or key(f, "InsetLeft"))
    K.tabs(f)
    H.sideTabs(f)
    panes(f)
    statsBox(_G.CharacterStatsPaneScrollBox)
    statsBox(_G.CharacterStatsPanePetScrollBox)
    statsPane(_G.CharacterStatsPane)
    doll = H.slots("Character")
    f:HookScript("OnShow", guard(levels))
    levels()
    K.walk(f)
end

-- Tab pages, each skinned as it appears (TokenFrame can load later with Blizzard_TokenUI).
local PAGES = {
    PaperDollFrame = paperDoll,
    ReputationFrame = function(f)
        H.list(f)
        H.sidePane(key(f, "ReputationDetailFrame"))
    end,
    SkillsFrame = function(f)
        H.list(f)
        H.sidePane(key(f, "SkillDetailFrame"))
    end,
    TokenFrame = function(f)
        H.list(f)
        H.sidePane(_G.TokenDetailFrame or key(f, "DetailFrame"))
        K.strip(_G.CurrencyTransferLog)
        K.walk(_G.TokenDetailFrame)
    end,
    PVPRankFrame = H.pvp,
    StatisticsFrame = function(f) H.list(f) end,
}

M.add("character", {
    label = "Character",
    hint = "The character sheet: gear with quality rings and item levels, stats, reputation, skills, PvP, currency",
    frames = { "CharacterFrame", "PaperDollFrame", "ReputationFrame", "SkillsFrame", "TokenFrame", "PVPRankFrame",
        "StatisticsFrame" },
    apply = function(_, f, path)
        if path == "CharacterFrame" then return window(f) end
        K.strip(f)
        local page = PAGES[path]
        if page then page(f) end
        K.walk(f)
    end,
})

for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do
    E.on(event, function() if next(doll) then levels() end end)
end
