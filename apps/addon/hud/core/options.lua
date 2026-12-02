-- The wai UI options window (/wui). Left: General (on/off, which parts run, profiles) and one page
-- per module; right: that module's option groups, drawn from its schema with the theme.lua rows.
-- It's deliberately small: the long tail of settings is what you ask wai for.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local WIDTH, HEIGHT, NAV = 760, 560, 170
local window, nav, body, scroll
local pages = {}
local current = "general"

local function setter(path, row)
    return function(v)
        local ok, err = E.set(path, v)
        if not ok then E.print(err) end
        if row and row.reload then E.print("That change applies after /reload.") end
    end
end

-- One schema row as a theme.lua control. `wrap(path, set)` lets edit mode's inspector see each change
-- (for undo) before it goes through.
local function control(parent, m, row, wrap)
    local path = E.nameOf(m) .. "." .. row.key
    local o = { label = row.label, hint = row.hint, get = function() return E.get(path) end, set = setter(path, row) }
    if wrap then o.set = wrap(path, o.set) end
    if row.type == "toggle" then return T.toggle(parent, o) end
    if row.type == "range" then
        o.min, o.max, o.step = row.min, row.max, row.step
        return T.slider(parent, o)
    end
    if row.type == "color" then return T.swatch(parent, o) end
    if row.type == "select" then
        o.options = row.values
        if #row.values <= 4 then
            local width = 0
            for _, v in ipairs(row.values) do width = width + #v[2] end
            if width <= 28 then return T.segmented(parent, o) end
        end
        return T.dropdown(parent, o)
    end
end

E.control = control

local function sectionLabel(parent, text, y)
    local label = T.label(parent, "display", 10, C.goldDim)
    label:SetPoint("TOPLEFT", 0, y)
    label:SetText(text:upper())
    local line = T.fadedLine(parent, T.alpha(C.goldDim, 0.6))
    line:SetPoint("LEFT", label, "RIGHT", 10, 0)
    line:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    return y - 24
end

local function place(parent, row, y)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", 0, y)
    return y - row:GetHeight() - 8
end

-- A module's banner (its optional `banner()`: { text, button, onClick }): a status line over its
-- options, with a button when there's something to do.
local function banner(page, m)
    local text = T.label(page, "regular", 11, C.muted)
    text:SetPoint("TOPLEFT", 0, 0)
    text:SetPoint("TOPRIGHT", 0, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    local action
    local b = T.button(page, "outline", " ", { width = 230, height = 26, radius = 8, onClick = function() if action then action() end end })
    b:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -8)
    b:SetWidth(230)
    local row = { height = 0 }
    function row:Refresh()
        local info = m.banner() or {}
        text:SetText(info.text or "")
        action = info.onClick
        b:SetShown(info.button ~= nil)
        if info.button and b.label then b.label:SetText(info.button) end
    end
    row:Refresh()
    return row, -64
end

local function modulePage(m)
    local page = CreateFrame("Frame", nil, scroll)
    page:SetWidth(WIDTH - NAV - 56)
    local y = 0
    local rows = {}
    if m.banner then
        local row, used = banner(page, m)
        rows[#rows + 1] = row
        y = used
    end
    for _, group in ipairs(m.options or {}) do
        y = sectionLabel(page, group.title, y)
        for _, row in ipairs(group.rows or {}) do
            local r = control(page, m, row)
            if r then
                rows[#rows + 1] = r
                y = place(page, r, y)
            end
        end
        y = y - 10
    end
    page:SetHeight(-y)
    function page:Refresh() for _, r in ipairs(rows) do r:Refresh() end end
    return page
end

-- General: the master switch, which parts run, profiles.
local function generalPage()
    local page = CreateFrame("Frame", nil, scroll)
    page:SetWidth(WIDTH - NAV - 56)
    local rows = {}
    local y = sectionLabel(page, "wai UI", 0)
    local master = T.toggle(page, {
        label = "Use the wai UI",
        hint = "Replaces the default unit frames, bars, plates, bags and more. Applies after /reload.",
        get = function() return E.enabled() end,
        set = function(on)
            E.setEnabled(nil, on)
            E.print("Type /reload to " .. (on and "turn on" or "turn off") .. " the wai UI.")
        end,
    })
    rows[#rows + 1] = master
    y = place(page, master, y)
    local edit = T.button(page, "outline", "Edit mode", { height = 30, radius = 8, onClick = function()
        window:Hide()
        E.unlock(true)
    end })
    edit:SetPoint("TOPLEFT", 0, y)
    edit:SetWidth(150)
    local setup = T.button(page, "outline", "Run setup again", { height = 30, radius = 8, onClick = function()
        window:Hide()
        if E.install then E.install() end
    end })
    setup:SetPoint("LEFT", edit, "RIGHT", 8, 0)
    setup:SetWidth(150)
    y = y - 46

    y = sectionLabel(page, "Parts", y)
    for _, m in ipairs(E.list) do
        local row = T.toggle(page, {
            label = m.label,
            get = function() return E.enabled(E.nameOf(m)) end,
            set = function(on)
                E.setEnabled(E.nameOf(m), on)
                E.print(m.label .. " " .. (on and "turns on" or "turns off") .. " after /reload.")
            end,
        })
        rows[#rows + 1] = row
        y = place(page, row, y)
    end

    y = sectionLabel(page, "Profiles", y - 6)
    local names = {}
    local profile = T.dropdown(page, {
        label = "Profile",
        hint = "Shared by every character that picks it.",
        options = names,
        get = function() return E.profileName() end,
        set = function(name) E.setProfile(name) end,
    })
    -- The list changes as profiles come and go.
    local refresh = profile.Refresh
    function profile:Refresh()
        wipe(names)
        for _, name in ipairs(E.profiles()) do names[#names + 1] = { name, name } end
        refresh(self)
    end
    rows[#rows + 1] = profile
    y = place(page, profile, y)
    local buttons = {
        { "New", function()
            local n = #E.profiles() + 1
            E.setProfile("Profile " .. n, E.profileName())
            window.refresh()
        end },
        { "Reset", function() E.resetProfile() window.refresh() end },
        { "Export", function() if E.showExport then E.showExport() end end },
        { "Import", function() if E.showImport then E.showImport() end end },
    }
    local w = (page:GetWidth() - 24) / #buttons
    for i, b in ipairs(buttons) do
        local btn = T.button(page, "outline", b[1], { width = w, height = 28, radius = 8, size = 12, onClick = b[2] })
        btn:SetPoint("TOPLEFT", (i - 1) * (w + 8), y)
    end
    y = y - 40
    local tip = T.label(page, "regular", 12, C.muted)
    tip:SetPoint("TOPLEFT", 0, y)
    tip:SetPoint("RIGHT")
    tip:SetSpacing(3)
    tip:SetText("Or just ask wai: \"healer layout, party frames on the left\", \"make my target frame bigger\", \"only show my debuffs on nameplates\".")
    y = y - 40
    page:SetHeight(-y)
    function page:Refresh() for _, r in ipairs(rows) do r:Refresh() end end
    return page
end

local navButtons = {}
local function paintNav()
    for id, b in pairs(navButtons) do
        local on = id == current
        b.bg:SetFill(on and T.alpha(C.gold, 0.07) or C.clear)
        local c = on and C.gold or (b:IsMouseOver() and C.text or C.muted)
        b.label:SetTextColor(c[1], c[2], c[3])
        b.mark:SetShown(on)
    end
end

local function show(id)
    current = id
    for pid, p in pairs(pages) do p:SetShown(pid == id) end
    if not pages[id] then
        pages[id] = id == "general" and generalPage() or modulePage(E.modules[id])
    end
    local page = pages[id]
    page:Show()
    page:Refresh()
    scroll:SetScrollChild(page)
    scroll:SetVerticalScroll(0)
    paintNav()
end

local function navButton(id, text, y)
    local b = CreateFrame("Button", nil, nav)
    b:SetHeight(28)
    b:SetPoint("TOPLEFT", 0, y)
    b:SetPoint("TOPRIGHT", 0, y)
    b.bg = T.box(b, 6, C.clear)
    b.label = T.label(b, "display", 12, C.muted)
    b.label:SetPoint("LEFT", 12, 0)
    b.label:SetText(text)
    b.mark = T.solid(b, "OVERLAY", C.goldSoft)
    b.mark:SetSize(2, 14)
    b.mark:SetPoint("LEFT", 2, 0)
    b:SetScript("OnClick", ns.core.guard(function() show(id) end))
    b:SetScript("OnEnter", paintNav)
    b:SetScript("OnLeave", paintNav)
    navButtons[id] = b
end

local function build()
    window = CreateFrame("Frame", "WaiUIOptions", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    tinsert(UISpecialFrames, "WaiUIOptions")
    T.panel(window, 10)

    local avatar = T.portrait(window, 30, T.waiIcon)
    avatar:SetPoint("TOPLEFT", 14, -14)
    local title = T.label(window, "display", 15, C.gold)
    title:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 10, -1)
    title:SetText("wai UI")
    local sub = T.label(window, "regular", 11, C.muted)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    sub:SetText("Your interface, your way")
    local close = T.button(window, "ghost", nil, { width = 24, height = 24, radius = 12, onClick = function() window:Hide() end })
    close:SetPoint("TOPRIGHT", -10, -12)
    close.label = T.label(close, "regular", 16, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    local rule = T.fadedLine(window, T.alpha(C.goldDim, 0.7))
    rule:SetPoint("TOPLEFT", 12, -58)
    rule:SetPoint("TOPRIGHT", -12, -58)

    nav = CreateFrame("Frame", nil, window)
    nav:SetPoint("TOPLEFT", 12, -70)
    nav:SetPoint("BOTTOMLEFT", 12, 12)
    nav:SetWidth(NAV)
    navButton("general", "General", 0)
    local y = -32
    for _, m in ipairs(E.list) do
        if m.options then
            navButton(E.nameOf(m), m.label, y)
            y = y - 30
        end
    end

    body = CreateFrame("Frame", nil, window)
    body:SetPoint("TOPLEFT", NAV + 28, -74)
    body:SetPoint("BOTTOMRIGHT", -16, 14)
    T.box(body, 8, T.alpha(C.inset, 0.4))
    scroll = CreateFrame("ScrollFrame", nil, body)
    scroll:SetPoint("TOPLEFT", 14, -12)
    scroll:SetPoint("BOTTOMRIGHT", -14, 12)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local child = self:GetScrollChild()
        local max = math.max(0, (child and child:GetHeight() or 0) - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    function window.refresh()
        local page = pages[current]
        if page then page:Refresh() end
    end
    window:SetScript("OnShow", function() window.refresh() end)
    window:Hide()
end

function E.options(page)
    if not window then build() end
    if window:IsShown() and not page then return window:Hide() end
    window:Show()
    show(page or current)
end

SLASH_WAIUI1 = "/wui"
SlashCmdList.WAIUI = ns.core.guard(function(msg)
    msg = strtrim(msg or ""):lower()
    if msg == "move" or msg == "edit" then return E.unlock(not E.unlocked()) end
    if msg == "undo" then return E.undo() end
    if msg == "install" or msg == "setup" then return E.install and E.install() end
    if msg == "reset" then return E.resetProfile() end
    E.options(E.modules[msg] and msg or nil)
end)
