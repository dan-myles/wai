-- One item slot: Blizzard's ContainerFrameItemButtonTemplate (its secure click, drag, use and split
-- handlers stay untouched) with Blizzard's art faded out and wai's drawn on top: a cropped icon, a
-- 1px quality border, item level, stack count, junk coin, quest "!", new-item glow, cooldown swirl
-- and the Forever Leveling BiS upgrade arrow.
--
-- The template's mixin finds the bag as its parent's ID (GetBagID -> GetParent():GetID()), so every
-- bag gets its own holder frame with SetID(bag) and IsCombinedBagContainer, as EnhanceQoLBags does
-- on Forever (BagsCore.lua: bagParent:SetID, IsCombinedBagContainer, CreateFrame("ItemButton")).
-- Nothing here overrides the mixin's methods: that would taint the secure click path.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bags
local B = ns.bags
local px = T.px

local TEMPLATE = "ContainerFrameItemButtonTemplate"
-- The template's own overlays; wai draws its own markers, so these stay invisible even when
-- Blizzard's code shows them again (alpha sticks, Show doesn't).
local ART = {
    "IconBorder", "IconOverlay", "IconOverlay2", "NewItemTexture", "BattlepayItemTexture", "flash",
    "JunkIcon", "IconQuestTexture", "UpgradeIcon", "ItemSlotBackground", "ExtendedSlot",
    "ItemContextOverlay", "Count", "searchOverlay", "ProfessionQualityOverlay",
}
local DIM = 0.2      -- search non-matches
local LOCKED = 0.45  -- items picked up or being moved
local GREEN = C.uncommon

-- A template child by key; only tables count (frames and regions are tables).
local function region(b, key)
    local r = rawget(b, key) or b[key]
    if type(r) == "table" then return r end
end

function B.holder(parent, bag)
    local h = CreateFrame("Frame", nil, parent)
    h:SetID(bag)
    h:SetAllPoints(parent)
    h.IsCombinedBagContainer = function() return true end
    h.buttons = {}
    h.bag = bag
    return h
end

local function glow(b)
    local g = b:CreateTexture(nil, "OVERLAY", nil, 1)
    g:SetTexture(T.SOLID)
    g:SetAllPoints(b.waiIcon)
    if g.SetBlendMode then g:SetBlendMode("ADD") end
    T.gradient(g, "VERTICAL", T.alpha(C.gold, 0.4), T.alpha(C.gold, 0))
    g:Hide()
    local anim = g:CreateAnimationGroup()
    local fade = anim:CreateAnimation("Alpha")
    if fade.SetFromAlpha then
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.35)
        fade:SetDuration(0.9)
    end
    if anim.SetLooping then anim:SetLooping("BOUNCE") end
    g.anim = anim
    return g
end

-- Bank slots (-1) on the classic bank aren't bag items to the tooltip; Bagnon shows them as the
-- matching inventory slot (BankButtonIDToInvSlotID).
local function bankTooltip(self)
    if self.waiBag ~= B.BANK or not self.waiTexture or not BankButtonIDToInvSlotID then return end
    local ok, inv = pcall(BankButtonIDToInvSlotID, self:GetID())
    if not ok or not inv then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", inv)
    GameTooltip:Show()
end

function B.button(holder, slot, win)
    local ok, b = pcall(CreateFrame, "ItemButton", nil, holder, TEMPLATE)
    if not ok or not b then b = CreateFrame("Button", nil, holder, TEMPLATE) end
    b:SetID(slot)
    b.waiBag, b.win = holder.bag, win
    -- Bagnon clears these: the template's own events and OnShow redraw Blizzard's art.
    if b.GetScript and b:GetScript("OnEvent") then b:SetScript("OnEvent", nil) end
    if b.GetScript and b:GetScript("OnShow") then b:SetScript("OnShow", nil) end

    b.bg = E.border(b, C.line, C.inset)
    local icon = region(b, "icon") or region(b, "Icon")
    if not icon then
        icon = b:CreateTexture(nil, "ARTWORK")
        b.icon = icon
    end
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", px(), -px())
    icon:SetPoint("BOTTOMRIGHT", -px(), px())
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.waiIcon = icon
    for _, key in ipairs(ART) do
        local r = region(b, key)
        if r and r.SetAlpha then r:SetAlpha(0) end
    end
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    if normal then normal:SetAlpha(0) end
    E.buttonStates(b)

    local cd = region(b, "Cooldown") or CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    cd:ClearAllPoints()
    cd:SetAllPoints(icon)
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    E.cooldownText(cd, 11)
    b.cd = cd

    -- Markers sit above the cooldown swirl.
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints()
    over:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    b.count = E.text(over, "display", 11, C.text, { outline = true, layer = "OVERLAY" })
    b.count:SetPoint("BOTTOMRIGHT", -1, 2)
    b.count:SetJustifyH("RIGHT")
    b.level = E.text(over, "display", 10, C.text, { outline = true, layer = "OVERLAY" })
    b.level:SetPoint("BOTTOMRIGHT", -1, 2)
    b.level:SetJustifyH("RIGHT")
    b.quest = E.text(over, "display", 14, C.gold, { outline = true, layer = "OVERLAY" })
    b.quest:SetPoint("TOPRIGHT", -2, -1)
    b.quest:SetText("!")
    b.quest:Hide()
    b.junk = over:CreateTexture(nil, "OVERLAY")
    b.junk:SetSize(12, 12)
    b.junk:SetPoint("TOPRIGHT", -2, -2)
    if not (b.junk.SetAtlas and b.junk:SetAtlas("bags-junkcoin")) then b.junk:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon") end
    b.junk:Hide()
    b.arrow = over:CreateTexture(nil, "OVERLAY")
    b.arrow:SetTexture(T.ARROW)
    b.arrow:SetSize(9, 9)
    b.arrow:SetPoint("TOPLEFT", 2, -2)
    b.arrow:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
    b.arrow:Hide()
    b.gain = E.text(over, "display", 9, GREEN, { outline = true, layer = "OVERLAY" })
    b.gain:SetPoint("LEFT", b.arrow, "RIGHT", 0, 0)
    b.glow = glow(b)

    b:HookScript("OnEnter", ns.core.guard(function(self)
        if self.glow:IsShown() then
            if C_NewItems and C_NewItems.RemoveNewItem then pcall(C_NewItems.RemoveNewItem, self.waiBag, self:GetID()) end
            self.glow.anim:Stop()
            self.glow:Hide()
        end
        bankTooltip(self)
    end))
    return b
end

function B.cooldown(b)
    local f = C_Container and C_Container.GetContainerItemCooldown
    if not (f and b.waiTexture) then
        b.cd:Clear()
        return
    end
    local ok, start, dur, enable = pcall(f, b.waiBag, b:GetID())
    if not ok then return end
    if CooldownFrame_Set then
        pcall(CooldownFrame_Set, b.cd, start, dur, enable)
        return
    end
    dur = B.plain(dur)
    if type(dur) == "number" and dur > 0 and enable ~= 0 and enable ~= false then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
end

-- What a search matches: name, type, subtype and slot ("Bread", "Armor", "Cloth", "Head").
local function haystack(link)
    local i = B.item(link)
    local fast = B.instant(link)
    local loc = (fast and fast.equipLoc) or (i and i.equipLoc)
    local slotName = type(loc) == "string" and loc ~= "" and _G[loc] or ""
    local parts = {
        i and i.name or "", (i and i.type) or (fast and fast.type) or "",
        (i and i.subType) or (fast and fast.subType) or "", type(slotName) == "string" and slotName or "",
    }
    return table.concat(parts, " "):lower()
end

function B.matches(b, query)
    if not query or query == "" then return true end
    if not b.waiTexture then return false end
    b.hay = b.hay or haystack(b.link)
    return b.hay:find(query, 1, true) ~= nil
end

-- Search dims non-matches; hovering an equipped bag dims every other bag.
function B.fade(b)
    local w = b.win
    local on = B.matches(b, w and w.query)
    if on and w and w.focus ~= nil and w.focus ~= b.waiBag then on = false end
    b:SetAlpha(on and 1 or DIM)
end

local function setText(fs, text)
    fs:SetText(text or "")
    fs:SetShown(text ~= nil and text ~= "")
end

-- Draws one slot from the client's state. Cheap enough to run per changed bag.
function B.paint(b)
    local db = M.db
    local bag, slot = b.waiBag, b:GetID()
    local info = B.info(bag, slot)
    local tex = info and info.iconFileID
    local link = info and info.hyperlink
    if link ~= b.link then b.hay = nil end
    b.link, b.waiTexture = link, tex
    local q = info and B.plain(info.quality)
    if b.SetHasItem then pcall(b.SetHasItem, b, tex) end
    if b.SetReadable then pcall(b.SetReadable, b, info and info.isReadable) end
    b.waiIcon:SetTexture(tex)
    b.waiIcon:SetShown(tex ~= nil)

    local locked = info and B.plain(info.isLocked) and true or false
    if b.waiIcon.SetDesaturated then b.waiIcon:SetDesaturated(locked) end
    b.waiIcon:SetAlpha(locked and LOCKED or 1)

    local n = info and B.plain(info.stackCount)
    setText(b.count, type(n) == "number" and n > 1 and tostring(n) or nil)

    local quest = tex and B.questInfo(bag, slot)
    local isQuest = quest and (quest.isQuestItem or (quest.questID and not quest.isActive)) and true or false
    b.quest:SetShown(isQuest)

    local border = tex and C.lineStrong or C.line
    local qc = tex and type(q) == "number" and B.qualityColor(q)
    if isQuest then
        border = C.goldSoft
    elseif db.qualityBorders and q and q >= 2 and qc then
        border = qc
    end
    b.bg:SetBorder(border)

    local gear = tex and link and B.gear(link)
    local lvl = gear and db.itemLevel and B.level(bag, slot, link)
    if lvl and lvl >= db.itemLevelMin then
        setText(b.level, tostring(lvl))
        local c = (q and q >= 2 and qc) or C.text
        b.level:SetTextColor(c[1], c[2], c[3])
    else
        setText(b.level, nil)
    end

    b.junk:SetShown(tex and db.junk and q == 0 and not B.plain(info.hasNoValue) and true or false)

    local new = false
    if tex and db.newGlow and C_NewItems and C_NewItems.IsNewItem then
        local ok, v = pcall(C_NewItems.IsNewItem, bag, slot)
        new = ok and B.plain(v) and true or false
    end
    b.glow:SetShown(new)
    if new then b.glow.anim:Play() else b.glow.anim:Stop() end

    local gain, pct
    if gear and db.upgrades then gain, pct = B.upgrade(link) end
    b.arrow:SetShown(gain ~= nil)
    setText(b.gain, gain and pct and pct >= 1 and ("+%d%%"):format(math.floor(pct + 0.5)) or nil)

    B.cooldown(b)
    B.fade(b)
end
