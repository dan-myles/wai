-- Chat: frames stripped and placed, tabs and the edit box styled, message rewriting (never on secret
-- text), links, the copy box, history, the whisper sound and options re-applying.
local TEXTURES = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture", "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }

return {
  stubs = function(W)
    -- The stub answers any capitalised key with a function, so E.strip's `frame.NineSlice` check
    -- would call SetAlpha on a function. Plain frames have no NineSlice.
    if rawget(W.Obj, "NineSlice") == nil then W.Obj.NineSlice = false end
    W.linkHandlers = {}
    _G.LinkUtil = _G.LinkUtil or {
      RegisterLinkHandler = function(kind, fn) W.linkHandlers[kind] = fn end,
      IsLinkHandlerRegistered = function(kind) return W.linkHandlers[kind] ~= nil end,
    }
    _G.NUM_CHAT_WINDOWS = _G.NUM_CHAT_WINDOWS or 3
    _G.CHAT_FRAMES = _G.CHAT_FRAMES or { "ChatFrame1", "ChatFrame2", "ChatFrame3" }
    local function named(kind, parent, name)
      local o = W.new(kind, parent, name)
      _G[name] = o
      return o
    end
    -- ChatFrame3 is a "Party" window the player left floating (undocked) over the chat.
    for i = 1, 3 do
      local name = "ChatFrame" .. i
      local chat = _G[name] or named("ScrollingMessageFrame", UIParent, name)
      if i == 2 then
        W.chat2 = {}
        function chat:AddMessage(m) W.chat2[#W.chat2 + 1] = m end
      end
      chat.isDocked = i < 3
      function chat:SetTimeVisible(s) self.timeVisible = s end
      function chat:SetFading(on) self.fading = on end
      function chat:SetClampRectInsets(l, r, t, b) self.insets = { l, r, t, b } end
      function chat:SetClampedToScreen(on) self.clamped = on end
      for _, t in ipairs(TEXTURES) do named("Texture", chat, name .. t).texture = "art" end
      local tab = CreateFrame("Button", name .. "Tab", UIParent)
      for _, t in ipairs({ "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight", "Glow" }) do named("Texture", tab, name .. "Tab" .. t).texture = "art" end
      named("FontString", tab, name .. "TabText").text = ({ "General", "Combat Log", "Party" })[i]
      local edit = CreateFrame("EditBox", name .. "EditBox", chat)
      for _, t in ipairs({ "Left", "Mid", "Right" }) do named("Texture", edit, name .. "EditBox" .. t).texture = "art" end
      named("FontString", edit, name .. "EditBoxHeader")
      local buttons = CreateFrame("Frame", name .. "ButtonFrame", chat)
      named("Texture", buttons, name .. "ButtonFrameBackground").texture = "art"
    end
    for _, n in ipairs({ "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton" }) do
      if not _G[n] then CreateFrame("Button", n, UIParent) end
    end
    _G.GENERAL_CHAT_DOCK = _G.GENERAL_CHAT_DOCK or {}
    _G.FCFDock_GetSelectedWindow = _G.FCFDock_GetSelectedWindow or function() return W.selectedChat or ChatFrame1 end
    _G.FCFDock_SelectWindow = _G.FCFDock_SelectWindow or function(_, f) W.selectedChat = f end
    _G.FCF_SavePositionAndDimensions = _G.FCF_SavePositionAndDimensions or function() W.chatSaved = (W.chatSaved or 0) + 1 end
    -- Docking marks the frame docked and re-lays out the dock, as Blizzard's does.
    _G.FCF_DockUpdate = _G.FCF_DockUpdate or function() end
    _G.FCF_DockFrame = _G.FCF_DockFrame or function(f) f.isDocked = true; FCF_DockUpdate() end
    _G.FCF_StartAlertFlash = _G.FCF_StartAlertFlash or function() end
    _G.ChatEdit_UpdateHeader = _G.ChatEdit_UpdateHeader or function() end
    -- Chat bubbles: the client's list (W.bubbles), the shared font, instances and class lookups.
    W.bubbles = {}
    _G.C_ChatBubbles = { GetAllChatBubbles = function() return W.bubbles end }
    if not _G.ChatBubbleFont then CreateFont("ChatBubbleFont") end
    _G.IsInInstance = _G.IsInInstance or function() return W.inInstance == true end
    _G.GetPlayerInfoByGUID = _G.GetPlayerInfoByGUID or function(guid) if guid == "Player-1" then return "Mage", "MAGE" end end
    _G.FCF_StopAlertFlash = _G.FCF_StopAlertFlash or function() end
    _G.ChatTypeInfo = _G.ChatTypeInfo or {
      SAY = { r = 1, g = 1, b = 1, sticky = 1 }, GUILD = { r = 0.25, g = 1, b = 0.25, sticky = 1 },
      WHISPER = { r = 1, g = 0.5, b = 1, sticky = 1 }, CHANNEL = { r = 1, g = 0.75, b = 0.75, sticky = 0 },
      PARTY = { r = 0.67, g = 0.67, b = 1, sticky = 1 },
    }
    _G.SetChatColorNameByClass = _G.SetChatColorNameByClass or function(kind, on) W.classNames = W.classNames or {}; W.classNames[kind] = on end
    _G.PlaySound = _G.PlaySound or function(id) W.lastSound = id end
    _G.Ambiguate = _G.Ambiguate or function(n) return (n:gsub("%-.*$", "")) end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local M = E.modules.chat
    t.ok(M.running, "chat module running")
    local db = M.db

    -- Mover and placement
    local mover = E.movers.Chat
    t.ok(mover, "Chat mover exists")
    local p, _, rp, x, y = mover:GetPoint(1)
    t.eq(p, "BOTTOMLEFT", "mover point")
    t.eq(x, 6, "flush with the left edge")
    t.eq(y, 6, "flush with the bottom")
    t.eq(WaiChatHolder:GetWidth(), 360, "holder width")
    local _, rel, _, _, cy = ChatFrame1:GetPoint(1)
    t.eq(rel, WaiChatHolder, "ChatFrame1 sits in the holder")
    t.eq(cy, 26, "messages stop above the typing row")
    t.eq(select(5, ChatFrame1:GetPoint(2)), -20, "messages start under the tab row")
    t.ok((W.chatSaved or 0) > 0, "position saved through FCF")
    ChatFrame1:ClearAllPoints() -- Blizzard moving it
    ChatFrame1:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    t.eq(ChatFrame1:GetPoint(1), "CENTER", "moved away")
    W.tick(0.01)
    t.eq(select(2, ChatFrame1:GetPoint(1)), WaiChatHolder, "put back after Blizzard moves it")

    -- Blizzard's clamp insets would push a cornered chat inward: they go back to 0, unclamped
    ChatFrame1:SetClampRectInsets(-35, 35, 38, -50)
    t.ok(ChatFrame1.insets[1] == 0 and ChatFrame1.insets[4] == 0, "clamp insets back to 0")
    ChatFrame1:SetClampedToScreen(true)
    t.eq(ChatFrame1.clamped, false, "chat frame unclamped")

    -- Frames stripped
    t.eq(ChatFrame1Background:GetAlpha(), 0, "background art hidden")
    t.eq(ChatFrame1Background:GetTexture(), nil, "background texture removed")
    t.eq(ChatFrame2TopLeftTexture:GetAlpha(), 0, "docked frame stripped too")
    t.eq(ChatFrame1ButtonFrameBackground:GetAlpha(), 0, "button frame art hidden")
    t.eq(ChatFrame1TabLeft:GetAlpha(), 0, "tab art hidden")
    t.eq(ChatFrameMenuButton:GetParent(), E.hidden, "menu button hidden")

    -- Tabs: one row across the top of the holder, each as wide as its text, evenly spaced. The floating
    -- Party window joined the row at login (after Blizzard restored the windows).
    W.tick(1.1) -- the login timer that docks floating windows
    t.ok(ChatFrame3.isDocked, "floating window docked")
    local row = { ChatFrame1Tab, ChatFrame2Tab, ChatFrame3Tab }
    local left
    for i, tab in ipairs(row) do
      local p, rel, rp, tx, ty = tab:GetPoint(1)
      t.ok(p == "BOTTOMLEFT" and rel == WaiChatHolder and rp == "TOPLEFT", "tab " .. i .. " on the holder's top edge")
      t.eq(ty, -20, "tab " .. i .. " in the one row")
      if i == 1 then t.eq(tx, -6, "first tab's text flush with the messages") end
      t.eq(tab:GetWidth(), math.ceil(#tab.waiText.text * 5.5) + 12, "tab " .. i .. " sized to its text")
      t.eq(tab:GetParent(), WaiChatHolder.tabs, "tab " .. i .. " on our strip")
      if left then t.eq(tx, left, "tab " .. i .. " evenly spaced") end
      left = tx + tab:GetWidth() + 10
    end
    -- Blizzard's dock lays them out again (its own widths and parents): we follow it.
    ChatFrame2Tab:SetParent(UIParent)
    ChatFrame2Tab:SetWidth(120)
    FCF_DockUpdate()
    t.eq(ChatFrame2Tab:GetWidth(), math.ceil(#"Combat Log" * 5.5) + 12, "re-laid out after the dock")
    t.eq(ChatFrame2Tab:GetParent(), WaiChatHolder.tabs, "back on our strip")
    -- No dark band: the typing box has no field until you type.
    t.ok(not ChatFrame1EditBox.waiField.field:IsShown(), "no typing field while nobody types")

    -- Idle fade: everything fades after idleTime with nothing happening; a message, hovering or
    -- typing brings it back. Driven through the holder's OnUpdate, so the stub's clock (and other
    -- suites' pending login timers) don't move.
    local function step(dt, n)
      for _ = 1, n or 1 do WaiChatHolder.scripts.OnUpdate(WaiChatHolder, dt) end
    end
    local function idle() step(1, db.idleTime + 3) step(0.1) end
    W.fire("CHAT_MSG_SAY", "hi", "Bob", "", "")
    step(0.1, 3)
    t.eq(WaiChatHolder:GetAlpha(), 1, "awake after a message")
    idle()
    t.eq(WaiChatHolder:GetAlpha(), 0, "tabs (on the holder) faded when idle")
    t.eq(ChatFrame1:GetAlpha(), 0, "text faded when idle")
    t.eq(ChatFrame3:GetAlpha(), 0, "docked Party window faded too")
    t.eq(ChatFrame1EditBox:GetAlpha(), 0, "typing box faded")
    W.fire("CHAT_MSG_GUILD", "back", "Ann", "", "")
    step(0.1, 3)
    t.eq(ChatFrame1:GetAlpha(), 1, "a new message brings it back")
    idle()
    WaiChatHolder.IsMouseOver = function() return true end
    step(0.1, 3)
    t.eq(ChatFrame1:GetAlpha(), 1, "hovering brings it back")
    WaiChatHolder.IsMouseOver = nil
    idle()
    t.eq(ChatFrame1:GetAlpha(), 0, "faded again")
    ChatFrame1EditBox.scripts.OnEditFocusGained(ChatFrame1EditBox)
    ChatFrame1EditBox.HasFocus = function() return true end
    t.ok(ChatFrame1EditBox.waiField.field:IsShown(), "typing field while typing")
    step(0.1, 3)
    t.eq(ChatFrame1EditBox:GetAlpha(), 1, "Enter to type brings it back")
    idle()
    t.eq(ChatFrame1:GetAlpha(), 1, "never fades while typing")
    ChatFrame1EditBox.HasFocus = nil
    ChatFrame1EditBox.scripts.OnEditFocusLost(ChatFrame1EditBox)
    E.set("chat.idle", false)
    idle()
    t.eq(ChatFrame1:GetAlpha(), 1, "idle fade off: always shown")
    E.set("chat.idle", true)

    -- Tabs: active gold with underline, inactive muted, selecting repaints, unread flashes gold
    local gold, muted = E.C.gold, E.C.muted
    t.eq(ChatFrame1TabText.textColor[1], gold[1], "active tab gold")
    t.ok(ChatFrame1Tab.waiLine:IsShown(), "active tab underlined")
    t.eq(ChatFrame1Tab.waiLine.color[1], E.C.goldSoft[1], "underline goldSoft")
    t.eq(ChatFrame2TabText.textColor[1], muted[1], "inactive tab muted")
    t.ok(not ChatFrame2Tab.waiLine:IsShown(), "inactive tab has no underline")
    FCFDock_SelectWindow(GENERAL_CHAT_DOCK, ChatFrame2)
    t.eq(ChatFrame2TabText.textColor[1], gold[1], "selected tab turns gold")
    t.eq(ChatFrame1TabText.textColor[1], muted[1], "old tab muted")
    FCF_StartAlertFlash(ChatFrame1)
    t.ok(ChatFrame1Tab.waiUnread, "unread marked")
    t.eq(ChatFrame1TabText.textColor[1], gold[1], "unread tab gold")
    W.tick(0.1, 3)
    t.ok(ChatFrame1TabText:GetAlpha() < 1, "unread tab pulses")
    FCFDock_SelectWindow(GENERAL_CHAT_DOCK, ChatFrame1)
    t.ok(not ChatFrame1Tab.waiUnread, "selecting clears unread")
    t.eq(ChatFrame1TabText:GetAlpha(), 1, "pulse stops")

    -- Edit box: the holder's bottom row, under the messages; a field with a goldSoft foot while focused
    local box = ChatFrame1EditBox
    t.ok(box.waiField, "edit box has a wai field")
    t.eq(ChatFrame1EditBoxLeft:GetAlpha(), 0, "edit box art hidden")
    local bp, brel, _, _, by = box:GetPoint(1)
    t.ok(bp == "BOTTOMLEFT" and brel == WaiChatHolder and by == 0, "edit box in the holder's bottom row")
    t.eq(box:GetHeight() + 4, select(5, ChatFrame1:GetPoint(1)), "edit box never under the messages")
    t.eq(ChatFrame3EditBox:GetPoint(1), "BOTTOMLEFT", "docked windows share the row")
    box.scripts.OnEditFocusGained(box)
    t.ok(box.waiField.line:IsShown(), "focus line shown")
    t.eq(box.waiField.line.color[1], E.C.goldSoft[1], "focus line goldSoft")
    box.scripts.OnEditFocusLost(box)
    t.ok(not box.waiField.line:IsShown(), "focus line gone")
    -- Blizzard re-anchors the header 15 in on every channel change; it goes back to the messages' edge.
    ChatFrame1EditBoxHeader:ClearAllPoints()
    ChatFrame1EditBoxHeader:SetPoint("LEFT", box, "LEFT", 15, 0)
    ChatFrame1EditBoxHeader.GetWidth = function() return 40 end
    box.SetTextInsets = function(self, ...) self.insets = { ... } end
    ChatEdit_UpdateHeader(box)
    t.eq(select(4, ChatFrame1EditBoxHeader:GetPoint(1)), 0, "header at the messages' edge")
    t.eq(box.insets and box.insets[1], 40, "text right after the header")

    -- Hover shade: the glow, tabs and copy glyph come up on hover and go again
    step(0.1, 3)
    t.eq(WaiChatHolder.tabs:GetAlpha(), 0, "tabs hidden while not hovered")
    t.eq(WaiChatHolder.bg:GetAlpha(), 0, "no backdrop while not hovered")
    WaiChatHolder.IsMouseOver = function() return true end
    step(0.1, 3)
    t.eq(WaiChatHolder.tabs:GetAlpha(), 1, "tabs on hover")
    t.eq(WaiChatHolder.bg:GetAlpha(), 1, "backdrop on hover")
    WaiChatHolder.IsMouseOver = nil
    step(0.1, 3)
    t.eq(WaiChatHolder.tabs:GetAlpha(), 0, "tabs hide again")

    -- Short channel names on plain text
    ChatFrame1:AddMessage("|Hchannel:channel:1|h[1. General - Ashenvale]|h [Bob]: lfg")
    t.ok(W.chat[#W.chat]:find("|Hchannel:channel:1|h[G]|h", 1, true), "General shortened: " .. W.chat[#W.chat])
    ChatFrame1:AddMessage("|Hchannel:GUILD|h[Guild]|h Bob: hi")
    t.ok(W.chat[#W.chat]:find("[G]", 1, true), "Guild shortened")
    ChatFrame1:AddMessage("|Hchannel:PARTY|h[Party Leader]|h Bob: pull")
    t.ok(W.chat[#W.chat]:find("[PL]", 1, true), "Party Leader shortened")
    t.eq(M.abbrev("2. LookingForGroup"), "LFG", "capitals abbreviation")
    -- ...but a secret message passes through untouched, without throwing
    local hidden = W.secret("|Hchannel:channel:1|h[1. General]|h [Bob]: secret")
    ChatFrame1:AddMessage(hidden)
    t.ok(rawequal(W.chat[#W.chat], hidden), "secret message passed through as is")
    t.ok(rawequal(M.format(hidden), hidden), "format leaves secrets alone")

    -- URLs
    local linked = M.linkUrls("see wowhead.com/item=1234, or https://x.io/a!")
    t.ok(linked:find("|Hwaiurl:wowhead.com/item=1234|h", 1, true), "bare domain linked: " .. linked)
    t.ok(linked:find("|Hwaiurl:https://x.io/a|h", 1, true), "scheme linked")
    t.ok(linked:find("|h,", 1, true) and linked:find("|h!", 1, true), "trailing punctuation outside the link")
    t.eq(M.linkUrls("e.g. 3.5 ok file.lua"), "e.g. 3.5 ok file.lua", "non-addresses untouched")
    t.eq(M.linkUrls("|cffffffffwww.x.com|r"), "|cffffffffwww.x.com|r", "words with escapes untouched")
    t.ok(W.linkHandlers.waiurl, "link handler registered")
    W.linkHandlers.waiurl("waiurl:https://x.io/a", "[https://x.io/a]", {})
    t.ok(WaiChatCopy:IsShown(), "url opens the copy box")
    t.eq(WaiChatCopy.edit:GetText(), "https://x.io/a", "copy box holds the url")
    WaiChatCopy:Hide()

    -- Copy chat: escapes stripped, secret lines left out
    local lines = { "|cffff0000red|r line", W.secret("hidden"), "|Hitem:1|h[Thing]|h|T123:0|t" }
    ChatFrame1.GetNumMessages = function() return #lines end
    ChatFrame1.GetMessageInfo = function(_, i) return lines[i] end
    M.copyChat(ChatFrame1)
    t.ok(WaiChatCopy:IsShown(), "copy chat opens")
    t.eq(WaiChatCopy.edit:GetText(), "red line\n[Thing]", "copied lines")
    WaiChatCopy:Hide()
    M.copyChat() -- from the selected tab
    t.ok(WaiChatCopy:IsShown(), "copy chat from the selected tab")
    WaiChatCopy:Hide()

    -- History: kept for the chosen kinds only, never secret, replayed dimmed
    WaiCharDB.chatHistory = nil
    W.fire("CHAT_MSG_GUILD", "hello guild", "Bob-Forever", "", "")
    W.fire("CHAT_MSG_CHANNEL", "WTS stuff", "Ann-Forever", "", "2. Trade - City")
    W.fire("CHAT_MSG_GUILD", W.secret("hush"), "Bob-Forever", "", "")
    W.fire("CHAT_MSG_WHISPER", "psst", W.secret("Eve"), "", "")
    local h = WaiCharDB.chatHistory
    t.eq(#h, 1, "only the plain guild line kept")
    t.eq(h[1].m, "hello guild", "text stored")
    t.eq(h[1].l, "G", "tag stored")
    E.set("chat.history.channels", true)
    W.fire("CHAT_MSG_CHANNEL", "WTS stuff", "Ann-Forever", "", "2. Trade - City")
    t.eq(h[#h].l, "T", "channel kept once allowed")
    E.set("chat.history.lines", 10)
    for i = 1, 15 do W.fire("CHAT_MSG_GUILD", "line " .. i, "Bob-Forever", "", "") end
    t.eq(#h, 10, "trimmed to the limit")
    local before = #W.chat
    M.replay()
    t.eq(#W.chat - before, 11, "ten lines plus the divider")
    t.ok(W.chat[before + 1]:find("[G] |Hplayer:Bob-Forever|hBob|h: line 6", 1, true), "replayed line: " .. W.chat[before + 1])
    t.ok(not W.chat[before + 1]:find("|Hwaiurl", 1, true), "replay isn't reformatted")
    E.set("chat.history.enabled", false)
    before = #W.chat
    M.replay()
    t.eq(#W.chat, before, "history off: nothing replayed")
    W.fire("CHAT_MSG_GUILD", "not kept", "Bob-Forever", "", "")
    t.ok(h[#h].m ~= "not kept", "history off: nothing kept")

    -- Whisper sound
    W.lastSound = nil
    W.fire("CHAT_MSG_WHISPER", "hi", "Bob", "", "")
    t.eq(W.lastSound, nil, "no sound by default")
    E.set("chat.whisperSound", "bell")
    W.tick(1.1)
    W.fire("CHAT_MSG_WHISPER", "hi", "Bob", "", "")
    t.eq(W.lastSound, 8959, "bell on whisper")

    -- Mouse wheel
    local calls = {}
    for _, m in ipairs({ "ScrollUp", "ScrollDown", "ScrollToTop", "ScrollToBottom" }) do
      ChatFrame1[m] = function() calls[m] = (calls[m] or 0) + 1 end
    end
    local wheel = ChatFrame1.scripts.OnMouseWheel
    wheel(ChatFrame1, 1)
    t.eq(calls.ScrollUp, 1, "one line")
    W.ctrl = true
    wheel(ChatFrame1, -1)
    W.ctrl = nil
    t.eq(calls.ScrollDown, 3, "ctrl scrolls three")
    W.shift = true
    wheel(ChatFrame1, 1)
    W.shift = nil
    t.eq(calls.ScrollToTop, 1, "shift jumps to the top")

    -- Timestamps, class names, sticky
    E.set("chat.timestamps", "24")
    ChatFrame1:AddMessage("plain")
    t.ok(W.chat[#W.chat]:match("^|cff5f6672%d%d:%d%d|r plain$"), "timestamp added: " .. W.chat[#W.chat])
    W.cvars = W.cvars or {}
    W.cvars.showTimestamps = "%H:%M "
    ChatFrame1:AddMessage("plain")
    t.eq(W.chat[#W.chat], "plain", "no double timestamps")
    W.cvars.showTimestamps = nil
    E.set("chat.timestamps", "off")
    t.eq(W.classNames.GUILD, true, "class colours on")
    t.eq(ChatTypeInfo.CHANNEL.sticky, 1, "channels sticky")
    E.set("chat.sticky", false)
    t.eq(ChatTypeInfo.CHANNEL.sticky, 0, "sticky restored")
    E.set("chat.classNames", false)
    t.eq(W.classNames.GUILD, false, "class colours off")

    -- Options re-apply
    t.ok(E.set("chat.width", 420), "width set")
    t.eq(WaiChatHolder:GetWidth(), 420, "holder resized")
    E.set("chat.editBox", "above")
    t.eq(box:GetPoint(1), "TOPLEFT", "edit box above")
    t.eq(select(5, ChatFrame1:GetPoint(1)), 0, "messages to the bottom")
    t.eq(select(5, ChatFrame1:GetPoint(2)), -46, "messages under the tabs and typing row")
    E.set("chat.hideButtons", false)
    t.ok(ChatFrameMenuButton:GetParent() ~= E.hidden, "menu button back")
    E.set("chat.fadeTime", 60)
    t.eq(ChatFrame1.timeVisible, 60, "fade time applied")
    E.set("chat.fade", false)
    t.eq(ChatFrame1.fading, false, "fading off")
    E.set("chat.shortChannels", false)
    ChatFrame1:AddMessage("|Hchannel:GUILD|h[Guild]|h Bob: hi")
    t.ok(W.chat[#W.chat]:find("[Guild]", 1, true), "short channels off")
    t.ok(ChatFrame1.waiWrapper, "still wrapped while links are on")
    E.set("chat.urls", false)
    t.ok(not ChatFrame1.waiWrapper and rawget(ChatFrame1, "AddMessage") ~= nil, "wrapper removed once nothing rewrites")
    ChatFrame1:AddMessage("plain again")
    t.eq(W.chat[#W.chat], "plain again", "Blizzard's AddMessage back")
    E.set("chat.boxless", false)
    W.tick(0.1, 3)
    t.eq(WaiChatHolder.bg:GetAlpha(), 1, "panel shown when not boxless")
    -- Chat bubbles: art hidden, a panel round the text, the speaker's name in their class colour
    local function bubble(forbidden)
      local b = CreateFrame("Frame", nil, UIParent)
      local holder = CreateFrame("Frame", nil, b)
      holder.String = holder:CreateFontString()
      holder.Tail = holder:CreateTexture()
      holder.art = holder:CreateTexture()
      if forbidden then b.IsForbidden = function() return true end end
      W.bubbles[#W.bubbles + 1] = b
      return b, holder
    end
    local b1, h1 = bubble()
    local b2 = bubble(true)
    W.fire("CHAT_MSG_SAY", "hello there", "Bob-Forever", "", "", "", "", 0, 0, "", 0, 1, "Player-1")
    h1.String:SetText("hello there")
    M.scanBubbles()
    t.ok(b1.waiPanel and b1.waiPanel:IsShown(), "bubble skinned")
    t.eq(h1.art:GetAlpha(), 0, "bubble art hidden")
    t.eq(h1.Tail:GetAlpha(), 0, "Blizzard's tail hidden")
    t.ok(not b2.waiPanel, "forbidden bubble left alone")
    t.eq(b1.waiPanel.name:GetText(), "Bob", "speaker's name over the text")
    t.eq(b1.waiPanel.name.textColor[1], RAID_CLASS_COLORS.MAGE.r, "in their class colour")
    local _, rel, _, px = b1.waiPanel:GetPoint(1)
    t.ok(rel == h1.String and px == -8, "panel hugs the text")
    t.eq(h1.String.textColor[1], E.C.text[1], "text off-white")
    h1.String:SetText(W.secret("hush"))
    M.scanBubbles()
    t.ok(not b1.waiPanel.name:IsShown(), "secret text: no name, no error")
    t.eq(select(2, ChatBubbleFont:GetFont()), 12, "bubble font size")
    t.ok(ChatBubbleFont:GetFont():find("Geist", 1, true), "bubble font Geist")
    E.set("chat.bubbles.style", false)
    t.eq(h1.art:GetAlpha(), 1, "style off: Blizzard's art back")
    t.ok(not b1.waiPanel:IsShown(), "style off: panel hidden")
    t.ok(not ChatBubbleFont:GetFont():find("Geist", 1, true), "style off: font restored")
    E.set("chat.bubbles.style", true)
    -- In dungeons: hidden through the CVars, put back on the way out
    W.cvars = W.cvars or {}
    W.cvars.chatBubbles, W.cvars.chatBubblesParty = "1", "1"
    W.inInstance = true
    E.set("chat.bubbles.instance", "hide")
    t.eq(W.cvars.chatBubbles, "0", "bubbles off in an instance")
    t.eq(W.cvars.chatBubblesParty, "0", "party bubbles off in an instance")
    W.inInstance = false
    W.fire("ZONE_CHANGED_NEW_AREA")
    t.eq(W.cvars.chatBubbles, "1", "bubbles back outside")
    t.eq(WaiDB.hud.global.bubbleCVars.chatBubbles, nil, "nothing left to restore")
    W.bubbles = {}

    -- Back to the defaults key by key (E.resetProfile would re-run every other part too).
    for k, v in pairs(E.defaults.chat) do t.ok(E.set("chat." .. k, v), "reset " .. k) end
    t.eq(WaiChatHolder:GetWidth(), 360, "reset re-applies")
  end,
}
