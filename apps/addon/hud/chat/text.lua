-- Chat messages: short channel names, clickable web addresses and timestamps (an AddMessage wrapper
-- per chat frame), class-coloured names, sticky channels, the whisper sound, the copy box and the
-- local chat history. Message text and senders can be secret on Forever: a secret line passes
-- through untouched and is never matched, measured, joined or stored.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.chat
local guard = ns.core.guard

local LINK = "waiurl" -- our own hyperlink type, so other addons' "url" handlers don't collide
local replaying = false

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function usable(v) return not secret(v) and type(v) == "string" end

-- Channel names ----------------------------------------------------------------------------------

-- "1. General - Ashenvale" -> "G", "LookingForGroup" -> "LFG", "Party Leader" -> "PL". Capitals carry
-- across locales better than a lookup table; a lowercase custom channel keeps its first letter.
local function abbrev(label)
    local name = label:gsub("^%d+%.%s*", ""):gsub("%s+%-%s+.*$", "")
    local caps = name:gsub("[^%u]", "")
    if caps ~= "" then return caps:sub(1, 3) end
    local first = name:match("^%a")
    if first then return first:upper() end
    return label:match("^(%d+)") or label
end
M.abbrev = abbrev

function M.shortChannels(text)
    return (text:gsub("|Hchannel:([^|]-)|h%[([^%]|]-)%]|h", function(link, label)
        return ("|Hchannel:%s|h[%s]|h"):format(link, abbrev(label))
    end))
end

-- Web addresses --------------------------------------------------------------------------------------

local TLDS = {}
for tld in ("com net org gg io tv eu co uk de fr es it nl ru me app dev info gov edu us ca au"):gmatch("%a+") do TLDS[tld] = true end

local function isUrl(s)
    if s:find("^%a[%w+.-]*://%w") or s:find("^www%.[%w-]+%.%a") then return true end
    local host = s:match("^[%w-]+%.[%w.-]*%a")
    local tld = host and host:match("%.(%a+)$")
    return tld ~= nil and TLDS[tld:lower()] == true
end

-- A word that's an address becomes a blue link; trailing punctuation stays outside. Words carrying
-- escape codes (names, item links, colours) are left alone.
local function linkWord(word)
    if word:find("|", 1, true) then return word end
    local body, tail = word:match("^(.-)([%.,;:!%?%)%]}'\"]*)$")
    if body == "" or not isUrl(body) then return word end
    return ("|H%s:%s|h|cff3fa0ff[%s]|r|h%s"):format(LINK, body, body, tail)
end

function M.linkUrls(text)
    return (text:gsub("%S+", linkWord))
end

-- Timestamps -------------------------------------------------------------------------------------------

local STAMPS = { ["24"] = "%H:%M", ["24s"] = "%H:%M:%S", ["12"] = "%I:%M %p" }
local function stamp(db, when)
    local fmt = STAMPS[db.timestamps]
    if not fmt then return nil end
    -- The game's own timestamps are on: don't stamp twice.
    local cvar = GetCVar and GetCVar("showTimestamps")
    if type(cvar) == "string" and cvar ~= "none" and cvar ~= "" then return nil end
    local s = date(fmt, when)
    if db.timestamps == "12" then s = s:gsub("^0", "") end
    return "|cff5f6672" .. s .. "|r "
end

-- Everything the options change about a plain line. Secret lines come back as they went in.
function M.format(text)
    if not usable(text) then return text end
    local db = M.db
    if db.shortChannels then text = M.shortChannels(text) end
    if db.urls then text = M.linkUrls(text) end
    local s = stamp(db)
    if s then text = s .. text end
    return text
end

-- Wraps a chat frame's AddMessage while any rewriting option is on. Blizzard's chat code calls it
-- with possibly secret text, so the wrapper is taken off again (when nobody hooked on top of it)
-- once every rewriting option is off, leaving Blizzard's path untouched. A formatting error must
-- never cost the player a message: it falls back to the original text.
function M.hookMessages(chat, on)
    if COMBATLOG and chat == COMBATLOG then return end
    if not on then
        if chat.waiWrapper and rawget(chat, "AddMessage") == chat.waiWrapper then
            chat.AddMessage = chat.waiRaw
            chat.waiWrapper, chat.waiRaw = nil, nil
        end
        return
    end
    if chat.waiWrapper then return end
    local original = chat.AddMessage
    if type(original) ~= "function" then return end
    chat.waiRaw = rawget(chat, "AddMessage")
    chat.waiWrapper = function(self, text, ...)
        if not replaying and usable(text) then
            local ok, out = pcall(M.format, text)
            if ok then text = out end
        end
        return original(self, text, ...)
    end
    chat.AddMessage = chat.waiWrapper
end

-- Without LinkUtil, our links are caught on the frame itself.
function M.hookLinks(chat)
    if (LinkUtil and LinkUtil.RegisterLinkHandler) or chat.waiLinks or not chat.HookScript then return end
    chat.waiLinks = true
    chat:HookScript("OnHyperlinkClick", guard(function(_, link)
        local url = usable(link) and link:match("^" .. LINK .. ":(.+)$")
        if url then M.openUrl(url) end
    end))
end

-- Class names, sticky channels ----------------------------------------------------------------------------

local PLAYER_TYPES = { "SAY", "YELL", "EMOTE", "GUILD", "OFFICER", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "WHISPER", "WHISPER_INFORM", "CHANNEL" }
for i = 1, 10 do PLAYER_TYPES[#PLAYER_TYPES + 1] = "CHANNEL" .. i end
local STICKY = { "SAY", "YELL", "PARTY", "RAID", "GUILD", "OFFICER", "WHISPER", "BN_WHISPER", "CHANNEL", "INSTANCE_CHAT" }

-- Class colours are a server-side chat setting: only touch it when the option actually changes.
local classApplied
local function classNames(on)
    if classApplied == on then return end
    classApplied = on
    if GetCVar and GetCVar("chatClassColorOverride") ~= nil then pcall(SetCVar, "chatClassColorOverride", on and "0" or "1") end
    for _, kind in ipairs(PLAYER_TYPES) do
        local info = type(ChatTypeInfo) == "table" and ChatTypeInfo[kind]
        if info then info.colorNameByClass = on end
        if info and SetChatColorNameByClass then pcall(SetChatColorNameByClass, kind, on) end
    end
end

local stickyOriginal
local function sticky(on)
    if type(ChatTypeInfo) ~= "table" then return end
    if not stickyOriginal then
        stickyOriginal = {}
        for _, kind in ipairs(STICKY) do
            if ChatTypeInfo[kind] then stickyOriginal[kind] = ChatTypeInfo[kind].sticky or 0 end
        end
    end
    for kind, was in pairs(stickyOriginal) do ChatTypeInfo[kind].sticky = on and 1 or was end
end

function M.applyText(db)
    classNames(db.classNames)
    sticky(db.sticky)
end

-- Copy box -----------------------------------------------------------------------------------------------

local box

local function build()
    box = CreateFrame("Frame", "WaiChatCopy", UIParent)
    box:SetSize(480, 280)
    box:SetPoint("CENTER", 0, 60)
    box:SetFrameStrata("DIALOG")
    box:SetToplevel(true)
    box:SetClampedToScreen(true)
    box:EnableMouse(true)
    box:SetMovable(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving)
    box:SetScript("OnDragStop", box.StopMovingOrSizing)
    tinsert(UISpecialFrames, "WaiChatCopy")
    T.panel(box, 10)
    box.title = T.label(box, "display", 13, C.gold)
    box.title:SetPoint("TOPLEFT", 16, -14)
    box.hint = T.label(box, "regular", 11, C.muted)
    box.hint:SetPoint("LEFT", box.title, "RIGHT", 10, 0)
    box.hint:SetText("Ctrl+C to copy · Esc when done")
    local close = T.button(box, "ghost", "×", { width = 24, height = 24, size = 16, onClick = function() box:Hide() end })
    close:SetPoint("TOPRIGHT", -8, -8)
    local well = CreateFrame("Frame", nil, box)
    well:SetPoint("TOPLEFT", 12, -40)
    well:SetPoint("BOTTOMRIGHT", -12, 12)
    T.box(well, 8, C.inset, C.line)
    local scroll = CreateFrame("ScrollFrame", nil, well)
    scroll:SetPoint("TOPLEFT", 10, -8)
    scroll:SetPoint("BOTTOMRIGHT", -10, 8)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local child = self:GetScrollChild()
        local max = math.max(0, (child and child:GetHeight() or 0) - self:GetHeight())
        self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - delta * 40)))
    end)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(T.font("regular", 12))
    edit:SetTextColor(C.text[1], C.text[2], C.text[3])
    edit:SetWidth(436)
    edit:SetScript("OnEscapePressed", function() box:Hide() end)
    -- Read-only: typing puts the text back and selects it again.
    edit:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        self:SetText(box.text or "")
        self:HighlightText()
    end)
    scroll:SetScrollChild(edit)
    box.edit, box.scroll = edit, scroll
    box:Hide()
end

-- Shows `text` in the copy box, selected, ready for Ctrl+C.
function M.copy(title, text, short)
    if not box then build() end
    box.text = text
    box.title:SetText(title)
    box:SetHeight(short and 110 or 280)
    box.edit:SetText(text)
    box:Show()
    box.edit:SetFocus()
    box.edit:HighlightText()
    box.scroll:SetVerticalScroll(0)
end

function M.openUrl(url)
    M.copy("Copy link", url, true)
end

-- Escape codes out, so the copied text is what the player read.
local function plain(text)
    return (text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", "?"):gsub("|H.-|h(.-)|h", "%1")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- The recent lines of a chat frame (the selected tab by default). Secret lines are left out.
function M.copyChat(chat)
    chat = chat or M.selected()
    local lines = {}
    local n = chat and chat.GetNumMessages and chat:GetNumMessages() or 0
    for i = math.max(1, n - 199), n do
        local text = chat:GetMessageInfo(i)
        if usable(text) then lines[#lines + 1] = plain(text) end
    end
    M.copy("Copy chat", table.concat(lines, "\n"))
end

-- History --------------------------------------------------------------------------------------------------

-- Which history option covers each event.
local GROUPS = {
    CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party", CHAT_MSG_RAID = "party", CHAT_MSG_RAID_LEADER = "party",
    CHAT_MSG_RAID_WARNING = "party", CHAT_MSG_INSTANCE_CHAT = "party", CHAT_MSG_INSTANCE_CHAT_LEADER = "party",
    CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "guild",
    CHAT_MSG_WHISPER = "whisper", CHAT_MSG_WHISPER_INFORM = "whisper",
    CHAT_MSG_SAY = "say", CHAT_MSG_YELL = "say", CHAT_MSG_EMOTE = "say",
    CHAT_MSG_CHANNEL = "channels",
}
local TAGS = {
    PARTY = "P", PARTY_LEADER = "PL", RAID = "R", RAID_LEADER = "RL", RAID_WARNING = "RW", INSTANCE_CHAT = "I",
    INSTANCE_CHAT_LEADER = "IL", GUILD = "G", OFFICER = "O", WHISPER = "From", WHISPER_INFORM = "To",
    SAY = "S", YELL = "Y", EMOTE = "E",
}

-- Local only (SavedVariables on this computer); nothing here is ever sent anywhere.
local function history()
    WaiCharDB.chatHistory = WaiCharDB.chatHistory or {}
    return WaiCharDB.chatHistory
end

local function record(event, text, sender, _, channel)
    local db = M.db.history
    local group = GROUPS[event]
    if not (db.enabled and group and db[group]) then return end
    if not (usable(text) and usable(sender)) or text == "" then return end
    local kind = event:sub(10)
    local label = TAGS[kind]
    if kind == "CHANNEL" then label = usable(channel) and channel ~= "" and abbrev(channel) or "C" end
    local list = history()
    list[#list + 1] = { t = time(), e = kind, l = label, s = sender, m = text }
    while #list > db.lines do table.remove(list, 1) end
end

local function dim(kind)
    local info = type(ChatTypeInfo) == "table" and ChatTypeInfo[kind]
    if info and info.r then return info.r * 0.6, info.g * 0.6, info.b * 0.6 end
    return C.muted[1], C.muted[2], C.muted[3]
end

-- Last session's lines, dimmed, at the top of the main chat. Runs once at login.
function M.replay()
    local db = M.db.history
    local list = WaiCharDB.chatHistory
    if not (db.enabled and list and #list > 0) then return end
    local chat = DEFAULT_CHAT_FRAME or ChatFrame1
    replaying = true
    for _, h in ipairs(list) do
        local short = Ambiguate and Ambiguate(h.s, "short") or h.s:gsub("%-.*$", "")
        local line = ("|cff5f6672%s|r [%s] |Hplayer:%s|h%s|h: %s"):format(date("%H:%M", h.t), h.l, h.s, short, h.m)
        local r, g, b = dim(h.e)
        pcall(chat.AddMessage, chat, line, r, g, b)
    end
    pcall(chat.AddMessage, chat, "|cff5f6672Earlier messages, from your last session|r")
    replaying = false
end

-- Whisper sound -----------------------------------------------------------------------------------------------

local SOUNDS = { tell = 3081, bell = 8959, ping = 3175 }
local lastSound = 0
local function whispered()
    local id = SOUNDS[M.db.whisperSound]
    if not (id and PlaySound) or GetTime() - lastSound < 1 then return end
    lastSound = GetTime()
    PlaySound(id, "Master")
end

-- Events ---------------------------------------------------------------------------------------------------------

function M.listen()
    if LinkUtil and LinkUtil.RegisterLinkHandler and not (LinkUtil.IsLinkHandlerRegistered and LinkUtil.IsLinkHandlerRegistered(LINK)) then
        LinkUtil.RegisterLinkHandler(LINK, guard(function(link, _, data)
            local url = type(data) == "table" and usable(data.options) and data.options or (usable(link) and link:match("^" .. LINK .. ":(.+)$"))
            if url then M.openUrl(url) end
        end))
    end
    local events = CreateFrame("Frame")
    for event in pairs(GROUPS) do pcall(events.RegisterEvent, events, event) end
    pcall(events.RegisterEvent, events, "CHAT_MSG_BN_WHISPER")
    events:SetScript("OnEvent", guard(function(_, event, ...)
        if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then whispered() end
        record(event, ...)
    end))
end
