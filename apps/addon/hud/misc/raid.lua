-- Raid tools: a small tab at the top of the screen when you lead or assist a group. Click it for
-- ready check, role check, target markers and party/raid convert. Every button acts only on the
-- player's click. Plain (insecure) buttons, since none of these calls are protected.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc

local WIDTH = 236
local holder, panel, convert

-- Leader or assistant flags can be secret on some units; then we don't show the tools.
local function flag(v)
    if issecretvalue(v) then return false end
    return v and true or false
end

local function leader() return flag(UnitIsGroupLeader("player")) end
local function assist()
    return leader() or (IsInRaid() and flag(UnitIsGroupAssistant and UnitIsGroupAssistant("player")))
end

local function toRaid()
    local p = C_PartyInfo
    if p and p.ConvertToRaid then return p.ConvertToRaid() end
    if ConvertToRaid then ConvertToRaid() end
end

local function toParty()
    local p = C_PartyInfo
    if p and p.ConvertToParty then return p.ConvertToParty() end
    if ConvertToParty then ConvertToParty() end
end

local function refresh()
    if not holder then return end
    local show = M.db.raid and IsInGroup() and assist()
    holder:SetShown(show and true or false)
    if not show then return panel:Hide() end
    convert.label:SetText(IsInRaid() and "Convert to party" or "Convert to raid")
    -- Only the leader converts, and a raid only fits back into a party at five or fewer.
    convert:SetDisabled(not leader() or (IsInRaid() and (GetNumGroupMembers() or 0) > 5))
end

local function button(parent, text, onClick)
    return T.button(parent, "outline", text, { width = WIDTH - 16, height = 24, size = 11, onClick = onClick })
end

local function build()
    holder = CreateFrame("Frame", "WaiRaidUtility", UIParent)
    holder:SetSize(WIDTH, 22)
    local tab = T.button(holder, "outline", "Raid tools", { width = WIDTH, height = 22, size = 11 })
    tab:SetAllPoints()
    E.mover(holder, "RaidUtility", "Raid tools", { "TOP", "TOP", -300, -4 }, { keys = { "raid" } })

    panel = CreateFrame("Frame", nil, holder)
    panel:SetPoint("TOP", holder, "BOTTOM", 0, -4)
    panel:SetSize(WIDTH, 10)
    panel:EnableMouse(true)
    E.panel(panel)
    local y = -8
    local ready = button(panel, "Ready check", function() if DoReadyCheck then DoReadyCheck() end end)
    ready:SetPoint("TOP", 0, y)
    y = y - 28
    if InitiateRolePoll then
        local roles = button(panel, "Role check", function() InitiateRolePoll() end)
        roles:SetPoint("TOP", 0, y)
        y = y - 28
    end
    -- Markers 1-8 then clear, on your target.
    local size, gap = 22, 2
    local left = (WIDTH - 9 * size - 8 * gap) / 2
    for i = 1, 9 do
        local index = i <= 8 and i or 0
        local m = CreateFrame("Button", nil, panel)
        m:SetSize(size, size)
        m:SetPoint("TOPLEFT", left + (i - 1) * (size + gap), y)
        m.border = E.border(m, C.line, C.inset)
        local icon = m:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 3, -3)
        icon:SetPoint("BOTTOMRIGHT", -3, 3)
        if index > 0 then
            icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index)
        else
            icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
        end
        E.buttonStates(m)
        m:SetScript("OnClick", ns.core.guard(function()
            if SetRaidTarget and UnitExists("target") then SetRaidTarget("target", index) end
        end))
        m:SetScript("OnEnter", function(self)
            T.tooltip(self, index > 0 and "Mark your target" or "Clear the mark", "Puts this marker over your target.")
        end)
        m:SetScript("OnLeave", function() GameTooltip:Hide() end)
        m.index = index
    end
    y = y - size - 6
    convert = button(panel, "Convert to raid", function()
        if IsInRaid() then toParty() else toRaid() end
    end)
    convert:SetPoint("TOP", 0, y)
    y = y - 28
    panel:SetHeight(-y + 4)
    panel:Hide()
    tab:SetScript("OnClick", ns.core.guard(function() panel:SetShown(not panel:IsShown()) end))
    M.raid = { holder = holder, panel = panel, tab = tab, convert = convert, ready = ready }
end

M.part("raid", function()
    build()
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD" }) do
        E.on(event, refresh)
    end
    refresh()
end, refresh)
