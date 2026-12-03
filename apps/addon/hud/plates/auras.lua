-- Auras on the plate, on Blizzard's native AuraContainer (Blizzard_AuraContainer). The client picks,
-- sorts and fills every icon itself: icon, stacks, swipe, countdown numbers and the dispel-type
-- border all come from aura data that is secret in combat on Forever, and none of it passes
-- through our Lua. Reading auras from addon code is what floods chat with "Auras cannot be
-- accessed when secret while tainted"; this path never reads one. It also costs no Lua at all per
-- UNIT_AURA: the container listens for itself.
--
-- Two rows per plate:
-- - debuffs: yours by default (DoTs, stings, your CC), above the name, plus purgeable enemy buffs
--   when that's on. Slightly wide icons so the row reads as a band.
-- - major: what changes a fight, larger, left of the bars (BigDebuffs-style): crowd control from
--   anyone else, then big defensives and immunities.
--
-- AuraButtons snapshot their look in initializeFrame (the client restricts them right after), so
-- a style change builds fresh containers; containers can't be destroyed, old ones stop listening.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.plates
local P = M.Plate
local GAP = M.GAP

local BUFFS = 3 -- enemy buffs shown after your debuffs, when that's on
local SPACING = 2

local function call(obj, method, ...)
    local fn = obj and obj[method]
    if type(fn) ~= "function" then return false end
    return pcall(fn, obj, ...)
end

-- The container is a load-on-demand Blizzard addon. LoadAddOn isn't documented as combat-safe;
-- Initialize loads it at login, so a plate built in combat before that just waits for Layout.
function M.loadAuras()
    if not (C_AddOns and C_AddOns.LoadAddOn) then return false end
    if C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then return true end
    if InCombatLockdown() then return false end
    pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    return true
end

-- What each row shows, from the options: { size, wide, groups = { { key, filter, max, ... } } }.
local function rows()
    local db = M.db
    local out = {}
    local d = db.debuffs
    if d.enabled then
        local groups = { { key = "mine", filter = d.onlyMine and "HARMFUL|PLAYER" or "HARMFUL", max = d.count } }
        if d.buffs then groups[2] = { key = "buffs", filter = "HELPFUL", max = BUFFS, helpful = true } end
        out.debuffs = { size = d.size, wide = true, groups = groups }
    end
    local m = db.major
    if m.enabled then
        -- With only-mine debuffs on, your own CC is already in your row; this one shows the rest.
        local others = d.enabled and d.onlyMine
        out.major = { size = m.size, groups = {
            { key = "cc", filter = "HARMFUL|CROWD_CONTROL", max = m.count, candidates = others and { isFromPlayerOrPlayerPet = false } or nil },
            { key = "defensive", filter = "HELPFUL|BIG_DEFENSIVE", max = m.count, helpful = true, gold = true },
        } }
    end
    return out
end

-- Everything a button snapshots; containers are rebuilt only when this changes.
local function signature()
    local d, m = M.db.debuffs, M.db.major
    return table.concat({
        tostring(d.enabled), tostring(d.onlyMine), d.size, d.count, tostring(d.buffs),
        tostring(m.enabled), m.size, m.count,
    }, ";")
end

function M.CreateAuras(f)
    f.rows = {}
end

local function height(row)
    if row.wide then return math.floor(row.size * 0.78 + 0.5) end
    return row.size
end

-- Styles one AuraButton as the container makes it. Mouse stays off so clicks reach the plate.
local function style(button, row, group)
    local w, h = row.size, height(row)
    button:SetSize(w, h)
    call(button, "EnableMouse", false)
    call(button, "SetMouseClickEnabled", false)
    call(button, "SetMouseMotionEnabled", false)

    local border = E.border(button, group.gold and C.gold or C.line, C.inset)
    button.waiBorder = border
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", T.px(), -T.px())
    icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    local crop = 0.42 * h / w
    icon:SetTexCoord(0.08, 0.92, 0.5 - crop, 0.5 + crop)
    call(button, "SetIcon", icon)
    button.waiIcon = icon

    -- The client's countdown numbers on the icon (they take secret times; ours couldn't).
    local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cd:SetAllPoints(icon)
    call(cd, "SetDrawEdge", false)
    call(cd, "SetSwipeColor", 0, 0, 0, 0.55)
    call(cd, "SetUseAuraDisplayTime", true)
    E.cooldownText(cd, math.max(8, math.floor(h * 0.55)))
    call(button, "SetDurationCooldown", cd)
    button.waiCooldown = cd

    local top = CreateFrame("Frame", nil, button)
    top:SetAllPoints()
    top:SetFrameLevel((button:GetFrameLevel() or 1) + 3)
    local count = E.text(top, "display", math.max(8, math.floor(h * 0.5)), C.text, { outline = true, layer = "OVERLAY" })
    count:SetPoint("BOTTOMRIGHT", 1, 0)
    count:SetJustifyH("RIGHT")
    call(button, "SetApplicationCount", count)
    button.waiCount = count

    -- Debuffs take their dispel type's colour; enemy buffs only when purgeable (magic).
    local kind = Enum and Enum.CustomAuraButtonDispelTypeTextureStyle
    local k = not group.gold and kind and M.dispelCurve(group.helpful and "buff" or "debuff")
    if not k then return end
    for _, edge in ipairs(border.edges) do
        call(button, "AddDispelTypeTexture", edge, {
            style = kind.PreserveAsset, showWhenHarmful = not group.helpful, showWhenHelpful = group.helpful or false,
            showWithoutDispelType = not group.helpful, customDispelColorCurve = k,
        })
    end
end

local function sorting()
    local S, D = AuraContainerSortMethod, AuraContainerSortDirection
    if not (S and D) then return nil, nil end
    return S.Expiration or S.Default, D.Normal
end

-- One row's container: its groups in order, flowing away from `anchor` ("BOTTOMLEFT"...).
local function build(f, row, anchor, grow)
    if not M.loadAuras() then return nil end
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, f, "CustomAuraContainerTemplate")
    if not ok or not c or type(c.AddAuraGroup) ~= "function" or type(c.SetUnit) ~= "function" then return nil end
    c:SetFrameLevel(f:GetFrameLevel() + 4)
    local w, h = row.size, height(row)
    local per = 0
    for _, g in ipairs(row.groups) do per = per + g.max end
    c:SetSize(per * w + (per - 1) * SPACING, h)
    local A = AnchorUtil
    if A and A.FlowLayoutAxis and A.FlowDirection then
        call(c, "SetFlowLayoutAxis", A.FlowLayoutAxis.Horizontal)
        call(c, "SetFlowLayoutAnchorPoint", anchor)
        call(c, "SetFlowLayoutGrowthDirection", grow == "LEFT" and A.FlowDirection.Left or A.FlowDirection.Right,
            anchor:find("^TOP") and A.FlowDirection.Down or A.FlowDirection.Up)
        -- One pixel of slack: the client wraps on a strict comparison of summed float sizes.
        call(c, "SetFlowLayoutMaximumLineSize", per * w + (per - 1) * SPACING + T.px())
    end
    local method, direction = sorting()
    for i, g in ipairs(row.groups) do
        local opts = {
            maxFrameCount = g.max, sortMethod = method, sortDirection = direction,
            initializeFrame = function(button) ns.core.guard(style)(button, row, g) end,
            layout = {
                elementSpacing = SPACING, lineSpacing = SPACING, groupSpacing = SPACING, groupLineSpacing = SPACING,
                forceNewLine = false, elementWidth = w, elementHeight = h, layoutIndex = i,
            },
            candidateFilters = g.candidates,
        }
        -- A client that doesn't know a candidate filter still gets the group, unfiltered.
        if not call(c, "AddAuraGroup", g.key, g.filter, opts) then
            opts.candidateFilters = nil
            call(c, "AddAuraGroup", g.key, g.filter, opts)
        end
    end
    c:Hide()
    return c
end

local function retire(c)
    call(c, "SetEnabled", false)
    c:Hide()
end

-- Rebuilds this plate's containers when the options they snapshot changed, then places them.
function P:LayoutAuras()
    local sig = signature()
    if self.auraSig ~= sig then
        for key, c in pairs(self.rows) do
            retire(c)
            self.rows[key] = nil
        end
        local spec = rows()
        local below = M.db.debuffs.position == "below"
        if spec.debuffs then self.rows.debuffs = build(self, spec.debuffs, below and "TOPLEFT" or "BOTTOMLEFT", "RIGHT") end
        if spec.major then self.rows.major = build(self, spec.major, "TOPRIGHT", "LEFT") end
        -- Without the container (still loading) try again on the next layout.
        self.auraSig = (spec.debuffs and not self.rows.debuffs or spec.major and not self.rows.major) and nil or sig
        self.auraUnit = nil
    end
    self:PlaceAuras()
    self:Auras()
end

function P:PlaceAuras()
    local db = M.db
    local d, m = self.rows.debuffs, self.rows.major
    if d then
        d:ClearAllPoints()
        if db.debuffs.position == "below" then
            local under = db.cast.target and db.cast.textSize + 1 or 0
            d:SetPoint("TOPLEFT", self.health, "BOTTOMLEFT", 0, -(GAP * 2 + db.cast.height + under))
        else
            d:SetPoint("BOTTOMLEFT", self.health, "TOPLEFT", 0, db.name.size + GAP * 2)
        end
    end
    if m then
        -- Left of the cast icon's slot, so a cast starting never pushes it around.
        local x = GAP
        if db.cast.enabled then x = x + db.health.height + GAP + db.cast.height + GAP end
        m:ClearAllPoints()
        m:SetPoint("TOPRIGHT", self.health, "TOPLEFT", -x, 0)
    end
end

-- Points the containers at this plate's unit (or switches them off). Runs on Add and Refresh; the
-- container does the rest on its own.
function P:Auras()
    local on = self.unit ~= nil and not self.nameOnly
    for _, c in pairs(self.rows) do
        if not on then
            retire(c)
        elseif self.auraUnit ~= self.unit or not c:IsShown() then
            call(c, "SetUnit", self.unit)
            call(c, "SetEnabled", true)
            c:Show()
            call(c, "UpdateAllAuras")
        end
    end
    self.auraUnit = on and self.unit or nil
end

function P:ClearAuras()
    for _, c in pairs(self.rows) do retire(c) end
    self.auraUnit = nil
end
