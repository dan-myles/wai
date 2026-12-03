-- The floating quest log: a translucent panel over the map's left side listing your quests by zone
-- (where you are first) with their objectives. Clicking a quest glides the map to it and pulses over its
-- spot; the header folds the panel to one line. It reads the quest tracker's own reader
-- (hud/quests/quests.lua), so the two always agree, and it never opens Blizzard's quest log
-- (QuestMapFrame lives in Blizzard's map; opening it from addon code taints it, see docs/HUD.md).

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local T, C = E.T, E.C
local guard = ns.core.guard

local WIDTH, PAD, HEADER = 280, 12, 36
local panel, scroll, content, count, chevron, emptyText
local rows = { header = {}, quest = {} }
local used = { header = 0, quest = 0 }
local selected

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

local function Q() return E.modules.quests end

local function levelColor(level)
    local c = level and M.call(GetQuestDifficultyColor, level)
    if type(c) == "table" and M.usable(c.r) and type(c.r) == "number" then return { c.r, c.g, c.b, 1 } end
    return C.muted
end

-- Rows ----------------------------------------------------------------------------------------------------

local function headerRow()
    used.header = used.header + 1
    local r = rows.header[used.header]
    if r then return r end
    r = CreateFrame("Frame", nil, content)
    r:SetHeight(22)
    r.text = E.text(r, "display", 10, C.goldDim)
    r.text:SetPoint("BOTTOMLEFT", 0, 4)
    r.rule = T.solid(r, "ARTWORK", T.alpha(C.goldDim, 0.35))
    r.rule:SetHeight(1)
    r.rule:SetPoint("BOTTOMLEFT", 0, 0)
    r.rule:SetPoint("BOTTOMRIGHT", 0, 0)
    rows.header[used.header] = r
    return r
end

local function questRow()
    used.quest = used.quest + 1
    local r = rows.quest[used.quest]
    if r then return r end
    r = CreateFrame("Button", nil, content)
    r:RegisterForClicks("LeftButtonUp")
    r.bg = T.box(r, 6, C.clear)
    r.bar = T.solid(r, "ARTWORK", C.gold)
    r.bar:SetWidth(2)
    r.bar:SetPoint("TOPLEFT", -6, -3)
    r.bar:SetPoint("BOTTOMLEFT", -6, 3)
    r.level = E.text(r, "display", 11, C.muted)
    r.level:SetPoint("TOPLEFT", 0, -4)
    r.title = E.text(r, "regular", 12, C.text)
    r.title:SetPoint("TOPLEFT", 30, -4)
    r.title:SetPoint("RIGHT", -4, 0)
    r.title:SetJustifyH("LEFT")
    r.lines = {}
    r:SetScript("OnEnter", function(self)
        self.bg:SetFill(T.alpha(C.gold, 0.07))
        color(self.title, C.gold)
    end)
    r:SetScript("OnLeave", function(self)
        self.bg:SetFill(C.clear)
        color(self.title, self.q and self.q.complete and C.goldSoft or C.text)
    end)
    r:SetScript("OnClick", guard(function(self)
        if not self.q then return end
        selected = self.q.key
        M.focusQuest(self.q.id, self.q)
        M.refreshQuestLog()
    end))
    rows.quest[used.quest] = r
    return r
end

local function line(r, i)
    local l = r.lines[i]
    if not l then
        l = E.text(r, "regular", 11, C.muted)
        l:SetPoint("RIGHT", -4, 0)
        l:SetJustifyH("LEFT")
        r.lines[i] = l
    end
    l:Show()
    return l
end

-- Reading ---------------------------------------------------------------------------------------------------

-- Your quests by zone, where you are first, the rest in the log's order.
local function sections()
    local quests = Q() and Q().read and Q().read() or {}
    local here = M.call(GetZoneText)
    local out, byZone = {}, {}
    for _, q in ipairs(quests) do
        local zone = q.zone or "Other"
        if not byZone[zone] then
            byZone[zone] = { title = zone, quests = {} }
            if M.usable(here) and zone == here then table.insert(out, 1, byZone[zone]) else out[#out + 1] = byZone[zone] end
        end
        table.insert(byZone[zone].quests, q)
    end
    return out, #quests
end

-- Drawing ---------------------------------------------------------------------------------------------------

local function layout()
    used.header, used.quest = 0, 0
    local list, n = sections()
    local cap = M.call(C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept)
    count:SetText(("%d / %d"):format(n, M.usable(cap) and tonumber(cap) or 25))
    local y = 0
    local width = WIDTH - 2 * PAD
    for _, s in ipairs(list) do
        local h = headerRow()
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 0, -y)
        h:SetPoint("RIGHT", content, "RIGHT", 0, 0)
        h.text:SetText(s.title:upper())
        h:Show()
        y = y + 26
        for _, q in ipairs(s.quests) do
            local r = questRow()
            r.q = q
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 6, -y)
            r:SetWidth(width - 6)
            r.level:SetText(q.level and ("[" .. q.level .. "]") or "")
            color(r.level, levelColor(q.level))
            r.title:SetText(q.title)
            color(r.title, q.complete and C.goldSoft or C.text)
            r.bar:SetShown(selected == q.key)
            local ry = 20
            local objectives = Q().objectives and Q().objectives(q) or {}
            local i = 0
            if q.complete then
                i = 1
                local l = line(r, 1)
                l:SetPoint("TOPLEFT", 30, -ry)
                l:SetText("Ready to turn in")
                color(l, C.goldSoft)
                ry = ry + 15
            elseif q.failed then
                i = 1
                local l = line(r, 1)
                l:SetPoint("TOPLEFT", 30, -ry)
                l:SetText("Failed")
                color(l, C.danger or C.muted)
                ry = ry + 15
            else
                for _, o in ipairs(objectives) do
                    i = i + 1
                    local l = line(r, i)
                    l:SetPoint("TOPLEFT", 30, -ry)
                    l:SetText((o.count and (o.count .. "  ") or "") .. o.text)
                    color(l, o.done and C.subtle or C.muted)
                    ry = ry + 15
                end
            end
            for k = i + 1, #r.lines do r.lines[k]:Hide() end
            r:SetHeight(ry + 4)
            r:Show()
            y = y + ry + 8
        end
        y = y + 4
    end
    for i = used.header + 1, #rows.header do rows.header[i]:Hide() end
    for i = used.quest + 1, #rows.quest do rows.quest[i].q = nil; rows.quest[i]:Hide() end
    emptyText:SetShown(n == 0)
    if n == 0 then y = 54 end
    content:SetSize(width, math.max(1, y))
    return y
end

-- The panel's height follows its content, up to the map's height less room for the controls.
local function fit(height)
    local room = (M.viewport:GetHeight() or 600) - 140
    if M.db.questsFolded then
        panel:SetHeight(HEADER)
        scroll:Hide()
        chevron:SetRotation(math.pi / 2)
        return
    end
    chevron:SetRotation(0)
    scroll:Show()
    panel:SetHeight(math.max(HEADER + 40, math.min(room, HEADER + height + PAD)))
    local max = math.max(0, height - scroll:GetHeight())
    if scroll:GetVerticalScroll() > max then scroll:SetVerticalScroll(max) end
end

local pending = false
-- Quest events come in bursts; redraw once per burst, and only while the map shows the log.
function M.refreshQuestLog()
    if not (panel and panel:IsShown() and M.frame:IsShown()) then return end
    if pending then return end
    pending = true
    C_Timer.After(0.05, guard(function()
        pending = false
        if not panel:IsShown() then return end
        fit(M.db.questsFolded and 0 or layout())
    end))
end

function M.applyQuestLog()
    if not panel then return end
    panel:SetShown(M.db.questLog)
    M.refreshQuestLog()
end

-- Folds or unfolds the panel. The quest log key opens the map with it unfolded.
function M.foldQuestLog(folded)
    E.set("worldmap.questsFolded", folded)
end

function M.buildQuestLog(viewport)
    panel = CreateFrame("Frame", "WaiWorldMapQuests", viewport)
    panel:SetFrameLevel(viewport:GetFrameLevel() + 48)
    panel:SetWidth(WIDTH)
    panel:SetPoint("TOPLEFT", 14, -72)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function() end) -- the wheel over the panel never zooms the map
    T.box(panel, 10, T.alpha(C.bg, 0.8), T.alpha(C.line, 0.9))
    M.questPanel = panel

    local head = CreateFrame("Button", nil, panel)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(HEADER)
    head:RegisterForClicks("LeftButtonUp")
    local title = E.text(head, "display", 12, C.gold)
    title:SetPoint("LEFT", PAD, 0)
    title:SetText("Quests")
    count = E.text(head, "regular", 11, C.muted)
    count:SetPoint("LEFT", title, "RIGHT", 8, 0)
    chevron = head:CreateTexture(nil, "OVERLAY")
    chevron:SetTexture(T.ARROW)
    chevron:SetSize(9, 9)
    chevron:SetPoint("RIGHT", -PAD, 0)
    chevron:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    head:SetScript("OnClick", guard(function() M.foldQuestLog(not M.db.questsFolded) end))
    head:SetScript("OnEnter", function(self)
        chevron:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
        T.tooltip(self, M.db.questsFolded and "Show your quests" or "Fold the quest log")
    end)
    head:SetScript("OnLeave", function()
        chevron:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
        GameTooltip:Hide()
    end)
    M.questHead = head

    scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", PAD, -HEADER)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 2 * PAD, 1)
    scroll:SetScrollChild(content)

    emptyText = E.text(content, "regular", 12, C.muted)
    emptyText:SetPoint("TOPLEFT", 0, -6)
    emptyText:SetWidth(WIDTH - 2 * PAD)
    emptyText:SetWordWrap(true)
    emptyText:SetJustifyH("LEFT")
    emptyText:SetText("No quests yet. Talk to characters with a ! over their head.")
    emptyText:Hide()

    panel:SetScript("OnShow", guard(function() M.refreshQuestLog() end))
    M.questRows = rows.quest
end
