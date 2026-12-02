-- Other addons, lightly (AddOnSkins-style), each off by default. Forever Leveling BiS has no theming
-- API (its look is its own Settings: Theme Modern, Accent gold), so this only recolours the edges of
-- its windows, and only when they already use a flat look, never their contents or saved settings.

local _, ns = ...
local E = ns.E
local C = E.C
local M = E.modules.skins

-- Forever Leveling BiS builds BackdropTemplate windows. In its Modern theme they're already flat and
-- dark; their hairline turns wai's dim gold and they get wai's shadow. Its Classic theme and skins
-- (Elwynn...) are left alone.
local function modern()
    local db = rawget(_G, "ForeverLevelingBiSDB")
    -- No saved settings yet means its default theme, Modern.
    if type(db) ~= "table" or type(db.display) ~= "table" then return true end
    local theme = db.display.theme
    return theme == nil or theme == "modern"
end

M.add("flbis", {
    label = "Forever Leveling BiS",
    hint = "Gold edges on its window in its Modern theme",
    group = "addons",
    default = false,
    poll = true,
    frames = { "ForeverLevelingBiSFrame", "ForeverLevelingBiSQuestPanel" },
    when = function() return M.loaded("ForeverLevelingBiS") and modern() end,
    apply = function(_, f)
        if not f.SetBackdropBorderColor then return end
        local c = C.goldDim
        f:SetBackdropBorderColor(c[1], c[2], c[3], 0.85)
        E.shadow(f)
    end,
})
