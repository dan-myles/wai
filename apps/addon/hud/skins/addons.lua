-- Other addons, lightly (AddOnSkins-style), each off by default. Neither has a theming API: OpenMap's
-- API is read-only by design, and Forever Leveling BiS's look is its own Settings (Theme: Modern,
-- Accent: gold). So these only recolour the edges of their windows, and only when those windows
-- already use a flat look, never their contents or saved settings.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins

-- OpenMap's floating menu wears Blizzard's map-window nine-slice over rock: a wai panel instead. The
-- map window itself is Blizzard's WorldMapFrame, which the world map skin covers.
M.add("openmap", {
    label = "OpenMap menu",
    hint = "Its floating menu as a wai panel (the map window follows the World map skin)",
    group = "addons",
    default = false,
    poll = true,
    frames = { "OpenMapMenu" },
    when = function() return M.loaded("OpenMap") end,
    apply = function(_, f)
        K.strip(f)
        for _, c in ipairs({ f:GetChildren() }) do
            -- Its nine-slice is an unnamed child; the corner piece gives it away.
            if K.key(c, "TopLeftCorner") and K.key(c, "TopRightCorner") then K.hide(c) end
        end
        E.panel(f, "panel", T.alpha(C.goldDim, 0.85))
    end,
})

-- Forever Leveling BiS builds BackdropTemplate windows. In its Modern theme they're already flat and
-- dark; their hairline turns wai's dim gold and they get wai's shadow. Its Classic theme and skins
-- (Elwynn...) are left alone.
local function modern()
    local db = rawget(_G, "ForeverLevelingBiSDB")
    local theme = type(db) == "table" and type(db.display) == "table" and db.display.theme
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
