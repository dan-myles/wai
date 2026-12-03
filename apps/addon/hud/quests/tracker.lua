-- The tracker: a QUESTS header, zone sections and one block per quest (level, gold title, objectives
-- with their counts right-aligned, a thin progress line). No panel behind it, like the game's own:
-- text with the display shadow reads over the world, and a 7% gold wash marks the hovered quest.
-- It lives inside a fixed-size holder (the "Quests" mover), anchored to its top, so it grows down.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.quests
local guard = ns.core.guard

local holder, content, header, more
local sections, blocks = {}, {}
local collapsed = {} -- section and quest keys the player folded this session
local all = false    -- the whole tracker folded from its header
M.blocks = blocks

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

local function levelColor(level)
    local c = level and M.call(GetQuestDifficultyColor, level)
    if type(c) == "table" and M.num(c.r) then return { c.r, c.g, c.b, 1 } end
    return C.muted
end

-- A header line: an uppercase goldDim label, a faded rule and a count. Clicking folds what's under it.
local function headerRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(18)
    r:RegisterForClicks("LeftButtonUp")
    r.label = E.text(r, "display", 10, C.goldDim)
    r.label:SetPoint("LEFT", 0, 0)
    r.count = E.text(r, "regular", 10, C.subtle)
    r.count:SetPoint("RIGHT", 0, 0)
    r.count:SetJustifyH("RIGHT")
    r.rule = T.fadedLine(r, T.alpha(C.goldDim, 0.55))
    r.rule:SetPoint("LEFT", r.label, "RIGHT", 8, 0)
    r.rule:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
    r:SetScript("OnEnter", function(self) color(self.label, C.goldSoft) end)
    r:SetScript("OnLeave", function(self) color(self.label, C.goldDim) end)
    return r
end

local function setHeader(r, title, count, folded)
    r.label:SetText(title:upper())
    r.count:SetText(folded and (count .. "  +") or tostring(count))
end

local function line(b, i)
    if b.lines[i] then return b.lines[i] end
    local l = {}
    l.dot = T.dot(b, 4, C.muted, "ARTWORK")
    l.text = E.text(b, "regular", 11, C.text)
    l.count = E.text(b, "regular", 11, C.muted)
    l.count:SetJustifyH("RIGHT")
    b.lines[i] = l
    return l
end

local function askButton(b)
    local a = CreateFrame("Button", nil, b)
    a:SetSize(16, 16)
    a:SetPoint("TOPRIGHT", 0, -1)
    a.portrait = T.portrait(a, 16, T.waiIcon)
    a.portrait:SetPoint("CENTER")
    a:SetAlpha(0)
    a:SetScript("OnClick", guard(function()
        if b.quest and ns.ask then ns.ask.questLog(b.quest.index) end
    end))
    a:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        b.wash:Show()
        T.tooltip(self, "Ask wai", "How to do this quest, or where to turn it in.")
    end)
    a:SetScript("OnLeave", function(self)
        if not b:IsMouseOver() then
            self:SetAlpha(0)
            b.wash:Hide()
        end
        GameTooltip:Hide()
    end)
    return a
end

local function block(i)
    if blocks[i] then return blocks[i] end
    local b = CreateFrame("Button", nil, content)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.wash = T.solid(b, "BACKGROUND", T.alpha(C.gold, 0.07))
    b.wash:SetPoint("TOPLEFT", -4, 2)
    b.wash:SetPoint("BOTTOMRIGHT", 4, -2)
    b.wash:Hide()
    b.level = E.text(b, "display", 11, C.muted)
    b.level:SetPoint("TOPLEFT", 0, 0)
    b.title = E.text(b, "display", 12, C.gold)
    b.title:SetPoint("TOPRIGHT", -20, 0)
    b.track = T.solid(b, "ARTWORK", C.line)
    b.track:SetHeight(2)
    b.fill = T.solid(b, "OVERLAY", C.goldSoft)
    b.fill:SetHeight(2)
    b.fill:SetPoint("LEFT", b.track, "LEFT")
    b.lines = {}
    b.ask = askButton(b)
    b:SetScript("OnClick", guard(function(self, button)
        local q = self.quest
        if not q then return end
        if button == "RightButton" then
            collapsed[q.key] = not collapsed[q.key] or nil
            return M.render()
        end
        if IsShiftKeyDown() then return M.track(q, false) end
        M.showCard(q, self)
    end))
    b:SetScript("OnEnter", function(self)
        self.wash:Show()
        self.ask:SetAlpha(1)
    end)
    b:SetScript("OnLeave", function(self)
        if self.ask:IsMouseOver() then return end
        self.wash:Hide()
        self.ask:SetAlpha(0)
    end)
    blocks[i] = b
    return b
end

-- Fills a quest block and returns its height.
local function fill(b, q, db)
    local size = db.size
    b.quest = q
    b.level:SetFontObject(T.font("display", size - 1))
    b.title:SetFontObject(T.font("display", size))
    b.level:SetShown(db.levels and q.level ~= nil)
    if db.levels and q.level then
        b.level:SetText("[" .. q.level .. "]")
        color(b.level, levelColor(q.level))
        b.title:SetPoint("TOPLEFT", b.level, "TOPRIGHT", 4, 0)
    else
        b.title:SetPoint("TOPLEFT", 0, 0)
    end
    b.title:SetText(q.title)
    local y = size + 5
    local rows = {}
    if q.complete then
        rows[1] = { text = "Ready to turn in", tint = C.uncommon }
    elseif q.failed then
        rows[1] = { text = "Failed", tint = C.red }
    elseif not collapsed[q.key] then
        rows = q.objectives or {}
    end
    local have, need = 0, 0
    for i, o in ipairs(rows) do
        local l = line(b, i)
        local done = o.done
        local ink = o.tint or (done and db.dimDone and C.subtle) or C.text
        l.text:SetFontObject(T.font("regular", size - 1))
        l.count:SetFontObject(T.font("regular", size - 1))
        l.dot:ClearAllPoints()
        l.dot:SetPoint("TOPLEFT", 3, -y - math.floor((size - 1) / 2) + 1)
        l.dot:SetVertexColor(unpack(o.tint or (done and T.alpha(C.uncommon, 0.75)) or C.muted))
        l.text:ClearAllPoints()
        l.text:SetPoint("TOPLEFT", 12, -y)
        l.text:SetPoint("RIGHT", l.count, "LEFT", -6, 0)
        l.count:ClearAllPoints()
        l.count:SetPoint("TOPRIGHT", 0, -y)
        l.text:SetText(o.text)
        l.count:SetText(o.count or "")
        color(l.text, ink)
        color(l.count, done and C.subtle or C.muted)
        l.dot:Show()
        l.text:Show()
        l.count:Show()
        if o.need and o.need > 0 then
            have, need = have + math.min(o.have or 0, o.need), need + o.need
        end
        y = y + size + 4
    end
    for i = #rows + 1, #b.lines do
        local l = b.lines[i]
        l.dot:Hide()
        l.text:Hide()
        l.count:Hide()
    end
    -- A progress line only when there's something counted to show progress on.
    local bar = need > 1 and not q.complete and not collapsed[q.key]
    b.track:SetShown(bar)
    b.fill:SetShown(bar and have > 0)
    if bar then
        b.track:ClearAllPoints()
        b.track:SetPoint("TOPLEFT", 12, -y - 1)
        b.track:SetPoint("TOPRIGHT", 0, -y - 1)
        b.fill:SetWidth(math.max(1, (db.width - 12) * have / need))
        y = y + 6
    end
    b:SetHeight(y)
    return y
end

function M.layout()
    local db = M.db
    holder:SetSize(db.width, db.height)
    content:SetWidth(db.width)
    for _, b in ipairs(blocks) do b:SetWidth(db.width) end
end

function M.build()
    holder = CreateFrame("Frame", "WaiQuestTracker", UIParent)
    holder:SetSize(M.db.width, M.db.height)
    content = CreateFrame("Frame", nil, holder)
    content:SetPoint("TOPLEFT")
    content:SetSize(M.db.width, 1)
    header = headerRow(content)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetScript("OnClick", guard(function()
        all = not all
        M.render()
    end))
    more = E.text(content, "regular", 11, C.muted)
    M.holder, M.content, M.header = holder, content, header
    -- Short screens: up under the micro menu, so it ends over the damage meter.
    E.mover(holder, "Quests", "Quest tracker", { "TOPRIGHT", "TOPRIGHT", -16, E.compact and -64 or -260 })
end

local function section(i)
    if sections[i] then return sections[i] end
    local r = headerRow(content)
    r:SetScript("OnClick", guard(function(self)
        collapsed[self.key] = not collapsed[self.key] or nil
        M.render()
    end))
    sections[i] = r
    return r
end

function M.render()
    if not holder then return end
    local db = M.db
    local list, total = M.sections()
    local combat = M.fighting and db.combat or "keep"
    content:SetShown(total > 0 and combat ~= "hide")
    local folded = all or combat == "collapse"
    setHeader(header, "Quests", total, folded)
    local y, usedSections, usedBlocks, hidden = 22, 0, 0, 0
    local width = db.width
    for _, s in ipairs(folded and {} or list) do
        if s.title and #s.quests > 0 then
            usedSections = usedSections + 1
            local r = section(usedSections)
            r.key = s.key
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetWidth(width)
            setHeader(r, s.title, #s.quests, collapsed[s.key])
            r:Show()
            y = y + 22
        end
        if not collapsed[s.key] then
            for _, q in ipairs(s.quests) do
                if hidden > 0 then
                    hidden = hidden + 1
                else
                    local b = block(usedBlocks + 1)
                    b:SetWidth(width)
                    local h = fill(b, q, db)
                    -- Past the holder's height, the rest fold into one "more" line.
                    if y + h > db.height - 16 and usedBlocks > 0 then
                        hidden = 1
                        b:Hide()
                    else
                        usedBlocks = usedBlocks + 1
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", 0, -y)
                        b:Show()
                        y = y + h + 8
                    end
                end
            end
        end
    end
    for i = usedSections + 1, #sections do sections[i]:Hide() end
    for i = usedBlocks + 1, #blocks do blocks[i]:Hide() end
    more:SetShown(hidden > 0)
    if hidden > 0 then
        more:ClearAllPoints()
        more:SetPoint("TOPLEFT", 12, -y)
        more:SetText(("+%d more"):format(hidden))
        y = y + 16
    end
    content:SetHeight(y)
end
