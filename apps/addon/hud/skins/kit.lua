-- The skin kit: turns Blizzard's retail-style widgets (Forever's frames are Mainline ones: NineSlice,
-- ButtonFrameTemplate, mixins) into wai's look in place. Everything here changes textures, fonts and
-- colours only: no secure attributes, no replaced Blizzard functions (hooksecurefunc / HookScript
-- only), no protected calls, no reparenting. Art is hidden with alpha so Blizzard's own SetAtlas /
-- Show calls can't bring it back. Each widget is skinned once (its `waiSkin` flag).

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

-- Hides a frame's own textures (not its children's), except those in `keep`.
function K.strip(f, keep)
    if not f or not f.GetRegions then return end
    for _, r in ipairs({ f:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and not (keep and keep[r]) then hide(r) end
    end
    hide(key(f, "NineSlice"))
end

-- Hides a button's state textures (normal, pushed, highlight, disabled).
local function states(b)
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if b[g] then hide(b[g](b)) end
    end
end

local function parts(f, keys)
    for _, k in ipairs(keys) do hide(part(f, k)) end
end
-- UIPanelButtonTemplate's slices are Left/Middle/Right; ThreeSliceButtonTemplate's (the game menu's
-- BigRedThreeSlice) middle is Center, re-atlased on every press and enable.
local PANEL_ART = { "Left", "Middle", "Right", "Center", "LeftSeparator", "RightSeparator", "Mid" }

-- Font objects: Blizzard buttons swap font objects on hover and disable, so ours carry the colour.
local fonts = {}
local FACES = { display = E.media.font, regular = T.MEDIA .. "Geist-Regular.ttf", medium = T.MEDIA .. "Geist-Medium.ttf" }
function K.font(face, size, c)
    local f255 = function(v) return math.floor(v * 255 + 0.5) end
    local key = ("WaiSkin_%s%d_%02x%02x%02x"):format(face, size, f255(c[1]), f255(c[2]), f255(c[3]))
    if fonts[key] then return fonts[key] end
    local f = CreateFont(key)
    if not f:SetFont(FACES[face], size, "") then f:SetFont(STANDARD_TEXT_FONT, size, "") end
    f:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    if face == "display" then
        f:SetShadowOffset(1, -1)
        f:SetShadowColor(0, 0, 0, 0.9)
    end
    fonts[key] = f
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
        elseif r.GetObjectType and r:GetObjectType() == "Texture" then
            local layer = r.GetDrawLayer and r:GetDrawLayer()
            if b.waiBare or PLATE[layer] then hide(r) end
        end
    end
    if not b.waiBare or not b.GetChildren then return end
    for _, c in ipairs({ b:GetChildren() }) do
        if not c.waiSkip and not name(c) and c.GetRegions then
            local art = true
            for _, r in ipairs({ c:GetRegions() }) do
                if not (r.GetObjectType and r:GetObjectType() == "Texture") then art = false end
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

-- UIPanelButtonTemplate, ThreeSliceButtonTemplate and kin: a wai outline button (slate, hairline,
-- gold text on hover). opts: { face = "display" (Friz; default Geist like T.button's outline),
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
    local face = opts.face or "regular"
    if b.SetNormalFontObject then
        b:SetNormalFontObject(K.font(face, 12, C.text))
        b:SetHighlightFontObject(K.font(face, 12, C.gold))
        b:SetDisabledFontObject(K.font(face, 12, C.subtle))
    end
    local function draw()
        local on = enabled(b)
        local lit = on and b.waiHover
        b.waiBorder:SetBorder(lit and C.goldDim or C.line)
        b.waiBorder:SetFill(lit and C.panelHover or C.panel)
        paint(fs, not on and C.subtle or lit and C.gold or C.text)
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
-- PanelTabButtonTemplate (PanelTemplates_SelectTab/DeselectTab) and TabSystem tabs (SetTabSelected).
-- Active: gold Friz, a 7% gold wash, a 2px goldSoft underline. Inactive: muted, gold on hover.

local TAB_ART = {
    "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight",
    "RightHighlight", "LeftDisabled", "MiddleDisabled", "RightDisabled", "HighlightTexture",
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

function K.tab(tab)
    if not tab or tab.waiSkin or secure(tab) then return tab end
    tab.waiSkin = "tab"
    hookTabs()
    parts(tab, TAB_ART)
    hide(tab.GetHighlightTexture and tab:GetHighlightTexture())
    local box = K.rect(tab, nil, 3, -3, -3, 3)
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
    if tab.SetTabSelected then
        hooksecurefunc(tab, "SetTabSelected", guard(function(self, on) K.tabState(self, on and true or false) end))
    end
    hover(tab, function() tab.waiHover = true K.tabState(tab) end, function() tab.waiHover = false K.tabState(tab) end)
    K.tabState(tab, selectedNow(tab))
    return tab
end

-- Every tab of a frame: <name>Tab1..n, frame.Tabs, a TabSystem.
function K.tabs(f)
    if not f then return end
    local n = name(f)
    if n then
        for i = 1, 12 do K.tab(_G[n .. "Tab" .. i]) end
    end
    if type(key(f, "Tabs")) == "table" then for _, tab in ipairs(key(f, "Tabs")) do K.tab(tab) end end
    local system = key(f, "TabSystem")
    if system and type(system.tabs) == "table" then for _, tab in ipairs(system.tabs) do K.tab(tab) end end
end

-- Fields --------------------------------------------------------------------------------------------

-- InputBoxTemplate / SearchBoxTemplate: the recessed inset field, goldSoft border on focus.
function K.edit(e)
    if not e or e.waiSkin or secure(e) then return e end
    e.waiSkin = "edit"
    parts(e, { "Left", "Middle", "Right", "Mid" })
    hide(key(e, "Background"))
    hide(key(e, "NineSlice"))
    e.waiBorder = K.border(e, K.rect(e, nil, -5, 1, 0, -1), C.line, C.inset)
    e:HookScript("OnEditFocusGained", guard(function() e.waiBorder:SetBorder(C.goldSoft) end))
    e:HookScript("OnEditFocusLost", guard(function() e.waiBorder:SetBorder(C.line) end))
    return e
end

-- UICheckButtonTemplate: a 14px inset square, filled goldSoft when checked.
function K.check(cb)
    if not cb or cb.waiSkin or secure(cb) then return cb end
    cb.waiSkin = "check"
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if cb[g] then hide(cb[g](cb)) end
    end
    local box = cb:CreateTexture(nil, "BACKGROUND")
    box:SetSize(14, 14)
    box:SetPoint("CENTER")
    cb.waiBorder = K.border(cb, box, C.line, C.inset)
    for g, c in pairs({ GetCheckedTexture = C.goldSoft, GetDisabledCheckedTexture = C.subtle }) do
        local t = cb[g] and cb[g](cb)
        if t then
            t:SetTexture(T.SOLID)
            E.paint(t, c)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
            t:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
        end
    end
    hover(cb, function() cb.waiBorder:SetBorder(C.goldDim) end, function() cb.waiBorder:SetBorder(C.line) end)
    return cb
end

-- WowStyle1DropdownTemplate (a DropdownButton) or the legacy UIDropDownMenuTemplate.
function K.dropdown(dd)
    if not dd or dd.waiSkin or secure(dd) then return dd end
    dd.waiSkin = "dropdown"
    local legacy = part(dd, "Left") and part(dd, "Button")
    local rect
    if legacy then
        parts(dd, { "Left", "Middle", "Right" })
        local arrow = part(dd, "Button")
        rect = K.rect(dd, nil, 18, -2, -16, 6)
        if arrow then
            hide(arrow.GetHighlightTexture and arrow:GetHighlightTexture())
            for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
                local t = arrow[g] and arrow[g](arrow)
                if t then E.paint(t, C.goldSoft) end
            end
        end
    else
        hide(key(dd, "Background"))
        if key(dd, "Arrow") then E.paint(key(dd, "Arrow"), C.goldSoft) end
    end
    dd.waiBorder = K.border(dd, rect, C.line, C.inset)
    paint(part(dd, "Text"), C.text)
    hover(dd, function() dd.waiBorder:SetBorder(C.goldDim) end, function() dd.waiBorder:SetBorder(C.line) end)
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

-- A plain slider (options, volume): a 2px track and a round goldSoft thumb, like T.slider.
function K.slider(s)
    if not s or s.waiSkin then return s end
    if key(s, "Slider") then
        s.waiSkin = "slider"
        return K.slider(key(s, "Slider"))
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
function K.item(b, opts)
    if not b or b.waiSkin or secure(b) then return b end
    b.waiSkin = "item"
    opts = opts or {}
    local icon = K.icon(b)
    hide(b.GetNormalTexture and b:GetNormalTexture())
    hide(part(b, "NormalTexture"))
    hide(part(b, "NameFrame"))
    hide(part(b, "SlotTexture"))
    hide(part(b, "Frame"))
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
    return (c and key(c, "TitleText")) or key(f, "TitleText") or (key(f, "Header") and key(key(f, "Header"), "Text")) or part(f, "TitleText") or key(f, "title")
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

-- Walking a frame ------------------------------------------------------------------------------------
-- Finds the standard widgets under a frame by their template's shape and skins each. Protected and
-- forbidden frames are left alone, and so are frames a skin marked `waiSkip`.

local function str(v) return type(v) == "string" and v or "" end

function K.kind(c, parent)
    local t = c.GetObjectType and c:GetObjectType()
    local n = str(name(c))
    local hasArt = part(c, "Left") and part(c, "Right") and (part(c, "Middle") or part(c, "Mid") or part(c, "Center"))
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
        if hasArt then
            if n:find("ColumnHeader") or key(c, "Arrow") then return "header" end
            return "button"
        end
        return nil
    end
    if key(c, "Track") and (key(c, "Back") or key(c, "Forward")) then return "scroll" end
    if part(c, "Left") and part(c, "Middle") and part(c, "Button") and part(c, "Text") then return "dropdown" end
    if key(c, "NineSlice") and key(c, "Bg") and (parent and key(parent, "Inset") == c or n:find("Inset")) then return "inset" end
    return nil
end

local SKIN = { edit = "edit", scroll = "scroll", slider = "slider", dropdown = "dropdown", tab = "tab",
    check = "check", close = "close", header = "header", button = "button", inset = "inset" }

function K.walk(f, depth)
    depth = depth or 0
    if not f or not f.GetChildren or depth > 8 then return end
    for _, c in ipairs({ f:GetChildren() }) do
        local skip = c.waiSkin or c.waiSkip or (c.IsForbidden and c:IsForbidden()) or secure(c)
        if not skip then
            local kind = K.kind(c, f)
            if kind then K[SKIN[kind]](c) else K.walk(c, depth + 1) end
        end
    end
end

-- Post-hooks a ScrollBox so every row it shows gets `fn` once (rows are pooled and made lazily).
function K.list(box, fn)
    if not box or box.waiList or not box.ForEachFrame then return end
    box.waiList = true
    local function each()
        box:ForEachFrame(function(row)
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
function K.once(key, fn)
    if done[key] then return end
    done[key] = true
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
