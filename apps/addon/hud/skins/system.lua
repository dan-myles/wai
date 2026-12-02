-- The game's own windows: popups, the Esc menu, the addon list, macros, key bindings, the clock,
-- settings and help, and the travel and map windows.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end

-- StaticPopup1-4: buttons are button1..4 on older clients, ButtonContainer.Button1..4 on newer.
M.add("popups", {
    label = "Popups",
    hint = "Confirmations and prompts (StaticPopup)",
    frames = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
    apply = function(_, f, path)
        K.frame(f)
        local box = K.key(f, "ButtonContainer")
        for i = 1, 4 do
            K.button(f["button" .. i] or K.key(box, "Button" .. i) or _G[path .. "Button" .. i])
        end
        K.button(f.extraButton or _G[path .. "ExtraButton"])
        K.edit(f.editBox or K.key(f, "EditBox") or _G[path .. "EditBox"])
        K.item(K.key(f, "ItemFrame") or _G[path .. "ItemFrame"], { wide = true })
        for _, coin in ipairs({ "Gold", "Silver", "Copper" }) do K.edit(_G[path .. "MoneyInputFrame" .. coin]) end
        K.walk(f)
    end,
})

-- The Esc menu (Blizzard_GameMenu): InitButtons acquires ThreeSliceButtonTemplate buttons from a pool
-- on every open, each with a layoutIndex and a section's topPadding, then the menu's vertical layout
-- stacks them edge to edge (the red art has transparent margins). Addons add their own buttons as
-- children of the menu (Polestar from the menu's buttonTemplate, mirroring its neighbour's look on
-- OnShow and after each Layout), so every pass skins every text button under the menu, pooled or
-- not, and strips them again: our hooks run after theirs since they hook at login and we after it.
local MENU = { face = "display", bare = true, pad = 3 }

-- A faded gold hairline in the middle of each section gap. Textures on the menu, never children, so
-- the menu's layout (which stacks children) never sees them.
local function dividers(f)
    f.waiDividers = f.waiDividers or {}
    -- By layoutIndex, not position: InitButtons runs before the layout places anything. Buttons an
    -- addon anchors by hand (no layoutIndex) don't open a section.
    local used, shown = 0, {}
    for _, c in ipairs({ f:GetChildren() }) do
        if c.waiSkin == "button" and c:IsShown() and type(c.layoutIndex) == "number" then shown[#shown + 1] = c end
    end
    table.sort(shown, function(a, b) return a.layoutIndex < b.layoutIndex end)
    local top = shown[1]
    for _, b in ipairs(shown) do
        local gap = type(b.topPadding) == "number" and b.topPadding or 0
        if b ~= top and gap > 0 then
            used = used + 1
            local d = f.waiDividers[used]
            if not d then
                d = { T.solid(f, "ARTWORK", C.clear), T.solid(f, "ARTWORK", C.clear) }
                T.gradient(d[1], "HORIZONTAL", T.alpha(C.goldDim, 0), C.goldDim)
                T.gradient(d[2], "HORIZONTAL", C.goldDim, T.alpha(C.goldDim, 0))
                f.waiDividers[used] = d
            end
            local y = gap / 2
            d[1]:ClearAllPoints()
            d[1]:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 8, y)
            d[1]:SetPoint("TOPRIGHT", b, "TOP", 0, y + T.px())
            d[2]:ClearAllPoints()
            d[2]:SetPoint("BOTTOMLEFT", b, "TOP", 0, y)
            d[2]:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, y + T.px())
            d[1]:Show()
            d[2]:Show()
        end
    end
    for i = used + 1, #f.waiDividers do
        f.waiDividers[i][1]:Hide()
        f.waiDividers[i][2]:Hide()
    end
end

M.add("gamemenu", {
    label = "Game menu",
    hint = "The Esc menu",
    frames = { "GameMenuFrame" },
    apply = function(_, f)
        K.frame(f)
        local function buttons()
            if f.buttonPool and f.buttonPool.EnumerateActive then
                for b in f.buttonPool:EnumerateActive() do K.button(b, MENU) end
            end
            for _, c in ipairs({ f:GetChildren() }) do
                local caption = c.GetObjectType and c:GetObjectType() == "Button" and c.GetText and c:GetText()
                if type(caption) == "string" and caption ~= "" and not c.waiSkip then K.button(c, MENU) end
                K.restrip(c)
            end
            dividers(f)
        end
        if f.InitButtons then hooksecurefunc(f, "InitButtons", guard(buttons)) end
        if f.Layout then hooksecurefunc(f, "Layout", guard(buttons)) end
        f:HookScript("OnShow", guard(buttons))
        buttons()
    end,
})

M.add("addons", {
    label = "Addon list",
    frames = { "AddonList" },
    apply = M.window(function(_, f)
        K.check(_G.AddonListForceLoad or K.key(f, "ForceLoad"))
        K.list(K.key(f, "ScrollBox"), function(row) K.check(K.key(row, "Enabled")) end)
    end),
})

-- Macro icons are pooled in the selector's ScrollBox; the popup picks a new icon.
M.add("macro", {
    label = "Macros",
    frames = { "MacroFrame", "MacroPopupFrame" },
    apply = function(_, f, path)
        if path == "MacroPopupFrame" then
            local border = K.key(f, "BorderBox")
            if border then K.strip(border) end
            K.frame(f)
            local selector = K.key(f, "IconSelector")
            if selector then K.list(K.key(selector, "ScrollBox"), function(b) K.item(b) end) end
            K.walk(f)
            return
        end
        K.frame(f)
        K.tabs(f)
        K.item(_G.MacroFrameSelectedMacroButton)
        local selector = K.key(f, "MacroSelector")
        if selector then K.list(K.key(selector, "ScrollBox"), function(b) K.item(b) end) end
        local back = _G.MacroFrameTextBackground
        if back then
            K.strip(back)
            K.hide(K.key(back, "NineSlice"))
            K.border(back, nil, C.line, C.inset)
        end
        K.paint(_G.MacroFrameText, C.text)
        K.walk(f)
    end,
})

M.add("binding", {
    label = "Key bindings",
    frames = { "KeyBindingFrame", "QuickKeybindFrame" },
    apply = M.window(),
})

M.add("timemanager", {
    label = "Clock and stopwatch",
    frames = { "TimeManagerFrame", "StopwatchFrame" },
    apply = M.window(),
})

-- Settings hosts every addon's options and the binding widgets: only its chrome and bottom
-- buttons change, the pages are left as their owners drew them.
M.add("settings", {
    label = "Settings window",
    hint = "Frame and buttons only; the pages stay as drawn",
    frames = { "SettingsPanel" },
    apply = function(_, f)
        K.frame(f)
        K.close(K.key(f, "ClosePanelButton"))
        for _, k in ipairs({ "CloseButton", "ApplyButton" }) do K.button(K.key(f, k)) end
        K.edit(K.key(f, "SearchBox"))
    end,
})

M.add("help", {
    label = "Help",
    frames = { "HelpFrame" },
    apply = function(_, f) K.frame(f) end,
})

-- Map windows: their own regions are the map, so only chrome changes and the border stays open.
local MAP = { strip = false, fill = false }

M.add("worldmap", {
    label = "World map",
    hint = "Border and title of the game's map (wai's own world map is the World map part)",
    frames = { "WorldMapFrame" },
    apply = function(_, f) K.frame(K.key(f, "BorderFrame") or f, MAP) end,
})

M.add("taxi", {
    label = "Flight master",
    frames = { "TaxiFrame", "FlightMapFrame" },
    apply = function(_, f) K.frame(K.key(f, "BorderFrame") or f, MAP) end,
})

-- The misc part replaces the loot window; then Blizzard's never shows.
M.add("loot", {
    label = "Loot",
    hint = "Only when the wai loot window isn't running",
    frames = { "LootFrame" },
    when = function() return not M.active("misc") end,
    apply = function(_, f)
        K.frame(f)
        K.list(K.key(f, "ScrollBox"), function(r)
            K.hide(K.key(r, "NameFrame"))
            K.hide(K.key(r, "BorderFrame"))
            K.item(K.key(r, "Item"), { wide = true })
        end)
        for i = 1, 4 do K.item(_G["LootButton" .. i], { wide = true }) end
        K.walk(f)
    end,
})

M.add("collections", {
    label = "Collections and journals",
    hint = "Mounts and pets, achievements, the dungeon journal",
    frames = { "CollectionsJournal", "AchievementFrame", "EncounterJournal" },
    apply = M.window(),
})
