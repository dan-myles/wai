-- The floating quest log: a panel over the map's left side listing your quests by zone (where you are
-- first) with their objectives, in the gear window's language: a hairline slate panel with a faint gold
-- sheen, zone sections as goldDim Friz caps over a faded rule with a count (click to fold), quest
-- levels in their difficulty colour, objectives with their count and a thin progress line, a check on
-- the done ones. No pills. Clicking a quest glides the map to it and pulses over its spot; the header
-- folds the whole panel to one line.
--
-- It reads the quest tracker's own reader (hud/quests/quests.lua), so the two always agree, and it never
-- opens Blizzard's quest log (QuestMapFrame lives in Blizzard's map; opening it from addon code taints
-- it, see docs/HUD.md).

local _, ns = ...
local E = ns.E
local M = E.modules.worldmap
local T, C = E.T, E.C
local guard = ns.core.guard

local WIDTH, PAD, HEADER = 300, 14, 40
local LEVEL = 26 -- the level column
local CHECK = "Interface\\AddOns\\wai\\hud\\gear\\media\\check.tga"
local panel, scroll, content, count, chevron, emptyText
local rows = { section = {}, quest = {} }
local used = { section = 0, quest = 0 }
local selected
local folded = {} -- zone sections folded this session

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

local function Q() return E.modules.quests end

local function levelColor(level)
    local c = level and M.call(GetQuestDifficultyColor, level)
    if type(c) == "table" and M.usable(c.r) and type(c.r) == "number" then return { c.r, c.g, c.b, 1 } end
    return C.muted
end

-- Rows ----------------------------------------------------------------------------------------------------

-- A zone section: caps label, a faded rule running right, the count; a click folds it.
local function sectionRow()
    used.section = used.section + 1
    local r = rows.section[used.section]
    if r then return r end
    r = CreateFrame("Button", nil, content)
    r:SetHeight(26)
    r:RegisterForClicks("LeftButtonUp")
    r.label = E.text(r, "display", 10, C.goldDim)
    r.label:SetPoint("BOTTOMLEFT", 0, 6)
    r.count = E.text(r, "regular", 10, C.subtle)
    r.count:SetPoint("BOTTOMRIGHT", 0, 6)
    r.count:SetJustifyH("RIGHT")
    r.line = T.fadedLine(r, T.alpha(C.goldDim, 0.55))
    r.line:SetPoint("LEFT", r.label, "RIGHT", 8, 0)
    r.line:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
    r:SetScript("OnEnter", function(self) color(self.label, C.gold) end)
    r:SetScript("OnLeave", function(self) color(self.label, C.goldDim) end)
    r:SetScript("OnClick", guard(function(self)
        folded[self.zone] = not folded[self.zone] or nil
        M.refreshQuestLog()
    end))
    rows.section[used.section] = r
    return r
end

local function questRow()
    used.quest = used.quest + 1
    local r = rows.quest[used.quest]
    if r then return r end
    r = CreateFrame("Button", nil, content)
    r:RegisterForClicks("LeftButtonUp")
    r.wash = T.solid(r, "BACKGROUND", T.alpha(C.gold, 0.06))
    r.wash:SetAllPoints()
    r.wash:Hide()
    r.bar = T.solid(r, "ARTWORK", C.goldSoft)
    r.bar:SetWidth(2)
    r.bar:SetPoint("TOPLEFT", 0, -2)
    r.bar:SetPoint("BOTTOMLEFT", 0, 2)
    r.level = E.text(r, "display", 12, C.muted)
    r.level:SetPoint("TOPRIGHT", r, "TOPLEFT", LEVEL - 4, -5)
    r.level:SetJustifyH("RIGHT")
    r.title = E.text(r, "regular", 12, C.text)
    r.title:SetPoint("TOPLEFT", LEVEL + 4, -5)
    r.title:SetPoint("RIGHT", -20, 0)
    r.title:SetJustifyH("LEFT")
    -- A finished quest: a gold "?" at the end, as the game marks turn-ins.
    r.turnin = E.text(r, "display", 14, C.gold)
    r.turnin:SetPoint("TOPRIGHT", -4, -3)
    r.turnin:SetText("?")
    r.lines = {}
    r:SetScript("OnEnter", function(self)
        self.wash:Show()
        color(self.title, C.gold)
    end)
    r:SetScript("OnLeave", function(self)
        self.wash:Hide()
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

-- An objective line: its text, its count at the right, and a thin progress line under counted ones.
local function line(r, i)
    local l = r.lines[i]
    if not l then
        l = {}
        l.text = E.text(r, "regular", 11, C.muted)
        l.text:SetJustifyH("LEFT")
        l.text:SetPoint("RIGHT", -44, 0)
        l.count = E.text(r, "regular", 11, C.subtle)
        l.count:SetJustifyH("RIGHT")
        l.count:SetPoint("RIGHT", -6, 0)
        l.count:SetPoint("TOP", l.text, "TOP")
        l.check = r:CreateTexture(nil, "ARTWORK")
        l.check:SetTexture(CHECK)
        l.check:SetSize(10, 10)
        l.check:SetPoint("RIGHT", l.text, "LEFT", -4, 0)
        l.check:SetVertexColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3])
        l.track = T.solid(r, "ARTWORK", T.alpha(C.inset, 0.9))
        l.track:SetHeight(2)
        l.fill = T.solid(r, "OVERLAY", C.goldSoft)
        l.fill:SetHeight(2)
        r.lines[i] = l
    end
    return l
end

local function hideLine(l)
    l.text:Hide()
    l.count:Hide()
    l.check:Hide()
    l.track:Hide()
    l.fill:Hide()
end

-- Lays one objective out at y in the row; returns the height it took.
local function objective(r, i, y, o, width)
    local l = line(r, i)
    l.text:ClearAllPoints()
    l.text:SetPoint("TOPLEFT", LEVEL + 4, -y)
    l.text:SetPoint("RIGHT", -44, 0)
    l.text:SetText(o.text)
    color(l.text, o.done and C.subtle or C.muted)
    l.text:Show()
    l.check:SetShown(o.done)
    l.count:SetText(o.count or "")
    color(l.count, o.done and C.subtle or C.text)
    l.count:SetShown(o.count ~= nil)
    if not (o.have and o.need and o.need > 0) then
        l.track:Hide()
        l.fill:Hide()
        return 15
    end
    local span = width - LEVEL - 4 - 6
    l.track:ClearAllPoints()
    l.track:SetPoint("TOPLEFT", LEVEL + 4, -(y + 15))
    l.track:SetWidth(span)
    l.track:Show()
    local k = math.max(0, math.min(1, o.have / o.need))
    l.fill:ClearAllPoints()
    l.fill:SetPoint("TOPLEFT", l.track, "TOPLEFT")
    l.fill:SetWidth(math.max(1, span * k))
    l.fill:SetVertexColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3], o.done and 0.5 or 1)
    l.fill:SetShown(k > 0)
    return 21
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
    used.section, used.quest = 0, 0
    local list, n = sections()
    local cap = M.call(C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept)
    count:SetText(("%d / %d"):format(n, M.usable(cap) and tonumber(cap) or 25))
    local y = 0
    local width = WIDTH - 2 * PAD
    for _, s in ipairs(list) do
        local h = sectionRow()
        h.zone = s.title
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 0, -y)
        h:SetWidth(width)
        h.label:SetText(s.title:upper())
        h.count:SetText(folded[s.title] and ("+" .. #s.quests) or tostring(#s.quests))
        h:Show()
        y = y + 28
        if not folded[s.title] then
            for _, q in ipairs(s.quests) do
                local r = questRow()
                r.q = q
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -y)
                r:SetWidth(width)
                r.level:SetText(q.level and tostring(q.level) or "")
                color(r.level, levelColor(q.level))
                r.title:SetText(q.title)
                color(r.title, q.complete and C.goldSoft or C.text)
                r.turnin:SetShown(q.complete == true)
                r.bar:SetShown(selected == q.key)
                local ry, i = 23, 0
                if q.failed then
                    i = 1
                    ry = ry + objective(r, 1, ry, { text = "Failed" }, width)
                    color(r.lines[1].text, C.danger or C.muted)
                elseif not q.complete then
                    for _, o in ipairs(Q().objectives and Q().objectives(q) or {}) do
                        i = i + 1
                        ry = ry + objective(r, i, ry, o, width)
                    end
                end
                for k = i + 1, #r.lines do hideLine(r.lines[k]) end
                r:SetHeight(ry + 4)
                r:Show()
                y = y + ry + 6
            end
        end
        y = y + 2
    end
    for i = used.section + 1, #rows.section do rows.section[i]:Hide() end
    for i = used.quest + 1, #rows.quest do rows.quest[i].q = nil; rows.quest[i]:Hide() end
    emptyText:SetShown(n == 0)
    if n == 0 then y = 48 end
    content:SetSize(width, math.max(1, y))
    return y
end

-- The panel's height follows its content, up to the map's height less room for the controls.
local function fit(height)
    local room = (M.viewport:GetHeight() or 600) - 140
    if M.db.questsFolded then
        panel:SetHeight(HEADER)
        scroll:Hide()
        panel.rule:Hide()
        chevron:SetRotation(math.pi / 2)
        return
    end
    chevron:SetRotation(0)
    scroll:Show()
    panel.rule:Show()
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
function M.foldQuestLog(on)
    E.set("worldmap.questsFolded", on)
end

function M.buildQuestLog(viewport)
    panel = CreateFrame("Frame", "WaiWorldMapQuests", viewport)
    panel:SetFrameLevel(viewport:GetFrameLevel() + 48)
    panel:SetWidth(WIDTH)
    panel:SetPoint("TOPLEFT", 14, -72)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function() end) -- the wheel over the panel never zooms the map
    E.shadow(panel, 0.7)
    E.border(panel, C.line, T.alpha(C.panel, 0.9))
    local sheen = panel:CreateTexture(nil, "BACKGROUND", nil, 3)
    sheen:SetTexture(T.SOLID)
    sheen:SetPoint("TOPLEFT", 1, -1)
    sheen:SetPoint("TOPRIGHT", -1, -1)
    sheen:SetHeight(HEADER)
    T.gradient(sheen, "VERTICAL", T.alpha(C.gold, 0), T.alpha(C.gold, 0.06))
    M.questPanel = panel

    local head = CreateFrame("Button", nil, panel)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(HEADER)
    head:RegisterForClicks("LeftButtonUp")
    local title = E.text(head, "display", 14, C.gold)
    title:SetPoint("LEFT", PAD, 0)
    title:SetText("Quests")
    chevron = head:CreateTexture(nil, "OVERLAY")
    chevron:SetTexture(T.ARROW)
    chevron:SetSize(9, 9)
    chevron:SetPoint("RIGHT", -PAD, 0)
    chevron:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    count = E.text(head, "regular", 11, C.muted)
    count:SetPoint("RIGHT", chevron, "LEFT", -10, 0)
    head:SetScript("OnClick", guard(function() M.foldQuestLog(not M.db.questsFolded) end))
    head:SetScript("OnEnter", function(self)
        chevron:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
        T.tooltip(self, M.db.questsFolded and "Show your quests" or "Fold the quest log",
            "Click a quest to go to it on the map. Click a zone to fold it.")
    end)
    head:SetScript("OnLeave", function()
        chevron:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
        GameTooltip:Hide()
    end)
    M.questHead = head
    panel.rule = T.fadedLine(panel, T.alpha(C.goldDim, 0.6))
    panel.rule:SetPoint("TOPLEFT", PAD, -HEADER)
    panel.rule:SetPoint("TOPRIGHT", -PAD, -HEADER)

    scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", PAD, -HEADER - 2)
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
    emptyText:SetPoint("TOPLEFT", 0, -10)
    emptyText:SetWidth(WIDTH - 2 * PAD)
    emptyText:SetWordWrap(true)
    emptyText:SetJustifyH("LEFT")
    emptyText:SetText("No quests yet. Characters with a gold ! over their head have work for you.")
    emptyText:Hide()

    panel:SetScript("OnShow", guard(function() M.refreshQuestLog() end))
    M.questRows = rows.quest
    M.questSections = rows.section
end
