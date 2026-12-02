-- Quests and reading: the quest dialog, gossip, the quest log (Forever's is the Mainline one inside
-- the world map, QuestMapFrame), the objective tracker, books and letters, charters. Their text is
-- coloured for parchment, so once the parchment goes it's recoloured: titles gold, body off-white.

local _, ns = ...
local E = ns.E
local C = E.C
local K = ns.skinKit
local M = E.modules.skins

local TITLES = {
    "QuestInfoTitleHeader", "QuestInfoDescriptionHeader", "QuestInfoObjectivesHeader", "QuestInfoRewardsFrame.Header",
    "QuestProgressTitleText", "QuestProgressRequiredItemsText", "CurrentQuestsText", "AvailableQuestsText",
    "QuestTitleText", "MapQuestInfoRewardsFrame.Header",
}
local BODY = {
    "QuestInfoDescriptionText", "QuestInfoObjectivesText", "QuestInfoGroupSize", "QuestInfoRewardText",
    "QuestInfoRewardsFrame.ItemChooseText", "QuestInfoRewardsFrame.ItemReceiveText", "QuestInfoRewardsFrame.PlayerTitleText",
    "QuestInfoRewardsFrame.XPFrame.ReceiveText", "QuestInfoSpellObjectiveLearnLabel", "QuestInfoQuestType",
    "QuestProgressText", "QuestProgressRequiredMoneyText", "GreetingText", "QuestInfoXPFrame.ReceiveText",
}

local function rewards(frame)
    if not frame then return end
    for _, b in ipairs(K.key(frame, "RewardButtons") or {}) do K.item(b, { wide = true }) end
    for _, k in ipairs({ "MoneyFrame", "XPFrame", "HonorFrame", "SkillPointFrame", "ArtifactXPFrame", "TitleFrame" }) do
        local r = K.key(frame, k)
        if r and K.icon(r) then K.item(r, { wide = true }) end
    end
end

local function questText()
    K.ink(TITLES, C.gold)
    K.ink(BODY, C.text)
    for i = 1, 12 do
        local line = _G["QuestInfoObjective" .. i]
        if line then K.paint(line, C.muted) end
    end
    rewards(_G.QuestInfoRewardsFrame)
    rewards(_G.MapQuestInfoRewardsFrame)
    for i = 1, 6 do K.item(_G["QuestProgressItem" .. i], { wide = true }) end
    for i = 1, 12 do K.item(_G["QuestInfoItem" .. i], { wide = true }) end
end

-- Blizzard colours quest text per material (parchment, stone...); ours wins after it.
local function inkHooks()
    K.hook("QuestFrame_SetTitleTextColor", function(fs) K.paint(fs, C.gold) end)
    K.hook("QuestFrame_SetTextColor", function(fs) K.paint(fs, C.text) end)
    K.hook("QuestInfo_Display", questText)
    K.hook("QuestFrameProgressItems_Update", questText)
    K.hook("QuestInfo_ShowRewards", questText)
end

local PANELS = { "QuestFrameDetailPanel", "QuestFrameProgressPanel", "QuestFrameRewardPanel", "QuestFrameGreetingPanel" }
local SCROLLS = { "QuestDetailScrollFrame", "QuestProgressScrollFrame", "QuestRewardScrollFrame", "QuestGreetingScrollFrame" }

M.add("quest", {
    label = "Quest dialog",
    hint = "Details, progress and rewards, with reward items in quality borders",
    frames = { "QuestFrame" },
    apply = function(_, f)
        K.frame(f)
        for _, n in ipairs(PANELS) do
            local p = _G[n]
            if p then
                K.strip(p)
                K.hide(K.key(p, "SealMaterialBG"))
                K.hide(K.key(p, "Bg"))
            end
        end
        for _, n in ipairs(SCROLLS) do
            local s = _G[n]
            if s then
                K.strip(s)
                K.scroll(K.key(s, "ScrollBar") or _G[n .. "ScrollBar"])
            end
        end
        inkHooks()
        questText()
        K.walk(f)
    end,
})

-- Gossip options are a ScrollBox of buttons whose text is set for parchment: dark quest blue
-- becomes a readable blue, everything else off-white.
local function gossipRow(row)
    if K.key(row, "GreetingText") then K.paint(K.key(row, "GreetingText"), C.text) end
    local fs = row.GetFontString and row:GetFontString()
    if not fs then return end
    K.paint(fs, C.text)
    local text = fs:GetText()
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    local light = text:gsub("|c[fF][fF]0008[eE]8", "|cff7fbfff"):gsub("|c[fF][fF]000000", "|cffece6d6")
    if light ~= text then row:SetText(light) end
end

M.add("gossip", {
    label = "Gossip",
    frames = { "GossipFrame" },
    apply = function(_, f)
        K.frame(f)
        K.hide(K.key(f, "Background"))
        local panel = K.key(f, "GreetingPanel")
        if panel then
            K.strip(panel)
            K.scroll(K.key(panel, "ScrollBar"))
            K.button(K.key(panel, "GoodbyeButton"))
            local box = K.key(panel, "ScrollBox")
            -- Rows are pooled and get new text each time it opens: recolour on every update.
            if box and box.ForEachFrame then
                local each = ns.core.guard(function() box:ForEachFrame(gossipRow) end)
                if box.Update then hooksecurefunc(box, "Update", each) end
                each()
            end
        end
        K.walk(f)
    end,
})

M.add("questlog", {
    label = "Quest log",
    hint = "The quest list and details beside the world map",
    frames = { "QuestMapFrame", "QuestLogFrame", "QuestLogDetailFrame" },
    apply = function(_, f, path)
        inkHooks()
        if path ~= "QuestMapFrame" then
            K.frame(f)
            K.walk(f)
            return
        end
        K.hide(K.key(f, "Background"))
        local details = K.key(f, "DetailsFrame")
        if details then
            K.strip(details)
            for _, k in ipairs({ "Bg", "SealMaterialBG", "BackFrame" }) do K.hide(K.key(details, k)) end
            if K.key(details, "BackFrame") then K.strip(K.key(details, "BackFrame")) end
            if K.key(details, "RewardsFrameContainer") then K.strip(K.key(details, "RewardsFrameContainer")) end
            if K.key(details, "ScrollFrame") then K.scroll(K.key(K.key(details, "ScrollFrame"), "ScrollBar")) end
        end
        local list = _G.QuestScrollFrame
        if list then
            K.hide(K.key(list, "Background"))
            K.scroll(K.key(list, "ScrollBar"))
            K.edit(K.key(list, "SearchBox"))
        end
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

-- Books, plaques and letters read from the world.
M.add("itemtext", {
    label = "Books and letters",
    frames = { "ItemTextFrame" },
    apply = function(_, f)
        K.frame(f)
        for _, n in ipairs({ "ItemTextMaterialTopLeft", "ItemTextMaterialTopRight", "ItemTextMaterialBotLeft",
            "ItemTextMaterialBotRight" }) do K.hide(_G[n]) end
        local scroll = _G.ItemTextScrollFrame
        if scroll then
            K.strip(scroll)
            K.scroll(K.key(scroll, "ScrollBar") or _G.ItemTextScrollFrameScrollBar)
        end
        local page = _G.ItemTextPageText
        local function ink()
            if not page then return end
            -- SimpleHTML takes a text type; plain FontStrings don't.
            for _, kind in ipairs({ "P", "H1", "H2", "H3" }) do
                pcall(page.SetTextColor, page, kind, C.text[1], C.text[2], C.text[3])
            end
        end
        ink()
        f:HookScript("OnEvent", ns.core.guard(ink))
        K.walk(f)
    end,
})

local function charter(names)
    return function(_, f)
        K.frame(f)
        K.ink(names, C.text)
        K.walk(f)
    end
end

M.add("petition", {
    label = "Charters",
    frames = { "PetitionFrame" },
    apply = charter({ "PetitionFrameCharterTitle", "PetitionFrameCharterName", "PetitionFrameMasterTitle",
        "PetitionFrameMasterName", "PetitionFrameMemberTitle", "PetitionFrameInstructions" }),
})

M.add("registrar", {
    label = "Guild registrar",
    frames = { "GuildRegistrarFrame" },
    apply = charter({ "GuildRegistrarText", "GuildRegistrarPurchaseText", "AvailableServicesText" }),
})
