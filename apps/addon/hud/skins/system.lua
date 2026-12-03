-- The game's own windows: popups and dialogs, the Esc menu, settings and key bindings, the addon
-- list, macros, the clock, the colour picker, help, popup menus, and the travel and map windows.
-- (Chat settings are social.lua's, with the channels.) Settings and the binding UI are the most taint-sensitive frames in the game: only
-- textures, fonts and colours change there, rows are reached through ScrollBox post-hooks, and no
-- Blizzard method is replaced or called beyond reading state.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end
local key = K.key

-- The confirm action of a dialog is the one gold button (DESIGN.md: gold marks the primary action).
local PRIMARY = { primary = true }
-- Settings rows read like wai's own settings: switches, not boxes.
local TOGGLES = { check = { style = "toggle" } }

-- Dialog body text in Geist off-white.
local function body(fs)
    if fs then K.text(fs, "regular", 13, C.text) end
end

-- StaticPopup1-4: buttons are button1..4 on older clients, ButtonContainer.Button1..4 on newer.
M.add("popups", {
    label = "Popups",
    hint = "Confirmations and prompts (StaticPopup)",
    frames = { "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
    apply = function(_, f, path)
        K.frame(f)
        local box = key(f, "ButtonContainer")
        for i = 1, 4 do
            K.button(key(f, "button" .. i) or key(box, "Button" .. i) or _G[path .. "Button" .. i], i == 1 and PRIMARY or nil)
        end
        K.button(key(f, "extraButton") or _G[path .. "ExtraButton"])
        K.close(_G[path .. "CloseButton"])
        body(key(f, "text") or key(f, "Text") or _G[path .. "Text"])
        K.edit(key(f, "editBox") or key(f, "EditBox") or _G[path .. "EditBox"])
        K.item(key(f, "ItemFrame") or _G[path .. "ItemFrame"], { wide = true })
        for _, coin in ipairs({ "Gold", "Silver", "Copper" }) do K.edit(_G[path .. "MoneyInputFrame" .. coin]) end
        K.walk(f)
    end,
})

-- Small dialogs over cinematics and movies.
M.add("dialogs", {
    label = "Dialogs",
    hint = "Skip-cinematic and other small dialogs",
    frames = { "CinematicFrameCloseDialog", "MovieFrame.CloseDialog" },
    apply = function(_, f)
        K.frame(f)
        body(key(f, "Text"))
        K.button(key(f, "ConfirmButton") or _G.CinematicFrameCloseDialogConfirmButton, PRIMARY)
        K.walk(f)
    end,
})

-- Popup menus: every dropdown list and right-click menu (the retail Menu system), and the legacy
-- DropDownList frames some Blizzard dropdowns still open.
M.add("menus", {
    label = "Menus",
    hint = "Dropdown lists and right-click menus",
    frames = { "Menu", "DropDownList1" },
    apply = function(_, _, path)
        if path == "Menu" then K.menus() else K.dropdownLists() end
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

-- Settings ------------------------------------------------------------------------------------------
-- SettingsPanel (SettingsFrameTemplate): the title lives in its NineSlice, Game and AddOns are top
-- tabs a radio group selects, the category list and the settings list are ScrollBoxes of pooled rows.
-- Addon pages drawn on a canvas (SettingsCanvas) belong to their addons and are left alone; rows built
-- from Blizzard's templates (any addon's vertical layout too) get wai's controls.

-- A settings row: its label, then its controls (switches, sliders, dropdowns with steppers, buttons,
-- and on the Keybindings page the two binding slots).
local function settingRow(row)
    local title = key(row, "Title")
    if title and not key(row, "Text") then
        -- A section header.
        K.text(title, "display", 13, C.gold)
        K.divider(row, 2, true, 0)
    end
    K.label(key(row, "Text"))
    K.label(key(row, "Label"))
    for _, k in ipairs({ "Button1", "Button2" }) do K.button(key(row, k)) end
    local control = key(row, "Control")
    if control then
        K.stepper(key(control, "DecrementButton"), "left")
        K.stepper(key(control, "IncrementButton"), "right")
    end
    K.walk(row, TOGGLES)
end

-- A category in the left list: headers (Game, AddOns) a goldDim label over a faded line; entries a
-- Geist label with Blizzard's selected/hover bar turned gold and the expand arrow goldSoft.
local function categoryRow(row)
    local label = key(row, "Label")
    local plate = key(row, "Background")
    if plate then
        K.hide(plate)
        if label then K.text(label, "display", 11, C.goldDim) end
        K.divider(row, 2, true, 4)
        return
    end
    local bar = key(row, "Texture")
    if bar then
        if bar.SetDesaturated then bar:SetDesaturated(true) end
        E.paint(bar, T.alpha(C.gold, 0.45))
    end
    K.label(label, 12)
    local toggle = key(row, "Toggle")
    if toggle then
        for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture" }) do
            local t = toggle[g] and toggle[g](toggle)
            if t then
                if t.SetDesaturated then t:SetDesaturated(true) end
                E.paint(t, C.goldSoft)
            end
        end
        K.hide(toggle.GetHighlightTexture and toggle:GetHighlightTexture())
    end
    K.wash(row)
end

M.add("settings", {
    label = "Settings window",
    hint = "Options, key bindings and the category list (addon-drawn pages stay as drawn)",
    frames = { "SettingsPanel" },
    apply = function(_, f)
        K.frame(f)
        K.close(key(f, "ClosePanelButton"))
        K.button(key(f, "CloseButton"))
        K.button(key(f, "ApplyButton"))
        K.edit(key(f, "SearchBox"))
        for _, k in ipairs({ "GameTab", "AddOnsTab" }) do
            K.tab(key(f, k), { box = { 3, -14, -3, -6 }, watch = true })
        end
        local categories = key(f, "CategoryList")
        if categories then
            K.strip(categories)
            local edge = T.solid(categories, "BACKGROUND", C.line)
            edge:SetWidth(T.px())
            edge:SetPoint("TOPRIGHT", 0, 0)
            edge:SetPoint("BOTTOMRIGHT", 0, 0)
            K.scroll(key(categories, "ScrollBar"))
            K.list(key(categories, "ScrollBox"), categoryRow)
        end
        local container = key(f, "Container")
        if not container then return end
        K.strip(container)
        local list = key(container, "SettingsList")
        if not list then return end
        K.strip(list)
        local header = key(list, "Header")
        if header then
            K.strip(header)
            K.text(key(header, "Title"), "display", 15, C.gold)
            K.divider(header, 0, true, 0)
            K.walk(header, TOGGLES)
        end
        K.scroll(key(list, "ScrollBar"))
        K.list(key(list, "ScrollBox"), settingRow)
    end,
})

-- The old binding window (pre-Settings clients) and Quick Keybind mode.
M.add("binding", {
    label = "Key bindings",
    hint = "Quick Keybind mode (bindings themselves are in the Settings window)",
    frames = { "KeyBindingFrame", "QuickKeybindFrame" },
    apply = M.window(function(_, f)
        body(key(f, "InstructionText"))
        K.button(key(f, "OkayButton"), PRIMARY)
    end),
})

-- Addon list rows: a crisp box per addon, titles in Geist keeping Blizzard's state colours (gold
-- enabled turns off-white; grey disabled and red errors stay), a gold wash on hover.
M.add("addons", {
    label = "Addon list",
    frames = { "AddonList" },
    apply = M.window(function(_, f)
        K.check(_G.AddonListForceLoad or key(f, "ForceLoad"))
        K.button(_G.AddonListOkayButton or key(f, "OkayButton"), PRIMARY)
        K.list(key(f, "ScrollBox"), function(row)
            K.check(key(row, "Enabled"))
            K.button(key(row, "LoadAddonButton"))
            K.label(key(row, "Title"), 12)
            K.label(key(row, "Status"), 11, C.muted)
            K.label(key(row, "Reload"), 11, C.muted)
            K.wash(row)
        end)
    end),
})

-- Macros: the window, the macro grid (pooled in its selector's ScrollBox), the editor; and the icon
-- picker popup (IconSelectorPopupFrameTemplate) with its own grid, name field and selected icon.
-- The slot art behind each icon goes whatever its key (the client's cell templates differ by build):
-- every background or border texture but the icon, before the kit draws its own there.
local function iconCell(b)
    if not b or b.waiSkin then return end
    local icon = K.icon(b)
    for _, r in ipairs({ b:GetRegions() }) do
        local layer = r.GetDrawLayer and r:GetDrawLayer()
        if r ~= icon and r.GetObjectType and r:GetObjectType() == "Texture" and (layer == "BACKGROUND" or layer == "BORDER") then
            K.hide(r)
        end
    end
    K.item(b)
    K.wash(b, 0.14)
end

-- Every icon cell under a window, however its grid is built (ScrollBox selector, MacroButton1..n):
-- buttons with an icon and a selection texture, or the old numbered macro buttons. Re-run as the grid
-- fills, since cells are made lazily.
local function cells(f, depth)
    depth = depth or 0
    if not f or not f.GetChildren or depth > 8 then return end
    for _, c in ipairs({ f:GetChildren() }) do
        if not c.waiSkip and not (c.IsForbidden and c:IsForbidden()) and not K.secure(c) then
            local t = c.GetObjectType and c:GetObjectType()
            local n = c.GetName and c:GetName() or ""
            local isCell = (t == "Button" or t == "CheckButton") and K.icon(c)
                and (key(c, "SelectedTexture") or tostring(n):find("MacroButton%d+$"))
            if isCell then iconCell(c) else cells(c, depth + 1) end
        end
    end
end

M.add("macro", {
    label = "Macros",
    frames = { "MacroFrame", "MacroPopupFrame" },
    apply = function(_, f, path)
        if path == "MacroPopupFrame" then
            local border = key(f, "BorderBox")
            if border then
                K.strip(border)
                local area = key(border, "SelectedIconArea")
                local picked = area and key(area, "SelectedIconButton")
                K.item(picked)
                local about = area and key(area, "SelectedIconText")
                if about then
                    K.text(key(about, "SelectedIconHeader"), "display", 12, C.gold)
                    K.text(key(about, "SelectedIconDescription"), "regular", 11, C.muted)
                end
                K.text(key(border, "EditBoxHeaderText"), "display", 11, C.goldDim)
                K.text(key(border, "IconSelectionText"), "display", 11, C.goldDim)
                K.edit(key(border, "IconSelectorEditBox"))
                K.button(key(border, "OkayButton"), PRIMARY)
                K.button(key(border, "CancelButton"))
            end
            K.frame(f)
            local selector = key(f, "IconSelector")
            if selector then
                K.scroll(key(selector, "ScrollBar"))
                K.list(key(selector, "ScrollBox"), iconCell)
            end
            f:HookScript("OnShow", guard(function() cells(f) end))
            cells(f)
            K.walk(f)
            return
        end
        K.frame(f)
        K.tabs(f)
        f:HookScript("OnShow", guard(function() cells(f) end))
        K.hook("MacroFrame_Update", function() cells(f) end)
        K.item(_G.MacroFrameSelectedMacroButton)
        K.text(_G.MacroFrameSelectedMacroName, "display", 13, C.gold)
        K.text(_G.MacroFrameCharLimitText, "regular", 11, C.muted)
        K.text(_G.MacroFrameEnterMacroText, "display", 11, C.goldDim)
        local selector = key(f, "MacroSelector")
        if selector then K.list(key(selector, "ScrollBox"), iconCell) end
        -- The bar between the grid and the editor, as a faded gold line.
        local bar = _G.MacroHorizontalBarLeft
        if bar then
            local d = T.fadedLine(f, C.goldDim)
            d.waiSkip = true
            d:SetPoint("LEFT", bar, "LEFT", 4, 0)
            d:SetPoint("RIGHT", f, "RIGHT", -8, 0)
        end
        local back = _G.MacroFrameTextBackground
        if back then
            K.strip(back)
            K.border(back, nil, C.line, C.inset)
        end
        K.paint(_G.MacroFrameText, C.text)
        cells(f)
        K.walk(f)
    end,
})

-- The clock (alarm time dropdowns, switches, the stopwatch toggle) and the stopwatch, whose title
-- tab sits above its body.
M.add("timemanager", {
    label = "Clock and stopwatch",
    frames = { "TimeManagerFrame", "StopwatchFrame" },
    apply = function(_, f, path)
        if path == "StopwatchFrame" then
            K.strip(f)
            E.panel(f, "panel", T.alpha(C.goldDim, 0.85))
            local tab = _G.StopwatchTabFrame
            if tab then
                K.strip(tab)
                K.border(tab, nil, T.alpha(C.goldDim, 0.85), C.bg)
            end
            K.text(_G.StopwatchTitle, "display", 12, C.gold)
            K.close(_G.StopwatchCloseButton)
            return
        end
        K.frame(f)
        K.iconCheck(_G.TimeManagerStopwatchCheck)
        K.walk(f)
    end,
})

-- The colour picker: a dialog around the game's colour wheel. On clients where the picker is itself
-- the ColorSelect, its wheel and value textures are content and stay.
M.add("colorpicker", {
    label = "Colour picker",
    frames = { "ColorPickerFrame", "OpacityFrame" },
    apply = function(_, f)
        local keep = {}
        if f:GetObjectType() == "ColorSelect" then
            for _, g in ipairs({ "GetColorWheelTexture", "GetColorWheelThumbTexture", "GetColorValueTexture", "GetColorValueThumbTexture" }) do
                local t = f[g] and f[g](f)
                if t then keep[#keep + 1] = t end
            end
        end
        K.frame(f, { keep = keep })
        local content = key(f, "Content")
        if content then K.edit(key(content, "HexBox")) end
        local footer = key(f, "Footer")
        if footer then
            K.button(key(footer, "OkayButton"), PRIMARY)
            K.button(key(footer, "CancelButton"))
        end
        K.button(_G.ColorPickerOkayButton, PRIMARY)
        K.walk(f)
    end,
})

M.add("help", {
    label = "Help",
    frames = { "HelpFrame" },
    apply = M.window(),
})

-- Map windows: their own regions are the map, so only chrome changes and the border stays open.
local MAP = { strip = false, fill = false }

M.add("worldmap", {
    label = "World map",
    hint = "Border and title of the game's map (wai's own world map is the World map part)",
    frames = { "WorldMapFrame" },
    apply = function(_, f) K.frame(key(f, "BorderFrame") or f, MAP) end,
})

-- The misc part removes the loot window (loot goes to its feed); then Blizzard's never shows.
M.add("loot", {
    label = "Loot",
    hint = "Only when \"No loot window\" is off (Loot & misc)",
    frames = { "LootFrame" },
    when = function() return not (M.active("misc") and E.db.misc and E.db.misc.loot) end,
    apply = function(_, f)
        K.frame(f)
        K.list(key(f, "ScrollBox"), function(r)
            K.hide(key(r, "NameFrame"))
            K.hide(key(r, "BorderFrame"))
            K.item(key(r, "Item"), { wide = true })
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

-- Dev mode: Forever's own layouts of these windows, for checking the skins against.
K.devDump({ "SettingsPanel", "AddonList", "MacroFrame", "MacroPopupFrame", "QuickKeybindFrame", "TimeManagerFrame",
    "StopwatchFrame", "ColorPickerFrame", "StaticPopup1", "HelpFrame", "GameMenuFrame" })
