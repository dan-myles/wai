-- Character, inspect, spells and talents. Forever loads the Mainline character sheet (PaperDoll,
-- Reputation, Currency tabs, the stats pane) and Blizzard_PlayerSpells for the spell book and
-- talents; the classic SpellBookFrame / PlayerTalentFrame names are covered in case a client has them.

local _, ns = ...
local E = ns.E
local C = E.C
local K = ns.skinKit
local M = E.modules.skins

local SLOTS = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist", "Legs",
    "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged", "Ammo" }

local function slots(prefix)
    for _, s in ipairs(SLOTS) do
        local b = _G[prefix .. s .. "Slot"]
        if b then K.item(b) end
    end
end

-- The paper doll's model backdrop and inner frame art.
local DOLL_ART = {
    "PaperDollInnerBorderTopLeft", "PaperDollInnerBorderTopRight", "PaperDollInnerBorderBottomLeft",
    "PaperDollInnerBorderBottomRight", "PaperDollInnerBorderLeft", "PaperDollInnerBorderRight", "PaperDollInnerBorderTop",
    "PaperDollInnerBorderBottom", "PaperDollInnerBorderBottom2", "CharacterModelFrameBackgroundTopLeft",
    "CharacterModelFrameBackgroundTopRight", "CharacterModelFrameBackgroundBotLeft",
    "CharacterModelFrameBackgroundBotRight", "CharacterModelFrameBackgroundOverlay",
}

local function statsPane()
    local pane = _G.CharacterStatsPane
    if not pane then return end
    for _, k in ipairs({ "ItemLevelCategory", "AttributesCategory", "EnhancementsCategory" }) do
        local cat = K.key(pane, k)
        if cat then
            K.hide(K.key(cat, "Background"))
            K.text(K.key(cat, "Title"), "display", 12, C.gold)
        end
    end
    K.hide(K.key(pane, "ItemLevelFrame") and K.key(K.key(pane, "ItemLevelFrame"), "Background"))
end

local function sidebar()
    for i = 1, 4 do
        local tab = _G["PaperDollSidebarTab" .. i]
        if tab and not tab.waiSkin then
            tab.waiSkin = "sidebar"
            K.hide(K.key(tab, "TabBg"))
            K.hide(K.key(tab, "Hider"))
            tab.waiBorder = K.border(tab, K.key(tab, "Icon"), C.line)
        end
    end
end

M.add("character", {
    label = "Character",
    hint = "Paper doll with quality borders, reputation, currency and the stats pane",
    frames = { "CharacterFrame", "PetPaperDollFrame", "ReputationFrame", "TokenFrame", "SkillFrame", "HonorFrame" },
    apply = function(_, f, path)
        if path ~= "CharacterFrame" then
            -- Tab pages: their own art goes, their widgets get skinned.
            K.strip(f)
            K.walk(f)
            return
        end
        K.frame(f)
        K.inset(_G.CharacterFrameInsetRight or K.key(f, "InsetRight"))
        K.inset(_G.CharacterFrameInsetLeft or K.key(f, "InsetLeft"))
        K.tabs(f)
        slots("Character")
        for _, n in ipairs(DOLL_ART) do K.hide(_G[n]) end
        statsPane()
        sidebar()
        K.walk(f)
    end,
})

M.add("inspect", {
    label = "Inspect",
    frames = { "InspectFrame" },
    apply = M.window(function()
        slots("Inspect")
        for _, n in ipairs({ "InspectModelFrameBackgroundTopLeft", "InspectModelFrameBackgroundTopRight",
            "InspectModelFrameBackgroundBotLeft", "InspectModelFrameBackgroundBotRight",
            "InspectModelFrameBackgroundOverlay" }) do K.hide(_G[n]) end
    end),
})

M.add("dressup", {
    label = "Dressing room",
    frames = { "DressUpFrame", "SideDressUpFrame" },
    apply = M.window(),
})

-- The spell book's pages are content (spell icons, the talent tree art): only chrome changes.
M.add("spells", {
    label = "Spell book and talents",
    hint = "Blizzard_PlayerSpells on Forever; the talent tree art stays",
    frames = { "PlayerSpellsFrame", "SpellBookFrame", "PlayerTalentFrame", "TalentFrame" },
    apply = function(_, f)
        K.frame(f)
        K.tabs(f)
        local book = K.key(f, "SpellBookFrame")
        if book then
            K.tabs(book)
            K.walk(book)
        end
        -- Spell book side tabs (classic layout): icons in a hairline.
        for i = 1, 8 do
            local tab = _G["SpellBookSkillLineTab" .. i]
            if tab and not tab.waiSkin then
                tab.waiSkin = "sidebar"
                K.strip(tab)
                local icon = tab.GetNormalTexture and tab:GetNormalTexture()
                if icon and icon.SetTexCoord then
                    icon:SetAlpha(1)
                    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
                tab.waiBorder = K.border(tab, nil, C.line)
            end
        end
        K.walk(f)
    end,
})

M.add("stable", {
    label = "Pet stable",
    frames = { "PetStableFrame", "StableFrame" },
    apply = M.window(function()
        for i = 1, 20 do K.item(_G["PetStableStabledPet" .. i]) end
        K.item(_G.PetStableCurrentPet)
    end),
})

-- The emblem previews are textures on the frame itself: kept while the rest of its art goes.
M.add("tabard", {
    label = "Tabard designer",
    frames = { "TabardFrame" },
    apply = function(_, f)
        local keep = {}
        for _, n in ipairs({ "TabardFrameEmblemTopRight", "TabardFrameEmblemTopLeft", "TabardFrameEmblemBottomRight",
            "TabardFrameEmblemBottomLeft" }) do
            if _G[n] then keep[#keep + 1] = _G[n] end
        end
        K.frame(f, { keep = keep })
        K.walk(f)
    end,
})

-- Forever's own Legacy window (Blizzard_LegacySystem, a TitleContainer window like the rest).
M.add("legacy", {
    label = "Legacy",
    frames = { "LegacySystemFrame" },
    apply = M.window(),
})
