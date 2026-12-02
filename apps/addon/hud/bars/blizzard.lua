-- Retiring Blizzard's bars once their buttons have moved out, and adopting the pieces that live on
-- them: the micro menu, the bag bar, the vehicle exit and possess bars. Bars are parked under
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
    local edit = EditModeManagerFrame
    if edit then hookAll(edit, { "EnterEditMode", "ExitEditMode", "UpdateLayoutInfo" }, M.relayout) end
end

-- Micro menu and bags ------------------------------------------------------------------------------------

local function skinBag(b)
    if not b or M.state[b] then return end
    M.state[b] = { bag = true }
    local px = T.px()
    local normal = b.GetNormalTexture and b:GetNormalTexture()
    if normal then normal:SetAlpha(0) end
    local icon = M.part(b, "icon", "IconTexture")
    if icon then
        local mask = M.part(b, "CircleMask")
        if mask and icon.RemoveMaskTexture then pcall(icon.RemoveMaskTexture, icon, mask) end
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", px, -px)
        icon:SetPoint("BOTTOMRIGHT", -px, px)
    end
    E.border(b, C.line, C.inset)
    E.buttonStates(b)
end

-- What a holder bar holds: Blizzard's container frame when there is one (retail MicroMenu, BagsBar),
-- or the loose buttons of older clients, which we lay out in a row ourselves.
local function contents(id)
    local container = id == "micro" and MicroMenu or id == "bags" and BagsBar
    if container then return container, nil end
    local names = id == "micro" and (MICRO_BUTTONS or MICRO) or BAGS
    local buttons = {}
    for _, name in ipairs(names) do
        if _G[name] then buttons[#buttons + 1] = _G[name] end
    end
    return nil, buttons
end

function M.adopt(bar)
    bar.container, bar.loose = contents(bar.def.id)
    local regions = bar.loose or { bar.container }
    for _, f in ipairs(regions) do M.watch(bar, f) end
    for _, name in ipairs(BAGS) do
        if bar.def.id == "bags" then skinBag(_G[name]) end
    end
    if bar.container then
        for _, child in ipairs({ bar.container:GetChildren() }) do M.watch(bar, child) end
        -- Its own Layout() runs whenever a button shows or hides; re-place after, never from within.
        hookAll(bar.container, LAYOUT, function()
            if M.placing or not M.built then return end
            M.placing = true
            M.placeHolder(bar)
            M.placing = false
        end)
    end
end

-- Puts a holder's contents back in it and sizes it; these frames aren't protected.
function M.placeHolder(bar)
    local db = M.db[bar.def.id]
    local f = bar.frame
    if bar.container then
        local c = bar.container
        c:SetParent(f)
        c:SetScale(db.scale)
        c:ClearAllPoints()
        c:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        local w, h = c:GetWidth() or 0, c:GetHeight() or 0
        if w <= 0 then w, h = 240, 32 end
        f:SetSize(w * db.scale, h * db.scale)
        return
    end
    local x, h = 0, 0
    for _, b in ipairs(bar.loose) do
        b:SetParent(f)
        b:SetScale(db.scale)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", x / db.scale, 0)
        x = x + ((b:GetWidth() or 0) + 2) * db.scale
        h = math.max(h, (b:GetHeight() or 0) * db.scale)
    end
    f:SetSize(math.max(x - 2 * db.scale, 1), math.max(h, 1))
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
