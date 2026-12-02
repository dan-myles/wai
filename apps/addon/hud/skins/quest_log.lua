-- The quest log. Forever loads the Mainline one: QuestMapFrame, docked inside Blizzard's world map
-- (which still opens for the log and quest links; wai's own map is hud/worldmap). The list
-- (QuestScrollFrame) is drawn from frame pools on every QuestLogQuests_Update: headers become gold
-- Friz labels over a faded rule, titles list rows. The details pane is QuestInfo, styled with the
-- dialog (quest.lua), plus the Abandon / Share / Track bar. QuestLogPopupDetailFrame is the same
-- details in a window of its own; QuestLogFrame is the pre-Mainline log, for clients that have it.
--
-- Only alpha, colours and our own regions: the gamepad interface reads this map's frames from secure
-- code, so nothing here resizes, re-anchors or writes Blizzard's fields.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local Q = ns.questSkin
local M = E.modules.skins

local alpha = T.alpha

-- A collapsible zone header: its plate goes (background, border and highlight layers; a +/- drawn as
-- artwork stays), the text turns gold, a faded rule underlines it and the +/- turns goldSoft.
local PLATE = { BACKGROUND = true, BORDER = true, HIGHLIGHT = true }
local function header(b)
    if not b or b.waiLogHeader or K.secure(b) then return end
    b.waiLogHeader = true
    for _, r in ipairs({ b:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and PLATE[r.GetDrawLayer and r:GetDrawLayer() or ""] then K.hide(r) end
    end
    K.hide(b.GetHighlightTexture and b:GetHighlightTexture())
    local text = K.key(b, "ButtonText") or K.key(b, "Text") or (b.GetFontString and b:GetFontString())
    K.paint(text, C.gold)
    local collapse = K.key(b, "CollapseButton")
    if collapse then
        local icon = K.key(collapse, "Icon")
        if icon then E.paint(icon, C.goldSoft) end
        K.hide(collapse.GetHighlightTexture and collapse:GetHighlightTexture())
    end
    local rule = Q.rule(b, 0.55)
    rule:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 2, 1)
    rule:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 1)
    b.waiRule = rule
end

local function rows()
    local list = _G.QuestScrollFrame
    if type(list) ~= "table" then return end
    for k, pool in pairs(list) do
        if type(k) == "string" and k:find("Pool$") and type(pool) == "table" and pool.EnumerateActive then
            local kind = k:lower()
            for b in pool:EnumerateActive() do
                if kind:find("header") then
                    header(b)
                elseif kind:find("title") then
                    -- Titles keep Blizzard's difficulty colours; only the row's hover is ours.
                    Q.row(b, { icon = false, text = false })
                end
            end
        end
    end
end

-- The side tabs (Quests, Map Legend) on clients that have them: a slate square, gold wash when
-- selected.
local function sideTab(tab)
    if not tab or tab.waiSideTab or K.secure(tab) then return end
    tab.waiSideTab = true
    K.hide(K.key(tab, "Background"))
    local sel = K.key(tab, "SelectedTexture")
    if sel then
        sel:SetTexture(T.SOLID)
        E.paint(sel, alpha(C.gold, 0.12))
    end
    tab.waiBorder = K.border(tab, K.rect(tab, nil, 2, -2, -2, 2), C.line, C.bg)
end

-- Abandon warns, Share and Track are plain outline buttons; the back arrow and complete bar lose art.
local function details(d)
    if not d then return end
    K.strip(d)
    for _, k in ipairs({ "Bg", "SealMaterialBG", "BorderFrame" }) do K.hide(K.key(d, k)) end
    local back = K.key(d, "BackFrame")
    if back then K.strip(back) end
    local rewards = K.key(d, "RewardsFrameContainer")
    if rewards then
        K.strip(rewards)
        K.strip(K.key(rewards, "RewardsFrame"))
    end
    K.strip(_G.MapQuestInfoRewardsFrame)
    local scroll = K.key(d, "ScrollFrame") or _G.QuestMapDetailsScrollFrame
    if scroll then
        K.strip(scroll)
        K.scroll(K.key(scroll, "ScrollBar"))
    end
    local complete = K.key(d, "CompleteQuestFrame")
    if complete then
        K.strip(complete)
        Q.primary(K.key(complete, "CompleteButton"))
    end
    Q.danger(K.key(d, "AbandonButton"))
    K.walk(d)
end

-- Boxes drawn with a NineSlice or a backdrop (the quest count): the bronze frame goes, a hairline over
-- a faint inset takes its place.
local BACKDROP = { "Center", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "TopLeftCorner", "TopRightCorner",
    "BottomLeftCorner", "BottomRightCorner" }
local function plates(f, depth)
    if not f or not f.GetChildren or depth > 4 then return end
    for _, c in ipairs({ f:GetChildren() }) do
        if not (c.waiSkin or c.waiSkip or (c.IsForbidden and c:IsForbidden()) or K.secure(c)) then
            if K.key(c, "NineSlice") or K.key(c, "TopLeftCorner") then
                c.waiSkin = "plate"
                K.hide(K.key(c, "NineSlice"))
                for _, k in ipairs(BACKDROP) do K.hide(K.key(c, k)) end
                c.waiBorder = K.border(c, nil, C.line, alpha(C.inset, 0.6))
            end
            plates(c, depth + 1)
        end
    end
end

local function questMap(f)
    K.hide(K.key(f, "Background"))
    K.hide(K.key(f, "VerticalSeparator"))
    -- Slate behind the log, a gold hairline where it meets the map.
    local fill = T.solid(f, "BACKGROUND", C.bg, -8)
    fill:SetAllPoints()
    local edge = T.solid(f, "BORDER", alpha(C.goldDim, 0.7))
    edge:SetWidth(T.px())
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    f.waiFill, f.waiEdge = fill, edge
    local list = _G.QuestScrollFrame or K.key(f, "QuestsFrame")
    if list then
        K.strip(list)
        K.hide(K.key(list, "Background"))
        K.hide(K.key(list, "BorderFrame"))
        K.hide(K.key(list, "Edge"))
        K.scroll(K.key(list, "ScrollBar"))
        K.edit(K.key(list, "SearchBox"))
    end
    plates(list, 0)
    for _, k in ipairs({ "QuestsTab", "EventsTab", "MapLegendTab" }) do sideTab(K.key(f, k)) end
    details(K.key(f, "DetailsFrame"))
    K.hook("QuestLogQuests_Update", rows)
    rows()
    K.walk(f)
end

-- The popup: the same details in a window (shift-clicking a quest with the map closed).
local function popup(f)
    K.frame(f)
    Q.page(f)
    local scroll = K.key(f, "ScrollFrame") or _G.QuestLogPopupDetailFrameScrollFrame
    if scroll then
        K.strip(scroll)
        K.scroll(K.key(scroll, "ScrollBar") or _G.QuestLogPopupDetailFrameScrollFrameScrollBar)
    end
    Q.danger(K.key(f, "AbandonButton"))
    local map = K.key(f, "ShowMapButton")
    if map then
        K.paint(K.key(map, "Text"), C.goldSoft)
        K.hide(map.GetHighlightTexture and map:GetHighlightTexture())
        K.hide(K.key(map, "Highlight"))
    end
    K.walk(f)
end

-- Dev mode: Forever's real layout of the log, for checking this skin against (WaiDB.devFrames).
K.devDump({ "QuestMapFrame", "QuestLogPopupDetailFrame" })

M.add("questlog", {
    label = "Quest log",
    hint = "The quest list and details beside the world map, and the quest popup",
    frames = { "QuestMapFrame", "QuestLogPopupDetailFrame", "QuestLogFrame", "QuestLogDetailFrame" },
    apply = function(_, f, path)
        Q.inkHooks()
        Q.questText()
        if path == "QuestMapFrame" then return questMap(f) end
        if path == "QuestLogPopupDetailFrame" then return popup(f) end
        K.frame(f)
        Q.page(f)
        K.walk(f)
    end,
})
