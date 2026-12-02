-- Chat: Blizzard's chat frames restyled in place, never replaced, so chat addons, link handlers and
-- wai's own hooks (ask.lua reads CHAT_MSG_* events and hooks SetItemRef / HandleModifiedItemClick)
-- keep working. The frames lose their art and sit on the "Chat" mover in the bottom-left corner:
-- boxless until hovered, docked tabs in one even row of wai tabs, the edit box a wai field only while
-- you type, and the whole chat fading out when nothing happens. Message rewriting, history and the
-- copy box are in text.lua.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local guard = ns.core.guard

local TABS = 22 -- room for the tab strip at the top of the holder
local TAB_PAD, TAB_GAP = 8, 8 -- each tab is its text plus TAB_PAD a side; TAB_GAP between tabs

local M = E.module("chat", {
    label = "Chat",
    order = 55,
    defaults = {
        width = 340, height = 130,
        boxless = true, hideButtons = true, editBox = "below", dockAll = true,
        font = "geist", size = 13, outline = false,
        classNames = true, shortChannels = true, urls = true, timestamps = "off",
        fade = true, fadeTime = 30, idle = true, idleTime = 20, sticky = true, whisperSound = "off",
        history = { enabled = true, lines = 50, party = true, guild = true, whisper = true, say = false, channels = false },
    },
    options = {
        { title = "Look", rows = {
            { key = "width", type = "range", min = 200, max = 800, step = 1, label = "Width", hint = "How wide the chat is." },
            { key = "height", type = "range", min = 80, max = 500, step = 1, label = "Height", hint = "How tall the chat is, tabs included." },
            { key = "boxless", type = "toggle", label = "Boxless", hint = "No background until you hover the chat." },
            { key = "hideButtons", type = "toggle", label = "Hide chat buttons", hint = "Hides the menu, channel, social and scroll buttons." },
            { key = "editBox", type = "select", values = { { "below", "Below" }, { "above", "Above" } }, label = "Typing box", hint = "Where the box you type in sits." },
            { key = "dockAll", type = "toggle", label = "One tab row", hint = "At login, chat windows floating on their own join the tab row." },
        } },
        { title = "Text", rows = {
            { key = "font", type = "select", values = { { "geist", "Geist" }, { "friz", "Friz" } }, label = "Font", hint = "Geist reads easier; Friz looks like the game." },
            { key = "size", type = "range", min = 9, max = 20, step = 1, label = "Text size" },
            { key = "outline", type = "toggle", label = "Outline", hint = "A thin outline instead of a shadow, for busy backgrounds." },
            { key = "classNames", type = "toggle", label = "Class-coloured names", hint = "Names in chat take their class colour." },
            { key = "shortChannels", type = "toggle", label = "Short channel names", hint = "[1. General] becomes [G], [Guild] becomes [G], [Party] becomes [P]." },
            { key = "urls", type = "toggle", label = "Clickable links", hint = "Web addresses in chat open a box you can copy them from." },
            { key = "timestamps", type = "select", values = { { "off", "Off" }, { "24", "21:47" }, { "24s", "21:47:05" }, { "12", "9:47 PM" } }, label = "Timestamps", hint = "Skipped while the game's own timestamps are on." },
        } },
        { title = "Behaviour", rows = {
            { key = "fade", type = "toggle", label = "Fade old messages", hint = "Messages fade out after a while; scroll or hover to see them again." },
            { key = "fadeTime", type = "range", min = 5, max = 300, step = 5, label = "Fade after (seconds)" },
            { key = "idle", type = "toggle", label = "Fade when idle", hint = "The whole chat fades out while nobody types, nothing new arrives and the mouse is away. A message, hovering or Enter brings it back." },
            { key = "idleTime", type = "range", min = 5, max = 120, step = 5, label = "Fade when idle after (seconds)" },
            { key = "sticky", type = "toggle", label = "Sticky channels", hint = "The typing box remembers the last channel you used, including whispers." },
            { key = "whisperSound", type = "select", values = { { "off", "Off" }, { "tell", "Tell" }, { "bell", "Bell" }, { "ping", "Ping" } }, label = "Whisper sound", hint = "An extra sound when someone whispers you." },
        } },
        { title = "History", rows = {
            { key = "history.enabled", type = "toggle", label = "Keep chat history", hint = "Shows your last messages again, dimmed, after a reload or login. Stays on this computer." },
            { key = "history.lines", type = "range", min = 10, max = 200, step = 10, label = "Lines kept" },
            { key = "history.party", type = "toggle", label = "Party and raid" },
            { key = "history.guild", type = "toggle", label = "Guild and officer" },
            { key = "history.whisper", type = "toggle", label = "Whispers" },
            { key = "history.say", type = "toggle", label = "Say, yell and emotes" },
            { key = "history.channels", type = "toggle", label = "Public channels", hint = "General, Trade and other numbered channels." },
        } },
    },
})

local FONTS = { geist = T.MEDIA .. "Geist-Regular.ttf", friz = E.media.font }
local TEXTURES = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture", "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }
-- Blizzard's chat buttons that the "Hide chat buttons" option removes (and can put back). The dock's
-- overflow arrow is one: our tab row has no scrolling strip for it to page.
local BUTTONS = { "GeneralDockManagerOverflowButton", "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "TextToSpeechButtonFrame" }

local holder
local tabs, boxes = {}, {}
local placing, pending = false, false

-- A Blizzard frame's part: the key on the frame when it's a real region, else the global
-- "<FrameName><Suffix>" (classic-era frames only have the global names).
local function part(f, key, suffix)
    local v = key and f[key]
    if type(v) == "table" then return v end
    local name = f.GetName and f:GetName()
    return name and _G[name .. suffix] or nil
end

function M.frames()
    local out = {}
    for _, name in ipairs(type(CHAT_FRAMES) == "table" and CHAT_FRAMES or {}) do
        if _G[name] then out[#out + 1] = _G[name] end
    end
    if #out == 0 then
        for i = 1, NUM_CHAT_WINDOWS or 10 do
            if _G["ChatFrame" .. i] then out[#out + 1] = _G["ChatFrame" .. i] end
        end
    end
    return out
end

-- The chat frame the player is looking at.
function M.selected()
    if FCFDock_GetSelectedWindow and GENERAL_CHAT_DOCK then
        local ok, f = pcall(FCFDock_GetSelectedWindow, GENERAL_CHAT_DOCK)
        if ok and f then return f end
    end
    return DEFAULT_CHAT_FRAME or ChatFrame1
end

local function setFont(obj, db)
    if not (obj and obj.SetFont) then return end
    local flags = db.outline and "OUTLINE" or ""
    if not obj:SetFont(FONTS[db.font] or E.media.font, db.size, flags) then obj:SetFont(STANDARD_TEXT_FONT, db.size, flags) end
    if obj.SetShadowOffset then
        obj:SetShadowOffset(db.outline and 0 or 1, db.outline and 0 or -1)
        obj:SetShadowColor(0, 0, 0, 0.9)
    end
end

-- Moves a Blizzard frame out of sight without unregistering it, so turning the option off can
-- bring it back.
local function stash(f, hide)
    if type(f) ~= "table" or not f.SetParent then return end
    if hide then
        if not f.waiParent then f.waiParent = f:GetParent() end
        f:SetParent(E.hidden)
    elseif f.waiParent then
        f:SetParent(f.waiParent)
        f.waiParent = nil
    end
end

-- Tabs -------------------------------------------------------------------------------------------

local function active(chat)
    if chat.isDocked and GENERAL_CHAT_DOCK then return M.selected() == chat end
    return chat:IsShown()
end

-- Active: gold Friz with the goldSoft underline. Unread: gold, pulsing (the driver sets alpha).
-- Otherwise muted, lifting to text colour on hover.
function M.paintTab(tab)
    local on = active(tab.waiChat)
    if on then tab.waiUnread = nil end
    local c = (on or tab.waiUnread) and C.gold or (tab:IsMouseOver() and C.text or C.muted)
    if tab.waiText then
        tab.waiText:SetTextColor(c[1], c[2], c[3])
        if not tab.waiUnread then tab.waiText:SetAlpha(1) end
    end
    tab.waiLine:SetShown(on)
end

function M.paintTabs()
    for _, tab in ipairs(tabs) do M.paintTab(tab) end
end

local function styleTab(chat)
    local tab = _G[(chat:GetName() or "") .. "Tab"]
    if not tab or tab.waiLine then return end
    E.strip(tab)
    tab.waiChat = chat
    tab.waiText = part(tab, "Text", "Text")
    if tab.waiText then
        tab.waiText:SetFontObject(T.font("display", 12))
        tab.waiText:SetShadowOffset(1, -1)
        tab.waiText:SetShadowColor(0, 0, 0, 0.9)
    end
    tab.waiLine = T.solid(tab, "OVERLAY", C.goldSoft)
    tab.waiLine:SetHeight(2)
    local anchor = tab.waiText or tab
    tab.waiLine:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    tab.waiLine:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -3)
    tab:HookScript("OnEnter", guard(function(self) M.paintTab(self) end))
    tab:HookScript("OnLeave", guard(function(self) M.paintTab(self) end))
    tabs[#tabs + 1] = tab
end

-- The docked windows in dock order.
local function docked()
    if FCFDock_GetChatFrames and GENERAL_CHAT_DOCK then
        local ok, list = pcall(FCFDock_GetChatFrames, GENERAL_CHAT_DOCK)
        if ok and type(list) == "table" and #list > 0 then return list end
    end
    local out = {}
    for _, chat in ipairs(M.frames()) do
        if chat.isDocked then out[#out + 1] = chat end
    end
    return out
end

-- Blizzard's dock sizes tabs for its own font and splits them into fixed tabs and a scrolling strip
-- after them (the gap, and a second row once it overflows). After each of its updates the docked
-- tabs go in one row across the top of the holder, each as wide as its text. They're parented to our
-- strip so the strip's clipping can't hide them and the idle fade carries them; Blizzard parents them
-- back on its next update and we follow it again.
function M.layoutTabs()
    if not holder then return end
    local inRow = {}
    local x = 0
    for _, chat in ipairs(docked()) do
        local tab = _G[(chat:GetName() or "") .. "Tab"]
        if tab and tab.waiLine and tab:IsShown() then
            inRow[tab] = true
            if tab:GetParent() ~= holder.tabs then tab:SetParent(holder.tabs) end
            local w = math.ceil(tab.waiText and tab.waiText:GetStringWidth() or 40) + TAB_PAD * 2
            tab:ClearAllPoints()
            tab:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", x, -TABS)
            tab:SetSize(w, TABS)
            if tab.waiText then
                tab.waiText:ClearAllPoints()
                tab.waiText:SetPoint("CENTER", tab, "CENTER", 0, 1)
            end
            x = x + w + TAB_GAP
        end
    end
    -- A tab dragged out of the dock goes back to its own window.
    for _, tab in ipairs(tabs) do
        if not inRow[tab] and tab:GetParent() == holder.tabs then tab:SetParent(UIParent) end
    end
end

-- Windows the player left floating (a Party window over the chat) join the tab row. Once per login and
-- when the option is turned on, so a tab dragged out afterwards stays out.
function M.dockAll()
    if not (M.db.dockAll and FCF_DockFrame) then return end
    for _, chat in ipairs(M.frames()) do
        if chat ~= ChatFrame1 and not chat.isDocked and chat:IsShown() then
            pcall(FCF_DockFrame, chat, #docked() + 1, false)
        end
    end
end

local function flash(chat, on)
    local tab = type(chat) == "table" and chat.GetName and _G[(chat:GetName() or "") .. "Tab"]
    if not (tab and tab.waiLine) then return end
    tab.waiUnread = on or nil
    M.paintTab(tab)
end

-- Edit box -----------------------------------------------------------------------------------------

local function styleBox(chat)
    local box = part(chat, "editBox", "EditBox")
    if not box or box.waiBorder then return end
    E.strip(box)
    box.waiChat = chat
    box.waiBorder = E.border(box, C.line, T.alpha(C.inset, 0.92))
    -- Classic chat style keeps the box shown while nobody types: only the focused box has a field.
    box.waiBorder:SetShown(false)
    box.waiHeader = part(box, "header", "Header")
    if box.SetTextInsets then box:SetTextInsets(8, 8, 0, 0) end
    box:HookScript("OnEditFocusGained", guard(function(self)
        self.waiBorder:SetShown(true)
        self.waiBorder:SetBorder(C.goldSoft)
        M.wake()
    end))
    box:HookScript("OnEditFocusLost", guard(function(self)
        self.waiBorder:SetBorder(C.line)
        self.waiBorder:SetShown(false)
        M.wake()
    end))
    boxes[#boxes + 1] = box
end

local function placeBox(box, db)
    local chat = box.waiChat
    box:ClearAllPoints()
    if db.editBox == "above" then
        box:SetPoint("BOTTOMLEFT", chat, "TOPLEFT", 0, TABS + 4)
        box:SetPoint("BOTTOMRIGHT", chat, "TOPRIGHT", 0, TABS + 4)
    else
        box:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -4)
        box:SetPoint("TOPRIGHT", chat, "BOTTOMRIGHT", 0, -4)
    end
    box:SetHeight(22)
    setFont(box, db)
    setFont(box.waiHeader, db)
end

-- Frames ---------------------------------------------------------------------------------------------

-- Plain scroll is one line, ctrl three, shift jumps to the top or bottom.
local function wheel(self, delta)
    if IsShiftKeyDown() then
        if delta > 0 then self:ScrollToTop() else self:ScrollToBottom() end
        return
    end
    for _ = 1, IsControlKeyDown() and 3 or 1 do
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end
end

local function style(chat)
    if chat.waiStyled then return end
    chat.waiStyled = true
    local name = chat:GetName() or ""
    E.strip(chat)
    for _, suffix in ipairs(type(CHAT_FRAME_TEXTURES) == "table" and CHAT_FRAME_TEXTURES or TEXTURES) do
        local tex = _G[name .. suffix]
        if tex and tex.SetTexture then
            tex:SetTexture(nil)
            tex:SetAlpha(0)
        end
    end
    local buttons = part(chat, "buttonFrame", "ButtonFrame")
    if buttons then E.strip(buttons) end
    if chat.SetClampRectInsets then chat:SetClampRectInsets(0, 0, 0, 0) end
    -- Blizzard's own wheel handler scrolls too; replacing it (not hooking) avoids double scrolling.
    if chat.EnableMouseWheel then chat:EnableMouseWheel(true) end
    chat:SetScript("OnMouseWheel", guard(wheel))
    styleTab(chat)
    styleBox(chat)
    M.hookLinks(chat)
end

-- ChatFrame1 sits inside the holder under the tab strip; docked frames are anchored to it by
-- Blizzard, so they follow. Saving the position keeps Blizzard's restore code from moving it back.
local function place()
    local chat = ChatFrame1
    if not (chat and holder) then return end
    if chat.IsProtected and chat:IsProtected() and InCombatLockdown() then return E.afterCombat("chat:place", place) end
    placing = true
    if chat.SetMovable then chat:SetMovable(true) end
    if chat.SetUserPlaced then chat:SetUserPlaced(true) end
    chat:ClearAllPoints()
    chat:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
    chat:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -TABS)
    if FCF_SavePositionAndDimensions then pcall(FCF_SavePositionAndDimensions, chat) end
    placing = false
end
M.place = place

-- Blizzard (edit mode, FCF restore, UPDATE_CHAT_WINDOWS) re-anchors ChatFrame1; put it back on the
-- next frame rather than fighting inside Blizzard's own call.
local function moved()
    if placing or pending then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        guard(place)()
    end)
end

-- Hover panel, unread pulse -------------------------------------------------------------------------

local shown, clock, beat = 0, 0, 0
local function focused()
    if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return true end
    for _, box in ipairs(boxes) do
        if box.HasFocus and box:HasFocus() then return true end
    end
    return false
end

-- Idle fade: the last time anything happened (a message, typing, the mouse over the chat), on the
-- holder's own clock (summed OnUpdate elapsed).
local awake, faded = 0, 1
function M.wake() awake = clock end

local function hovered()
    if holder:IsMouseOver() then return true end
    for _, chat in ipairs(docked()) do
        if chat:IsShown() and chat:IsMouseOver() then return true end
    end
    for _, box in ipairs(boxes) do
        if box:IsShown() and box:IsMouseOver() then return true end
    end
    return false
end

-- Alpha goes on the frames themselves (Blizzard fades only their textures and tabs, which sit on our
-- strip), re-applied each beat because Blizzard resets the edit boxes' alpha when chat activates.
local function applyFade()
    holder:SetAlpha(faded)
    for _, chat in ipairs(docked()) do chat:SetAlpha(faded) end
    for _, box in ipairs(boxes) do box:SetAlpha(faded) end
end
M.applyFade = applyFade

-- Quick to come back (0.2s), slow to go (1.5s).
local function idleStep(elapsed)
    local db = M.db
    if not db.idle or focused() or hovered() then M.wake() end
    local want = (not db.idle or clock - awake < db.idleTime) and 1 or 0
    if faded == want then return end
    faded = want > faded and math.min(1, faded + elapsed / 0.2) or math.max(0, faded - elapsed / 1.5)
end

local function tick(_, elapsed)
    clock = clock + elapsed
    beat = beat + elapsed
    local db = M.db
    idleStep(elapsed)
    local want = (not db.boxless or holder:IsMouseOver() or focused()) and 1 or 0
    if shown ~= want then
        local step = elapsed / 0.2
        shown = want > shown and math.min(want, shown + step) or math.max(want, shown - step)
        holder.bg:SetAlpha(shown)
        holder.copy:SetAlpha(shown)
        holder.copy:EnableMouse(shown > 0.5) -- invisible, it mustn't catch clicks meant for the tabs
    end
    if beat < 0.05 then return end
    beat = 0
    applyFade()
    local pulse = 0.55 + 0.45 * math.abs(math.sin(clock * 3))
    for _, tab in ipairs(tabs) do
        if tab.waiUnread and tab.waiText then tab.waiText:SetAlpha(pulse) end
    end
end

-- Module -----------------------------------------------------------------------------------------------

local function hook(name, fn)
    if type(_G[name]) == "function" then hooksecurefunc(name, guard(fn)) end
end

function M:Initialize()
    if not ChatFrame1 then return end
    holder = CreateFrame("Frame", "WaiChatHolder", UIParent)
    holder:SetFrameStrata("BACKGROUND")
    holder:SetSize(self.db.width, self.db.height)
    holder.bg = CreateFrame("Frame", nil, holder)
    holder.bg:SetAllPoints()
    holder.bg.border = E.border(holder.bg, T.alpha(C.line, 0.8), T.alpha(C.bg, 0.55))
    holder.bg:SetAlpha(0)
    holder.copy = T.button(holder, "ghost", "Copy", { height = 18, size = 10, padding = 12, onClick = function() M.copyChat() end })
    holder.copy:SetPoint("TOPRIGHT", -2, -2)
    holder.copy:SetFrameStrata("MEDIUM")
    holder.copy:SetAlpha(0)
    holder.copy:HookScript("OnEnter", function(b) T.tooltip(b, "Copy chat", "Opens the recent lines of this tab in a box you can copy from.") end)
    holder.copy:HookScript("OnLeave", function() GameTooltip:Hide() end)
    holder.tabs = CreateFrame("Frame", nil, holder)
    holder.tabs:SetAllPoints()
    holder.tabs:SetFrameLevel(holder:GetFrameLevel() + 5)
    holder:SetScript("OnUpdate", guard(tick))
    M.holder = holder
    -- Pinned to the corner; the typing box (26 tall with its gap) fits under it.
    E.mover(holder, "Chat", "Chat", { "BOTTOMLEFT", "BOTTOMLEFT", 12, 34 })

    hooksecurefunc(ChatFrame1, "SetPoint", function() moved() end)
    -- Tabs stay visible when the mouse is away, like the concept (Blizzard reads these on each fade).
    CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA = 1
    CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA = 0.6
    for _, name in ipairs({ "FCF_Tab_OnClick", "FCFDock_SelectWindow", "FCFTab_UpdateColors", "FCF_DockUpdate", "FCF_Close" }) do
        hook(name, M.paintTabs)
    end
    for _, name in ipairs({ "FCF_DockUpdate", "FCFDock_UpdateTabs", "FCF_DockFrame", "FCF_UnDockFrame", "FCF_Close" }) do
        hook(name, M.layoutTabs)
    end
    hook("ChatEdit_ActivateChat", M.wake)
    -- Any chat event wakes the chat: the events Blizzard's chat frames listen to, by group.
    local wakers = CreateFrame("Frame")
    local seen = {}
    for _, list in pairs(type(ChatTypeGroup) == "table" and ChatTypeGroup or {}) do
        for _, e in ipairs(type(list) == "table" and list or {}) do
            if not seen[e] then
                seen[e] = true
                pcall(wakers.RegisterEvent, wakers, e)
            end
        end
    end
    for _, e in ipairs({ "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
        "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER",
        "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_CHANNEL", "CHAT_MSG_SYSTEM", "CHAT_MSG_INSTANCE_CHAT" }) do
        if not seen[e] then pcall(wakers.RegisterEvent, wakers, e) end
    end
    wakers:SetScript("OnEvent", function() M.wake() end)
    M.wake()
    hook("FCF_StartAlertFlash", function(chat) flash(chat, true) end)
    hook("FCF_StopAlertFlash", function(chat) flash(chat, false) end)
    -- Whisper windows and new tabs are made later; style them as they appear.
    hook("FCF_OpenTemporaryWindow", function() E.update(M) end)
    hook("FCF_OpenNewWindow", function() E.update(M) end)
    local events = CreateFrame("Frame")
    for _, e in ipairs({ "UPDATE_CHAT_WINDOWS", "UPDATE_FLOATING_CHAT_WINDOWS" }) do pcall(events.RegisterEvent, events, e) end
    events:SetScript("OnEvent", function() E.update(M) end)

    M.listen()
    self:Update()
    -- After Blizzard's own login setup of the chat windows, so the lines aren't lost and the windows
    -- it restored are there to dock.
    C_Timer.After(1, guard(function()
        M.dockAll()
        M.layoutTabs()
        M.replay()
    end))
end

function M:Update()
    if not holder then return end
    local db = self.db
    holder:SetSize(db.width, db.height)
    for _, chat in ipairs(M.frames()) do
        style(chat)
        setFont(chat, db)
        M.hookMessages(chat, db.shortChannels or db.urls or db.timestamps ~= "off")
        if chat.SetFading then chat:SetFading(db.fade) end
        if chat.SetTimeVisible then chat:SetTimeVisible(db.fadeTime) end
        local buttons = part(chat, "buttonFrame", "ButtonFrame")
        stash(buttons, db.hideButtons)
        stash(part(chat, "ScrollToBottomButton", "ScrollToBottomButton"), db.hideButtons)
    end
    for _, box in ipairs(boxes) do placeBox(box, db) end
    for _, name in ipairs(BUTTONS) do stash(_G[name], db.hideButtons) end
    place()
    if db.dockAll ~= M.lastDockAll then
        if M.lastDockAll == false then M.dockAll() end
        M.lastDockAll = db.dockAll
    end
    M.layoutTabs()
    M.paintTabs()
    if not db.idle then
        M.wake()
        faded = 1
        applyFade()
    end
    M.applyText(db)
end
