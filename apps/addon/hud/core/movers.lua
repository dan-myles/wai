-- Movers: every piece of the wai UI sits on a mover, an invisible frame at a saved position. In edit
-- mode (/wui move, or "Edit layout" in the options) each one shows as a gold outline you drag; drops
-- snap to a grid and to the edges of other pieces. Positions live in the profile (E.db.movers) as
-- { point, relativePoint, x, y } against UIParent, so the agent can set them like any option.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

E.movers = {}
local GRID = 16
local SNAP = 8 -- how close an edge has to be to another one to snap to it
local unlocked = false
local selected
local toolbar, grid

local function round(v) return math.floor(v + 0.5) end

-- Where a named point of a frame is, in screen units.
local function pointXY(f, point)
    local l, b, w, h = f:GetLeft() or 0, f:GetBottom() or 0, f:GetWidth() or 0, f:GetHeight() or 0
    local x = point:find("LEFT") and l or point:find("RIGHT") and l + w or l + w / 2
    local y = point:find("TOP") and b + h or point:find("BOTTOM") and b or b + h / 2
    return x, y
end

-- Saves a mover against the nearest screen region, so it stays put when the resolution changes.
local function anchorFor(m)
    local x, y = m:GetCenter()
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local v = y > H * 2 / 3 and "TOP" or y < H / 3 and "BOTTOM" or ""
    local h = x > W * 2 / 3 and "RIGHT" or x < W / 3 and "LEFT" or ""
    local point = v .. h
    if point == "" then point = "CENTER" end
    local ux, uy = pointXY(UIParent, point)
    local mx, my = pointXY(m, point)
    return { point, point, round(mx - ux), round(my - uy) }
end

local function attach(m)
    local f = m.frame
    local point = m.pos[1]
    local function place()
        f:ClearAllPoints()
        f:SetPoint(point, m, point)
    end
    if f.IsProtected and f:IsProtected() then E.afterCombat("mover:" .. m.name, place) else place() end
end

local function place(m)
    -- A mover holding protected frames becomes protected itself: move it after combat.
    if InCombatLockdown() and ((m.frame.IsProtected and m.frame:IsProtected()) or m:IsProtected()) then
        return E.afterCombat("mover:" .. m.name, function() place(m) end)
    end
    m.pos = E.db and E.db.movers[m.name] or m.default
    m:ClearAllPoints()
    m:SetPoint(m.pos[1], UIParent, m.pos[2], m.pos[3], m.pos[4])
    attach(m)
end

function E.placeMovers()
    for _, m in pairs(E.movers) do place(m) end
end

-- Moves the dropped mover's edges onto the grid or onto a neighbour's edges.
local function snap(m)
    if IsShiftKeyDown() then return end
    local l, b, w, h = m:GetLeft(), m:GetBottom(), m:GetWidth(), m:GetHeight()
    local function best(value, size, targets)
        local pick, gap = nil, SNAP + 1
        for _, t in ipairs(targets) do
            for _, edge in ipairs({ value, value + size, value + size / 2 }) do
                local d = math.abs(edge - t)
                if d < gap then pick, gap = value + (t - edge), d end
            end
        end
        return pick
    end
    local xs, ys = { UIParent:GetWidth() / 2 }, { UIParent:GetHeight() / 2 }
    for _, o in pairs(E.movers) do
        if o ~= m and o:IsShown() and o:GetLeft() then
            local ol, ob, ow, oh = o:GetLeft(), o:GetBottom(), o:GetWidth(), o:GetHeight()
            for _, v in ipairs({ ol, ol + ow, ol + ow / 2 }) do xs[#xs + 1] = v end
            for _, v in ipairs({ ob, ob + oh, ob + oh / 2 }) do ys[#ys + 1] = v end
        end
    end
    local nl = best(l, w, xs) or round(l / GRID) * GRID
    local nb = best(b, h, ys) or round(b / GRID) * GRID
    m:ClearAllPoints()
    m:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", nl, nb)
end

local function save(m)
    E.db.movers[m.name] = anchorFor(m)
    E.save()
    place(m)
end

local function paint(m)
    local on = m == selected or m:IsMouseOver()
    m.border:SetBorder(T.alpha(on and C.gold or C.goldSoft, on and 1 or 0.75))
    m.border:SetFill(T.alpha(C.goldSoft, on and 0.26 or 0.14))
end

local NUDGE = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }

-- Arrow keys nudge the selected mover; every other key goes on to the game.
local function nudge(self, key)
    local d = NUDGE[key]
    if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(not d) end
    if not d or InCombatLockdown() then return end
    local p = anchorFor(self)
    p[3], p[4] = p[3] + d[1], p[4] + d[2]
    E.db.movers[self.name] = p
    E.save()
    place(self)
end

-- Only the selected mover listens to the keyboard. A key handler can switch keyboard input on by
-- itself in this client, and a shown frame that takes keys without passing them on swallows every
-- key (movement, chat, binds), so the handler exists only while a mover is selected.
local function select(m)
    local old = selected
    selected = m
    if old then
        old:SetScript("OnKeyDown", nil)
        old:EnableKeyboard(false)
        paint(old)
    end
    if m then
        m:SetScript("OnKeyDown", nudge)
        m:EnableKeyboard(true)
        if m.SetPropagateKeyboardInput then m:SetPropagateKeyboardInput(true) end
        paint(m)
    end
end

-- Puts `frame` on a mover called `name`. default: { point, relativePoint, x, y } against UIParent.
function E.mover(frame, name, label, default)
    local m = CreateFrame("Button", "WaiMover_" .. name, UIParent)
    m.name, m.label, m.default, m.frame = name, label, default, frame
    m:SetFrameStrata("DIALOG")
    m:SetMovable(true)
    m:SetClampedToScreen(true)
    m:RegisterForDrag("LeftButton")
    m:RegisterForClicks("AnyUp")
    m:SetSize(math.max(frame:GetWidth() or 0, 8), math.max(frame:GetHeight() or 0, 8))
    frame:HookScript("OnSizeChanged", function(_, w, h) m:SetSize(math.max(w, 8), math.max(h, 8)) end)
    m.border = E.border(m, C.goldSoft, T.alpha(C.goldSoft, 0.14), "OVERLAY")
    m.text = E.text(m, "display", 11, C.gold, { layer = "OVERLAY" })
    m.text:SetPoint("CENTER")
    m.text:SetText(label)
    m:EnableMouse(false)
    m:EnableKeyboard(false)
    m:Hide()
    m:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        select(self)
        self:StartMoving()
    end)
    m:SetScript("OnDragStop", ns.core.guard(function(self)
        self:StopMovingOrSizing()
        snap(self)
        save(self)
    end))
    m:SetScript("OnClick", ns.core.guard(function(self, button)
        if button == "RightButton" then
            E.db.movers[self.name] = nil
            E.save()
            place(self)
        else
            select(self)
        end
    end))
    m:SetScript("OnEnter", function(self)
        paint(self)
        T.tooltip(self, self.label, "Drag to move. Shift-drag to skip snapping.", "Arrow keys nudge once it's selected. Right-click puts it back.")
    end)
    m:SetScript("OnLeave", function(self)
        paint(self)
        GameTooltip:Hide()
    end)
    E.movers[name] = m
    if E.db then place(m) end
    return m
end

-- Edit mode -------------------------------------------------------------------------------------------

local function buildGrid()
    grid = CreateFrame("Frame", nil, UIParent)
    grid:SetAllPoints()
    grid:SetFrameStrata("BACKGROUND")
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local p = T.px()
    local function line(vertical, at, color)
        local t = T.solid(grid, "BACKGROUND", color)
        if vertical then
            t:SetPoint("TOPLEFT", at, 0)
            t:SetSize(p, H)
        else
            t:SetPoint("BOTTOMLEFT", 0, at)
            t:SetSize(W, p)
        end
    end
    local faint = T.alpha(C.lineStrong, 0.35)
    for x = W / 2 % (GRID * 4), W, GRID * 4 do line(true, x, faint) end
    for y = H / 2 % (GRID * 4), H, GRID * 4 do line(false, y, faint) end
    line(true, W / 2, T.alpha(C.goldDim, 0.8))
    line(false, H / 2, T.alpha(C.goldDim, 0.8))
end

local function buildToolbar()
    toolbar = CreateFrame("Frame", "WaiLayoutToolbar", UIParent)
    toolbar:SetFrameStrata("FULLSCREEN_DIALOG")
    toolbar:SetSize(460, 48)
    toolbar:SetPoint("TOP", 0, -24)
    T.panel(toolbar, 10)
    local title = E.text(toolbar, "display", 13, C.gold)
    title:SetPoint("TOPLEFT", 16, -10)
    title:SetText("Edit layout")
    toolbar.profile = E.text(toolbar, "regular", 11, C.muted)
    toolbar.profile:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    local done = T.button(toolbar, "gold", "Done", { height = 26, onClick = function() E.unlock(false) end })
    done:SetPoint("RIGHT", -12, 0)
    local reset = T.button(toolbar, "outline", "Reset all", { height = 26, onClick = function()
        E.db.movers = {}
        E.save()
        E.placeMovers()
    end })
    reset:SetPoint("RIGHT", done, "LEFT", -8, 0)
    local gridButton
    gridButton = T.button(toolbar, "outline", "Grid", { height = 26, onClick = function()
        grid:SetShown(not grid:IsShown())
    end })
    gridButton:SetPoint("RIGHT", reset, "LEFT", -8, 0)
end

function E.unlocked() return unlocked end

-- Shows (or hides) every mover for dragging. Not in combat: protected frames can't move then.
function E.unlock(on)
    if on and InCombatLockdown() then return E.print("Edit layout after combat.") end
    unlocked = on and true or false
    if unlocked then
        if not toolbar then buildToolbar() end
        if not grid then buildGrid() end
        toolbar.profile:SetText("Profile: " .. E.profileName() .. "  ·  Shift-drag skips snapping")
    end
    if toolbar then toolbar:SetShown(unlocked) end
    if grid then grid:SetShown(unlocked) end
    if not unlocked then select(nil) end
    for _, m in pairs(E.movers) do
        m:SetShown(unlocked)
        m:EnableMouse(unlocked)
        if unlocked then paint(m) end
    end
end

E.on("PLAYER_REGEN_DISABLED", function()
    if unlocked then E.unlock(false) end
end)
