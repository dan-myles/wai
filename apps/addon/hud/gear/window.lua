-- The gear window: wai's own levelling best-in-slot browser (/wai gear, the Gear key, the micro menu,
-- the character sheet's button). What FLBiS offers, built wai's way: your gear against the best you
-- can get now and a few levels on, per-slot lists by where the gear comes from, dungeons by boss,
-- quest rewards by zone, crafted gear by profession, and a wishlist.
--
-- This file: the window's chrome (header with the plan controls, tabs, footer), its state and the
-- pieces every tab draws with (item rows, nav rows, section headers, the scrolling list, chips).
-- views.lua fills each tab; tracker.lua is the wishlist on screen. It only reads and shows: nothing
-- here equips, buys, rolls or picks a reward. Clicks do what they do on any item: shift links it,
-- ctrl tries it on, alt asks wai about it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local G = ns.gear
local M = G.module
local guard = ns.core.guard
local plain = G.plain

local W = { tab = "bis", slot = "Head" }
G.win = W
local buildGrip -- the resize grip, defined with the scale code at the end

local WIDTH, HEIGHT = 1010, 660
local HEADER, TABS, FOOTER, PAD = 64, 34, 30, 14
W.BODY_TOP = HEADER + TABS + 6
W.BODY_H = HEIGHT - W.BODY_TOP - FOOTER - 4
W.WIDTH, W.HEIGHT, W.PAD = WIDTH, HEIGHT, PAD
local GEAR_MEDIA = "Interface\\AddOns\\wai\\hud\\gear\\media\\"
W.STAR, W.STARLINE, W.CHECK, W.HIDE = GEAR_MEDIA .. "star.tga", GEAR_MEDIA .. "starline.tga", GEAR_MEDIA .. "check.tga", GEAR_MEDIA .. "hide.tga"
W.CHEVRON, W.CHEVRON_LEFT, W.CHEVRON_DOWN = GEAR_MEDIA .. "chevron.tga", GEAR_MEDIA .. "chevronleft.tga", GEAR_MEDIA .. "chevrondown.tga"

-- Colours -------------------------------------------------------------------------------------------------------

local QUALITY = { [0] = "9D9D9D", [1] = "FFFFFF", [2] = "1EFF00", [3] = "0070DD", [4] = "A335EE", [5] = "FF8000" }
function W.qualityHex(q) return QUALITY[q or 1] or "FFFFFF" end
function W.quality(q) return T.hex(W.qualityHex(q)) end
local WASH, PICK = T.alpha(C.gold, 0.06), T.alpha(C.gold, 0.1)

local function paint(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
W.paint = paint

-- Items: links, icons, clicks ---------------------------------------------------------------------------------------

function W.icon(id)
    local fn = C_Item and C_Item.GetItemIconByID or GetItemIcon
    local ok, icon = pcall(fn or function() end, id)
    icon = ok and plain(icon)
    if icon then return icon end
    local ok2, _, _, _, _, tex = pcall(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, id)
    return ok2 and plain(tex) or 134400 -- the question mark
end

-- A real link when the client has the item, else one built from the catalogue (the client fills it in).
function W.link(id)
    local full = C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok, _, link = pcall(full, id)
    link = ok and plain(link)
    if type(link) == "string" then return link end
    local r = G.item(id)
    return ("|cff%s|Hitem:%d::::::::::::|h[%s]|h|r"):format(W.qualityHex(r and r.quality):lower(), id, r and r.name or ("item " .. id))
end

function W.tooltip(owner, id)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(id)
    else
        GameTooltip:SetHyperlink("item:" .. id)
    end
    GameTooltip:Show()
end

-- Shift links in chat, ctrl tries it on, alt asks wai: what an item does anywhere in the game.
-- Returns true when a modifier handled it.
function W.modifiedClick(id)
    local link = W.link(id)
    if IsAltKeyDown and IsAltKeyDown() and ns.core.askAbout then
        ns.core.askAbout(link)
        return true
    end
    if HandleModifiedItemClick and HandleModifiedItemClick(link) then return true end
    if IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then return ChatEdit_InsertLink(link) and true or true end
    if IsControlKeyDown and IsControlKeyDown() and DressUpItemLink then
        DressUpItemLink(link)
        return true
    end
    return false
end

-- How much better: "+12%"; "×3.4" once it's more than three times what's worn (a percent that big
-- only says the worn piece is weak); "+3.4" for an empty slot; "-2%" for worse; "Worn". Blue when it
-- can only be worn a few levels on.
function W.gainText(r)
    if r.worn then return "Worn", C.goldSoft end
    local up = r.later and C.rare or C.uncommon
    if r.gain > 0.01 then
        if r.pct then
            if r.pct > 200 then
                local base = r.score - r.gain
                local times = base > 0 and r.score / base or 0
                return times >= 10 and ("×%d"):format(math.floor(times + 0.5)) or ("×%.1f"):format(times), up
            end
            local n = math.floor(r.pct + 0.5)
            return n >= 1 and ("+%d%%"):format(n) or "+<1%", up
        end
        return ("+%.1f"):format(r.gain), up
    end
    if r.pct then return ("-%d%%"):format(math.floor(math.abs(r.pct) + 0.5)), C.subtle end
    return ("%.1f"):format(r.gain), C.subtle
end

local OWNED = { worn = "Worn", bags = "In bags", bank = "In bank" }

-- Scores read best with a decimal while they're small (low levels).
function W.scoreText(score)
    score = score or 0
    return score < 100 and ("%.1f"):format(score) or ("%.0f"):format(score)
end

-- An item link's quality: the client's (Forever's links colour by |cnIQ2: tags, not hex), else the
-- link's own hex colour, else the catalogue's.
local HEX_QUALITY = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5 }
function W.linkQuality(link)
    if type(link) ~= "string" then return 1 end
    local info = G.itemInfo(link)
    if info and type(info.quality) == "number" then return info.quality end
    local tag = tonumber(link:match("|cnIQ(%d):"))
    if tag then return tag end
    local hex = link:match("|cff(%x%x%x%x%x%x)")
    if hex and HEX_QUALITY[hex:lower()] then return HEX_QUALITY[hex:lower()] end
    local rec = G.item(tonumber(link:match("item:(%d+)")))
    return rec and rec.quality or 1
end

-- Shared widgets --------------------------------------------------------------------------------------------------------

-- A small glyph button (star, hide): muted, gold on hover.
function W.glyph(parent, size, texture, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size + 8, size + 8)
    b.tex = b:CreateTexture(nil, "OVERLAY")
    b.tex:SetTexture(texture)
    b.tex:SetSize(size, size)
    b.tex:SetPoint("CENTER")
    b.color = C.subtle
    function b:Tint(c)
        self.color = c
        self.tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    end
    b:Tint(C.subtle)
    b:SetScript("OnEnter", function(self)
        self.tex:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
        if self.tip then T.tooltip(self, self.tip, self.tipLine) end
    end)
    b:SetScript("OnLeave", function(self)
        self:Tint(self.color)
        GameTooltip:Hide()
    end)
    b.tip = tip
    return b
end

-- A section label: goldDim caps, a faded line running right, an optional count at the end.
function W.section(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(24)
    f.label = E.text(f, "display", 10, C.goldDim)
    f.label:SetPoint("BOTTOMLEFT", 2, 6)
    f.count = E.text(f, "regular", 10, C.subtle)
    f.count:SetPoint("BOTTOMRIGHT", -2, 6)
    f.count:SetJustifyH("RIGHT")
    f.line = T.fadedLine(f, T.alpha(C.goldDim, 0.55))
    f.line:SetPoint("LEFT", f.label, "RIGHT", 8, 0)
    f.line:SetPoint("RIGHT", f.count, "LEFT", -8, 0)
    function f:Set(text, count)
        self.label:SetText(text:upper())
        self.count:SetText(count or "")
    end
    return f
end

-- A switch drawn like the character sheet's pieces, never a pill: a small square (an icon in its
-- hairline, or a check box) and plain text. On: the icon in full colour in a goldSoft hairline (or a
-- gold tick), the text gold. Off: the icon greyed and dim, a quiet hairline, muted text.
-- opts: { icon = texture (else a check box), tip, get, set }.
function W.switch(parent, text, opts)
    local b = CreateFrame("Button", nil, parent)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(opts.icon and 18 or 14, opts.icon and 18 or 14)
    box:SetPoint("LEFT", 0, 0)
    b.border = E.border(box, C.line, C.inset)
    b.mark = box:CreateTexture(nil, "ARTWORK")
    if opts.icon then
        b.mark:SetTexture(opts.icon)
        b.mark:SetPoint("TOPLEFT", 1, -1)
        b.mark:SetPoint("BOTTOMRIGHT", -1, 1)
        if type(opts.icon) == "string" and opts.icon:find("Icons") then b.mark:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
        E.depth(box, 1, 2, 0.4)
    else
        b.mark:SetTexture(W.CHECK)
        b.mark:SetSize(12, 12)
        b.mark:SetPoint("CENTER")
    end
    b.label = T.label(b, "regular", 11, C.muted)
    b.label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    b.label:SetText(text)
    b:SetSize(box:GetWidth() + 6 + math.ceil(b.label:GetStringWidth()) + 4, 20)
    function b:Refresh()
        local on = opts.get() and true or false
        local hover = self:IsMouseOver()
        self.border:SetBorder(on and C.goldSoft or (hover and C.goldDim or C.line))
        if opts.icon then
            self.mark:SetDesaturated(not on)
            self.mark:SetAlpha(on and 1 or 0.4)
        else
            self.mark:SetShown(on)
            self.mark:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
        end
        paint(self.label, on and C.gold or (hover and C.text or C.muted))
    end
    b:SetScript("OnClick", guard(function()
        opts.set(not opts.get())
        b:Refresh()
    end))
    b:SetScript("OnEnter", function(self)
        self:Refresh()
        if opts.tip then T.tooltip(self, text, opts.tip) end
    end)
    b:SetScript("OnLeave", function(self)
        self:Refresh()
        GameTooltip:Hide()
    end)
    b:Refresh()
    return b
end

-- The game's own art for each source: the quest "!", a skull for dungeons, a dragon for raids, a map
-- for the world, an anvil for crafting, a coin for vendors, a PvP banner.
W.SOURCE_ICON = {
    quest = "Interface\\GossipFrame\\AvailableQuestIcon",
    dungeon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    raid = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
    world = "Interface\\Icons\\INV_Misc_Map_01",
    crafted = "Interface\\Icons\\Trade_BlackSmithing",
    vendor = "Interface\\Icons\\INV_Misc_Coin_01",
    pvp = "Interface\\Icons\\INV_BannerPVP_02",
}

-- A compact picker: an outline button with the current value and a chevron, opening a slate list.
local openMenu
function W.closeMenu()
    if openMenu then openMenu:Hide() end
    openMenu = nil
end
-- options: { { value, text[, short] } } (short: what the button shows); label(v) overrides it.
function W.picker(parent, width, options, get, set, label)
    local b = T.button(parent, "outline", " ", { width = width, height = 26, size = 11, radius = 3 })
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetPoint("RIGHT", -22, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetTexture(W.CHEVRON_DOWN)
    b.icon:SetSize(9, 9)
    b.icon:SetPoint("RIGHT", -9, 0)
    local function opts() return type(options) == "function" and options() or options end
    function b:Refresh()
        local v = get()
        for _, o in ipairs(opts()) do
            if o[1] == v then self.label:SetText(label and label(v, o) or o[3] or o[2]) end
        end
        self.Paint(self:IsMouseOver())
    end
    b:SetScript("OnClick", guard(function()
        if openMenu and openMenu.owner == b then return W.closeMenu() end
        W.closeMenu()
        local list = CreateFrame("Frame", nil, b)
        list.owner = b
        list:SetFrameStrata("FULLSCREEN_DIALOG")
        local o = opts()
        local w = math.max(width, 160)
        list:SetSize(w, #o * 24 + 8)
        list:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -4)
        E.shadow(list)
        E.border(list, C.lineStrong, C.panel)
        local current = get()
        for i, opt in ipairs(o) do
            local item = CreateFrame("Button", nil, list)
            item:SetHeight(24)
            item:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 24)
            item:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 24)
            item.bg = E.border(item, C.clear, opt[1] == current and T.alpha(C.gold, 0.08) or C.clear)
            local t = T.label(item, "regular", 12, opt[1] == current and C.gold or C.text)
            t:SetPoint("LEFT", 10, 0)
            t:SetText(opt[2])
            item:SetScript("OnEnter", function() paint(t, C.gold) end)
            item:SetScript("OnLeave", function() paint(t, opt[1] == current and C.gold or C.text) end)
            item:SetScript("OnClick", guard(function()
                W.closeMenu()
                set(opt[1])
                b:Refresh()
            end))
        end
        openMenu = list
    end))
    b:HookScript("OnLeave", function(self) self:Refresh() end)
    b:Refresh()
    return b
end

-- A scrolling list of fixed-height rows drawn from a pool. entries: any values; draw(row, entry)
-- fills a row (built once by make(row)). Wheel scrolls three rows; a slim gold thumb shows where you are.
function W.list(parent, width, height, rowHeight, make, draw)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    f:EnableMouseWheel(true)
    f:SetClipsChildren(true)
    f.rows, f.entries, f.offset = {}, {}, 0
    f.visible = math.floor(height / rowHeight)
    for i = 1, f.visible do
        local row = CreateFrame("Button", nil, f)
        row:SetSize(width - 10, rowHeight)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        make(row)
        row:Hide()
        f.rows[i] = row
    end
    local track = T.solid(f, "ARTWORK", T.alpha(C.line, 0.7))
    track:SetWidth(2)
    track:SetPoint("TOPRIGHT", -2, 0)
    track:SetPoint("BOTTOMRIGHT", -2, 0)
    local thumb = T.solid(f, "OVERLAY", C.goldDim)
    thumb:SetWidth(2)
    f.track, f.thumb = track, thumb
    f.empty = E.text(f, "regular", 13, C.muted)
    f.empty:SetPoint("TOP", 0, -60)
    f.empty:SetJustifyH("CENTER")
    f.empty:SetWordWrap(true)
    f.empty:SetWidth(width - 80)
    f.emptyHint = E.text(f, "regular", 11, C.subtle)
    f.emptyHint:SetPoint("TOP", f.empty, "BOTTOM", 0, -6)
    f.emptyHint:SetJustifyH("CENTER")
    f.emptyHint:SetWordWrap(true)
    f.emptyHint:SetWidth(width - 80)
    function f:Draw()
        local n = #self.entries
        self.offset = math.max(0, math.min(self.offset, n - self.visible))
        for i, row in ipairs(self.rows) do
            local e = self.entries[self.offset + i]
            row.entry = e
            row:SetShown(e ~= nil)
            if e ~= nil then draw(row, e) end
        end
        local scroll = n > self.visible
        track:SetShown(scroll)
        thumb:SetShown(scroll)
        if scroll then
            local h = math.max(24, height * self.visible / n)
            thumb:SetHeight(h)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", -2, -(height - h) * self.offset / (n - self.visible))
        end
        local none = n == 0 and self.emptyText
        self.empty:SetShown(none and true or false)
        self.emptyHint:SetShown(none and true or false)
        if none then
            self.empty:SetText(self.emptyText)
            self.emptyHint:SetText(self.emptyHintText or "")
        end
    end
    function f:SetEntries(entries, keep, empty, hint)
        self.entries = entries
        self.emptyText, self.emptyHintText = empty, hint
        if not keep then self.offset = 0 end
        self:Draw()
    end
    function f:ScrollTo(index)
        if index <= self.offset or index > self.offset + self.visible then self.offset = index - 1 end
        self:Draw()
    end
    f:SetScript("OnMouseWheel", guard(function(self, delta)
        self.offset = self.offset - delta * 3
        self:Draw()
    end))
    return f
end

-- Item rows ----------------------------------------------------------------------------------------------------------
-- One look everywhere: rank, the icon in its quality hairline, the name in its quality colour over a
-- muted line (where it comes from), then the level it needs, its score, the gain over what you wear,
-- whether you own it, and the wishlist star. Section headers share the pool.

local ROW = 38
W.ROW = ROW

function W.makeRow(row)
    row.wash = T.solid(row, "BACKGROUND", C.clear)
    row.wash:SetAllPoints()
    row.edge = T.solid(row, "ARTWORK", C.goldSoft)
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT", 0, -3)
    row.edge:SetPoint("BOTTOMLEFT", 0, 3)
    row.rule = T.solid(row, "BORDER", T.alpha(C.line, 0.6))
    row.rule:SetHeight(T.px())
    row.rule:SetPoint("BOTTOMLEFT", 8, 0)
    row.rule:SetPoint("BOTTOMRIGHT", -8, 0)
    row.rank = E.text(row, "display", 10, C.subtle)
    row.rank:SetPoint("LEFT", 6, 0)
    row.rank:SetWidth(20)
    row.rank:SetJustifyH("RIGHT")
    row.iconFrame = CreateFrame("Frame", nil, row)
    row.iconFrame:SetSize(28, 28)
    row.iconFrame:SetPoint("LEFT", 32, 0)
    row.iconBorder = E.border(row.iconFrame, C.line, C.inset)
    row.icon = row.iconFrame:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", 1, -1)
    row.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    E.depth(row.iconFrame, 1, 3, 0.4)
    row.star = W.glyph(row, 14, W.STARLINE, "Wishlist")
    row.star:SetPoint("RIGHT", -6, 0)
    row.gain = E.text(row, "display", 12, C.uncommon)
    row.gain:SetPoint("RIGHT", row.star, "LEFT", -8, 0)
    row.gain:SetWidth(52)
    row.gain:SetJustifyH("RIGHT")
    row.score = E.text(row, "regular", 11, C.muted)
    row.score:SetPoint("RIGHT", row.gain, "LEFT", -6, 0)
    row.score:SetWidth(40)
    row.score:SetJustifyH("RIGHT")
    row.level = E.text(row, "regular", 11, C.muted)
    row.level:SetPoint("RIGHT", row.score, "LEFT", -6, 0)
    row.level:SetWidth(42)
    row.level:SetJustifyH("RIGHT")
    row.owned = E.text(row, "medium", 10, C.uncommon)
    row.owned:SetPoint("RIGHT", row.level, "LEFT", -8, 0)
    row.owned:SetJustifyH("RIGHT")
    row.nameText = E.text(row, "regular", 12, C.text)
    row.nameText:SetPoint("TOPLEFT", row.iconFrame, "TOPRIGHT", 10, -1)
    row.nameText:SetPoint("RIGHT", row.owned, "LEFT", -8, 0)
    row.sub = E.text(row, "regular", 10, C.muted)
    row.sub:SetPoint("BOTTOMLEFT", row.iconFrame, "BOTTOMRIGHT", 10, 1)
    row.sub:SetPoint("RIGHT", row.owned, "LEFT", -8, 0)
    -- Section header parts.
    row.head = E.text(row, "display", 10, C.goldDim)
    row.head:SetPoint("BOTTOMLEFT", 8, 8)
    row.headCount = E.text(row, "regular", 10, C.subtle)
    row.headCount:SetPoint("BOTTOMRIGHT", -12, 8)
    row.headCount:SetJustifyH("RIGHT")
    row.headLine = T.fadedLine(row, T.alpha(C.goldDim, 0.55))
    row.headLine:SetPoint("LEFT", row.head, "RIGHT", 8, 0)
    row.headLine:SetPoint("RIGHT", row.headCount, "LEFT", -8, 0)
    row.headSub = E.text(row, "regular", 10, C.subtle)
    row.headSub:SetPoint("TOPLEFT", 8, -4)

    row.star:SetScript("OnClick", guard(function()
        local e = row.entry
        if not (e and e.r) then return end
        G.wish(e.r.rec.id)
        W.refresh()
    end))
    row:SetScript("OnEnter", function(self)
        local e = self.entry
        if e and e.header and e.onClick then
            -- A header that does something (a quest: its giver): gold, with a line saying what.
            paint(self.head, C.gold)
            if e.tip then T.tooltip(self, e.header, e.tip) end
            return
        end
        if not (e and e.r) then return end
        if not e.selected then self.wash:SetVertexColor(WASH[1], WASH[2], WASH[3], WASH[4]) end
        W.tooltip(self, e.r.rec.id)
    end)
    row:SetScript("OnLeave", function(self)
        local e = self.entry
        if e and e.header then paint(self.head, e.color or C.goldDim) end
        if e and e.r and not e.selected then self.wash:SetVertexColor(0, 0, 0, 0) end
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", guard(function(self, button)
        local e = self.entry
        if e and e.header and e.onClick and button == "LeftButton" then return e.onClick(e) end
        if not (e and e.r) then return end
        if button == "RightButton" then
            G.hide(e.r.rec.id)
            return W.refresh()
        end
        if W.modifiedClick(e.r.rec.id) then return end
        if e.onClick then e.onClick(e) end
    end))
end

local function showItemParts(row, on)
    for _, k in ipairs({ "rank", "iconFrame", "star", "gain", "score", "level", "owned", "nameText", "sub", "rule" }) do row[k]:SetShown(on) end
    for _, k in ipairs({ "head", "headCount", "headLine", "headSub" }) do row[k]:SetShown(not on) end
end

-- entry: { header = text, count, sub, color, keepCase, onClick, tip } or { r = rating, rank, sub, selected, dim, onClick }.
function W.drawRow(row, e)
    row.edge:Hide()
    if e.header then
        showItemParts(row, false)
        row.wash:SetVertexColor(0, 0, 0, 0)
        -- Source and boss labels are caps; quest names keep their case (they read as titles).
        row.head:SetText(e.keepCase and e.header or e.header:upper())
        row.headCount:SetText(e.count or "")
        row.headSub:SetText(e.sub or "")
        paint(row.head, e.color or C.goldDim)
        return
    end
    showItemParts(row, true)
    row.headSub:Hide()
    local r, rec = e.r, e.r.rec
    row.rank:SetText(e.rank and tostring(e.rank) or "")
    row.icon:SetTexture(W.icon(rec.id))
    row.icon:SetDesaturated(e.dim and true or false)
    local q = W.quality(rec.quality)
    row.iconBorder:SetBorder(T.alpha(q, 0.85))
    row.nameText:SetText(rec.name)
    paint(row.nameText, e.dim and C.subtle or q)
    row.sub:SetText(e.sub or G.sourceText(rec.sources[1], true))
    row.level:SetText(r.need and ("Lv " .. r.need) or "")
    paint(row.level, r.later and C.rare or C.subtle)
    row.score:SetText(W.scoreText(r.score))
    local text, color = W.gainText(r)
    row.gain:SetText(text)
    paint(row.gain, color)
    local owned = G.owned(rec.id)
    row.owned:SetText(owned and not r.worn and OWNED[owned] or "")
    paint(row.owned, owned == "bank" and C.goldSoft or C.uncommon)
    local wished = G.wished(rec.id)
    row.star.tex:SetTexture(wished and W.STAR or W.STARLINE)
    row.star:Tint(wished and C.gold or C.subtle)
    row.star.tip = wished and "On your wishlist" or "Add to your wishlist"
    row.star.tipLine = wished and "Click to take it off." or "Starred gear shows in the Wishlist tab, on screen if you like, and in tooltips."
    if G.hidden(rec.id) then
        row.sub:SetText("Hidden · right-click to show it again")
        paint(row.nameText, C.subtle)
    end
    if e.selected then
        row.wash:SetVertexColor(PICK[1], PICK[2], PICK[3], PICK[4])
        row.edge:Show()
    else
        row.wash:SetVertexColor(0, 0, 0, 0)
    end
end

-- Nav rows (left panes) ----------------------------------------------------------------------------------------------
-- A name in Friz, a muted line under it, a right-aligned note and an optional count chip; the open
-- one gold on a wash with a 2px bar on its left edge, like the settings window's nav.

function W.makeNav(row)
    row.wash = T.solid(row, "BACKGROUND", C.clear)
    row.wash:SetAllPoints()
    row.edge = T.solid(row, "ARTWORK", C.goldSoft)
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT", 0, -3)
    row.edge:SetPoint("BOTTOMLEFT", 0, 3)
    row.label = E.text(row, "display", 12, C.text)
    row.label:SetPoint("TOPLEFT", 12, -6)
    row.label:SetPoint("RIGHT", -64, 0)
    row.sub = E.text(row, "regular", 10, C.subtle)
    row.sub:SetPoint("BOTTOMLEFT", 12, 6)
    row.sub:SetPoint("RIGHT", -64, 0)
    row.note = E.text(row, "regular", 10, C.muted)
    row.note:SetPoint("TOPRIGHT", -12, -7)
    row.note:SetJustifyH("RIGHT")
    row.count = E.text(row, "display", 10, C.uncommon)
    row.count:SetPoint("BOTTOMRIGHT", -12, 6)
    row.count:SetJustifyH("RIGHT")
    row.head = E.text(row, "display", 10, C.goldDim)
    row.head:SetPoint("BOTTOMLEFT", 10, 6)
    row:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e or e.header or e.selected then return end
        self.wash:SetVertexColor(1, 1, 1, 0.035)
        paint(self.label, C.text)
    end)
    row:SetScript("OnLeave", function(self)
        local e = self.entry
        if not e or e.header or e.selected then return end
        self.wash:SetVertexColor(0, 0, 0, 0)
        paint(self.label, e.dim and C.muted or C.text)
    end)
    row:SetScript("OnClick", guard(function(self)
        local e = self.entry
        if e and not e.header and e.onClick then e.onClick(e) end
    end))
end

-- entry: { header } or { label, sub, note, count, selected, dim, onClick }.
function W.drawNav(row, e)
    local header = e.header ~= nil
    row.head:SetShown(header)
    for _, k in ipairs({ "label", "sub", "note", "count" }) do row[k]:SetShown(not header) end
    if header then
        -- Source and boss labels are caps; quest names keep their case (they read as titles).
        row.head:SetText(e.keepCase and e.header or e.header:upper())
        row.wash:SetVertexColor(0, 0, 0, 0)
        row.edge:Hide()
        return
    end
    row.label:SetText(e.label or "")
    row.sub:SetText(e.sub or "")
    row.note:SetText(e.note or "")
    row.count:SetText(e.count or "")
    paint(row.count, e.countColor or C.uncommon)
    paint(row.label, e.selected and C.gold or (e.dim and C.muted or C.text))
    row.edge:SetShown(e.selected and true or false)
    if e.selected then
        row.wash:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.07)
    else
        row.wash:SetVertexColor(0, 0, 0, 0)
    end
end

-- Tabs ----------------------------------------------------------------------------------------------------------------

W.TABS = {
    { key = "bis", label = "Best in slot" },
    { key = "dungeons", label = "Dungeons" },
    { key = "quests", label = "Quests" },
    { key = "crafting", label = "Crafting" },
    { key = "wishlist", label = "Wishlist" },
}
W.views = {}

local function paintTab(b)
    local on = W.tab == b.key
    b.wash:SetShown(on)
    b.bar:SetShown(on)
    paint(b.label, on and C.gold or (b:IsMouseOver() and C.text or C.muted))
end

function W.setTab(key)
    W.closeMenu()
    W.tab = key
    for _, b in ipairs(W.tabButtons) do paintTab(b) end
    for k, v in pairs(W.views) do v.frame:SetShown(k == key) end
    T.fadeIn(W.views[key].frame, 0.14)
    W.refresh()
end

local function buildTabs(frame)
    W.tabButtons = {}
    local x = PAD + 4
    for _, tab in ipairs(W.TABS) do
        local b = CreateFrame("Button", nil, frame)
        b.key = tab.key
        b.label = E.text(b, "display", 12, C.muted)
        b.label:SetPoint("CENTER", 0, 1)
        b.label:SetJustifyH("CENTER")
        b.label:SetText(tab.label)
        b:SetSize(math.ceil(b.label:GetStringWidth()) + 30, TABS - 4)
        b:SetPoint("TOPLEFT", x, -HEADER)
        x = x + b:GetWidth() + 2
        b.wash = T.solid(b, "BACKGROUND", T.alpha(C.gold, 0.07))
        b.wash:SetAllPoints()
        b.bar = T.solid(b, "ARTWORK", C.goldSoft)
        b.bar:SetHeight(2)
        b.bar:SetPoint("BOTTOMLEFT")
        b.bar:SetPoint("BOTTOMRIGHT")
        b.badge = E.text(b, "display", 9, C.ink)
        b:SetScript("OnClick", guard(function() W.setTab(tab.key) end))
        b:SetScript("OnEnter", function(self) paintTab(self) end)
        b:SetScript("OnLeave", function(self) paintTab(self) end)
        W.tabButtons[#W.tabButtons + 1] = b
        paintTab(b)
    end
    local rule = T.solid(frame, "ARTWORK", T.alpha(C.line, 0.9))
    rule:SetHeight(T.px())
    rule:SetPoint("TOPLEFT", PAD, -(HEADER + TABS - 4))
    rule:SetPoint("TOPRIGHT", -PAD, -(HEADER + TABS - 4))
end

-- The tab labels with live counts ("Wishlist 3").
local function labelTabs()
    for _, b in ipairs(W.tabButtons or {}) do
        if b.key == "wishlist" then
            local n = #G.wishlist()
            b.label:SetText(n > 0 and ("Wishlist  |cffc9a24b" .. n .. "|r") or "Wishlist")
        end
    end
end

-- The plan ---------------------------------------------------------------------------------------------------------------
-- The level the window plans for (default: yours) is the window's own; the spec, the look-ahead and the
-- source switches are the gear part's options, so marks and tooltips follow them too.

function W.planLevel() return W.level or G.level() end

function W.context()
    return G.context({ level = W.planLevel() })
end

local function specOptions()
    local class = G.class()
    local out = { { "auto", "From talents" } }
    for _, s in ipairs(G.SPECS[class or ""] or {}) do out[#out + 1] = { s, G.SPEC_LABEL[s] or s } end
    return out
end

local function buildHeader(frame)
    local class = G.class()
    local portrait = T.portrait(frame, 40, function(tex)
        local coords = CLASS_ICON_TCOORDS and class and CLASS_ICON_TCOORDS[class]
        if coords then
            tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
            tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        else
            T.waiIcon(tex)
        end
    end)
    portrait:SetPoint("TOPLEFT", PAD + 2, -12)
    local title = E.text(frame, "display", 17, C.gold)
    title:SetPoint("TOPLEFT", portrait, "TOPRIGHT", 12, -2)
    title:SetText("Gear")
    W.subtitle = E.text(frame, "regular", 12, C.muted)
    W.subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)

    local close = T.button(frame, "ghost", nil, { width = 26, height = 26, radius = 13, onClick = function() frame:Hide() end })
    close:SetPoint("TOPRIGHT", -12, -18)
    close.label = T.label(close, "regular", 16, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)

    local settings = W.glyph(frame, 16, T.GEAR, "Gear settings")
    settings.tipLine = "Sources, look-ahead, marks and the wishlist: /wai > Interface > Gear."
    settings:SetPoint("RIGHT", close, "LEFT", -4, 0)
    settings:Tint(C.goldSoft)
    settings:SetScript("OnClick", guard(function() ns.settings.open("ui:gear") end))

    W.search = E.searchBox(frame, "Search items", guard(function(text)
        W.query = text ~= "" and text or nil
        W.refresh()
    end))
    W.search:SetSize(180, 26)
    W.search:SetPoint("RIGHT", settings, "LEFT", -8, 0)

    W.ahead = W.picker(frame, 104, {
        { 0, "Don't look ahead", "Ahead: none" }, { 1, "1 level ahead", "Ahead +1" }, { 2, "2 levels ahead", "Ahead +2" },
        { 3, "3 levels ahead", "Ahead +3" }, { 5, "5 levels ahead", "Ahead +5" }, { 10, "10 levels ahead", "Ahead +10" },
    }, function() return M.db.ahead end, function(v) E.set("gear.ahead", v) end)
    W.ahead:HookScript("OnEnter", function(self) T.tooltip(self, "Look ahead", "Also list gear you can wear a few levels from now, marked in blue.") end)
    W.ahead:SetPoint("RIGHT", W.search, "LEFT", -8, 0)

    -- Level stepper: ‹ Level 34 ›; click the number to go back to yours.
    local level = CreateFrame("Frame", nil, frame)
    level:SetSize(118, 26)
    level:SetPoint("RIGHT", W.ahead, "LEFT", -8, 0)
    E.border(level, C.line, C.inset)
    local function step(d)
        W.level = math.max(1, math.min(60, W.planLevel() + d))
        if W.level == G.level() then W.level = nil end
        W.refresh()
    end
    local down = W.glyph(level, 9, W.CHEVRON_LEFT, "A level lower")
    down:SetPoint("LEFT", 2, 0)
    down:SetScript("OnClick", guard(function() step(IsShiftKeyDown and IsShiftKeyDown() and -5 or -1) end))
    local up = W.glyph(level, 9, W.CHEVRON, "A level higher")
    up.tipLine = "Shift-click: five levels. Plan gear for later."
    up:SetPoint("RIGHT", -2, 0)
    up:SetScript("OnClick", guard(function() step(IsShiftKeyDown and IsShiftKeyDown() and 5 or 1) end))
    local num = CreateFrame("Button", nil, level)
    num:SetPoint("LEFT", down, "RIGHT", 0, 0)
    num:SetPoint("RIGHT", up, "LEFT", 0, 0)
    num:SetHeight(24)
    num.text = E.text(num, "display", 12, C.text)
    num.text:SetPoint("CENTER")
    num.text:SetJustifyH("CENTER")
    num:SetScript("OnClick", guard(function()
        W.level = nil
        W.refresh()
    end))
    num:SetScript("OnEnter", function(self) T.tooltip(self, "Planning level", "Gear is scored and listed for this level. Click to go back to yours.") end)
    num:SetScript("OnLeave", function() GameTooltip:Hide() end)
    level:EnableMouseWheel(true)
    level:SetScript("OnMouseWheel", guard(function(_, delta) step(delta) end))
    W.levelText = num.text

    W.spec = W.picker(frame, 168, specOptions, function()
        return class and M.db.specs[class] or "auto"
    end, function(v) if class then E.set("gear.specs." .. class, v) end end, function(v, o)
        if v ~= "auto" then return o[2] end
        local spec = G.spec(class)
        return (G.SPEC_LABEL[spec or ""] or "") .. "  |cff5f6672talents|r"
    end)
    W.spec:HookScript("OnEnter", function(self) T.tooltip(self, "Spec", "What gear is scored for, here and everywhere wai marks gear.") end)
    W.spec:SetPoint("RIGHT", level, "LEFT", -8, 0)

    local sheen = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    sheen:SetTexture(T.SOLID)
    sheen:SetPoint("TOPLEFT", 10, -1)
    sheen:SetPoint("TOPRIGHT", -10, -1)
    sheen:SetHeight(HEADER - 8)
    T.gradient(sheen, "VERTICAL", T.alpha(C.gold, 0), T.alpha(C.gold, 0.07))
end

local function buildFooter(frame)
    local rule = T.fadedLine(frame, T.alpha(C.goldDim, 0.6))
    rule:SetPoint("BOTTOMLEFT", PAD, FOOTER)
    rule:SetPoint("BOTTOMRIGHT", -PAD, FOOTER)
    W.status = E.text(frame, "regular", 11, C.subtle)
    W.status:SetPoint("BOTTOMLEFT", PAD + 4, 10)
    local how = E.text(frame, "regular", 11, C.subtle)
    how:SetPoint("BOTTOMRIGHT", -PAD - 18, 10)
    how:SetJustifyH("RIGHT")
    how:SetText("Shift links  ·  Ctrl tries on  ·  Alt asks wai  ·  Right-click hides")
end

-- The header's live parts: who, what and for which level.
local function refreshHeader()
    local class = G.class()
    local spec = G.spec(class)
    local plan = W.planLevel()
    local who = ("%s %s · level %d"):format(G.SPEC_LABEL[spec or ""] or "", (class or ""):sub(1, 1) .. (class or ""):sub(2):lower(), G.level())
    W.subtitle:SetText(who)
    W.levelText:SetText("Level " .. plan)
    paint(W.levelText, plan ~= G.level() and C.rare or C.text)
    W.spec:Refresh()
    W.ahead:Refresh()
    local n = G.hiddenCount()
    W.status:SetText(("Item data and stat weights: %s%s"):format(G.CATALOG_SOURCE or "Forever Leveling BiS by Thunder", n > 0 and ("  ·  " .. n .. " hidden") or ""))
    labelTabs()
end

-- Drawing ----------------------------------------------------------------------------------------------------------------

function W.refresh()
    if not (W.frame and W.frame:IsShown()) then return end
    W.closeMenu()
    refreshHeader()
    local v = W.views[W.tab]
    if v and v.refresh then v.refresh() end
end

function G.open(tab, slot)
    if not W.frame then return end
    if slot then W.slot = slot end
    if not W.frame:IsShown() then
        W.frame:Show()
        T.fadeIn(W.frame, 0.18)
    end
    W.setTab(tab or W.tab)
end

function G.toggle()
    if not W.frame then return end
    if W.frame:IsShown() then return W.frame:Hide() end
    G.open()
end

-- Opens the window from anywhere: the wai UI must be on (the gear part is one of its parts).
function G.openFromAnywhere(tab, slot)
    if ns.settings and ns.settings.close then ns.settings.close() end
    if not (E.enabled() and M.running and W.frame) then
        return E.print("The gear window is part of the wai UI: turn it on in /wai, then Interface > General.")
    end
    if W.frame:IsShown() and not tab then return W.frame:Hide() end
    G.open(tab, slot)
end

E.tools = E.tools or {}
E.tools.gear = function() G.openFromAnywhere() end
function WaiGearToggle() G.openFromAnywhere() end
BINDING_NAME_WAI_GEAR = "Toggle the gear window"

function G.buildWindow()
    local frame = CreateFrame("Frame", "WaiGear", UIParent)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:SetSize(WIDTH, HEIGHT)
    T.panel(frame, 10)
    W.frame = frame
    buildHeader(frame)
    buildTabs(frame)
    buildFooter(frame)
    buildGrip(frame)
    for _, v in pairs(W.views) do
        v.frame = CreateFrame("Frame", nil, frame)
        v.frame:SetPoint("TOPLEFT", 0, -W.BODY_TOP)
        v.frame:SetSize(WIDTH, W.BODY_H)
        v.frame:Hide()
        v.build(v.frame)
    end
    frame:SetScript("OnHide", guard(function()
        W.closeMenu()
        W.search.edit:ClearFocus()
        GameTooltip:Hide()
    end))
    frame:Hide()
    tinsert(UISpecialFrames, "WaiGear") -- Esc closes it
    E.mover(frame, "Gear", "Gear window", { "CENTER", "CENTER", 0, 20 })
    G.onChange(function()
        W.applyScale()
        W.refresh()
    end)
    E.on("UI_SCALE_CHANGED", function() W.applyScale() end)
    E.on("DISPLAY_SIZE_CHANGED", function() W.applyScale() end)
    W.applyScale()
end

-- The window fits the screen: about 80% of its height (and never wider than it), times the player's
-- own size (gear.scale, which the corner grip sets). Its layout is drawn at 1010x660 and scaled.
function W.fit()
    local h, w = UIParent:GetHeight() or 768, UIParent:GetWidth() or 1024
    return math.min(h * 0.8 / HEIGHT, w * 0.94 / WIDTH)
end

function W.applyScale(size)
    if not W.frame then return end
    local s = W.fit() * (size or M.db.scale or 1)
    W.frame:SetScale(s)
    local mover = E.movers and E.movers.Gear
    if mover then mover:SetSize(WIDTH * s, HEIGHT * s) end
end

-- The corner grip: drag to make the window bigger or smaller (about its centre, where it sits).
function buildGrip(frame)
    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip.dots = {}
    for i, p in ipairs({ { 12, 4 }, { 8, 4 }, { 12, 8 }, { 4, 4 }, { 8, 8 }, { 12, 12 } }) do
        local d = T.dot(grip, 2.5, C.goldDim, "OVERLAY")
        d:SetPoint("BOTTOMLEFT", p[1], p[2])
        grip.dots[i] = d
    end
    local function tint(c) for _, d in ipairs(grip.dots) do d:SetVertexColor(c[1], c[2], c[3]) end end
    grip:SetScript("OnEnter", function(self)
        tint(C.gold)
        T.tooltip(self, "Size", "Drag to make the window bigger or smaller.")
    end)
    grip:SetScript("OnLeave", function() tint(C.goldDim) GameTooltip:Hide() end)
    local drag
    local function cursorX() return (GetCursorPosition()) / (UIParent:GetEffectiveScale() or 1) end
    grip:SetScript("OnMouseDown", guard(function()
        drag = { x = cursorX(), size = M.db.scale or 1, width = WIDTH * frame:GetScale() }
    end))
    grip:SetScript("OnMouseUp", guard(function()
        if not drag then return end
        local size = drag.now or drag.size
        drag = nil
        E.set("gear.scale", math.floor(size * 20 + 0.5) / 20)
        W.applyScale()
    end))
    grip:SetScript("OnUpdate", function()
        if not drag then return end
        local width = math.max(200, drag.width + 2 * (cursorX() - drag.x))
        drag.now = math.max(0.6, math.min(1.3, drag.size * width / drag.width))
        W.applyScale(drag.now)
    end)
    W.grip = grip
end
