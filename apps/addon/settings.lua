-- Settings: wai's one settings window (/wai, the gear in the chat header, right-click on the minimap
-- button). A left nav groups the pages: "wai" (chat and agent, fun, privacy and updates, developer)
-- and "Interface" (the wai UI's general page and one page per part, added by hud/core/options.lua
-- through settings.extend). The search box filters every page's rows by label and hint.
--
-- wai's own values live in WaiDB.settings (account-wide) unless a row says otherwise; anything reads
-- them with ns.settings.get(key). Add a row by adding an item to PAGES (minimap.lua does).

local _, ns = ...
local T = ns.theme
local C = T.C
local settings = {}
ns.settings = settings

local DEFAULTS = {
    typing = "normal", -- "instant" | "fast" | "normal"
    whisper = true, -- finished replies also go to chat while the window is closed
}

function settings.get(key)
    local saved = WaiDB.settings and WaiDB.settings[key]
    if saved == nil then return DEFAULTS[key] end
    return saved
end

function settings.set(key, value)
    WaiDB.settings = WaiDB.settings or {}
    WaiDB.settings[key] = value
end

-- Where each movable wai frame goes after "Reset window positions".
local HOMES = {
    WaiFrame = { "CENTER", 0, 0 },
    WaiVideo = { "CENTER", 0, 120 },
    WaiWaypoint = { "TOP", 0, -140 },
    WaiFishing = { "RIGHT", -40, 80 },
    WaiSettings = { "CENTER", 0, 0 },
}

local function resetPositions()
    WaiDB.ui, WaiDB.videoPos, WaiDB.wayPos, WaiDB.fishPos = nil, nil, nil, nil
    for name, home in pairs(HOMES) do
        local f = _G[name]
        if f then
            f:ClearAllPoints()
            f:SetPoint(home[1], UIParent, home[1], home[2], home[3])
        end
    end
    if WaiFrame then WaiFrame:SetSize(420, 560) end
end

local function version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get("wai", "Version") or "?"
end

-- Opens the chat first: notes from these buttons land there.
local function inChat(fn)
    return function()
        ns.ui.show()
        fn()
    end
end

-- Key binding ------------------------------------------------------------------------------------

local BINDING = "WAI_TOGGLE" -- declared in Bindings.xml; also under Key Bindings > AddOns
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true }

-- "CTRL-SHIFT-W" -> "Ctrl-Shift-W"; named keys ("NUMPAD1") use the client's own label.
local function keyText(key)
    if not key then return "Not set" end
    local mods, base = key:match("^(.-)([^-]+)$")
    local ok, label = pcall(GetBindingText, base)
    if not (ok and label and label ~= "") then label = base end
    return mods:gsub("CTRL%-", "Ctrl-"):gsub("ALT%-", "Alt-"):gsub("SHIFT%-", "Shift-"):gsub("META%-", "Cmd-") .. label
end

-- A key press as a binding string, in WoW's order (ALT-CTRL-SHIFT-KEY); nil for a modifier alone.
function settings.combo(key)
    if MODIFIERS[key] then return nil end
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

-- Whether a key press is wai's toggle key.
function settings.isToggleKey(key)
    local combo = settings.combo(key)
    for _, bound in ipairs({ GetBindingKey(BINDING) }) do
        if combo == bound then return true end
    end
    return false
end

-- Binds `key` (nil clears) to toggling wai in place of wai's old keys. Returns what that key did
-- before, or an error. Bindings are locked in combat.
local function bind(key)
    if InCombatLockdown() then return nil, "Key bindings can't change in combat." end
    for _, old in ipairs({ GetBindingKey(BINDING) }) do SetBinding(old) end
    local replaced
    if key then
        local action = GetBindingAction(key)
        if action and action ~= "" and action ~= BINDING then replaced = _G["BINDING_NAME_" .. action] or action end
        SetBinding(key, BINDING)
    end
    SaveBindings(GetCurrentBindingSet())
    return replaced
end

-- Label and hint on the left, the current key on the right. Click, then press a key (with any
-- modifiers); Esc cancels and right-click clears.
local function keybindRow(parent, item)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(40)
    local button = T.button(row, "outline", "Not set", { width = 120, height = 26, radius = 6, size = 11 })
    button:SetPoint("RIGHT", 0, 2)
    -- Label and hint stop short of the button instead of running under it.
    local label = T.label(row, "regular", 13, C.text)
    label:SetPoint("TOPLEFT", 0, -3)
    label:SetPoint("RIGHT", button, "LEFT", -10, 0)
    label:SetWordWrap(false)
    label:SetText(item.label)
    local hint = T.label(row, "regular", 11, C.muted)
    hint:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    hint:SetPoint("RIGHT", button, "LEFT", -10, 0)
    hint:SetWordWrap(false)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local capturing, message

    function row:Refresh()
        if capturing then return end
        button.label:SetText(keyText((GetBindingKey(BINDING))))
        hint:SetText(message or item.hint)
    end
    local function stop()
        capturing = false
        button:EnableKeyboard(false)
        row:Refresh()
    end
    local function finish(key)
        local replaced, err = bind(key)
        message = err or (replaced and ("Replaced " .. replaced)) or nil
        stop()
    end

    button:SetScript("OnClick", ns.core.guard(function(_, mouse)
        if mouse == "RightButton" then return finish(nil) end
        capturing, message = true, nil
        button.label:SetText("Press a key…")
        hint:SetText("Esc cancels · right-click clears")
        button:EnableKeyboard(true)
        -- Keep the key away from the game while choosing (otherwise W would also walk forward).
        if button.SetPropagateKeyboardInput then button:SetPropagateKeyboardInput(false) end
    end))
    button:SetScript("OnKeyDown", ns.core.guard(function(_, key)
        if not capturing or MODIFIERS[key] then return end
        if key == "ESCAPE" then return stop() end
        finish(settings.combo(key))
    end))
    button:SetScript("OnHide", function() if capturing then stop() end end)
    -- Setting OnKeyDown turns keyboard input on, which would swallow every key (movement, wai's own
    -- key) while settings are open. Only listen while choosing a key.
    button:EnableKeyboard(false)
    return row
end

-- wai's pages ------------------------------------------------------------------------------------
-- Declarative: each section's items become theme.lua rows. Interface pages (options.lua) build
-- themselves instead, with the same page methods (section, add, buttons, note).

local CLIP = "subway surfers gameplay"
local FAKE_CHAT = {
    { "xX_GankLord_Xx", "W streamer" }, { "moonglade_mommy", "chat is this real" },
    { "feral_frank", "LMAO the pet" }, { "auberdine_andy", "first" },
    { "tauren_tim", "drop the gold route" }, { "gnomer_gwen", "no way he pulled that" },
}

local PAGES = {
    {
        id = "chat", group = "wai", label = "Chat & agent", live = true,
        about = "Who answers, how to open wai and how replies arrive.",
        sections = {
            {
                title = "Chat",
                items = {
                    {
                        kind = "segmented", label = "Agent", hint = "Who answers; chats carry over",
                        options = { { "claude", "Claude" }, { "codex", "Codex" } },
                        get = function() return ns.core.agent() end,
                        set = function(name) ns.core.setAgent(name) end,
                    },
                    { kind = "keybind", label = "Toggle wai", hint = "Opens and closes the chat" },
                    {
                        kind = "segmented", key = "typing", label = "Typing speed", hint = "How replies appear",
                        options = { { "instant", "Instant" }, { "fast", "Fast" }, { "normal", "Normal" } },
                    },
                    { kind = "toggle", key = "whisper", label = "Whisper replies", hint = "Also post replies in chat while wai is closed" },
                },
            },
            {
                title = "Windows",
                items = {
                    { kind = "buttons", buttons = {
                        { "Open the chat", function() ns.ui.show() end },
                        { "Reset window positions", resetPositions },
                    } },
                },
            },
        },
    },
    {
        id = "fun", group = "wai", label = "Fun",
        about = "Cosmetic extras, and buttons to try them now.",
        sections = {
            {
                title = "Modes",
                items = {
                    {
                        kind = "toggle", label = "TikTok mode", hint = "Looping clip, captions and stream chat",
                        get = function() return WaiCharDB.tiktok end,
                        set = function(on)
                            ns.video.setTikTok(on)
                            if on then ns.video.request("clip", CLIP) end
                        end,
                    },
                    {
                        kind = "toggle", label = "Fishing mode", hint = "A calm fishing panel and fishing-aware replies",
                        get = function() return ns.fishing.on() end,
                        set = function(on) ns.fishing.setMode(on) end,
                    },
                    {
                        kind = "toggle", label = "Quiet music while fishing", hint = "So the bobber's splash stands out",
                        get = function() return ns.fishing.quiet() end,
                        set = function(on) ns.fishing.setQuiet(on) end,
                    },
                    {
                        kind = "toggle", label = "Killstreaks", hint = "Chopper Gunner at 11, Nuke at 25 (this character)",
                        get = function() return not WaiCharDB.killstreaksOff end,
                        set = function(on) WaiCharDB.killstreaksOff = (not on) or nil end,
                    },
                },
            },
            {
                title = "Try it",
                items = {
                    { kind = "grid", buttons = {
                        { "Chopper Gunner", function() ns.streak.test("chopper") end },
                        { "Nuke", function() ns.streak.test("nuke") end },
                        { "+1 kill", function() ns.streak.addKill() end },
                        { "Reset streak", function() ns.streak.reset() end },
                        { "Play a video", function() ns.video.request("video", CLIP) end },
                        { "Stream chat", function()
                            for _, line in ipairs(FAKE_CHAT) do ns.video.stream(line[1], line[2]) end
                        end },
                    } },
                },
            },
        },
    },
    {
        id = "about", group = "wai", label = "Privacy & updates", live = true,
        about = "What wai sends, and which releases you get.",
        sections = {
            {
                title = "Privacy",
                items = {
                    {
                        kind = "toggle", key = "telemetry", label = "Error reports", hint = "Anonymous; never your chats or names",
                        get = function() return settings.get("telemetry") == true end,
                    },
                    { kind = "buttons", buttons = { { "See what's sent", inChat(function() settings.showTelemetry() end) } } },
                },
            },
            {
                title = "Updates",
                items = {
                    {
                        kind = "segmented", label = "Updates", hint = "Nightly gets new features first",
                        options = { { "stable", "Stable" }, { "nightly", "Nightly" } },
                        get = function() return ns.core.track() end,
                        set = function(name) ns.core.setTrack(name) end,
                    },
                    { kind = "buttons", buttons = {
                        { "Check for updates", inChat(function() ns.core.requestUpdate() end) },
                        { "Help", inChat(function() ns.commands.run("/help") end) },
                    } },
                },
            },
        },
    },
    {
        id = "dev", group = "wai", label = "Developer",
        about = "For coding agents working on wai on this computer.",
        sections = {
            {
                title = "Developer",
                items = {
                    { kind = "toggle", key = "dev", label = "Dev mode", hint = "Agents can reload, screenshot, open windows" },
                    { kind = "note", text = "With it on, wai dev in a terminal can ask the game for these few fixed actions: never code, and never in combat. Leave it off unless you're building wai." },
                },
            },
        },
    },
}

local GROUPS = { { id = "wai", label = "wai" }, { id = "interface", label = "Interface" } }

-- Window layout ----------------------------------------------------------------------------------

local WIDTH, HEIGHT = 860, 620
local NAV = 200
local HEADER, FOOTER = 68, 46
local CONTENT = WIDTH - 12 - NAV - 18 - 18 -- the content column
local PAGE_W = CONTENT - 12 -- room for the scroll thumb
local PAD = 16 -- inside a section card
local INNER = PAGE_W - PAD * 2

local window, navScroll, navChild, content, scroll, empty, search
local footer = {}
local pages, specs, order = {}, {}, {}
local navButtons, groupLabels = {}, {}
local current = "chat" -- the open page, kept for the session
local query = ""
local extensions = {}

-- A scroll frame driven by the mouse wheel, with a thin gold thumb when its child overflows.
local function scroller(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf:EnableMouseWheel(true)
    local thumb = T.solid(parent, "OVERLAY", T.alpha(C.goldDim, 0.7))
    thumb:SetWidth(2)
    thumb:Hide()
    function sf:Fit()
        local child = self:GetScrollChild()
        local view, total = self:GetHeight() or 0, child and child:GetHeight() or 0
        local max = math.max(0, total - view)
        local at = math.min(max, math.max(0, self:GetVerticalScroll() or 0))
        self:SetVerticalScroll(at)
        thumb:SetShown(max > 0 and view > 0)
        if max <= 0 or view <= 0 then return end
        local h = math.max(24, view * view / total)
        thumb:SetHeight(h)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", self, "TOPRIGHT", 8, -(view - h) * at / max)
    end
    sf:SetScript("OnMouseWheel", function(self, delta)
        self:SetVerticalScroll((self:GetVerticalScroll() or 0) - delta * 48)
        self:Fit()
    end)
    return sf
end

-- A vertical hairline that fades out at both ends.
local function fadedRule(parent, color)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(T.px())
    local top, bottom = T.solid(f, "ARTWORK", C.clear), T.solid(f, "ARTWORK", C.clear)
    top:SetPoint("TOPLEFT")
    top:SetPoint("BOTTOMRIGHT", f, "RIGHT")
    bottom:SetPoint("TOPLEFT", f, "LEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    -- VERTICAL gradients run bottom (first colour) to top.
    T.gradient(top, "VERTICAL", color, T.alpha(color, 0))
    T.gradient(bottom, "VERTICAL", T.alpha(color, 0), color)
    return f
end

-- Pages ------------------------------------------------------------------------------------------
-- A page is a list of sections, each a card of rows. Every row carries its search text; layout()
-- flows only the rows matching the query and hides sections left empty.

local Page = {}

local function newPage(spec)
    local f = CreateFrame("Frame", nil, scroll)
    f:SetWidth(PAGE_W)
    f:SetHeight(1)
    f.spec, f.sections, f.rows = spec, {}, {}
    for k, v in pairs(Page) do f[k] = v end
    return f
end

-- Starts a section: an uppercase dim-gold label over a slate card.
function Page:section(title)
    local s = { title = title, items = {} }
    s.label = T.label(self, "display", 10, C.goldDim)
    s.label:SetText(title:upper())
    -- One anchor and a width: a second anchor on the page would pull it to the page's middle.
    s.line = T.fadedLine(self, T.alpha(C.goldDim, 0.5))
    s.line:SetPoint("LEFT", s.label, "RIGHT", 10, 0)
    s.line:SetWidth(math.max(20, PAGE_W - math.ceil(s.label:GetStringWidth() or 0) - 14))
    -- At the page's own level, so the rows (one above) always draw over it.
    s.card = CreateFrame("Frame", nil, self)
    s.card:SetFrameLevel(self:GetFrameLevel() or 1)
    T.box(s.card, 10, T.alpha(C.panel, 0.85), C.line)
    self.sections[#self.sections + 1] = s
    return s
end

-- Adds a row to the current section. `text` is what search matches (label and hint).
function Page:add(row, text)
    local s = self.sections[#self.sections] or self:section(self.spec.label)
    local item = { row = row, text = (text or ""):lower() }
    item.rule = T.solid(s.card, "ARTWORK", T.alpha(C.line, 0.9))
    item.rule:SetHeight(T.px())
    s.items[#s.items + 1] = item
    if row.Refresh then self.rows[#self.rows + 1] = row end
    return row
end

-- A row of equal outline buttons: { { label, onClick, hint }, ... }.
function Page:buttons(list)
    local row = CreateFrame("Frame", nil, self)
    row:SetHeight(30)
    local gap = 8
    local w = (INNER - gap * (#list - 1)) / #list
    local words = {}
    for i, b in ipairs(list) do
        local btn = T.button(row, "outline", b[1], { width = w, height = 30, radius = 8, size = 12, onClick = b[2] })
        btn:SetPoint("LEFT", (i - 1) * (w + gap), 0)
        if b[3] then
            btn:HookScript("OnEnter", function(self) T.tooltip(self, b[1], b[3]) end)
            btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
        end
        words[#words + 1] = b[1] .. " " .. (b[3] or "")
    end
    return self:add(row, table.concat(words, " "))
end

-- Compact buttons in three columns.
function Page:grid(list)
    local row = CreateFrame("Frame", nil, self)
    local gap = 8
    local w = (INNER - gap * 2) / 3
    local words = {}
    for i, b in ipairs(list) do
        local btn = T.button(row, "outline", b[1], { width = w, height = 28, radius = 6, size = 11, onClick = b[2] })
        btn:SetPoint("TOPLEFT", ((i - 1) % 3) * (w + gap), -math.floor((i - 1) / 3) * 36)
        words[#words + 1] = b[1]
    end
    row:SetHeight(math.ceil(#list / 3) * 36 - 8)
    return self:add(row, table.concat(words, " "))
end

-- A muted paragraph.
function Page:note(text)
    local row = CreateFrame("Frame", nil, self)
    local fs = T.label(row, "regular", 12, C.muted)
    fs:SetPoint("TOPLEFT")
    fs:SetWidth(INNER)
    fs:SetSpacing(3)
    fs:SetWordWrap(true)
    fs:SetText(text)
    row:SetHeight(math.ceil((fs:GetStringHeight() or 14) + 2))
    row.text = fs
    return self:add(row, text)
end

local function matches(text, q)
    return q == "" or text:find(q, 1, true) ~= nil
end

-- Flows the rows that match `q` and returns how many did.
function Page:layout(q)
    self.query = q
    local pageHit = matches(self.spec.label:lower(), q)
    local y, count = 0, 0
    for _, s in ipairs(self.sections) do
        local sectionHit = pageHit or matches(s.title:lower(), q)
        local shown = {}
        for _, item in ipairs(s.items) do
            local on = sectionHit or matches(item.text, q)
            item.row:SetShown(on)
            item.rule:Hide()
            if on then shown[#shown + 1] = item end
        end
        local any = #shown > 0
        s.label:SetShown(any)
        s.line:SetShown(any)
        s.card:SetShown(any)
        if any then
            count = count + #shown
            s.label:ClearAllPoints()
            s.label:SetPoint("TOPLEFT", 2, y)
            y = y - 20
            local top = y
            for i, item in ipairs(shown) do
                if i > 1 then
                    item.rule:ClearAllPoints()
                    item.rule:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, y)
                    item.rule:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, y)
                    item.rule:Show()
                end
                y = y - 10
                item.row:ClearAllPoints()
                item.row:SetPoint("TOPLEFT", PAD, y)
                item.row:SetPoint("TOPRIGHT", -PAD, y)
                y = y - item.row:GetHeight() - 10
            end
            s.card:ClearAllPoints()
            s.card:SetPoint("TOPLEFT", 0, top)
            s.card:SetPoint("TOPRIGHT", 0, top)
            s.card:SetHeight(top - y)
            y = y - 22
        end
    end
    self:SetHeight(math.max(1, -y))
    return count
end

function Page:refresh()
    for _, r in ipairs(self.rows) do r:Refresh() end
end

local function accessors(item)
    return item.get or function() return settings.get(item.key) end,
        item.set or function(value) settings.set(item.key, value) end
end

-- Builds a declarative page (PAGES above).
local function buildSections(page, spec)
    for _, sec in ipairs(spec.sections) do
        page:section(sec.title)
        for _, item in ipairs(sec.items) do
            local words = (item.label or "") .. " " .. (item.hint or "")
            if item.kind == "toggle" or item.kind == "segmented" then
                local get, set = accessors(item)
                local make = item.kind == "toggle" and T.toggle or T.segmented
                page:add(make(page, { label = item.label, hint = item.hint, options = item.options, get = get, set = set }), words)
            elseif item.kind == "keybind" then
                page:add(keybindRow(page, item), words)
            elseif item.kind == "buttons" then
                page:buttons(item.buttons)
            elseif item.kind == "grid" then
                page:grid(item.buttons)
            elseif item.kind == "note" then
                page:note(item.text)
            end
        end
    end
end

local function pageFor(id)
    if pages[id] then return pages[id] end
    local spec = specs[id]
    if not spec then return nil end
    local page = newPage(spec)
    if spec.sections then buildSections(page, spec) end
    if spec.build then spec.build(page) end
    page:layout(query)
    page:Hide()
    pages[id] = page
    return page
end

-- Nav --------------------------------------------------------------------------------------------

local hits = {} -- page id -> rows matching the search

local function paintNav()
    for id, b in pairs(navButtons) do
        local on = id == current
        local hover = b:IsMouseOver()
        b.bg:SetFill(on and T.alpha(C.gold, 0.07) or (hover and T.alpha(C.gold, 0.035) or C.clear))
        local c = on and C.gold or (hover and C.text or C.muted)
        b.label:SetTextColor(c[1], c[2], c[3])
        b.mark:SetShown(on)
        local n = query ~= "" and hits[id] or nil
        b.count:SetText(n and tostring(n) or "")
    end
end

-- Stacks the visible nav entries: each group's label, then its pages.
local function layoutNav()
    local y = 0
    for _, g in ipairs(GROUPS) do
        local any = false
        for _, id in ipairs(order) do
            if specs[id].group == g.id and (query == "" or (hits[id] or 0) > 0) then any = true end
        end
        local label = groupLabels[g.id]
        label:SetShown(any)
        if any then
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 12, y - (y == 0 and 4 or 14))
            y = y - (y == 0 and 26 or 36)
            for _, id in ipairs(order) do
                local b = navButtons[id]
                local on = specs[id].group == g.id and (query == "" or (hits[id] or 0) > 0)
                if specs[id].group == g.id then b:SetShown(on) end
                if on then
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 0, y)
                    b:SetPoint("TOPRIGHT", -6, y)
                    y = y - 28
                end
            end
        else
            for _, id in ipairs(order) do
                if specs[id].group == g.id then navButtons[id]:Hide() end
            end
        end
    end
    navChild:SetHeight(math.max(1, -y + 4))
    navScroll:Fit()
    paintNav()
end

-- Page switching ---------------------------------------------------------------------------------

-- Fades the content in and lets it rise 6px into place: quiet motion, nothing bounces.
local function reveal()
    content.t = 0
    content:SetAlpha(0)
    content.driver:SetScript("OnUpdate", function(self, elapsed)
        content.t = content.t + elapsed
        local p = math.min(1, content.t / 0.16)
        local ease = 1 - (1 - p) * (1 - p)
        content:SetAlpha(ease)
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", 12 + NAV + 18, -HEADER - 12 - 6 * (1 - ease))
        content:SetPoint("BOTTOMRIGHT", -18, FOOTER + 6 * (1 - ease))
        if p >= 1 then self:SetScript("OnUpdate", nil) end
    end)
end

local function show(id, quiet)
    if not specs[id] then id = order[1] end
    local changed = id ~= current or quiet == false
    current = id
    for pid, p in pairs(pages) do if pid ~= id then p:Hide() end end
    local page = pageFor(id)
    if page.query ~= query then page:layout(query) end
    content.title:SetText(specs[id].title or specs[id].label)
    content.about:SetText(specs[id].about or "")
    page:Show()
    page:refresh()
    scroll:SetScrollChild(page)
    scroll:SetVerticalScroll(0)
    scroll:Fit()
    empty:Hide()
    paintNav()
    if changed and window:IsShown() then reveal() end
    -- Fresh frames only know their size once the client has laid them out.
    C_Timer.After(0, function()
        scroll:Fit()
        navScroll:Fit()
    end)
end

-- Search -----------------------------------------------------------------------------------------

local function applySearch(text)
    query = strtrim((text or ""):lower())
    wipe(hits)
    if query == "" then
        layoutNav()
        return show(current, true)
    end
    -- Every page has to exist to be searched.
    local first
    for _, id in ipairs(order) do
        hits[id] = pageFor(id):layout(query)
        if hits[id] > 0 and not first then first = id end
    end
    layoutNav()
    if not first then
        for _, p in pairs(pages) do p:Hide() end
        content.title:SetText("No matches")
        content.about:SetText("")
        empty.text:SetText(("Nothing matches \"%s\"."):format(text))
        empty:Show()
        scroll:SetScrollChild(empty.spacer)
        scroll:Fit()
        return
    end
    show((hits[current] or 0) > 0 and current or first, true)
end

local function searchBox(parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(240, 30)
    holder.bg = T.box(holder, 8, C.inset, C.line)
    -- A magnifier from a ring and a short handle.
    local glass = holder:CreateTexture(nil, "OVERLAY")
    glass:SetTexture(T.RING)
    glass:SetSize(11, 11)
    glass:SetPoint("LEFT", 11, 1)
    glass:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    local handle = T.solid(holder, "OVERLAY", C.muted)
    handle:SetSize(5, 1.5)
    handle:SetPoint("CENTER", glass, "BOTTOMRIGHT", 0, 0)
    handle:SetRotation(-math.pi / 4)
    local box = CreateFrame("EditBox", "WaiSettingsSearch", holder)
    box:SetPoint("TOPLEFT", 28, 0)
    box:SetPoint("BOTTOMRIGHT", -26, 0)
    box:SetAutoFocus(false)
    box:SetFontObject(T.font("regular", 12))
    box:SetTextColor(C.text[1], C.text[2], C.text[3])
    box:SetMaxLetters(40)
    local placeholder = T.label(holder, "regular", 12, C.subtle)
    placeholder:SetPoint("LEFT", box, "LEFT", 0, 0)
    placeholder:SetText("Search settings")
    local clear = T.button(holder, "ghost", nil, { width = 20, height = 20, radius = 10, onClick = function()
        box:SetText("")
        box:ClearFocus()
    end })
    clear:SetPoint("RIGHT", -5, 0)
    clear.label = T.label(clear, "regular", 14, C.muted)
    clear.label:SetPoint("CENTER", 0, 1)
    clear.label:SetText("×")
    clear:Hide()
    local function focus(on)
        holder.bg:SetBorder(on and C.goldSoft or C.line)
        local c = on and C.goldSoft or C.muted
        glass:SetVertexColor(c[1], c[2], c[3])
        handle:SetVertexColor(c[1], c[2], c[3])
    end
    box:SetScript("OnEditFocusGained", function() focus(true) end)
    box:SetScript("OnEditFocusLost", function() focus(false) end)
    box:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then return self:SetText("") end
        self:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged", ns.core.guard(function(self)
        local text = self:GetText() or ""
        placeholder:SetShown(text == "")
        clear:SetShown(text ~= "")
        applySearch(text)
    end))
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() box:SetFocus() end)
    holder.box = box
    return holder
end

-- Footer -------------------------------------------------------------------------------------------

local function refreshFooter()
    local seen = ns.core.lastContact and ns.core.lastContact()
    -- The addon only polls while it waits for a reply, so no contact yet just means no messages yet.
    local text, color
    if not seen then
        text, color = "no messages yet this session", C.subtle
    elseif seen < 90 then
        text, color = "in touch", C.uncommon
    else
        text, color = ("last heard %dm ago"):format(seen / 60), C.goldSoft
    end
    footer.version:SetText("wai " .. version())
    footer.status:SetText("Bridge: " .. text)
    footer.dot:SetVertexColor(color[1], color[2], color[3])
end

-- The window ---------------------------------------------------------------------------------------

local function navButton(id)
    local spec = specs[id]
    local b = CreateFrame("Button", nil, navChild)
    b:SetHeight(26)
    b.bg = T.box(b, 6, C.clear)
    b.label = T.label(b, "display", 12, C.muted)
    b.label:SetPoint("LEFT", 14, 0)
    b.label:SetText(spec.label)
    b.mark = T.solid(b, "OVERLAY", C.goldSoft)
    b.mark:SetSize(2, 14)
    b.mark:SetPoint("LEFT", 2, 0)
    b.count = T.label(b, "medium", 10, C.goldSoft)
    b.count:SetPoint("RIGHT", -10, 0)
    b.count:SetJustifyH("RIGHT")
    b:SetScript("OnClick", ns.core.guard(function() show(id) end))
    b:SetScript("OnEnter", function(self)
        paintNav()
        if spec.about then T.tooltip(self, spec.label, spec.about) end
    end)
    b:SetScript("OnLeave", function()
        paintNav()
        GameTooltip:Hide()
    end)
    navButtons[id] = b
end

-- Gathers every page. Asked again on each open, so a part registered later still gets its page.
local function collect()
    local list = {}
    for _, spec in ipairs(PAGES) do list[#list + 1] = spec end
    for _, fn in ipairs(extensions) do
        for _, spec in ipairs(fn() or {}) do list[#list + 1] = spec end
    end
    local added = false
    for _, spec in ipairs(list) do
        if not specs[spec.id] then
            specs[spec.id] = spec
            order[#order + 1] = spec.id
            if navChild then navButton(spec.id) end
            added = true
        end
    end
    return added
end

local function build()
    collect()
    window = CreateFrame("Frame", "WaiSettings", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER")
    window:SetFrameStrata("DIALOG")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    tinsert(UISpecialFrames, "WaiSettings")
    T.panel(window, 12)

    -- Header: a draggable band with a soft gold sheen falling from the top edge.
    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function() window:StopMovingOrSizing() end)
    local sheen = T.solid(header, "BACKGROUND", C.clear, 3)
    sheen:SetPoint("TOPLEFT", 8, -1)
    sheen:SetPoint("BOTTOMRIGHT", -8, 0)
    T.gradient(sheen, "VERTICAL", T.alpha(C.gold, 0), T.alpha(C.gold, 0.07))
    local avatar = T.portrait(header, 40, T.waiIcon)
    avatar:SetPoint("LEFT", 18, -1)
    local title = T.label(header, "display", 17, C.gold)
    title:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 12, -3)
    title:SetText("Settings")
    local sub = T.label(header, "regular", 11, C.muted)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    sub:SetText("wai, and your whole interface")
    local close = T.button(header, "ghost", nil, { width = 26, height = 26, radius = 13, onClick = function() window:Hide() end })
    close:SetPoint("RIGHT", -14, 0)
    close.label = T.label(close, "regular", 17, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)
    search = searchBox(header)
    search:SetPoint("RIGHT", close, "LEFT", -12, 0)
    local rule = T.fadedLine(window, T.alpha(C.goldDim, 0.8))
    rule:SetPoint("TOPLEFT", 12, -HEADER)
    rule:SetPoint("TOPRIGHT", -12, -HEADER)

    -- Nav: groups of pages, scrolling when the Interface list runs long.
    navScroll = scroller(window)
    navScroll:SetPoint("TOPLEFT", 12, -HEADER - 10)
    navScroll:SetPoint("BOTTOMLEFT", 12, FOOTER + 6)
    navScroll:SetWidth(NAV)
    navChild = CreateFrame("Frame", nil, navScroll)
    navChild:SetWidth(NAV)
    navScroll:SetScrollChild(navChild)
    for _, g in ipairs(GROUPS) do
        local label = T.label(navChild, "display", 10, C.goldDim)
        label:SetText(g.label:upper())
        groupLabels[g.id] = label
    end
    for _, id in ipairs(order) do navButton(id) end
    local divider = fadedRule(window, T.alpha(C.goldDim, 0.55))
    divider:SetPoint("TOPLEFT", 12 + NAV + 8, -HEADER - 14)
    divider:SetPoint("BOTTOMLEFT", 12 + NAV + 8, FOOTER + 10)

    -- Content: the page's title and line, then its sections, scrolling.
    content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT", 12 + NAV + 18, -HEADER - 12)
    content:SetPoint("BOTTOMRIGHT", -18, FOOTER)
    content.driver = CreateFrame("Frame", nil, content)
    content.title = T.label(content, "display", 18, C.gold)
    content.title:SetPoint("TOPLEFT", 2, -6)
    content.about = T.label(content, "regular", 12, C.muted)
    content.about:SetPoint("TOPLEFT", content.title, "BOTTOMLEFT", 0, -6)
    content.about:SetPoint("RIGHT", -12, 0)
    content.about:SetWordWrap(false)
    scroll = scroller(content)
    scroll:SetPoint("TOPLEFT", 0, -64)
    scroll:SetPoint("BOTTOMRIGHT", -12, 6)
    empty = CreateFrame("Frame", nil, content)
    empty:SetPoint("TOPLEFT", 0, -80)
    empty:SetPoint("TOPRIGHT", -12, -80)
    empty:SetHeight(60)
    empty.text = T.label(empty, "display", 13, C.text)
    empty.text:SetPoint("TOP")
    empty.text:SetJustifyH("CENTER")
    local hint = T.label(empty, "regular", 12, C.muted)
    hint:SetPoint("TOP", empty.text, "BOTTOM", 0, -8)
    hint:SetJustifyH("CENTER")
    hint:SetText("Try other words, or just ask wai.")
    empty.spacer = CreateFrame("Frame", nil, scroll)
    empty.spacer:SetSize(PAGE_W, 1)
    empty:Hide()

    -- Footer: the bridge's status and the version on the left, quick ways out on the right.
    local frule = T.fadedLine(window, T.alpha(C.goldDim, 0.5))
    frule:SetPoint("BOTTOMLEFT", 12, FOOTER)
    frule:SetPoint("BOTTOMRIGHT", -12, FOOTER)
    footer.dot = T.dot(window, 8, C.subtle, "OVERLAY")
    footer.dot:SetPoint("BOTTOMLEFT", 22, FOOTER / 2 - 4)
    footer.version = T.label(window, "display", 11, C.gold)
    footer.version:SetPoint("LEFT", footer.dot, "RIGHT", 8, 0)
    footer.status = T.label(window, "regular", 11, C.muted)
    footer.status:SetPoint("LEFT", footer.version, "RIGHT", 10, 0)
    local chat = T.button(window, "outline", "Open the chat", { height = 26, radius = 6, size = 11, onClick = function()
        window:Hide()
        ns.ui.show()
    end })
    chat:SetPoint("BOTTOMRIGHT", -18, (FOOTER - 26) / 2)
    local esc = T.label(window, "regular", 11, C.subtle)
    esc:SetPoint("RIGHT", chat, "LEFT", -12, 0)
    esc:SetText("Esc closes")

    -- Some values come from the bridge (the agent, the track), so live pages refresh while open.
    local t = 0
    window:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        if t < 1 then return end
        t = 0
        refreshFooter()
        local page = pages[current]
        if page and specs[current].live and page:IsShown() then page:refresh() end
    end)
    window:SetScript("OnHide", function()
        search.box:ClearFocus()
        GameTooltip:Hide()
    end)
    layoutNav()
    window:Hide()
end

-- Public API ---------------------------------------------------------------------------------------

-- Adds pages after wai's own: fn returns a list of page specs { id, group, label, about, build =
-- function(page) }, asked when the window is first built (so every part has registered by then).
function settings.extend(fn)
    extensions[#extensions + 1] = fn
end

function settings.page()
    return current
end

function settings.isShown()
    return window ~= nil and window:IsShown()
end

-- Opens on `id` (a page; nil keeps the last one). Already open, it just switches.
function settings.open(id)
    if not window then build() elseif collect() then layoutNav() end
    local was = window:IsShown()
    window:Show()
    show(id or current, was)
    refreshFooter()
    if not was then T.fadeIn(window, 0.15) end
end

function settings.close()
    if window then window:Hide() end
end

-- Asking for another page while open switches to it instead of closing.
function settings.toggle(id)
    if window and window:IsShown() and (not id or id == current) then return window:Hide() end
    settings.open(id)
end

-- Typed into the search box, as the player would.
function settings.search(text)
    if not window then build() end
    search.box:SetText(text or "")
end

-- A note in the chat explaining exactly what error reports contain, and what's queued now.
function settings.showTelemetry()
    local on = settings.get("telemetry") == true
    local lines = {
        "|cffffd100Error reports|r  " .. (on and "on" or "off"),
        "|cff9298a3Each report holds an event type (lua_error, stalled, claude_error, codex_error, ...), a short detail with your character name and realm removed, the wai version, OS, client build and a random install id. Never your chats, quests or names. Off unless you turn it on. In a terminal, `wai telemetry show` lists everything queued and sent.|r",
    }
    local pending = ns.core.pendingReports()
    lines[#lines + 1] = ("|cffffd100Waiting to send|r  %d"):format(#pending)
    for _, r in ipairs(pending) do lines[#lines + 1] = "|cff9298a3" .. r:gsub("\t", ": ") .. "|r" end
    ns.core.note(table.concat(lines, "\n"))
end

-- For later releases: add a row (and its default) without touching the window code.
settings.PAGES = PAGES
settings.DEFAULTS = DEFAULTS
