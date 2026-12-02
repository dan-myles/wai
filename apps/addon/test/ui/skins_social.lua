-- Social skins: the friends window (rows with status dots and class colours, the offline section,
-- Who, ignore, dialogs), communities, the group finder, ready check, calendar and channels, on
-- retail-shaped stub frames. Every texture a stub marks as Blizzard art must end up hidden, content
-- (icons, rings) must stay, and nothing protected is ever reached.

local W -- the stub, set in stubs
local ART, CONTENT = {}, {}

local function tex(parent, key, layer, isArt)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  if key then parent[key] = t end
  if isArt == true then ART[#ART + 1] = t elseif isArt == false then CONTENT[#CONTENT + 1] = t end
  return t
end
local function art(parent, key, layer) return tex(parent, key, layer or "BACKGROUND", true) end

local function text(parent, key, s)
  local fs = parent:CreateFontString()
  fs.text = s or ""
  if key then parent[key] = fs end
  return fs
end

local function states(b)
  local n, p, h, d = art(b, nil, "ARTWORK"), art(b, nil, "ARTWORK"), art(b, nil, "HIGHLIGHT"), art(b, nil, "ARTWORK")
  b.GetNormalTexture = function() return n end
  b.GetPushedTexture = function() return p end
  b.GetHighlightTexture = function() return h end
  b.GetDisabledTexture = function() return d end
end

local function button(parent, name, key, caption)
  local b = CreateFrame("Button", name, parent)
  if key then parent[key] = b end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do art(b, k) end
  states(b)
  b.Text = text(b, nil, caption or "Okay")
  b.GetFontString = function() return b.Text end
  b.GetText = function() return b.Text.text end
  return b
end

-- WhoFrameColumnHeaderTemplate / ColumnDisplayButtonTemplate: three slices and a highlight.
local function header(parent, name)
  local h = CreateFrame("Button", name, parent)
  for _, k in ipairs({ "Left", "Middle", "Right" }) do art(h, k) end
  local hl = art(h, nil, "HIGHLIGHT")
  h.GetHighlightTexture = function() return hl end
  h.Arrow = tex(h, nil, "ARTWORK", false)
  return h
end

local function close(parent)
  local b = CreateFrame("Button", nil, parent)
  parent.CloseButton = b
  states(b)
  b.GetText = function() return nil end
  return b
end

local function tab(parent, name, caption)
  local t = CreateFrame("Button", name, parent)
  for _, k in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do art(t, k) end
  -- PanelTabButtonTemplate has no state textures, only a highlight.
  local hl = art(t, nil, "HIGHLIGHT")
  t.GetHighlightTexture = function() return hl end
  t.Text = text(t, nil, caption)
  return t
end

local function edit(parent, name, key)
  local e = CreateFrame("EditBox", name, parent)
  if key then parent[key] = e end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do art(e, k) end
  return e
end

-- PortraitFrameTemplate: NineSlice, Bg, portrait, title, ×, inset, tabs.
local function window(name, title, ntabs, parent)
  local f = CreateFrame("Frame", name, parent or UIParent)
  f.NineSlice = CreateFrame("Frame", nil, f)
  art(f.NineSlice, nil)
  f.Bg = art(f, nil)
  f.TopTileStreaks = art(f, nil, "BORDER")
  f.PortraitContainer = CreateFrame("Frame", nil, f)
  f.PortraitContainer.portrait = tex(f.PortraitContainer, nil, "OVERLAY", false)
  f.TitleContainer = CreateFrame("Frame", nil, f)
  f.TitleContainer.TitleText = text(f.TitleContainer, nil, title)
  close(f)
  f.Inset = CreateFrame("Frame", nil, f)
  f.Inset.Bg = art(f.Inset, nil)
  f.Inset.NineSlice = CreateFrame("Frame", nil, f.Inset)
  for i = 1, ntabs or 0 do tab(f, name .. "Tab" .. i, "Tab " .. i) end
  f:Hide()
  return f
end

-- A WowScrollBoxList: rows on its ScrollTarget; Update re-runs the list's initializer on each row.
local function box(parent, init)
  local b = CreateFrame("Frame", nil, parent)
  parent.ScrollBox = b
  b.ScrollTarget = CreateFrame("Frame", nil, b)
  art(b, "Shadows", "OVERLAY")
  b.rows = {}
  b.ForEachFrame = function(self, fn) for _, r in ipairs(self.rows) do fn(r) end end
  b.GetFrames = function(self) return self.rows end
  b.Update = function(self) if init then for _, r in ipairs(self.rows) do init(r) end end end
  b.add = function(self, data, build)
    local r = CreateFrame("Button", nil, self.ScrollTarget)
    r.GetElementData = function() return data end
    build(r, data)
    self.rows[#self.rows + 1] = r
    return r
  end
  return b
end

-- FriendsListButtonTemplate.
local function friendRow(r, data)
  -- The stub keeps a frame's name in `name`, which the template uses for the name FontString.
  r.GetName = function() return nil end
  r.buttonType, r.id = data.buttonType, data.id
  art(r, "background")
  r.status = tex(r, nil, "ARTWORK")
  r.gameIcon = tex(r, nil, "ARTWORK", false)
  r.name = text(r, nil, "A Friend")
  r.info = text(r, nil, "Ashenvale")
  r.travelPassButton = CreateFrame("Button", nil, r)
  states(r.travelPassButton)
  local hl = art(r, nil, "HIGHLIGHT")
  r.GetHighlightTexture = function() return hl end
end

return {
  stubs = function(stub)
    W = stub
    _G.LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mage", WARRIOR = "Warrior", DRUID = "Druid" }
    _G.FRIENDS_BUTTON_TYPE_DIVIDER, _G.FRIENDS_BUTTON_TYPE_BNET, _G.FRIENDS_BUTTON_TYPE_WOW = 1, 2, 3
    _G.FRIENDS_LIST_OFFLINE = "Offline"
    W.friends = {
      { connected = true, className = "Mage" },
      { connected = false, className = "Warrior" },
      { connected = true, className = W.secret("Druid"), afk = W.secret(true) },
    }
    W.bnet = { { isDND = true, gameAccountInfo = { isOnline = true, clientProgram = "WoW", className = "Warrior" } } }
    _G.C_FriendList = {
      GetFriendInfoByIndex = function(i) return W.friends[i] end,
      GetWhoInfo = function(i) return i == 1 and { filename = "DRUID" } or nil end,
    }
    _G.C_BattleNet = { GetFriendAccountInfo = function(i) return W.bnet[i] end }
    -- Blizzard paints every friend's name its own blue.
    _G.FriendsFrame_UpdateFriendButton = function(r) if r.name then r.name:SetTextColor(0.51, 0.77, 1) end end

    local ff = window("FriendsFrame", "Friends", 4)
    ff.FriendsTabHeader = CreateFrame("Frame", "FriendsTabHeader", ff)
    tab(ff.FriendsTabHeader, "FriendsTabHeaderTab1", "Friends")
    local bnet = CreateFrame("Frame", "FriendsFrameBattlenetFrame", ff.FriendsTabHeader)
    art(bnet, "BroadcastBg")
    bnet.Tag = text(bnet, nil, "Tag#1234")
    CreateFrame("DropdownButton", "FriendsFrameStatusDropdown", ff.FriendsTabHeader)
    local list = CreateFrame("Frame", "FriendsListFrame", ff)
    art(list, "Background")
    -- Like Blizzard's element initializer, the global is looked up on each call (so hooks see it).
    local fb = box(list, function(r) _G.FriendsFrame_UpdateFriendButton(r) end)
    fb:add({ buttonType = 3, id = 1 }, friendRow)
    fb:add({ buttonType = 2, id = 1 }, friendRow)
    fb:add({ buttonType = 3, id = 3 }, friendRow)
    fb:add({ buttonType = 1 }, function(r) art(r, nil, "ARTWORK") end)
    fb:add({ buttonType = 3, id = 2 }, friendRow)
    button(list, "FriendsFrameAddFriendButton", nil, "Add Friend")

    -- Who: a page of the friends window.
    local who = CreateFrame("Frame", "WhoFrame", ff)
    for i = 1, 4 do
      header(who, "WhoFrameColumnHeader" .. i)
    end
    edit(who, "WhoFrameEditBox")
    box(who):add({ index = 1 }, function(r)
      r.Name = text(r, nil, "Someone")
      r.Level = text(r, nil, "60")
      r.Class = text(r, nil, "Druid")
      art(r, nil, "HIGHLIGHT")
    end)

    -- The ignore list: a window inside the friends window.
    ff.IgnoreListWindow = window(nil, "Ignore List", 0, ff)
    local ib = box(ff.IgnoreListWindow)
    ib:add({}, function(r) r.GetName = function() return nil end r.name = text(r, nil, "Pest") art(r, "Bg") end)

    -- Add-a-friend: a dialog with its art in a border frame.
    local add = CreateFrame("Frame", "AddFriendFrame", UIParent)
    add:Hide()
    add.Border = CreateFrame("Frame", nil, add)
    art(add.Border, "TopEdge")
    edit(add, "AddFriendNameEditBox")
    button(add, "AddFriendEntryFrameAcceptButton", nil, "Add")

    -- The group finder: tabs, a browse page with listings.
    local lfg = window("LFGParentFrame", "Group Finder", 2)
    local browse = CreateFrame("Frame", "LFGBrowseFrame", lfg)
    art(browse, "Parchment", "ARTWORK")
    box(browse):add({}, function(r)
      r.Name = text(r, nil, "Leader")
      r.ActivityName = text(r, nil, "Deadmines")
      r.ClassIcon = tex(r, nil, "BACKGROUND", false)
      art(r, "Background")
    end)
    button(browse, "LFGBrowseFrameSendMessageButton", nil, "Send Message")

    local rc = CreateFrame("Frame", "ReadyCheckFrame", UIParent)
    rc:Hide()
    local listener = CreateFrame("Frame", "ReadyCheckListenerFrame", rc)
    art(listener, "Bg")
    button(listener, "ReadyCheckFrameYesButton", nil, "Ready")
    button(listener, "ReadyCheckFrameNoButton", nil, "Not Ready")
    _G.ReadyCheckFrameText = text(listener, nil, "Are you ready?")
  end,

  run = function(t)
    local E = t.E
    local C = E.C
    local K, S = t.ns.skinKit, t.ns.socialSkin
    local M = E.modules.skins
    local function same(a, b) return a and b and math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01 end
    local function class(token) local c = RAID_CLASS_COLORS[token] return { c.r, c.g, c.b } end
    t.ok(S, "social helpers loaded")
    if not M.running then
      M:Initialize()
      M.running = true
      W.tick(0.1)
    end

    -- The friends window.
    local ff = _G.FriendsFrame
    t.eq(ff.waiSkin, "frame", "friends window skinned")
    t.eq(_G.FriendsFrameTab1.waiSkin, "tab", "bottom tabs skinned")
    t.eq(_G.FriendsTabHeaderTab1.waiSkin, "tab", "header tabs skinned")
    t.eq(_G.FriendsFrameStatusDropdown.waiSkin, "dropdown", "status picker skinned")
    t.eq(_G.FriendsFrameAddFriendButton.waiSkin, "button", "add friend button skinned")
    t.ok(same(_G.FriendsFrameBattlenetFrame.Tag.textColor, C.rare), "BattleTag in Battle.net blue")

    local rows = _G.FriendsListFrame.ScrollBox.rows
    local mage, bnet, secret, divider, offline = rows[1], rows[2], rows[3], rows[4], rows[5]
    for i, r in ipairs(rows) do t.eq(r.waiSkin, "row", "friend row " .. i .. " is a wai row") end
    t.eq(mage.status.alpha, 0, "Blizzard's status icon hidden")
    t.ok(same(mage.waiDot.color, C.uncommon), "online: green dot")
    t.ok(same(mage.name.textColor, class("MAGE")), "online: name in class colour")
    t.ok(same(mage.info.textColor, C.muted), "second line muted")
    t.ok(same(bnet.waiDot.color, C.red), "busy Battle.net friend: red dot")
    t.ok(same(bnet.name.textColor, class("WARRIOR")), "Battle.net friend in WoW: class colour")
    t.ok(same(secret.waiDot.color, C.uncommon), "secret away flag reads as unknown")
    t.ok(same(secret.name.textColor, C.text), "secret class: plain text colour")
    t.ok(same(offline.waiDot.color, C.subtle) and offline.waiDot.alpha == 0.6, "offline: dim subtle dot")
    t.ok(same(offline.name.textColor, C.subtle), "offline: name subtle")
    t.eq(divider.waiSection and divider.waiSection.text, "OFFLINE", "divider is an OFFLINE section label")
    t.eq(mage.travelPassButton.waiSkin, "glyph", "invite button is a round +")
    t.eq(mage.travelPassButton.waiGlyph.text, "+", "invite glyph")
    mage.travelPassButton.scripts.OnEnter(mage.travelPassButton)
    t.ok(same(mage.travelPassButton.waiGlyph.textColor, C.gold), "invite gold on hover")
    mage.travelPassButton.scripts.OnLeave(mage.travelPassButton)
    t.eq(mage.gameIcon.alpha, 1, "game icon kept")
    mage.scripts.OnEnter(mage)
    t.ok(mage.waiWash:IsShown(), "row wash on hover")
    mage.scripts.OnLeave(mage)
    t.ok(not mage.waiWash:IsShown(), "wash gone on leave")

    -- Blizzard refills the rows (status changed): ours repaints after it.
    W.friends[1].afk = true
    _G.FriendsListFrame.ScrollBox:Update()
    t.ok(same(mage.waiDot.color, C.gold), "away: gold dot after update")
    t.ok(same(mage.name.textColor, class("MAGE")), "class colour survives Blizzard's repaint")
    W.friends[1].afk = nil

    -- Who.
    t.eq(_G.WhoFrameColumnHeader1.waiSkin, "header", "who column headers flat")
    t.eq(_G.WhoFrameEditBox.waiSkin, "edit", "who box inset")
    local whoRow = _G.WhoFrame.ScrollBox.rows[1]
    t.eq(whoRow.waiSkin, "row", "who row skinned")
    t.ok(same(whoRow.Name.textColor, class("DRUID")), "who name in class colour")

    -- Ignore list and add-a-friend.
    t.eq(ff.IgnoreListWindow.waiSkin, "frame", "ignore list is a wai window")
    t.eq(ff.IgnoreListWindow.ScrollBox.rows[1].waiSkin, "row", "ignore rows skinned")
    local add = _G.AddFriendFrame
    t.eq(add.waiSkin, "frame", "add friend dialog skinned")
    t.eq(add.Border.alpha, 0, "dialog border art hidden")
    t.eq(_G.AddFriendNameEditBox.waiSkin, "edit", "name field inset")
    t.eq(_G.AddFriendEntryFrameAcceptButton.waiSkin, "button", "dialog button outline")

    -- Group finder, ready check.
    t.eq(_G.LFGParentFrame.waiSkin, "frame", "group finder skinned")
    t.eq(_G.LFGParentFrameTab2.waiSkin, "tab", "group finder tabs")
    local listing = _G.LFGBrowseFrame.ScrollBox.rows[1]
    t.eq(listing.waiSkin, "row", "listing is a wai row")
    t.ok(same(listing.Name.textColor, C.gold), "listing leader gold")
    t.eq(_G.LFGBrowseFrameSendMessageButton.waiSkin, "button", "send message outline")
    t.eq(_G.ReadyCheckListenerFrame.waiSkin, "frame", "ready check skinned")
    t.eq(_G.ReadyCheckFrame.waiSkin, nil, "ready check holder gets no second panel")
    t.eq(_G.ReadyCheckFrameYesButton.waiSkin, "button", "ready button outline")

    -- Load-on-demand: communities, the calendar and channels skin when their addons load.
    local cf = window("CommunitiesFrame", "Guild", 0)
    local chat = CreateFrame("CheckButton", nil, cf)
    cf.ChatTab = chat
    art(chat, nil)
    chat.Icon = tex(chat, nil, "ARTWORK", false)
    local checked = tex(chat, nil, "OVERLAY")
    chat.GetCheckedTexture = function() return checked end
    chat.GetChecked = function() return chat.on end
    chat.SetChecked = function(self, on) self.on = on end
    cf.MaximizeMinimizeFrame = CreateFrame("Frame", nil, cf)
    cf.MaximizeMinimizeFrame.MaximizeButton = CreateFrame("Button", nil, cf.MaximizeMinimizeFrame)
    states(cf.MaximizeMinimizeFrame.MaximizeButton)
    cf.CommunitiesList = CreateFrame("Frame", nil, cf)
    art(cf.CommunitiesList, "Bg")
    cf.CommunitiesList.FilligreeOverlay = CreateFrame("Frame", nil, cf.CommunitiesList)
    art(cf.CommunitiesList.FilligreeOverlay, "TL", "OVERLAY")
    local community = box(cf.CommunitiesList):add({}, function(r)
      art(r, "Background")
      r.Selection = tex(r, nil, "BACKGROUND")
      r.IconRing = tex(r, nil, "OVERLAY", false)
      r.Icon = tex(r, nil, "ARTWORK", false)
      r.Name = text(r, nil, "A Guild")
    end)
    cf.MemberList = CreateFrame("Frame", nil, cf)
    local cd = CreateFrame("Frame", nil, cf.MemberList)
    cf.MemberList.ColumnDisplay = cd
    art(cd, "Background")
    local headers = {}
    cd.columnHeaders = { EnumerateActive = function() local i = 0 return function() i = i + 1 return headers[i] end end }
    cd.LayoutColumns = function() headers[#headers + 1] = header(cd) end
    box(cf.MemberList):add({}, function(r) r.NameFrame = CreateFrame("Frame", nil, r) art(r, nil, "HIGHLIGHT") end)
    W.addons = W.addons or {}
    W.addons.Blizzard_Communities = true
    W.fire("ADDON_LOADED", "Blizzard_Communities")
    t.eq(cf.waiSkin, "frame", "communities skinned on load")
    t.eq(chat.waiSkin, "sidetab", "side tab skinned")
    t.ok(same(chat.waiBorder.edges[1].color, C.line), "unchecked side tab: hairline")
    chat:SetChecked(true)
    t.ok(same(chat.waiBorder.edges[1].color, C.goldSoft), "checked side tab: goldSoft edge")
    t.eq(cf.MaximizeMinimizeFrame.MaximizeButton.waiGlyph.text, "+", "maximise is a round +")
    t.eq(cf.CommunitiesList.FilligreeOverlay.alpha, 0, "filigree gone")
    t.eq(community.waiSkin, "row", "community row skinned")
    t.ok(community.Selection.alpha == 1 and same(community.Selection.color, C.gold), "selection is a gold wash")
    t.ok(same(community.IconRing.color, C.goldSoft), "community ring goldSoft")
    cd:LayoutColumns()
    t.eq(headers[1].waiSkin, "header", "pooled roster headers flat")
    t.eq(cf.MemberList.ScrollBox.rows[1].waiSkin, "row", "member rows skinned")

    local cal = CreateFrame("Frame", "CalendarFrame", UIParent)
    cal:Hide()
    art(cal, nil)
    for i = 1, 2 do
      local d = CreateFrame("Button", "CalendarDayButton" .. i, cal)
      art(d, nil)
      art(d, "DarkFrame", "ARTWORK")
      _G["CalendarDayButton" .. i .. "DateFrameDate"] = text(d, nil, tostring(i))
    end
    local wd = CreateFrame("Frame", "CalendarWeekday1", cal)
    art(wd, "Background")
    wd.Name = text(wd, nil, "Mon")
    _G.CalendarMonthName = text(cal, nil, "December")
    _G.CalendarPrevMonthButton = CreateFrame("Button", "CalendarPrevMonthButton", cal)
    states(_G.CalendarPrevMonthButton)
    local todayMark = CreateFrame("Frame", "CalendarTodayFrame", cal)
    art(todayMark, "Glow", "OVERLAY")
    todayMark:SetPoint("CENTER", _G.CalendarDayButton2, "CENTER")
    _G.CalendarFrame_Update = function() end
    W.addons.Blizzard_Calendar = true
    W.fire("ADDON_LOADED", "Blizzard_Calendar")
    t.eq(cal.waiSkin, "frame", "calendar skinned")
    t.eq(_G.CalendarDayButton1.waiSkin, "day", "day cells skinned")
    t.ok(_G.CalendarDayButton1.waiCell, "day cell drawn")
    t.ok(same(wd.Name.textColor, C.goldDim), "weekday gold-dim")
    t.ok(same(_G.CalendarMonthName.textColor, C.gold), "month gold")
    t.eq(_G.CalendarPrevMonthButton.waiGlyph.text, "<", "previous month is a round <")
    t.eq(cal.waiToday.points[1][2], _G.CalendarDayButton2, "today outlined on its day")
    todayMark:ClearAllPoints()
    todayMark:SetPoint("CENTER", _G.CalendarDayButton1, "CENTER")
    _G.CalendarFrame_Update()
    t.eq(cal.waiToday.points[1][2], _G.CalendarDayButton1, "today outline follows the month")

    local chan = window("ChannelFrame", "Chat Channels", 0)
    local cb = box(chan)
    local head = cb:add({}, function(r) r.header = true r.Text = text(r, nil, "Global") art(r, "NormalTex") end)
    W.addons.Blizzard_Channels = true
    W.fire("ADDON_LOADED", "Blizzard_Channels")
    t.eq(chan.waiSkin, "frame", "channels skinned")
    t.ok(same(head.Text.textColor, C.goldDim), "channel header is a gold-dim label")

    -- Every texture a stub marked as Blizzard art is hidden; content is kept.
    -- Hidden means its alpha, or an ancestor's (a border frame, a NineSlice), is 0.
    local function seen(r)
      while r do
        if r.alpha == 0 then return 0 end
        r = r.parent
      end
      return 1
    end
    for i, r in ipairs(ART) do
      t.eq(seen(r), 0, ("Blizzard art left showing (#%d, %s %s)"):format(i, tostring(r.layer), tostring(r.parent and (r.parent.name or r.parent.kind))))
    end
    for i, r in ipairs(CONTENT) do t.eq(seen(r), 1, ("content hidden (#%d)"):format(i)) end

    -- Opening a window fades it in.
    ff:Show()
    t.eq(ff.alpha, 0, "friends window starts transparent")
    W.tick(0.2)
    t.eq(ff.alpha, 1, "and fades in")
    ff:Hide()

    t.eq(#(W.protected or {}), 0, "protected calls: " .. table.concat(W.protected or {}, ", "))
  end,
}
