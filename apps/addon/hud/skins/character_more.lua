-- Inspect, the dressing room, the pet stable, the tabard designer and Legacy: the same pieces as the
-- character sheet (side tabs, quality-ringed slots, model stages, wai bars) on Forever's versions of
-- these windows (Blizzard_InspectUI and Blizzard_StableUI, Camelot flavour).

local _, ns = ...
local E = ns.E
local C = E.C
local K = ns.skinKit
local H = ns.charSkin
local M = E.modules.skins

local key, hide = K.key, K.hide

local MODEL_ART = { "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft", "BackgroundBotRight", "BackgroundOverlay",
    "BGTopLeft", "BGTopRight", "BGBottomLeft", "BGBottomRight" }

local function model(scene)
    if not scene then return end
    for _, k in ipairs(MODEL_ART) do hide(key(scene, k)) end
    -- The old corner and edge art (Char-Corner-*, Char-Inner-*) are named regions of the model.
    local n = scene.GetName and scene:GetName()
    if n then
        for _, k in ipairs({ "BorderTopLeft", "BorderTopRight", "BorderBottomLeft", "BorderBottomRight", "BorderLeft", "BorderRight",
            "BorderTop", "BorderBottom", "BorderBottom2", "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft",
            "BackgroundBotRight", "BackgroundOverlay" }) do
            hide(_G[n .. k])
        end
    end
    H.stage(scene)
end

M.add("inspect", {
    label = "Inspect",
    hint = "Someone else's gear with quality rings, their PvP rank and guild",
    frames = { "InspectFrame" },
    apply = M.window(function(_, f)
        H.sideTabs(f)
        H.slots("Inspect")
        model(_G.InspectModelFrame)
        K.text(_G.InspectLevelText, "regular", 12, C.muted)
        local doll = _G.InspectPaperDollFrame
        if doll then K.strip(doll) end
        H.pvp(_G.InspectPVPFrame)
        local guild = _G.InspectGuildFrame
        if guild then
            local keep = {}
            for _, n in ipairs({ "InspectGuildFrameTabardLeftIcon", "InspectGuildFrameTabardRightIcon" }) do
                if _G[n] then keep[_G[n]] = true end
            end
            K.strip(guild, keep)
            K.text(key(guild, "guildName") or _G.InspectGuildFrameGuildName, "display", 15, C.gold)
            K.text(key(guild, "guildLevel") or _G.InspectGuildFrameGuildLevel, "regular", 12, C.muted)
            K.text(key(guild, "guildNumMembers") or _G.InspectGuildFrameGuildNumMembers, "regular", 12, C.muted)
        end
    end),
})

M.add("dressup", {
    label = "Dressing room",
    frames = { "DressUpFrame", "SideDressUpFrame" },
    apply = M.window(function(_, f)
        hide(key(f, "ModelBackground"))
        H.maxmin(key(f, "MaximizeMinimizeFrame"))
        model(key(f, "ModelScene"))
        -- The appearance list beside the model: its filigree side frame and class backdrop go, it
        -- becomes a recessed card.
        for _, k in ipairs({ "OutfitDetailsPanel", "CustomSetDetailsPanel", "SetSelectionPanel" }) do
            local panel = key(f, k)
            if panel and not panel.waiCard then
                K.strip(panel)
                H.stripChildren(panel)
                panel.waiCard = K.border(panel, nil, C.line, C.inset)
            end
        end
    end),
})

-- Stable slots: a pet icon in a hairline, gold when it's the one selected; Blizzard's slot plates go
-- (the padlock stays on locked slots).
local function stableSlot(b)
    if not b or b.waiSkin then return end
    K.item(b)
    for _, k in ipairs({ "currentGlow", "unlockedBackground", "currentBackground", "lockedBackground" }) do hide(key(b, k)) end
    K.text(key(b, "Text"), "regular", 10, C.muted)
end

M.add("stable", {
    label = "Pet stable",
    hint = "Your pets as clean slots, the model on a slate stage, happiness and experience as wai bars",
    frames = { "PetStableFrame", "StableFrame" },
    apply = M.window(function(_, f)
        for i = 1, 20 do stableSlot(_G["PetStableStabledPet" .. i]) end
        stableSlot(_G.PetStableCurrentPet)
        local scene = key(f, "modelScene")
        if scene then
            hide(key(scene, "Background"))
            model(scene)
            K.inset(key(scene, "Inset"))
        end
        for _, k in ipairs({ "BottomDividerFrame", "TopDividerFrame" }) do
            local d = key(f, k)
            if d then
                K.strip(d)
                local rule = H.rule(d)
                rule:SetPoint("LEFT")
                rule:SetPoint("RIGHT")
            end
        end
        H.bar(key(f, "expBar"))
        K.text(_G.PetStableLevelText, "display", 13, C.gold)
        K.text(_G.PetStableLoyaltyText, "regular", 12, C.muted)
        K.text(_G.PetStableSlotText, "display", 10, C.goldDim)
        K.text(_G.PetStableCostLabel, "regular", 12, C.muted)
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
        model(_G.TabardModel or key(f, "ModelScene"))
        K.walk(f)
    end,
})

-- Forever's own Legacy window (Blizzard_LegacySystem, a TitleContainer window like the rest).
M.add("legacy", {
    label = "Legacy",
    frames = { "LegacySystemFrame" },
    apply = M.window(),
})
