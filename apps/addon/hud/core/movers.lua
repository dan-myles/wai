-- Movers and edit mode. Every piece of the wai UI sits on a mover, an invisible frame at a saved
-- position. In edit mode (/wai move, the settings window, or Blizzard's own Edit Mode entry points,
-- which editmode.lua sends here) each one shows as a gold outline: drag it, nudge it with the arrow
-- keys, or click it for the inspector, a small panel with that part's options from its module's
-- schema. Drops snap to a grid and to other pieces' edges. Positions live in the profile
-- (E.db.movers) as { point, relativePoint, x, y } against UIParent, so the agent can set them like
-- any option. Every change made in edit mode can be undone until it closes.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

E.movers = {}
local GRID = 16
local SNAP = 8 -- how close an edge has to be to another one to snap to it
local unlocked = false
local selected
local toolbar, grid, inspector
local history = {}

local function round(v) return math.floor(v + 0.5) end

-- Grid and snap are the player's, not the profile's: they're about how you like to edit.
local function prefs()
    WaiDB.hud = WaiDB.hud or {}
    WaiDB.hud.global = WaiDB.hud.global or {}
    local g = WaiDB.hud.global
    if g.editGrid == nil then g.editGrid = true end
    if g.editSnap == nil then g.editSnap = true end
    return g
end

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
    if inspector and inspector.mover == m then inspector.refreshPosition() end
end

function E.placeMovers()
    for _, m in pairs(E.movers) do place(m) end
end

-- Undo -----------------------------------------------------------------------------------------------
-- Entries: { kind = "mover", name, before } (before = nil means the default spot),
-- { kind = "option", path, before }, { kind = "module", name, before } (a whole part's settings),
-- { kind = "movers", before } (every position). Cleared when edit mode closes.

local function paintToolbar()
    if toolbar then toolbar.refresh() end
end

local function remember(entry)
    entry.at = GetTime()
    -- Arrow-key nudges on one mover are one step, not one per press.
    local last = history[#history]
    if last and entry.kind == "mover" and last.kind == "mover" and last.name == entry.name and entry.at - last.at < 1.5 then
        last.at = entry.at
        return
    end
    history[#history + 1] = entry
    paintToolbar()
end

local function moverEntry(name)
    return { kind = "mover", name = name, before = E.copy(E.db.movers[name]) }
end

function E.undo()
    local entry = table.remove(history)
    if not entry then return false end
    if entry.kind == "mover" then
        E.db.movers[entry.name] = entry.before
        E.save()
        if E.movers[entry.name] then place(E.movers[entry.name]) end
    elseif entry.kind == "movers" then
        E.db.movers = entry.before
        E.save()
        E.placeMovers()
    elseif entry.kind == "option" then
        local t, key = E.walk(E.db, entry.path, true)
        t[key] = entry.before
        E.save()
        local m = E.modules[entry.path:match("^[^%.]+")]
        if m then E.update(m) end
    elseif entry.kind == "module" then
        local m = E.modules[entry.name]
        E.db[entry.name] = entry.before
        if m then
            m.db = entry.before
            E.save()
            E.update(m)
        end
    end
    paintToolbar()
    if inspector and inspector:IsShown() then inspector.refresh() end
    return true
end

function E.canUndo() return #history > 0 end

-- Snapping ------------------------------------------------------------------------------------------

-- Moves the dropped mover's edges onto the grid or onto a neighbour's edges.
local function snap(m)
    if IsShiftKeyDown() or not prefs().editSnap then return end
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
    local on = m == selected
    local hover = m:IsMouseOver()
    local dim = selected and not on and not hover
    m.border:SetBorder(T.alpha(on and C.gold or C.goldSoft, on and 1 or (hover and 0.95 or (dim and 0.4 or 0.7))))
    m.border:SetFill(T.alpha(C.goldSoft, on and 0.24 or (hover and 0.18 or (dim and 0.05 or 0.1))))
    local c = on and C.gold or (dim and C.muted or C.goldSoft)
    m.text:SetTextColor(c[1], c[2], c[3])
end

local function paintAll()
    for _, m in pairs(E.movers) do paint(m) end
end

local NUDGE = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }

-- Arrow keys nudge the selected mover; every other key goes on to the game.
local function nudge(self, key)
    local d = NUDGE[key]
    if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(not d) end
    if not d or InCombatLockdown() then return end
    remember(moverEntry(self.name))
    local p = anchorFor(self)
    local step = IsShiftKeyDown() and 10 or 1
    p[3], p[4] = p[3] + d[1] * step, p[4] + d[2] * step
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
    end
    if m then
        m:SetScript("OnKeyDown", nudge)
        m:EnableKeyboard(true)
        if m.SetPropagateKeyboardInput then m:SetPropagateKeyboardInput(true) end
    end
    paintAll()
    if m then E.inspect(m) elseif inspector then inspector:Hide() end
end

function E.selectMover(name) select(name and E.movers[name] or nil) end
function E.selectedMover() return selected end

-- Puts `frame` on a mover called `name`. default: { point, relativePoint, x, y } against UIParent.
-- opts: { module = name (defaults to the part being initialised), keys = { option key prefixes the
-- inspector shows, relative to the module } }.
function E.mover(frame, name, label, default, opts)
    opts = opts or {}
    local m = CreateFrame("Button", "WaiMover_" .. name, UIParent)
    m.name, m.label, m.default, m.frame = name, label, default, frame
    m.module, m.keys = opts.module or E.initializing, opts.keys
    m:SetFrameStrata("DIALOG")
    m:SetMovable(true)
    m:SetClampedToScreen(true)
    m:RegisterForDrag("LeftButton")
    m:RegisterForClicks("AnyUp")
    m:SetSize(math.max(frame:GetWidth() or 0, 8), math.max(frame:GetHeight() or 0, 8))
    frame:HookScript("OnSizeChanged", function(_, w, h) m:SetSize(math.max(w, 8), math.max(h, 8)) end)
    m.border = E.border(m, C.goldSoft, T.alpha(C.goldSoft, 0.1), "OVERLAY")
    m.text = E.text(m, "display", 11, C.goldSoft, { layer = "OVERLAY" })
    m.text:SetPoint("CENTER")
    m.text:SetText(label)
    m:EnableMouse(false)
    m:EnableKeyboard(false)
    m:Hide()
    m:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        select(self)
        self.dragFrom = moverEntry(self.name)
        self:StartMoving()
    end)
    m:SetScript("OnDragStop", ns.core.guard(function(self)
        self:StopMovingOrSizing()
        if self.dragFrom then remember(self.dragFrom) end
        self.dragFrom = nil
        snap(self)
        save(self)
    end))
    m:SetScript("OnClick", ns.core.guard(function(self, button)
        if button == "RightButton" then
            remember(moverEntry(self.name))
            E.db.movers[self.name] = nil
            E.save()
            place(self)
        elseif selected == self then
            select(nil)
        else
            select(self)
        end
    end))
    m:SetScript("OnEnter", function(self)
        paint(self)
        T.tooltip(self, self.label, "Click for its options. Drag to move; Shift-drag skips snapping.",
            "Arrow keys nudge it once it's selected (Shift: 10). Right-click puts it back.")
    end)
    m:SetScript("OnLeave", function(self)
        paint(self)
        GameTooltip:Hide()
    end)
    E.movers[name] = m
    if E.db then place(m) end
    if unlocked then
        m:Show()
        m:EnableMouse(true)
        paint(m)
    end
    return m
end

-- Inspector ----------------------------------------------------------------------------------------
-- The selected piece's own options, Blizzard's per-system panel done wai's way: drawn from the
-- module's option schema with the same controls as the settings window, so whatever the inspector can
-- set, the settings window and the agent can too.

-- Which of a module's option rows belong to a mover: its own `keys`, else the rows under a key that
-- names it ("player.width" for the Player mover, "stance.size" for StanceBar), else all of them.
local function rowsFor(m, mod)
    local function under(key, prefix) return key == prefix or key:sub(1, #prefix + 1) == prefix .. "." end
    local match
    if m.keys then
        match = function(key)
            for _, p in ipairs(m.keys) do if under(key, p) then return true end end
            return false
        end
    else
        local name, best = m.name:lower(), nil
        for _, group in ipairs(mod.options or {}) do
            for _, row in ipairs(group.rows or {}) do
                local head = row.key:match("^([^%.]+)%.")
                if head and name:sub(1, #head) == head:lower() and (not best or #head > #best) then best = head end
            end
        end
        if best then match = function(key) return under(key, best) end end
    end
    local out = {}
    for _, group in ipairs(mod.options or {}) do
        local rows = {}
        for _, row in ipairs(group.rows or {}) do
            if not match or match(row.key) then rows[#rows + 1] = row end
        end
        if #rows > 0 then out[#out + 1] = { title = group.title, rows = rows } end
    end
    return out
end

local INSPECTOR_W, BODY_MAX = 330, 380

local function section(parent, text, y)
    local label = T.label(parent, "display", 10, C.goldDim)
    label:SetPoint("TOPLEFT", 0, y)
    label:SetText(text:upper())
    local line = T.fadedLine(parent, T.alpha(C.goldDim, 0.6))
    line:SetPoint("LEFT", label, "RIGHT", 10, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    return y - 22
end

-- Every option change the inspector makes is undoable.
local function wrap(path, set)
    return function(v)
        remember({ kind = "option", path = path, before = E.copy(E.get(path)) })
        set(v)
    end
end

local function page(m)
    local mod = m.module and E.modules[m.module]
    local p = CreateFrame("Frame", nil, inspector.scroll)
    p:SetWidth(INSPECTOR_W - 32)
    local y, rows = 0, {}
    for _, group in ipairs(mod and rowsFor(m, mod) or {}) do
        y = section(p, group.title, y)
        for _, row in ipairs(group.rows) do
            local r = E.control(p, mod, row, wrap)
            if r then
                r:SetPoint("TOPLEFT", 0, y)
                r:SetPoint("TOPRIGHT", 0, y)
                y = y - r:GetHeight() - 6
                rows[#rows + 1] = r
            end
        end
        y = y - 8
    end
    if #rows == 0 then
        local none = T.label(p, "regular", 12, C.muted)
        none:SetPoint("TOPLEFT", 0, y)
        none:SetPoint("RIGHT")
        none:SetSpacing(3)
        none:SetText("Only its place changes here. For anything else, ask wai.")
        y = y - 36
    end
    p:SetHeight(-y)
    p.rows = rows
    function p:Refresh() for _, r in ipairs(rows) do r:Refresh() end end
    return p
end

local function buildInspector()
    inspector = CreateFrame("Frame", "WaiLayoutInspector", UIParent)
    inspector:SetFrameStrata("FULLSCREEN_DIALOG")
    inspector:SetWidth(INSPECTOR_W)
    inspector:SetClampedToScreen(true)
    inspector:EnableMouse(true)
    T.panel(inspector, 10)
    inspector.pages = {}

    local title = T.label(inspector, "display", 14, C.gold)
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetPoint("RIGHT", -40, 0)
    title:SetWordWrap(false)
    local sub = T.label(inspector, "regular", 11, C.muted)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetPoint("RIGHT", -16, 0)
    sub:SetWordWrap(false)
    local close = T.button(inspector, "ghost", nil, { width = 24, height = 24, radius = 12, onClick = function() select(nil) end })
    close:SetPoint("TOPRIGHT", -10, -10)
    close.label = T.label(close, "regular", 16, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    local rule = T.fadedLine(inspector, T.alpha(C.goldDim, 0.7))
    rule:SetPoint("TOPLEFT", 12, -54)
    rule:SetPoint("TOPRIGHT", -12, -54)

    local scroll = CreateFrame("ScrollFrame", nil, inspector)
    scroll:SetPoint("TOPLEFT", 16, -66)
    scroll:SetPoint("RIGHT", -16, 0)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local child = self:GetScrollChild()
        local max = math.max(0, (child and child:GetHeight() or 0) - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    inspector.scroll = scroll

    local foot = T.fadedLine(inspector, T.alpha(C.goldDim, 0.5))
    foot:SetPoint("BOTTOMLEFT", 12, 52)
    foot:SetPoint("BOTTOMRIGHT", -12, 52)
    local half = (INSPECTOR_W - 40) / 2
    local resetPos = T.button(inspector, "outline", "Reset position", { width = half, height = 28, radius = 8, size = 12, onClick = function()
        local m = inspector.mover
        if not m then return end
        remember(moverEntry(m.name))
        E.db.movers[m.name] = nil
        E.save()
        place(m)
    end })
    resetPos:SetPoint("BOTTOMLEFT", 16, 14)
    local resetPart = T.button(inspector, "outline", "Reset its settings", { width = half, height = 28, radius = 8, size = 12, onClick = function()
        local m = inspector.mover
        if not (m and m.module and E.modules[m.module]) then return end
        remember({ kind = "module", name = m.module, before = E.copy(E.db[m.module]) })
        E.resetProfile(m.module)
        inspector.refresh()
    end })
    resetPart:SetPoint("BOTTOMRIGHT", -16, 14)
    resetPart:HookScript("OnEnter", function(self)
        local m = inspector.mover
        local mod = m and m.module and E.modules[m.module]
        if mod then T.tooltip(self, "Reset " .. mod.label, "Every " .. mod.label .. " setting goes back to wai's default. Undo brings them back.") end
    end)
    resetPart:HookScript("OnLeave", function() GameTooltip:Hide() end)
    inspector.resetPart = resetPart

    function inspector.refreshPosition()
        local m = inspector.mover
        if not m then return end
        local p = m.pos or m.default
        local mod = m.module and E.modules[m.module]
        sub:SetText(("%s%s %d, %d"):format(mod and (mod.label .. "  ·  ") or "", p[1]:lower(), p[3], p[4]))
    end

    function inspector.refresh()
        local m = inspector.mover
        if not m then return end
        title:SetText(m.label)
        inspector.refreshPosition()
        local pg = inspector.pages[m.name]
        if not pg then
            pg = page(m)
            inspector.pages[m.name] = pg
        end
        for _, other in pairs(inspector.pages) do other:SetShown(other == pg) end
        scroll:SetScrollChild(pg)
        scroll:SetVerticalScroll(0)
        pg:Refresh()
        local body = math.min(BODY_MAX, pg:GetHeight())
        scroll:SetHeight(math.max(body, 1))
        inspector:SetHeight(66 + body + 66)
        resetPart:SetDisabled(not (m.module and E.modules[m.module] and E.modules[m.module].options))
    end
    inspector:Hide()
end

-- Opens the inspector beside a mover, on whichever side has room.
function E.inspect(m)
    if not inspector then buildInspector() end
    inspector.mover = m
    inspector.refresh()
    inspector:ClearAllPoints()
    local x = m:GetCenter() or 0
    if x > UIParent:GetWidth() / 2 then
        inspector:SetPoint("RIGHT", m, "LEFT", -14, 0)
    else
        inspector:SetPoint("LEFT", m, "RIGHT", 14, 0)
    end
    if not inspector:IsShown() then
        inspector:Show()
        T.fadeIn(inspector, 0.12)
    end
end

function E.inspector() return inspector end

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

-- A pill that's on or off: gold text on a faint gold wash when on.
local function chip(parent, text, get, set)
    local b = T.button(parent, "outline", text, { height = 26, radius = 13, size = 11, padding = 22 })
    local function show()
        local on = get()
        b.bg:SetFill(on and T.alpha(C.gold, 0.1) or C.panel)
        b.bg:SetBorder(on and C.goldSoft or C.line)
        local c = on and C.gold or C.muted
        b.label:SetTextColor(c[1], c[2], c[3])
    end
    b:SetScript("OnClick", ns.core.guard(function()
        set(not get())
        show()
    end))
    b:HookScript("OnLeave", show)
    b.Refresh = show
    show()
    return b
end

local function buildToolbar()
    toolbar = CreateFrame("Frame", "WaiLayoutToolbar", UIParent)
    toolbar:SetFrameStrata("FULLSCREEN_DIALOG")
    toolbar:SetSize(720, 56)
    toolbar:SetPoint("TOP", 0, -20)
    toolbar:SetClampedToScreen(true)
    toolbar:EnableMouse(true)
    toolbar:SetMovable(true)
    toolbar:RegisterForDrag("LeftButton")
    toolbar:SetScript("OnDragStart", toolbar.StartMoving)
    toolbar:SetScript("OnDragStop", toolbar.StopMovingOrSizing)
    T.panel(toolbar, 10)
    local avatar = T.portrait(toolbar, 30, T.waiIcon)
    avatar:SetPoint("LEFT", 14, 0)
    local title = E.text(toolbar, "display", 14, C.gold)
    title:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 10, -1)
    title:SetText("Edit mode")
    local hint = E.text(toolbar, "regular", 11, C.muted)
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetText("Click a piece for its options")

    local done = T.button(toolbar, "gold", "Done", { width = 72, height = 28, radius = 8, onClick = function() E.unlock(false) end })
    done:SetPoint("RIGHT", -14, 0)
    local resetAll = T.button(toolbar, "outline", "Reset all", { height = 28, radius = 8, size = 12, onClick = function()
        remember({ kind = "movers", before = E.copy(E.db.movers) })
        E.db.movers = {}
        E.save()
        E.placeMovers()
    end })
    resetAll:SetPoint("RIGHT", done, "LEFT", -8, 0)
    resetAll:HookScript("OnEnter", function(self) T.tooltip(self, "Reset all", "Every piece goes back to its default spot. Undo brings them back.") end)
    resetAll:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local undo = T.button(toolbar, "outline", "Undo", { height = 28, radius = 8, size = 12, onClick = function() E.undo() end })
    undo:SetPoint("RIGHT", resetAll, "LEFT", -8, 0)
    local snapChip = chip(toolbar, "Snap", function() return prefs().editSnap end, function(on) prefs().editSnap = on end)
    snapChip:SetPoint("RIGHT", undo, "LEFT", -14, 0)
    local gridChip = chip(toolbar, "Grid", function() return prefs().editGrid end, function(on)
        prefs().editGrid = on
        if grid then grid:SetShown(on and unlocked) end
    end)
    gridChip:SetPoint("RIGHT", snapChip, "LEFT", -6, 0)

    local names = {}
    local profile = T.dropdown(toolbar, {
        label = "Profile",
        options = names,
        get = function() return E.profileName() end,
        set = function(name)
            E.setProfile(name)
            -- Positions and settings just changed under every undo entry.
            wipe(history)
            toolbar.refresh()
            if inspector and inspector:IsShown() then inspector.refresh() end
        end,
    })
    profile:SetWidth(210)
    profile:SetPoint("RIGHT", gridChip, "LEFT", -14, 0)

    -- Esc closes edit mode like any window (UISpecialFrames hides the toolbar).
    tinsert(UISpecialFrames, "WaiLayoutToolbar")
    toolbar:SetScript("OnHide", ns.core.guard(function() if unlocked then E.unlock(false) end end))

    function toolbar.refresh()
        wipe(names)
        for _, name in ipairs(E.profiles()) do names[#names + 1] = { name, name } end
        profile:Refresh()
        undo:SetDisabled(#history == 0)
        snapChip.Refresh()
        gridChip.Refresh()
    end
end

function E.unlocked() return unlocked end

-- Shows (or hides) every mover for dragging. Not in combat: protected frames can't move then.
function E.unlock(on)
    if on and InCombatLockdown() then return E.print("Edit mode opens after combat.") end
    on = on and true or false
    if on == unlocked then return end
    unlocked = on
    if unlocked then
        if not toolbar then buildToolbar() end
        if not grid then buildGrid() end
        wipe(history)
        toolbar.refresh()
    else
        select(nil)
        wipe(history)
    end
    if toolbar then
        toolbar:SetShown(unlocked)
        if unlocked then T.fadeIn(toolbar, 0.15) end
    end
    if grid then grid:SetShown(unlocked and prefs().editGrid) end
    for _, m in pairs(E.movers) do
        m:SetShown(unlocked)
        m:EnableMouse(unlocked)
        if unlocked then paint(m) end
    end
end

E.on("PLAYER_REGEN_DISABLED", function()
    if unlocked then E.unlock(false) end
end)
