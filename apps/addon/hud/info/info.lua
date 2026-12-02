-- Info: ElvUI-style datatexts and databars. Panels are rows of slots on movers; each slot shows one
-- datatext (texts.lua: gold, durability, fps · ms, free bag slots, clock...) as a small gold glyph and
-- muted text, with a wai tooltip on hover and an action on click. The XP, reputation and honor bars
-- are in bars.lua. Blizzard's own XP/rep bars belong to the bars module; nothing here touches them.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local guard = ns.core.guard

local SLOTS = 5

-- Every datatext a slot can show, in menu order. texts.lua fills M.texts with the implementations.
local CHOICES = {
    { "none", "Empty" }, { "gold", "Gold" }, { "durability", "Durability" }, { "system", "FPS and latency" },
    { "bags", "Free bag slots" }, { "clock", "Clock" }, { "coords", "Coordinates" }, { "xp", "Experience" },
    { "friends", "Friends online" }, { "guild", "Guild online" }, { "zone", "Zone" }, { "talents", "Talent points" },
    { "played", "Time played" }, { "rep", "Reputation" }, { "ammo", "Ammo / soul shards" },
    { "fishing", "Fishing skill" },
}

local function slotRows(panel, count)
    local rows = {}
    for i = 1, count do
        rows[#rows + 1] = { key = panel .. ".slot" .. i, type = "select", values = CHOICES, label = "Slot " .. i, hint = i == 1 and "What each slot shows, left to right." or nil }
    end
    return rows
end

local stripRows = {
    { key = "strip.enabled", type = "toggle", label = "Show the info strip", hint = "The row of gold, durability, fps and bag space at the bottom right. Off by default." },
    { key = "strip.width", type = "range", min = 120, max = 800, step = 1, label = "Width" },
    { key = "strip.backdrop", type = "toggle", label = "Background", hint = "A slate panel behind the strip." },
}
for _, r in ipairs(slotRows("strip", SLOTS)) do stripRows[#stripRows + 1] = r end
local leftRows = {
    { key = "left.enabled", type = "toggle", label = "Show the left panel", hint = "A second strip, under the chat by default." },
    { key = "left.width", type = "range", min = 120, max = 800, step = 1, label = "Width" },
    { key = "left.backdrop", type = "toggle", label = "Background" },
}
for _, r in ipairs(slotRows("left", 4)) do leftRows[#leftRows + 1] = r end

local M = E.module("info", {
    label = "Info panels",
    order = 56,
    defaults = {
        font = "geist", size = 11, glyphs = true,
        strip = { enabled = false, width = 280, backdrop = false, slot1 = "gold", slot2 = "durability", slot3 = "system", slot4 = "bags", slot5 = "none" },
        left = { enabled = false, width = 340, backdrop = true, slot1 = "clock", slot2 = "coords", slot3 = "xp", slot4 = "none" },
        clock = { realm = false, hours24 = true },
        bars = { text = "hover" },
        xp = { enabled = true, width = 624, height = 4 }, -- under the whole bottom cluster
        rep = { enabled = true, width = 400, height = 4 },
        honor = { enabled = false, width = 400, height = 4 },
    },
    options = {
        { title = "Info strip", rows = stripRows },
        { title = "Left panel", rows = leftRows },
        { title = "Text", rows = {
            { key = "font", type = "select", values = { { "geist", "Geist" }, { "friz", "Friz" } }, label = "Font" },
            { key = "size", type = "range", min = 8, max = 16, step = 1, label = "Text size" },
            { key = "glyphs", type = "toggle", label = "Gold icons", hint = "The small gold icon in front of each value." },
            { key = "clock.realm", type = "toggle", label = "Realm time", hint = "The clock shows server time instead of your computer's." },
            { key = "clock.hours24", type = "toggle", label = "24-hour clock" },
        } },
        { title = "Data bars", rows = {
            { key = "xp.enabled", type = "toggle", label = "Experience bar", hint = "A thin XP bar along the bottom of the screen, under the action bars, with your rested stretch." },
            { key = "xp.width", type = "range", min = 100, max = 1400, step = 1, label = "Experience bar width" },
            { key = "xp.height", type = "range", min = 2, max = 20, step = 1, label = "Experience bar height" },
            { key = "rep.enabled", type = "toggle", label = "Reputation bar", hint = "Shown while you watch a faction (tick it in the reputation tab)." },
            { key = "rep.width", type = "range", min = 100, max = 1400, step = 1, label = "Reputation bar width" },
            { key = "rep.height", type = "range", min = 2, max = 20, step = 1, label = "Reputation bar height" },
            { key = "honor.enabled", type = "toggle", label = "Honor bar", hint = "Only if the game tracks honor progress." },
            { key = "bars.text", type = "select", values = { { "hover", "On hover" }, { "always", "Always" }, { "never", "Never" } }, label = "Bar text", hint = "When the numbers show over the bars." },
        } },
    },
})

M.texts = {}
M.panels = {}
local reported = {}

-- Glyphs: tiny gold marks drawn from wai's textures, one per kind of datatext ---------------------

local GLYPHS = {}
local function tint(t, c) t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) return t end

GLYPHS.coin = function(f)
    T.dot(f, 9, C.goldSoft):SetPoint("CENTER")
    T.dot(f, 4, C.goldDeep, "OVERLAY"):SetPoint("CENTER")
end
GLYPHS.gear = function(f)
    local t = tint(f:CreateTexture(nil, "ARTWORK"), C.goldSoft)
    t:SetTexture(T.GEAR)
    t:SetSize(10, 10)
    t:SetPoint("CENTER")
end
GLYPHS.pulse = function(f)
    for i, h in ipairs({ 4, 8, 6 }) do
        local t = T.solid(f, "ARTWORK", C.goldSoft)
        t:SetSize(2, h)
        t:SetPoint("BOTTOMLEFT", (i - 1) * 3 + 1, 1)
    end
end
GLYPHS.bag = function(f)
    local body = CreateFrame("Frame", nil, f)
    body:SetSize(9, 7)
    body:SetPoint("BOTTOM", 0, 1)
    E.border(body, C.goldSoft)
    local handle = T.solid(f, "ARTWORK", C.goldSoft)
    handle:SetSize(4, 1)
    handle:SetPoint("BOTTOM", body, "TOP", 0, 1)
end
GLYPHS.clock = function(f)
    T.dot(f, 9, C.goldSoft):SetPoint("CENTER")
    T.dot(f, 7, C.goldDeep, "OVERLAY"):SetPoint("CENTER")
    local hand = T.solid(f, "OVERLAY", C.goldSoft)
    hand:SetSize(1, 3)
    hand:SetPoint("BOTTOM", f, "CENTER", 0, 0)
end
GLYPHS.pin = function(f)
    local t = tint(f:CreateTexture(nil, "ARTWORK"), C.goldSoft)
    t:SetTexture(T.NAV)
    t:SetSize(9, 9)
    t:SetPoint("CENTER")
end
GLYPHS.star = function(f)
    local t = T.solid(f, "ARTWORK", C.goldSoft)
    t:SetSize(6, 6)
    t:SetPoint("CENTER")
    if t.SetRotation then pcall(t.SetRotation, t, math.pi / 4) end
end
GLYPHS.people = function(f)
    T.dot(f, 5, C.goldSoft):SetPoint("TOPLEFT", 0, -1)
    T.dot(f, 5, C.goldSoft):SetPoint("TOPRIGHT", 0, -1)
    local base = T.solid(f, "ARTWORK", C.goldSoft)
    base:SetSize(10, 3)
    base:SetPoint("BOTTOM", 0, 1)
end
-- A fish: round body, square tail turned to a diamond.
GLYPHS.fish = function(f)
    T.dot(f, 7, C.goldSoft):SetPoint("LEFT", 0, 0)
    local tail = T.solid(f, "ARTWORK", C.goldSoft)
    tail:SetSize(4, 4)
    tail:SetPoint("RIGHT", -1, 0)
    if tail.SetRotation then pcall(tail.SetRotation, tail, math.pi / 4) end
end
GLYPHS.arrow = function(f)
    local t = tint(f:CreateTexture(nil, "ARTWORK"), C.goldSoft)
    t:SetTexture(T.ARROW)
    t:SetSize(9, 9)
    t:SetPoint("CENTER")
end

local function glyph(b, kind)
    for k, g in pairs(b.glyphs) do g:SetShown(k == kind) end
    if not kind or b.glyphs[kind] or not GLYPHS[kind] then return end
    local g = CreateFrame("Frame", nil, b.inner)
    g:SetSize(10, 10)
    g:SetPoint("LEFT")
    GLYPHS[kind](g)
    b.glyphs[kind] = g
end

-- Items -------------------------------------------------------------------------------------------------

-- Sizes the glyph + text group so the slot can align it left, centre or right.
local function fit(b)
    local db = M.db
    local w = math.ceil(b.text:GetStringWidth() or 0)
    b.text:ClearAllPoints()
    if db.glyphs and b.kind then
        b.text:SetPoint("LEFT", b.inner, "LEFT", 14, 0)
        w = w + 14
    else
        b.text:SetPoint("LEFT", b.inner, "LEFT", 0, 0)
    end
    b.inner:SetWidth(math.max(w, 1))
end

local function render(b)
    local dt = b.id and M.texts[b.id]
    if not dt then return end
    local ok, text, color = pcall(dt.value, M.db)
    if not ok then
        if not reported[b.id] then
            reported[b.id] = true
            ns.core.report("ui info " .. b.id .. ": " .. tostring(text))
        end
        text, color = "–", nil
    end
    local c = color or C.muted
    b.text:SetText(text or "")
    b.text:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    fit(b)
end

local function item(parent)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("AnyUp")
    b.inner = CreateFrame("Frame", nil, b)
    b.inner:SetHeight(12)
    b.glyphs = {}
    b.text = E.text(b.inner, "regular", 11, C.muted)
    b.text:SetPoint("LEFT")
    b:SetScript("OnEnter", guard(function(self)
        local dt = self.id and M.texts[self.id]
        self.text:SetTextColor(C.text[1], C.text[2], C.text[3])
        if dt and dt.tooltip then dt.tooltip(self) end
    end))
    b:SetScript("OnLeave", guard(function(self)
        GameTooltip:Hide()
        render(self)
    end))
    b:SetScript("OnClick", guard(function(self, button)
        local dt = self.id and M.texts[self.id]
        if dt and dt.click then dt.click(self, button) end
        render(self)
    end))
    return b
end

local function panel(name, label, key, default)
    local f = CreateFrame("Frame", "WaiInfo" .. name, UIParent)
    f:SetSize(280, 16)
    f:SetFrameStrata("LOW")
    f.key = key
    f.bg = E.border(f, T.alpha(C.line, 0.9), T.alpha(C.bg, 0.78))
    f.items = {}
    for i = 1, SLOTS do f.items[i] = item(f) end
    E.mover(f, name, label, default)
    M.panels[#M.panels + 1] = f
    return f
end

-- Lays a panel's slots out evenly; the first hugs the left edge, the last the right.
local function layout(f)
    local db = M.db
    local pdb = db[f.key]
    f:SetShown(pdb.enabled)
    f.bg:SetShown(pdb.backdrop)
    local h = db.size + 5
    f:SetSize(pdb.width, h)
    local ids = {}
    for i = 1, SLOTS do
        local id = pdb["slot" .. i]
        if id and id ~= "none" and M.texts[id] then ids[#ids + 1] = id end
    end
    local n = #ids
    local pad = pdb.backdrop and 6 or 0
    local cell = n > 0 and (pdb.width - pad * 2) / n or 0
    local font = T.font(db.font == "friz" and "display" or "regular", db.size)
    for i, b in ipairs(f.items) do
        b.id = ids[i]
        b:SetShown(b.id ~= nil)
        if b.id then
            local dt = M.texts[b.id]
            b.kind = dt.glyph
            glyph(b, db.glyphs and dt.glyph or nil)
            b.text:SetFontObject(font)
            b:ClearAllPoints()
            b:SetPoint("LEFT", f, "LEFT", pad + (i - 1) * cell, 0)
            b:SetSize(cell, h)
            b.inner:ClearAllPoints()
            local side = n == 1 and "CENTER" or i == 1 and "LEFT" or i == n and "RIGHT" or "CENTER"
            b.inner:SetPoint(side)
            render(b)
        end
    end
end

-- Re-renders every slot showing `id` (all slots when nil).
function M.refresh(id)
    for _, f in ipairs(M.panels) do
        if f:IsShown() then
            for _, b in ipairs(f.items) do
                if b.id and (not id or b.id == id) and b:IsShown() then render(b) end
            end
        end
    end
end

-- Events and timers ---------------------------------------------------------------------------------------

local driver = CreateFrame("Frame")
local byEvent = {}
local elapsedBy = {}

local function onEvent(_, event, ...)
    for _, id in ipairs(byEvent[event] or {}) do
        local dt = M.texts[id]
        if dt.onEvent then dt.onEvent(event, ...) end
        M.refresh(id)
    end
    if M.barEvents and M.barEvents[event] then M.updateBars() end
end

local function onUpdate(_, elapsed)
    for id, dt in pairs(M.texts) do
        if dt.every then
            elapsedBy[id] = (elapsedBy[id] or dt.every) + elapsed
            if elapsedBy[id] >= dt.every then
                elapsedBy[id] = 0
                M.refresh(id)
            end
        end
    end
end

local function listen(event)
    if byEvent[event] then return end
    byEvent[event] = {}
    -- Classic-era and Midnight clients disagree on some event names; unknown ones throw.
    pcall(driver.RegisterEvent, driver, event)
end

function M:Initialize()
    for id, dt in pairs(M.texts) do
        for _, event in ipairs(dt.events or {}) do
            listen(event)
            table.insert(byEvent[event], id)
        end
        if dt.init then dt.init() end
    end
    for event in pairs(M.barEvents or {}) do listen(event) end
    driver:SetScript("OnEvent", guard(onEvent))
    driver:SetScript("OnUpdate", guard(onUpdate))
    panel("InfoStrip", "Info strip", "strip", { "BOTTOMRIGHT", "BOTTOMRIGHT", -24, 10 })
    panel("InfoLeft", "Left info panel", "left", { "BOTTOMLEFT", "BOTTOMLEFT", 12, 6 })
    M.buildBars()
    self:Update()
end

function M:Update()
    for _, f in ipairs(M.panels) do layout(f) end
    M.updateBars()
end

-- Tooltip helper for datatexts: T.tooltip's look (gold title, muted lines) plus left/right pairs.
-- rows: strings, or { left, right, rightColor }.
function M.tip(owner, title, rows)
    T.tooltip(owner, title)
    for _, r in ipairs(rows or {}) do
        if type(r) == "table" then
            local c = r[3] or C.text
            GameTooltip:AddDoubleLine(r[1], r[2], C.muted[1], C.muted[2], C.muted[3], c[1], c[2], c[3])
        else
            GameTooltip:AddLine(r, C.muted[1], C.muted[2], C.muted[3], true)
        end
    end
    GameTooltip:Show()
end
