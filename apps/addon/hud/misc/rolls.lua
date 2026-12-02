-- Group loot rolls: one wai card per item (icon, quality-coloured name, a draining timer bar) with
-- Need / Greed / Disenchant / Pass. A button calls RollOnLoot only when the player clicks it.
-- Bind-on-pickup confirmation stays Blizzard's popup (UIParent handles CONFIRM_LOOT_ROLL).
-- An upgrade gets the gear part's mark on its icon (ns.gear): it informs the roll, never makes it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

local WIDTH, HEIGHT, GAP = 340, 44, 6
local NEED, GREED, DISENCHANT, PASS = 1, 2, 3, 0
local holder
local cards = {}

local function quality(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return { c.r, c.g, c.b, 1 } end
    return C.text
end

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
    f.roll = nil
    f:Hide()
    layout()
end

local function choice(f, label, kind, after)
    local b = T.button(f, "outline", label, { height = 20, size = 11, padding = 14, onClick = function()
        if not f.roll or f.rolled then return end
        f.rolled = true
        RollOnLoot(f.roll, kind)
        for _, other in ipairs(f.buttons) do other:SetDisabled(true) end
    end })
    if after then b:SetPoint("RIGHT", after, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", -6, -6) end
    b.kind = kind
    return b
end

-- Seconds of the roll left, or nil if the client won't say.
local function left(f)
    local ms = GetLootRollTimeLeft and GetLootRollTimeLeft(f.roll)
    if type(ms) ~= "number" or issecretvalue(ms) then return nil end
    return ms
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
    f.icon = E.icon(f, HEIGHT - 10, { button = true })
    f.icon:SetPoint("LEFT", 5, 0)
    f.icon:SetScript("OnEnter", ns.core.guard(function(self)
        if not f.roll then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not pcall(GameTooltip.SetLootRollItem, GameTooltip, f.roll) then GameTooltip:SetText(f.item:GetText() or "") end
        GameTooltip:Show()
    end))
    f.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.upgrade = ns.gear.mark(f.icon, { size = 10, text = 9 })
    local pass = choice(f, "Pass", PASS)
    local de = choice(f, "DE", DISENCHANT, pass)
    local greed = choice(f, "Greed", GREED, de)
    local need = choice(f, "Need", NEED, greed)
    f.buttons = { need, greed, de, pass }
    f.need, f.greed, f.de, f.pass = need, greed, de, pass
    f.item = E.text(f, "display", 12, C.text)
    f.item:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 8, -2)
    f.item:SetPoint("RIGHT", need, "LEFT", -6, 0)
    f.bar = E.bar(f, { color = C.goldSoft, sheen = false })
    f.bar:SetHeight(4)
    f.bar:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 8, 2)
    f.bar:SetPoint("RIGHT", -6, 0)
    f:SetScript("OnUpdate", ns.core.guard(function(self, elapsed)
        self.tick = (self.tick or 0) + elapsed
        if self.tick < 0.1 or not self.roll then return end
        self.tick = 0
        local ms = left(self)
        if not ms then return end
        self.bar:SetValue(ms)
        if ms <= 0 then close(self) end
    end))
    cards[#cards + 1] = f
    return f
end

local function open(id, time)
    local texture, name, count, q, _, canNeed, canGreed, canDE = GetLootRollItemInfo(id)
    if not texture then return end
    local f = card()
    f.roll, f.rolled = id, false
    f.icon.icon:SetTexture(texture)
    f.icon.count:SetText(type(count) == "number" and count > 1 and tostring(count) or "")
    f.icon:SetBorderColor(quality(q))
    local c = quality(q)
    f.item:SetText(name or "")
    f.item:SetTextColor(c[1], c[2], c[3])
    local link = ns.gear.on("loot") and GetLootRollItemLink and GetLootRollItemLink(id)
    ns.gear.show(f.upgrade, ns.gear.plain(link) or nil, { later = true })
    f.need:SetDisabled(canNeed == false)
    f.greed:SetDisabled(canGreed == false)
    f.pass:SetDisabled(false)
    -- Disenchant rolls only exist where the client offers them.
    f.de:SetShown(canDE == true)
    f.de:SetDisabled(not canDE)
    f.greed:ClearAllPoints()
    f.greed:SetPoint("RIGHT", canDE and f.de or f.pass, "LEFT", -4, 0)
    f.bar:SetMinMaxValues(0, type(time) == "number" and time > 0 and time or 60000)
    f.bar:SetValue(left(f) or time or 0)
    f:Show()
    layout()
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
end)

M.rollCards = cards
