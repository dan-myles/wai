-- Trainers, professions and the banks. Forever loads the Mainline trainer (Blizzard_TrainerUI) and
-- profession window (Blizzard_Professions); both list their rows in ScrollBoxes, which get hairlines
-- and gold washes as they're made. Train and Create are the gold buttons. The classic TradeSkillFrame
-- and CraftFrame are covered too in case a client has them.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins
local S = ns.skinShop

local alpha = T.alpha
local guard = function(fn) return ns.core.guard(fn) end

-- Trainer ----------------------------------------------------------------------------------------------

-- A skill row (pooled): bordered icon, flat row, washes for hover, selection and "not yet".
local function trainerRow(r)
    local icon = K.key(r, "icon") or K.key(r, "Icon")
    if icon and icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.waiIcon = K.border(r, K.rect(r, icon, -1, 1, 1, -1), C.line, C.inset)
    end
    K.hide(r.GetNormalTexture and r:GetNormalTexture())
    S.wash(r.GetHighlightTexture and r:GetHighlightTexture(), alpha(C.gold, 0.06))
    S.selected(K.key(r, "selectedTex"), r)
    S.wash(K.key(r, "disabledBG"), alpha(C.red, 0.07))
    S.listRow(r)
    S.font(K.key(r, "name"), 12)
    S.font(K.key(r, "subText"), 11)
    S.money(K.key(r, "money"))
end

local function stepButton(b)
    if not b then return end
    K.item(b, { wide = true })
    K.hide(K.key(b, "selectedTex"))
    K.hide(K.key(b, "disabledBG"))
    S.wash(b.GetHighlightTexture and b:GetHighlightTexture(), alpha(C.gold, 0.06))
    b.waiCard = K.border(b, K.rect(b, nil, -4, 4, 4, -4), C.line, C.panel)
    S.font(K.key(b, "name"), 13, nil, "display")
    S.font(K.key(b, "subText"), 11)
    S.money(K.key(b, "money"))
end

M.add("trainer", {
    label = "Trainer",
    hint = "Skills as rows with costs, the selected skill on a card, a gold Train button",
    frames = { "ClassTrainerFrame" },
    apply = M.window(function(_, f)
        stepButton(_G.ClassTrainerFrameSkillStepButton)
        K.inset(K.key(f, "BottomInset"))
        K.list(K.key(f, "ScrollBox"), trainerRow)
        local bar = _G.ClassTrainerStatusBar
        K.bar(bar)
        S.font(bar and (K.key(bar, "rankText") or _G.ClassTrainerStatusBarSkillRank), 11, C.text)
        for _, n in ipairs({ "ClassTrainerFrameMoneyBg", "ClassTrainerFrameMoneyInset" }) do S.plate(_G[n]) end
        S.money(_G.ClassTrainerFrameMoneyFrame, 12)
        S.primary(_G.ClassTrainerTrainButton)
    end),
})

-- Professions ------------------------------------------------------------------------------------------

-- Recipe tree rows: category headers become dim gold section labels; recipes get washes.
local function recipeRow(r)
    local category = K.key(r, "CenterPiece") or K.key(r, "LeftPiece")
    for _, k in ipairs({ "LeftPiece", "RightPiece", "CenterPiece" }) do K.hide(K.key(r, k)) end
    if category then
        S.font(K.key(r, "Label"), 11, C.goldDim, "display")
        local line = T.solid(r, "BACKGROUND", alpha(C.goldDim, 0.5))
        line:SetHeight(T.px())
        line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 2, 0)
        line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -2, 0)
        S.wash(r.GetHighlightTexture and r:GetHighlightTexture(), alpha(C.gold, 0.05))
        return
    end
    S.selected(K.key(r, "SelectedOverlay"), r)
    S.wash(K.key(r, "HighlightOverlay"), alpha(C.gold, 0.06))
    S.font(K.key(r, "Label"), 12)
end

-- Reagent slots are pooled and laid out on every recipe: skin the new ones after Init.
local function reagents(form)
    local slots = K.key(form, "reagentSlots")
    if not slots then return end
    for _, list in pairs(slots) do
        if type(list) == "table" then
            for _, slot in ipairs(list) do
                local b = K.key(slot, "Button")
                if b and not b.waiSkin then
                    K.hide(K.key(b, "SlotBackground"))
                    K.item(b)
                end
                S.font(K.key(slot, "Name"), 12)
            end
        end
    end
end

local function rankBar(bar)
    if not bar then return end
    if bar.GetObjectType and bar:GetObjectType() == "StatusBar" then return K.bar(bar) end
    K.hide(K.key(bar, "Border"))
    K.hide(K.key(bar, "Background"))
    local fill = K.key(bar, "Fill")
    if fill and fill.GetObjectType and fill:GetObjectType() == "StatusBar" then K.bar(fill) end
    bar.waiBorder = bar.waiBorder or K.border(bar, nil, C.line, C.inset)
    local rank = K.key(bar, "Rank")
    S.font(rank and K.key(rank, "Text"), 11, C.text)
end

local function craftingPage(page)
    if not page then return end
    local list = K.key(page, "RecipeList")
    if list then
        S.pane(list)
        K.scroll(K.key(list, "ScrollBar"))
        K.list(K.key(list, "ScrollBox"), recipeRow)
    end
    local form = K.key(page, "SchematicForm")
    if form then
        S.pane(form)
        K.item(K.key(form, "OutputIcon"))
        S.font(K.key(form, "RecipeName"), 14, C.gold, "display")
        local details = K.key(form, "Details")
        if details then K.strip(details) end
        if type(form.Init) == "function" then hooksecurefunc(form, "Init", guard(function() reagents(form) end)) end
        reagents(form)
    end
    -- Tool and gear slots: Prof0ToolSlot, CookingGear0Slot, FishingToolSlot...
    for k, v in pairs(page) do
        if type(k) == "string" and k:find("Slot$") and type(v) == "table" and v.GetObjectType then K.item(v) end
    end
    rankBar(K.key(page, "RankBar"))
    local guild = K.key(page, "GuildFrame")
    if guild then
        S.pane(guild)
        S.pane(K.key(guild, "Container"))
    end
    S.primary(K.key(page, "CreateButton"))
end

-- Classic: TradeSkillFrame / CraftFrame with their numbered reagents.
local function classic(prefix)
    K.item(_G[prefix == "TradeSkill" and "TradeSkillSkillIcon" or "CraftIcon"])
    for i = 1, 8 do K.item(_G[prefix .. "Reagent" .. i], { wide = true }) end
    K.bar(_G[prefix .. "RankFrame"])
    S.primary(_G[prefix .. "CreateButton"])
    K.walk(_G[prefix .. "DetailScrollChildFrame"])
end

M.add("professions", {
    label = "Professions",
    hint = "Recipe list, reagents in quality borders and a gold Create button",
    frames = { "ProfessionsFrame", "ProfessionsBookFrame", "TradeSkillFrame", "CraftFrame" },
    apply = M.window(function(_, f, path)
        if path == "ProfessionsFrame" then
            craftingPage(K.key(f, "CraftingPage"))
        elseif path == "TradeSkillFrame" then
            classic("TradeSkill")
        elseif path == "CraftFrame" then
            classic("Craft")
        end
    end),
})

-- Banks ------------------------------------------------------------------------------------------------

-- The bags part draws its own bank; then Blizzard's is never shown.
M.add("bank", {
    label = "Bank",
    hint = "Only when the wai bags aren't running",
    frames = { "BankFrame" },
    when = function() return not M.active("bags") end,
    apply = M.window(function()
        for i = 1, 28 do K.item(_G["BankFrameItem" .. i]) end
        local slots = _G.BankSlotsFrame
        if slots then
            K.strip(slots)
            for i = 1, 7 do K.item(K.key(slots, "Bag" .. i)) end
        end
        S.money(_G.BankFrameMoneyFrame, 12)
        for _, n in ipairs({ "BankFrameMoneyFrameInset", "BankFrameMoneyFrameBorder" }) do S.plate(_G[n]) end
    end),
})

local function column(f, i)
    local cols = K.key(f, "Columns")
    return (cols and cols[i]) or _G["GuildBankColumn" .. i]
end

M.add("guildbank", {
    label = "Guild bank",
    hint = "Slots in quality borders, the tab strip as icon buttons",
    frames = { "GuildBankFrame" },
    apply = M.window(function(_, f)
        for i = 1, 7 do
            local col = column(f, i)
            if col then
                K.strip(col)
                local buttons = K.key(col, "Buttons")
                for j = 1, 14 do K.item((buttons and buttons[j]) or _G["GuildBankColumn" .. i .. "Button" .. j]) end
            end
        end
        for i = 1, 8 do
            local tab = _G["GuildBankTab" .. i]
            if tab then
                K.strip(tab)
                S.iconButton(K.key(tab, "Button") or _G["GuildBankTab" .. i .. "Button"], true)
            end
        end
        S.money(_G.GuildBankMoneyFrame, 12)
        S.plate(K.key(f, "MoneyFrameBG"))
        S.pane(K.key(f, "Log"))
    end),
})
