-- Blizzard's HUD Edit Mode, taken over while the wai UI is on: every way in opens wai's edit mode
-- (movers.lua) instead, so only wai places wai's frames. With the wai UI off nothing here runs and
-- Blizzard's Edit Mode works as usual.
--
-- Why it's done this way (taint): Edit Mode's enter and exit code lays out Blizzard's system frames,
-- the action bars among them. If that code ever runs from an addon's call stack, it runs tainted and
-- whatever it writes stays tainted, which can block protected actions in combat later. So wai never
-- calls EnterEditMode/ExitEditMode and never replaces a Blizzard function. It stops Blizzard's Edit
-- Mode from opening at the three ways in:
--   1. The Esc menu button: an addon-owned button laid over Blizzard's "Edit Mode" button takes the
--      click. Blizzard's button and its script are untouched. HideUIPanel goes through Blizzard's
--      secure panel delegate, which every addon menu button relies on.
--   2. /editmode: the slash entry is wrapped (as any addon slash command, it only taints its own
--      command's dispatch).
--   3. A key bound to Edit Mode: an override binding (out of combat) clicks wai's button instead;
--      the player's own binding is left alone.
-- Anything else that still gets Blizzard's Edit Mode open (another addon calling ShowUIPanel) is
-- closed the frame after it opens, out of combat only (Edit Mode can't open in combat anyway). That
-- path runs Blizzard's exit tainted, so it's the last resort, not the way in.

local _, ns = ...
local E = ns.E
local guard = ns.core.guard

local EDIT_MODE_BINDINGS = { "TOGGLEEDITMODE", "TOGGLE_EDIT_MODE", "EDITMODE" }
-- Frames already hooked. Kept here, not as fields on Blizzard's frames: wai writes nothing into them.
local hooked = {}

local function open()
    if InCombatLockdown() then return E.print("Edit mode opens after combat.") end
    if E.unlocked() then return E.unlock(false) end
    E.unlock(true)
end
E.openEditMode = open

-- 1. The Esc menu -------------------------------------------------------------------------------------

local cover

local function isEditButton(b)
    if not (b and b.GetText and b.IsShown and b:IsShown()) then return false end
    local text = b:GetText()
    if type(text) ~= "string" then return false end
    return text == (HUD_EDIT_MODE_MENU or "Edit Mode")
end

local function findEditButton(menu)
    if _G.GameMenuButtonEditMode and _G.GameMenuButtonEditMode:IsShown() then return _G.GameMenuButtonEditMode end
    if menu.buttonPool and menu.buttonPool.EnumerateActive then
        for b in menu.buttonPool:EnumerateActive() do
            if isEditButton(b) then return b end
        end
    end
    for _, c in ipairs({ menu:GetChildren() }) do
        if c ~= cover and isEditButton(c) then return c end
    end
end

-- Hover goes on to the button underneath so it lights up as usual (its own script, or the skin's).
local function forward(script)
    return function(self, ...)
        local b = self.target
        local fn = b and b:GetScript(script)
        if fn then pcall(fn, b, ...) end
    end
end

local function coverMenu()
    local menu = GameMenuFrame
    if not menu then return end
    local b = findEditButton(menu)
    if not cover then
        cover = CreateFrame("Button", "WaiEditModeMenuCover", menu)
        -- Not part of the menu's layout: it stacks children with a layoutIndex.
        cover.ignoreInLayout = true
        cover.waiSkip = true
        cover:RegisterForClicks("AnyUp")
        cover:SetScript("OnClick", guard(function()
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION) end
            if HideUIPanel then HideUIPanel(GameMenuFrame) else GameMenuFrame:Hide() end
            open()
        end))
        cover:SetScript("OnEnter", forward("OnEnter"))
        cover:SetScript("OnLeave", forward("OnLeave"))
        cover:SetScript("OnMouseDown", forward("OnMouseDown"))
        cover:SetScript("OnMouseUp", forward("OnMouseUp"))
    end
    -- A disabled Edit Mode button (combat) stays disabled: wai's can't open in combat either.
    local usable = b and (not b.IsEnabled or b:IsEnabled() ~= false)
    cover.target = usable and b or nil
    if not usable then return cover:Hide() end
    cover:ClearAllPoints()
    cover:SetAllPoints(b)
    cover:SetFrameLevel((b:GetFrameLevel() or 1) + 5)
    cover:Show()
end

local function hookMenu()
    local menu = GameMenuFrame
    if not menu or hooked[menu] then return end
    hooked[menu] = true
    for _, method in ipairs({ "InitButtons", "Layout" }) do
        if type(menu[method]) == "function" then hooksecurefunc(menu, method, guard(coverMenu)) end
    end
    menu:HookScript("OnShow", guard(coverMenu))
    coverMenu()
end

-- 2. /editmode ----------------------------------------------------------------------------------------

local function slashKeys()
    local keys = {}
    for k, v in pairs(_G) do
        if type(k) == "string" and type(v) == "string" and k:sub(1, 6) == "SLASH_" and v:lower() == "/editmode" then
            local key = k:match("^SLASH_(.-)%d+$")
            if key then keys[key] = true end
        end
    end
    return keys
end

local function hookSlash()
    local found = false
    for key in pairs(slashKeys()) do
        if SlashCmdList[key] then
            found = true
            SlashCmdList[key] = guard(open)
        end
    end
    if not found then
        SLASH_WAIEDITMODE1 = "/editmode"
        SlashCmdList.WAIEDITMODE = guard(open)
    end
    -- The chat box caches commands it has already seen.
    if type(hash_SlashCmdList) == "table" and hash_SlashCmdList["/EDITMODE"] then
        hash_SlashCmdList["/EDITMODE"] = guard(open)
    end
end

-- 3. Key bindings ---------------------------------------------------------------------------------------

local button = CreateFrame("Button", "WaiEditModeButton", UIParent)
button:SetScript("OnClick", guard(open))

local bound = {}

local function bindKeys()
    if not (SetOverrideBindingClick and GetBindingKey) then return end
    E.afterCombat("editmode:bind", function()
        -- Only our own overrides go, key by key.
        for key in pairs(bound) do
            if SetOverrideBinding then SetOverrideBinding(button, true, key, nil) end
            bound[key] = nil
        end
        for _, command in ipairs(EDIT_MODE_BINDINGS) do
            for _, key in ipairs({ GetBindingKey(command) }) do
                if type(key) == "string" and key ~= "" then
                    SetOverrideBindingClick(button, true, key, "WaiEditModeButton")
                    bound[key] = true
                end
            end
        end
    end)
end

-- 4. Last resort -----------------------------------------------------------------------------------------

local function closeBlizzard()
    local f = EditModeManagerFrame
    if not (f and f:IsShown()) or InCombatLockdown() then return end
    if HideUIPanel then HideUIPanel(f) else f:Hide() end
    if not E.unlocked() then E.unlock(true) end
end

local function hookManager()
    local f = EditModeManagerFrame
    if not f or hooked[f] then return end
    hooked[f] = true
    local later = guard(function() C_Timer.After(0, guard(closeBlizzard)) end)
    if type(f.EnterEditMode) == "function" then hooksecurefunc(f, "EnterEditMode", later) else f:HookScript("OnShow", later) end
end

-- Called once at login, after every part has started, only when the wai UI is on.
function E.takeOverEditMode()
    hookMenu()
    hookSlash()
    hookManager()
    bindKeys()
    E.on("UPDATE_BINDINGS", bindKeys)
    -- Blizzard_GameMenu and Blizzard_EditMode can load on demand.
    E.on("ADDON_LOADED", function()
        hookMenu()
        hookManager()
    end)
end
