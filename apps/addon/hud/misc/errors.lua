-- The red error text (UIErrorsFrame): wai's font, a mover, and in combat the noisy errors you
-- already know about ("Not enough rage", "Out of range"...) are dropped. We take UI_ERROR_MESSAGE
-- from the frame and hand everything we keep to its own handler, so sounds and stacking stay
-- Blizzard's.

local _, ns = ...
local E = ns.E
local M = E.modules.misc

-- Global strings for the noise, with the English text as a fallback.
local NOISE = {
    ERR_OUT_OF_RAGE = "Not enough rage", ERR_OUT_OF_ENERGY = "Not enough energy",
    ERR_OUT_OF_MANA = "Not enough mana", ERR_OUT_OF_FOCUS = "Not enough focus",
    ERR_OUT_OF_RANGE = "Out of range.", SPELL_FAILED_OUT_OF_RANGE = "Out of range",
    ERR_SPELL_COOLDOWN = "Spell is not ready yet.", ERR_ABILITY_COOLDOWN = "Ability is not ready yet.",
    ERR_ITEM_COOLDOWN = "Item is not ready yet.", SPELL_FAILED_NOT_READY = "Not yet recovered",
    SPELL_FAILED_SPELL_IN_PROGRESS = "Another action is in progress",
    ERR_GENERIC_NO_TARGET = "You have no target.", SPELL_FAILED_NO_VALID_TARGETS = "No target",
    ERR_NO_ATTACK_TARGET = "There is nothing to attack.",
    SPELL_FAILED_TARGETS_DEAD = "Your target is dead", ERR_INVALID_ATTACK_TARGET = "You cannot attack that target.",
}

local quiet
local function noisy(msg)
    if not quiet then
        quiet = {}
        for key, text in pairs(NOISE) do
            quiet[text] = true
            if type(_G[key]) == "string" then quiet[_G[key]] = true end
        end
    end
    return quiet[msg] == true
end

-- Whether a message is dropped: only noise, only in combat, only with the option on. A secret
-- message can't be compared, so it always shows.
function M.blocked(msg)
    if not M.db.errors or not InCombatLockdown() then return false end
    if type(msg) ~= "string" or issecretvalue(msg) then return false end
    return noisy(msg)
end

local function style()
    local f = UIErrorsFrame
    if f.SetFont and not pcall(f.SetFont, f, E.media.font, M.db.errorSize, "") then
        pcall(f.SetFont, f, STANDARD_TEXT_FONT, M.db.errorSize, "")
    end
    if f.SetShadowOffset then f:SetShadowOffset(1, -1) end
    if f.SetShadowColor then f:SetShadowColor(0, 0, 0, 0.9) end
end

M.part("errors", function()
    local f = UIErrorsFrame
    if not f then return end
    style()
    M.hold(f, "Errors", "Error messages", { "TOP", "TOP", 0, -260 }, E.compact and 480 or 512, 60, { "errors", "errorSize" })
    local handler = f:GetScript("OnEvent")
    f:UnregisterEvent("UI_ERROR_MESSAGE")
    E.on("UI_ERROR_MESSAGE", function(event, kind, msg)
        if M.blocked(msg) then return end
        if handler then return handler(f, event, kind, msg) end
        f:AddMessage(msg, 1, 0.1, 0.1, 1)
    end)
end, function()
    if UIErrorsFrame then style() end
end)
