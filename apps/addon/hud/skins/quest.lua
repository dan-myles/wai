-- Quests and reading. This file holds the quest windows' shared look (ns.questSkin: a page card,
-- Geist body text, gold call-to-action buttons, list rows, reward tiles) and the quest dialog;
-- quest_gossip.lua, quest_log.lua and quest_reading.lua use it for gossip, the quest log (Forever's
-- is the Mainline one inside the world map, QuestMapFrame), books, charters and the flight map.
--
-- Blizzard colours quest text for parchment (black, dark blue), so once the parchment goes every
-- string is re-inked: titles gold Friz, prose Geist off-white, hints muted. Layout changes stay on
-- our own regions: Blizzard's scroll frames, ScrollBoxes and pooled rows keep their size and anchors,
-- because the gamepad interface lays them out from secure code and an addon resizing them taints it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end
local alpha = T.alpha

local Q = {}
ns.questSkin = Q

local function enabled(b)
    return not b.IsEnabled or b:IsEnabled() ~= false
end

-- Text --------------------------------------------------------------------------------------------

-- Prose: Geist, off-white, 3px leading, like a set page.
function Q.body(fs, size, c)
    if not fs or not fs.SetFontObject then return end
    K.text(fs, "regular", size or 13, c or C.text)
    if fs.SetSpacing then fs:SetSpacing(3) end
end

function Q.heading(fs, size, c)
    K.text(fs, "display", size or 13, c or C.gold)
end

local function each(list, fn, ...)
    for _, v in ipairs(list) do
        local fs = type(v) == "string" and K.get(v) or v
        if type(fs) == "table" then fn(fs, ...) end
    end
end
Q.each = each

-- Parchment colour codes inside strings (gossip options, greeting titles): black becomes off-white,
-- the dark quest blue a readable one. Returns the new string, or nil when nothing changed.
function Q.lighten(text)
    if issecretvalue and issecretvalue(text) then return nil end
    if type(text) ~= "string" then return nil end
    local light = text:gsub("|c[fF][fF]0008[eE]8", "|cff7fbfff"):gsub("|c[fF][fF]000000", "|cffece6d6")
    return light ~= text and light or nil
end

-- Surfaces ----------------------------------------------------------------------------------------

-- The reading area: a slate card (one step lighter than the window, with a hairline) on the window's
-- Inset rect, or inset by `opts` where there's none. Ours rather than the Inset itself, because some
-- windows hide their Inset and the card has to stay.
function Q.page(f, opts)
    if f.waiPage then return f.waiPage end
    opts = opts or {}
    local inset = K.key(f, "Inset") or K.part(f, "Inset")
    local card = CreateFrame("Frame", nil, f)
    card.waiSkip = true
    if inset then
        K.inset(inset)
        if inset.border then inset.border:SetShown(false) end
        card:SetAllPoints(inset)
    else
        card:SetPoint("TOPLEFT", f, "TOPLEFT", 8, opts.top or -28)
        card:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, opts.bottom or 34)
    end
    card:SetFrameLevel(f.GetFrameLevel and f:GetFrameLevel() or 1)
    card.border = K.border(card, nil, C.line, C.panel)
    f.waiPage = card
    return card
end

-- A faded gold hairline, for section breaks inside a page.
function Q.rule(parent, a)
    local line = T.fadedLine(parent, alpha(C.goldDim, a or 0.6))
    line.waiSkip = true
    return line
end

-- Buttons -----------------------------------------------------------------------------------------

-- The window's call to action (Accept, Complete, Sign): the kit's gold button. Blizzard's click and
-- enable logic stay.
function Q.primary(b)
    if not b or b.waiSkin then return b end
    K.button(b, { primary = true })
    b.waiPrimary = b.waiSkin == "button" or nil
    return b
end

-- An outline button that warns on hover (Abandon): red hairline and text.
function Q.danger(b)
    if not b or b.waiDanger then return b end
    K.button(b)
    if b.waiSkin ~= "button" then return b end
    b.waiDanger = true
    local fs = (b.GetFontString and b:GetFontString()) or K.key(b, "Text")
    b:HookScript("OnEnter", guard(function()
        if not enabled(b) then return end
        b.waiBorder:SetBorder(C.redLine)
        b.waiBorder:SetFill(C.redBg)
        K.paint(fs, C.red)
    end))
    return b
end

-- A list row (gossip option, greeting quest, quest log title): Blizzard's highlight art goes; hover
-- shows a 7% gold wash with a 2px goldSoft bar on the left (the HIGHLIGHT layer, so the client shows
-- it on mouseover by itself) and turns plain text gold (opts.text = false keeps Blizzard's colours).
-- Its icon sits on a dark disc in a dim ring (opts.icon = false: none; opts.disc: its size).
function Q.row(row, opts)
    if not row or row.waiRowSkin or K.secure(row) then return row end
    row.waiRowSkin = true
    opts = opts or {}
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        K.hide(row[g] and row[g](row))
    end
    K.hide(K.key(row, "HighlightTexture"))
    K.hide(K.key(row, "Highlight"))
    local wash = T.solid(row, "HIGHLIGHT", alpha(C.gold, 0.07))
    wash:SetAllPoints()
    local bar = T.solid(row, "HIGHLIGHT", C.goldSoft)
    bar:SetWidth(2)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    row.waiWash, row.waiBar = wash, bar
    local icon = opts.icon ~= false and K.key(row, "Icon")
    if icon then
        local size = opts.disc or 20
        local disc = T.dot(row, size, C.inset, "BACKGROUND")
        disc:SetPoint("CENTER", icon, "CENTER")
        local ring = row:CreateTexture(nil, "BORDER")
        ring:SetTexture(T.RING)
        ring:SetSize(size, size)
        ring:SetPoint("CENTER", icon, "CENTER")
        E.paint(ring, alpha(C.goldDim, 0.8))
        row.waiDisc, row.waiRing = disc, ring
    end
    local fs = opts.text ~= false and row.GetFontString and row:GetFontString()
    if fs then
        local base = C.text
        row:HookScript("OnEnter", guard(function() K.paint(fs, C.gold) end))
        row:HookScript("OnLeave", guard(function() K.paint(fs, base) end))
    end
    return row
end

-- Reward and required-item tiles -------------------------------------------------------------------
-- A slate tile with a hairline round the whole row, the icon cropped in its quality border and the
-- name in Geist, coloured by quality (common stays off-white). Hover lifts the hairline to goldDim;
-- the chosen reward gets a goldSoft frame and a gold wash.

local function tileState(b)
    local t = b.waiTile
    if not t then return end
    local c = b.waiChosen and C.goldSoft or b.waiHover and C.goldDim or C.line
    t:SetBorder(c)
    t:SetFill(b.waiChosen and C.goldDeep or C.bg)
end

local function nameColor(b, r, g, bl)
    local name = K.part(b, "Name")
    if not name then return end
    if type(r) ~= "number" or (r > 0.95 and g > 0.95 and bl > 0.95) then return K.paint(name, C.text) end
    K.paint(name, { r, g, bl })
end

function Q.tile(b)
    if not b or b.waiTile or K.secure(b) then return b end
    K.item(b, { wide = true })
    if b.waiSkin ~= "item" then return b end
    for _, g in ipairs({ "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do K.hide(b[g] and b[g](b)) end
    b.waiTile = K.border(b, K.rect(b), C.line, C.bg)
    -- Under the icon's own border and fill (the kit draws those at -7/-6 too).
    if b.waiTile.fill then b.waiTile.fill:SetDrawLayer("BACKGROUND", -8) end
    local name = K.part(b, "Name")
    if name then Q.body(name, 12) if name.SetSpacing then name:SetSpacing(1) end end
    local ib = K.key(b, "IconBorder")
    if ib then
        if ib.IsShown and ib:IsShown() and ib.GetVertexColor then nameColor(b, ib:GetVertexColor()) end
        hooksecurefunc(ib, "SetVertexColor", guard(function(_, r, g, bl) nameColor(b, r, g, bl) end))
        hooksecurefunc(ib, "Hide", guard(function() nameColor(b) end))
    end
    b:HookScript("OnEnter", guard(function() b.waiHover = true tileState(b) end))
    b:HookScript("OnLeave", guard(function() b.waiHover = false tileState(b) end))
    tileState(b)
    return b
end

-- Every reward button a rewards frame shows: its pool (RewardButtons) and the old global names.
function Q.rewardButtons(frame)
    local list, seen = {}, {}
    local function add(b)
        if type(b) == "table" and not seen[b] then
            seen[b] = true
            list[#list + 1] = b
        end
    end
    for _, b in ipairs(frame and K.key(frame, "RewardButtons") or {}) do add(b) end
    local n = frame and frame.GetName and frame:GetName()
    for i = 1, 12 do
        if n then add(_G[n .. "QuestInfoItem" .. i]) end
        if frame == _G.QuestInfoRewardsFrame then add(_G["QuestInfoItem" .. i]) end
    end
    return list
end

-- The chosen reward, from QuestInfoFrame.itemChoice (the dialog only; the log can't choose).
local function chosen()
    local info = rawget(_G, "QuestInfoFrame")
    local id = info and not info.questLog and info.itemChoice
    for _, b in ipairs(Q.rewardButtons(_G.QuestInfoRewardsFrame)) do
        local on = type(id) == "number" and id > 0 and b.type == "choice" and b.GetID and b:GetID() == id or false
        if b.waiChosen ~= on then
            b.waiChosen = on
            tileState(b)
        end
    end
    -- Blizzard's highlight is a parchment glow: the tile's own frame shows the pick instead.
    K.hide(_G.QuestInfoItemHighlight)
end
Q.chosen = chosen

-- Quest text ---------------------------------------------------------------------------------------
-- QuestInfo's strings are shared by the dialog and the log's details pane (QuestInfoFrame is
-- reparented between them), so one pass styles both.

local TITLES = { "QuestInfoTitleHeader", "QuestProgressTitleText" }
local HEADINGS = {
    "QuestInfoDescriptionHeader", "QuestInfoObjectivesHeader", "QuestInfoRewardsFrame.Header",
    "MapQuestInfoRewardsFrame.Header", "QuestProgressRequiredItemsText", "CurrentQuestsText", "AvailableQuestsText",
    "QuestTitleText",
}
local BODY = {
    "QuestInfoDescriptionText", "QuestInfoObjectivesText", "QuestInfoRewardText", "QuestProgressText", "GreetingText",
}
local HINTS = {
    "QuestInfoGroupSize", "QuestInfoQuestType", "QuestInfoRewardsFrame.ItemChooseText",
    "QuestInfoRewardsFrame.ItemReceiveText", "QuestInfoRewardsFrame.PlayerTitleText",
    "QuestInfoRewardsFrame.XPFrame.ReceiveText", "QuestInfoXPFrame.ReceiveText", "QuestInfoSpellObjectiveLearnLabel",
    "QuestProgressRequiredMoneyText", "MapQuestInfoRewardsFrame.ItemChooseText", "MapQuestInfoRewardsFrame.ItemReceiveText",
}

-- Section headings get a faded gold rule under them, shown with the heading.
local rules = {}
local function underline(fs)
    if not fs or not fs.GetParent then return end
    local r = rules[fs]
    if not r then
        local parent = fs:GetParent()
        if not (parent and parent.CreateTexture) then return end
        r = Q.rule(parent, 0.5)
        r:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
        r:SetWidth(140)
        rules[fs] = r
    end
    r:SetShown(fs:IsShown() and true or false)
end

-- Objective lines: Blizzard greys finished ones (on parchment and in the contrast mode alike), so a
-- grey line reads as done (subtle) and anything else as to do (off-white).
local function objectiveLine(fs)
    if not fs.GetTextColor then return end
    local r, g, b = fs:GetTextColor()
    local grey = type(r) == "number" and math.abs(r - g) < 0.05 and math.abs(g - b) < 0.05 and r > 0.1 and r < 0.8
    if not fs.waiObjectiveFont then
        fs.waiObjectiveFont = true
        Q.body(fs, 12)
    end
    K.paint(fs, grey and C.subtle or C.text)
end

local function styleFonts()
    each(TITLES, Q.heading, 15, C.gold)
    each(HEADINGS, Q.heading, 13, C.gold)
    each(BODY, Q.body, 13, C.text)
    each(HINTS, Q.body, 12, C.muted)
    each({ "QuestInfoSealFrame.Text" }, Q.heading, 13, C.goldSoft)
end

local function questText()
    styleFonts()
    for _, h in ipairs({ "QuestInfoDescriptionHeader", "QuestInfoObjectivesHeader" }) do underline(K.get(h)) end
    for i = 1, 20 do
        local line = _G["QuestInfoObjective" .. i]
        if not line then break end
        objectiveLine(line)
    end
    for _, frame in ipairs({ _G.QuestInfoRewardsFrame, _G.MapQuestInfoRewardsFrame }) do
        for _, b in ipairs(Q.rewardButtons(frame)) do Q.tile(b) end
        for _, k in ipairs({ "MoneyFrame", "XPFrame", "HonorFrame", "SkillPointFrame", "TitleFrame" }) do
            local r = K.key(frame, k)
            if r and K.icon(r) then Q.tile(r) end
        end
    end
    for i = 1, 6 do Q.tile(_G["QuestProgressItem" .. i]) end
    -- The seal on signed letters and the wax art behind it.
    local seal = _G.QuestInfoSealFrame
    if seal then K.hide(K.key(seal, "Texture")) end
    chosen()
end
Q.questText = questText

-- Blizzard colours quest text per material (parchment, stone...) on every display; ours wins after.
function Q.inkHooks()
    K.hook("QuestFrame_SetTitleTextColor", function(fs) K.paint(fs, C.gold) end)
    K.hook("QuestFrame_SetTextColor", function(fs) K.paint(fs, C.text) end)
    K.hook("QuestInfo_Display", questText)
    K.hook("QuestFrameProgressItems_Update", questText)
    K.hook("QuestInfo_ShowRewards", questText)
    K.hook("QuestInfoItem_OnClick", chosen)
end

-- The quest dialog ----------------------------------------------------------------------------------

local PANELS = { "QuestFrameDetailPanel", "QuestFrameProgressPanel", "QuestFrameRewardPanel", "QuestFrameGreetingPanel" }
local SCROLLS = { "QuestDetailScrollFrame", "QuestProgressScrollFrame", "QuestRewardScrollFrame", "QuestGreetingScrollFrame" }
local PANEL_ART = { "Bg", "SealMaterialBG", "MaterialTopLeft", "MaterialTopRight", "MaterialBotLeft", "MaterialBotRight" }
-- Left: the call to action; right: the way out. Blizzard's sides, so twenty years of habit still work.
local PRIMARY = { "QuestFrameAcceptButton", "QuestFrameCompleteButton", "QuestFrameCompleteQuestButton" }
local SECONDARY = { "QuestFrameDeclineButton", "QuestFrameGoodbyeButton", "QuestFrameCancelButton", "QuestFrameGreetingGoodbyeButton" }

-- The NPC's model beside the dialog (some quests): slate panel, name in gold, text in Geist.
local function model()
    local scene = _G.QuestModelScene or _G.QuestNPCModel
    if not scene or scene.waiSkin then return end
    scene.waiSkin = "questModel"
    K.strip(scene)
    K.hide(K.key(scene, "BorderFrame"))
    for _, n in ipairs({ "QuestNPCModelBg", "QuestNPCModelTopBg", "QuestNPCModelShadowOverlay", "QuestNPCModelNameplate",
        "QuestNPCModelBlankNameplate", "QuestNPCModelTextTopBorder" }) do K.hide(_G[n]) end
    scene.waiPanel = E.panel(scene, "inset", alpha(C.goldDim, 0.85))
    local textFrame = _G.QuestNPCModelTextFrame or K.key(scene, "ModelTextFrame")
    if textFrame then
        K.strip(textFrame)
        textFrame.waiPanel = E.panel(textFrame, "panel", alpha(C.goldDim, 0.85))
    end
    Q.heading(_G.QuestNPCModelNameText, 13, C.gold)
    Q.body(_G.QuestNPCModelText, 12)
    local scroll = _G.QuestNPCModelTextScrollFrame
    if scroll then K.scroll(K.key(scroll, "ScrollBar") or _G.QuestNPCModelTextScrollFrameScrollBar) end
end

-- The greeting page (an NPC with several quests): titles as list rows, Blizzard's scrolled-paper
-- break as a faded rule.
local function greeting()
    local panel = _G.QuestFrameGreetingPanel
    if not panel then return end
    local rows = {}
    local pool = K.key(panel, "titleButtonPool")
    if pool and pool.EnumerateActive then
        for b in pool:EnumerateActive() do rows[#rows + 1] = b end
    end
    for i = 1, 32 do
        local b = _G["QuestTitleButton" .. i]
        if not b then break end
        rows[#rows + 1] = b
    end
    for _, b in ipairs(rows) do
        Q.row(b, { disc = 18 })
        local fs = b.GetFontString and b:GetFontString()
        if fs then K.paint(fs, C.text) end
        local light = b.GetText and Q.lighten(b:GetText())
        if light then b:SetText(light) end
    end
    local brk = _G.QuestGreetingFrameHorizontalBreak
    if brk then
        K.hide(brk)
        if not panel.waiBreak and brk.GetParent then
            panel.waiBreak = Q.rule(brk:GetParent(), 0.6)
            panel.waiBreak:SetPoint("LEFT", brk, "LEFT", 0, 0)
            panel.waiBreak:SetPoint("RIGHT", brk, "RIGHT", 0, 0)
        end
        if panel.waiBreak then panel.waiBreak:SetShown(brk:IsShown() and true or false) end
    end
    styleFonts()
end
Q.greeting = greeting

-- "Ask wai" (ask.lua) as a pill in the title bar: an outline with wai's ringed portrait, so the
-- gold fill stays the dialog's own call to action.
local function askButton(f)
    local ask = ns.ask
    if f.waiAsk or not (ask and ask.questDialog) then return end
    local b = T.button(f, "outline", "Ask wai", { height = 20, radius = 10, size = 11, padding = 38, onClick = ask.questDialog })
    b.label:ClearAllPoints()
    b.label:SetPoint("CENTER", 8, 0)
    local icon = T.portrait(b, 14, T.waiIcon)
    icon:SetPoint("LEFT", 4, 0)
    b.waiIcon = icon
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, -3)
    b:SetFrameLevel((f:GetFrameLevel() or 1) + 10)
    -- ask.lua's own gold button: hidden now and on every open, whichever of us built first.
    local function old() if ask.questButton then ask.questButton:Hide() end end
    f:HookScript("OnShow", guard(old))
    old()
    f.waiAsk = b
end

M.add("quest", {
    label = "Quest dialog",
    hint = "Details, progress, rewards and greetings on a slate page, with gold accept buttons",
    frames = { "QuestFrame" },
    apply = function(_, f)
        K.frame(f)
        Q.page(f)
        for _, n in ipairs(PANELS) do
            local p = _G[n]
            if p then
                K.strip(p)
                for _, k in ipairs(PANEL_ART) do K.hide(K.part(p, k)) end
            end
        end
        for _, n in ipairs(SCROLLS) do
            local s = _G[n]
            if s then
                K.strip(s)
                K.scroll(K.key(s, "ScrollBar") or _G[n .. "ScrollBar"])
            end
        end
        each(PRIMARY, Q.primary)
        each(SECONDARY, K.button)
        Q.inkHooks()
        questText()
        model()
        local panel = _G.QuestFrameGreetingPanel
        if panel then
            panel:HookScript("OnShow", guard(greeting))
            K.hook("QuestFrameGreetingPanel_OnShow", greeting)
            greeting()
        end
        K.hook("QuestFrame_ShowQuestPortrait", model)
        askButton(f)
        -- ask.lua builds at login; if it isn't there yet, the first open adds the pill.
        f:HookScript("OnShow", guard(function() askButton(f) end))
        K.walk(f)
    end,
})

-- The objective tracker: module headers in gold Friz with a faded gold line, objectives muted.
local function header(h)
    if not h or h.waiSkin then return end
    h.waiSkin = "trackerHeader"
    K.hide(K.key(h, "Background"))
    K.text(K.key(h, "Text"), "display", 13, C.gold)
    local rule = E.T.fadedLine(h, E.T.alpha(C.goldDim, 0.6))
    rule:SetPoint("BOTTOMLEFT", 0, 1)
    rule:SetPoint("BOTTOMRIGHT", 0, 1)
end

-- Blizzard sets a line's colour on every update and hover; Normal-coloured lines go muted after it.
local function objective(fs)
    if not fs or fs.waiObjective then return end
    fs.waiObjective = true
    local busy = false
    hooksecurefunc(fs, "SetTextColor", ns.core.guard(function(self, r, g, b)
        if busy then return end
        local normal = OBJECTIVE_TRACKER_COLOR and OBJECTIVE_TRACKER_COLOR.Normal
        if not normal or type(r) ~= "number" then return end
        if math.abs(r - normal.r) < 0.01 and math.abs(g - normal.g) < 0.01 and math.abs(b - normal.b) < 0.01 then
            busy = true
            K.paint(self, C.muted)
            busy = false
        end
    end))
end

local function block(b)
    if not b or b.waiBlock then return end
    b.waiBlock = true
    if b.ForEachUsedLine then b:ForEachUsedLine(function(line) objective(K.key(line, "Text")) end) end
    if b.AddObjective then
        hooksecurefunc(b, "AddObjective", ns.core.guard(function(self)
            local line = self.lastRegion
            if line then objective(K.key(line, "Text")) end
        end))
    end
end

local TRACKERS = { "QuestObjectiveTracker", "CampaignQuestObjectiveTracker", "AchievementObjectiveTracker",
    "BonusObjectiveTracker", "ProfessionsRecipeTracker", "ScenarioObjectiveTracker", "UIWidgetObjectiveTracker",
    "MonthlyActivitiesObjectiveTracker", "AdventureObjectiveTracker", "WorldQuestObjectiveTracker" }

M.add("tracker", {
    label = "Objective tracker",
    hint = "Gold headers and quieter objective text",
    frames = { "ObjectiveTrackerFrame", "QuestWatchFrame", "WatchFrame" },
    apply = function(_, f, path)
        if path ~= "ObjectiveTrackerFrame" then
            K.text(_G.WatchFrameTitle or _G.QuestWatchFrameTitle, "display", 13, C.gold)
            return
        end
        header(K.key(f, "Header"))
        for _, n in ipairs(TRACKERS) do
            local t = _G[n]
            if t then
                header(K.key(t, "Header"))
                if t.EnumerateActiveBlocks then t:EnumerateActiveBlocks(block) end
                if t.AddBlock then hooksecurefunc(t, "AddBlock", ns.core.guard(function(_, b) block(b) end)) end
            end
        end
    end,
})
