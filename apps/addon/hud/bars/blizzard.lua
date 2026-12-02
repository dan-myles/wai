-- Retiring Blizzard's bars once their buttons have moved out, parking the micro menu and bag bar
-- (menu.lua draws wai's own), and adopting the vehicle exit and possess bars. Bars are parked under
-- E.hidden with their events left on: the main, stance and pet bars' handlers are what update their
-- buttons (paging, forms, pet actions), so unregistering them would freeze the buttons we now show.
-- Blizzard's own layout code (Edit Mode, each bar's grid layout) still runs on the parked bars and
-- re-anchors buttons; we hook it and put them back, instead of fighting it every frame.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.bars
local guard = ns.core.guard

-- Art with nothing we need: XP/reputation bars under the main bar, the old art frame's leftovers.
local ART = {
    "StatusTrackingBarManager", "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer",
    "MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar", "MainMenuBarArtFrameBackground",
}
-- Methods Blizzard uses to lay out bars and buttons (retail Edit Mode systems and older bars).
local LAYOUT = {
    "UpdateGridLayout", "UpdateLayout", "Layout", "UpdateSystem", "ApplySystemAnchor",
    "UpdateSystemSettingNumIcons", "UpdateSystemSettingNumRows", "UpdateSystemSettingIconSize",
    "UpdateSystemSettingIconPadding", "UpdateShownButtons",
}
local MICRO = { "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton", "QuestLogMicroButton", "SocialsMicroButton", "WorldMapMicroButton", "LFGMicroButton", "MainMenuMicroButton", "HelpMicroButton" }
local BAGS = { "CharacterBag3Slot", "CharacterBag2Slot", "CharacterBag1Slot", "CharacterBag0Slot", "MainMenuBarBackpackButton", "KeyRingButton" }

local function hookAll(frame, methods, fn)
    for _, method in ipairs(methods) do
        if type(frame[method]) == "function" then hooksecurefunc(frame, method, guard(fn)) end
    end
end

-- The main bar stays alive inside wai's Bar 1 (its buttons page through it), so only its art goes:
-- textures, and child frames that aren't action buttons (end caps, borders, the page arrows).
function M.bare(f)
    E.strip(f)
    for _, child in ipairs({ f:GetChildren() }) do
        local name = child.GetName and child:GetName() or ""
        if not name:match("^ActionButton%d+$") then
            child:SetAlpha(0)
            if child.EnableMouse then child:EnableMouse(false) end
        end
    end
end

-- Parks every Blizzard bar and kills their art, then watches their layout code.
function M.retire()
    local parked = {}
    for _, def in ipairs(M.defs) do
        for _, name in ipairs(def.blizz or {}) do
            local f = _G[name]
            if f and not parked[f] then
                parked[f] = true
                if M.native[f] then
                    M.bare(f)
                elseif def.alive then
                    -- The pet bar's OnUpdate drives its buttons' range tint and autocast flashes,
                    -- and a hidden parent would stop it: keep it shown, see-through and unclickable.
                    f:SetAlpha(0)
                    if f.EnableMouse then f:EnableMouse(false) end
                else
                    f:SetParent(E.hidden)
                end
                hookAll(f, LAYOUT, M.relayout)
            end
        end
    end
    -- The classic main bar's art frame held buttons too; everything we need has left it.
    for _, name in ipairs({ "MainMenuBarArtFrame", "MicroButtonAndBagsBar" }) do
        if _G[name] then _G[name]:SetParent(E.hidden) end
    end
    for _, name in ipairs(ART) do E.kill(name) end
    M.parkMenus()
    for _, name in ipairs({ "MicroMenu", "BagsBar" }) do
        if _G[name] then hookAll(_G[name], LAYOUT, function() if not M.placing then M.parkMenus() end end) end
    end
    local pet = PetActionBar or PetActionBarFrame
    if pet and type(pet.Update) == "function" then hooksecurefunc(pet, "Update", guard(function() if M.smallStates then M.smallStates() end end)) end
    local edit = EditModeManagerFrame
    if edit then hookAll(edit, { "EnterEditMode", "ExitEditMode", "UpdateLayoutInfo" }, M.relayout) end
end

-- Micro menu and bags ------------------------------------------------------------------------------------

-- Blizzard's micro menu and bag bar go under the hidden frame; wai's own (menu.lua) click through to
-- them. Edit Mode and the vehicle UI move them about, so they're re-parked after every layout.
function M.parkMenus()
    for _, name in ipairs({ "MicroMenu", "MicroMenuContainer", "BagsBar", "MicroButtonAndBagsBar" }) do
        local f = _G[name]
        if f and f.SetParent and f:GetParent() ~= E.hidden and not (InCombatLockdown() and f:IsProtected()) then f:SetParent(E.hidden) end
    end
    for _, name in ipairs(BAGS) do
        local f = _G[name]
        if f and f.SetParent and f:GetParent() ~= E.hidden and not (InCombatLockdown() and f:IsProtected()) then f:SetParent(E.hidden) end
    end
    if not MicroMenu then
        for _, name in ipairs(MICRO_BUTTONS or MICRO) do
            local f = _G[name]
            if f and f.SetParent and f:GetParent() ~= E.hidden and not (InCombatLockdown() and f:IsProtected()) then f:SetParent(E.hidden) end
        end
    end
end

-- Vehicle exit and possess bar -------------------------------------------------------------------------

function M.adoptExtras()
    local leave = MainMenuBarVehicleLeaveButton
    local possess = PossessActionBar or PossessBarFrame
    if not (leave or possess) then return end
    M.extras = CreateFrame("Frame", "WaiVehicleExit", UIParent)
    M.extras:SetSize(31, 31)
    local function again() if not M.placing then E.afterCombat("bars:extras", M.placeExtras) end end
    if leave then
        hookAll(leave, { "Update", "UpdateSystem", "ApplySystemAnchor" }, again)
        leave:HookScript("OnShow", guard(again))
        if type(MainMenuBarVehicleLeaveButton_Update) == "function" then hooksecurefunc("MainMenuBarVehicleLeaveButton_Update", guard(again)) end
    end
    if possess then hookAll(possess, LAYOUT, again) end
    for _, name in ipairs({ "UpdateMicroButtonsParent", "MoveMicroButtons" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, guard(M.relayout)) end
    end
end

function M.placeExtras()
    local holder = M.extras
    if not holder then return end
    local leave = MainMenuBarVehicleLeaveButton
    if leave then
        leave:SetParent(holder)
        leave:ClearAllPoints()
        leave:SetAllPoints(holder)
    end
    local possess = PossessActionBar or PossessBarFrame
    if possess then
        possess:SetParent(holder)
        possess:ClearAllPoints()
        possess:SetPoint("LEFT", holder, "RIGHT", 4, 0)
    end
end
