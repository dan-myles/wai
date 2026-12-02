-- Other addons' minimap buttons (LibDBIcon10_* and any named Button on Minimap), plus Blizzard's
-- AddonCompartmentFrame. In "flyout" mode they're gathered into a small panel that opens from a
-- button inside the ring, like ElvUI's; in "orbit" mode they're left to LibDBIcon, which circles them
-- around the map because GetMinimapShape() says ROUND.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.maps

local SIZE, GAP, PAD, COLS = 24, 4, 6, 6

-- Names on Minimap that aren't addon buttons: Blizzard's own pieces, wai's, and map pins
-- (HandyNotes, GatherMate, Questie...) that must stay on the map.
local SKIP = {
    "^Wai", "^Minimap", "^MiniMap", "^GameTimeFrame", "^TimeManager", "^QueueStatus", "^AddonCompartment",
    "^ExpansionLanding", "^GarrisonLanding", "^LFG", "^GatherMatePin", "^HandyNotes", "^QuestieFrame",
    "^TTMinimapButton", "^ZygorGuidesViewerMapIcon", "[Pp]in%d*$", "^Polestar.*[Pp]in",
}

M.collected = {}
local collected = M.collected
local flyout, toggle

local function wanted(f)
    if not (f.IsObjectType and f:IsObjectType("Button")) then return false end
    local name = f.GetName and f:GetName()
    if type(name) ~= "string" then return false end
    if name:match("^LibDBIcon10_") then return true end
    for _, p in ipairs(SKIP) do
        if name:match(p) then return false end
    end
    return true
end

-- Buttons their addon hid (LibDBIcon keeps them with db.hide set) stay out of the flyout.
local function list()
    local out = {}
    for _, b in ipairs(collected) do
        if b:IsShown() and not (b.db and b.db.hide) then out[#out + 1] = b end
    end
    return out
end

-- Flat square look in the flyout: LibDBIcon's round border and backing hidden, the icon cropped.
-- Everything changed is remembered, so orbit mode gets the addon's own look back.
local function flatten(b)
    if b.waiFlat then return end
    local s = { size = { b:GetSize() }, scale = b:GetScale(), regions = {} }
    b.waiFlat = s
    for _, key in ipairs({ "border", "background", "Border", "Background" }) do
        local r = b[key]
        if type(r) == "table" and r.IsShown and r:IsShown() then
            r:Hide()
            table.insert(s.regions, r)
        end
    end
    local icon = type(b.icon) == "table" and b.icon
    if icon then
        s.icon = { size = { icon:GetSize() }, coords = { icon:GetTexCoord() }, points = {} }
        for i = 1, icon:GetNumPoints() do s.icon.points[i] = { icon:GetPoint(i) } end
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", T.px(), -T.px())
        icon:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    b.waiBorder = b.waiBorder or E.border(b, C.line, C.inset)
    b.waiBorder:SetShown(true)
end

local function unflatten(b)
    local s = b.waiFlat
    if not s then return end
    b.waiFlat = nil
    for _, r in ipairs(s.regions) do r:Show() end
    if b.waiBorder then b.waiBorder:SetShown(false) end
    b:SetSize(s.size[1], s.size[2])
    b:SetScale(s.scale)
    if s.icon then
        b.icon:ClearAllPoints()
        for _, p in ipairs(s.icon.points) do b.icon:SetPoint(unpack(p)) end
        b.icon:SetSize(s.icon.size[1], s.icon.size[2])
        if #s.icon.coords >= 4 then b.icon:SetTexCoord(unpack(s.icon.coords)) end
    end
end

local function layout()
    local shown = list()
    local compartment = _G.AddonCompartmentFrame
    if compartment and compartment.waiFlyout and compartment:IsShown() then table.insert(shown, 1, compartment) end
    local cols = math.max(1, math.min(COLS, #shown))
    local rows = math.max(1, math.ceil(#shown / COLS))
    flyout:SetSize(PAD * 2 + cols * SIZE + (cols - 1) * GAP, PAD * 2 + rows * SIZE + (rows - 1) * GAP)
    for i, b in ipairs(shown) do
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        M.pin(b, function(self)
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", flyout, "TOPLEFT", PAD + col * (SIZE + GAP), -PAD - row * (SIZE + GAP))
        end)
    end
    toggle.count:SetText(#shown)
    toggle:SetShown(#shown > 0)
    if #shown == 0 then flyout:Hide() end
end

local function adopt(b)
    flatten(b)
    b:SetParent(flyout)
    b:SetScale(1)
    b:SetSize(SIZE, SIZE)
    b:SetFrameStrata(flyout:GetFrameStrata())
    b:SetFrameLevel(flyout:GetFrameLevel() + 2)
    -- LibDBIcon drags its buttons around the ring; in a grid that would only fight the layout.
    if b.RegisterForDrag then b:RegisterForDrag() end
end

local function release(b)
    b.waiPlace = nil
    unflatten(b)
    b:SetParent(Minimap)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    if b.RegisterForDrag then b:RegisterForDrag("LeftButton") end
    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    local name = b:GetName():match("^LibDBIcon10_(.+)$")
    if lib and name and lib.Refresh then pcall(lib.Refresh, lib, name) end
end

-- Finds new addon buttons on Minimap. Addons make them at login or later, so this runs again when
-- LibDBIcon announces one, a few seconds in, and whenever the flyout opens.
function M.collect()
    if not flyout then return end
    local known = {}
    for _, b in ipairs(collected) do known[b] = true end
    local added = false
    for _, f in ipairs({ Minimap:GetChildren() }) do
        if not known[f] and wanted(f) then
            collected[#collected + 1] = f
            known[f] = true
            added = true
            if M.db.buttons == "flyout" then adopt(f) end
        end
    end
    if added then table.sort(collected, function(a, b) return a:GetName() < b:GetName() end) end
    if M.db.buttons == "flyout" then layout() end
end

local function placeCompartment()
    local f = _G.AddonCompartmentFrame
    if not f then return end
    if M.db.buttons == "flyout" then
        f.waiFlyout = true
        adopt(f)
        return
    end
    -- Orbit mode: the compartment takes the flyout button's spot inside the ring.
    f.waiFlyout = nil
    unflatten(f)
    f:SetParent(M.holder)
    f:SetFrameStrata(M.holder:GetFrameStrata())
    f:SetFrameLevel(Minimap:GetFrameLevel() + 6)
    M.pin(f, function(self) M.around(self, M.ANGLES.buttons, 13) end)
    f:Show()
end

function M:BuildButtons()
    toggle = CreateFrame("Button", "WaiMinimapButtons", self.holder)
    toggle:SetSize(18, 18)
    toggle:SetFrameLevel(Minimap:GetFrameLevel() + 7)
    toggle:RegisterForClicks("LeftButtonUp")
    M.badge(toggle, 18)
    for i = -1, 1 do
        local dot = T.dot(toggle, 3, C.goldSoft, "OVERLAY")
        dot:SetPoint("CENTER", i * 4, 0)
    end
    toggle.count = E.text(toggle, "display", 8, C.muted)
    toggle.count:SetPoint("TOP", toggle, "BOTTOM", 0, -1)
    toggle.count:Hide() -- for tests and the agent; the dots say enough on screen
    M.toggle = toggle

    flyout = CreateFrame("Frame", "WaiMinimapFlyout", UIParent)
    flyout:SetFrameStrata("DIALOG")
    flyout:SetPoint("BOTTOMLEFT", toggle, "RIGHT", 28, 0)
    flyout:EnableMouse(true)
    flyout:SetClampedToScreen(true)
    E.panel(flyout)
    flyout:Hide()
    tinsert(UISpecialFrames, "WaiMinimapFlyout")
    M.flyout = flyout

    toggle:SetScript("OnClick", ns.core.guard(function()
        if flyout:IsShown() then return flyout:Hide() end
        M.collect()
        flyout:Show()
    end))
    toggle:SetScript("OnEnter", function(self)
        T.tooltip(self, "Addon buttons", ("%d addon buttons. Click to show them."):format(#list()))
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib and lib.RegisterCallback then
        pcall(lib.RegisterCallback, M, "LibDBIcon_IconCreated", function() C_Timer.After(0, ns.core.guard(M.collect)) end)
    end
    for _, delay in ipairs({ 1, 5 }) do C_Timer.After(delay, ns.core.guard(M.collect)) end
end

function M:UpdateButtons()
    local flyoutMode = self.db.buttons == "flyout"
    M.pin(toggle, function(t) M.around(t, M.ANGLES.buttons, 13) end)
    for _, b in ipairs(collected) do
        if flyoutMode then adopt(b) else release(b) end
    end
    placeCompartment()
    M.collect()
    if not flyoutMode then
        toggle:Hide()
        flyout:Hide()
    end
end
