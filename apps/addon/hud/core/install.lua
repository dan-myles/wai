-- First run: a card offering the wai UI (it replaces the default interface, so it never turns on by
-- itself), then a short setup that picks a layout. Also the profile export/import dialogs.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C

-- Layout presets: [[layout:...]] bodies, the same thing wai sends when you ask for one.
E.presets = {
    { id = "solo", label = "Solo & dungeons", hint = "Party frames on the left, bars around the minimap.",
      layout = "reset=units; movers.Party=reset; movers.Raid=reset" },
    { id = "healer", label = "Healer", hint = "Bigger group frames in the middle, where your eyes are.",
      layout = "units.party.player=true; units.party.width=200; units.party.height=8; units.party.healthText=deficit; "
          .. "units.party.debuffs=all; units.party.debuffSize=20; units.raid.width=84; units.raid.height=40; "
          .. "units.raid.healthText=deficit; movers.Party=BOTTOM,BOTTOM,-110,262; movers.Raid=BOTTOM,BOTTOM,-220,262" },
}

local function card(name, w, h)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetPoint("CENTER", 0, 80)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    T.panel(f, 10)
    local avatar = T.portrait(f, 36, T.waiIcon)
    avatar:SetPoint("TOPLEFT", 18, -18)
    f.title = T.label(f, "display", 15, C.gold)
    f.title:SetPoint("TOPLEFT", avatar, "TOPRIGHT", 12, -2)
    f.sub = T.label(f, "regular", 11, C.muted)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.body = T.label(f, "regular", 13, C.text)
    f.body:SetPoint("TOPLEFT", 18, -74)
    f.body:SetPoint("RIGHT", -18, 0)
    f.body:SetSpacing(4)
    T.fadeIn(f, 0.2)
    return f
end

-- Login offer, once per character until answered.
function E.offer()
    local char = WaiCharDB.hud
    if char.enabled == false or char.offered then return end
    local f = card("WaiUIOffer", 420, 214)
    f.title:SetText("Meet the wai UI")
    f.sub:SetText("A new interface, built around wai")
    f.body:SetText("Unit frames, action bars, nameplates, bags, chat and the minimap, redrawn in wai's style. Tell wai how you want it (\"party frames on the left\") or drag things yourself.\n\nYou can switch back any time: type /wai.")
    local on = T.button(f, "gold", "Turn it on", { height = 30, radius = 8, onClick = function()
        E.setEnabled(nil, true)
        char.offered = true
        char.setup = true
        ReloadUI()
    end })
    on:SetPoint("BOTTOMRIGHT", -16, 16)
    local later = T.button(f, "ghost", "Not now", { height = 30, onClick = function()
        char.offered = true
        f:Hide()
        E.print("Turn it on any time: /wai, then Interface.")
    end })
    later:SetPoint("RIGHT", on, "LEFT", -8, 0)
end

-- Setup after turning it on: pick a layout. Runs once, or again from Settings or /wai setup.
local setup
function E.install()
    WaiCharDB.hud.setup = nil
    if setup then return setup:Show() end
    setup = card("WaiUISetup", 460, 300)
    setup.title:SetText("Set up the wai UI")
    setup.sub:SetText("Pick a starting layout. Change anything later.")
    setup.body:SetText("Choose how you play most. wai can rearrange it any time: just ask.")
    local y = -120
    for _, p in ipairs(E.presets) do
        local b = T.button(setup, "outline", nil, { width = 424, height = 52, radius = 8, onClick = function()
            if p.layout ~= "" then E.applyLayout(p.layout) end
            E.set("general.preset", p.id)
            setup:Hide()
            E.print(p.label .. " layout applied. /wai for options, /wai move to drag things.")
        end })
        b:SetPoint("TOPLEFT", 18, y)
        local name = T.label(b, "display", 13, C.gold)
        name:SetPoint("TOPLEFT", 14, -10)
        name:SetText(p.label)
        local hint = T.label(b, "regular", 11, C.muted)
        hint:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -5)
        hint:SetText(p.hint)
        y = y - 62
    end
    local skip = T.button(setup, "ghost", "Keep the defaults", { height = 28, onClick = function() setup:Hide() end })
    skip:SetPoint("BOTTOMRIGHT", -16, 14)
end

-- General settings every module can read: the scale and the chosen preset.
E.module("general", {
    label = "General",
    order = 1,
    defaults = { preset = "solo", fade = 0, font = 12 },
})

E.on("PLAYER_ENTERING_WORLD", function()
    if E.enabled() and WaiCharDB.hud.setup then C_Timer.After(1, ns.core.guard(E.install)) end
end)

-- Profile strings ---------------------------------------------------------------------------------------

local dialog
local function textDialog(title, hint, text, action)
    if not dialog then
        dialog = card("WaiUIProfileText", 460, 300)
        local holder = CreateFrame("Frame", nil, dialog)
        holder:SetPoint("TOPLEFT", 18, -100)
        holder:SetPoint("BOTTOMRIGHT", -18, 56)
        T.box(holder, 8, C.inset, C.line)
        local sf = CreateFrame("ScrollFrame", nil, holder)
        sf:SetPoint("TOPLEFT", 10, -8)
        sf:SetPoint("BOTTOMRIGHT", -10, 8)
        local edit = CreateFrame("EditBox", nil, sf)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(T.font("regular", 11))
        edit:SetTextColor(C.text[1], C.text[2], C.text[3])
        edit:SetWidth(400)
        edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
        sf:SetScrollChild(edit)
        dialog.edit = edit
        dialog.go = T.button(dialog, "gold", "Import", { height = 28, radius = 8 })
        dialog.go:SetPoint("BOTTOMRIGHT", -16, 14)
        local close = T.button(dialog, "ghost", "Close", { height = 28, onClick = function() dialog:Hide() end })
        close:SetPoint("RIGHT", dialog.go, "LEFT", -8, 0)
        tinsert(UISpecialFrames, "WaiUIProfileText")
    end
    dialog.title:SetText(title)
    dialog.sub:SetText(hint)
    dialog.body:SetText("")
    dialog.edit:SetText(text)
    dialog.go:SetShown(action ~= nil)
    dialog.go:SetScript("OnClick", action and ns.core.guard(function() action(dialog.edit:GetText()) end) or nil)
    dialog:Show()
    dialog.edit:SetFocus()
    dialog.edit:HighlightText()
end

function E.showExport()
    textDialog("Export profile", "Ctrl+C to copy, then share it anywhere.", E.exportProfile())
end

function E.showImport()
    textDialog("Import profile", "Paste a wai UI profile string.", "", function(text)
        local ok, result = E.importProfile(text)
        if not ok then return E.print(result) end
        dialog:Hide()
        E.print("Imported as \"" .. result .. "\".")
    end)
end
