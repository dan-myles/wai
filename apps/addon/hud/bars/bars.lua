-- Action bars: Blizzard's own action buttons, moved into wai bars and restyled flat. Forever's
-- buttons are the retail mixin buttons and the client has no restricted snippet compiler, so
-- buttons we built ourselves couldn't page reliably; Blizzard's page (stance, stealth, possess),
-- cooldown, range-check, show procs and bind themselves. This module only owns where they sit and
-- how they look (like Dominos on retail).
--
-- bars.lua: the module, its options and the layout. buttons.lua: the button look, tints, proc glow,
-- empty slots and key labels. pet.lua: the pet and stance bars' look. blizzard.lua: retiring
-- Blizzard's bars and the vehicle exit. menu.lua: wai's own micro menu and bag bar. bind.lua:
-- keybind mode (/wai bind).

local _, ns = ...
local E = ns.E
local T = E.T
local CL = E.cluster
-- Bar 5's width and the gap to bar 6 beside it: two columns each on short screens.
local COLUMN = E.compact and 2 * CL.button + 3 * CL.gap or CL.button + CL.gap

-- Each bar: Blizzard's frames (whichever exist), its buttons' global prefix, the binding command
-- prefix (key labels and keybind mode), its mover and default spot. `cond` limits when it shows.
-- Each 12-button bar is a whole 6x2 block either side of the health orb (E.cluster), laid out by its
-- keys: bar 1 (keys 1 to =) left and bar 2 (Shift) right, bar 3 under bar 1 and bar 4 under bar 2,
-- so each side is its own bar and modifier layer. Bars 5 and 6 are columns on the right edge, shown
-- on mouseover; the pet's bar (under its portrait) and stances are small wings outside the blocks.
local L, R = -CL.side, CL.side
local BARS = {
    { id = "bar1", label = "Bar 1 (main)", blizz = { "MainActionBar", "MainMenuBar" }, prefix = "ActionButton", command = "ACTIONBUTTON", mover = "Bar1", pos = { "BOTTOMRIGHT", "BOTTOM", L, CL.row1 }, action = true, native = true,
        hint = "Your main bar, left of the ring. It swaps pages for stances, stealth and possession, like Blizzard's." },
    { id = "bar2", label = "Bar 2 (bottom left)", blizz = { "MultiBarBottomLeft" }, prefix = "MultiBarBottomLeftButton", command = "MULTIACTIONBAR1BUTTON", mover = "Bar2", pos = { "BOTTOMLEFT", "BOTTOM", R, CL.row1 }, action = true,
        hint = "Blizzard's bottom left bar; by default right of the ring, level with bar 1." },
    { id = "bar3", label = "Bar 3 (bottom right)", blizz = { "MultiBarBottomRight" }, prefix = "MultiBarBottomRightButton", command = "MULTIACTIONBAR2BUTTON", mover = "Bar3", pos = { "BOTTOMRIGHT", "BOTTOM", L, CL.row2 }, action = true,
        hint = "Blizzard's bottom right bar; by default under bar 1." },
    { id = "bar4", label = "Bar 4 (right)", blizz = { "MultiBarRight" }, prefix = "MultiBarRightButton", command = "MULTIACTIONBAR3BUTTON", mover = "Bar4", pos = { "BOTTOMLEFT", "BOTTOM", R, CL.row2 }, action = true,
        hint = "Blizzard's right bar; by default under bar 2." },
    { id = "bar5", label = "Bar 5 (left)", blizz = { "MultiBarLeft" }, prefix = "MultiBarLeftButton", command = "MULTIACTIONBAR4BUTTON", mover = "Bar5", pos = { "TOPRIGHT", "TOPRIGHT", -12, -56 }, action = true, column = true,
        hint = "Blizzard's second right bar: a column on the screen's right edge, shown when you point at it." },
    { id = "bar6", label = "Bar 6", blizz = { "MultiBar5" }, prefix = "MultiBar5Button", command = "MULTIACTIONBAR5BUTTON", mover = "Bar6", pos = { "TOPRIGHT", "TOPRIGHT", -12 - COLUMN, -56 }, action = true, optional = true, column = true,
        hint = "An extra bar: a column beside bar 5, shown when you point at it." },
    { id = "bar7", label = "Bar 7", blizz = { "MultiBar6" }, prefix = "MultiBar6Button", command = "MULTIACTIONBAR6BUTTON", mover = "Bar7", pos = { "BOTTOM", "BOTTOM", 0, 352 }, action = true, optional = true, off = true,
        hint = "An extra bar. Off by default." },
    { id = "bar8", label = "Bar 8", blizz = { "MultiBar7" }, prefix = "MultiBar7Button", command = "MULTIACTIONBAR7BUTTON", mover = "Bar8", pos = { "BOTTOM", "BOTTOM", 0, 318 }, action = true, optional = true, off = true,
        hint = "An extra bar. Off by default." },
    -- Wings outside the blocks: the pet's actions under its portrait (left), stances right.
    { id = "stance", label = "Stance bar", blizz = { "StanceBar", "StanceBarFrame" }, prefix = "StanceButton", command = "SHAPESHIFTBUTTON", mover = "StanceBar", pos = { "BOTTOMLEFT", "BOTTOM", CL.outer + 12, CL.margin }, count = 10, small = true,
        hint = "Stances, forms, auras and stealth. Only shows when your class has them." },
    { id = "pet", label = "Pet bar", blizz = { "PetActionBar", "PetActionBarFrame" }, alive = true, prefix = "PetActionButton", command = "BONUSACTIONBUTTON", mover = "PetBar", pos = { "BOTTOMRIGHT", "BOTTOM", -CL.outer - 12, CL.margin }, count = 10, cond = "pet", small = true,
        hint = "Your pet's attack, follow, stances and abilities, under its portrait at the cluster's left end while you have a pet. A gold glow marks an ability on autocast." },
}

-- Bars 6-8 only exist on some clients; Blizzard's frames exist before any addon loads, so the
-- options can leave them out where they'd do nothing.
local list = {}
for _, def in ipairs(BARS) do
    if not def.optional or _G[def.prefix .. "1"] then list[#list + 1] = def end
end

local VISIBILITY = { { "always", "Always" }, { "mouseover", "On mouseover" }, { "combat", "In combat" }, { "hidden", "Hidden" } }

local defaults = {
    order = "keys",
    hotkeys = true,
    macros = false,
    cooldownText = true,
    procGlow = true,
    showGrid = true,
    fade = false,
    fadeAlpha = 0.35,
    rangeColor = T.hex("FF5A5A"),
    manaColor = T.hex("5A8CFF"),
    unusableColor = T.hex("666666"),
}

local function barDefaults(def)
    local d = { enabled = not def.off, buttons = def.count or 12, perRow = def.count or 12, size = CL.button, spacing = CL.gap, alpha = 1, visibility = "always" }
    if def.action and not def.column and not def.off then d.perRow = 6 end
    -- On short screens bars 5 and 6 fold into two columns each, clear of the meter under them.
    if def.column then d.perRow, d.visibility = E.compact and 2 or 1, "mouseover" end
    -- Two columns of five standing beside the blocks: the pet's under its portrait (left), stances
    -- mirrored on the right.
    if def.small then d.size, d.perRow, d.spacing = CL.small, 2, 3 end
    return d
end

local function barGroup(def)
    local rows = {}
    local function add(r)
        r.key = def.id .. "." .. r.key
        rows[#rows + 1] = r
    end
    add({ key = "enabled", type = "toggle", label = "Show " .. def.label:gsub(" %(.*%)", ""):lower(), hint = def.hint })
    add({ key = "visibility", type = "select", values = VISIBILITY, label = "Visible", hint = "Always, only when you point at it, only in combat, or never (its keys still work)." })
    add({ key = "buttons", type = "range", min = 1, max = def.count or 12, step = 1, label = "Buttons", hint = "How many of its buttons to show." })
    add({ key = "perRow", type = "range", min = 1, max = def.count or 12, step = 1, label = "Buttons per row", hint = "6 makes two rows of six (the default), 12 one row, 1 a column." })
    add({ key = "size", type = "range", min = 16, max = 64, step = 1, label = "Button size", hint = "Width and height of each button." })
    add({ key = "spacing", type = "range", min = 0, max = 20, step = 1, label = "Spacing", hint = "Gap between buttons." })
    add({ key = "alpha", type = "range", min = 0, max = 1, step = 0.05, label = "Opacity", hint = "How see-through the bar is." })
    return { title = def.label, rows = rows }
end

local options = {
    { title = "General", rows = {
        { key = "order", type = "select", values = { { "keys", "By key (1 to =)" }, { "slots", "By slot" } }, label = "Button order", hint = "By key lays each bar out in the order of the keys bound to it, so 1 to = always read left to right. By slot follows Blizzard's button numbers." },
        { key = "hotkeys", type = "toggle", label = "Show key bindings", hint = "Small key labels in each button's corner. Type /wai bind to change keys by pointing at a button." },
        { key = "macros", type = "toggle", label = "Show macro names", hint = "The macro's name along the bottom of its button." },
        { key = "cooldownText", type = "toggle", label = "Cooldown numbers", hint = "Seconds left on a cooldown, over the icon." },
        { key = "procGlow", type = "toggle", label = "Gold proc glow", hint = "A gold pulse round a spell when it procs, in place of Blizzard's sparkles." },
        { key = "showGrid", type = "toggle", label = "Show empty slots", hint = "Keep empty buttons as faint outlines. Off shows them only while you drag a spell." },
        { key = "fade", type = "toggle", label = "Fade out of combat", hint = "Dim the bars when you're not fighting; pointing at a bar brings it back." },
        { key = "fadeAlpha", type = "range", min = 0, max = 1, step = 0.05, label = "Faded opacity", hint = "How visible faded bars stay." },
        { key = "rangeColor", type = "color", label = "Out of range", hint = "Icon tint when the target is out of range." },
        { key = "manaColor", type = "color", label = "Not enough power", hint = "Icon tint when you lack the mana, rage or energy." },
        { key = "unusableColor", type = "color", label = "Unusable", hint = "Icon tint when the ability can't be used right now." },
    } },
}
for _, def in ipairs(list) do
    defaults[def.id] = barDefaults(def)
    options[#options + 1] = barGroup(def)
end
-- wai's micro menu and bag bar (menu.lua): top right, shown when you point at them.
for _, m in ipairs({ { "micro", "Micro menu", "Character, spellbook, talents, quests, social, map and the game menu." }, { "bags", "Bag bar", "Your backpack (with free slots) and bag slots: drop a bag on one to equip it." } }) do
    defaults[m[1]] = { visibility = "mouseover", alpha = 1 }
    options[#options + 1] = { title = m[2], rows = {
        { key = m[1] .. ".visibility", type = "select", values = VISIBILITY, label = "Visible", hint = m[3] .. " On mouseover keeps it hidden until you point at its corner." },
        { key = m[1] .. ".alpha", type = "range", min = 0, max = 1, step = 0.05, label = "Opacity", hint = "How see-through it is when shown." },
    } }
end

local M = E.module("bars", {
    label = "Action bars",
    order = 35,
    secure = true,
    defaults = defaults,
    options = options,
})
M.defs = list
M.bars = {} -- built bars, in `list` order: { def, frame, buttons }
M.spot = setmetatable({}, { __mode = "k" }) -- button -> { frame, x, y } where we put it

-- Layout ----------------------------------------------------------------------------------------------

-- Offsets from a bar's top left for `n` buttons, and the bar's size: rows of `perRow`, filled left
-- to right and top to bottom, so a bar always reads 1 to 12 in order.
function M.grid(n, perRow, size, spacing)
    n = math.max(1, n)
    perRow = math.max(1, math.min(perRow, n))
    local rows = math.ceil(n / perRow)
    local points = {}
    for i = 1, n do
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        points[i] = { col * (size + spacing), -row * (size + spacing) }
    end
    local w = perRow * size + (perRow - 1) * spacing
    local h = rows * size + (rows - 1) * spacing
    return points, w, h
end

-- MultiBar buttons read their action page from their Blizzard bar ("useparent-actionpage"). Once
-- they live in a wai bar that lookup would find nothing and fall back to page 1, so bar 2 would
-- mirror bar 1. Freeze the resolved page on the button itself before moving it. Bar 1 has no fixed
-- page (it pages with stance, stealth and possession), so it's left to work it out natively.
function M.keepPage(b)
    if b:GetAttribute("actionpage") then return end
    local page
    if SecureButton_GetModifiedAttribute then page = SecureButton_GetModifiedAttribute(b, "actionpage") end
    if page == nil and b:GetAttribute("useparent-actionpage") and b:GetParent() then page = b:GetParent():GetAttribute("actionpage") end
    if page ~= nil then b:SetAttribute("actionpage", page) end
end

-- How many of a bar's buttons are in use: the stance bar follows the forms you know.
local function shown(bar, db)
    local n = math.min(db.buttons, #bar.buttons)
    if bar.def.id ~= "stance" then return n end
    local forms = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    return math.min(n, forms)
end

-- Puts one button on its spot. Idempotent: the spot is remembered, so a Blizzard re-anchor can be
-- told apart from ours and undone (M.pin).
local function near(a, b)
    if type(a) ~= "number" or type(b) ~= "number" then return false end
    -- A secret offset can't be compared; it's not ours to fight over.
    if issecretvalue and (issecretvalue(a) or issecretvalue(b)) then return true end
    return math.abs(a - b) < 0.05
end

-- Whether a button already sits where we want it. Every call below only happens when something
-- differs: touching a button Blizzard watches (its parent, anchor, size) can make its bar lay itself
-- out again, and an unconditional re-place would then fight it forever.
function M.at(b, frame, x, y)
    if (b:GetNumPoints() or 0) ~= 1 then return false end
    local point, rel, relPoint, px, py = b:GetPoint(1)
    return point == "TOPLEFT" and rel == frame and relPoint == "TOPLEFT" and near(px, x) and near(py, y)
end

local function put(bar, b, x, y, size)
    M.spot[b] = { bar.frame, x, y }
    local parent = bar.parent or bar.frame
    if b:GetParent() ~= parent then b:SetParent(parent) end
    if not M.at(b, bar.frame, x, y) then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", x, y)
    end
    if b:GetScale() ~= 1 then b:SetScale(1) end
    local w, h = b:GetSize()
    if not (near(w, size) and near(h, size)) then b:SetSize(size, size) end
end

-- Where a key sorts in a row: 1-9, 0, then - (or numpad +) and = (or numpad -), the number row's
-- twelve; then numpad digits, F-keys, then anything else. Modifiers don't count: each bar is one
-- modifier layer.
local MODS = { ALT = true, CTRL = true, SHIFT = true, META = true }
local RANK = { ["0"] = 10, MINUS = 11, ["-"] = 11, NUMPADPLUS = 11, EQUALS = 12, ["="] = 12, NUMPADMINUS = 12 }
function M.keyRank(key)
    if type(key) ~= "string" or key == "" then return nil end
    local base = key
    while true do
        local mod, rest = base:match("^(%u+)%-(.+)$")
        if not (mod and MODS[mod]) then break end
        base = rest
    end
    if RANK[base] then return RANK[base] end
    if base:match("^%d$") then return tonumber(base) end
    local n = base:match("^NUMPAD(%d)$")
    if n then return 20 + tonumber(n) end
    n = base:match("^F(%d+)$")
    if n then return 40 + tonumber(n) end
    return 100
end

-- A bar's buttons in the order they're laid out. By key (the default): the player's own bindings
-- decide, so a bar reads 1 to = left to right even when the keys point at other slots (players who
-- bound keys under Blizzard's bottom-up Edit Mode grid have exactly that). Unbound buttons keep
-- their slot order after the bound ones.
function M.sequence(bar, n)
    local list = {}
    for i = 1, math.min(n, #bar.buttons) do list[i] = bar.buttons[i] end
    if M.db.order ~= "keys" or not bar.def.action or not M.keyOf then return list end
    local rank = {}
    for i, b in ipairs(list) do rank[b] = (M.keyRank(M.keyOf(b)) or 1000) * 100 + i end
    table.sort(list, function(a, b) return rank[a] < rank[b] end)
    return list
end

local function place(bar)
    local db = M.db[bar.def.id]
    local n = shown(bar, db)
    bar.empty = n == 0
    local points, w, h = M.grid(n > 0 and n or db.buttons, db.perRow, db.size, db.spacing)
    bar.frame:SetSize(w, h)
    if bar.parent then
        -- Bar 1's buttons stay children of Blizzard's main bar (they page through it). Pin that bar
        -- over ours at scale 1, so anything its own layout does stays inside our frame.
        local _, rel = bar.parent:GetPoint(1)
        if rel ~= bar.frame or (bar.parent:GetNumPoints() or 0) ~= 2 then
            bar.parent:ClearAllPoints()
            bar.parent:SetAllPoints(bar.frame)
        end
        if bar.parent:GetScale() ~= 1 then bar.parent:SetScale(1) end
    end
    for i, b in ipairs(M.sequence(bar, n)) do
        put(bar, b, points[i][1], points[i][2], db.size)
        M.restyle(b, db.size)
    end
    -- Parked buttons stay hidden whatever Blizzard's "show bar" settings do to them.
    for i = n + 1, #bar.buttons do
        local b = bar.buttons[i]
        M.spot[b] = nil
        if b:GetParent() ~= E.hidden then b:SetParent(E.hidden) end
    end
end

-- Visibility goes through Blizzard's state driver ("visibility" needs no snippet), so a bar can
-- appear in combat even though it holds protected buttons.
local function visibility(bar)
    local db = M.db[bar.def.id]
    local f = bar.frame
    if UnregisterStateDriver then UnregisterStateDriver(f, "visibility") end
    if db.enabled == false or db.visibility == "hidden" or bar.empty then return f:Hide() end
    local cond = bar.def.cond
    if db.visibility == "combat" then cond = cond and ("combat," .. cond) or "combat" end
    if cond and RegisterStateDriver then
        RegisterStateDriver(f, "visibility", "[" .. cond .. "] show; hide")
    else
        f:Show()
    end
end

-- Alpha is the one thing that may change in combat, so mouseover and fading use only it. Changes
-- ease over a short fade (quiet motion, DESIGN.md).
local FADE = 0.15
local function ease(bar, target)
    local f = bar.frame
    bar.target = target
    local from = f:GetAlpha() or 0
    if issecretvalue and issecretvalue(from) then from = target end
    if from == target then
        bar.easer:SetScript("OnUpdate", nil)
        return f:SetAlpha(target)
    end
    local t = 0
    bar.easer:SetScript("OnUpdate", function(self, elapsed)
        t = t + elapsed
        local k = math.min(1, t / FADE)
        f:SetAlpha(from + (target - from) * k)
        if k >= 1 then self:SetScript("OnUpdate", nil) end
    end)
end

function M.fade(bar)
    if not M.db then return end
    local db = M.db[bar.def.id]
    local a = db.alpha
    local awake = bar.hover or M.binding or M.dragging
    if db.visibility == "mouseover" and not awake then
        a = 0
    elseif M.db.fade and not M.fighting and not awake then
        a = a * M.db.fadeAlpha
    end
    -- Showing is instant (you're reaching for it); hiding eases out.
    if a > (bar.frame:GetAlpha() or 0) or not bar.easer then return bar.frame:SetAlpha(a) end
    ease(bar, a)
end

function M.fadeAll()
    for _, bar in ipairs(M.bars) do M.fade(bar) end
    for _, bar in pairs(M.menus or {}) do M.fade(bar) end
end

-- Mouseover: buttons (and any extra region, like the pet's block for the pet bar) say when the
-- pointer arrives; a watcher notices when it has left them all (it can leave through a gap, where no
-- button sees it go).
local function over(bar)
    if bar.frame:IsMouseOver() then return true end
    for _, r in ipairs(bar.regions or {}) do
        if r:IsVisible() and r:IsMouseOver() then return true end
    end
    return false
end
function M.watch(bar, region, extra)
    if extra then
        bar.regions = bar.regions or {}
        bar.regions[#bar.regions + 1] = region
    end
    region:HookScript("OnEnter", function()
        bar.hover = true
        M.fade(bar)
    end)
    region:HookScript("OnLeave", function()
        bar.watcher:SetScript("OnUpdate", function(self)
            if over(bar) then return end
            self:SetScript("OnUpdate", nil)
            bar.hover = false
            M.fade(bar)
        end)
    end)
end

-- The main bar's buttons page through their Blizzard bar (its "actionpage", set as you change
-- stance, stealth or possession), so they stay its children: the bar itself moves into ours, keeps
-- its events and logic, and only its art goes. Every other bar's buttons move into the wai frame.
M.native = {}
local function nativeParent(def)
    for _, name in ipairs(def.blizz or {}) do
        local f = _G[name]
        if f and f.SetParent then return f end
    end
end

local function build(def)
    local f = CreateFrame("Frame", "Wai" .. def.mover, UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetSize(1, 1)
    local bar = { def = def, frame = f, buttons = {} }
    bar.watcher = CreateFrame("Frame", nil, UIParent)
    bar.easer = CreateFrame("Frame", nil, UIParent)
    if def.native then
        bar.parent = nativeParent(def)
        if bar.parent then
            M.native[bar.parent] = true
            bar.parent:SetParent(f)
            bar.parent:SetAlpha(1)
            bar.parent:Show()
        end
    end
    for i = 1, def.count or 12 do
        local b = _G[def.prefix .. i]
        if b then
            bar.buttons[#bar.buttons + 1] = b
            if not bar.parent then M.keepPage(b) end
            b:SetParent(bar.parent or f)
            M.skin(b, bar, i)
            M.watch(bar, b)
            M.pin(b)
        end
    end
    if #bar.buttons == 0 then return nil end
    return bar
end

-- Re-applies everything; protected, so it only runs out of combat (E.update defers it).
function M:Update()
    if not self.built then return end
    self.placing = true
    self.dirty = false
    for _, bar in ipairs(self.bars) do
        place(bar)
        visibility(bar)
        M.fade(bar)
    end
    if M.placeExtras then M.placeExtras() end
    if M.placeMenus then M.placeMenus() end
    self.placing = false
    M.keys()
    M.empties()
    -- Blizzard laid something out while we were placing (showing a button can run its bar's
    -- layout): go again, once, next frame.
    if self.dirty then M.relayout() end
    if C_Timer then C_Timer.After(2, ns.core.guard(M.snapshot)) end
end

-- Blizzard re-laid out something (Edit Mode, a bar's grid layout, a button shown or hidden): put it
-- back on the next frame, once combat allows. Deferred, so we never re-place from inside Blizzard's
-- own loop, and coalesced, so a burst of re-anchors costs one pass.
local passes, window = 0, 0
function M.relayout()
    if not M.built then return end
    if M.placing then M.dirty = true; return end
    if M.pending then return end
    M.pending = true
    C_Timer.After(0, function()
        M.pending = false
        local now = GetTime()
        if now - window > 1 then window, passes = now, 0 end
        passes = passes + 1
        -- Something re-anchoring in a loop: stop rather than fight it every frame.
        if passes > 20 then return end
        E.afterCombat("bars:layout", function() M:Update() end)
    end)
end

-- Every button reports a re-anchor or re-parent that isn't ours, whoever made it: Blizzard's grid
-- layout, Edit Mode or a bar's show/hide code. That's what keeps the order whatever the client does.
function M.pin(b)
    local function check(self)
        if M.placing then return end
        local spot = M.spot[self]
        if not spot or M.at(self, spot[1], spot[2], spot[3]) then return end
        M.trace(self, "SetPoint")
        M.relayout()
    end
    -- Blizzard's layout may re-anchor with SetAllPoints (onto a button container) or just clear
    -- the anchors, not only with SetPoint.
    hooksecurefunc(b, "SetPoint", ns.core.guard(check))
    hooksecurefunc(b, "SetAllPoints", ns.core.guard(function(self) if not M.placing and M.spot[self] then M.trace(self, "SetAllPoints"); M.relayout() end end))
    hooksecurefunc(b, "ClearAllPoints", ns.core.guard(function(self) if not M.placing and M.spot[self] then M.relayout() end end))
    hooksecurefunc(b, "SetParent", ns.core.guard(function(self, parent)
        if M.placing or not M.spot[self] then return end
        local bar = M.spot[self][1]
        local want = M.native[parent] and parent or bar
        if parent ~= want then
            M.trace(self, "SetParent")
            M.relayout()
        end
    end))
end

-- Dev mode only (wai settings → Developer): who moves our buttons. Each foreign re-anchor is logged
-- with the button, where it went and the calling code, and two seconds after each layout pass the
-- buttons' real anchors are snapshotted, all into WaiDB.devBars (saved on the next reload), so an
-- agent can read Forever's own layout code at work. Off, this does nothing.
local function dev()
    return ns.settings and ns.settings.get and ns.settings.get("dev") == true and WaiDB ~= nil
end

local function anchorOf(b)
    local point, rel, relPoint, x, y = b:GetPoint(1)
    local name = type(rel) == "table" and rel.GetName and rel:GetName() or tostring(rel)
    local function num(v) return (type(v) == "number" and not (issecretvalue and issecretvalue(v))) and v or 0 end
    return ("%s %s %s %.1f %.1f (%d points)"):format(tostring(point), tostring(name), tostring(relPoint), num(x), num(y), num(b:GetNumPoints()))
end

function M.trace(b, what)
    if not dev() then return end
    WaiDB.devBars = WaiDB.devBars or {}
    local log = WaiDB.devBars.moves or {}
    WaiDB.devBars.moves = log
    if #log >= 60 then return end
    log[#log + 1] = { at = GetTime(), button = b:GetName(), what = what, anchor = anchorOf(b),
        stack = debugstack and debugstack(4, 8, 0) or nil }
end

function M.snapshot()
    if not dev() then return end
    local snap = {}
    for _, bar in ipairs(M.bars) do
        if bar.def.id == "bar1" or bar.def.id == "bar2" then
            for i, b in ipairs(bar.buttons) do
                local parent = b:GetParent()
                snap[#snap + 1] = ("%s #%d parent=%s %s"):format(b:GetName() or "?", i, parent and parent.GetName and parent:GetName() or "?", anchorOf(b))
            end
        end
    end
    WaiDB.devBars = WaiDB.devBars or {}
    WaiDB.devBars.snapshot = snap
    WaiDB.devBars.at = GetTime()
end

-- Profiles saved before the 2026-12 layout put these bars elsewhere; their old spots would scatter
-- the new layout, so they go back to the defaults once.
local OLD = { "Bar1", "Bar2", "Bar3", "Bar4", "Bar5", "Bar6", "Bar7", "Bar8", "StanceBar", "PetBar", "MicroBar", "BagBar" }
local function migrate()
    local global = WaiDB and WaiDB.hud and WaiDB.hud.global
    if not global or global.barsLayout == 5 then return end
    for _, profile in pairs(WaiDB.hud.profiles or {}) do
        for _, name in ipairs(OLD) do
            if profile.movers then profile.movers[name] = nil end
        end
        if type(profile.bars) == "table" then
            for _, id in ipairs({ "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "pet", "stance" }) do
                local b = profile.bars[id]
                if type(b) == "table" then b.split, b.perRow, b.size, b.spacing, b.visibility = nil, nil, nil, nil, nil end
            end
        end
    end
    for _, name in ipairs(OLD) do E.db.movers[name] = nil end
    global.barsLayout = 5
end
M.migrate = migrate

-- A last line of defence, whatever moves a button: once a second, out of combat, check every
-- button is on its spot and put back any that isn't.
function M.verify()
    if not M.built or M.placing or InCombatLockdown() then return end
    for b, spot in pairs(M.spot) do
        if not M.at(b, spot[1], spot[2], spot[3]) then
            M.trace(b, "verify")
            return M.relayout()
        end
    end
end

local function init()
    for _, def in ipairs(list) do
        local bar = build(def)
        if bar then M.bars[#M.bars + 1] = bar end
    end
    -- Pointing at your pet's block shows its bar (units initialise first).
    for _, bar in ipairs(M.bars) do
        if bar.def.id == "pet" and _G.WaiUnitPet then M.watch(bar, _G.WaiUnitPet, true) end
    end
    M.adoptExtras()
    M.retire()
    M.hook()
    if M.buildMenus then M.buildMenus() end
    E.on("UPDATE_BINDINGS", function()
        M.keys()
        -- New keys can mean a new order.
        if M.db.order == "keys" then M.relayout() end
    end)
    E.on("PLAYER_REGEN_DISABLED", function()
        M.fighting = true
        M.fadeAll()
    end)
    E.on("PLAYER_REGEN_ENABLED", function()
        M.fighting = false
        M.fadeAll()
    end)
    E.on("ACTIONBAR_SHOWGRID", function()
        M.dragging = true
        M.fadeAll()
        M.empties()
    end)
    E.on("ACTIONBAR_HIDEGRID", function()
        M.dragging = false
        M.fadeAll()
        M.empties()
    end)
    for _, ev in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "PET_BAR_UPDATE" }) do
        E.on(ev, M.empties)
    end
    E.on("UPDATE_SHAPESHIFT_FORMS", M.relayout)
    -- The client lays its bars out (again) as the world loads and when Edit Mode layouts arrive.
    for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        E.on(ev, M.relayout)
    end
    M.built = true
    M:Update()
    if C_Timer and C_Timer.NewTicker then M.verifier = C_Timer.NewTicker(1, ns.core.guard(M.verify)) end
    for _, bar in ipairs(M.bars) do
        E.mover(bar.frame, bar.def.mover, bar.def.label, bar.def.pos)
    end
    if M.extras then E.mover(M.extras, "VehicleExit", "Leave vehicle", { "BOTTOMLEFT", "BOTTOM", CL.outer + 12, CL.margin + CL.wingBar + 8 }) end
    if M.moveMenus then M.moveMenus() end
end

function M:Initialize()
    migrate()
    -- A /reload in combat logs in under lockdown, when protected buttons can't be moved.
    E.afterCombat("bars:init", init)
end
