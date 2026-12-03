-- Where the gear marks show besides bags, loot and rolls (which their own parts draw with ns.gear.mark):
-- item tooltips, the paper doll, quest rewards and the merchant. All of it hangs off Blizzard's own
-- functions with hooksecurefunc and draws on overlays of ours, so nothing secure is touched and
-- nothing is clicked for the player: marks only say what's better, they never equip, buy or pick.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local G = ns.gear
local M = G.module
local plain = G.plain

local GREEN, BLUE = C.uncommon, C.rare

-- The wai arrow inline in a tooltip line, tinted (|T path:h:w:x:y:tw:th:l:r:t:b:r:g:b|t).
local function arrow(c)
    return ("|T%s:12:12:0:0:64:64:0:64:0:64:%d:%d:%d|t"):format(T.ARROW, c[1] * 255, c[2] * 255, c[3] * 255)
end

-- Tooltips --------------------------------------------------------------------------------------------------
-- Lines under the item's own, for the spec scored (and, with "Other specs", the class's others the
-- item is an upgrade for):
--   [arrow] Upgrade · Arms              +12%      (green)
--   Downgrade · Arms                    -4%       (muted)
--   You wear this · Arms                          (muted)
--   [arrow] At level 32 · Arms          +8%       (blue)

local TOOLTIPS = { GameTooltip = true, ItemRefTooltip = true }

local function pctText(gain, pct, sign)
    if pct then return ("%s%d%%"):format(sign, math.floor(math.abs(pct) + 0.5)) end
    return ("%s%.1f"):format(sign, math.abs(gain))
end

-- The lines for `link`, as { left, right, color }.
function G.tooltipLines(link)
    local db = M.db
    local out = {}
    local class = G.class()
    local mine = G.spec(class)
    local specs = { mine }
    if db.otherSpecs then
        for _, s in ipairs(G.SPECS[class or ""] or {}) do
            if s ~= mine then specs[#specs + 1] = s end
        end
    end
    for i, spec in ipairs(specs) do
        local main = i == 1
        local name = " · " .. (G.SPEC_LABEL[spec] or spec)
        local gain, pct, later, loading, detail = G.compare(link, spec)
        if gain == nil then
            if main and loading then out[#out + 1] = { "Scoring" .. name .. "…", "", C.subtle } end
        elseif later then
            if db.later and G.passes(gain, pct) then
                out[#out + 1] = { arrow(BLUE) .. " At level " .. tostring(detail and detail.need or "?") .. name, G.format(gain, pct), BLUE }
            end
        elseif G.passes(gain, pct) then
            out[#out + 1] = { arrow(GREEN) .. " Upgrade" .. name, G.format(gain, pct), GREEN }
        elseif main and gain == 0 and pct == 0 then
            out[#out + 1] = { "You wear this" .. name, "", C.muted }
        elseif main and gain < 0 then
            out[#out + 1] = { "Downgrade" .. name, pctText(gain, pct, "-"), C.muted }
        elseif main then
            out[#out + 1] = { "About the same" .. name, pctText(gain, pct, "+"), C.muted }
        end
    end
    return out
end

local STAR = "|TInterface\\AddOns\\wai\\hud\\gear\\media\\star.tga:12:12:0:0:64:64:0:64:0:64:255:209:0|t"

-- The gear window's extras on an item: that it's on the wishlist, and where it comes from.
function G.extraLines(link)
    local db = M.db
    local out = {}
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return out end
    if db.tooltipWish and G.wished and G.wished(id) then out[#out + 1] = { STAR .. " On your wishlist", C.gold } end
    local rec = db.tooltipSource and G.item and G.item(id)
    if rec then
        for i, src in ipairs(rec.sources) do
            if i > 2 then break end
            out[#out + 1] = { G.sourceText(src), C.muted }
        end
    end
    return out
end

local function onItem(tt)
    if not TOOLTIPS[tt and tt.GetName and tt:GetName() or ""] then return end
    if tt.IsForbidden and tt:IsForbidden() then return end
    if not (M.running and M.db and tt.GetItem) then return end
    local ok, _, link = pcall(tt.GetItem, tt)
    link = ok and plain(link)
    if type(link) ~= "string" then return end
    if G.on("tooltip") then
        for _, l in ipairs(G.tooltipLines(link)) do
            local c = l[3]
            tt:AddDoubleLine(l[1], l[2], c[1], c[2], c[3], c[1], c[2], c[3])
        end
    end
    for _, l in ipairs(G.extraLines(link)) do
        local c = l[2]
        tt:AddLine(l[1], c[1], c[2], c[3], true)
    end
end

local function hookTooltips()
    local types = Enum and Enum.TooltipDataType
    local processor = TooltipDataProcessor
    if processor and processor.AddTooltipPostCall and types and types.Item ~= nil then
        processor.AddTooltipPostCall(types.Item, ns.core.guard(onItem))
        return
    end
    for name in pairs(TOOLTIPS) do
        local tt = _G[name]
        if tt then pcall(tt.HookScript, tt, "OnTooltipSetItem", ns.core.guard(onItem)) end
    end
end

-- Bags scan ---------------------------------------------------------------------------------------------------
-- The paper doll and the agent want the best upgrade the player carries for each slot.

local function bagLink(bag, slot)
    local get = C_Container and C_Container.GetContainerItemLink
    if get then
        local ok, link = pcall(get, bag, slot)
        if ok and plain(link) then return plain(link) end
    end
    local info = C_Container and C_Container.GetContainerItemInfo
    if info then
        local ok, d = pcall(info, bag, slot)
        if ok and type(d) == "table" then return plain(d.hyperlink) end
    end
end

-- slot name -> { link, gain, pct } of the best upgrade (wearable now) in the bags.
function G.bagUpgrades()
    local out = {}
    local size = C_Container and C_Container.GetContainerNumSlots
    if not size then return out end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local ok, n = pcall(size, bag)
        n = ok and plain(n) or 0
        for slot = 1, (type(n) == "number" and n or 0) do
            local link = bagLink(bag, slot)
            if link then
                local gain, pct, later, _, detail = G.compare(link)
                if detail and not later and G.passes(gain, pct) then
                    local have = out[detail.slot]
                    if not have or gain > have.gain then out[detail.slot] = { link = link, gain = gain, pct = pct } end
                end
            end
        end
    end
    return out
end

-- Paper doll ----------------------------------------------------------------------------------------------------

local slotMarks = {}

local function character()
    local frame = rawget(_G, "CharacterFrame")
    if not (frame and frame:IsShown()) then return end
    local show = G.on("character")
    local best = show and G.bagUpgrades() or {}
    for slot in pairs(G.SLOT_ID) do
        local b = _G["Character" .. slot .. "Slot"]
        if b then
            local m = slotMarks[slot]
            if not m and show then
                m = G.mark(b, { size = 11, text = 10 })
                slotMarks[slot] = m
            end
            local u = best[slot]
            if m then G.paint(m, u and u.gain, u and u.pct) end
        end
    end
end
G.character = character

-- The character sheet's way into the gear window: a square icon button over the model's top right.
local sheetButton
local function sheet()
    local doll = rawget(_G, "PaperDollFrame")
    if not doll then return end
    if not sheetButton then
        -- A square like the sheet's own gear slots: a helm in a goldDim hairline, gold on hover.
        local b = CreateFrame("Button", nil, doll)
        b:SetSize(30, 30)
        b:SetFrameLevel((doll:GetFrameLevel() or 1) + 20)
        b.border = E.border(b, C.goldDim, C.inset)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetTexture("Interface\\Icons\\INV_Helmet_25")
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        E.depth(b, 1, 3, 0.45)
        b:SetScript("OnEnter", function(self)
            self.border:SetBorder(C.gold)
            T.tooltip(self, "Gear", "Your best gear for this level, where it drops, and your wishlist.")
        end)
        b:SetScript("OnLeave", function(self)
            self.border:SetBorder(C.goldDim)
            GameTooltip:Hide()
        end)
        b:SetScript("OnClick", ns.core.guard(function() if G.open then G.open("bis") end end))
        local model = rawget(_G, "CharacterModelScene") or rawget(_G, "CharacterModelFrame")
        if model then
            b:SetPoint("TOPRIGHT", model, "TOPRIGHT", -6, -6)
        else
            b:SetPoint("TOPRIGHT", doll, "TOPRIGHT", -50, -32)
        end
        sheetButton = b
    end
    sheetButton:SetShown(M.running and M.db.sheetButton and true or false)
end
G.sheet = sheet

-- Quest rewards -------------------------------------------------------------------------------------------------

local questMarks = {}

local function questButtons(frame)
    local list = {}
    local own = frame and frame.RewardButtons
    if type(own) == "table" then
        for _, b in ipairs(own) do list[#list + 1] = b end
    end
    for i = 1, 12 do
        local b = _G["QuestInfoRewardsFrameQuestInfoItem" .. i] or _G["QuestInfoItem" .. i]
        if b then
            local seen = false
            for _, x in ipairs(list) do if x == b then seen = true end end
            if not seen then list[#list + 1] = b end
        end
    end
    return list
end

local function rewardLink(b, questLog)
    if not (b and b.IsShown and b:IsShown()) then return nil end
    if b.objectType and b.objectType ~= "item" then return nil end
    local kind, id = b.type, b.GetID and b:GetID()
    if not kind or not id or id == 0 then return nil end
    local fn = questLog and GetQuestLogItemLink or GetQuestItemLink
    if not fn then return nil end
    local ok, link = pcall(fn, kind, id)
    link = ok and plain(link)
    return type(link) == "string" and link or nil
end

local function sellPrice(link)
    local fn = C_Item and C_Item.GetItemInfo or GetItemInfo
    local ok, price = pcall(function() return select(11, fn(link)) end)
    price = ok and plain(price)
    return type(price) == "number" and price or 0
end

local function questMark(b)
    local m = questMarks[b]
    if m then return m end
    m = G.mark(b, { size = 11, text = 10 })
    -- The best pick: a 1px frame round the tile and a tag on its top edge.
    m.best = E.border(m.frame, GREEN)
    m.best:SetShown(false)
    m.tag = E.text(m.frame, "display", 9, GREEN, { outline = true, layer = "OVERLAY" })
    m.tag:SetPoint("TOPRIGHT", -3, -2)
    m.tag:Hide()
    questMarks[b] = m
    return m
end

local function clearQuest()
    for _, m in pairs(questMarks) do
        G.paint(m, nil)
        m.best:SetShown(false)
        m.tag:Hide()
    end
end

-- frame: the rewards frame on screen; questLog: whether it shows the quest log's quest.
local function quest(frame, questLog)
    clearQuest()
    if not G.on("quest") then return end
    local choices, top, topGain, rich, richPrice = 0, nil, nil, nil, 0
    for _, b in ipairs(questButtons(frame)) do
        local link = rewardLink(b, questLog)
        if link then
            local m = questMark(b)
            local gain, pct, later = G.upgrade(link, { later = true })
            G.paint(m, gain, pct, later)
            if b.type == "choice" then
                choices = choices + 1
                if gain and not later and (not topGain or gain > topGain) then top, topGain = m, gain end
                local price = sellPrice(link)
                if price > richPrice then rich, richPrice = m, price end
            end
        end
    end
    if not M.db.best or choices < 2 then return end
    local pick, color, label = top, GREEN, "BEST"
    if not pick then pick, color, label = rich, C.gold, "SELLS BEST" end
    if not pick then return end
    pick.best:SetBorder(color)
    pick.best:SetShown(true)
    pick.tag:SetTextColor(color[1], color[2], color[3])
    pick.tag:SetText(label)
    pick.tag:Show()
end
G.quest = quest

local lastQuest
local function onQuestDisplay(_, _, _, _, mapView)
    local info = rawget(_G, "QuestInfoFrame")
    local frame = info and info.rewardsFrame or (mapView and rawget(_G, "MapQuestInfoRewardsFrame")) or rawget(_G, "QuestInfoRewardsFrame")
    if not frame then return end
    lastQuest = { frame = frame, questLog = info and info.questLog and true or false }
    quest(frame, lastQuest.questLog)
end

-- Merchant -------------------------------------------------------------------------------------------------------

local merchantMarks = {}

local function merchant()
    local frame = rawget(_G, "MerchantFrame")
    if not frame then return end
    local per = tonumber(rawget(_G, "MERCHANT_ITEMS_PER_PAGE")) or 10
    local buyback = frame.selectedTab == 2
    local show = G.on("merchant") and not buyback and frame:IsShown()
    local page = tonumber(frame.page) or 1
    for i = 1, per do
        local b = _G["MerchantItem" .. i .. "ItemButton"]
        if b then
            local m = merchantMarks[i]
            if not m and show then
                m = G.mark(b, { size = 10, text = 9 })
                merchantMarks[i] = m
            end
            if m then
                local link
                if show and GetMerchantItemLink then
                    local ok, l = pcall(GetMerchantItemLink, (page - 1) * per + i)
                    link = ok and plain(l) or nil
                end
                G.show(m, type(link) == "string" and link or nil, { later = true })
            end
        end
    end
end
G.merchant = merchant

-- Wiring -----------------------------------------------------------------------------------------------------------

local function hook(name, fn)
    if type(rawget(_G, name)) == "function" then hooksecurefunc(name, ns.core.guard(fn)) return true end
end

-- Re-draws whatever is on screen (an option changed, gear or level changed, item data came in).
function G.refresh()
    if not M.running then return end
    character()
    sheet()
    merchant()
    if lastQuest and lastQuest.frame.IsVisible and lastQuest.frame:IsVisible() then
        quest(lastQuest.frame, lastQuest.questLog)
    else
        clearQuest()
    end
end

function G.surfaces()
    hookTooltips()
    hook("QuestInfo_Display", onQuestDisplay)
    hook("MerchantFrame_UpdateMerchantInfo", merchant)
    hook("MerchantFrame_UpdateBuybackInfo", merchant)
    local char = rawget(_G, "CharacterFrame")
    if char and char.HookScript then
        char:HookScript("OnShow", ns.core.guard(character))
        char:HookScript("OnShow", ns.core.guard(sheet))
    end
    for _, event in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP" }) do
        E.on(event, character)
    end
    E.on("MERCHANT_SHOW", merchant)
    G.onChange(G.refresh)
end
