-- Chat: Blizzard's chat frames restyled in place, never replaced, so chat addons, link handlers and
-- wai's own hooks (ask.lua reads CHAT_MSG_* events and hooks SetItemRef / HandleModifiedItemClick)
-- keep working (chat bubbles are bubbles.lua). The frames lose their art and sit on the "Chat" mover flush in the bottom-left corner.
-- The holder is the whole footprint, top to bottom: the tab row, the messages, the typing row (kept
-- free so the box never covers a line). Text floats on the world with a shadow; hovering or typing
-- brings up a soft dark corner glow, the tabs and the copy glyph. The whole chat fades out when
-- nothing happens. Message rewriting, history and the copy box are in text.lua.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local guard = ns.core.guard

local TABS = 20 -- the tab row at the top of the holder
local ROW, GAP = 22, 4 -- the typing row, and the gap between it and the messages
local FIELD = 6 -- the typing field's reach past the left edge
local EDGE = 6 -- the holder's distance from the screen's left and bottom edges
local TAB_PAD, TAB_GAP = 6, 10 -- each tab is its text plus TAB_PAD a side; TAB_GAP between tabs
-- The hover backdrop: wai's radial glow (the world map's), tinted black and centred just off the
-- holder's bottom-left corner (the screen corner by default, so three quarters of it are off screen),
-- reaching GLOW times the chat's size so the text sits in the dense part and the edge dissolves well
-- past it. No box, no seams, and no hard edge wherever the chat is moved.
local GLOW_TEX = "Interface\\AddOns\\wai\\hud\\worldmap\\media\\glow.tga"
local GLOW, GLOW_ALPHA = 3, 0.62

local M = E.module("chat", {
    label = "Chat",
    order = 55,
    defaults = {
        width = 360, height = 156,
        boxless = true, hideButtons = true, editBox = "below", dockAll = true,
        font = "geist", size = 13, outline = false,
        classNames = true, shortChannels = true, urls = true, timestamps = "off",
        fade = true, fadeTime = 30, idle = true, idleTime = 20, sticky = true, whisperSound = "off",
        bubbles = { style = true, names = true, size = 12, instance = "show" },
        history = { enabled = true, lines = 50, party = true, guild = true, whisper = true, say = false, channels = false },
    },
    options = {
        { title = "Look", rows = {
            { key = "width", type = "range", min = 200, max = 800, step = 1, label = "Width", hint = "How wide the chat is." },
            { key = "height", type = "range", min = 100, max = 500, step = 1, label = "Height", hint = "How tall the chat is, tabs and typing line included." },
            { key = "boxless", type = "toggle", label = "Boxless", hint = "Text floats on the world; a soft shade comes up only while you hover or type." },
            { key = "hideButtons", type = "toggle", label = "Hide chat buttons", hint = "Hides the menu, channel, social and scroll buttons." },
            { key = "editBox", type = "select", values = { { "below", "Below" }, { "above", "Above" } }, label = "Typing line", hint = "Under the messages, or between the tabs and the messages." },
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
        { title = "Chat bubbles", rows = {
            { key = "bubbles.style", type = "toggle", label = "wai bubbles", hint = "Compact dark bubbles with the speaker's name. In dungeons the game doesn't let addons restyle bubbles: only the font changes there." },
            { key = "bubbles.names", type = "toggle", label = "Speaker's name", hint = "The name over the text, in their class colour." },
            { key = "bubbles.size", type = "range", min = 9, max = 18, step = 1, label = "Bubble text size" },
            { key = "bubbles.instance", type = "select", values = { { "show", "Show" }, { "hide", "Hide" } }, label = "Bubbles in dungeons", hint = "Hide turns the game's bubbles off inside instances (they can't be restyled there) and back on when you leave. The chat still has every line." },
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

-- Active: gold Friz with a goldSoft underline. Unread: gold, pulsing (the driver sets alpha).
-- Otherwise muted, lifting to text colour on hover. The row itself shows only on hover or typing.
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
        tab.waiText:SetFontObject(T.font("display", 11))
        tab.waiText:SetShadowOffset(1, -1)
        tab.waiText:SetShadowColor(0, 0, 0, 0.9)
    end
    tab.waiLine = T.solid(tab, "OVERLAY", C.goldSoft)
    tab.waiLine:SetHeight(1)
    local anchor = tab.waiText or tab
    tab.waiLine:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    tab.waiLine:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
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
-- tabs go in one row across the top of the holder, each as wide as its text, the first one's text
-- flush with the messages under it. They're parented to our
-- strip so the strip's clipping can't hide them and the idle fade carries them; Blizzard parents them
-- back on its next update and we follow it again.
function M.layoutTabs()
    if not holder then return end
    local inRow = {}
    local x = -TAB_PAD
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

-- Blizzard's box keeps its own header ("Party:", in the channel's colour). We take its art away, add a
-- field that shows while focused (a recessed strip with a goldSoft hairline along its foot, reaching
-- FIELD past the left so the text has air without leaving the messages' edge) and, after each of
-- Blizzard's header updates, pull the header and text from its 15 indent to the messages' edge.
local function styleBox(chat)
    local box = part(chat, "editBox", "EditBox")
    if not box or box.waiField then return end
    E.strip(box)
    box.waiChat = chat
    local field = T.solid(box, "BACKGROUND", T.alpha(C.inset, 0.72), -7)
    field:SetPoint("TOPLEFT", -FIELD, 0)
    field:SetPoint("BOTTOMRIGHT")
    local line = T.solid(box, "BACKGROUND", T.alpha(C.goldSoft, 0.8), -6)
    line:SetPoint("BOTTOMLEFT", -FIELD, 0)
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    box.waiField = { field = field, line = line }
    function box.waiField:SetShown(on)
        self.field:SetShown(on)
        self.line:SetShown(on)
    end
    -- Classic chat style keeps the box shown while nobody types: only the focused box has a field.
    box.waiField:SetShown(false)
    box.waiHeader = part(box, "header", "Header")
    box:HookScript("OnEditFocusGained", guard(function(self)
        self.waiField:SetShown(true)
        M.wake()
    end))
    box:HookScript("OnEditFocusLost", guard(function(self)
        self.waiField:SetShown(false)
        M.wake()
    end))
    boxes[#boxes + 1] = box
end

-- Runs after Blizzard's ChatEdit_UpdateHeader, which re-anchors the header and sets the insets.
function M.tuckHeader(box)
    local header = type(box) == "table" and box.waiField and box.waiHeader
    if not header then return end
    header:ClearAllPoints()
    header:SetPoint("LEFT", box, "LEFT", 0, 0)
    local suffix = part(box, "headerSuffix", "HeaderSuffix")
    local w = (header:GetWidth() or 0) + (suffix and suffix:IsShown() and suffix:GetWidth() or 0)
    box:SetTextInsets(w, 8, 0, 0)
end

-- Docked windows share the holder's typing row; a window left floating keeps its box under itself.
local function placeBox(box, db)
    local chat = box.waiChat
    local docked = chat == ChatFrame1 or chat.isDocked
    box:ClearAllPoints()
    if not docked then
        box:SetPoint("TOPLEFT", chat, "BOTTOMLEFT", 0, -GAP)
        box:SetPoint("TOPRIGHT", chat, "BOTTOMRIGHT", 0, -GAP)
    elseif db.editBox == "above" then
        box:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -TABS)
        box:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -TABS)
    else
        box:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
        box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    end
    box:SetHeight(ROW)
    setFont(box, db)
    setFont(box.waiHeader, db)
    M.tuckHeader(box)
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

-- Blizzard clamps chat frames to the screen with insets (about 35 to the left) and sets them again
-- on its own updates, which pushes a chat flush in the corner 35 in from the edge. The holder keeps
-- the chat on screen; the frames go unclamped, and any inset Blizzard sets goes straight back to 0.
local function zeroInsets(self, l, r, t, b)
    if l ~= 0 or r ~= 0 or t ~= 0 or b ~= 0 then self:SetClampRectInsets(0, 0, 0, 0) end
end
local function unclamp(chat)
    if chat.SetClampedToScreen then chat:SetClampedToScreen(false) end
    if not chat.SetClampRectInsets then return end
    chat:SetClampRectInsets(0, 0, 0, 0)
    hooksecurefunc(chat, "SetClampRectInsets", zeroInsets)
    hooksecurefunc(chat, "SetClampedToScreen", function(self, on) if on then self:SetClampedToScreen(false) end end)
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
    unclamp(chat)
    -- Blizzard's own wheel handler scrolls too; replacing it (not hooking) avoids double scrolling.
    if chat.EnableMouseWheel then chat:EnableMouseWheel(true) end
    chat:SetScript("OnMouseWheel", guard(wheel))
    styleTab(chat)
    styleBox(chat)
    M.hookLinks(chat)
end

-- ChatFrame1 sits inside the holder between the tab row and the typing row (or under both when the
-- typing line is above); docked frames are anchored to it by Blizzard, so they follow. Saving the
-- position keeps Blizzard's restore code from moving it back.
local function place()
    local chat = ChatFrame1
    if not (chat and holder) then return end
    if chat.IsProtected and chat:IsProtected() and InCombatLockdown() then return E.afterCombat("chat:place", place) end
    placing = true
    if chat.SetMovable then chat:SetMovable(true) end
    if chat.SetUserPlaced then chat:SetUserPlaced(true) end
    chat:ClearAllPoints()
    local above = M.db.editBox == "above"
    chat:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, above and 0 or ROW + GAP)
    chat:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -TABS - (above and ROW + GAP or 0))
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

-- Hover shade, unread pulse -------------------------------------------------------------------------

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
        holder.tabs:SetAlpha(shown)
        holder.copy:SetAlpha(shown)
        holder.copy:EnableMouse(shown > 0.5) -- invisible, it mustn't catch clicks meant for the chat
    end
    if beat < 0.05 then return end
    beat = 0
    applyFade()
    local pulse = 0.55 + 0.45 * math.abs(math.sin(clock * 3))
    for _, tab in ipairs(tabs) do
        if tab.waiUnread and tab.waiText then tab.waiText:SetAlpha(pulse) end
    end
end

-- Copy: two offset hairline sheets, muted, goldSoft on hover; at the right end of the tab row.
function M.copyButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    b:SetFrameStrata("MEDIUM")
    local function sheet(x, y)
        local f = CreateFrame("Frame", nil, b)
        f:SetSize(7, 8)
        f:SetPoint("CENTER", x, y)
        return E.border(f, C.muted, T.alpha(C.bg, 0.9), "ARTWORK")
    end
    b.sheets = { sheet(-2, 2), sheet(2, -2) }
    local function paint(c) for _, s in ipairs(b.sheets) do s:SetBorder(c) end end
    b:SetScript("OnClick", guard(function() M.copyChat() end))
    b:SetScript("OnEnter", guard(function(self)
        paint(C.goldSoft)
        T.tooltip(self, "Copy chat", "Opens the recent lines of this tab in a box you can copy from.")
    end))
    b:SetScript("OnLeave", guard(function()
        paint(C.muted)
        GameTooltip:Hide()
    end))
    return b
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
    holder.bg.glow = holder.bg:CreateTexture(nil, "BACKGROUND")
    holder.bg.glow:SetTexture(GLOW_TEX)
    holder.bg.glow:SetVertexColor(0, 0, 0, GLOW_ALPHA)
    holder.bg.glow:SetPoint("CENTER", holder, "BOTTOMLEFT", -EDGE, -EDGE)
    holder.bg:SetAlpha(0)
    holder.copy = M.copyButton(holder)
    holder.copy:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, -2)
    holder.copy:SetAlpha(0)
    holder.copy:EnableMouse(false)
    holder.tabs = CreateFrame("Frame", nil, holder)
    holder.tabs:SetAllPoints()
    holder.tabs:SetFrameLevel(holder:GetFrameLevel() + 5)
    holder.tabs:SetAlpha(0)
    holder:SetScript("OnUpdate", guard(tick))
    M.holder = holder
    -- Flush in the corner (where players drag it); the typing row is inside the holder.
    E.mover(holder, "Chat", "Chat", { "BOTTOMLEFT", "BOTTOMLEFT", EDGE, EDGE })

    hooksecurefunc(ChatFrame1, "SetPoint", function() moved() end)
    -- Our tab row shows and hides the tabs as one; Blizzard's own per-tab fade (it reads these on each
    -- fade) would only fight it.
    CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA = 1
    CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA = 1
    for _, name in ipairs({ "FCF_Tab_OnClick", "FCFDock_SelectWindow", "FCFTab_UpdateColors", "FCF_DockUpdate", "FCF_Close" }) do
        hook(name, M.paintTabs)
    end
    for _, name in ipairs({ "FCF_DockUpdate", "FCFDock_UpdateTabs", "FCF_DockFrame", "FCF_UnDockFrame", "FCF_Close" }) do
        hook(name, M.layoutTabs)
    end
    hook("ChatEdit_ActivateChat", M.wake)
    hook("ChatEdit_UpdateHeader", M.tuckHeader)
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
    -- bubbles.lua is missing until a full client restart after the update that added it.
    if M.listenBubbles then M.listenBubbles() end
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
    holder.bg.glow:SetSize((db.width + EDGE) * GLOW * 2, (db.height + EDGE) * GLOW * 2)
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
    if M.applyBubbles then M.applyBubbles(db) end
end
