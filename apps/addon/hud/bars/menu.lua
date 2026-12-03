-- wai's own micro menu and bag bar, top right, hidden until you point at them. Round slate buttons
-- with a hairline ring and a glyph (tools/bars_media.lua) that turns gold on hover; the tooltip names
-- the panel and its key. Blizzard's micro buttons stay alive but parked (blizzard.lua): where one
-- exists, ours is a secure "click" button that clicks it, so protected panels (the game menu) open
-- untainted; otherwise ours calls the panel's toggle. The map and the quest log open wai's own world map.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bars
local guard = ns.core.guard

local MEDIA = "Interface\\AddOns\\wai\\hud\\bars\\media\\"
local SIZE, GAP = 28, 4

local function call(fn, ...)
    if type(fn) == "function" then pcall(fn, ...) end
end

M.MICRO = {
    { key = "character", label = "Character", names = { "CharacterMicroButton" }, bind = "TOGGLECHARACTER0",
        fallback = function() call(ToggleCharacter, "PaperDollFrame") end },
    { key = "spellbook", label = "Spellbook", names = { "SpellbookMicroButton", "PlayerSpellsMicroButton" }, bind = "TOGGLESPELLBOOK",
        fallback = function() call(ToggleSpellBook, BOOKTYPE_SPELL or "spell") end },
    { key = "talents", label = "Talents", names = { "TalentMicroButton", "PlayerSpellsMicroButton" }, bind = "TOGGLETALENTS",
        fallback = function() call(ToggleTalentFrame) end },
    -- WaiQuestLogToggle exists when wai's map runs (it initialises before the bars): the quest log on it.
    { key = "quests", label = "Quest log", names = { "WaiQuestLogToggle", "QuestLogMicroButton" }, bind = "TOGGLEQUESTLOG",
        fallback = function() call(ToggleQuestLog) end },
    { key = "social", label = "Social", names = { "SocialsMicroButton", "FriendsMicroButton" }, bind = "TOGGLESOCIAL",
        fallback = function() call(ToggleFriendsFrame) end },
    { key = "map", label = "World map", bind = "TOGGLEWORLDMAP",
        own = function()
            if ns.worldmap and ns.worldmap.toggle then return ns.worldmap.toggle() end
            call(ToggleWorldMap)
        end },
    { key = "gear", label = "Gear", bind = "WAI_GEAR",
        own = function() if ns.gear and ns.gear.openFromAnywhere then ns.gear.openFromAnywhere() end end },
    { key = "menu", label = "Game menu", names = { "MainMenuMicroButton" }, bind = "TOGGLEGAMEMENU",
        fallback = function() call(ToggleGameMenu) end },
}

local function blizzard(names)
    for _, name in ipairs(names or {}) do
        local b = _G[name]
        if type(b) == "table" and b.Click then return b end
    end
end

local function keyOf(command)
    local key = GetBindingKey and command and GetBindingKey(command)
    return key and M.shortKey(key) or nil
end

-- A round glyph button: slate disc, hairline ring, glyph muted then gold on hover.
local function roundButton(parent, glyph, template)
    local b = CreateFrame("Button", nil, parent, template)
    b:SetSize(SIZE, SIZE)
    b.disc = T.dot(b, SIZE, T.alpha(C.bg, 0.92), "BACKGROUND")
    b.disc:SetPoint("CENTER")
    b.ring = b:CreateTexture(nil, "BORDER")
    b.ring:SetTexture(T.RING)
    b.ring:SetAllPoints()
    E.paint(b.ring, C.lineStrong)
    b.glyph = b:CreateTexture(nil, "ARTWORK")
    b.glyph:SetTexture(MEDIA .. glyph .. ".tga")
    b.glyph:SetSize(SIZE * 0.55, SIZE * 0.55)
    b.glyph:SetPoint("CENTER")
    E.paint(b.glyph, C.muted)
    b:HookScript("OnEnter", function(self)
        E.paint(self.glyph, C.gold)
        E.paint(self.ring, C.goldSoft)
    end)
    b:HookScript("OnLeave", function(self)
        E.paint(self.glyph, C.muted)
        E.paint(self.ring, C.lineStrong)
        if GameTooltip then GameTooltip:Hide() end
    end)
    return b
end

local function microButton(parent, item)
    local target = blizzard(item.names)
    local b
    if target and not item.own then
        -- The secure template clicks Blizzard's button for us, untainted, even in combat.
        b = roundButton(parent, item.key, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "click")
        b:SetAttribute("clickbutton", target)
        b.target = target
    else
        b = roundButton(parent, item.key)
        b:RegisterForClicks("AnyUp")
        b:SetScript("OnClick", guard(item.own or item.fallback))
    end
    b.item = item
    b:HookScript("OnEnter", guard(function(self)
        local key = keyOf(self.item.bind)
        T.tooltip(self, self.item.label, key and ("Key: " .. key) or nil)
    end))
    return b
end

-- Bag bar -----------------------------------------------------------------------------------------------

local function freeSlots()
    local free = 0
    local count = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    if not count then return nil end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local ok, n = pcall(count, bag)
        if ok and type(n) == "number" then free = free + n end
    end
    return free
end

local function invSlot(bag)
    return ns.bags and ns.bags.invSlot and ns.bags.invSlot(bag)
end

-- An equipped-bag slot: the bag's icon in a hairline square; drop a bag on it to equip, drag it off.
local function bagSlot(parent, bag)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(SIZE, SIZE)
    s.bag = bag
    E.shadow(s, 0.5)
    s.border = E.border(s, C.lineStrong, T.alpha(C.inset, 0.9))
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", T.px(), -T.px())
    s.icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    E.depth(s, T.px(), 3, 0.45)
    E.hover(s)
    s:RegisterForDrag("LeftButton")
    s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function place()
        local inv = invSlot(s.bag)
        if not inv then return end
        if CursorHasItem and CursorHasItem() then
            if PutItemInBag then PutItemInBag(inv) end
        elseif PickupBagFromSlot then
            PickupBagFromSlot(inv)
        end
    end
    s:SetScript("OnClick", guard(place))
    s:SetScript("OnReceiveDrag", guard(place))
    s:SetScript("OnDragStart", guard(function()
        local inv = invSlot(s.bag)
        if inv and PickupBagFromSlot then PickupBagFromSlot(inv) end
    end))
    s:SetScript("OnEnter", guard(function(self)
        local inv = invSlot(self.bag)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        if not (inv and GameTooltip.SetInventoryItem and GameTooltip:SetInventoryItem("player", inv)) then
            GameTooltip:SetText("Bag slot", C.gold[1], C.gold[2], C.gold[3])
            GameTooltip:AddLine("Drop a bag here to equip it.", C.muted[1], C.muted[2], C.muted[3], true)
        end
        GameTooltip:Show()
    end))
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return s
end

function M.refreshBags()
    local bar = M.menus and M.menus.bags
    if not bar then return end
    local free = freeSlots()
    bar.backpack.count:SetText(free and tostring(free) or "")
    for _, s in ipairs(bar.slots) do
        local inv = invSlot(s.bag)
        local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
        s.icon:SetTexture(tex)
        s.icon:SetShown(tex ~= nil)
        s.border:SetFill(tex and C.inset or T.alpha(C.inset, 0.5))
    end
end

-- Building ---------------------------------------------------------------------------------------------

local function strip(id, label, hint)
    local f = CreateFrame("Frame", "Wai" .. (id == "micro" and "MicroBar" or "BagBar"), UIParent)
    f:SetFrameStrata("MEDIUM")
    return { def = { id = id, label = label, hint = hint }, frame = f, buttons = {}, watcher = CreateFrame("Frame", nil, UIParent), easer = CreateFrame("Frame", nil, UIParent) }
end

local function row(bar)
    local x = 0
    for _, b in ipairs(bar.buttons) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", x, 0)
        x = x + SIZE + GAP
    end
    bar.frame:SetSize(math.max(1, x - GAP), SIZE)
end

function M.buildMenus()
    M.menus = {}
    local micro = strip("micro", "Micro menu")
    for _, item in ipairs(M.MICRO) do
        local b = microButton(micro.frame, item)
        micro.buttons[#micro.buttons + 1] = b
        M.watch(micro, b)
    end
    row(micro)
    M.menus.micro = micro

    local bags = strip("bags", "Bag bar")
    bags.slots = {}
    for bag = (NUM_BAG_SLOTS or 4), 1, -1 do
        local s = bagSlot(bags.frame, bag)
        bags.slots[#bags.slots + 1] = s
        bags.buttons[#bags.buttons + 1] = s
        M.watch(bags, s)
    end
    local pack = roundButton(bags.frame, "bag")
    pack:RegisterForClicks("AnyUp")
    pack:SetScript("OnClick", guard(function() call(ToggleAllBags) end))
    pack:HookScript("OnEnter", guard(function(self)
        local free = freeSlots()
        T.tooltip(self, "Bags", free and (free .. " free slots") or nil, keyOf("OPENALLBAGS") and ("Key: " .. keyOf("OPENALLBAGS")) or nil)
    end))
    pack.count = E.text(pack, "medium", 9, C.text, { layer = "OVERLAY" })
    pack.count:SetShadowOffset(1, -1)
    pack.count:SetShadowColor(0, 0, 0, 1)
    pack.count:SetPoint("BOTTOMRIGHT", 2, -1)
    pack.count:SetJustifyH("RIGHT")
    bags.backpack = pack
    bags.buttons[#bags.buttons + 1] = pack
    M.watch(bags, pack)
    row(bags)
    M.menus.bags = bags

    for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE", "UNIT_INVENTORY_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        E.on(ev, M.refreshBags)
    end
    M.refreshBags()
end

function M.placeMenus()
    if not M.menus then return end
    M.parkMenus()
    for _, bar in pairs(M.menus) do
        local db = M.db[bar.def.id]
        bar.frame:SetShown(db.visibility ~= "hidden")
        M.fade(bar)
    end
end

function M.moveMenus()
    if not M.menus then return end
    local micro = M.menus.micro.frame
    E.mover(micro, "MicroBar", "Micro menu", { "TOPRIGHT", "TOPRIGHT", -12, -12 })
    E.mover(M.menus.bags.frame, "BagBar", "Bag bar", { "TOPRIGHT", "TOPRIGHT", -12 - micro:GetWidth() - 16, -12 })
end
