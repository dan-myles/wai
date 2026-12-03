-- The armory's stage and how it follows Blizzard's character sheet.
--
-- A floating stage (HIGH strata, three fifths of the screen's height, in wai's window chrome, on its
-- own mover, dragged by its header), shown whenever CharacterFrame
-- is open: every way in (C, the micro menu, ToggleCharacter, `wai dev open character`) and out (Esc,
-- C again, another panel) stays Blizzard's. CharacterFrame stays open underneath, invisible (alpha
-- 0); the armory draws everything. Its Reputation, Skills and Honor tabs are the armory's own pages
-- (pages.lua); its tabs are its own (A.pickTab), and whatever page Blizzard's sheet opens on (C, the
-- reputation key), the armory shows its own. A page Blizzard has and the armory doesn't (currency,
-- statistics) shows CharacterFrame itself, raised to DIALOG under the header. Only alpha, strata and
-- position are touched (no Lua state, so no taint). Bags, the gear window and the world map are
-- lifted to DIALOG while it's open so items can still be dragged onto the cards.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local A = ns.armory
local S, P, St = A.scene, A.slots, A.stats
local M = A.module
local guard = ns.core.guard
local alpha = T.alpha
local plain, call = A.plain, A.call

local GLOW = A.MEDIA .. "glow.tga"
local GUILD = T.hex("7FD08A")
local FACTION = { Alliance = T.hex("4A86E8"), Horde = T.hex("D8432F") }
local CREST = {
    Alliance = "Interface\\ICONS\\INV_SideTab_Honor_Alliance_c60",
    Horde = "Interface\\ICONS\\INV_SideTab_Honor_Horde_c60",
}

A.t = 0

local function charFrame() return rawget(_G, "CharacterFrame") end
local function doll() return rawget(_G, "PaperDollFrame") end

-- Light ---------------------------------------------------------------------------------------------------

function A.lightColor()
    local mode = M.db and M.db.light or "class"
    if mode == "gold" then return C.goldSoft end
    if mode == "faction" then
        local faction = plain(call(UnitFactionGroup, "player"))
        return FACTION[faction] or C.goldSoft
    end
    local _, class = call(UnitClass, "player")
    return E.classColor(plain(class))
end

local function glow(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(GLOW)
    return t
end

-- The stage: a square window (soft shadow, a goldDim hairline that meets cleanly at the corners,
-- short goldSoft brackets marking each corner) with an inner shadow,
-- and inside it, clipped to it, a warm rise from the floor, a soft light behind the character and
-- from above in the light colour, a pool of light and a shadow at its feet, dust drifting up.
local function clipped(parent, frame)
    local clip = CreateFrame("Frame", nil, parent)
    clip:SetPoint("TOPLEFT", 1, -1)
    clip:SetPoint("BOTTOMRIGHT", -1, 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local layer = CreateFrame("Frame", nil, clip)
    layer:SetAllPoints(frame)
    return layer
end

local function backdrop(f, back, over)
    E.shadow(f, 1.4)
    local fill = T.solid(f, "BACKGROUND", C.bg, -7)
    fill:SetAllPoints()
    local border = E.border(f, alpha(C.goldDim, 0.8), nil, "BORDER")
    for _, t in ipairs(border.edges) do t:SetDrawLayer("BORDER", 1) end
    -- Corner brackets: two 14px goldSoft strokes per corner, over the hairline.
    local px, len = T.px(), 14
    for _, c in ipairs({ { "TOPLEFT", 1, -1 }, { "TOPRIGHT", -1, -1 }, { "BOTTOMLEFT", 1, 1 }, { "BOTTOMRIGHT", -1, 1 } }) do
        local across = T.solid(f, "BORDER", C.goldSoft, 2)
        across:SetPoint(c[1])
        across:SetSize(len, px * 2)
        local down = T.solid(f, "BORDER", C.goldSoft, 2)
        down:SetPoint(c[1])
        down:SetSize(px * 2, len)
    end
    E.depth(back, px, 22, 0.55)
    -- The lights live in a clipped layer so a big glow never spills past the window's edge.
    local lights = clipped(back, f)
    A.rise = glow(lights, "BACKGROUND", -7)
    E.paint(A.rise, alpha(T.hex("3A2E14"), 0.35))
    A.beam = glow(lights, "BACKGROUND", -6)
    A.halo = glow(lights, "BACKGROUND", -5)
    A.core = glow(lights, "BACKGROUND", -4)
    A.pool = glow(lights, "BORDER", -2)
    A.shadow = glow(lights, "BORDER", -1)
    E.paint(A.shadow, alpha(C.shadow, 0.9))
    local dust = clipped(over, f)
    A.motes = {}
    for i = 1, 18 do
        local d = T.dot(dust, 2 + (i % 3), C.text, "ARTWORK")
        A.motes[i] = { tex = d, x = (math.random() - 0.5) * 0.3, y = math.random(), v = 0.01 + math.random() * 0.02,
            phase = math.random() * 6.28, a = 0.08 + math.random() * 0.22 }
    end
end

function A.paintLight()
    local c = A.lightColor()
    E.paint(A.beam, alpha(c, 0.13))
    E.paint(A.halo, alpha(c, 0.3))
    E.paint(A.core, alpha({ 1, 0.95, 0.85 }, 0.1))
    E.paint(A.pool, alpha(c, 0.22))
    for _, m in ipairs(A.motes) do
        m.tex:SetVertexColor(c[1] * 0.5 + 0.5, c[2] * 0.5 + 0.5, c[3] * 0.5 + 0.45, m.a)
    end
end

-- The light and floor follow the model on the stage as the camera moves (and steps aside for a page).
local function stage(w, h)
    local mid, size, side = S.screen(0.55)
    local feet = S.screen(0)
    local body = math.min(size * h, h * 1.6)
    local x = side * w
    A.rise:ClearAllPoints()
    A.rise:SetPoint("CENTER", A.frame, "BOTTOM", x, h * 0.2)
    A.rise:SetSize(w * 0.9, h * 0.7)
    A.halo:ClearAllPoints()
    A.halo:SetPoint("CENTER", A.frame, "CENTER", x, mid * h)
    A.halo:SetSize(body * 1.25, body * 1.3)
    A.core:ClearAllPoints()
    A.core:SetPoint("CENTER", A.frame, "CENTER", x, mid * h)
    A.core:SetSize(body * 0.55, body * 0.8)
    A.beam:ClearAllPoints()
    A.beam:SetPoint("CENTER", A.frame, "TOP", x, -h * 0.32)
    A.beam:SetSize(math.min(w * 0.5, h * 0.55), h * 0.62)
    A.pool:ClearAllPoints()
    A.pool:SetPoint("CENTER", A.frame, "CENTER", x, feet * h)
    A.pool:SetSize(body * 1.3, body * 0.22)
    A.shadow:ClearAllPoints()
    A.shadow:SetPoint("CENTER", A.frame, "CENTER", x, feet * h + body * 0.005)
    A.shadow:SetSize(body * 0.5, body * 0.07)
end

-- Dust drifting up through the light round the character.
local function motes(dt, w, h)
    local on = A.motion()
    local _, _, side = S.screen(0)
    for _, m in ipairs(A.motes) do
        m.tex:SetShown(on)
        if on then
            m.y = m.y + m.v * dt
            if m.y > 0.92 then
                m.y, m.x = 0.08, (math.random() - 0.5) * 0.3
            end
            local fade = math.min(1, (m.y - 0.08) * 5, (0.92 - m.y) * 4)
            m.tex:SetAlpha(math.max(0, fade) * (0.6 + 0.4 * math.sin(A.t * 1.3 + m.phase)))
            m.tex:ClearAllPoints()
            m.tex:SetPoint("CENTER", A.frame, "BOTTOM", (side + m.x + math.sin(A.t * 0.25 + m.phase) * 0.015) * w, m.y * h)
        end
    end
end

-- Header ---------------------------------------------------------------------------------------------------
-- The faction crest in a gold ring, the name in class colour, level race class and spec, the guild,
-- and the average item level on the right; tabs under it on a faded rule.

local function itemLevel()
    local _, equipped = call(GetAverageItemLevel)
    equipped = plain(equipped)
    if type(equipped) == "number" and equipped > 0 then return math.floor(equipped) end
    local H = ns.charSkin
    if not (H and H.itemLevel) then return nil end
    local sum, count = 0, 0
    for _, slot in ipairs({ "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
        "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }) do
        local level = H.itemLevel("player", slot .. "Slot")
        if level then sum, count = sum + level, count + 1 end
    end
    return count > 0 and math.floor(sum / count) or nil
end

local function specLabel(class)
    local G = ns.gear
    if not (G and G.spec and G.SPEC_LABEL and G.module and G.module.running) then return nil end
    local ok, spec = pcall(G.spec, class)
    return ok and spec and G.SPEC_LABEL[spec] or nil
end

function A.refreshHeader()
    local hd = A.header
    local name = plain(call(UnitName, "player")) or ""
    local className, class = call(UnitClass, "player")
    class, className = plain(class), plain(className)
    local cc = E.classColor(class)
    hd.title:SetText(name)
    hd.title:SetTextColor(cc[1], cc[2], cc[3])
    local level = plain(call(UnitLevel, "player"))
    local race = plain(call(UnitRace, "player"))
    local parts = {}
    if type(level) == "number" then parts[#parts + 1] = "Level " .. level end
    if race then parts[#parts + 1] = race end
    if className then parts[#parts + 1] = className end
    local line = table.concat(parts, " ")
    local spec = specLabel(class)
    if spec then line = line .. "  ·  " .. spec end
    hd.info:SetText(line)
    local guild = plain(call(GetGuildInfo, "player"))
    hd.guild:SetText(guild and ("<" .. guild .. ">") or "")
    local faction = plain(call(UnitFactionGroup, "player"))
    hd.crest.art:SetTexture(CREST[faction] or T.WAI_ICON)
    local il = itemLevel()
    hd.ilvl:SetText(il and tostring(il) or "–")
    hd.ilvlLabel:SetShown(il ~= nil)
end

-- Tabs ------------------------------------------------------------------------------------------------------

A.TABS = {
    { key = "doll", label = "Character", frame = "PaperDollFrame" },
    { key = "pet", label = "Pet", pet = true },
    { key = "rep", label = "Reputation", frame = "ReputationFrame", page = true },
    { key = "skills", label = "Skills", frame = "SkillsFrame", page = true },
    { key = "honor", label = "Honor", frame = "PVPRankFrame", page = true },
}

local function hasPet()
    return plain(call(HasPetUI)) and true or false
end

local function tabAvailable(tab)
    if tab.pet then return hasPet() end
    if tab.key == "rep" then return (C_Reputation and C_Reputation.GetNumFactions or GetNumFactions) ~= nil end
    if tab.key == "skills" then return (C_SkillInfo and C_SkillInfo.GetNumSkillLines or GetNumSkillLines) ~= nil end
    if tab.key == "honor" then return (C_MajorFactions or GetPVPLifetimeStats) ~= nil end
    return rawget(_G, tab.frame) ~= nil
end

function A.activeTab()
    if A.mode == "pet" or (A.mode and A.pages.list[A.mode]) then return A.mode end
    for _, tab in ipairs(A.TABS) do
        local f = tab.frame and rawget(_G, tab.frame)
        if f and f.IsShown and f:IsShown() then return tab.key end
    end
    return "doll"
end

function A.refreshTabs()
    local active = A.activeTab()
    local x = 0
    for _, tab in ipairs(A.TABS) do
        local b = tab.button
        local show = tabAvailable(tab)
        b:SetShown(show)
        if show then
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", A.header.tabs, "BOTTOMLEFT", x, 0)
            -- The tab is as wide as its label; the underline sits centred under the text, 4px past
            -- each end, gold when it's the open tab, dim on hover.
            local tw = plain(b.label:GetStringWidth()) or 40
            b:SetWidth(tw + 8)
            b.line:SetWidth(tw + 8)
            x = x + tw + 8 + 18
            local on = tab.key == active
            b.on = on
            b.line:SetShown(on or b.hover)
            local lc = on and C.goldSoft or alpha(C.goldDim, 0.8)
            b.line:SetVertexColor(lc[1], lc[2], lc[3], lc[4] or 1)
            local c = on and C.gold or b.hover and C.text or C.muted
            b.label:SetTextColor(c[1], c[2], c[3])
        end
    end
end

-- The armory's tabs are its own: they never touch Blizzard's sheet. Switching its page from addon code
-- (ToggleCharacter, ShowSubFrame) writes the sheet's state tainted, and the next time the player
-- opens it with C its OnShow reads that and compares the player frame's secret health tainted.
-- The armory still follows the sheet when Blizzard switches page itself (the reputation key).
function A.pickTab(tab)
    A.apply(tab.key)
end

local function buildTabs(hd)
    hd.tabs = CreateFrame("Frame", nil, hd)
    hd.tabs:SetHeight(24)
    for _, tab in ipairs(A.TABS) do
        local b = CreateFrame("Button", nil, hd.tabs)
        b:SetHeight(24)
        b.label = E.text(b, "display", 12, C.muted)
        b.label:SetPoint("BOTTOM", 0, 7)
        b.label:SetJustifyH("CENTER")
        b.label:SetText(tab.label)
        b.line = T.solid(b, "ARTWORK", C.goldSoft)
        b.line:SetHeight(2)
        b.line:SetPoint("BOTTOM")
        b.line:Hide()
        b:SetScript("OnEnter", guard(function(self)
            self.hover = true
            A.refreshTabs()
        end))
        b:SetScript("OnLeave", guard(function(self)
            self.hover = false
            A.refreshTabs()
            GameTooltip:Hide()
        end))
        b:SetScript("OnClick", guard(function() A.pickTab(tab) end))
        tab.button = b
    end
end

local function buildHeader(content)
    local hd = CreateFrame("Frame", nil, content)
    hd:SetHeight(A.HEADER_H)
    A.header = hd
    hd.crest = T.portrait(hd, 44, function(tex) tex:SetTexture(T.WAI_ICON) end)
    hd.crest:SetPoint("TOPLEFT", 0, -6)
    hd.crestGlow = glow(hd.crest, "BACKGROUND", -8)
    hd.crestGlow:SetPoint("CENTER")
    hd.crestGlow:SetSize(96, 96)
    E.paint(hd.crestGlow, alpha(C.goldSoft, 0.18))
    hd.title = E.text(hd, "display", 21, C.gold)
    hd.title:SetPoint("TOPLEFT", hd.crest, "TOPRIGHT", 12, 0)
    hd.info = E.text(hd, "regular", 12, C.muted)
    hd.info:SetPoint("TOPLEFT", hd.title, "BOTTOMLEFT", 1, -5)
    hd.guild = E.text(hd, "regular", 11, GUILD)
    hd.guild:SetPoint("LEFT", hd.info, "RIGHT", 10, 0)

    hd.ilvl = E.text(hd, "display", 24, C.gold)
    hd.ilvl:SetPoint("TOPRIGHT", -44, -20)
    hd.ilvl:SetJustifyH("RIGHT")
    hd.ilvlLabel = E.text(hd, "display", 10, C.goldDim)
    hd.ilvlLabel:SetPoint("BOTTOMRIGHT", hd.ilvl, "TOPRIGHT", 0, 4)
    hd.ilvlLabel:SetJustifyH("RIGHT")
    hd.ilvlLabel:SetText("ITEM LEVEL")

    hd.close = T.button(hd, "ghost", nil, { width = 28, height = 28, radius = 14, onClick = function() A.closeAll() end })
    hd.close:SetPoint("TOPRIGHT", 6, -2)
    hd.close.label = T.label(hd.close, "regular", 20, C.goldSoft)
    hd.close.label:SetPoint("CENTER", 0, 1)
    hd.close.label:SetText("×")
    hd.close.Paint(false)

    buildTabs(hd)
    -- No rule under the tabs: it would cut across the character.
    hd.tabs:SetPoint("BOTTOMLEFT", 0, 4)
    hd.tabs:SetPoint("BOTTOMRIGHT", 0, 4)
    return hd
end

-- Building ----------------------------------------------------------------------------------------------------

local function cursorX()
    local x = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    return (plain(x) or 0) / ((plain(s) or 1) > 0 and s or 1)
end

function A.size()
    if not A.frame then return UIParent:GetWidth(), UIParent:GetHeight() end
    return A.frame:GetWidth(), A.frame:GetHeight()
end

-- The stage's size: three fifths of the screen's height, at most as wide as it fits.
function A.stageSize()
    local W, H = UIParent:GetWidth(), UIParent:GetHeight()
    local h = math.floor(H * 0.6)
    local w = math.floor(math.min(W - 60, h * 1.75))
    return w, h
end

function A.layout()
    if not A.frame then return end
    local sw, sh = A.stageSize()
    if math.abs((A.frame:GetWidth() or 0) - sw) > 0.5 or math.abs((A.frame:GetHeight() or 0) - sh) > 0.5 then
        A.frame:SetSize(sw, sh)
    end
    local w, h = A.size()
    local width = w - A.MARGIN * 2
    A.header:ClearAllPoints()
    A.header:SetPoint("TOPLEFT", A.content, "TOPLEFT", A.MARGIN, -14)
    A.header:SetWidth(width)
    P.layout(A.content, w, h, A.HEADER_H, A.BOTTOM_H)
    A.pages.layout(A.content, w, h, A.HEADER_H, 40)
    -- The hint sits at the right end of the tab row, out of the weapons' way.
    A.hint:ClearAllPoints()
    A.hint:SetPoint("BOTTOMRIGHT", A.header, "BOTTOMRIGHT", 0, 11)
    A.hint:SetJustifyH("RIGHT")
    -- A new size while it's open: the margins re-stack.
    if A.shown and (A.mode == "doll" or A.mode == "pet") then
        St.show(A.content, A.mode, A.HEADER_H, h - A.HEADER_H - A.BOTTOM_H, A.focusSide)
    end
end

-- The header moves the stage (through its mover, so edit mode and a /reload keep the place).
local function dragStage(hd)
    hd:EnableMouse(true)
    hd:RegisterForDrag("LeftButton")
    hd:SetScript("OnDragStart", guard(function()
        local m = E.movers and E.movers.Armory
        if m and not InCombatLockdown() then
            m:SetMovable(true)
            m:StartMoving()
            A.moving = m
        end
    end))
    hd:SetScript("OnDragStop", guard(function()
        local m = A.moving
        A.moving = nil
        if not m then return end
        m:StopMovingOrSizing()
        local x, y = m:GetCenter()
        local cx, cy = UIParent:GetCenter()
        if E.db and E.db.movers and x and cx then
            E.db.movers.Armory = { "CENTER", "CENTER", math.floor(x - cx + 0.5), math.floor(y - cy + 0.5) }
            E.save()
        end
        A.placeClose()
        A.placePage()
    end))
end

function A.build()
    local f = CreateFrame("Frame", "WaiArmory", UIParent)
    f:SetSize(A.stageSize())
    f:SetPoint("TOP", 0, -70)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    f:Hide()
    A.frame = f
    local base = f:GetFrameLevel() or 1

    local back = CreateFrame("Frame", nil, f)
    back:SetAllPoints()
    back:SetFrameLevel(base + 1)
    local scene = S.build(f)
    scene:ClearAllPoints()
    scene:SetPoint("TOPLEFT", 1, -1)
    scene:SetPoint("BOTTOMRIGHT", -1, 1)
    scene:SetFrameLevel(base + 2)
    A.sceneFrame = scene

    -- Empty space: drag to turn, wheel to zoom, a click steps back to the whole character.
    local catcher = CreateFrame("Frame", nil, f)
    catcher:SetAllPoints()
    catcher:SetFrameLevel(base + 3)
    catcher:EnableMouse(true)
    catcher:EnableMouseWheel(true)
    catcher:SetScript("OnMouseDown", guard(function(_, button)
        if button == "LeftButton" then A.drag = { x = cursorX(), moved = 0 } end
    end))
    catcher:SetScript("OnMouseUp", guard(function(_, button)
        if button ~= "LeftButton" then return end
        local d = A.drag
        A.drag = nil
        if d and d.moved < 4 and (A.mode == "doll" or A.mode == "pet") then A.select(nil, true) end
    end))
    catcher:SetScript("OnMouseWheel", guard(function(_, delta)
        if A.mode == "doll" or A.mode == "pet" then S.zoom(delta) end
    end))
    A.catcher = catcher

    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(base + 4)
    backdrop(f, back, over)

    local content = CreateFrame("Frame", nil, f)
    content:SetAllPoints()
    content:SetFrameLevel(base + 6)
    A.content = content
    dragStage(buildHeader(content))
    for _, list in ipairs({ P.LEFT, P.RIGHT, P.BOTTOM }) do
        local side = list == P.LEFT and "left" or list == P.RIGHT and "right" or "bottom"
        for _, slot in ipairs(list) do P.card(content, slot, side) end
    end
    P.buildFocus(content)
    St.build(content)
    A.pages.build(content)
    A.hint = E.text(content, "regular", 10, C.subtle)

    f:SetScript("OnUpdate", guard(function(_, dt)
        A.t = A.t + dt
        if A.drag then
            local x = cursorX()
            local dx = x - A.drag.x
            A.drag.x = x
            A.drag.moved = A.drag.moved + math.abs(dx)
            if dx ~= 0 then S.turn(dx * 0.012) end
        end
        A.stepTweens(dt)
        S.step(dt)
        local w, h = A.size()
        stage(w, h)
        motes(dt, w, h)
        St.float(A.t)
    end))
    f:SetScript("OnSizeChanged", guard(A.layout))
    A.paintLight()
    A.layout()
end

-- Modes ---------------------------------------------------------------------------------------------------------
-- "doll" (your character and gear), "pet" (your pet and its stats), "rep", "skills", "honor" (the
-- armory's pages, the character aside), "page" (a page only Blizzard's sheet has).

local lifted = {}
local LIFT = { "WaiBags", "WaiBank", "WaiGear", "WaiWorldMap", "ContainerFrameCombinedBags", "DressUpFrame" }
for i = 1, 13 do LIFT[#LIFT + 1] = "ContainerFrame" .. i end

-- Windows the player uses with the armory open go over it (DIALOG) while it's up.
-- A protected frame can't be restyled from addon code in combat (it waits).
local function locked(f)
    return InCombatLockdown() and f.IsProtected and f:IsProtected() and true or false
end

local function liftOne(f, on)
    if type(f) ~= "table" or not (f.SetFrameStrata and f.GetFrameStrata) then return end
    if on and not lifted[f] then
        if locked(f) then return end
        lifted[f] = f:GetFrameStrata() or "MEDIUM"
        f:SetFrameStrata("DIALOG")
    elseif not on and lifted[f] then
        if locked(f) then return E.afterCombat("armory:unlift", function() if not A.shown then liftOne(f, false) end end) end
        f:SetFrameStrata(lifted[f])
        lifted[f] = nil
    end
end

local function lift(on)
    for _, name in ipairs(LIFT) do liftOne(rawget(_G, name), on) end
    if not on then for f in pairs(lifted) do liftOne(f, false) end end
end

-- Blizzard's sheet: invisible under the armory, or shown as a page under its header.
local sheet
function sheet(page)
    local cf = charFrame()
    if not cf then return end
    -- With wai's secure close button on it, the sheet is protected: strata and position wait for
    -- combat to end; alpha doesn't.
    if page then
        cf:SetAlpha(1)
        if locked(cf) then return E.afterCombat("armory:sheet", function() if A.shown and A.mode == "page" then sheet(true) end end) end
        if not A.sheetStrata then A.sheetStrata = cf:GetFrameStrata() or "MEDIUM" end
        cf:SetFrameStrata("DIALOG")
        A.placePage()
    else
        cf:SetAlpha(0)
        if A.sheetStrata then
            if locked(cf) then return E.afterCombat("armory:sheet", function() if A.mode ~= "page" then sheet(false) end end) end
            cf:SetFrameStrata(A.sheetStrata)
            A.sheetStrata = nil
        end
    end
end

-- A page sits under the header, centred. The panel manager re-places the sheet whenever panels
-- change, so this runs again after it.
function A.placePage()
    if not (A.shown and A.mode == "page") then return end
    local cf = charFrame()
    if not cf or locked(cf) then return end
    -- Placed against the screen, not the armory: anchoring a protected frame to the armory would
    -- make the armory protected too.
    local x, top = A.frame:GetCenter(), A.frame:GetTop()
    if not (x and top) then return end
    cf:ClearAllPoints()
    cf:SetPoint("TOP", UIParent, "BOTTOMLEFT", x, top - A.HEADER_H - 18)
end

function A.hintText()
    if A.mode == "pet" then return "Drag to turn  ·  Scroll to zoom" end
    if A.mode ~= "doll" then return "" end
    if A.selected then return "Click anywhere to see the whole character  ·  Drag to turn  ·  Scroll to zoom" end
    return "Drag to turn  ·  Scroll to zoom  ·  Click a piece to look closer  ·  Right-click it for upgrades"
end

function A.apply(mode)
    local was = A.mode
    A.mode = mode
    local _, h = A.size()
    local avail = h - A.HEADER_H - A.BOTTOM_H
    local onPage = A.pages.list[mode] ~= nil
    sheet(mode == "page")
    -- One scene for every tab: you (and your pet beside you) load once per opening; the tabs only
    -- move the camera (the pet tab crosses to the pet).
    local view = onPage and "aside" or mode == "pet" and "pet" or nil
    if mode ~= "page" and (not S.unit or A.arriving) then
        S.load()
        A.selected = nil
        A.focusSide = nil
        S.focus(view, true)
        S.arrive()
    elseif mode ~= "page" and (was ~= mode or S.slot == "aside") then
        A.selected, A.focusSide = nil, nil
        S.focus(view)
    end
    A.method(A.sceneFrame, "SetAlpha", mode == "page" and 0.22 or 1)
    if mode == "doll" then
        P.setShown(true)
        if A.arriving or not P.best then P.computeBest() end
        P.refresh()
        if A.arriving or was ~= "doll" then P.arrive() end
    else
        P.setShown(false)
        A.selected, A.focusSide = nil, nil
    end
    if mode == "doll" or mode == "pet" then
        St.show(A.content, mode, A.HEADER_H, avail, A.focusSide, A.arriving or was ~= mode)
    else
        St.hideAll()
    end
    A.pages.show(onPage and mode or nil)
    A.hint:SetText(A.hintText())
    A.refreshTabs()
    A.arriving = nil
end

-- Picks a piece (slot name) or the whole character (nil). Picking the picked piece steps back.
function A.select(slot, fromSpace)
    if A.mode ~= "doll" then
        if A.mode == "pet" and fromSpace then S.focus("pet") end
        return
    end
    if slot and slot == A.selected then slot = nil end
    A.selected = slot
    S.focus(slot)
    P.paintAll()
    local f = P.focus
    -- The focus card takes the margin on its card's side (the weapons' goes right).
    local card = slot and P.cards[slot]
    local side = card and (card.side == "left" and "left" or "right") or nil
    if slot then
        P.fillFocus(slot)
        local _, h = A.size()
        local avail = h - A.HEADER_H - A.BOTTOM_H
        local y = A.HEADER_H + math.max(0, (avail - f:GetHeight()) / 2)
        if side == "left" then
            A.place(f, "TOPLEFT", A.content, "TOPLEFT", A.MARGIN, -y)
        else
            A.place(f, "TOPRIGHT", A.content, "TOPRIGHT", -A.MARGIN, -y)
        end
        local moved = A.focusSide ~= side
        if moved or not f:IsShown() then
            f:SetAlpha(0)
            A.drift(f, "focus", 1, { dx = side == "left" and -24 or 24, duration = 0.38, delay = 0.08 })
        end
    elseif f:IsShown() then
        A.drift(f, "focus", 0, { dx = A.focusSide == "left" and -20 or 20, away = true, duration = 0.22 })
    end
    A.focusSide = side
    local _, h = A.size()
    St.show(A.content, "doll", A.HEADER_H, h - A.HEADER_H - A.BOTTOM_H, side)
    A.hint:SetText(A.hintText())
end

-- Opening and closing ----------------------------------------------------------------------------------------------

function A.show(mode)
    if not A.frame then return end
    if not A.shown then
        A.layout()
        A.shown = true
        A.arriving = true
        A.tweens["armory:fade"] = nil
        A.frame:Show()
        A.frame:SetAlpha(0)
        A.tween("armory:fade", 0.26, function(p) A.frame:SetAlpha(p) end)
        lift(true)
        A.paintLight()
        A.refreshHeader()
        A.placeClose()
        S.unit = nil
    end
    A.apply(mode)
end

function A.hide()
    if not A.shown then return end
    A.shown = false
    A.drag = nil
    lift(false)
    local cf = charFrame()
    if cf then
        cf:SetAlpha(1)
        if A.sheetStrata then
            cf:SetFrameStrata(A.sheetStrata)
            A.sheetStrata = nil
        end
    end
    if GameTooltip:GetOwner() and A.frame then
        local owner = GameTooltip:GetOwner()
        while owner do
            if owner == A.frame then GameTooltip:Hide() break end
            owner = owner.GetParent and owner:GetParent()
        end
    end
    A.selected, A.focusSide = nil, nil
    if S.unit then S.sheathe() end
    A.tween("armory:fade", 0.16, function(p) A.frame:SetAlpha(1 - p) end, { done = function()
        if not A.shown then
            A.frame:Hide()
            for key in pairs(A.tweens) do A.tweens[key] = nil end
        end
    end })
end

-- What CharacterFrame shows decides the mode; the armory follows it.
function A.sync()
    local cf = charFrame()
    if not (M.running and cf and cf:IsShown()) then return A.hide() end
    local d = doll()
    if d and d:IsShown() then
        return A.show(A.mode == "pet" and hasPet() and "pet" or "doll")
    end
    for _, tab in ipairs(A.TABS) do
        local sub = tab.page and rawget(_G, tab.frame)
        if sub and sub:IsShown() and tabAvailable(tab) then return A.show(tab.key) end
    end
    A.show("page")
end

-- The secure close: a click on Blizzard's own close button (CharacterFrameCloseButton) through a
-- SecureActionButton, so the sheet closes untainted (closing it from addon code runs its OnHide
-- tainted, and that compares the player frame's secret health). It's the sheet's child, so it hides
-- with it; it ignores the sheet's alpha 0, sits over the header's x, and is placed against the
-- screen (never anchored to the armory, which would make the armory protected).
function A.buildClose()
    local cf, blizz = charFrame(), rawget(_G, "CharacterFrameCloseButton")
    if A.secureClose or not (cf and blizz and blizz.Click) then return end
    local ok, b = pcall(CreateFrame, "Button", "WaiArmoryClose", cf, "SecureActionButtonTemplate")
    if not ok or not b then return end
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "click")
    b:SetAttribute("clickbutton", blizz)
    if b.SetIgnoreParentAlpha then b:SetIgnoreParentAlpha(true) end
    b:SetFrameStrata("DIALOG")
    b:SetSize(28, 28)
    b.label = T.label(b, "regular", 20, C.goldSoft)
    b.label:SetPoint("CENTER", 0, 1)
    b.label:SetJustifyH("CENTER")
    b.label:SetText("×")
    b:HookScript("OnEnter", function(self) self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end)
    b:HookScript("OnLeave", function(self) self.label:SetTextColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3]) end)
    A.secureClose = b
end

function A.placeClose()
    local b, x = A.secureClose, A.header and A.header.close
    if not (b and x) or InCombatLockdown() then return end
    local cx, cy = x:GetCenter()
    if not (cx and cy) then return end
    b:ClearAllPoints()
    b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    -- The plain one stays as the way out only where the secure one couldn't be made.
    x:SetAlpha(0)
    x:EnableMouse(false)
end

function A.closeAll()
    local cf = charFrame()
    if cf and cf:IsShown() then
        if not pcall(HideUIPanel, cf) then cf:Hide() end
    end
    A.hide()
end

function A.openGear(slot)
    local G = ns.gear
    if not (G and G.openFromAnywhere) then return end
    local key = slot and G.PAIR and G.PAIR[slot] or slot
    if key and not (G.SLOT_ID and G.SLOT_ID[key]) then key = nil end
    G.openFromAnywhere("bis", key)
    local win = rawget(_G, "WaiGear")
    if win and win:IsShown() then
        if not lifted[win] and A.shown then lift(true) end
        win:Raise()
    end
end

-- Another panel opening (a vendor, the spell book) closes the armory, a frame later so Blizzard's
-- panel code finishes first. The dressing room (ctrl-click) is lifted over it instead.
-- Another panel opening while the armory is up (the spell book, a vendor, the dressing room) goes
-- over it, back to its own strata when the armory closes. Closing the sheet for it from here would
-- run Blizzard's close tainted.
local function otherPanel(frame)
    if not A.shown or frame == nil or frame == charFrame() then return end
    liftOne(frame, true)
end

-- Refreshing ------------------------------------------------------------------------------------------------------

local pending = {}
local function soon(key, fn)
    if pending[key] then return end
    pending[key] = true
    C_Timer.After(0.05, guard(function()
        pending[key] = nil
        if A.shown then fn() end
    end))
end
A.soon = soon

local function restats()
    if A.mode == "doll" or A.mode == "pet" then St.refresh(A.mode) end
end

function M:Initialize()
    local cf = charFrame()
    if not cf then return end
    A.build()
    E.mover(A.frame, "Armory", "Character armory", { "TOP", "TOP", 0, -70 })
    cf:HookScript("OnShow", guard(A.sync))
    cf:HookScript("OnHide", guard(A.sync))
    -- Switching pages hides the old one before showing the new: follow a frame later, once both
    -- are done (the sheet itself is followed at once, so it never shows for a frame).
    local queued
    local function later()
        if queued then return end
        queued = true
        C_Timer.After(0, guard(function()
            queued = nil
            A.sync()
        end))
    end
    for _, name in ipairs({ "PaperDollFrame", "ReputationFrame", "SkillsFrame", "PVPRankFrame", "TokenFrame", "StatisticsFrame" }) do
        local sub = rawget(_G, name)
        if sub and sub.HookScript then
            sub:HookScript("OnShow", later)
            sub:HookScript("OnHide", later)
        end
    end
    if type(rawget(_G, "UpdateUIPanelPositions")) == "function" then hooksecurefunc("UpdateUIPanelPositions", guard(A.placePage)) end
    if type(rawget(_G, "ShowUIPanel")) == "function" then hooksecurefunc("ShowUIPanel", guard(otherPanel)) end
    A.buildClose()
    E.on("PLAYER_REGEN_ENABLED", function() if A.shown then A.placeClose() end end)
    E.on("PLAYER_ENTERING_WORLD", function() A.layout() A.placeClose() end)
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "ITEM_LOCK_CHANGED", "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_DELAYED" }) do
        E.on(event, function() soon("slots", function() if A.mode == "doll" then P.refresh() end end) end)
    end
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "UNIT_MODEL_CHANGED" }) do
        E.on(event, function(_, unit)
            if unit and unit ~= "player" and unit ~= "pet" then return end
            soon("model", function() if A.mode ~= "page" then S.refresh() end end)
        end)
    end
    for _, event in ipairs({ "UNIT_STATS", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_RESISTANCES", "UNIT_DAMAGE",
        "UNIT_RANGEDDAMAGE", "UNIT_ATTACK_SPEED", "UNIT_DEFENSE", "COMBAT_RATING_UPDATE", "PLAYER_DAMAGE_DONE_MODS",
        "PLAYER_EQUIPMENT_CHANGED", "UNIT_PET_EXPERIENCE", "UNIT_HAPPINESS", "UNIT_LEVEL" }) do
        E.on(event, function() soon("stats", restats) end)
    end
    for _, event in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_GUILD_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "CHARACTER_POINTS_CHANGED" }) do
        E.on(event, function() soon("header", A.refreshHeader) end)
    end
    E.on("UNIT_PET", function(_, unit)
        if unit ~= "player" then return end
        soon("pet", function()
            S.refresh()
            if A.mode == "pet" and not hasPet() then A.apply("doll") end
            A.refreshTabs()
        end)
    end)
    for _, event in ipairs({ "UPDATE_FACTION", "QUEST_LOG_UPDATE" }) do
        E.on(event, function() soon("rep", function() A.pages.refresh("rep") end) end)
    end
    for _, event in ipairs({ "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL" }) do
        E.on(event, function() soon("skills", function() A.pages.refresh("skills") end) end)
    end
    for _, event in ipairs({ "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "PLAYER_PVP_KILLS_CHANGED", "PLAYER_PVP_RANK_CHANGED", "HONOR_XP_UPDATE" }) do
        E.on(event, function() soon("honor", function() A.pages.refresh("honor") end) end)
    end
    for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do E.on(event, function() soon("layout", A.layout) end) end
    if ns.gear and ns.gear.onChange then
        ns.gear.onChange(function()
            if not (A.shown and A.mode == "doll") then return end
            P.computeBest()
            P.refresh()
        end)
    end
end

function M:Update()
    if not A.frame then return end
    A.paintLight()
    if A.shown then A.apply(A.mode) end
end
