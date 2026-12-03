-- Building blocks for every wai UI surface, on top of theme.lua. The chat window uses rounded,
-- soft panels; the HUD is denser, so most of it uses square 1px-bordered pieces drawn here. Modules
-- use these instead of drawing their own, so the whole screen reads as one system (DESIGN.md).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local px = T.px

E.media = {
    bar = T.SOLID,
    vital = T.MEDIA .. "vital.tga", -- tools/hud_art.lua: the health and power fill
    frame = T.MEDIA .. "frame.tga", -- tools/hud_art.lua: the bevelled round frame (the orb's)
    orb = T.MEDIA .. "orb.tga", -- tools/hud_art.lua: the health orb's liquid
    gloss = T.MEDIA .. "gloss.tga", -- tools/hud_art.lua: the orb's glass
    square = T.MEDIA .. "square.tga", -- tools/hud_art.lua: the animated portraits' frame
    wing = T.MEDIA .. "wing.tga", -- tools/hud_art.lua: the elite wing round a target's portrait
    font = "Fonts\\FRIZQT__.TTF",
}

local function paint(tex, c)
    tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
end
E.paint = paint

-- Blizzard's Menu compositor (Blizzard_Menu/Compositor.lua) swaps every open menu frame's metatable:
-- CreateTexture, CreateFontString, CreateLine, CreateMaskTexture and CreateAnimationGroup then report
-- "Use of function '...' is disallowed" straight to the error handler, already on lookup, so neither
-- a pcall nor `frame.CreateTexture` as a test is safe. The redirects it adds (AttachTexture...) are
-- the only tell we can index. FOREVER-API.md, "Menus".
local function locked(frame)
    return type(frame.AttachTexture) == "function"
end
E.locked = locked

-- Where to draw on `frame`: itself, or for a locked frame our own child just beneath it, made with
-- the global CreateFrame (the compositor only guards the frame's own methods, not its children) and
-- kept across opens (menu frames are pooled, never freed). Its level follows the frame on every call.
local canvases = setmetatable({}, { __mode = "k" })
function E.canvas(frame)
    if not locked(frame) then return frame end
    local c = canvases[frame]
    if not c then
        c = CreateFrame("Frame", nil, frame)
        c:SetAllPoints(frame)
        canvases[frame] = c
    end
    c:SetFrameLevel(math.max(0, frame:GetFrameLevel() - 1))
    return c
end

-- A square 1px border with an optional fill, drawn behind `frame`.
-- Returns { fill, SetBorder(c), SetFill(c) }.
function E.border(frame, border, fill, layer)
    layer = layer or "BACKGROUND"
    frame = E.canvas(frame)
    local b = { edges = {} }
    if fill then
        b.fill = T.solid(frame, layer, fill, -7)
        b.fill:SetAllPoints()
    end
    local p = px()
    local function edge(a1, a2, w, h)
        local t = T.solid(frame, layer, border or C.line, -6)
        t:SetPoint(a1)
        t:SetPoint(a2)
        if w then t:SetWidth(w) else t:SetHeight(h) end
        b.edges[#b.edges + 1] = t
    end
    edge("TOPLEFT", "TOPRIGHT", nil, p)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, p)
    edge("TOPLEFT", "BOTTOMLEFT", p)
    edge("TOPRIGHT", "BOTTOMRIGHT", p)
    function b:SetBorder(c) for _, t in ipairs(self.edges) do paint(t, c) end end
    function b:SetFill(c) if self.fill then paint(self.fill, c) end end
    function b:SetShown(on) for _, t in ipairs(self.edges) do t:SetShown(on) end if self.fill then self.fill:SetShown(on) end end
    return b
end

-- A soft drop shadow around a square frame (three stacked rounded rects, like T.panel's).
function E.shadow(frame, strength)
    strength = strength or 1
    frame = E.canvas(frame)
    for i, a in ipairs({ 0.30, 0.14, 0.06 }) do
        local spread = i * 3
        T.shape(frame, "BACKGROUND", -8 + i, -spread, 2 + spread):SetColor(T.alpha(C.shadow, a * strength))
    end
end

-- A flat panel: slate fill, hairline border, soft shadow. kind: "panel" | "transparent" | "inset".
local FILLS = { panel = C.bg, transparent = T.alpha(C.bg, 0.78), inset = C.inset }
function E.panel(frame, kind, border)
    if not kind or kind ~= "inset" then E.shadow(frame) end
    frame.border = E.border(frame, border or C.line, FILLS[kind or "panel"])
    return frame.border
end

-- A status bar with a slate track, a 1px border and a faint sheen across the top half.
-- opts: { color, vertical, reverse, sheen = false, border = false }
function E.bar(parent, opts)
    opts = opts or {}
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(E.media.bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    if opts.vertical then bar:SetOrientation("VERTICAL") end
    if opts.reverse and bar.SetReverseFill then bar:SetReverseFill(true) end
    bar.bg = T.solid(bar, "BACKGROUND", T.alpha(C.inset, 0.85), -8)
    bar.bg:SetAllPoints()
    if opts.sheen ~= false then
        local sheen = bar:CreateTexture(nil, "OVERLAY", nil, -1)
        sheen:SetTexture(T.SOLID)
        sheen:SetPoint("TOPLEFT")
        sheen:SetPoint("BOTTOMRIGHT", bar, "RIGHT")
        T.gradient(sheen, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.07 })
        bar.sheen = sheen
    end
    if opts.border ~= false then
        bar.border = E.border(bar, T.alpha(C.shadow, 0.9))
        for _, t in ipairs(bar.border.edges) do t:SetDrawLayer("OVERLAY", 2) end
    end
    function bar:SetColor(c, bgAlpha)
        self:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1)
        if bgAlpha then self.bg:SetVertexColor(c[1] * 0.18, c[2] * 0.18, c[3] * 0.18, bgAlpha) end
    end
    if opts.color then bar:SetColor(opts.color) end
    return bar
end

-- Text for the HUD: Friz for names and numbers (with the drop shadow), Geist for prose.
-- opts.outline adds a thin outline for text over busy backgrounds (nameplates, cooldowns).
local outlined = {}
function E.text(parent, face, size, color, opts)
    local fs = T.label(parent, face or "display", size or 12, color or C.text, opts and opts.layer)
    if opts and opts.outline then
        local key = (face or "display") .. size
        if not outlined[key] then
            local f = CreateFont("WaiOutline_" .. key)
            local path = face == "regular" and T.MEDIA .. "Geist-Regular.ttf" or face == "medium" and T.MEDIA .. "Geist-Medium.ttf" or E.media.font
            if not f:SetFont(path, size, "OUTLINE") then f:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") end
            outlined[key] = f
        end
        fs:SetFontObject(outlined[key])
        fs:SetShadowOffset(0, 0)
    end
    fs:SetWordWrap(false)
    return fs
end

-- An icon square (auras, items, spells): cropped art, a 1px border to recolour, a cooldown swirl,
-- a stack count bottom-right and a timer underneath.
function E.icon(parent, size, opts)
    opts = opts or {}
    local f = CreateFrame(opts.button and "Button" or "Frame", nil, parent)
    f:SetSize(size, size)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", px(), -px())
    f.icon:SetPoint("BOTTOMRIGHT", -px(), px())
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.border = E.border(f, C.line, C.inset)
    f.cooldown = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cooldown:SetAllPoints(f.icon)
    if f.cooldown.SetDrawEdge then f.cooldown:SetDrawEdge(false) end
    if f.cooldown.SetSwipeColor then f.cooldown:SetSwipeColor(0, 0, 0, 0.65) end
    E.cooldownText(f.cooldown, math.max(9, math.floor(size * 0.42)))
    f.count = E.text(f, "display", math.max(9, math.floor(size * 0.38)), C.text, { outline = true, layer = "OVERLAY" })
    f.count:SetPoint("BOTTOMRIGHT", 1, 1)
    f.count:SetJustifyH("RIGHT")
    f.timer = E.text(f, "regular", 10, C.muted)
    f.timer:SetPoint("TOP", f, "BOTTOM", 0, -2)
    f.timer:SetJustifyH("CENTER")
    function f:SetBorderColor(c) self.border:SetBorder(c) end
    return f
end

-- Duration text ------------------------------------------------------------------------------------

local tenths
local function tenthsFormatter()
    if tenths ~= nil then return tenths or nil end
    tenths = false
    if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter then
        local ok, f = pcall(function()
            local f = C_StringUtil.CreateNumericRuleFormatter()
            local round = Enum and Enum.NumericRuleFormatRounding and Enum.NumericRuleFormatRounding.Nearest or 0
            f:SetBreakpoints({ { threshold = 0, step = 0.1, rounding = round, format = "%.1f" } })
            return f
        end)
        if ok then tenths = f end
    end
    return tenths or nil
end

-- Drives a FontString from a duration object (secret-safe, no OnUpdate); `inTenths` shows "1.4".
-- False if the client can't. The binding lives on `owner`, so E.unbindTime(owner) stops it.
function E.bindTime(owner, fs, d, inTenths)
    if not (C_DurationUtil and C_DurationUtil.CreateDurationTextBinding) then return false end
    local formatter = inTenths and tenthsFormatter()
    return pcall(function()
        owner.binding = owner.binding or C_DurationUtil.CreateDurationTextBinding()
        local b = owner.binding
        b:SetFontString(fs)
        b:SetDuration(d)
        if b.SetUpdateInterval then b:SetUpdateInterval(0.1) end
        if formatter and b.SetFormatter then b:SetFormatter(formatter) end
        if b.SetZeroDurationText then b:SetZeroDurationText("") end
        b:SetEnabled(true)
    end)
end

function E.unbindTime(owner)
    if owner.binding then pcall(owner.binding.SetEnabled, owner.binding, false) end
end

-- Styles a cooldown swirl's built-in countdown numbers (they accept secret durations, ours can't).
function E.cooldownText(cd, size)
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(false) end
    if cd.SetCountdownFont then
        local key = "WaiCooldown" .. size
        if not _G[key] then
            local f = CreateFont(key)
            if not f:SetFont(E.media.font, size, "OUTLINE") then f:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE") end
            f:SetTextColor(C.text[1], C.text[2], C.text[3])
        end
        pcall(cd.SetCountdownFont, cd, key)
    end
end

-- Removes the art from a Blizzard frame so a wai panel can show through.
function E.strip(frame, keep)
    if not frame or not frame.GetRegions then return end
    for _, r in ipairs({ frame:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" and r ~= keep then
            r:SetTexture(nil)
            r:SetAlpha(0)
        end
    end
    if type(frame.NineSlice) == "table" then frame.NineSlice:SetAlpha(0) end
end

-- Gold hover / pressed / checked states for a Blizzard button, kept square and flat.
function E.buttonStates(b)
    local function state(setter, color)
        if not b[setter] then return end
        local t = b:CreateTexture()
        t:SetTexture(T.SOLID)
        t:SetVertexColor(color[1], color[2], color[3], color[4])
        t:SetPoint("TOPLEFT", px(), -px())
        t:SetPoint("BOTTOMRIGHT", -px(), px())
        b[setter](b, t)
    end
    state("SetHighlightTexture", T.alpha(C.gold, 0.14))
    state("SetPushedTexture", T.alpha(C.gold, 0.24))
    if b.SetCheckedTexture then state("SetCheckedTexture", T.alpha(C.goldSoft, 0.32)) end
end

-- A flat look for any Blizzard panel: art removed, wai slate behind it.
function E.skin(frame, kind)
    if not frame or frame.waiSkinned then return end
    frame.waiSkinned = true
    E.strip(frame)
    E.panel(frame, kind or "panel")
end

-- The inset input (ui.lua's composer, smaller): recessed field, gold border and glow on focus.
-- onChange gets the trimmed, lower-cased text; onEnter (optional) runs before Enter drops the focus.
-- It only takes the keyboard while focused: Escape clears it and gives the keys back.
function E.searchBox(parent, placeholder, onChange, onEnter)
    local box = CreateFrame("Frame", nil, parent)
    box:SetHeight(24)
    local halo = T.shape(box, "BACKGROUND", 0, -2, 8)
    halo:SetColor(C.clear)
    box.bg = T.box(box, 6, C.inset, C.line, "BORDER")
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 8, 0)
    edit:SetPoint("BOTTOMRIGHT", -8, 0)
    edit:SetFontObject(T.font("regular", 12))
    edit:SetTextColor(C.text[1], C.text[2], C.text[3])
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(60)
    local hint = T.label(edit, "regular", 12, C.subtle)
    hint:SetPoint("LEFT", 0, 0)
    hint:SetText(placeholder)
    edit:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", ns.core.guard(function(self)
        if onEnter then onEnter(strtrim(self:GetText() or ""):lower()) end
        self:ClearFocus()
    end))
    edit:SetScript("OnEditFocusGained", function()
        box.bg:SetBorder(C.goldSoft)
        halo:SetColor(T.alpha(C.goldSoft, 0.14))
    end)
    edit:SetScript("OnEditFocusLost", function()
        box.bg:SetBorder(C.line)
        halo:SetColor(C.clear)
    end)
    edit:SetScript("OnTextChanged", ns.core.guard(function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        onChange(strtrim(text):lower())
    end))
    box.edit = edit
    return box
end

-- Pixel offsets that land on whole physical pixels, so 1px lines never blur.
function E.snap(v)
    local p = px()
    return math.floor(v / p + 0.5) * p
end

-- The bottom-centre cluster's grid (HUD.md, "Design"), after Guild Wars 2: one compact cluster with
-- the health orb in the middle, two bar blocks either side of it (bars 1 over 3 left, 2 over 4
-- right), a mana bar across the top with buffs growing in from its left end and debuffs from its
-- right, your pet (portrait over its own bar) as the left wing and stances as the right. The
-- minimap lives in the bottom-right corner. Every default
-- position there derives from these numbers, so the parts line up and can't collide.
--
-- Short screens (768 UI units tall: 1366x768, or any screen at UI scale 1) get a smaller cluster,
-- so it clears the chat on the left and the minimap's column on the right. The height comes from
-- the physical screen and the UI scale CVars, not UIParent, which may not be scaled yet while
-- addons load: the client's own scale is 768 / height, kept between 0.64 and 1.
function E.screenHeight()
    local ok, _, h = pcall(GetPhysicalScreenSize)
    if not ok or type(h) ~= "number" or h <= 0 then return GetScreenHeight and GetScreenHeight() or 768 end
    local scale = GetCVarBool and GetCVarBool("useUiScale") and tonumber(GetCVar("uiScale"))
    scale = scale or math.max(0.64, math.min(1, 768 / h))
    return 768 / scale
end
E.compact = E.screenHeight() < 900
E.cluster = E.compact and {
    margin = 12, button = 28, gap = 3, layer = 8, orb = 120, small = 20, wing = 44, map = 180,
} or {
    margin = 14,  -- screen bottom to the lower bar blocks
    button = 32,  -- action buttons
    gap = 4,      -- between buttons and rows
    layer = 8,    -- between one bar's block and the next, so each reads as its own bar
    orb = 140,    -- the health orb's diameter
    small = 22,   -- pet and stance buttons
    wing = 48,    -- the pet's portrait
    map = 180,    -- minimap diameter, bottom right
}
local CL = E.cluster
CL.width = 6 * CL.button + 5 * CL.gap         -- a bar's width (212; 183 compact)
CL.height = 2 * CL.button + CL.gap            -- a bar's height (68; 59 compact)
CL.side = CL.orb / 2 + 10                     -- centre to the bars' inner edge
CL.outer = CL.side + CL.width                 -- centre to the bars' outer edge
CL.row2 = CL.margin                           -- bars 3 and 4
CL.row1 = CL.row2 + CL.height + CL.layer      -- bars 1 and 2
CL.top = CL.row1 + CL.height                  -- the bars' top
CL.centre = (CL.margin + CL.top) / 2          -- the orb's centre, from the bottom
CL.mana = CL.top + 8                          -- the mana bar across the cluster
CL.upper = CL.mana + 12 + 8                   -- buffs and debuffs, from the mana bar's ends
CL.info = CL.upper                            -- (older name)
CL.auras = CL.upper
CL.cast = CL.upper + 2 * (24 + 14) + 8        -- room for the player's cast bar, over two aura rows
CL.wingTop = CL.wing + 31                     -- the pet's name, portrait and its two bars
CL.wingBar = 5 * CL.small + 4 * 3             -- a 2x5 pet or stance bar
CL.petTop = CL.margin + CL.wingBar + 6 + CL.wingTop -- the pet wing's top: its bar ends on the margin

-- Depth for a square icon: an inner shadow a few pixels deep along each edge and a faint sheen on
-- the top half, drawn over the art (under any text). Returns the textures so a caller can hide them.
function E.depth(frame, inset, size, strength)
    inset = inset or px()
    size = size or 4
    strength = strength or 0.55
    local dark, clear = { 0, 0, 0, strength }, { 0, 0, 0, 0 }
    local parts = {}
    local function edge(a1, a2, w, h, orientation, from, to)
        local t = frame:CreateTexture(nil, "OVERLAY", nil, -2)
        t:SetTexture(T.SOLID)
        t:SetPoint(a1, inset * (a1:find("LEFT") and 1 or -1), inset * (a1:find("TOP") and -1 or 1))
        t:SetPoint(a2, inset * (a2:find("LEFT") and 1 or -1), inset * (a2:find("TOP") and -1 or 1))
        if w then t:SetWidth(w) else t:SetHeight(h) end
        T.gradient(t, orientation, from, to)
        parts[#parts + 1] = t
    end
    -- VERTICAL gradients run bottom to top; HORIZONTAL left to right.
    edge("TOPLEFT", "TOPRIGHT", nil, size, "VERTICAL", clear, dark)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, size, "VERTICAL", dark, clear)
    edge("TOPLEFT", "BOTTOMLEFT", size, nil, "HORIZONTAL", dark, clear)
    edge("TOPRIGHT", "BOTTOMRIGHT", size, nil, "HORIZONTAL", clear, dark)
    local sheen = frame:CreateTexture(nil, "OVERLAY", nil, -3)
    sheen:SetTexture(T.SOLID)
    sheen:SetPoint("TOPLEFT", inset, -inset)
    sheen:SetPoint("BOTTOMRIGHT", frame, "RIGHT", -inset, 0)
    T.gradient(sheen, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.07 })
    parts[#parts + 1] = sheen
    return parts
end

-- A gold hairline and a faint wash that show while the pointer is over a button (the HIGHLIGHT
-- layer shows by itself), in place of Blizzard's highlight.
function E.hover(b, color)
    color = color or C.gold
    local p = px()
    local wash = b:CreateTexture(nil, "HIGHLIGHT")
    wash:SetTexture(T.SOLID)
    wash:SetVertexColor(color[1], color[2], color[3], 0.08)
    wash:SetPoint("TOPLEFT", p, -p)
    wash:SetPoint("BOTTOMRIGHT", -p, p)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, p }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, p }, { "TOPLEFT", "BOTTOMLEFT", p }, { "TOPRIGHT", "BOTTOMRIGHT", p } }) do
        local t = b:CreateTexture(nil, "HIGHLIGHT")
        t:SetTexture(T.SOLID)
        t:SetVertexColor(color[1], color[2], color[3], 0.9)
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    end
    -- Blizzard's (or buttonStates') highlight texture stays the button's, just clear.
    local old = b.GetHighlightTexture and b:GetHighlightTexture()
    if old and old.SetVertexColor then old:SetVertexColor(0, 0, 0, 0) end
end

-- A vital bar (health, power): a soft shadow, a black hairline rim round a dark track with a little
-- depth, the fill in wai's bevelled bar texture with a bright edge where it ends, and text inside:
-- bar.left (the numbers), bar.right (the percent) and bar.tag (optional, muted, before the percent).
-- Returns the StatusBar; size and place bar.rim.
function E.vital(parent, size)
    size = size or 12
    local p = px()
    local rim = CreateFrame("Frame", nil, parent)
    E.shadow(rim, 0.8)
    rim.border = E.border(rim, T.alpha(C.shadow, 0.95), C.inset)
    local track = rim:CreateTexture(nil, "BACKGROUND", nil, -5)
    track:SetTexture(T.SOLID)
    track:SetPoint("TOPLEFT", p, -p)
    track:SetPoint("BOTTOMRIGHT", -p, p)
    T.gradient(track, "VERTICAL", T.alpha(C.inset, 1), T.alpha(C.panel, 1))
    -- The fill is wai's own texture (a lip, a glossy top half, a deeper lower half), tinted.
    local bar = CreateFrame("StatusBar", nil, rim)
    bar:SetStatusBarTexture(E.media.vital)
    bar:SetPoint("TOPLEFT", p, -p)
    bar:SetPoint("BOTTOMRIGHT", -p, p)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    local fill = bar:GetStatusBarTexture()
    local edge = bar:CreateTexture(nil, "ARTWORK", nil, 3)
    edge:SetTexture(T.SOLID)
    edge:SetVertexColor(1, 1, 1, 0.55)
    edge:SetWidth(p)
    edge:SetPoint("TOP", fill, "TOPRIGHT")
    edge:SetPoint("BOTTOM", fill, "BOTTOMRIGHT")
    bar.bg = track
    function bar:SetColor(c) self:SetStatusBarColor(c[1], c[2], c[3], c[4] or 1) end
    -- Text sits on its own frame over the bar (and over heal prediction drawn on it).
    local top = CreateFrame("Frame", nil, rim)
    top:SetAllPoints(rim)
    top:SetFrameLevel((rim:GetFrameLevel() or 1) + 6)
    local function label(face, sz, color)
        local fs = E.text(top, face, sz, color)
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
        return fs
    end
    bar.left = label("display", size, C.text)
    bar.left:SetPoint("LEFT", rim, "LEFT", 7, 0)
    bar.right = label("display", size - 1, C.text)
    bar.right:SetPoint("RIGHT", rim, "RIGHT", -7, 0)
    bar.right:SetJustifyH("RIGHT")
    bar.tag = label("medium", 9, T.alpha(C.text, 0.72))
    bar.tag:SetPoint("RIGHT", bar.right, "LEFT", -5, 0)
    bar.tag:SetJustifyH("RIGHT")
    bar.rim, bar.top = rim, top
    return bar
end

-- A small popup menu for HUD parts (the theme's dropdown is a settings row; this is free-standing and
-- square like the rest of the HUD). items: { text, icon, right, checked, color, header, onClick }; a
-- `header` item is a goldDim caps label over a faded rule. One menu at a time: a click anywhere else
-- (a transparent catcher under it, mouse only, never the keyboard) or on an item closes it.
-- opts: { point, relativePoint, x, y, width }. Returns the menu frame.
local menu, catcher
function E.closeMenu()
    if menu then menu:Hide() end
    if catcher then catcher:Hide() end
end

function E.menuOpen() return menu ~= nil and menu:IsShown() end

function E.menu(owner, items, opts)
    opts = opts or {}
    if not menu then
        catcher = CreateFrame("Button", nil, UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("FULLSCREEN")
        catcher:RegisterForClicks("AnyUp")
        catcher:SetScript("OnClick", E.closeMenu)
        catcher:Hide()
        menu = CreateFrame("Frame", "WaiHudMenu", UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        E.panel(menu, "panel", C.lineStrong)
        menu.rows = {}
        menu:Hide()
    end
    local ROW, PAD = 20, 4
    local width = opts.width or 150
    for i, item in ipairs(items) do
        local r = menu.rows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r:SetHeight(ROW)
            r:RegisterForClicks("LeftButtonUp")
            r.wash = T.solid(r, "BACKGROUND", T.alpha(C.gold, 0.08))
            r.wash:SetAllPoints()
            r.wash:Hide()
            r.mark = T.solid(r, "ARTWORK", C.goldSoft)
            r.mark:SetWidth(2)
            r.mark:SetPoint("TOPLEFT")
            r.mark:SetPoint("BOTTOMLEFT")
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(14, 14)
            r.icon:SetPoint("LEFT", 8, 0)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.text = E.text(r, "regular", 11, C.text)
            r.right = E.text(r, "regular", 10, C.subtle)
            r.right:SetPoint("RIGHT", -8, 0)
            r.right:SetJustifyH("RIGHT")
            r.label = E.text(r, "display", 9, C.goldDim)
            r.label:SetPoint("BOTTOMLEFT", 8, 4)
            r.rule = T.fadedLine(r, T.alpha(C.goldDim, 0.5))
            r.rule:SetPoint("LEFT", r.label, "RIGHT", 6, 0)
            r.rule:SetPoint("RIGHT", -8, 0)
            r:SetScript("OnEnter", function(self)
                if self.item.header then return end
                self.wash:Show()
                self.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
            end)
            r:SetScript("OnLeave", function(self)
                self.wash:Hide()
                local c = self.item.color or (self.item.checked and C.gold) or C.text
                self.text:SetTextColor(c[1], c[2], c[3])
            end)
            r:SetScript("OnClick", ns.core.guard(function(self)
                if self.item.header then return end
                E.closeMenu()
                if self.item.onClick then self.item.onClick() end
            end))
            menu.rows[i] = r
        end
        r.item = item
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 1, -PAD - (i - 1) * ROW)
        r:SetPoint("TOPRIGHT", -1, -PAD - (i - 1) * ROW)
        r.label:SetShown(item.header ~= nil)
        r.rule:SetShown(item.header ~= nil)
        r.text:SetShown(not item.header)
        r.right:SetShown(not item.header and item.right ~= nil)
        r.mark:SetShown(item.checked == true)
        r.icon:SetShown(not item.header and item.icon ~= nil)
        r.wash:Hide()
        r:EnableMouse(not item.header)
        if item.header then
            r.label:SetText(item.header:upper())
        else
            local c = item.color or (item.checked and C.gold) or C.text
            r.text:SetTextColor(c[1], c[2], c[3])
            r.text:SetText(item.text)
            r.right:SetText(item.right or "")
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", item.icon and 28 or 10, 0)
            r.text:SetPoint("RIGHT", item.right and r.right or r, item.right and "LEFT" or "RIGHT", -8, 0)
            if item.icon then r.icon:SetTexture(item.icon) end
        end
        r:Show()
    end
    for i = #items + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetSize(width, #items * ROW + PAD * 2)
    menu:ClearAllPoints()
    menu:SetPoint(opts.point or "TOPLEFT", owner, opts.relativePoint or "BOTTOMLEFT", opts.x or 0, opts.y or -4)
    menu:SetClampedToScreen(true)
    menu.owner = owner
    catcher:Show()
    menu:Show()
    return menu
end

-- Puts wai's bevelled frame (tools/hud_art.lua) on a T.portrait, in place of the flat ring.
function E.frame(portrait, color)
    color = color or C.goldSoft
    portrait.ring:SetTexture(E.media.frame)
    portrait.ring:SetVertexColor(color[1], color[2], color[3])
    return portrait
end
