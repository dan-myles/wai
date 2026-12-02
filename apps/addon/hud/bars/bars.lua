-- Action bars: Blizzard's own action buttons, moved into wai bars and restyled flat. Forever's
-- buttons are the retail mixin buttons and the client has no restricted snippet compiler, so
-- buttons we built ourselves couldn't page reliably; Blizzard's page (stance, stealth, possess),
-- cooldown, range-check, show procs and bind themselves. This module only owns where they sit and
-- how they look (like Dominos on retail).
--
-- bars.lua: the module, its options and the layout. buttons.lua: the flat skin, tints, proc glow and
-- key labels. blizzard.lua: retiring Blizzard's bars, the micro menu, bags and the exit button.
-- bind.lua: keybind mode (/wui bind).

local _, ns = ...
local E = ns.E
local T = E.T

-- Each bar: Blizzard's frames (whichever exist), its buttons' global prefix, the binding command
-- prefix (key labels and keybind mode), its mover and default spot. `cond` limits when it shows.
-- Bars 1-4 are four rows split around the minimap ring (each side a 6x4 block: 1-6 left, 7-12
-- right); nothing sits on the screen's edges by default. Rows are 34 apart (31 + 3).
local BARS = {
    { id = "bar1", label = "Bar 1 (main)", blizz = { "MainActionBar", "MainMenuBar" }, prefix = "ActionButton", command = "ACTIONBUTTON", mover = "Bar1", pos = { "BOTTOM", "BOTTOM", 0, 110 }, action = true, native = true,
        hint = "Your main bar, the top row by the ring. It swaps pages for stances, stealth and possession, like Blizzard's." },
    { id = "bar2", label = "Bar 2 (bottom left)", blizz = { "MultiBarBottomLeft" }, prefix = "MultiBarBottomLeftButton", command = "MULTIACTIONBAR1BUTTON", mover = "Bar2", pos = { "BOTTOM", "BOTTOM", 0, 76 }, action = true,
        hint = "Blizzard's bottom left bar; by default the row under bar 1." },
    { id = "bar3", label = "Bar 3 (bottom right)", blizz = { "MultiBarBottomRight" }, prefix = "MultiBarBottomRightButton", command = "MULTIACTIONBAR2BUTTON", mover = "Bar3", pos = { "BOTTOM", "BOTTOM", 0, 42 }, action = true,
        hint = "Blizzard's bottom right bar; by default the row under bar 2." },
    { id = "bar4", label = "Bar 4 (right)", blizz = { "MultiBarRight" }, prefix = "MultiBarRightButton", command = "MULTIACTIONBAR3BUTTON", mover = "Bar4", pos = { "BOTTOM", "BOTTOM", 0, 8 }, action = true,
        hint = "Blizzard's right bar; by default the bottom row." },
    { id = "bar5", label = "Bar 5 (left)", blizz = { "MultiBarLeft" }, prefix = "MultiBarLeftButton", command = "MULTIACTIONBAR4BUTTON", mover = "Bar5", pos = { "BOTTOM", "BOTTOM", 0, 284 }, action = true,
        hint = "Blizzard's second right bar. Off by default." },
    { id = "bar6", label = "Bar 6", blizz = { "MultiBar5" }, prefix = "MultiBar5Button", command = "MULTIACTIONBAR5BUTTON", mover = "Bar6", pos = { "BOTTOM", "BOTTOM", 0, 386 }, action = true, optional = true,
        hint = "An extra bar. Off by default." },
    { id = "bar7", label = "Bar 7", blizz = { "MultiBar6" }, prefix = "MultiBar6Button", command = "MULTIACTIONBAR6BUTTON", mover = "Bar7", pos = { "BOTTOM", "BOTTOM", 0, 352 }, action = true, optional = true,
        hint = "An extra bar. Off by default." },
    { id = "bar8", label = "Bar 8", blizz = { "MultiBar7" }, prefix = "MultiBar7Button", command = "MULTIACTIONBAR7BUTTON", mover = "Bar8", pos = { "BOTTOM", "BOTTOM", 0, 318 }, action = true, optional = true,
        hint = "An extra bar. Off by default." },
    { id = "stance", label = "Stance bar", blizz = { "StanceBar", "StanceBarFrame" }, prefix = "StanceButton", command = "SHAPESHIFTBUTTON", mover = "StanceBar", pos = { "BOTTOM", "BOTTOM", 0, 276 }, count = 10,
        hint = "Stances, forms, auras and stealth. Only shows when your class has them." },
    { id = "pet", label = "Pet bar", blizz = { "PetActionBar", "PetActionBarFrame" }, alive = true, prefix = "PetActionButton", command = "BONUSACTIONBUTTON", mover = "PetBar", pos = { "BOTTOM", "BOTTOM", 0, 218 }, count = 10, cond = "pet",
        hint = "Your pet's attack, follow and abilities. Only shows while you have a pet." },
    { id = "micro", label = "Micro menu", mover = "MicroBar", pos = { "TOPRIGHT", "TOPRIGHT", -16, -200 }, holder = true,
        hint = "The character, spellbook, talents, quest log and menu buttons." },
    { id = "bags", label = "Bag bar", mover = "BagBar", pos = { "TOPRIGHT", "TOPRIGHT", -16, -240 }, holder = true,
        hint = "Your backpack and bag slots." },
}

-- Bars 6-8 only exist on some clients; Blizzard's frames exist before any addon loads, so the
-- options can leave them out where they'd do nothing.
local list = {}
for _, def in ipairs(BARS) do
    if not def.optional or _G[def.prefix .. "1"] then list[#list + 1] = def end
end

local VISIBILITY = { { "always", "Always" }, { "mouseover", "On mouseover" }, { "combat", "In combat" }, { "hidden", "Hidden" } }

local defaults = {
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

-- The four rows round the ring.
local CLUSTER = { bar1 = true, bar2 = true, bar3 = true, bar4 = true }

local function barDefaults(def)
    if def.holder then return { visibility = "mouseover", scale = 0.85, alpha = 1 } end
    local d = { enabled = true, buttons = def.count or 12, perRow = def.count or 12, size = 31, spacing = 3, split = 0, alpha = 1, visibility = "always" }
    if CLUSTER[def.id] then d.split = 198 end
    if def.action and not CLUSTER[def.id] then d.enabled = false end
    -- Two rows of five fit the gap between the buff and debuff rows, above the cast bar.
    if def.id == "stance" or def.id == "pet" then d.size, d.perRow = 24, 5 end
    if not def.action then d.split = nil end
    return d
end

local function barGroup(def)
    local rows = {}
    local function add(r)
        r.key = def.id .. "." .. r.key
        rows[#rows + 1] = r
    end
    if def.holder then
        add({ key = "visibility", type = "select", values = VISIBILITY, label = "Visible", hint = def.hint .. " On mouseover keeps it hidden until you point at its spot." })
        add({ key = "scale", type = "range", min = 0.5, max = 1.5, step = 0.05, label = "Scale", hint = "Size of the buttons." })
        add({ key = "alpha", type = "range", min = 0, max = 1, step = 0.05, label = "Opacity", hint = "How see-through it is when shown." })
        return { title = def.label, rows = rows }
    end
    add({ key = "enabled", type = "toggle", label = "Show " .. def.label:gsub(" %(.*%)", ""):lower(), hint = def.hint })
    add({ key = "visibility", type = "select", values = VISIBILITY, label = "Visible", hint = "Always, only when you point at it, only in combat, or never (its keys still work)." })
    add({ key = "buttons", type = "range", min = 1, max = def.count or 12, step = 1, label = "Buttons", hint = "How many of its buttons to show." })
    add({ key = "perRow", type = "range", min = 1, max = def.count or 12, step = 1, label = "Buttons per row", hint = "1 makes a vertical bar." })
    add({ key = "size", type = "range", min = 16, max = 64, step = 1, label = "Button size", hint = "Width and height of each button." })
    add({ key = "spacing", type = "range", min = 0, max = 20, step = 1, label = "Spacing", hint = "Gap between buttons." })
    if def.action then
        add({ key = "split", type = "range", min = 0, max = 400, step = 1, label = "Middle gap", hint = "Splits each row in two halves this far apart, to frame the minimap ring. 0 keeps the row together." })
    end
    add({ key = "alpha", type = "range", min = 0, max = 1, step = 0.05, label = "Opacity", hint = "How see-through the bar is." })
    return { title = def.label, rows = rows }
end

local options = {
    { title = "General", rows = {
        { key = "hotkeys", type = "toggle", label = "Show key bindings", hint = "Small key labels in each button's corner. Type /wui bind to change keys by pointing at a button." },
        { key = "macros", type = "toggle", label = "Show macro names", hint = "The macro's name along the bottom of its button." },
        { key = "cooldownText", type = "toggle", label = "Cooldown numbers", hint = "Seconds left on a cooldown, over the icon." },
        { key = "procGlow", type = "toggle", label = "Gold proc glow", hint = "A gold pulse round a spell when it procs, in place of Blizzard's sparkles." },
        { key = "showGrid", type = "toggle", label = "Show empty slots", hint = "Keep empty buttons visible as dark squares. Off shows them only while you drag a spell." },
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

local M = E.module("bars", {
    label = "Action bars",
    order = 35,
    secure = true,
    defaults = defaults,
    options = options,
})
M.defs = list
M.bars = {} -- built bars, in `list` order: { def, frame, buttons }

-- Layout ----------------------------------------------------------------------------------------------

-- Offsets from a bar's top left for `n` buttons, and the bar's size. With a split, the gap after the
-- middle column is `split` wide instead of `spacing`, so a 12-button row becomes two blocks of 6.
function M.grid(n, perRow, size, spacing, split)
    n = math.max(1, n)
    perRow = math.max(1, math.min(perRow, n))
    local rows = math.ceil(n / perRow)
    local half = math.ceil(perRow / 2)
    local gap = (split or 0) > 0 and perRow > 1 and split or nil
    local points = {}
    for i = 1, n do
        local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
        local x = col * (size + spacing)
        if gap and col >= half then x = x + gap - spacing end
        points[i] = { x, -row * (size + spacing) }
    end
    local w = perRow * size + (perRow - 1) * spacing + (gap and gap - spacing or 0)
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

local function place(bar)
    local db = M.db[bar.def.id]
    local n = shown(bar, db)
    bar.empty = n == 0
    local points, w, h = M.grid(n > 0 and n or db.buttons, db.perRow, db.size, db.spacing, db.split)
    bar.frame:SetSize(w, h)
    for i, b in ipairs(bar.buttons) do
        local p = i <= n and points[i]
        if p then
            b:SetParent(bar.parent or bar.frame)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", p[1], p[2])
            b:SetScale(1)
            b:SetSize(db.size, db.size)
            M.restyle(b, db.size)
        else
            -- Parked buttons stay hidden whatever Blizzard's "show bar" settings do to them.
            b:SetParent(E.hidden)
        end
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

-- Alpha is the one thing that may change in combat, so mouseover and fading use only it.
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
    bar.frame:SetAlpha(a)
end

function M.fadeAll()
    for _, bar in ipairs(M.bars) do M.fade(bar) end
end

-- Mouseover: buttons say when the pointer arrives; a watcher notices when it has left the bar (it
-- can leave through a gap, where no button sees it go).
function M.watch(bar, region)
    region:HookScript("OnEnter", function()
        bar.hover = true
        M.fade(bar)
    end)
    region:HookScript("OnLeave", function()
        bar.watcher:SetScript("OnUpdate", function(self)
            if bar.frame:IsMouseOver() then return end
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
    if def.native then
        bar.parent = nativeParent(def)
        if bar.parent then
            M.native[bar.parent] = true
            bar.parent:SetParent(f)
            bar.parent:SetAlpha(1)
            bar.parent:Show()
        end
    end
    if not def.holder then
        for i = 1, def.count or 12 do
            local b = _G[def.prefix .. i]
            if b then
                bar.buttons[#bar.buttons + 1] = b
                if not bar.parent then M.keepPage(b) end
                b:SetParent(bar.parent or f)
                M.skin(b, bar, i)
                M.watch(bar, b)
            end
        end
        if #bar.buttons == 0 then return nil end
    end
    return bar
end

-- Re-applies everything; protected, so it only runs out of combat (E.update defers it).
function M:Update()
    if not self.built then return end
    self.placing = true
    for _, bar in ipairs(self.bars) do
        if bar.def.holder then M.placeHolder(bar) else place(bar) end
        visibility(bar)
        M.fade(bar)
    end
    if M.placeExtras then M.placeExtras() end
    self.placing = false
    M.keys()
end

-- Blizzard re-laid out something (Edit Mode, a bar's own update): put it back once combat allows.
function M.relayout()
    if M.placing or not M.built then return end
    E.afterCombat("bars:layout", function() M:Update() end)
end

local function init()
    for _, def in ipairs(list) do
        local bar = build(def)
        if bar then
            M.bars[#M.bars + 1] = bar
            if def.holder then M.adopt(bar) end
        end
    end
    M.adoptExtras()
    M.retire()
    M.hook()
    E.on("UPDATE_BINDINGS", M.keys)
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
    end)
    E.on("ACTIONBAR_HIDEGRID", function()
        M.dragging = false
        M.fadeAll()
    end)
    E.on("UPDATE_SHAPESHIFT_FORMS", M.relayout)
    M.built = true
    M:Update()
    for _, bar in ipairs(M.bars) do
        E.mover(bar.frame, bar.def.mover, bar.def.label, bar.def.pos)
    end
    if M.extras then E.mover(M.extras, "VehicleExit", "Leave vehicle", { "BOTTOM", "BOTTOM", -322, 75 }) end
end

function M:Initialize()
    -- A /reload in combat logs in under lockdown, when protected buttons can't be moved.
    E.afterCombat("bars:init", init)
end
