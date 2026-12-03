-- Chat bubbles: Blizzard's own bubbles, reskinned. The client makes them (C_ChatBubbles hands them
-- out); we hide their art and draw a compact dark panel round the text with the speaker's name over
-- it and a small tail, fading each new one in. Inside instances the client marks every bubble
-- forbidden: no addon can touch those, so there they keep Blizzard's box. Only the font reaches them
-- (ChatBubbleFont is a shared font object), and the "In dungeons" option can hide them through the
-- chatBubbles CVars, put back on the way out. Text and names stay in memory, a few seconds at most.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.chat
local guard = ns.core.guard

local PAD_X, PAD_Y = 8, 5
local NAME_GAP = 2
local TAIL = "Interface\\AddOns\\wai\\hud\\maps\\media\\tri.tga" -- the minimap's down-pointing triangle
local FILL = T.alpha(C.bg, 0.86)
local KEEP = 30 -- seconds a message is remembered for matching it to its bubble
local FADE = 0.15

-- Chat events that make bubbles, and the ChatTypeInfo colour each speaks in.
local EVENTS = {
    CHAT_MSG_SAY = "SAY", CHAT_MSG_YELL = "YELL", CHAT_MSG_PARTY = "PARTY", CHAT_MSG_PARTY_LEADER = "PARTY_LEADER",
    CHAT_MSG_RAID = "RAID", CHAT_MSG_RAID_LEADER = "RAID_LEADER", CHAT_MSG_MONSTER_SAY = "MONSTER_SAY",
    CHAT_MSG_MONSTER_YELL = "MONSTER_YELL", CHAT_MSG_MONSTER_PARTY = "MONSTER_PARTY",
}

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function usable(v) return not secret(v) and type(v) == "string" and v ~= "" end

local FONTS = { geist = T.MEDIA .. "Geist-Regular.ttf", friz = E.media.font }

-- Speakers -------------------------------------------------------------------------------------------

local said = {} -- message text -> { name, colour, at }

local function colourFor(kind, guid)
    if usable(guid) and GetPlayerInfoByGUID then
        local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
        local c = ok and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return { c.r, c.g, c.b } end
    end
    local info = ChatTypeInfo and ChatTypeInfo[kind]
    return info and { info.r, info.g, info.b } or C.goldSoft
end

local function heard(event, text, sender, ...)
    if not (usable(text) and usable(sender)) then return end
    local now = GetTime()
    for k, v in pairs(said) do
        if now - v.at > KEEP then said[k] = nil end
    end
    local guid = select(10, ...)
    said[text] = { name = Ambiguate and Ambiguate(sender, "none") or sender, colour = colourFor(EVENTS[event], guid), at = now }
end
M.heard = heard

-- Skin ---------------------------------------------------------------------------------------------------

-- The bubble's art: every texture on its frame and the nine-slice, hidden by alpha so turning the
-- option off can bring it back.
local function art(holder, alpha)
    for _, r in ipairs({ holder:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" then r:SetAlpha(alpha) end
    end
    if type(holder.NineSlice) == "table" then holder.NineSlice:SetAlpha(alpha) end
    if type(holder.Tail) == "table" then holder.Tail:SetAlpha(alpha) end
end

-- Our panel hangs off the bubble (one level under the frame holding the text, so it draws behind it)
-- and is anchored round the text, not Blizzard's padded frame.
local function skin(bubble, holder)
    local text = holder.String
    if not text then return end
    local p = CreateFrame("Frame", nil, bubble)
    p:SetFrameLevel(math.max(0, holder:GetFrameLevel() - 1))
    p.box = T.box(p, 6, FILL, T.alpha(C.line, 0.6))
    p.tail = p:CreateTexture(nil, "BACKGROUND")
    p.tail:SetTexture(TAIL)
    p.tail:SetSize(10, 6)
    p.tail:SetPoint("TOP", p, "BOTTOM", 0, 0)
    p.tail:SetVertexColor(FILL[1], FILL[2], FILL[3], FILL[4])
    p.name = E.text(p, "display", 10, C.goldSoft)
    p.name:SetPoint("BOTTOMLEFT", text, "TOPLEFT", 0, NAME_GAP)
    p.text = text
    bubble.waiPanel, bubble.waiHolder = p, holder
    bubble:HookScript("OnShow", guard(function(self)
        if M.db.bubbles.style then T.fadeIn(self, FADE) end
    end))
    T.fadeIn(bubble, FADE)
end

-- Matches the bubble's text to who said it (never for secret text: it can't be compared) and lays the
-- panel round the text, and the name when there is one.
local function paint(bubble, db)
    local p, holder = bubble.waiPanel, bubble.waiHolder
    art(holder, 0)
    p:Show()
    local text = p.text
    text:SetTextColor(C.text[1], C.text[2], C.text[3])
    local msg = text:GetText()
    local who = db.names and usable(msg) and said[msg]
    local extra, top = 0, PAD_Y
    if who then
        p.name:SetText(who.name)
        p.name:SetTextColor(who.colour[1], who.colour[2], who.colour[3])
        p.name:Show()
        top = PAD_Y + NAME_GAP + (p.name:GetStringHeight() or 10)
        extra = math.max(0, (p.name:GetStringWidth() or 0) - (text:GetStringWidth() or 0))
    else
        p.name:Hide()
    end
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", text, "TOPLEFT", -PAD_X, top)
    p:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", PAD_X + extra, -PAD_Y)
end

local function unskin(bubble)
    if not bubble.waiPanel then return end
    bubble.waiPanel:Hide()
    art(bubble.waiHolder, 1)
end

-- Bubbles the client lets us touch: never the forbidden ones (instances).
local function bubbles()
    local list = C_ChatBubbles and C_ChatBubbles.GetAllChatBubbles and C_ChatBubbles.GetAllChatBubbles(false)
    return type(list) == "table" and list or {}
end

function M.scanBubbles()
    local db = M.db.bubbles
    for _, bubble in pairs(bubbles()) do
        if not (bubble.IsForbidden and bubble:IsForbidden()) then
            local holder = bubble.waiHolder or (bubble.GetChildren and bubble:GetChildren())
            if holder and not (holder.IsForbidden and holder:IsForbidden()) then
                if db.style then
                    if not bubble.waiPanel then skin(bubble, holder) end
                    if bubble.waiPanel then paint(bubble, db) end
                else
                    unskin(bubble)
                end
            end
        end
    end
end

-- Font: the shared font object, so even forbidden bubbles in instances get it ------------------------

local original
local function applyFont(db)
    local f = _G.ChatBubbleFont
    if not (f and f.SetFont and f.GetFont) then return end
    if not original then original = { f:GetFont() } end
    if db.bubbles.style then
        if not f:SetFont(FONTS[db.font] or E.media.font, db.bubbles.size, "") then f:SetFont(STANDARD_TEXT_FONT, db.bubbles.size, "") end
        if f.SetShadowOffset then
            f:SetShadowOffset(1, -1)
            f:SetShadowColor(0, 0, 0, 0.9)
        end
    elseif original[1] then
        f:SetFont(original[1], original[2], original[3] or "")
    end
end

-- In dungeons: Blizzard's bubbles, or none (the CVars, remembered and put back) ---------------------------

local CVARS = { "chatBubbles", "chatBubblesParty" }

local function saved()
    local hud = WaiDB and WaiDB.hud
    if not hud then return nil end
    hud.global = hud.global or {}
    hud.global.bubbleCVars = hud.global.bubbleCVars or {}
    return hud.global.bubbleCVars
end

local function getCVar(name)
    local get = C_CVar and C_CVar.GetCVar or GetCVar
    local ok, v = pcall(get, name)
    return ok and v or nil
end

local function setCVar(name, value) pcall(C_CVar and C_CVar.SetCVar or SetCVar, name, value) end

function M.bubbleZone()
    local s = saved()
    if not s then return end
    local hide = M.db.bubbles.instance == "hide" and IsInInstance and IsInInstance()
    for _, name in ipairs(CVARS) do
        if hide then
            local now = getCVar(name)
            if s[name] == nil and now ~= nil then s[name] = now end
            if now ~= "0" then setCVar(name, "0") end
        elseif s[name] ~= nil then
            setCVar(name, s[name])
            s[name] = nil
        end
    end
end

-- Module wiring (chat.lua calls these) -------------------------------------------------------------------

function M.listenBubbles()
    local f = CreateFrame("Frame")
    for e in pairs(EVENTS) do pcall(f.RegisterEvent, f, e) end
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", guard(function(_, event, ...)
        if EVENTS[event] then return heard(event, ...) end
        M.bubbleZone()
    end))
    -- New bubbles appear the frame after their message; a light scan catches them and new text.
    local wait = 0
    f:SetScript("OnUpdate", guard(function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.1 then return end
        wait = 0
        M.scanBubbles()
    end))
end

function M.applyBubbles(db)
    applyFont(db)
    M.bubbleZone()
    M.scanBubbles()
end
