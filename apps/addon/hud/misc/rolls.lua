-- Group loot rolls: one wai card per item. The item's icon in its quality hairline (with the gear
-- part's upgrade mark), the name in its quality colour, what binds it and the seconds left, a slim
-- bar draining along the card's foot, and round icon buttons drawn by tools/loot_media.lua: a die
-- for Need, coins for Greed, a sparkle for Disenchant (only where the client offers it), an x for
-- Pass, each with a tooltip saying what it does or why it's off.
--
-- A button calls RollOnLoot only when the player clicks it. The card then shows the pick and fades;
-- bind-on-pickup items wait for the player to confirm Blizzard's popup (UIParent handles
-- CONFIRM_LOOT_ROLL), and their card stays clickable until the client says the roll is in, so
-- cancelling the popup doesn't lose the roll. Who won shows in the feed (feed.lua).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

local WIDTH, HEIGHT, GAP, ICON, BUTTON = 330, 58, 8, 40, 26
local NEED, GREED, DISENCHANT, PASS = 1, 2, 3, 0
local FADE, LINGER = 0.25, 0.45
local holder
local cards = {}

local CHOICES = {
    { key = "need", kind = NEED, title = "Need", hint = "Roll because you'll use it. Need beats every Greed.", color = C.gold },
    { key = "greed", kind = GREED, title = "Greed", hint = "Roll to sell it or keep it. Anyone who needs it wins first.", color = C.gold },
    { key = "disenchant", kind = DISENCHANT, title = "Disenchant", hint = "Roll to have it disenchanted into materials.", color = C.rare },
    { key = "pass", kind = PASS, title = "Pass", hint = "Leave it to the others.", color = C.red },
}
-- What the client says once a roll is in (the player's own, so it closes that card).
local SELF = { "LOOT_ROLL_NEED_SELF", "LOOT_ROLL_GREED_SELF", "LOOT_ROLL_DISENCHANT_SELF", "LOOT_ROLL_PASSED_SELF", "LOOT_ROLL_PASSED_SELF_AUTO" }

local function layout()
    local n = 0
    for _, f in ipairs(cards) do
        if f:IsShown() then
            f:ClearAllPoints()
            f:SetPoint("TOP", holder, "TOP", 0, -n * (HEIGHT + GAP))
            n = n + 1
        end
    end
end

local function close(f)
    f.roll, f.out = nil, nil
    f:Hide()
    layout()
end

-- Starts the card's fade; it closes when done.
local function leave(f, delay)
    if f.out then return end
    f.out = -(delay or 0)
end

-- Seconds of the roll left, or nil if the client won't say.
local function left(f)
    local ms = GetLootRollTimeLeft and GetLootRollTimeLeft(f.roll)
    if type(ms) ~= "number" or issecretvalue(ms) then return nil end
    return ms
end

local function paint(b)
    local c = b.def.color
    if b.chosen then
        b.disc:SetVertexColor(c[1], c[2], c[3], 1)
        b.ring:SetVertexColor(c[1], c[2], c[3], 1)
        b.glyph:SetVertexColor(C.ink[1], C.ink[2], C.ink[3], 1)
        b.halo:SetVertexColor(c[1], c[2], c[3], 0.18)
        return
    end
    b.disc:SetVertexColor(C.inset[1], C.inset[2], C.inset[3], 0.95)
    b.halo:SetVertexColor(c[1], c[2], c[3], b.hot and not b.disabled and 0.14 or 0)
    local ring = b.disabled and C.line or (b.hot and c or C.lineStrong)
    b.ring:SetVertexColor(ring[1], ring[2], ring[3], 1)
    local g = b.disabled and C.subtle or (b.hot and c or C.text)
    b.glyph:SetVertexColor(g[1], g[2], g[3], b.disabled and 0.45 or (b.hot and 1 or 0.85))
end

local function setDisabled(b, off)
    b.disabled = off
    paint(b)
end

local function pick(f, b)
    if not f.roll or f.rolled or b.disabled then return end
    RollOnLoot(f.roll, b.def.kind)
    -- The feed tells the player who beat them only on items they rolled on.
    local link = M.mine and GetLootRollItemLink and GetLootRollItemLink(f.roll)
    if link then M.mine[link] = b.def.kind ~= PASS or nil end
    for _, o in ipairs(f.buttons) do
        o.chosen = o == b
        paint(o)
    end
    -- Bind-on-pickup: the popup may still be cancelled, so wait for the client to confirm.
    if f.bop then return end
    f.rolled = true
    for _, o in ipairs(f.buttons) do
        if o ~= b then setDisabled(o, true) end
    end
    leave(f, LINGER)
end

local function choice(f, def)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(BUTTON, BUTTON)
    b:RegisterForClicks("LeftButtonUp")
    b.def = def
    b.halo = T.dot(b, BUTTON + 8, C.clear, "BACKGROUND")
    b.halo:SetPoint("CENTER")
    b.disc = T.dot(b, BUTTON, C.inset, "BORDER")
    b.disc:SetPoint("CENTER")
    b.ring = b:CreateTexture(nil, "ARTWORK")
    b.ring:SetTexture(T.RING)
    b.ring:SetAllPoints()
    b.glyph = b:CreateTexture(nil, "OVERLAY")
    b.glyph:SetTexture(M.glyphs[def.key])
    b.glyph:SetSize(def.kind == PASS and 11 or 14, def.kind == PASS and 11 or 14)
    b.glyph:SetPoint("CENTER")
    b:SetScript("OnEnter", ns.core.guard(function(self)
        self.hot = true
        paint(self)
        if self.reason then
            T.tooltip(self, def.title, def.hint, self.reason)
        else
            T.tooltip(self, def.title, def.hint)
        end
    end))
    b:SetScript("OnLeave", function(self)
        self.hot = false
        paint(self)
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", ns.core.guard(function(self) pick(f, self) end))
    paint(b)
    return b
end

local function tick(self, elapsed)
    if self.out then
        self.out = self.out + elapsed
        if self.out > 0 then
            self:SetAlpha(math.max(0, 1 - self.out / FADE))
            if self.out >= FADE then return close(self) end
        end
    end
    self.tick = (self.tick or 0) + elapsed
    if self.tick < 0.1 or not self.roll then return end
    self.tick = 0
    local ms = left(self)
    if not ms then return end
    self.bar:SetValue(ms)
    local low = ms < self.total * 0.2
    local c = low and C.red or C.goldSoft
    self.bar:SetStatusBarColor(c[1], c[2], c[3], 1)
    self.time:SetText(("%ds"):format(math.ceil(math.max(ms, 0) / 1000)))
    self.time:SetTextColor((low and C.red or C.muted)[1], (low and C.red or C.muted)[2], (low and C.red or C.muted)[3])
    if ms <= 0 then close(self) end
end

local function card()
    for _, f in ipairs(cards) do
        if not f:IsShown() then return f end
    end
    local f = CreateFrame("Frame", "WaiLootRoll" .. (#cards + 1), UIParent)
    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(true)
    E.panel(f)
    -- A faint lift toward the top, like the tooltips.
    local lift = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    lift:SetTexture(T.SOLID)
    lift:SetPoint("TOPLEFT", T.px(), -T.px())
    lift:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    T.gradient(lift, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.035 })
    f.accent = T.solid(f, "ARTWORK", C.goldSoft)
    f.accent:SetWidth(2)
    f.accent:SetPoint("TOPLEFT", T.px(), -T.px())
    f.accent:SetPoint("BOTTOMLEFT", T.px(), T.px())
    f.icon = E.icon(f, ICON, { button = true })
    f.icon:SetPoint("LEFT", 10, 0)
    f.icon.timer:Hide()
    E.depth(f.icon)
    f.icon:SetScript("OnEnter", ns.core.guard(function(self)
        if not f.roll then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not pcall(GameTooltip.SetLootRollItem, GameTooltip, f.roll) then GameTooltip:SetText(f.item:GetText() or "") end
        GameTooltip:Show()
    end))
    f.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.icon:SetScript("OnClick", ns.core.guard(function()
        local link = f.roll and GetLootRollItemLink and GetLootRollItemLink(f.roll)
        if link and IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end))
    f.upgrade = ns.gear.mark(f.icon, { size = 10, text = 9 })
    f.buttons = {}
    for _, def in ipairs(CHOICES) do
        local b = choice(f, def)
        f.buttons[#f.buttons + 1] = b
        f[def.key] = b
    end
    f.item = E.text(f, "display", 13, C.text)
    f.item:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -1)
    f.item:SetPoint("RIGHT", -10, 0)
    f.item:SetJustifyH("LEFT")
    f.sub = E.text(f, "regular", 10, C.muted)
    f.sub:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 10, 3)
    f.sub:SetJustifyH("LEFT")
    f.time = E.text(f, "regular", 10, C.muted)
    f.time:SetPoint("LEFT", f.sub, "RIGHT", 6, 0)
    f.bar = CreateFrame("StatusBar", nil, f)
    f.bar:SetStatusBarTexture(T.SOLID)
    f.bar:SetHeight(2)
    f.bar:SetPoint("BOTTOMLEFT", T.px() + 2, T.px())
    f.bar:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    f.bar:SetStatusBarColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3], 1)
    f.bar.bg = T.solid(f.bar, "BACKGROUND", T.alpha(C.line, 0.6))
    f.bar.bg:SetAllPoints()
    f:SetScript("OnUpdate", ns.core.guard(tick))
    cards[#cards + 1] = f
    return f
end

-- The client's reason a roll is off (LOOT_ROLL_INELIGIBLE_REASONn), if it gives one.
local function reason(n)
    if type(n) ~= "number" or n == 0 then return nil end
    local text = _G["LOOT_ROLL_INELIGIBLE_REASON" .. n]
    return type(text) == "string" and text or nil
end

local function open(id, time)
    local texture, name, count, q, bop, canNeed, canGreed, canDE, whyNeed, whyGreed, whyDE = GetLootRollItemInfo(id)
    if not texture then return end
    local f = card()
    f.roll, f.rolled, f.out, f.tick = id, false, nil, nil
    f.bop = bop == true
    f.icon.icon:SetTexture(texture)
    f.icon.count:SetText(type(count) == "number" and count > 1 and tostring(count) or "")
    local c = M.quality(q)
    f.icon:SetBorderColor(c)
    f.accent:SetVertexColor(c[1], c[2], c[3], 0.9)
    f.item:SetText(name or "")
    f.item:SetTextColor(c[1], c[2], c[3])
    f.sub:SetText(f.bop and "Bind on pickup ·" or "")
    f.time:ClearAllPoints()
    if f.bop then f.time:SetPoint("LEFT", f.sub, "RIGHT", 4, 0) else f.time:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 10, 3) end
    local link = ns.gear.on("loot") and GetLootRollItemLink and GetLootRollItemLink(id)
    ns.gear.show(f.upgrade, ns.gear.plain(link) or nil, { later = true })
    for _, b in ipairs(f.buttons) do b.chosen, b.hot = false, false end
    f.need.reason = canNeed == false and reason(whyNeed) or nil
    f.greed.reason = canGreed == false and reason(whyGreed) or nil
    f.disenchant.reason = canDE == false and reason(whyDE) or nil
    setDisabled(f.need, canNeed == false)
    setDisabled(f.greed, canGreed == false)
    setDisabled(f.pass, false)
    -- Disenchant rolls only exist where the client offers them.
    f.disenchant:SetShown(canDE == true)
    setDisabled(f.disenchant, canDE ~= true)
    local x = -10
    for i = #f.buttons, 1, -1 do
        local b = f.buttons[i]
        if b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", x, 9)
            x = x - BUTTON - 6
        end
    end
    f.total = type(time) == "number" and time > 0 and time or 60000
    f.bar:SetMinMaxValues(0, f.total)
    f.bar:SetValue(left(f) or f.total)
    f:SetAlpha(1)
    f:Show()
    T.fadeIn(f, 0.18)
    layout()
end

-- The player's roll is in: that card's done.
local function confirmed(_, msg)
    -- M.parse is feed.lua's; without it (not loaded yet) BoP cards just wait for the roll to end.
    if not M.parse or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    for _, name in ipairs(SELF) do
        -- The item is whichever argument is a link ("%s automatically passed on: %s" names the player first).
        local link
        for _, v in ipairs({ M.parse(name, msg) }) do
            if type(v) == "string" and v:find("|H", 1, true) then link = v end
        end
        if link then
            for _, f in ipairs(cards) do
                if f.roll and GetLootRollItemLink and GetLootRollItemLink(f.roll) == link then
                    f.rolled = true
                    leave(f, LINGER)
                end
            end
            return
        end
    end
end

M.part("rolls", function()
    if not M.db.rolls then return end
    holder = CreateFrame("Frame", "WaiLootRollHolder", UIParent)
    holder:SetSize(WIDTH, HEIGHT)
    E.mover(holder, "LootRoll", "Loot rolls", { "TOP", "TOP", 0, -200 }, { keys = { "rolls" } })
    for i = 1, 4 do E.kill("GroupLootFrame" .. i) end
    E.kill(GroupLootContainer)
    E.on("START_LOOT_ROLL", function(_, id, time) open(id, time) end)
    E.on("CANCEL_LOOT_ROLL", function(_, id)
        for _, f in ipairs(cards) do
            if f.roll == id then close(f) end
        end
    end)
    E.on("CANCEL_ALL_LOOT_ROLLS", function()
        for _, f in ipairs(cards) do
            if f.roll then close(f) end
        end
    end)
    E.on("CHAT_MSG_LOOT", confirmed)
end)

M.rollCards = cards
