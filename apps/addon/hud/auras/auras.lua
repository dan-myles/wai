-- Player buffs and debuffs, top right, in wai's square-icon style.
--
-- Built on Blizzard's native AuraContainer (Blizzard_AuraContainer, CustomAuraContainerTemplate),
-- the renderer Forever's aura addons use: the client fills each AuraButton itself, so secret
-- durations, stacks and dispel types never pass through our Lua, and right-click cancelling stays
-- secure (SetCancelAuraButtons) even in combat. SecureAuraHeaderTemplate needs restricted snippets
-- Forever can't run. If the container is missing we fall back to Blizzard's own BuffFrame and
-- DebuffFrame, moved onto our movers.
--
-- AuraButtons snapshot their look in initializeFrame, so a style change builds a fresh container
-- (the module is `secure`, so that waits for combat to end).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local SORTS = { { "time", "Time left" }, { "name", "Name" }, { "index", "Order gained" } }
local GROWS = { { "LEFT", "Leftwards" }, { "RIGHT", "Rightwards" } }
local WRAPS = { { "DOWN", "Down" }, { "UP", "Up" } }

-- One option group per kind; keys are relative to the module ("buffs.size").
local function rows(kind, noun)
    local out = {
        { key = kind .. ".size", type = "range", min = 16, max = 60, step = 1, label = "Icon size", hint = "How big each " .. noun .. " icon is." },
        { key = kind .. ".spacing", type = "range", min = 0, max = 20, step = 1, label = "Spacing", hint = "Gap between icons in a row." },
        { key = kind .. ".rowSpacing", type = "range", min = 0, max = 40, step = 1, label = "Row spacing", hint = "Gap between rows; leave room for the timers." },
        { key = kind .. ".perRow", type = "range", min = 1, max = 40, step = 1, label = "Icons per row", hint = "Wrap to a new row after this many." },
        { key = kind .. ".rows", type = "range", min = 1, max = 6, step = 1, label = "Rows", hint = "Most rows shown; extras are hidden." },
        { key = kind .. ".grow", type = "select", values = GROWS, label = "Grow", hint = "Which way new icons are added." },
        { key = kind .. ".wrap", type = "select", values = WRAPS, label = "New rows go", hint = "Where a new row starts." },
        { key = kind .. ".sort", type = "select", values = SORTS, label = "Sort by", hint = "Time left puts what runs out first at the start." },
        { key = kind .. ".reverse", type = "toggle", label = "Reverse order", hint = "Flip the sort." },
    }
    if kind == "buffs" then
        out[#out + 1] = { key = "buffs.weapons", type = "toggle", label = "Weapon enchants", hint = "Show poisons, oils and stones on your weapons first." }
    end
    return out
end

local M = E.module("auras", {
    label = "Buffs & debuffs",
    order = 45,
    secure = true,
    defaults = {
        buffs = { size = 24, spacing = 4, rowSpacing = 14, perRow = E.compact and 9 or 10, rows = 2, grow = "RIGHT", wrap = "UP", sort = "time", reverse = false, weapons = true },
        debuffs = { size = 24, spacing = 4, rowSpacing = 14, perRow = E.compact and 9 or 10, rows = 2, grow = "LEFT", wrap = "UP", sort = "time", reverse = false },
        cancel = true,
        timers = true,
        swipe = false,
    },
    options = {
        { title = "Icons", rows = {
            { key = "cancel", type = "toggle", label = "Right-click cancels a buff", hint = "Works in combat too. Debuffs can't be cancelled." },
            { key = "timers", type = "toggle", label = "Time left", hint = "Show the time left under each icon." },
            { key = "swipe", type = "toggle", label = "Cooldown swipe", hint = "Darken icons as they run out." },
        } },
        { title = "Buffs", rows = rows("buffs", "buff") },
        { title = "Debuffs", rows = rows("debuffs", "debuff") },
    },
})

M.holders, M.containers = {}, {}
-- Room under each row for its time-left text.
local TIMER = 14
local MOVERS = {
    -- Over the mana bar: buffs from its left end growing right, debuffs from its right end growing
    -- left; ten a row, they meet short of the middle and wrap upwards. The holders include their
    -- timers' room, so nothing overlaps.
    buffs = { "Buffs", "Buffs", { "BOTTOMLEFT", "BOTTOM", -E.cluster.outer, E.cluster.auras } },
    debuffs = { "Debuffs", "Debuffs", { "BOTTOMRIGHT", "BOTTOM", E.cluster.outer, E.cluster.auras } },
}

-- Calls a method that may not exist on this client; false when it's missing or throws.
local function call(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) ~= "function" then return false end
    return pcall(fn, obj, ...)
end
M.call = call

-- Native container -------------------------------------------------------------------------------

-- The container lives in a load-on-demand Blizzard addon. LoadAddOn isn't documented as
-- combat-safe, so it's skipped then; creating the frame is what tells us whether it worked.
local function load()
    if not (C_AddOns and C_AddOns.LoadAddOn) or InCombatLockdown() then return end
    if C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then return end
    pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
end

local function container(parent)
    load()
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    if not ok or not c or type(c.AddAuraGroup) ~= "function" or type(c.SetUnit) ~= "function" then return nil end
    call(c, "SetRolesets", "buffs")
    return c
end

-- Time-left text the client fills in (the remaining time can be secret, so it never reaches us):
-- "45s", "1:42" under three minutes, then "12m" and "2h".
local formatter
local function timeFormatter()
    if formatter ~= nil then return formatter or nil end
    formatter = false
    local R = Enum and Enum.NumericRuleFormatRounding
    local make = C_StringUtil and C_StringUtil.CreateNumericRuleFormatter
    local down = R and (R.Down or R.DOWN)
    if not (make and down) then return nil end
    local ok, f = pcall(make)
    if not ok or not f then return nil end
    local points = {
        { threshold = 0, step = 1, rounding = down, format = "%.0fs" },
        { threshold = 60, step = 1, rounding = down, format = "%d:%02d", components = { { div = 60, step = 1, rounding = down }, { mod = 60, step = 1, rounding = down } } },
        { threshold = 180, step = 1, rounding = down, format = "%dm", components = { { div = 60, step = 1, rounding = down } } },
        { threshold = 3600, step = 1, rounding = down, format = "%dh", components = { { div = 3600, step = 1, rounding = down } } },
    }
    if not call(f, "SetBreakpoints", points) then return nil end
    formatter = f
    return f
end

local function bindTimer(button, fs)
    local opts
    local make = C_DurationUtil and C_DurationUtil.CreateDurationTextBinding
    local ok, binding = false, nil
    if make then ok, binding = pcall(make) end
    if ok and binding then
        call(binding, "SetToDefaults")
        call(binding, "SetUpdateInterval", 0.25)
        call(binding, "SetZeroDurationText", "")
        opts = { binding = binding, textFormatter = timeFormatter() }
    end
    if opts and call(button, "SetDurationText", fs, opts) then return end
    call(button, "SetDurationText", fs)
end

-- Debuff borders take the dispel type's colour, keyed 0 none, 1 Magic, 2 Curse, 3 Disease,
-- 4 Poison, 5 Bleed (the client evaluates it, since the type is secret).
local curve
local function dispelCurve()
    if curve ~= nil then return curve or nil end
    curve = false
    local make = C_CurveUtil and C_CurveUtil.CreateColorCurve
    if not (make and CreateColor) then return nil end
    local ok, c = pcall(make)
    if not ok or not c then return nil end
    if Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then call(c, "SetType", Enum.LuaCurveType.Step) end
    local d = E.colors.debuff
    for key, color in pairs({ [0] = d.none, d.Magic, d.Curse, d.Disease, d.Poison, d.none }) do
        call(c, "AddPoint", key, CreateColor(color[1], color[2], color[3], 1))
    end
    curve = c
    return c
end

-- Styles one AuraButton when the container makes it. Runs once per button, so it reads the
-- profile as it is now; a later change builds a new container.
function M.style(button, kind)
    local size = M.db[kind].size
    button:SetSize(size, size)
    local buff = kind == "buffs"
    -- Cancelling is the button's own secure action, so it works in combat.
    if buff then call(button, "SetCancelAuraButtons", M.db.cancel and "RightButtonUp" or nil) end
    call(button, "EnableMouse", true)
    call(button, "SetMouseClickEnabled", buff and M.db.cancel)
    call(button, "SetMouseMotionEnabled", true)

    button.waiBorder = E.border(button, C.line, C.inset)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", T.px(), -T.px())
    icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    call(button, "SetIcon", icon)
    button.waiIcon = icon

    local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:SetAllPoints(icon)
    call(cd, "SetDrawSwipe", M.db.swipe)
    call(cd, "SetDrawEdge", false)
    call(cd, "SetSwipeColor", 0, 0, 0, 0.6)
    call(cd, "SetHideCountdownNumbers", true)
    call(cd, "SetUseAuraDisplayTime", true)
    call(button, "SetDurationCooldown", cd)
    button.waiCooldown = cd

    -- Text sits on its own layer above the swipe.
    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints()
    top:SetFrameLevel((button:GetFrameLevel() or 1) + 3)
    local count = E.text(top, "display", math.max(9, math.floor(size * 0.38)), C.text, { outline = true, layer = "OVERLAY" })
    count:SetPoint("BOTTOMRIGHT", -1, 2)
    count:SetJustifyH("RIGHT")
    call(button, "SetApplicationCount", count)
    button.waiCount = count

    if M.db.timers then
        local timer = E.text(top, "regular", 10, C.muted)
        timer:SetPoint("TOP", button, "BOTTOM", 0, -2)
        timer:SetJustifyH("CENTER")
        bindTimer(button, timer)
        button.waiTimer = timer
    end

    local style = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    local c = not buff and style and dispelCurve()
    if c then
        for _, edge in ipairs(button.waiBorder.edges) do
            call(button, "AddDispelTypeTexture", edge, {
                style = style.PreserveAsset, showWhenHarmful = true, showWhenHelpful = false,
                showWithoutDispelType = true, customDispelColorCurve = c,
            })
        end
    end
end

local function sorting(db)
    local S, D = AuraContainerSortMethod, AuraContainerSortDirection
    if not (S and D) then return nil, nil end
    local method = db.sort == "time" and S.Expiration or db.sort == "name" and S.Name or S.AuraInstanceIDOnly or S.Default
    return method, db.reverse and D.Reverse or D.Normal
end

-- Where the first icon sits and which way the rest flow.
local function anchorOf(db)
    return (db.wrap == "DOWN" and "TOP" or "BOTTOM") .. (db.grow == "LEFT" and "RIGHT" or "LEFT")
end

local function configure(c, kind, holder)
    local db = M.db[kind]
    local A = AnchorUtil
    -- Timers hang under their icons: keep their room inside the holder, under the first row.
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", holder, "TOPLEFT")
    c:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, M.db.timers and TIMER or 0)
    if not call(c, "SetUnit", "player") then return false end
    if A and A.FlowLayoutAxis and A.FlowDirection then
        call(c, "SetFlowLayoutAxis", A.FlowLayoutAxis.Horizontal)
        call(c, "SetFlowLayoutAnchorPoint", anchorOf(db))
        call(c, "SetFlowLayoutGrowthDirection", db.grow == "LEFT" and A.FlowDirection.Left or A.FlowDirection.Right,
            db.wrap == "DOWN" and A.FlowDirection.Down or A.FlowDirection.Up)
        -- One pixel of slack: the client wraps on a strict comparison of summed float sizes.
        call(c, "SetFlowLayoutMaximumLineSize", db.perRow * db.size + (db.perRow - 1) * db.spacing + T.px())
    end
    local layout = {
        elementSpacing = db.spacing, lineSpacing = db.rowSpacing, groupSpacing = db.spacing, groupLineSpacing = db.rowSpacing,
        forceNewLine = false, elementWidth = db.size, elementHeight = db.size, layoutIndex = 1,
    }
    local method, direction = sorting(db)
    local init = function(button) ns.core.guard(M.style)(button, kind) end
    if not call(c, "AddAuraGroup", "auras", kind == "buffs" and "HELPFUL" or "HARMFUL", {
        maxFrameCount = db.perRow * db.rows, initializeFrame = init,
        sortMethod = method, sortDirection = direction, layout = layout,
    }) then
        return false
    end
    local slots = AuraContainerItemEnchantmentSlot
    if kind == "buffs" and db.weapons and slots then
        for _, slot in ipairs({ slots.MainHand, slots.OffHand, slots.Ranged }) do
            if slot then call(c, "AddItemEnchantment", slot, { initializeFrame = init }) end
        end
        local placement = CustomAuraContainerItemEnchantmentPlacement
        local enchants = E.copy(layout)
        enchants.layoutIndex = 0
        enchants.placement = placement and placement.BeforeAuraGroups
        call(c, "SetItemEnchantmentLayout", enchants)
        if AuraContainerItemEnchantmentSortMethod then
            call(c, "SetItemEnchantmentSortMethod", AuraContainerItemEnchantmentSortMethod.Slot, direction)
        end
    end
    if not call(c, "SetEnabled", true) then return false end
    c:Show()
    call(c, "UpdateAllAuras")
    return true
end

-- Everything a button snapshots; a new container is built only when this changes.
local function signature(kind)
    local parts = { tostring(M.db.cancel), tostring(M.db.timers), tostring(M.db.swipe) }
    local keys = {}
    for k in pairs(M.db[kind]) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(M.db[kind][k]) end
    return table.concat(parts, ";")
end

local function size(kind)
    local db, holder = M.db[kind], M.holders[kind]
    local w = db.perRow * db.size + (db.perRow - 1) * db.spacing
    local h = db.rows * db.size + (db.rows - 1) * db.rowSpacing + (M.db.timers and TIMER or 0)
    holder:SetSize(w, h)
end

-- Builds (or rebuilds) one kind's container. Returns whether the native path works.
local function build(kind)
    local old = M.containers[kind]
    local sig = signature(kind)
    if old and old.waiSignature == sig then return true end
    local c = container(M.holders[kind])
    if not c then return false end
    if not configure(c, kind, M.holders[kind]) then
        call(c, "SetEnabled", false)
        c:Hide()
        return false
    end
    c.waiSignature = sig
    -- Containers can't be destroyed; the old one just stops listening.
    if old then
        call(old, "SetEnabled", false)
        old:Hide()
    end
    M.containers[kind] = c
    return true
end

-- Blizzard fallback --------------------------------------------------------------------------------

-- Keeps a Blizzard frame on our holder, even when edit mode or the layout manager moves it back.
local function pin(frame, holder, point)
    if not frame then return end
    local busy
    local function stick()
        busy = true
        local ok, err = pcall(function()
            frame:ClearAllPoints()
            frame:SetPoint(point, holder, point)
        end)
        busy = false
        if not ok then error(err, 0) end
    end
    hooksecurefunc(frame, "SetPoint", ns.core.guard(function(_, _, rel)
        if busy or rel == holder then return end
        E.afterCombat("auras:pin:" .. tostring(frame:GetName()), stick)
    end))
    E.afterCombat("auras:pin:" .. tostring(frame:GetName()), stick)
end

-- Module -------------------------------------------------------------------------------------------

function M:Initialize()
    for kind, m in pairs(MOVERS) do
        local holder = CreateFrame("Frame", "Wai" .. m[1], UIParent)
        self.holders[kind] = holder
        size(kind)
        E.mover(holder, m[1], m[2], m[3])
    end
    self.native = build("buffs") and build("debuffs")
    if self.native then
        E.afterCombat("auras:blizzard", function()
            E.kill(BuffFrame)
            E.kill(DebuffFrame)
            E.kill(TemporaryEnchantFrame)
        end)
    else
        -- All or nothing, so a half-built pair doesn't show buffs twice.
        for _, c in pairs(self.containers) do
            call(c, "SetEnabled", false)
            c:Hide()
        end
        -- Blizzard's own buttons keep their secure right-click; we only move them.
        pin(BuffFrame, self.holders.buffs, "TOPRIGHT")
        pin(DebuffFrame, self.holders.debuffs, "TOPRIGHT")
    end
end

function M:Update()
    for kind in pairs(MOVERS) do
        if self.holders[kind] then size(kind) end
        if self.native then build(kind) end
    end
end
