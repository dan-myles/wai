-- People: the friends window (friends, Who, raid, quick join, ignore and its dialogs), the guild and
-- communities, the group finder, PvP, ready checks, the raid manager, the calendar and channels. These
-- go further than the kit's restyle: every bit of Blizzard art under a window goes (S.bare), list rows
-- become flat wai rows with a hover wash and a hairline, friends get a status dot and their class
-- colour, and the online/offline split is a section label. Only textures, fonts and colours change;
-- inviting, whispering and joining stay Blizzard's own buttons. Names are only ever coloured, never
-- read out.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end
local alpha = T.alpha

local S = {}
ns.socialSkin = S

-- Status colours borrow item quality, like the rest of wai: green online, gold away, red busy.
S.STATUS = { online = C.uncommon, away = C.gold, busy = C.red, offline = C.subtle }

-- Unit and friend data can be secret on Forever: a secret is treated as unknown.
local function plain(v)
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end
S.plain = plain

-- Class token from a token or a localized class name ("Warrior" -> "WARRIOR").
local tokens
function S.classToken(class)
    class = plain(class)
    if type(class) ~= "string" or class == "" then return nil end
    if RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then return class end
    if not tokens then
        tokens = {}
        for _, list in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
            if type(list) == "table" then
                for token, loc in pairs(list) do tokens[loc] = token end
            end
        end
    end
    return tokens[class]
end

function S.classColor(class)
    local token = S.classToken(class)
    return token and E.classColor(token) or nil
end

-- Art ----------------------------------------------------------------------------------------------
-- A texture is art when it sits on the background or border layer, or its key or name says it's a
-- frame piece, unless the key or name says it's content (icons, portraits, class and role marks).

local CONTENT = { "icon", "portrait", "class", "role", "flag", "emblem", "tabard", "check", "arrow", "status",
    "presence", "favorite", "ring", "swatch", "faction", "rank", "texture$" }
local ART = { "bg$", "background", "border", "corner", "fil+igree", "parchment", "streak", "shadow", "divider",
    "^left", "^right", "^middle", "^mid$", "^top", "^bottom", "tile", "bar$", "trim", "frame$" }
local LAYERS = { BACKGROUND = true, BORDER = true }

local function matches(s, list)
    for _, p in ipairs(list) do
        if s:find(p) then return true end
    end
    return false
end

-- Region -> its parentKey, for the frame's own regions.
local function keys(f)
    local out = {}
    for k, v in pairs(f) do
        if type(k) == "string" and type(v) == "table" then out[v] = k end
    end
    return out
end

local function label(f, r, keyed)
    local k = keyed[r] or ""
    local n = r.GetName and r:GetName() or ""
    local own = f.GetName and f:GetName()
    if own and n:sub(1, #own) == own then n = n:sub(#own + 1) end
    return (k .. " " .. n):lower():gsub("^%s+", ""):gsub("%s+$", "")
end

function S.isArt(f, r, keyed)
    if not (r.GetObjectType and r:GetObjectType() == "Texture") then return false end
    local l = label(f, r, keyed or keys(f))
    if l ~= "" and matches(l, CONTENT) then return false end
    local layer = r.GetDrawLayer and r:GetDrawLayer()
    if LAYERS[layer] then return true end
    for word in l:gmatch("%S+") do
        if matches(word, ART) then return true end
    end
    return false
end

-- Hides the art on a frame's own regions.
function S.unart(f)
    if not f or not f.GetRegions then return end
    local keyed = keys(f)
    for _, r in ipairs({ f:GetRegions() }) do
        if S.isArt(f, r, keyed) then K.hide(r) end
    end
    K.hide(K.key(f, "NineSlice"))
end

local function skip(c)
    return c.waiSkin or c.waiSkip or (c.IsForbidden and c:IsForbidden()) or K.secure(c)
end

-- A frame of nothing but textures (DialogBorderTemplate, an inset's NineSlice).
local function artOnly(c)
    if not c.GetRegions or select("#", c:GetChildren()) > 0 then return false end
    local n = 0
    for _, r in ipairs({ c:GetRegions() }) do
        if not (r.GetObjectType and r:GetObjectType() == "Texture") then return false end
        n = n + 1
    end
    return n > 0
end

-- Every Blizzard art texture under `f` (not `f` itself: K.frame strips that): insets become wai
-- insets, status bars flat bars, border frames vanish. Widgets the kit skinned, protected and
-- forbidden frames are left alone. Run it before K.walk, so the kit's own textures come after.
function S.bare(f, depth)
    depth = depth or 0
    if not f or not f.GetChildren or depth > 10 then return end
    local keyed = keys(f)
    for _, c in ipairs({ f:GetChildren() }) do
        if not skip(c) then
            local k = keyed[c] or ""
            if S.isBox(c) then
                -- Its rows are S.row's: a selected row's texture must survive.
                S.unart(c)
            elseif c.GetObjectType and c:GetObjectType() == "StatusBar" then
                K.bar(c)
            elseif S.windowish(c) then
                -- A dialog inside the window (ignore list, raid info): a wai window of its own,
                -- before the inset rule below could take its NineSlice and Bg for an inset's.
                S.window(c, { fade = false })
            elseif K.key(c, "NineSlice") and K.key(c, "Bg") then
                K.inset(c)
                S.bare(c, depth + 1)
            elseif (k == "Border" or k == "NineSlice" or k:find("Filigree") or k:find("Filligree")) and artOnly(c) then
                K.hide(c)
            else
                S.unart(c)
                S.bare(c, depth + 1)
            end
        end
    end
end

-- A frame with a window's chrome: a ×, a title bar or portrait, or a dialog's header and border.
function S.windowish(c)
    return (K.key(c, "CloseButton") or K.key(c, "TitleContainer") or K.key(c, "PortraitContainer")
        or (K.key(c, "Header") and K.key(c, "Border"))) and true or false
end

-- A whole window: wai frame, tabs, every art texture gone, every standard widget skinned, the
-- lists' rows made wai rows, and a short fade in when it opens.
function S.window(f, opts)
    if not f then return end
    opts = opts or {}
    K.frame(f, opts.frame)
    K.tabs(f)
    S.bare(f)
    K.walk(f)
    S.lists(f, opts.row)
    if opts.fade ~= false then S.fade(f) end
end

-- Quiet motion: the window fades in over 0.15s when it opens. Its own driver, never the frame's.
function S.fade(f)
    if not f or f.waiFade or K.secure(f) or not f.HookScript then return end
    local driver = CreateFrame("Frame", nil, f)
    driver.waiSkip = true
    driver:Hide()
    f.waiFade = driver
    local t = 0
    driver:SetScript("OnUpdate", guard(function(self, elapsed)
        t = t + elapsed
        f:SetAlpha(math.min(1, t / 0.15))
        if t >= 0.15 then self:Hide() end
    end))
    f:HookScript("OnShow", guard(function()
        t = 0
        f:SetAlpha(0)
        driver:Show()
    end))
end

-- Rows ---------------------------------------------------------------------------------------------
-- A list row: its plates and Blizzard's glowing highlight go; a 6% gold wash on hover, a hairline
-- under it, and a selected state as a gold wash with a goldSoft edge.

local SELECTED = { "Selected", "selected", "Selection", "SelectedTexture", "selectedTexture", "SelectedHighlight",
    "SelectedBackground" }

function S.row(row, style)
    if not row or row.waiSkin or K.secure(row) or not row.CreateTexture then return row end
    row.waiSkin = "row"
    local keep = {}
    for _, k in ipairs(SELECTED) do
        local t = K.key(row, k)
        if t and t.GetObjectType and t:GetObjectType() == "Texture" then
            keep[t] = true
            t:SetAlpha(1)
            t:SetTexture(T.SOLID)
            t:SetTexCoord(0, 1, 0, 1)
            E.paint(t, alpha(C.gold, 0.1))
            local edge = T.solid(row, "ARTWORK", C.goldSoft)
            edge:SetWidth(2)
            edge:SetPoint("TOPLEFT", t, "TOPLEFT")
            edge:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT")
            -- The edge follows the selection's own Show/Hide.
            hooksecurefunc(t, "Show", guard(function() edge:Show() end))
            hooksecurefunc(t, "Hide", guard(function() edge:Hide() end))
            hooksecurefunc(t, "SetShown", guard(function(_, on) edge:SetShown(on and true or false) end))
            edge:SetShown(t:IsShown() and true or false)
        end
    end
    local keyed = keys(row)
    for _, r in ipairs({ row:GetRegions() }) do
        if not keep[r] and r.GetObjectType and r:GetObjectType() == "Texture" then
            local layer = r.GetDrawLayer and r:GetDrawLayer()
            if layer == "HIGHLIGHT" or S.isArt(row, r, keyed) then K.hide(r) end
        end
    end
    K.hide(row.GetHighlightTexture and row:GetHighlightTexture())
    K.hide(K.key(row, "NineSlice"))
    row.waiWash = T.solid(row, "BACKGROUND", alpha(C.gold, 0.06), -5)
    row.waiWash:SetAllPoints()
    row.waiWash:Hide()
    row.waiRule = T.solid(row, "BACKGROUND", alpha(C.line, 0.7), -4)
    row.waiRule:SetHeight(T.px())
    row.waiRule:SetPoint("BOTTOMLEFT", 4, 0)
    row.waiRule:SetPoint("BOTTOMRIGHT", -4, 0)
    if row.HookScript then
        row:HookScript("OnEnter", guard(function() row.waiWash:Show() end))
        row:HookScript("OnLeave", guard(function() row.waiWash:Hide() end))
    end
    -- Buttons on the row (accept, decline, join) in the wai style.
    K.walk(row)
    if style then style(row) end
    return row
end

-- Every ScrollBox under `f` gets its rows skinned as they're made.
function S.lists(f, style, depth)
    depth = depth or 0
    if not f or not f.GetChildren or depth > 8 then return end
    for _, c in ipairs({ f:GetChildren() }) do
        if not c.waiSkip and not (c.IsForbidden and c:IsForbidden()) then
            if S.isBox(c) then
                K.list(c, function(row) S.row(row, style) end)
            else
                S.lists(c, style, depth + 1)
            end
        end
    end
end

-- A ScrollBox: its rows live on its ScrollTarget.
function S.isBox(c)
    return K.key(c, "ScrollTarget") ~= nil and type(c.ForEachFrame) == "function"
end

-- A section label: gold-dim Friz caps between two faded gold hairlines.
function S.section(f, text)
    if not f or f.waiSection then return f and f.waiSection end
    local fs = T.label(f, "display", 10, C.goldDim)
    fs:SetJustifyH("CENTER")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    local left, right = T.fadedLine(f, C.goldDim), T.fadedLine(f, C.goldDim)
    left.waiSkip, right.waiSkip = true, true
    left:SetPoint("LEFT", 8, 0)
    left:SetPoint("RIGHT", fs, "LEFT", -8, 0)
    right:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    right:SetPoint("RIGHT", -8, 0)
    f.waiSection = fs
    return fs
end

-- Small icon buttons ---------------------------------------------------------------------------------
-- A round outline button with a glyph (invite +, month < >, maximise): slate disc, hairline ring,
-- goldSoft glyph that turns gold on hover, subtle when disabled.

function S.glyph(b, glyph, size)
    if not b or b.waiSkin or K.secure(b) then return b end
    b.waiSkin = "glyph"
    size = size or 20
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if b[g] then K.hide(b[g](b)) end
    end
    S.unart(b)
    local disc = T.dot(b, size, C.panel, "BACKGROUND")
    disc:SetPoint("CENTER")
    local ring = b:CreateTexture(nil, "BORDER")
    ring:SetTexture(T.RING)
    ring:SetSize(size, size)
    ring:SetPoint("CENTER")
    local fs = T.label(b, "display", math.floor(size * 0.7), C.goldSoft)
    fs:SetJustifyH("CENTER")
    fs:SetPoint("CENTER", 0, 1)
    fs:SetText(glyph)
    b.waiGlyph, b.waiDisc, b.waiRingTex = fs, disc, ring
    local function draw()
        local on = not b.IsEnabled or b:IsEnabled() ~= false
        local lit = on and b.waiHover
        E.paint(ring, lit and C.goldSoft or C.line)
        E.paint(disc, lit and C.panelHover or C.panel)
        K.paint(fs, not on and C.subtle or lit and C.gold or C.goldSoft)
    end
    b.waiPaint = draw
    b:HookScript("OnEnter", guard(function() b.waiHover = true draw() end))
    b:HookScript("OnLeave", guard(function() b.waiHover = false draw() end))
    b:HookScript("OnEnable", guard(draw))
    b:HookScript("OnDisable", guard(draw))
    draw()
    return b
end

-- Side tabs (communities' chat/roster/info, the raid manager's): a square icon in a hairline box, gold
-- edge and wash when checked.
function S.sideTab(tab)
    if not tab or tab.waiSkin or K.secure(tab) then return tab end
    tab.waiSkin = "sidetab"
    S.unart(tab)
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        if tab[g] then K.hide(tab[g](tab)) end
    end
    local icon = K.key(tab, "Icon") or K.key(tab, "icon")
    if icon and icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    tab.waiBorder = K.border(tab, nil, C.line, C.inset)
    local checked = tab.GetCheckedTexture and tab:GetCheckedTexture()
    if checked then
        checked:SetTexture(T.SOLID)
        checked:SetTexCoord(0, 1, 0, 1)
        E.paint(checked, alpha(C.gold, 0.14))
        checked:ClearAllPoints()
        checked:SetAllPoints(tab)
    end
    local function draw()
        local on = tab.GetChecked and tab:GetChecked() and true or false
        tab.waiBorder:SetBorder((on or tab.waiHover) and C.goldSoft or C.line)
    end
    if tab.SetChecked then hooksecurefunc(tab, "SetChecked", guard(draw)) end
    tab:HookScript("OnEnter", guard(function() tab.waiHover = true draw() end))
    tab:HookScript("OnLeave", guard(function() tab.waiHover = false draw() end))
    tab:HookScript("OnClick", guard(draw))
    draw()
    return tab
end

-- Friends ------------------------------------------------------------------------------------------

local function bt(name, fallback)
    local v = _G[name]
    return type(v) == "number" and v or fallback
end

local function elementData(row)
    if type(row.GetElementData) ~= "function" then return nil end
    local ok, data = pcall(row.GetElementData, row)
    return ok and type(data) == "table" and data or nil
end

local function kind(row)
    local v = row.buttonType
    if type(v) ~= "number" then
        local data = elementData(row)
        v = data and data.buttonType
    end
    return type(v) == "number" and v or nil
end

-- Online, away, busy and class of the friend on a row; nil for rows that aren't friends.
function S.friend(row)
    local which, id = kind(row), row.id
    if type(id) ~= "number" then return nil end
    if which == bt("FRIENDS_BUTTON_TYPE_WOW", 3) then
        local info = C_FriendList and C_FriendList.GetFriendInfoByIndex and C_FriendList.GetFriendInfoByIndex(id)
        if type(info) ~= "table" then return nil end
        return { online = plain(info.connected), away = plain(info.afk), busy = plain(info.dnd),
            class = info.className or info.classTag }
    end
    if which == bt("FRIENDS_BUTTON_TYPE_BNET", 2) then
        local info = C_BattleNet and C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(id)
        if type(info) ~= "table" then return nil end
        local game = type(info.gameAccountInfo) == "table" and info.gameAccountInfo or {}
        local wow = plain(game.clientProgram) == (BNET_CLIENT_WOW or "WoW")
        return { online = plain(game.isOnline), away = plain(info.isAFK) or plain(game.isGameAFK),
            busy = plain(info.isDND) or plain(game.isGameBusy), class = wow and game.className or nil }
    end
    return nil
end

function S.status(f)
    if not f or not f.online then return "offline" end
    if f.busy then return "busy" end
    if f.away then return "away" end
    return "online"
end

-- After Blizzard fills a friend row: the dot takes the status, the name the class colour (muted when
-- offline), the second line muted.
function S.friendState(row)
    if not row or row.waiSkin ~= "row" or not row.waiDot then return end
    local f = S.friend(row)
    if not f then return row.waiDot:Hide() end
    local status = S.status(f)
    row.waiDot:Show()
    E.paint(row.waiDot, S.STATUS[status])
    row.waiDot:SetAlpha(status == "offline" and 0.6 or 1)
    local name, info = K.key(row, "name"), K.key(row, "info")
    if status == "offline" then
        K.paint(name, C.subtle)
        K.paint(info, C.subtle)
        return
    end
    K.paint(name, S.classColor(f.class) or C.text)
    K.paint(info, C.muted)
end

local function friendRow(row)
    local which = kind(row)
    -- The divider between online and offline friends becomes a section label.
    local bare = not (K.key(row, "name") or K.key(row, "Text") or K.key(row, "Name"))
    if which == bt("FRIENDS_BUTTON_TYPE_DIVIDER", 1) or bare then
        for _, r in ipairs({ row:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "Texture" then K.hide(r) end
        end
        row.waiRule:Hide()
        S.section(row, (FRIENDS_LIST_OFFLINE or "Offline"):upper())
        return
    end
    -- Invite headers ("Friend requests (2)") are section labels too, Blizzard's text in gold-dim Friz.
    local header = K.key(row, "Text")
    if header and not K.key(row, "name") and not K.key(row, "Name") then
        K.text(header, "display", 10, C.goldDim)
        return
    end
    local status = K.key(row, "status")
    if status then
        K.hide(status)
        row.waiDot = T.dot(row, 8, C.subtle, "ARTWORK")
        row.waiDot:SetPoint("CENTER", status, "CENTER")
    end
    K.text(K.key(row, "name"), "display", 12, C.text)
    K.text(K.key(row, "info"), "regular", 11, C.muted)
    K.text(K.key(row, "Name"), "display", 12, C.text)
    S.glyph(K.key(row, "travelPassButton"), "+", 20)
    local fav = K.key(row, "Favorite") or K.key(row, "favorite")
    if fav then E.paint(fav, C.goldSoft) end
    S.friendState(row)
end

-- Who: the player's name in their class colour (Blizzard colours only the class column).
local function whoRow(row)
    K.text(K.key(row, "Name"), "display", 12, C.text)
    for _, k in ipairs({ "Variable", "Level", "Class" }) do
        local fs = K.key(row, k)
        if fs and fs.SetFontObject then fs:SetFontObject(T.font("regular", 11)) end
    end
end

local function whoState(row)
    if not row or row.waiSkin ~= "row" then return end
    local data = elementData(row)
    local info = data and (type(data.info) == "table" and data.info or nil)
    local index = (data and data.index) or row.index
    if not info and type(index) == "number" and C_FriendList and C_FriendList.GetWhoInfo then
        info = C_FriendList.GetWhoInfo(index)
    end
    if type(info) ~= "table" then return end
    K.paint(K.key(row, "Name"), S.classColor(info.filename or info.classStr) or C.text)
end

local function eachRow(box, fn)
    if not box or not box.ForEachFrame then return end
    box:ForEachFrame(function(row) fn(row) end)
end

-- The friends window's top: the Battle.net bar (tag, broadcast) and the status picker.
local function header(f)
    local head = K.key(f, "FriendsTabHeader") or _G.FriendsTabHeader
    if not head then return end
    S.unart(head)
    S.bare(head)
    K.tabs(head)
    K.walk(head)
    local bnet = _G.FriendsFrameBattlenetFrame or K.key(head, "BattlenetFrame")
    if bnet then
        K.text(K.key(bnet, "Tag"), "display", 12, C.rare)
        local box = K.rect(bnet, nil, 0, -1, 0, 1)
        bnet.waiBorder = bnet.waiBorder or K.border(bnet, box, C.line, C.inset)
    end
end

M.add("friends", {
    label = "Friends",
    hint = "Friends with status dots and class colours, Who, raid, quick join and ignore",
    -- SocialUIFrame is Forever's own friends window (Blizzard_SocialUI).
    frames = { "FriendsFrame", "SocialUIFrame", "FriendsFrame.IgnoreListWindow", "AddFriendFrame", "FriendsFriendsFrame",
        "RaidInfoFrame", "WhoFrame", "RaidFrame", "QuickJoinFrame", "RecruitAFriendFrame", "QuickJoinRoleSelectionFrame" },
    apply = function(_, f, path)
        -- Who, raid, quick join and recruit-a-friend are tab pages inside FriendsFrame: no window of their own.
        if path == "WhoFrame" or path == "RaidFrame" or path == "QuickJoinFrame" or path == "RecruitAFriendFrame" then
            K.strip(f)
            S.bare(f)
            for i = 1, 4 do K.header(_G["WhoFrameColumnHeader" .. i]) end
            K.edit(_G.WhoFrameEditBox)
            K.walk(f)
            if path == "WhoFrame" then
                local box = K.key(f, "ScrollBox")
                S.lists(f, whoRow)
                if box and box.Update then
                    hooksecurefunc(box, "Update", guard(function() eachRow(box, whoState) end))
                    eachRow(box, whoState)
                end
                K.text(_G.WhoFrameTotals, "regular", 11, C.muted)
            else
                S.lists(f)
            end
            K.ink({ "RaidFrameRaidDescription", "RaidFrameNotInRaid.ExplanationText" }, C.text)
            return
        end
        if path ~= "FriendsFrame" and path ~= "SocialUIFrame" then
            S.window(f)
            return
        end
        K.frame(f)
        K.tabs(f)
        header(f)
        S.bare(f)
        K.walk(f)
        local list = path == "FriendsFrame" and (_G.FriendsListFrame or K.key(f, "FriendsListFrame")) or nil
        S.lists(list or f, friendRow)
        -- Blizzard fills each friend row here, on every update; ours paints after it.
        K.hook("FriendsFrame_UpdateFriendButton", function(row) S.friendState(row) end)
        S.fade(f)
    end,
})

-- Guild and communities ----------------------------------------------------------------------------
-- The guild and communities window (Blizzard_Communities; Forever's guild UI is the Mainline one):
-- the community list on the left as flat rows with ringed icons, the side tabs as hairline boxes, the
-- roster's column headers flat, member rows as wai rows (Blizzard keeps colouring names by class),
-- chat in an inset, and every dialog it opens as a wai window.

-- A community on the list: Blizzard's plate and gold-leaf selection go, the icon's ring turns goldSoft.
local function communityRow(row)
    local ring = K.key(row, "IconRing")
    if ring then
        ring:SetAlpha(1)
        if ring.SetDesaturated then ring:SetDesaturated(true) end
        E.paint(ring, C.goldSoft)
    end
    K.text(K.key(row, "Name"), "display", 12, C.text)
end

-- The roster's column headers are pooled: skin each one LayoutColumns acquires.
local function columns(display)
    if not display or display.waiColumns then return end
    display.waiColumns = true
    S.unart(display)
    S.bare(display)
    local function each()
        local pool = K.key(display, "columnHeaders")
        if pool and pool.EnumerateActive then
            for header in pool:EnumerateActive() do K.header(header) end
        end
        K.walk(display)
    end
    if display.LayoutColumns then hooksecurefunc(display, "LayoutColumns", guard(each)) end
    each()
end

local TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab" }

local function communities(f)
    K.frame(f)
    K.tabs(f)
    for _, k in ipairs(TABS) do S.sideTab(K.key(f, k)) end
    local mm = K.key(f, "MaximizeMinimizeFrame")
    if mm then
        S.glyph(K.key(mm, "MaximizeButton"), "+", 18)
        S.glyph(K.key(mm, "MinimizeButton"), "-", 18)
    end
    local list = K.key(f, "CommunitiesList")
    if list then
        S.unart(list)
        S.lists(list, communityRow)
    end
    local roster = K.key(f, "MemberList")
    if roster then columns(K.key(roster, "ColumnDisplay")) end
    S.bare(f)
    K.walk(f)
    S.lists(f)
    -- The chat's own edit box has InputBoxTemplate art the walk might not find.
    K.edit(K.key(f, "ChatEditBox"))
    for _, k in ipairs({ "GuildMemberDetailFrame", "NotificationSettingsDialog", "RecruitmentDialog", "EditStreamDialog" }) do
        local d = K.key(f, k)
        if d and not d.waiSkin then S.window(d, { fade = false }) end
    end
    S.fade(f)
end

M.add("guild", {
    label = "Guild and communities",
    hint = "Community list, roster, chat and guild info, and the dialogs they open",
    frames = { "CommunitiesFrame", "GuildFrame", "CommunitiesGuildLogFrame", "CommunitiesGuildTextEditFrame",
        "CommunitiesGuildNewsFiltersFrame", "CommunitiesAvatarPickerDialog", "CommunitiesTicketManagerDialog",
        "ClubFinderGuildFinderFrame.RequestToJoinFrame", "ClubFinderCommunityAndGuildFinderFrame.RequestToJoinFrame",
        "GuildControlUI" },
    apply = function(_, f, path)
        if path == "CommunitiesFrame" then return communities(f) end
        S.window(f, { fade = path == "GuildFrame" })
    end,
})

-- Groups -------------------------------------------------------------------------------------------
-- The group finder (Forever's is Blizzard_GroupFinder_VanillaStyle's LFGParentFrame; PVEFrame
-- on clients that have it), PvP and battlegrounds, the ready check and the raid frame manager. Queueing,
-- posting, joining and answering stay Blizzard's own buttons, restyled.

-- A group listing: the leader's name in gold Friz, the rest in Geist (their own colours kept).
local function listing(row)
    K.text(K.key(row, "Name"), "display", 12, C.gold)
    for _, k in ipairs({ "ActivityName", "Level", "Comment", "NewPlayerFriendlyText" }) do
        local fs = K.key(row, k)
        if fs and fs.SetFontObject then fs:SetFontObject(E.T.font("regular", 11)) end
    end
end

M.add("lfg", {
    label = "Group finder",
    hint = "Listing and browsing groups",
    frames = { "LFGParentFrame", "PVEFrame", "LFGListingFrame", "LFGBrowseFrame", "LFGWhoListFrame", "LFGListFrame" },
    apply = function(_, f, path)
        -- Listing, browse and who are pages inside LFGParentFrame.
        if path ~= "LFGParentFrame" and path ~= "PVEFrame" then
            K.strip(f)
            S.bare(f)
            K.walk(f)
            S.lists(f, listing)
            return
        end
        S.window(f, { row = listing })
    end,
})

M.add("pvp", {
    label = "PvP",
    hint = "Battlegrounds, honor, the scoreboard and the queue pop",
    frames = { "PVPFrame", "PVPUIFrame", "PVPParentFrame", "HonorFrame", "BattlefieldFrame", "PVPMatchResults",
        "PVPMatchScoreboard", "PVPReadyDialog", "WorldStateScoreFrame" },
    apply = function(_, f, path)
        -- HonorFrame is a page of the character window on Classic-style clients.
        if path == "HonorFrame" then
            S.bare(f)
            K.walk(f)
            return
        end
        S.window(f, { fade = path ~= "PVPReadyDialog" })
    end,
})

-- The question box players answer is ReadyCheckListenerFrame; ReadyCheckFrame only holds it.
M.add("readycheck", {
    label = "Ready check",
    frames = { "ReadyCheckListenerFrame", "ReadyCheckFrame" },
    apply = function(_, f, path)
        -- The holder gets no panel of its own: the listener's would sit on a second one.
        if path == "ReadyCheckFrame" then
            S.unart(f)
            S.bare(f)
            K.walk(f)
            return
        end
        S.window(f, { fade = false })
        K.button(_G.ReadyCheckFrameYesButton)
        K.button(_G.ReadyCheckFrameNoButton)
        K.text(_G.ReadyCheckFrameText, "regular", 13, C.text)
    end,
})

-- Blizzard's raid manager (the slide-out on the left), when the wai raid frames don't replace it.
-- Its marker buttons are secure and stay untouched.
M.add("raidmanager", {
    label = "Raid frame manager",
    frames = { "CompactRaidFrameManager" },
    when = function()
        local units = E.modules.units
        return not (units and units.running and units.db and units.db.raid and units.db.raid.enabled)
    end,
    apply = function(_, f)
        S.unart(f)
        for _, k in ipairs({ "BorderTopLeft", "BorderTop", "BorderTopRight", "BorderRight", "BorderBottomRight",
            "BorderBottom", "BorderBottomLeft", "BorderLeft", "Background" }) do
            K.hide(K.part(f, k))
        end
        if not f.waiPanel then f.waiPanel = E.panel(f, "panel", E.T.alpha(C.goldDim, 0.85)) end
        local toggle = K.key(f, "toggleButton") or _G.CompactRaidFrameManagerToggleButton
        if toggle and not K.secure(toggle) then
            local arrow = toggle.GetNormalTexture and toggle:GetNormalTexture()
            if arrow then E.paint(arrow, C.goldSoft) end
        end
        S.bare(f)
        K.walk(f)
    end,
})

-- Calendar and channels ----------------------------------------------------------------------------
-- The calendar (Blizzard_Calendar) and chat channels (Blizzard_Channels, plus chat settings). The
-- calendar becomes a grid of slate cells on the window's dark ground, weekday labels in gold-dim caps,
-- today in a goldSoft hairline, the month in gold Friz with round < > buttons.

local function day(b)
    if not b or b.waiSkin or K.secure(b) then return end
    b.waiSkin = "day"
    S.unart(b)
    K.hide(b.GetHighlightTexture and b:GetHighlightTexture())
    -- One unit short on the right and bottom, so the window's ground draws the grid lines.
    local cell = K.rect(b, nil, 0, 0, -1, 1)
    b.waiCell = K.border(b, cell, C.clear, C.panel)
    local wash = T.solid(b, "BACKGROUND", T.alpha(C.gold, 0.06), -5)
    wash:SetAllPoints(cell)
    wash:Hide()
    b:HookScript("OnEnter", guard(function() wash:Show() end))
    b:HookScript("OnLeave", guard(function() wash:Hide() end))
    local n = b.GetName and b:GetName()
    local date = n and _G[n .. "DateFrameDate"]
    if date and date.SetFontObject then date:SetFontObject(T.font("display", 11)) end
    S.bare(b)
end

-- Today: Blizzard anchors CalendarTodayFrame on today's day button; ours outlines that button.
local function today(f)
    local mark = _G.CalendarTodayFrame
    if not mark then return end
    -- All of it is glow art.
    for _, r in ipairs({ mark:GetRegions() }) do
        if r.GetObjectType and r:GetObjectType() == "Texture" then K.hide(r) end
    end
    S.bare(mark)
    local outline = f.waiToday
    if not outline then
        outline = CreateFrame("Frame", nil, f)
        outline.waiSkip = true
        outline.border = K.border(outline, nil, C.goldSoft, T.alpha(C.gold, 0.08), "OVERLAY")
        f.waiToday = outline
    end
    local _, anchor = mark:GetPoint(1)
    outline:ClearAllPoints()
    if type(anchor) ~= "table" or not mark:IsShown() then return outline:Hide() end
    outline:SetPoint("TOPLEFT", anchor, "TOPLEFT")
    outline:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -1, 1)
    outline:SetFrameLevel((anchor.GetFrameLevel and anchor:GetFrameLevel() or 1) + 2)
    outline:Show()
end

local function calendar(f)
    K.frame(f, { portrait = "hide" })
    for i = 1, 42 do day(_G["CalendarDayButton" .. i]) end
    for i = 1, 7 do
        local w = _G["CalendarWeekday" .. i]
        if w then
            S.unart(w)
            K.text(K.key(w, "Name") or _G["CalendarWeekday" .. i .. "Name"], "display", 10, C.goldDim)
        end
    end
    K.text(_G.CalendarMonthName, "display", 15, C.gold)
    K.text(_G.CalendarYearName, "display", 11, C.muted)
    S.glyph(_G.CalendarPrevMonthButton, "<", 22)
    S.glyph(_G.CalendarNextMonthButton, ">", 22)
    K.close(_G.CalendarCloseButton)
    S.bare(f)
    K.walk(f)
    today(f)
    K.hook("CalendarFrame_Update", function() today(f) end)
    S.fade(f)
end

M.add("calendar", {
    label = "Calendar",
    hint = "The month grid, events and holidays",
    frames = { "CalendarFrame", "CalendarViewHolidayFrame", "CalendarCreateEventFrame", "CalendarViewEventFrame",
        "CalendarViewRaidFrame", "CalendarEventPickerFrame", "CalendarTexturePickerFrame", "CalendarMassInviteFrame" },
    apply = function(_, f, path)
        if path == "CalendarFrame" then return calendar(f) end
        S.window(f, { fade = false, frame = { portrait = "hide" } })
    end,
})

-- Channel headers ("Global", "Custom") as section labels; channel rows as wai rows.
local function channelRow(row)
    local text = K.key(row, "Text")
    if not text then return end
    if row.header or K.key(row, "Collapsed") then
        K.text(text, "display", 10, C.goldDim)
    elseif text.SetFontObject then
        text:SetFontObject(T.font("regular", 12))
    end
end

M.add("channels", {
    label = "Chat channels and settings",
    frames = { "ChannelFrame", "ChatConfigFrame", "CreateChannelPopup" },
    apply = function(_, f, path)
        S.window(f, { row = path == "ChannelFrame" and channelRow or nil, fade = path == "ChannelFrame" })
    end,
})

-- Dev: the frame tree ----------------------------------------------------------------------------
-- With dev mode on, the first time each social window opens its structure (keys, types, global names,
-- layers, atlases, sizes; never any text) goes to WaiDB.devFrames, saved on the next reload, so an
-- agent can see Forever's own layouts. Off, this does nothing.

local DUMP = { "FriendsFrame", "SocialUIFrame", "CommunitiesFrame", "GuildFrame", "LFGParentFrame", "PVEFrame",
    "PVPFrame", "PVPUIFrame", "PVPParentFrame", "BattlefieldFrame", "CalendarFrame", "ChannelFrame",
    "ReadyCheckFrame", "RaidFrame", "WhoFrame" }

local function dev()
    return ns.settings and ns.settings.get and ns.settings.get("dev") == true
end

local function describe(f, path, out, depth)
    if #out > 1500 or depth > 7 then return end
    local keyed = keys(f)
    local function line(o, p)
        local t = o.GetObjectType and o:GetObjectType() or "?"
        local n = o.GetName and o:GetName()
        local s = ("%s %s"):format(p, t)
        if type(n) == "string" then s = s .. " name=" .. n end
        local ok, w, h = pcall(function() return o:GetWidth(), o:GetHeight() end)
        if ok and type(w) == "number" and type(h) == "number" then s = s .. (" %dx%d"):format(w, h) end
        if o.IsShown and not o:IsShown() then s = s .. " hidden" end
        if t == "Texture" then
            local layer = o.GetDrawLayer and o:GetDrawLayer()
            local atlas = o.GetAtlas and o:GetAtlas()
            local file = o.GetTexture and o:GetTexture()
            s = s .. " " .. tostring(layer)
            if atlas then s = s .. " atlas=" .. tostring(atlas) elseif file then s = s .. " tex=" .. tostring(file) end
            if o.GetAlpha and o:GetAlpha() == 0 then s = s .. " a0" end
        elseif t == "FontString" then
            local text = o.GetText and o:GetText()
            s = s .. ((type(text) == "string" and text ~= "") and " (text)" or " (empty)")
        else
            if o.IsProtected and o:IsProtected() then s = s .. " protected" end
            local scripts = {}
            if o.ForEachFrame then scripts[#scripts + 1] = "ForEachFrame" end
            if o.GetChecked then scripts[#scripts + 1] = "Check" end
            if #scripts > 0 then s = s .. " [" .. table.concat(scripts, ",") .. "]" end
        end
        out[#out + 1] = s
    end
    for _, r in ipairs({ f:GetRegions() }) do
        line(r, path .. "." .. (keyed[r] or "?"))
    end
    for _, c in ipairs({ f:GetChildren() }) do
        if not (c.IsForbidden and c:IsForbidden()) then
            local p = path .. "." .. (keyed[c] or "?")
            line(c, p)
            describe(c, p, out, depth + 1)
        end
    end
end

local function dump(path)
    if not dev() or not WaiDB then return end
    WaiDB.devFrames = WaiDB.devFrames or {}
    local f = _G[path]
    if type(f) ~= "table" or not f.GetChildren then return end
    local out = {}
    local ok, err = pcall(describe, f, path, out, 0)
    if not ok then out[#out + 1] = "error " .. tostring(err) end
    WaiDB.devFrames[path] = out
end

local hooked = {}
local function watch()
    if not dev() then return end
    for _, path in ipairs(DUMP) do
        local f = _G[path]
        if type(f) == "table" and f.HookScript and not hooked[path] then
            hooked[path] = true
            f:HookScript("OnShow", guard(function() dump(path) end))
            if f:IsShown() then dump(path) end
        end
    end
end

E.on("ADDON_LOADED", watch)
E.on("PLAYER_ENTERING_WORLD", function()
    if WaiDB and dev() then WaiDB.devFrames = {} end
    watch()
end)
