-- The wai UI's pages in wai's settings window (settings.lua, /wai): Interface > General (on/off,
-- edit layout, keybind mode, setup, which parts run, profiles) and one page per part, drawn from its
-- option schema with the theme.lua rows. It's deliberately small: the long tail of settings is what
-- you ask wai for. E.control turns one schema row into a control; edit mode's inspector uses it too.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

-- One line per part, under its title and in the nav's tooltip.
local ABOUT = {
    units = "Player, target, party and raid frames, and cast bars.",
    bars = "Action bars, the stance and pet bars, and their keys.",
    plates = "Nameplates over enemies and friends.",
    auras = "Your buffs and debuffs.",
    bags = "One bag window for everything you carry.",
    chat = "The game's chat frames, restyled.",
    info = "Small panels for gold, durability, latency and bag space.",
    maps = "The round minimap and its buttons.",
    worldmap = "wai's own world map.",
    tooltip = "Where tooltips appear and what they show.",
    skins = "Blizzard's windows in wai's look.",
    gear = "Upgrade marks for your class, spec and level.",
    quests = "wai's quest tracker.",
    meter = "Damage, healing and more, from the game's own combat data.",
    misc = "Loot, rolls, alerts, timers and smaller pieces.",
}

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

-- The way into each tool, for the General page and /wai move, /wai bind, /wai setup. Each closes the
-- settings window first: they need the screen.
local function needsUI(fn)
    return function()
        ns.settings.close()
        if not E.enabled() then return E.print("Turn on the wai UI first: /wai, then Interface > General.") end
        fn()
    end
end
E.tools = {
    move = needsUI(function() E.openEditMode() end),
    bind = needsUI(function()
        local bars = E.modules.bars
        if not (bars and bars.bind) then return E.print("Keybind mode needs the wai action bars.") end
        bars.bind(not bars.binding)
    end),
    setup = needsUI(function() if E.install then E.install() end end),
}

-- A part's banner (its optional `banner()`: { text, button, onClick }): a status line over its
-- options, with a button when there's something to do.
local function banner(page, m)
    local row = CreateFrame("Frame", nil, page)
    row:SetHeight(62)
    local text = T.label(row, "regular", 12, C.muted)
    text:SetPoint("TOPLEFT", 0, -2)
    text:SetPoint("TOPRIGHT", 0, -2)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetSpacing(3)
    local action
    local b = T.button(row, "outline", " ", { width = 230, height = 26, radius = 8, onClick = function()
        if not action then return end
        action()
        row:Refresh()
    end })
    b:SetPoint("BOTTOMLEFT", 0, 0)
    function row:Refresh()
        local info = m.banner() or {}
        text:SetText(info.text or "")
        action = info.onClick
        b:SetShown(info.button ~= nil)
        if info.button and b.label then b.label:SetText(info.button) end
    end
    row:Refresh()
    return row
end

local function modulePage(page, m)
    if m.banner then
        page:section("Status")
        page:add(banner(page, m), "")
    end
    for _, group in ipairs(m.options or {}) do
        page:section(group.title)
        for _, row in ipairs(group.rows or {}) do
            local r = control(page, m, row)
            if r then page:add(r, (row.label or "") .. " " .. (row.hint or "")) end
        end
    end
end

-- General: the master switch, the tools, which parts run, profiles.
local function generalPage(page)
    page:section("wai UI")
    page:add(T.toggle(page, {
        label = "Use the wai UI",
        hint = "Replaces the default unit frames, bars, plates, bags and more. Applies after /reload.",
        get = function() return E.enabled() end,
        set = function(on)
            E.setEnabled(nil, on)
            E.print("Type /reload to " .. (on and "turn on" or "turn off") .. " the wai UI.")
        end,
    }), "use the wai ui on off replace interface")
    page:buttons({
        { "Edit layout", E.tools.move, "Drag every piece; click one for its options. Also /wai move or /editmode." },
        { "Keybind mode", E.tools.bind, "Point at an action button and press a key. Also /wai bind." },
        { "Run setup again", E.tools.setup, "Pick a starting layout. Also /wai setup." },
        { "Gear window", function() if E.tools.gear then E.tools.gear() end end, "Your best gear for this level, where it drops, and your wishlist. Also /wai gear." },
    })

    page:section("Parts")
    for _, m in ipairs(E.list) do
        if m.options or m.Initialize then
            page:add(T.toggle(page, {
                label = m.label,
                get = function() return E.enabled(E.nameOf(m)) end,
                set = function(on)
                    E.setEnabled(E.nameOf(m), on)
                    E.print(m.label .. " " .. (on and "turns on" or "turns off") .. " after /reload.")
                end,
            }), m.label)
        end
    end

    page:section("Profiles")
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
    page:add(profile, "profile profiles shared")
    page:buttons({
        { "New", function()
            E.setProfile("Profile " .. (#E.profiles() + 1), E.profileName())
            page:refresh()
        end, "A copy of this profile." },
        { "Reset", function()
            E.resetProfile()
            page:refresh()
        end, "Back to the defaults." },
        { "Export", function() if E.showExport then E.showExport() end end, "A string to share." },
        { "Import", function() if E.showImport then E.showImport() end end, "Paste a profile string." },
    })
    page:note("Or just ask wai: \"healer layout, party frames on the left\", \"make my target frame bigger\", \"only show my debuffs on nameplates\".")
end

ns.settings.extend(function()
    local list = {
        { id = "ui", group = "interface", label = "General", title = "Interface",
          about = "Turn the wai UI on, edit its layout, pick parts and profiles.", build = generalPage },
    }
    for _, m in ipairs(E.list) do
        if m.options then
            list[#list + 1] = {
                id = "ui:" .. E.nameOf(m), group = "interface", label = m.label,
                about = ABOUT[E.nameOf(m)] or ("Options for " .. m.label:lower() .. "; or ask wai."),
                build = function(page) modulePage(page, m) end,
            }
        end
    end
    return list
end)

-- Opens wai's settings on the wai UI's General page, or on one part's page. With no part, a second
-- call closes it.
function E.options(part)
    if not part then return ns.settings.toggle("ui") end
    ns.settings.open((part == "general" or not E.modules[part]) and "ui" or ("ui:" .. part))
end
