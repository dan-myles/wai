-- The addon menu: Blizzard's addon compartment entries and other addons' minimap buttons
-- (LibDBIcon10_* and any named Button on Minimap) as one list that opens from the addons seat on the
-- rim (seats.lua). In "orbit" mode the minimap buttons are left to LibDBIcon, which circles them
-- around the map because GetMinimapShape() says ROUND; the menu keeps the compartment's entries.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.maps

local ROW, ICON, WIDTH, PAD = 22, 16, 180, 6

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

-- Blizzard's addon compartment entries ({ text, icon, func, funcOnEnter, funcOnLeave }), which
-- the menu lists itself: the compartment's own button stays hidden with MinimapCluster.
local function compartment()
    local f = _G.AddonCompartmentFrame
    local out = {}
    for _, info in ipairs(f and type(f.registeredAddons) == "table" and f.registeredAddons or {}) do
        if type(info) == "table" and type(info.text) == "string" then out[#out + 1] = info end
    end
    return out
end

local function title(b)
    local obj = type(b.dataObject) == "table" and b.dataObject
    local label = obj and obj.label
    if type(label) == "string" and label ~= "" then return label end
    local name = b:GetName()
    return name:match("^LibDBIcon10_(.+)$") or name
end

local rows = {}

local function row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, flyout)
    r:SetSize(WIDTH, ROW)
    r:RegisterForClicks("AnyUp")
    r.hot = r:CreateTexture(nil, "BACKGROUND")
    r.hot:SetAllPoints()
    r.hot:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.08)
    r.hot:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("LEFT", 4, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.label = E.text(r, "regular", 12, C.text)
    r.label:SetPoint("LEFT", ICON + 12, 0)
    r.label:SetPoint("RIGHT", -6, 0)
    r.label:SetJustifyH("LEFT")
    r:SetScript("OnClick", ns.core.guard(function(self, button)
        if self.button then
            pcall(self.button.Click, self.button, button)
        elseif self.info and type(self.info.func) == "function" then
            pcall(self.info.func, self.info.text, button, self)
        end
        flyout:Hide()
    end))
    r:SetScript("OnEnter", ns.core.guard(function(self)
        self.hot:Show()
        self.label:SetTextColor(unpack(C.gold))
        local enter = self.button and self.button:GetScript("OnEnter")
        if enter then pcall(enter, self.button) end
        if self.info and type(self.info.funcOnEnter) == "function" then pcall(self.info.funcOnEnter, self, self.info) end
    end))
    r:SetScript("OnLeave", function(self)
        self.hot:Hide()
        self.label:SetTextColor(unpack(C.text))
        local leave = self.button and self.button:GetScript("OnLeave")
        if leave then pcall(leave, self.button) end
        if self.info and type(self.info.funcOnLeave) == "function" then pcall(self.info.funcOnLeave, self, self.info) end
        GameTooltip:Hide()
    end)
    rows[i] = r
    return r
end

-- One row per entry: the compartment's first, then the gathered LibDBIcon buttons, each standing
-- in its row as the icon (it keeps its own clicks and tooltip).
local function layout()
    local entries = {}
    for _, info in ipairs(compartment()) do entries[#entries + 1] = { info = info } end
    if M.db.buttons == "flyout" then
        for _, b in ipairs(list()) do entries[#entries + 1] = { button = b } end
    end
    for i, e in ipairs(entries) do
        local r = row(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * ROW)
        r.button, r.info = e.button, e.info
        r.icon:SetShown(e.info ~= nil)
        if e.info then
            r.icon:SetTexture(e.info.icon)
            r.label:SetText(e.info.text)
        else
            local b = e.button
            r.label:SetText(title(b))
            b:SetParent(r)
            b:SetFrameLevel(r:GetFrameLevel() + 2)
            M.pin(b, function(self)
                self:ClearAllPoints()
                self:SetPoint("LEFT", self:GetParent(), "LEFT", 4, 0)
            end)
        end
        r:Show()
    end
    for i = #entries + 1, #rows do rows[i]:Hide() end
    flyout:SetSize(WIDTH + 2 * PAD, PAD * 2 + math.max(1, #entries) * ROW)
    M.entries = #entries
    toggle:SetShown(#entries > 0)
    if #entries == 0 then flyout:Hide() end
end

local function adopt(b)
    flatten(b)
    b:SetParent(flyout)
    b:SetScale(1)
    b:SetSize(ICON, ICON)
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
    layout()
end

function M:BuildButtons()
    toggle = M.seat("buttons", "addons", function(self)
        T.tooltip(self, "Addons", ("%d addon%s. Click for the list."):format(M.entries or 0, M.entries == 1 and "" or "s"))
    end)
    M.toggle = toggle
    if _G.AddonCompartmentFrame then E.kill(_G.AddonCompartmentFrame) end

    flyout = CreateFrame("Frame", "WaiMinimapFlyout", UIParent)
    flyout:SetFrameStrata("DIALOG")
    flyout:SetPoint("BOTTOMRIGHT", toggle, "TOPLEFT", -2, 2)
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

    local lib = LibStub and LibStub("LibDBIcon-1.0", true)
    if lib and lib.RegisterCallback then
        pcall(lib.RegisterCallback, M, "LibDBIcon_IconCreated", function() C_Timer.After(0, ns.core.guard(M.collect)) end)
    end
    for _, delay in ipairs({ 1, 5 }) do C_Timer.After(delay, ns.core.guard(M.collect)) end
end

function M:UpdateButtons()
    local flyoutMode = self.db.buttons == "flyout"
    for _, b in ipairs(collected) do
        if flyoutMode then adopt(b) else release(b) end
    end
    M.collect()
end
