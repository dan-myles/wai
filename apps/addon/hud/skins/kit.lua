-- The skin kit: turns Blizzard's retail-style widgets (Forever's frames are Mainline ones: NineSlice,
-- ButtonFrameTemplate, mixins, the Menu system) into wai's look in place, so every window reads like
-- wai's own controls (theme.lua). Everything here changes textures, fonts and colours only: no secure
-- attributes, no replaced Blizzard functions (hooksecurefunc / HookScript only), no protected calls, no
-- reparenting. Art is hidden with alpha so Blizzard's own SetAtlas / Show calls can't bring it back.
-- Each widget is skinned once (its `waiSkin` flag).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

local K = {}
ns.skinKit = K
K.portraitMode = "ring"

local guard = function(fn) return ns.core.guard(fn) end
local alpha = T.alpha

local function paint(fs, c)
    if fs and fs.SetTextColor then fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
end
K.paint = paint

-- "FriendsFrame.IgnoreListWindow" -> the frame, or nil.
function K.get(path)
    local t = _G
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return type(t) == "table" and t or nil
end

-- A child frame or region by its parentKey. rawget, so a mixin method of the same name never
-- passes for a child (and a stub's catch-all methods don't either).
local function key(f, k)
    local v = type(f) == "table" and rawget(f, k) or nil
    return type(v) == "table" and v or nil
end
K.key = key

local function name(f)
    return f and f.GetName and f:GetName() or nil
end

-- A part of a Blizzard widget by key, or by its old global name (`<name><key>`).
function K.part(f, k)
    if type(f) ~= "table" then return nil end
    local v = key(f, k)
    if v then return v end
    local n = name(f)
    v = n and _G[n .. k]
    return type(v) == "table" and v or nil
end
local part = K.part

function K.hide(r)
    if type(r) == "table" and r.SetAlpha then r:SetAlpha(0) end
end
local hide = K.hide

local function isTexture(r)
    return r and r.GetObjectType and r:GetObjectType() == "Texture"
end

-- Hides a frame's own textures (not its children's), except those in `keep`. A NineSlice is pure
-- art, except SettingsFrameTemplate's, which carries the window title: only its textures go.
function K.strip(f, keep)
    if not f or not f.GetRegions then return end
    for _, r in ipairs({ f:GetRegions() }) do
        if isTexture(r) and not (keep and keep[r]) then hide(r) end
    end
    local nine = key(f, "NineSlice")
    if nine and key(nine, "Text") then K.strip(nine) else hide(nine) end
end

-- Hides a button's state textures (normal, pushed, highlight, disabled).
local function states(b)
    if not b then return end
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if b[g] then hide(b[g](b)) end
    end
end
K.states = states

local function parts(f, keys)
    for _, k in ipairs(keys) do hide(part(f, k)) end
end
-- UIPanelButtonTemplate's slices are Left/Middle/Right; ThreeSliceButtonTemplate's (the game menu's
-- BigRedThreeSlice) middle is Center, re-atlased on every press and enable; UIMenuButtonStretchTemplate
-- (key binding slots) is a nine-part stretch.
local PANEL_ART = { "Left", "Middle", "Right", "Center", "LeftSeparator", "RightSeparator", "Mid",
    "TopLeft", "TopRight", "BottomLeft", "BottomRight", "TopMiddle", "BottomMiddle", "MiddleLeft", "MiddleRight",
    "MiddleMiddle" }

-- Font objects: Blizzard buttons swap font objects on hover and disable, so ours carry the colour.
local fonts = {}
local FACES = { display = E.media.font, regular = T.MEDIA .. "Geist-Regular.ttf", medium = T.MEDIA .. "Geist-Medium.ttf" }
function K.font(face, size, c)
    local f255 = function(v) return math.floor(v * 255 + 0.5) end
    local id = ("WaiSkin_%s%d_%02x%02x%02x"):format(face, size, f255(c[1]), f255(c[2]), f255(c[3]))
    if fonts[id] then return fonts[id] end
    local f = CreateFont(id)
    if not f:SetFont(FACES[face], size, "") then f:SetFont(STANDARD_TEXT_FONT, size, "") end
    f:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    if face == "display" then
        f:SetShadowOffset(1, -1)
        f:SetShadowColor(0, 0, 0, 0.9)
    end
    fonts[id] = f
    return f
end

-- Restyles a Blizzard FontString in a wai face, size and colour.
function K.text(fs, face, size, c)
    if not fs or not fs.SetFontObject then return end
    fs:SetFontObject(T.font(face, size))
    paint(fs, c)
    if face == "display" and fs.SetShadowOffset then
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 0.9)
    end
end

-- A label Blizzard recolours as its state changes (Settings rows go NORMAL_FONT_COLOR gold when
-- enabled, grey when not): Geist off-white, and gold or white remapped to it as they're set, since
-- on slate gold reads as a title. Grey, red and other colours pass through.
local function golden(r, g, b)
    if type(r) ~= "number" then return false end
    return (r > 0.95 and g > 0.7 and g < 0.9 and b < 0.15) or (r > 0.95 and g > 0.95 and b > 0.95)
end
function K.label(fs, size, c)
    if not fs or fs.waiInk or not fs.SetTextColor then return fs end
    fs.waiInk = true
    c = c or C.text
    local r, g, b
    if fs.GetTextColor then r, g, b = fs:GetTextColor() end
    K.text(fs, "regular", size or 13, (r == nil or golden(r, g, b)) and c or { r, g, b })
    local busy = false
    hooksecurefunc(fs, "SetTextColor", function(self, nr, ng, nb)
        if busy or not golden(nr, ng, nb) then return end
        busy = true
        pcall(paint, self, c)
        busy = false
    end)
    return fs
end

-- An invisible region on `owner`, offset from `anchor` (default the owner), to draw borders around.
function K.rect(owner, anchor, x1, y1, x2, y2)
    local r = owner:CreateTexture(nil, "BACKGROUND")
    anchor = anchor or owner
    r:SetPoint("TOPLEFT", anchor, "TOPLEFT", x1 or 0, y1 or 0)
    r:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", x2 or 0, y2 or 0)
    return r
end

-- A square 1px border with an optional fill, drawn on `owner` around `rect` (a region; default the
-- owner). Like E.border, but able to wrap a part of a widget (an icon, a dropdown's visible box).
function K.border(owner, rect, border, fill, layer)
    layer = layer or "BACKGROUND"
    rect = rect or owner
    owner = E.canvas(owner)
    local b = { edges = {} }
    if fill then
        b.fill = T.solid(owner, layer, fill, -7)
        b.fill:SetPoint("TOPLEFT", rect, "TOPLEFT")
        b.fill:SetPoint("BOTTOMRIGHT", rect, "BOTTOMRIGHT")
    end
    local p = T.px()
    local function edge(a1, a2, w, h)
        local t = T.solid(owner, layer, border or C.line, -6)
        t:SetPoint(a1, rect, a1)
        t:SetPoint(a2, rect, a2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
        b.edges[#b.edges + 1] = t
    end
    edge("TOPLEFT", "TOPRIGHT", nil, p)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, p)
    edge("TOPLEFT", "BOTTOMLEFT", p)
    edge("TOPRIGHT", "BOTTOMRIGHT", p)
    function b:SetBorder(c) for _, t in ipairs(self.edges) do E.paint(t, c) end end
    function b:SetFill(c) if self.fill then E.paint(self.fill, c) end end
    function b:SetShown(on) for _, t in ipairs(self.edges) do t:SetShown(on) end if self.fill then self.fill:SetShown(on) end end
    return b
end

-- A faded gold hairline (DESIGN.md's divider) across `parent`, `y` from its top (or bottom, when
-- `bottom`), inset `x` from both sides. A child frame of textures only, so no layout counts it.
function K.divider(parent, y, bottom, x, c)
    local d = T.fadedLine(parent, c or C.goldDim)
    d.waiSkip = true
    local a = bottom and "BOTTOM" or "TOP"
    d:SetPoint(a .. "LEFT", parent, a .. "LEFT", x or 0, y or 0)
    d:SetPoint(a .. "RIGHT", parent, a .. "RIGHT", -(x or 0), y or 0)
    return d
end

-- A row's highlight as a faint gold wash (lists: addons, categories, icons).
function K.wash(b, a)
    local h = b and b.GetHighlightTexture and b:GetHighlightTexture()
    if not (h and h.SetColorTexture) then return end
    h:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], a or 0.07)
    if h.SetBlendMode then h:SetBlendMode("BLEND") end
end

-- Secure widgets (action buttons, secure templates) are never touched, in or out of combat.
local function secure(f)
    return f.IsProtected and f:IsProtected() and true or false
end
K.secure = secure

local function enabled(b)
    return not b.IsEnabled or b:IsEnabled() ~= false
end

local function hover(b, enter, leave)
    b:HookScript("OnEnter", guard(enter))
    b:HookScript("OnLeave", guard(leave))
end

-- Follows a widget's state without hooking its methods: `read()` is polled by an OnUpdate on a
-- child frame of ours (it only runs while the widget is visible) and `apply(value)` runs on change,
-- and once now. `tick(dt)`, if given, runs every frame (easing).
function K.watch(owner, read, apply, tick)
    local w = CreateFrame("Frame", nil, owner)
    w.waiSkip = true
    -- Placed and sized so the client counts it as drawn; it takes no mouse.
    w:SetSize(1, 1)
    w:SetPoint("TOPLEFT")
    local last = read()
    apply(last)
    w:SetScript("OnUpdate", guard(function(_, dt)
        local v = read()
        if v ~= last then
            last = v
            apply(v)
        end
        if tick then tick(dt) end
    end))
    return w
end

-- Buttons -----------------------------------------------------------------------------------------

-- Background and highlight art: a template's slices and plates, and the hover washes other addons
-- add. Artwork and overlay stay, where buttons keep their icons and arrows.
local PLATE = { BACKGROUND = true, BORDER = true, HIGHLIGHT = true }

-- Hides a skinned button's art again and shows ours: Blizzard re-atlases its slices and other addons
-- (Polestar mirrors the alpha of the button it follows) put art back after we skinned. `bare`
-- (b.waiBare) hides every texture that isn't ours and child frames that are only textures (another
-- addon's backdrop), for text-only buttons like the game menu's.
function K.restrip(b)
    if not b or b.waiSkin ~= "button" then return end
    parts(b, PANEL_ART)
    states(b)
    hide(key(b, "NineSlice"))
    for _, r in ipairs({ b:GetRegions() }) do
        if b.waiOwn[r] then
            r:SetAlpha(1)
        elseif isTexture(r) then
            local layer = r.GetDrawLayer and r:GetDrawLayer()
            if b.waiBare or PLATE[layer] then hide(r) end
        end
    end
    if not b.waiBare or not b.GetChildren then return end
    for _, c in ipairs({ b:GetChildren() }) do
        if not c.waiSkip and not name(c) and c.GetRegions then
            local art = true
            for _, r in ipairs({ c:GetRegions() }) do
                if not isTexture(r) then art = false end
            end
            if art and select("#", c:GetChildren()) == 0 then hide(c) end
        end
    end
end

-- The box sits `pad` inside the button's top and bottom: templates whose art has transparent margins
-- (the game menu's) are laid out edge to edge, and the box would make them one slab.
function K.pad(b, pad)
    if not b or not b.waiBox then return end
    b.waiBox:ClearAllPoints()
    b.waiBox:SetPoint("TOPLEFT", b, "TOPLEFT", 0, -pad)
    b.waiBox:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, pad)
end

local GOLD_HOVER = T.hex("E3BE63")

-- UIPanelButtonTemplate, ThreeSliceButtonTemplate, UIMenuButtonStretchTemplate and kin, as T.button:
-- `outline` (slate, hairline, gold text and goldDim hairline on hover) or, with opts.primary, `gold`
-- (goldSoft fill, ink Friz). opts: { face = "display" (Friz; outline defaults to Geist), primary,
-- bare = true (see K.restrip), pad = n (see K.pad) }.
function K.button(b, opts)
    if not b or b.waiSkin or secure(b) then return b end
    opts = opts or {}
    b.waiSkin = "button"
    b.waiBare = opts.bare and true or false
    b.waiBox = K.rect(b)
    b.waiBorder = K.border(b, b.waiBox, C.line, C.panel)
    b.waiOwn = { [b.waiBox] = true, [b.waiBorder.fill] = true }
    for _, t in ipairs(b.waiBorder.edges) do b.waiOwn[t] = true end
    K.pad(b, opts.pad or 0)
    K.restrip(b)
    local fs = (b.GetFontString and b:GetFontString()) or key(b, "Text")
    local primary = opts.primary and true or false
    local face = opts.face or (primary and "display" or "regular")
    local text, lit = primary and C.ink or C.text, primary and C.ink or C.gold
    if b.SetNormalFontObject then
        b:SetNormalFontObject(K.font(face, 12, text))
        b:SetHighlightFontObject(K.font(face, 12, lit))
        b:SetDisabledFontObject(K.font(face, 12, C.subtle))
    end
    local function draw()
        local on = enabled(b)
        local hot = on and b.waiHover
        if primary and on then
            b.waiBorder:SetBorder(hot and GOLD_HOVER or C.goldSoft)
            b.waiBorder:SetFill(hot and GOLD_HOVER or C.goldSoft)
        else
            b.waiBorder:SetBorder(hot and C.goldDim or C.line)
            b.waiBorder:SetFill(hot and C.panelHover or C.panel)
        end
        paint(fs, not on and C.subtle or hot and lit or text)
    end
    b.waiPaint = draw
    hover(b, function() b.waiHover = true draw() end, function() b.waiHover = false draw() end)
    b:HookScript("OnEnable", guard(draw))
    b:HookScript("OnDisable", guard(draw))
    draw()
    return b
end

-- A window's × : ghost, goldSoft, gold on hover. A close button with a caption is a text button.
function K.close(b)
    if not b or b.waiSkin or secure(b) then return b end
    local caption = b.GetText and b:GetText()
    if type(caption) == "string" and caption ~= "" then return K.button(b) end
    b.waiSkin = "close"
    states(b)
    hide(key(b, "Border"))
    local x = T.label(b, "regular", 16, C.goldSoft)
    x:SetPoint("CENTER", 0, 1)
    x:SetJustifyH("CENTER")
    x:SetText("×")
    b.waiLabel = x
    hover(b, function() paint(x, C.gold) end, function() paint(x, C.goldSoft) end)
    return b
end

-- A small arrow button (a slider's or dropdown's steppers, a pager): Blizzard's art gone, a goldSoft
-- chevron pointing `dir` ("left", "right", "up", "down"), gold on hover, subtle when disabled.
local TURN = { up = 0, left = math.pi / 2, down = math.pi, right = -math.pi / 2 }
function K.stepper(b, dir)
    if not b or b.waiSkin or secure(b) then return b end
    b.waiSkin = "stepper"
    states(b)
    K.strip(b)
    local a = b:CreateTexture(nil, "OVERLAY")
    a:SetTexture(T.ARROW)
    a:SetSize(9, 9)
    a:SetPoint("CENTER")
    if a.SetRotation then a:SetRotation(TURN[dir] or 0) end
    b.waiArrow = a
    local function draw()
        E.paint(a, not enabled(b) and C.subtle or b.waiHover and C.gold or C.goldSoft)
    end
    b.waiPaint = draw
    hover(b, function() b.waiHover = true draw() end, function() b.waiHover = false draw() end)
    b:HookScript("OnEnable", guard(draw))
    b:HookScript("OnDisable", guard(draw))
    draw()
    return b
end

-- Column headers (Who, Raid...): flat, no button art, a hairline under them.
function K.header(b)
    if not b or b.waiSkin or secure(b) then return b end
    b.waiSkin = "header"
    parts(b, PANEL_ART)
    hide(b.GetHighlightTexture and b:GetHighlightTexture())
    local line = T.solid(b, "BACKGROUND", C.line)
    line:SetHeight(T.px())
    line:SetPoint("BOTTOMLEFT", 2, 0)
    line:SetPoint("BOTTOMRIGHT", -2, 0)
    return b
end

-- Tabs ----------------------------------------------------------------------------------------------
-- PanelTabButtonTemplate (PanelTemplates_SelectTab/DeselectTab), PanelTopTabButtonTemplate and
-- TabSystem tabs (SetTabSelected). Active: gold Friz, a 7% gold wash, a 2px goldSoft underline.
-- Inactive: muted, gold on hover.

local TAB_ART = {
    "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight",
    "RightHighlight", "LeftDisabled", "MiddleDisabled", "RightDisabled", "HighlightTexture", "Selected",
}

local function tabText(tab)
    return part(tab, "Text") or (tab.GetFontString and tab:GetFontString())
end

function K.tabState(tab, selected)
    if not tab or tab.waiSkin ~= "tab" then return end
    if selected ~= nil then tab.waiSelected = selected end
    local on = tab.waiSelected
    tab.waiWash:SetShown(on and true or false)
    tab.waiLine:SetShown(on and true or false)
    paint(tabText(tab), (on or tab.waiHover) and C.gold or C.muted)
end

local tabHooks
local function hookTabs()
    if tabHooks then return end
    tabHooks = true
    -- Blizzard swaps font objects on select; repaint after it.
    if PanelTemplates_SelectTab then
        hooksecurefunc("PanelTemplates_SelectTab", guard(function(tab) K.tabState(tab, true) end))
    end
    if PanelTemplates_DeselectTab then
        hooksecurefunc("PanelTemplates_DeselectTab", guard(function(tab) K.tabState(tab, false) end))
    end
end

local function selectedNow(tab)
    if tab.isSelected ~= nil then return tab.isSelected and true or false end
    local owner = tab.GetParent and tab:GetParent()
    if PanelTemplates_GetSelectedTab and owner and tab.GetID then
        local ok, id = pcall(PanelTemplates_GetSelectedTab, owner)
        if ok and id then return id == tab:GetID() end
    end
    -- PanelTemplates disables the selected tab.
    return not enabled(tab)
end

-- Tabs selected by a radio group (Settings' Game / AddOns) say so only through their art: the
-- active slices are shown. Alpha 0 keeps them invisible; IsShown still answers.
local function shownActive(tab)
    if tab.isSelected ~= nil then return tab.isSelected and true or false end
    local active = key(tab, "LeftActive") or key(tab, "Selected")
    if active and active.IsShown then return active:IsShown() and true or false end
    return selectedNow(tab)
end

-- opts: { box = { x1, y1, x2, y2 } (the visible box inside the tab; top tabs have a transparent
-- top margin), watch = true (follow the active art; for tabs no PanelTemplates call selects) }.
function K.tab(tab, opts)
    if not tab or tab.waiSkin or secure(tab) then return tab end
    opts = opts or {}
    tab.waiSkin = "tab"
    hookTabs()
    parts(tab, TAB_ART)
    hide(tab.GetHighlightTexture and tab:GetHighlightTexture())
    local inset = opts.box or { 3, -3, -3, 3 }
    local box = K.rect(tab, nil, inset[1], inset[2], inset[3], inset[4])
    tab.waiBorder = K.border(tab, box, C.line, C.bg)
    tab.waiWash = T.solid(tab, "BACKGROUND", alpha(C.gold, 0.07), -5)
    tab.waiWash:SetPoint("TOPLEFT", box, "TOPLEFT")
    tab.waiWash:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT")
    tab.waiLine = T.solid(tab, "ARTWORK", C.goldSoft)
    tab.waiLine:SetHeight(2)
    tab.waiLine:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT")
    tab.waiLine:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT")
    local fs = tabText(tab)
    if fs then K.text(fs, "display", 12, C.muted) end
    if tab.SetNormalFontObject then
        tab:SetNormalFontObject(K.font("display", 12, C.muted))
        tab:SetHighlightFontObject(K.font("display", 12, C.gold))
        tab:SetDisabledFontObject(K.font("display", 12, C.gold))
    end
    if rawget(tab, "SetTabSelected") then
        hooksecurefunc(tab, "SetTabSelected", guard(function(self, on) K.tabState(self, on and true or false) end))
    end
    hover(tab, function() tab.waiHover = true K.tabState(tab) end, function() tab.waiHover = false K.tabState(tab) end)
    if opts.watch then
        K.watch(tab, function() return shownActive(tab) end, function(on) K.tabState(tab, on) end)
    else
        K.tabState(tab, selectedNow(tab))
    end
    return tab
end

-- Every tab of a frame: <name>Tab1..n, frame.Tabs, a TabSystem.
function K.tabs(f, opts)
    if not f then return end
    local n = name(f)
    if n then
        for i = 1, 12 do K.tab(_G[n .. "Tab" .. i], opts) end
    end
    if type(key(f, "Tabs")) == "table" then for _, tab in ipairs(key(f, "Tabs")) do K.tab(tab, opts) end end
    local system = key(f, "TabSystem")
    if system and type(system.tabs) == "table" then for _, tab in ipairs(system.tabs) do K.tab(tab, opts) end end
end

-- Fields --------------------------------------------------------------------------------------------

-- InputBoxTemplate / SearchBoxTemplate: the recessed inset field in Geist, goldSoft border on focus,
-- the search glass and placeholder muted.
function K.edit(e)
    if not e or e.waiSkin or secure(e) then return e end
    e.waiSkin = "edit"
    parts(e, { "Left", "Middle", "Right", "Mid" })
    hide(key(e, "Background"))
    hide(key(e, "NineSlice"))
    e.waiBorder = K.border(e, K.rect(e, nil, -5, 1, 0, -1), C.line, C.inset)
    if e.SetFontObject then e:SetFontObject(K.font("regular", 12, C.text)) end
    if e.SetTextColor then paint(e, C.text) end
    local glass = key(e, "searchIcon") or key(e, "SearchIcon")
    if glass then E.paint(glass, C.muted) end
    local hint = key(e, "Instructions")
    if hint then K.text(hint, "regular", 12, C.subtle) end
    local clear = key(e, "clearButton")
    if clear and key(clear, "texture") then E.paint(key(clear, "texture"), C.muted) end
    e:HookScript("OnEditFocusGained", guard(function() e.waiBorder:SetBorder(C.goldSoft) end))
    e:HookScript("OnEditFocusLost", guard(function() e.waiBorder:SetBorder(C.line) end))
    return e
end

-- UICheckButtonTemplate and kin, in one of two looks. "box" (default): a 14px inset square whose
-- centre fills goldSoft when checked. "toggle": wai's switch (T.toggle), a 36x20 rounded track that
-- fills goldSoft with an ink knob sliding across. State is read, never hooked (K.watch), so Blizzard's
-- own SetChecked calls (Settings, the addon list) stay untouched. opts: { style = "toggle" }.
local function checked(cb)
    return cb.GetChecked and cb:GetChecked() and true or false
end

function K.check(cb, opts)
    if not cb or cb.waiSkin or secure(cb) then return cb end
    opts = opts or {}
    cb.waiSkin = "check"
    cb.waiStyle = opts.style == "toggle" and "toggle" or "box"
    states(cb)
    for _, g in ipairs({ "GetCheckedTexture", "GetDisabledCheckedTexture" }) do
        if cb[g] then hide(cb[g](cb)) end
    end
    local draw, tick
    if cb.waiStyle == "toggle" then
        local track = CreateFrame("Frame", nil, cb)
        track.waiSkip = true
        track:SetSize(36, 20)
        track:SetPoint("CENTER")
        local box = T.box(track, 10, C.inset, C.line)
        local knob = T.dot(track, 14, C.muted, "OVERLAY")
        knob:SetPoint("LEFT", 3, 0)
        local pos, target = 0, 0
        cb.waiTrack, cb.waiKnob = track, knob
        draw = function()
            local on, live = checked(cb), enabled(cb)
            target = on and 1 or 0
            box:SetFill(on and (live and C.goldSoft or C.goldDim) or C.inset)
            box:SetBorder(on and (live and C.goldSoft or C.goldDim) or (live and cb.waiHover and C.goldDim or C.line))
            E.paint(knob, on and C.ink or live and C.muted or C.subtle)
        end
        tick = function()
            if pos == target then return end
            pos = pos + (target - pos) * 0.35
            if math.abs(target - pos) < 0.02 then pos = target end
            knob:SetPoint("LEFT", 3 + pos * 16, 0)
        end
    else
        local box = cb:CreateTexture(nil, "BACKGROUND")
        box:SetSize(14, 14)
        box:SetPoint("CENTER")
        cb.waiBorder = K.border(cb, box, C.line, C.inset)
        local mark = T.solid(cb, "ARTWORK", C.goldSoft)
        mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
        cb.waiMark = mark
        draw = function()
            local on, live = checked(cb), enabled(cb)
            mark:SetShown(on)
            E.paint(mark, live and C.goldSoft or C.subtle)
            cb.waiBorder:SetBorder(live and (cb.waiHover and C.goldDim or on and C.goldSoft) or C.line)
        end
    end
    cb.waiPaint = draw
    hover(cb, function() cb.waiHover = true draw() end, function() cb.waiHover = false draw() end)
    K.watch(cb, function() return (checked(cb) and 1 or 0) + (enabled(cb) and 2 or 0) end, draw, tick)
    return cb
end

-- An icon that toggles (the clock's stopwatch button): the icon cropped in a hairline that turns
-- goldSoft while checked.
function K.iconCheck(cb)
    if not cb or cb.waiSkin or secure(cb) then return cb end
    cb.waiSkin = "iconCheck"
    local icon = cb.GetNormalTexture and cb:GetNormalTexture()
    if icon and icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", T.px(), -T.px())
        icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    end
    hide(cb.GetPushedTexture and cb:GetPushedTexture())
    hide(cb.GetCheckedTexture and cb:GetCheckedTexture())
    K.wash(cb, 0.14)
    cb.waiBorder = K.border(cb, nil, C.line, C.inset)
    K.watch(cb, function() return checked(cb) end, function(on) cb.waiBorder:SetBorder(on and C.goldSoft or C.line) end)
    return cb
end

-- WowStyle1DropdownTemplate (a DropdownButton) or the legacy UIDropDownMenuTemplate, as T.dropdown:
-- a slate box with a hairline, Geist text and a chevron, hairline and text gold on hover.
function K.dropdown(dd)
    if not dd or dd.waiSkin or secure(dd) then return dd end
    dd.waiSkin = "dropdown"
    local legacy = part(dd, "Left") and part(dd, "Button")
    local rect, button
    if legacy then
        parts(dd, { "Left", "Middle", "Right" })
        button = part(dd, "Button")
        states(button)
        rect = K.rect(dd, nil, 18, -2, -16, 6)
    else
        hide(key(dd, "Background"))
        hide(key(dd, "Arrow"))
        states(dd)
    end
    dd.waiBorder = K.border(dd, rect, C.line, C.panel)
    local chevron = dd:CreateTexture(nil, "OVERLAY")
    chevron:SetTexture(T.ARROW)
    chevron:SetSize(9, 9)
    chevron:SetPoint("RIGHT", rect or dd, "RIGHT", -8, 0)
    if chevron.SetRotation then chevron:SetRotation(math.pi) end
    dd.waiArrow = chevron
    local fs = part(dd, "Text")
    if fs then K.text(fs, "regular", 12, C.text) end
    local function draw()
        local on = enabled(dd)
        dd.waiBorder:SetBorder(on and dd.waiHover and C.goldDim or C.line)
        dd.waiBorder:SetFill(on and dd.waiHover and C.panelHover or C.panel)
        paint(fs, not on and C.subtle or dd.waiHover and C.gold or C.text)
        E.paint(chevron, not on and C.subtle or dd.waiHover and C.gold or C.goldSoft)
    end
    dd.waiPaint = draw
    for _, w in ipairs({ dd, button }) do
        hover(w, function() dd.waiHover = true draw() end, function() dd.waiHover = false draw() end)
    end
    if not legacy then
        dd:HookScript("OnEnable", guard(draw))
        dd:HookScript("OnDisable", guard(draw))
    end
    draw()
    return dd
end

-- Scroll bars ----------------------------------------------------------------------------------------
-- Retail MinimalScrollBar / WowTrimScrollBar (Track, Thumb, Back, Forward) and the legacy
-- UIPanelScrollFrameTemplate slider: a 2px track line and a 4px goldDim thumb, no arrows.

local function line(owner, anchor, horizontal, c, layer, size)
    local t = T.solid(owner, layer or "BACKGROUND", c)
    if horizontal then
        t:SetHeight(size)
        t:SetPoint("LEFT", anchor, "LEFT")
        t:SetPoint("RIGHT", anchor, "RIGHT")
    else
        t:SetWidth(size)
        t:SetPoint("TOP", anchor, "TOP")
        t:SetPoint("BOTTOM", anchor, "BOTTOM")
    end
    return t
end

local function stripDeep(f)
    if not f then return end
    K.strip(f)
    for _, k in ipairs({ "Begin", "Middle", "End", "Background", "Top", "Bottom", "Main" }) do
        local r = rawget(f, k)
        if r and r.GetObjectType and r:GetObjectType() ~= "Texture" then K.strip(r) end
    end
end

function K.scroll(sb)
    if not sb or sb.waiSkin then return sb end
    sb.waiSkin = "scroll"
    local horizontal = sb.isHorizontal and true or false
    if key(sb, "Track") then
        stripDeep(sb)
        stripDeep(key(sb, "Track"))
        for _, k in ipairs({ "Back", "Forward" }) do
            local arrow = key(sb, k)
            if arrow then
                states(arrow)
                K.strip(arrow)
            end
        end
        sb.waiTrack = line(key(sb, "Track"), key(sb, "Track"), horizontal, C.line, "BACKGROUND", 2)
        local thumb = key(key(sb, "Track"), "Thumb")
        if thumb then
            stripDeep(thumb)
            local bar = line(thumb, thumb, horizontal, C.goldDim, "ARTWORK", 4)
            sb.waiThumb = bar
            hover(thumb, function() E.paint(bar, C.goldSoft) end, function() E.paint(bar, C.goldDim) end)
        end
        return sb
    end
    -- Legacy: a Slider with arrow buttons and a thumb texture.
    local thumb = sb.GetThumbTexture and sb:GetThumbTexture()
    K.strip(sb, thumb and { [thumb] = true })
    parts(sb, { "Top", "Bottom", "Middle", "Track", "BG", "Background" })
    for _, k in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
        local arrow = part(sb, k)
        if arrow then states(arrow) end
    end
    sb.waiTrack = line(sb, sb, horizontal, C.line, "BACKGROUND", 2)
    if thumb then
        thumb:SetTexture(T.SOLID)
        E.paint(thumb, C.goldDim)
        if horizontal then thumb:SetHeight(4) else thumb:SetWidth(4) end
        sb.waiThumb = thumb
    end
    return sb
end

-- A slider (options, volume), as T.slider: a 2px lineStrong track, a goldSoft fill up to a round
-- goldSoft thumb. MinimalSliderWithSteppersTemplate (Settings) wraps one with chevron steppers and
-- labels; its value label (RightText) is gold Friz like T.slider's.
function K.slider(s)
    if not s or s.waiSkin then return s end
    local inner = key(s, "Slider")
    if inner then
        s.waiSkin = "slider"
        K.stepper(key(s, "Back"), "left")
        K.stepper(key(s, "Forward"), "right")
        for _, k in ipairs({ "LeftText", "TopText", "MinText", "MaxText" }) do
            local fs = key(s, k)
            if fs then K.text(fs, "regular", 11, C.muted) end
        end
        local value = key(s, "RightText")
        if value then K.text(value, "display", 12, C.gold) end
        return K.slider(inner)
    end
    s.waiSkin = "slider"
    local thumb = s.GetThumbTexture and s:GetThumbTexture()
    K.strip(s, thumb and { [thumb] = true })
    parts(s, { "Left", "Middle", "Right" })
    local horizontal = not (s.GetOrientation and s:GetOrientation() == "VERTICAL")
    s.waiTrack = line(s, s, horizontal, C.lineStrong, "BACKGROUND", 2)
    if thumb then
        thumb:SetTexture(T.CIRCLE)
        thumb:SetSize(12, 12)
        E.paint(thumb, C.goldSoft)
        if horizontal then
            -- Anchored to the thumb, so it follows every value without a hook.
            local fill = T.solid(s, "BORDER", C.goldSoft)
            fill:SetHeight(2)
            fill:SetPoint("LEFT", s, "LEFT")
            fill:SetPoint("RIGHT", thumb, "CENTER")
            s.waiFill = fill
        end
    end
    return s
end

-- A status bar: flat fill, inset track, hairline.
function K.bar(sb)
    if not sb or sb.waiSkin then return sb end
    sb.waiSkin = "bar"
    local fill = sb.GetStatusBarTexture and sb:GetStatusBarTexture()
    K.strip(sb, fill and { [fill] = true })
    parts(sb, { "Border", "BorderLeft", "BorderRight", "BorderMid", "LeftDivider", "RightDivider" })
    if sb.SetStatusBarTexture then sb:SetStatusBarTexture(E.media.bar) end
    sb.waiBorder = K.border(sb, nil, C.line, C.inset)
    return sb
end

-- Item buttons ---------------------------------------------------------------------------------------
-- Square cropped icon in a 1px border that takes the item's quality colour. Blizzard colours its
-- IconBorder through SetItemButtonQuality; we hide it and mirror its colour onto ours.

local function quality(b, r, g, bl)
    if not b.waiBorder then return end
    if type(r) ~= "number" then return b.waiBorder:SetBorder(C.line) end
    -- Common (white) reads as noise on slate: a stronger hairline instead.
    if r > 0.95 and g > 0.95 and bl > 0.95 then return b.waiBorder:SetBorder(C.lineStrong) end
    b.waiBorder:SetBorder({ r, g, bl, 1 })
end
K.quality = quality

function K.icon(b)
    return part(b, "icon") or part(b, "Icon") or part(b, "IconTexture")
end

-- opts.wide: the button is a row (quest rewards, merchant items); border the icon only.
-- A selector's SelectedTexture (macro and icon pickers) turns into a goldSoft frame.
function K.item(b, opts)
    if not b or b.waiSkin or secure(b) then return b end
    b.waiSkin = "item"
    opts = opts or {}
    local icon = K.icon(b)
    hide(b.GetNormalTexture and b:GetNormalTexture())
    for _, k in ipairs({ "NormalTexture", "NameFrame", "SlotTexture", "SlotBackground", "Frame" }) do hide(part(b, k)) end
    local p = T.px()
    if icon and icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    if opts.wide and icon then
        b.waiBorder = K.border(b, K.rect(b, icon, -p, p, p, -p), C.line, C.inset)
    else
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", b, "TOPLEFT", p, -p)
            icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -p, p)
        end
        b.waiBorder = K.border(b, nil, C.line, C.inset)
    end
    local ib = key(b, "IconBorder")
    if ib then
        hide(ib)
        if ib.IsShown and ib:IsShown() and ib.GetVertexColor then quality(b, ib:GetVertexColor()) end
        hooksecurefunc(ib, "SetVertexColor", guard(function(_, r, g, bl) quality(b, r, g, bl) end))
        hooksecurefunc(ib, "Hide", guard(function() quality(b) end))
    end
    local picked = key(b, "SelectedTexture")
    if picked then
        hide(picked)
        K.watch(b, function() return picked:IsShown() and true or false end,
            function(on) b.waiBorder:SetBorder(on and C.goldSoft or C.line) end)
    end
    if not opts.wide then E.buttonStates(b) end
    return b
end

-- Panels -------------------------------------------------------------------------------------------

-- InsetFrameTemplate: recessed slate with a hairline.
function K.inset(f)
    if not f or f.waiSkin then return f end
    f.waiSkin = "inset"
    K.strip(f)
    hide(key(f, "Bg"))
    E.panel(f, "inset")
    return f
end

function K.titleText(f)
    local c = key(f, "TitleContainer")
    return (c and key(c, "TitleText")) or key(f, "TitleText") or (key(f, "Header") and key(key(f, "Header"), "Text"))
        or part(f, "TitleText") or key(f, "title") or (key(f, "NineSlice") and key(key(f, "NineSlice"), "Text"))
end

-- The title in gold Friz; a DialogHeader's art goes.
function K.title(f)
    if key(f, "Header") and key(f, "Header").GetRegions then K.strip(key(f, "Header")) end
    if key(f, "TitleContainer") then K.strip(key(f, "TitleContainer")) end
    K.text(K.titleText(f), "display", 13, C.gold)
end

function K.portraitTexture(f)
    local c = key(f, "PortraitContainer")
    return (c and (key(c, "portrait") or key(c, "Portrait"))) or key(f, "portrait") or part(f, "Portrait")
end

-- The portrait as a small gold ring tucked into the top-left corner, or hidden (option).
function K.portrait(f, mode)
    local art = K.portraitTexture(f)
    if not art or f.waiRing then return end
    mode = mode or K.portraitMode
    if mode == "hide" then
        hide(art)
        hide(key(f, "PortraitContainer"))
        return
    end
    local size = 28
    art:ClearAllPoints()
    art:SetSize(size - 4, size - 4)
    art:SetPoint("TOPLEFT", f, "TOPLEFT", -4, 6)
    local ring = CreateFrame("Frame", nil, f)
    ring.waiSkip = true
    ring:SetSize(size, size)
    ring:SetPoint("CENTER", art, "CENTER")
    ring:SetFrameLevel((f.GetFrameLevel and f:GetFrameLevel() or 1) + 8)
    local back = T.dot(f, size, C.inset, "BACKGROUND")
    back:SetPoint("CENTER", art, "CENTER")
    ring.tex = ring:CreateTexture(nil, "OVERLAY")
    ring.tex:SetTexture(T.RING)
    ring.tex:SetAllPoints()
    E.paint(ring.tex, C.goldSoft)
    f.waiRing = ring
end

-- A window: art gone, wai panel (slate, goldDim hairline, shadow, a gold sheen under the title), gold
-- Friz title, ghost ×, the portrait ringed. opts: { keep = { regions }, strip = false (only the
-- named chrome goes: map windows, whose own regions are content), fill = false (border only) }.
function K.frame(f, opts)
    if not f or f.waiSkin then return f end
    f.waiSkin = "frame"
    opts = opts or {}
    local keep = {}
    for _, r in ipairs(opts.keep or {}) do keep[r] = true end
    local portrait = K.portraitTexture(f)
    if portrait then keep[portrait] = true end
    if opts.strip == false then
        -- Bg stays: on a map it may be all that's behind the canvas's edges.
        parts(f, { "TitleBg", "TopTileStreaks" })
        hide(key(f, "NineSlice"))
    else
        K.strip(f, keep)
    end
    -- DialogBorderTemplate (popups, the game menu) is a child frame of pure art.
    local border = rawget(f, "Border")
    if border and border.GetObjectType and border:GetObjectType() == "Frame" then hide(border) end
    if opts.fill == false then
        f.waiPanel = K.border(f, nil, alpha(C.goldDim, 0.85), nil, "OVERLAY")
        if key(f, "TitleContainer") then
            local strip = T.solid(f, "BACKGROUND", C.bg, -8)
            strip:SetPoint("TOPLEFT")
            strip:SetPoint("TOPRIGHT")
            strip:SetHeight(22)
        end
    else
        f.waiPanel = E.panel(f, "panel", alpha(C.goldDim, 0.85))
        local sheen = T.solid(f, "BACKGROUND", C.clear, -5)
        sheen:SetPoint("TOPLEFT", T.px(), -T.px())
        sheen:SetPoint("TOPRIGHT", -T.px(), -T.px())
        sheen:SetHeight(24)
        T.gradient(sheen, "VERTICAL", alpha(C.gold, 0), alpha(C.gold, 0.07))
    end
    K.title(f)
    K.close(key(f, "CloseButton") or part(f, "CloseButton"))
    K.inset(key(f, "Inset") or part(f, "Inset"))
    if portrait then K.portrait(f, opts.portrait) end
    return f
end

-- Menus ---------------------------------------------------------------------------------------------
-- The retail Menu system draws every popup: dropdown lists, right-click unit menus, context menus.
-- Each menu frame is pooled and re-styled by Blizzard on acquire, so every open re-strips it. Menu
-- frames and descriptions are kept in weak tables, never flagged with fields: unit menus run
-- protected actions (focus, raid marks) and nothing secure code reads may change.

local menus = setmetatable({}, { __mode = "k" })

local function atlasOf(r)
    if not r.GetAtlas then return nil end
    local ok, a = pcall(r.GetAtlas, r)
    return ok and type(a) == "string" and a:lower() or nil
end

-- A menu entry's art: the hover bar a gold wash, check and radio marks goldSoft, empty boxes a
-- quiet hairline grey, dividers a goldDim hairline.
local function entry(e, depth)
    if not e.GetRegions then return end
    for _, r in ipairs({ e:GetRegions() }) do
        if isTexture(r) then
            local a = atlasOf(r) or ""
            local layer = r.GetDrawLayer and r:GetDrawLayer()
            if layer == "HIGHLIGHT" or a:find("hover") then
                r:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.1)
            elseif a:find("checkmark") or a:find("radialtick") then
                if r.SetDesaturated then r:SetDesaturated(true) end
                E.paint(r, C.goldSoft)
            elseif a:find("ticksquare") or a:find("tickradial") then
                if r.SetDesaturated then r:SetDesaturated(true) end
                E.paint(r, C.muted)
            elseif a:find("divider") then
                r:SetColorTexture(C.goldDim[1], C.goldDim[2], C.goldDim[3], 0.6)
            end
        end
    end
    if depth < 2 and e.GetChildren then
        for _, c in ipairs({ e:GetChildren() }) do entry(c, depth + 1) end
    end
end

-- Every Blizzard_Menu frame is compositor-locked while open (E.locked): our shadow and border land
-- on E.canvas, a child beneath it, so `own` only holds regions on a menu whose compositor is off.
function K.menu(m)
    if type(m) ~= "table" or not m.GetRegions or (m.IsForbidden and m:IsForbidden()) then return end
    local own = menus[m]
    if not own then
        own = {}
        local before = {}
        for _, r in ipairs({ m:GetRegions() }) do before[r] = true end
        E.shadow(m)
        K.border(m, nil, C.lineStrong, C.bg)
        for _, r in ipairs({ m:GetRegions() }) do
            if not before[r] then own[r] = true end
        end
        menus[m] = own
    end
    E.canvas(m) -- the menu's level changes between opens
    K.strip(m, own)
    local box = key(m, "ScrollBox")
    local target = box and key(box, "ScrollTarget")
    for _, c in ipairs({ m:GetChildren() }) do entry(c, 0) end
    if target then for _, c in ipairs({ target:GetChildren() }) do entry(c, 0) end end
    local bar = key(m, "ScrollBar")
    if bar then K.scroll(bar) end
end

-- The gamepad interface's target menu breaks if an addon touches menus (FOREVER-API.md).
local function gamepad()
    local ok, on = pcall(function() return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() end)
    return ok and on == true
end

local described = setmetatable({}, { __mode = "k" })

-- Hooks the Menu manager once: the root menu on every open, its submenus as they're acquired.
function K.menus()
    if not (Menu and Menu.GetManager) then return end
    K.once("menus", function()
        local manager = Menu.GetManager()
        if not manager then return end
        local function opened(mgr, _, description)
            if gamepad() then return end
            K.menu(mgr.GetOpenMenu and mgr:GetOpenMenu())
            if type(description) == "table" and description.AddMenuAcquiredCallback and not described[description] then
                described[description] = true
                description:AddMenuAcquiredCallback(guard(K.menu))
            end
        end
        for _, fn in ipairs({ "OpenMenu", "OpenContextMenu" }) do
            if manager[fn] then hooksecurefunc(manager, fn, guard(opened)) end
        end
    end)
end

-- The legacy UIDropDownMenu lists (DropDownList1..n), still behind some Blizzard dropdowns: the
-- backdrops gone, a slate panel, a gold wash on hover, goldSoft checks.
function K.dropdownList(list)
    if type(list) ~= "table" or list.waiSkin then return end
    list.waiSkin = "menu"
    local n = name(list)
    hide(part(list, "Backdrop"))
    hide(part(list, "MenuBackdrop"))
    hide(key(list, "NineSlice"))
    E.shadow(list)
    K.border(list, nil, C.lineStrong, C.bg)
    for i = 1, (UIDROPDOWNMENU_MAXBUTTONS or 8) do
        local b = n and _G[n .. "Button" .. i]
        if not b then break end
        local hl = part(b, "Highlight")
        if hl and hl.SetColorTexture then hl:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.1) end
        local mark = part(b, "Check")
        if mark then E.paint(mark, C.goldSoft) end
        local box = part(b, "UnCheck")
        if box then E.paint(box, C.muted) end
    end
end

function K.dropdownLists()
    local function all()
        for i = 1, (UIDROPDOWNMENU_MAXLEVELS or 3) do K.dropdownList(_G["DropDownList" .. i]) end
    end
    all()
    -- Lists and their buttons are made as menus grow.
    K.hook("ToggleDropDownMenu", all)
    K.hook("UIDropDownMenu_CreateFrames", all)
end

-- Walking a frame ------------------------------------------------------------------------------------
-- Finds the standard widgets under a frame by their template's shape and skins each. Protected and
-- forbidden frames are left alone, and so are frames a skin marked `waiSkip`.

local function str(v) return type(v) == "string" and v or "" end

function K.kind(c, parent)
    local t = c.GetObjectType and c:GetObjectType()
    local n = str(name(c))
    local hasArt = part(c, "Left") and part(c, "Right") and (part(c, "Middle") or part(c, "Mid") or part(c, "Center"))
    local stretch = part(c, "TopLeft") and part(c, "BottomRight") and part(c, "MiddleMiddle")
    if t == "EditBox" then
        if hasArt or key(c, "Background") or key(c, "NineSlice") then return "edit" end
        return nil
    end
    if t == "Slider" then
        if part(c, "ScrollUpButton") or part(c, "ScrollDownButton") or n:find("ScrollBar$") then return "scroll" end
        return "slider"
    end
    if t == "DropdownButton" then return "dropdown" end
    if t == "StatusBar" then return nil end
    if key(c, "LeftActive") or key(c, "MiddleActive") or (n:find("Tab%d+$") and part(c, "Left")) then return "tab" end
    if t == "CheckButton" then
        if key(c, "Icon") or c.icon or n:find("Tab") then return nil end
        if c.GetCheckedTexture and c:GetCheckedTexture() then return "check" end
        return nil
    end
    if t == "Button" then
        if n:find("CloseButton$") or (parent and key(parent, "CloseButton") == c) then return "close" end
        if key(c, "Arrow") and key(c, "Background") and key(c, "Text") then return "dropdown" end
        if hasArt or stretch then
            if n:find("ColumnHeader") or key(c, "Arrow") then return "header" end
            return "button"
        end
        return nil
    end
    if key(c, "Slider") and (key(c, "Back") or key(c, "Forward")) then return "slider" end
    if key(c, "Track") and (key(c, "Back") or key(c, "Forward")) then return "scroll" end
    if part(c, "Left") and part(c, "Middle") and part(c, "Button") and part(c, "Text") then return "dropdown" end
    if key(c, "NineSlice") and key(c, "Bg") and (parent and key(parent, "Inset") == c or n:find("Inset")) then return "inset" end
    return nil
end

local SKIN = { edit = "edit", scroll = "scroll", slider = "slider", dropdown = "dropdown", tab = "tab",
    check = "check", close = "close", header = "header", button = "button", inset = "inset" }

-- Skinned boxes that hold widgets: the walk goes on inside them.
local CONTAINER = { inset = true, frame = true }

-- opts (optional): per-kind options for the skins it calls, e.g. { check = { style = "toggle" } }.
function K.walk(f, opts, depth)
    if type(opts) == "number" then opts, depth = nil, opts end
    depth = depth or 0
    if not f or not f.GetChildren or depth > 8 then return end
    for _, c in ipairs({ f:GetChildren() }) do
        local skip = c.waiSkip or (c.IsForbidden and c:IsForbidden()) or secure(c)
        if not skip then
            if not c.waiSkin then
                local kind = K.kind(c, f)
                if kind then K[SKIN[kind]](c, opts and opts[kind]) end
            end
            if not c.waiSkin or CONTAINER[c.waiSkin] then K.walk(c, opts, depth + 1) end
        end
    end
end

-- Walks a ScrollBox's rows. A box Blizzard hasn't given a view yet (some get one on first open)
-- throws inside ScrollBox.lua: that's skipped quietly, while `fn`'s own errors are still reported.
function K.rows(box, fn)
    if type(box) ~= "table" or not box.ForEachFrame then return end
    pcall(box.ForEachFrame, box, guard(fn))
end

-- Post-hooks a ScrollBox so every row it shows gets `fn` once (rows are pooled and made lazily).
function K.list(box, fn)
    if not box or box.waiList or not box.ForEachFrame then return end
    box.waiList = true
    local function each()
        K.rows(box, function(row)
            if row.waiRow then return end
            row.waiRow = true
            fn(row)
        end)
    end
    if box.Update then hooksecurefunc(box, "Update", guard(each)) end
    guard(each)()
end

-- One-time setup (global hooks) keyed by name.
local done = {}
function K.once(id, fn)
    if done[id] then return end
    done[id] = true
    guard(fn)()
end

-- Hooks a global Blizzard function if this client has it.
function K.hook(fname, fn)
    if type(_G[fname]) ~= "function" then return end
    K.once("hook:" .. fname, function() hooksecurefunc(fname, guard(fn)) end)
end

-- Recolours Blizzard text meant for parchment: titles gold, body warm off-white.
function K.ink(list, c)
    for _, v in ipairs(list) do
        local fs = type(v) == "string" and K.get(v) or v
        if type(fs) == "table" and fs.SetTextColor then paint(fs, c) end
    end
end

-- Dev: frame trees ----------------------------------------------------------------------------------
-- With dev mode on, the first time each listed window shows, its structure (keys, types, global names,
-- layers, atlases, sizes, alphas; never any text) goes to WaiDB.devFrames[path], saved on the next
-- reload, so a skin can be checked against Forever's real layout. Off, nothing is hooked.

local function dev()
    return ns.settings and ns.settings.get and ns.settings.get("dev") == true
end

local function describe(f, path, out, depth)
    if #out > 2500 or depth > 7 then return end
    local keyed = {}
    for k, v in pairs(f) do
        if type(k) == "string" and type(v) == "table" then keyed[v] = k end
    end
    local function line(o, p)
        local t = o.GetObjectType and o:GetObjectType() or "?"
        local s = p .. " " .. t
        local n = o.GetName and o:GetName()
        if type(n) == "string" then s = s .. " name=" .. n end
        local ok, w, h = pcall(function() return o:GetWidth(), o:GetHeight() end)
        if ok and type(w) == "number" and type(h) == "number" then s = s .. (" %dx%d"):format(w, h) end
        if o.IsShown and not o:IsShown() then s = s .. " hidden" end
        if t == "Texture" then
            local atlas = o.GetAtlas and o:GetAtlas()
            local file = o.GetTexture and o:GetTexture()
            s = s .. " " .. tostring(o.GetDrawLayer and o:GetDrawLayer())
            if atlas then s = s .. " atlas=" .. tostring(atlas) elseif file then s = s .. " tex=" .. tostring(file) end
        elseif t ~= "FontString" and o.IsProtected and o:IsProtected() then
            s = s .. " protected"
        end
        local a = o.GetAlpha and o:GetAlpha()
        if type(a) == "number" and a == 0 then s = s .. " a0" end
        if o.waiSkin then s = s .. " wai=" .. tostring(o.waiSkin) end
        out[#out + 1] = s
    end
    for _, r in ipairs({ f:GetRegions() }) do line(r, path .. "." .. (keyed[r] or "?")) end
    for _, c in ipairs({ f:GetChildren() }) do
        if not (c.IsForbidden and c:IsForbidden()) and not c.waiSkip then
            local p = path .. "." .. (keyed[c] or "?")
            line(c, p)
            describe(c, p, out, depth + 1)
        end
    end
end

function K.dump(path)
    if not dev() or not WaiDB then return end
    local f = K.get(path)
    if not (f and f.GetChildren) then return end
    local out = {}
    local ok, err = pcall(describe, f, path, out, 0)
    if not ok then out[#out + 1] = "error " .. tostring(err) end
    WaiDB.devFrames = WaiDB.devFrames or {}
    WaiDB.devFrames[path] = out
end

-- Dumps each of `paths` as it first shows (load-on-demand windows as their addon loads).
local dumped = {}
function K.devDump(paths)
    local function watch()
        if not dev() then return end
        for _, path in ipairs(paths) do
            local f = K.get(path)
            if f and f.HookScript and not dumped[path] then
                dumped[path] = true
                f:HookScript("OnShow", guard(function() K.dump(path) end))
                if f:IsShown() then K.dump(path) end
            end
        end
    end
    E.on("ADDON_LOADED", watch)
    E.on("PLAYER_ENTERING_WORLD", watch)
end
