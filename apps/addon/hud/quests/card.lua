-- The quest card: what a click on a tracked quest opens, beside the tracker. wai's own, because
-- opening Blizzard's quest log from addon code means calling into the Mainline map (QuestMapFrame),
-- which taints it (see the world map notes in docs/HUD.md). Its buttons are the player's clicks:
-- ask wai, put wai's arrow on the quest, show it on wai's map, track or untrack it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.quests
local guard = ns.core.guard

local WIDTH, PAD = 300, 16
local card, current, anchor
local lines, buttons = {}, {}

local function color(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

local function line(i)
    if lines[i] then return lines[i] end
    local l = T.label(card, "regular", 12, C.text)
    l:SetWordWrap(true)
    lines[i] = l
    return l
end

-- Buttons in one row; those without a use for this quest drop out and the rest share the width.
local function arrange()
    local shown = {}
    for _, b in ipairs(buttons) do
        if b:IsShown() then shown[#shown + 1] = b end
    end
    local w = (WIDTH - PAD * 2 - (#shown - 1) * 6) / math.max(#shown, 1)
    for i, b in ipairs(shown) do
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", PAD + (i - 1) * (w + 6), PAD - 2)
    end
end

local function where()
    if not current then return end
    return M.where(current)
end

local function build()
    card = CreateFrame("Frame", "WaiQuestCard", UIParent)
    card:SetWidth(WIDTH)
    card:SetFrameStrata("DIALOG")
    card:SetToplevel(true)
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    T.panel(card, 10)
    card.title = T.label(card, "display", 15, C.gold)
    card.title:SetPoint("TOPLEFT", PAD, -14)
    card.title:SetPoint("RIGHT", -36, 0)
    card.title:SetWordWrap(true)
    card.sub = T.label(card, "regular", 11, C.muted)
    card.sub:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
    local close = T.button(card, "ghost", nil, { width = 22, height = 22, radius = 11, onClick = function() card:Hide() end })
    close:SetPoint("TOPRIGHT", -8, -8)
    close.label = T.label(close, "regular", 15, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    card.rule = T.fadedLine(card, T.alpha(C.goldDim, 0.7))
    card.desc = T.label(card, "regular", 12, C.muted)
    card.desc:SetWordWrap(true)
    card.desc:SetSpacing(3)
    if card.desc.SetMaxLines then card.desc:SetMaxLines(8) end

    local function add(variant, text, onClick)
        local b = T.button(card, variant, text, { height = 26, radius = 6, size = 11, onClick = guard(onClick) })
        buttons[#buttons + 1] = b
        return b
    end
    card.ask = add("gold", "Ask wai", function()
        if current and ns.ask then ns.ask.questLog(current.index) end
        card:Hide()
    end)
    card.way = add("outline", "Waypoint", function()
        local map, x, y = where()
        if not (map and ns.way) then return end
        local ok, err = ns.way.set(map, x, y, current.title)
        if not ok and err then E.print(err) end
    end)
    -- The quest on wai's map: it glides there and pulses over the spot.
    card.map = add("outline", "Map", function()
        if current and ns.worldmap then ns.worldmap.quest(current) end
    end)
    card.track = add("outline", "Untrack", function()
        if not current then return end
        M.track(current, not M.isWatched(current))
    end)
    -- Esc closes it like any window.
    tinsert(UISpecialFrames, "WaiQuestCard")
    card:SetScript("OnHide", function() current = nil end)
    card:Hide()
    M.card = card
end

-- Draws the card for `q`; keeps the description it read when it opened (reading it selects a log
-- entry, which can fire the very events that refresh the card).
local function draw(q)
    current = q
    card.title:SetText(q.title)
    local sub = {}
    if q.level then sub[#sub + 1] = "Level " .. q.level end
    if q.zone then sub[#sub + 1] = q.zone end
    if q.complete then sub[#sub + 1] = "|cff1eff00ready to turn in|r" end
    card.sub:SetText(table.concat(sub, "  ·  "))
    local y = 14 + card.title:GetStringHeight() + 4 + card.sub:GetStringHeight() + 12
    card.rule:ClearAllPoints()
    card.rule:SetPoint("TOPLEFT", PAD, -y)
    card.rule:SetPoint("TOPRIGHT", -PAD, -y)
    y = y + 10
    local objectives = q.objectives or M.objectives(q)
    for i, o in ipairs(objectives) do
        local l = line(i)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", PAD, -y)
        l:SetPoint("RIGHT", -PAD, 0)
        l:SetText(o.count and (o.text .. ": " .. o.count) or o.text)
        color(l, o.done and C.subtle or C.text)
        l:Show()
        y = y + l:GetStringHeight() + 5
    end
    for i = #objectives + 1, #lines do lines[i]:Hide() end
    card.desc:SetShown(q.description ~= nil)
    if q.description then
        card.desc:ClearAllPoints()
        card.desc:SetPoint("TOPLEFT", PAD, -(y + 6))
        card.desc:SetPoint("RIGHT", -PAD, 0)
        card.desc:SetText(q.description)
        y = y + 6 + card.desc:GetStringHeight() + 4
    end
    local map = where()
    card.ask:SetShown(ns.ask ~= nil)
    card.way:SetShown(map ~= nil and ns.way ~= nil)
    card.map:SetShown(map ~= nil and ns.worldmap ~= nil)
    card.track.label:SetText(M.isWatched(q) and "Untrack" or "Track")
    arrange()
    card:SetHeight(y + 14 + 26 + PAD)
end

-- Opens the card beside the clicked block, on whichever side of the tracker has room; a second
-- click on the same quest closes it.
function M.showCard(q, from)
    if not card then build() end
    if card:IsShown() and current and current.key == q.key then return card:Hide() end
    q.description = M.description(q)
    anchor = from or M.holder
    draw(q)
    card:ClearAllPoints()
    local x = M.holder:GetCenter()
    if x and x > UIParent:GetWidth() / 2 then
        card:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -14, 6)
    else
        card:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 14, 6)
    end
    card:Show()
    T.fadeIn(card, 0.12)
end

-- After the log changes: redraw the open quest, or close the card when it's gone from the log.
function M.refreshCard()
    if not (card and card:IsShown() and current) then return end
    for _, q in ipairs(M.read()) do
        if q.key == current.key then
            q.description = current.description
            q.objectives = M.objectives(q)
            return draw(q)
        end
    end
    card:Hide()
end
