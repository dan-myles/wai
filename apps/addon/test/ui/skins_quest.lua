-- The quest windows' skins (hud/skins/quest*.lua) on stubs shaped like Forever's Mainline frames:
-- the quest dialog's four pages, gossip's ScrollBox, the quest log inside the world map, books,
-- charters, the registrar and the flight map. Every Blizzard texture in the stubs carries an atlas
-- or an Interface path, so "no Blizzard art left" is a sweep over everything still visible.

local ART = 0
local function art(name) ART = ART + 1 return name or ("blizzard-art-" .. ART) end

local function tex(parent, key, atlas, layer)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetAtlas(atlas or art())
  if key then parent[key] = t end
  return t
end

local function text(parent, key, s, layer)
  local fs = parent:CreateFontString(nil, layer or "ARTWORK")
  fs.text = s or ""
  if key then parent[key] = fs end
  return fs
end

local function states(b)
  local n, p, h, d = tex(b, nil, art()), tex(b, nil, art()), tex(b, nil, art(), "HIGHLIGHT"), tex(b, nil, art())
  b.GetNormalTexture = function() return n end
  b.GetPushedTexture = function() return p end
  b.GetHighlightTexture = function() return h end
  b.GetDisabledTexture = function() return d end
end

-- UIPanelButtonTemplate.
local function button(parent, name, key, caption)
  local b = CreateFrame("Button", name, parent)
  if key then parent[key] = b end
  for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(b, k) end
  states(b)
  b.Text = text(b, nil, caption or "Okay")
  b.GetFontString = function() return b.Text end
  b.GetText = function() return b.Text.text end
  b.IsEnabled = function() return not b.off end
  return b
end

-- MinimalScrollBar.
local function scrollbar(parent)
  local sb = CreateFrame("Frame", nil, parent)
  sb.Track = CreateFrame("Frame", nil, sb)
  sb.Track.Thumb = CreateFrame("Button", nil, sb.Track)
  for _, k in ipairs({ "Begin", "Middle", "End" }) do tex(sb.Track.Thumb, k) tex(sb.Track, k) end
  sb.Back = CreateFrame("Button", nil, sb)
  sb.Forward = CreateFrame("Button", nil, sb)
  states(sb.Back)
  states(sb.Forward)
  parent.ScrollBar = sb
  return sb
end

-- ButtonFrameTemplate: NineSlice, Bg, portrait, title, ×, Inset.
local function window(name, title)
  local f = CreateFrame("Frame", name, UIParent)
  f.NineSlice = CreateFrame("Frame", nil, f)
  tex(f.NineSlice)
  f.Bg = tex(f)
  f.TopTileStreaks = tex(f)
  f.PortraitContainer = CreateFrame("Frame", nil, f)
  f.PortraitContainer.portrait = f.PortraitContainer:CreateTexture(nil, "ARTWORK")
  f.PortraitContainer.portrait:SetTexture("portrait:" .. name)
  f.TitleContainer = CreateFrame("Frame", nil, f)
  tex(f.TitleContainer)
  f.TitleContainer.TitleText = text(f.TitleContainer, nil, title)
  local close = CreateFrame("Button", nil, f)
  f.CloseButton = close
  states(close)
  close.GetText = function() return nil end
  f.Inset = CreateFrame("Frame", nil, f)
  f.Inset.Bg = tex(f.Inset)
  f.Inset.NineSlice = CreateFrame("Frame", nil, f.Inset)
  f:SetSize(338, 496)
  f:Hide()
  return f
end

-- LargeQuestRewardItemButtonTemplate.
local function reward(name, parent, kind, id)
  local b = CreateFrame("Button", name, parent)
  b.Icon = b:CreateTexture(nil, "ARTWORK")
  b.Icon:SetTexture("Interface\\Icons\\INV_Bracer_07")
  b.IconBorder = tex(b, "IconBorder", nil, "OVERLAY")
  b.NameFrame = tex(b, "NameFrame")
  b.Name = text(b, "Name", "Bracers of the Ranger")
  b.Count = text(b, "Count", "")
  states(b)
  b.type, b.objectType = kind, "item"
  b:SetID(id)
  b:SetSize(147, 41)
  return b
end

local function pool(list)
  return { list = list, EnumerateActive = function(self) local i = 0 return function() i = i + 1 return self.list[i] end end }
end

local function stubQuest(W)
  local f = window("QuestFrame", "Marshal Dughan")
  local function panel(n, scroll, buttons)
    local p = CreateFrame("Frame", n, f)
    p.Bg = tex(p)
    p.SealMaterialBG = tex(p)
    p.MaterialTopLeft = tex(p)
    local s = CreateFrame("ScrollFrame", scroll, p)
    tex(s)
    scrollbar(s)
    for i, b in ipairs(buttons) do button(p, b[1], nil, b[2]).slot = i end
    return p
  end
  panel("QuestFrameDetailPanel", "QuestDetailScrollFrame", { { "QuestFrameAcceptButton", "Accept" }, { "QuestFrameDeclineButton", "Decline" } })
  panel("QuestFrameProgressPanel", "QuestProgressScrollFrame", { { "QuestFrameCompleteButton", "Continue" }, { "QuestFrameGoodbyeButton", "Goodbye" } })
  panel("QuestFrameRewardPanel", "QuestRewardScrollFrame", { { "QuestFrameCompleteQuestButton", "Complete Quest" }, { "QuestFrameCancelButton", "Cancel" } })
  local greet = panel("QuestFrameGreetingPanel", "QuestGreetingScrollFrame", { { "QuestFrameGreetingGoodbyeButton", "Goodbye" } })

  -- QuestInfo (shared with the log's details pane).
  local info = CreateFrame("Frame", "QuestInfoFrame", f)
  info.questLog, info.itemChoice = false, 0
  for _, n in ipairs({ "QuestInfoTitleHeader", "QuestInfoDescriptionHeader", "QuestInfoDescriptionText",
    "QuestInfoObjectivesHeader", "QuestInfoObjectivesText", "QuestInfoRewardText", "QuestInfoGroupSize" }) do
    _G[n] = text(info, nil, n)
  end
  _G.QuestInfoObjective1 = text(info, nil, "Kobold Vermin slain: 4/10")
  _G.QuestInfoObjective2 = text(info, nil, "Kobold Candles: 8/8")
  local rf = _G.QuestInfoRewardsFrame or CreateFrame("Frame", "QuestInfoRewardsFrame", info)
  rf.Header = text(rf, nil, "Rewards")
  rf.ItemChooseText = text(rf, nil, "You will be able to choose one of these rewards:")
  rf.ItemReceiveText = text(rf, nil, "You will also receive:")
  W.questTiles = {
    reward("QuestInfoRewardsFrameQuestInfoItem1", rf, "choice", 1),
    reward("QuestInfoRewardsFrameQuestInfoItem2", rf, "choice", 2),
    reward("QuestInfoRewardsFrameQuestInfoItem3", rf, "reward", 1),
  }
  rf.RewardButtons = W.questTiles
  info.rewardsFrame = rf
  local hl = CreateFrame("Frame", "QuestInfoItemHighlight", rf)
  tex(hl)
  hl:Hide()
  local seal = CreateFrame("Frame", "QuestInfoSealFrame", info)
  seal.Texture = tex(seal)
  seal.Text = text(seal, nil, "Signed, Marshal Dughan")
  _G.QuestProgressTitleText = text(f, nil, "Kobold Camp Cleanup")
  _G.QuestProgressText = text(f, nil, "Have you killed them?")
  _G.QuestProgressRequiredItemsText = text(f, nil, "Required items:")
  W.progressItem = reward("QuestProgressItem1", f, "required", 1)

  -- Blizzard re-inks for parchment on every display; the stubs do too.
  _G.QuestFrame_SetTitleTextColor = function(fs) fs:SetTextColor(0, 0, 0) end
  _G.QuestFrame_SetTextColor = function(fs) fs:SetTextColor(0.1, 0.1, 0.1) end
  local display = _G.QuestInfo_Display
  _G.QuestInfo_Display = function(...)
    if display then display(...) end
    QuestFrame_SetTitleTextColor(QuestInfoTitleHeader)
    QuestFrame_SetTextColor(QuestInfoDescriptionText)
    QuestInfoObjective1:SetTextColor(0, 0, 0)
    QuestInfoObjective2:SetTextColor(0.2, 0.2, 0.2)
    info.itemChoice = 0
    hl:Hide()
  end
  _G.QuestInfoItem_OnClick = function(self)
    if self.type ~= "choice" then return end
    info.itemChoice = self:GetID()
    hl:Show()
  end

  -- The greeting page: pooled title buttons, black for parchment.
  _G.GreetingText = text(greet, nil, "Greetings, citizen.")
  _G.CurrentQuestsText = text(greet, nil, "Current Quests")
  _G.AvailableQuestsText = text(greet, nil, "Available Quests")
  local child = CreateFrame("Frame", "QuestGreetingScrollChildFrame", greet)
  _G.QuestGreetingFrameHorizontalBreak = tex(child)
  local function title(s)
    local b = CreateFrame("Button", nil, greet)
    b.Icon = b:CreateTexture(nil, "ARTWORK")
    b.Icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    states(b)
    b.Text = text(b, nil, s)
    b.GetFontString = function() return b.Text end
    b.GetText = function() return b.Text.text end
    b.SetText = function(_, v) b.Text.text = v end
    return b
  end
  W.greetRows = { title("|cff000000Kobold Camp Cleanup|r") }
  greet.titleButtonPool = pool(W.greetRows)
  _G.QuestFrameGreetingPanel_OnShow = function()
    W.greetRows[#W.greetRows + 1] = title("|cff000000Investigate Echo Ridge|r")
  end
  -- Bound to the original function in the XML, so only a HookScript sees it.
  greet:Hide()
  greet:SetScript("OnShow", QuestFrameGreetingPanel_OnShow)

  -- The NPC model beside the dialog.
  local scene = CreateFrame("Frame", "QuestModelScene", f)
  tex(scene)
  scene.BorderFrame = CreateFrame("Frame", nil, scene)
  tex(scene.BorderFrame)
  local tf = CreateFrame("Frame", "QuestNPCModelTextFrame", scene)
  tex(tf)
  _G.QuestNPCModelNameText = text(tf, nil, "Marshal Dughan")
  _G.QuestNPCModelText = text(tf, nil, "Kobolds again.")
end

local function stubGossip(W)
  local f = window("GossipFrame", "Innkeeper Farley")
  f.Background = tex(f)
  local panel = CreateFrame("Frame", nil, f)
  f.GreetingPanel = panel
  tex(panel)
  scrollbar(panel)
  button(panel, nil, "GoodbyeButton", "Goodbye")
  -- A ScrollBox: Update acquires a frame per entry (telling acquire callbacks first), then runs its
  -- initializer, which sizes the row to its text as Blizzard's Setup does.
  local box = CreateFrame("Frame", nil, panel)
  panel.ScrollBox = box
  W.gossipData = {
    { greeting = "Welcome to the Lion's Pride Inn." },
    { option = "|cff0008e8Make this inn your home.|r", icon = "Interface\\GossipFrame\\BinderGossipIcon" },
    { option = "|cff000000Let me browse your goods.|r", icon = "Interface\\GossipFrame\\VendorGossipIcon" },
  }
  W.gossipRows, W.acquired = {}, {}
  local function make(d)
    if d.greeting then
      local r = CreateFrame("Frame", nil, box)
      r.GreetingText = text(r, nil, "")
      return r
    end
    local r = CreateFrame("Button", nil, box)
    r.Icon = r:CreateTexture(nil, "ARTWORK")
    states(r)
    r.Text = text(r, nil, "")
    r.GetFontString = function() return r.Text end
    r.SetText = function(_, v) r.Text.text = v end
    return r
  end
  box.Update = function()
    box.view = true
    for i, d in ipairs(W.gossipData) do
      local r = W.gossipRows[i]
      if not r then
        r = make(d)
        W.gossipRows[i] = r
        for _, cb in ipairs(W.acquired) do cb(nil, r, d, true) end
      end
      if d.greeting then
        r.GreetingText.text = d.greeting
        r.measuredWith = r.GreetingText.font
      else
        r.Icon:SetTexture(d.icon)
        r.Text.text = d.option
      end
    end
  end
  -- No view until the first Update, as with lazily set-up boxes: walking it then is an error.
  box.ForEachFrame = function(_, fn)
    if not box.view then error("ScrollBox.lua:595: attempt to index a nil value") end -- no view yet
    for _, r in ipairs(W.gossipRows) do fn(r) end
  end
  _G.ScrollUtil = _G.ScrollUtil or {}
  ScrollUtil.AddAcquiredFrameCallback = function(_, cb, _, existing)
    table.insert(W.acquired, cb)
    if existing then for _, r in ipairs(W.gossipRows) do cb(nil, r, nil, false) end end
  end
end

local function stubLog(W)
  local f = CreateFrame("Frame", "QuestMapFrame", UIParent)
  f.Background = tex(f)
  f.VerticalSeparator = tex(f)
  local list = CreateFrame("ScrollFrame", "QuestScrollFrame", f)
  f.QuestsFrame = list
  list.Background = tex(list)
  list.BorderFrame = CreateFrame("Frame", nil, list)
  tex(list.BorderFrame)
  scrollbar(list)
  local search = CreateFrame("EditBox", nil, list)
  for _, k in ipairs({ "Left", "Middle", "Right" }) do tex(search, k) end
  list.SearchBox = search
  -- The quest count: a backdrop box.
  local count = CreateFrame("Frame", nil, list)
  list.QuestCountFrame = count
  for _, k in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }) do tex(count, k) end
  local function header(s)
    local b = CreateFrame("Button", nil, list)
    tex(b)
    states(b)
    b.ButtonText = text(b, nil, s)
    b.CollapseButton = CreateFrame("Button", nil, b)
    b.CollapseButton.Icon = b.CollapseButton:CreateTexture(nil, "ARTWORK")
    b.CollapseButton.Icon:SetAtlas("QuestLog-icon-shrink")
    return b
  end
  local function title(s)
    local b = CreateFrame("Button", nil, list)
    states(b)
    b.Text = text(b, nil, s)
    b.Text:SetTextColor(1, 0.5, 0.25)
    b.GetFontString = function() return b.Text end
    return b
  end
  W.logHeaders, W.logTitles = { header("Elwynn Forest") }, { title("[10] Kobold Camp Cleanup") }
  list.headerFramePool = pool(W.logHeaders)
  list.titleFramePool = pool(W.logTitles)
  _G.QuestLogQuests_Update = function()
    W.logTitles[#W.logTitles + 1] = title("[12] Princess Must Die!")
  end

  local d = CreateFrame("Frame", nil, f)
  f.DetailsFrame = d
  d.Bg = tex(d)
  d.SealMaterialBG = tex(d)
  d.BackFrame = CreateFrame("Frame", nil, d)
  tex(d.BackFrame)
  button(d.BackFrame, nil, "BackButton", "Back")
  d.RewardsFrameContainer = CreateFrame("Frame", nil, d)
  tex(d.RewardsFrameContainer)
  d.RewardsFrameContainer.RewardsFrame = CreateFrame("Frame", nil, d.RewardsFrameContainer)
  tex(d.RewardsFrameContainer.RewardsFrame)
  d.ScrollFrame = CreateFrame("ScrollFrame", "QuestMapDetailsScrollFrame", d)
  scrollbar(d.ScrollFrame)
  button(d, nil, "AbandonButton", "Abandon")
  button(d, nil, "ShareButton", "Share")
  button(d, nil, "TrackButton", "Track")
  d.CompleteQuestFrame = CreateFrame("Frame", nil, d)
  tex(d.CompleteQuestFrame)
  button(d.CompleteQuestFrame, nil, "CompleteButton", "Complete Quest")
  local map = CreateFrame("Frame", "MapQuestInfoRewardsFrame", d)
  map.Background = tex(map)
  map.Header = text(map, nil, "Rewards")
  f:Hide()

  local pop = window("QuestLogPopupDetailFrame", "Quest Log")
  pop.ScrollFrame = CreateFrame("ScrollFrame", nil, pop)
  tex(pop.ScrollFrame)
  scrollbar(pop.ScrollFrame)
  button(pop, nil, "AbandonButton", "Abandon")
  button(pop, nil, "ShareButton", "Share")
  local show = CreateFrame("Button", nil, pop)
  pop.ShowMapButton = show
  show.Text = text(show, nil, "Show Map")
  show.Texture = tex(show, "Texture", "QuestLog-icon-ShowMap", "ARTWORK")
  show.Highlight = tex(show, "Highlight", nil, "HIGHLIGHT")
end

local function stubReading(W)
  local f = window("ItemTextFrame", "Lescovar's Letter")
  for _, n in ipairs({ "ItemTextMaterialTopLeft", "ItemTextMaterialTopRight", "ItemTextMaterialBotLeft", "ItemTextMaterialBotRight" }) do
    _G[n] = tex(f)
  end
  local scroll = CreateFrame("ScrollFrame", "ItemTextScrollFrame", f)
  scrollbar(scroll)
  -- SimpleHTML: font and colour per text type.
  local page = CreateFrame("SimpleHTML", "ItemTextPageText", scroll)
  page.colors, page.fonts = {}, {}
  -- As the client: a Color object, never r, g, b.
  page.SetTextColor = function(self, kind, color)
    if type(color) ~= "table" or not color.GetRGB then error("Usage: self:SetTextColor(textType, color[, a])") end
    self.colors[kind] = { color:GetRGB() }
  end
  page.SetFontObject = function(self, kind, font) self.fonts[kind] = font end
  for _, n in ipairs({ "ItemTextPrevPageButton", "ItemTextNextPageButton" }) do
    local b = CreateFrame("Button", n, f)
    states(b)
    b.IsEnabled = function() return not b.off end
  end
  _G.ItemTextCurrentPage = text(f, nil, "Page 1")
  _G.ItemTextStatusBar = CreateFrame("StatusBar", "ItemTextStatusBar", f)
  -- ItemText_OnEvent: the material's colours, before the page's text.
  f:SetScript("OnEvent", function()
    page:SetTextColor("P", CreateColor(0.18, 0.12, 0.06))
    page:SetTextColor("H1", CreateColor(0, 0, 0))
    W.pageColorAtText = page.colors.P
  end)

  local pet = window("PetitionFrame", "Guild Charter")
  for _, n in ipairs({ "PetitionFrameCharterTitle", "PetitionFrameCharterName", "PetitionFrameMasterTitle",
    "PetitionFrameMasterName", "PetitionFrameMemberTitle", "PetitionFrameInstructions" }) do _G[n] = text(pet, nil, n) end
  button(pet, "PetitionFrameSignButton", nil, "Sign")
  button(pet, "PetitionFrameCancelButton", nil, "Cancel")

  local reg = window("GuildRegistrarFrame", "Guild Master")
  _G.GuildRegistrarText = text(reg, nil, "Create a guild?")
  _G.AvailableServicesText = text(reg, nil, "Available Services")
  button(reg, "GuildRegistrarFramePurchaseButton", nil, "Purchase")

  local taxi = window("TaxiFrame", "Flight Master")
  taxi.TaxiMap = taxi:CreateTexture(nil, "ARTWORK")
  taxi.TaxiMap:SetTexture("Interface\\TaxiFrame\\TAXIMAP0")
end

-- The sweep: every texture under `root` that still shows (its own and its parents' alpha and shown
-- state, up to the root) and is Blizzard art. Icons, portraits, wai's media and `allow` pass.
local function leftovers(root, allow)
  allow = allow or {}
  local out = {}
  local function lit(r)
    local o = r
    while o and o ~= root do
      if o.shown == false or o.alpha == 0 then return false end
      o = o.parent
    end
    return root.alpha ~= 0
  end
  local function blizzard(r)
    if allow[r] then return false end
    if r.atlas then return r.atlas ~= "QuestLog-icon-shrink" end
    local path = type(r.texture) == "string" and r.texture or ""
    if not path:find("^Interface\\") then return false end
    return not (path:find("^Interface\\Icons\\") or path:find("WHITE8X8") or path:find("^Interface\\AddOns\\wai\\")
      or path:find("^Interface\\GossipFrame\\"))
  end
  local function scan(f, depth)
    if depth > 10 then return end
    for _, r in ipairs(f.regions or {}) do
      if r.kind == "Texture" and lit(r) and blizzard(r) then
        local owner = {}
        local o = r.parent
        while o and o ~= root do
          owner[#owner + 1] = o.name or o.kind
          o = o.parent
        end
        out[#out + 1] = tostring(r.atlas or r.texture) .. " (" .. r.layer .. " on " .. table.concat(owner, "<") .. ")"
      end
    end
    for _, c in ipairs(f.children or {}) do scan(c, depth + 1) end
  end
  scan(root, 0)
  return out
end

return {
  stubs = function(W)
    stubQuest(W)
    stubGossip(W)
    stubLog(W)
    stubReading(W)
  end,

  run = function(t)
    local E, W, ns = t.E, t.W, t.ns
    local T, C = E.T, E.C
    local K = ns.skinKit
    local M = E.modules.skins
    local function same(a, b) return a and b and math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01 end
    local function clean(f, what, allow)
      local left = leftovers(f, allow)
      t.eq(#left, 0, what .. ": Blizzard art still showing: " .. table.concat(left, ", "))
    end
    if not M.running then
      M:Initialize()
      M.running = true
      W.tick(0.1)
    end
    for _, key in ipairs({ "quest", "gossip", "itemtext", "petition", "registrar" }) do
      t.eq(M.try(key), "done", key .. " applied to every frame it names")
    end
    -- These also name frames other clients (or load-on-demand addons) have.
    t.eq(M.try("questlog"), "waiting", "no QuestLogFrame on a Mainline client")
    t.eq(M.try("taxi"), "waiting", "FlightMapFrame loads on demand")
    for _, path in ipairs({ "QuestMapFrame", "QuestLogPopupDetailFrame", "TaxiFrame" }) do t.ok(M.done[path], path .. " skinned") end

    -- The quest dialog -----------------------------------------------------------------------------
    local q = _G.QuestFrame
    t.eq(q.waiSkin, "frame", "quest frame skinned")
    t.ok(q.waiRing, "NPC portrait in a gold ring")
    t.ok(same(q.waiPage.border.fill.color, C.panel), "the page is a slate card")
    t.ok(same(q.waiPage.border.edges[1].color, C.line), "with a hairline")
    t.eq(q.waiPage.points[1][2], q.Inset, "on the Inset's rect")
    t.eq(q.waiPage.parent, q, "a frame of ours, shown even if Blizzard hides the Inset")
    local rf = QuestInfoRewardsFrame
    rf:Show()
    rf.RewardButtons = W.questTiles
    QuestInfo_Display()
    clean(q, "quest dialog")

    -- Type: the title gold Friz 15, prose Geist 13 off-white with leading, after Blizzard re-inks.
    t.eq(QuestInfoTitleHeader.font, T.font("display", 15), "quest title in Friz 15")
    t.ok(same(QuestInfoTitleHeader.textColor, C.gold), "quest title gold over Blizzard's black")
    t.eq(QuestInfoDescriptionText.font, T.font("regular", 13), "quest text in Geist 13")
    t.ok(same(QuestInfoDescriptionText.textColor, C.text), "quest text off-white over Blizzard's ink")
    t.ok(same(QuestInfoDescriptionHeader.textColor, C.gold), "section heading gold")
    t.ok(same(QuestInfoObjective1.textColor, C.text), "objective to do: off-white")
    t.ok(same(QuestInfoObjective2.textColor, C.subtle), "objective done: subtle")
    t.ok(same(rf.ItemChooseText.textColor, C.muted), "reward hints muted")

    -- Buttons: the call to action is gold with ink text, the way out an outline.
    local accept, decline = QuestFrameAcceptButton, QuestFrameDeclineButton
    t.ok(accept.waiPrimary and same(accept.waiBorder.fill.color, C.goldSoft), "accept is filled goldSoft")
    t.ok(same(accept.Text.textColor, C.ink), "accept text ink")
    accept.scripts.OnEnter(accept)
    t.ok(not same(accept.waiBorder.fill.color, C.goldSoft) and same(accept.Text.textColor, C.ink), "accept lightens on hover")
    accept.scripts.OnLeave(accept)
    accept.off = true
    accept.scripts.OnDisable(accept)
    t.ok(same(accept.waiBorder.fill.color, C.panel) and same(accept.Text.textColor, C.subtle), "disabled accept goes slate")
    accept.off = false
    accept.scripts.OnEnable(accept)
    t.ok(same(accept.waiBorder.fill.color, C.goldSoft), "and back")
    for _, n in ipairs({ "QuestFrameCompleteButton", "QuestFrameCompleteQuestButton" }) do t.ok(_G[n].waiPrimary, n .. " primary") end
    for _, n in ipairs({ "QuestFrameDeclineButton", "QuestFrameGoodbyeButton", "QuestFrameCancelButton", "QuestFrameGreetingGoodbyeButton" }) do
      t.ok(_G[n].waiSkin == "button" and not _G[n].waiPrimary, n .. " outline")
    end
    t.ok(same(decline.Text.textColor, C.text), "decline text off-white")

    -- Reward tiles: quality on the icon border and the name, a chosen tile framed in gold.
    local c1, c2, r1 = W.questTiles[1], W.questTiles[2], W.questTiles[3]
    t.ok(c1.waiTile and same(c1.waiTile.edges[1].color, C.line), "reward is a tile")
    t.eq(c1.NameFrame.alpha, 0, "name plate art hidden")
    t.eq(c1.Name.font, T.font("regular", 12), "reward name in Geist")
    c1.IconBorder:SetVertexColor(0.12, 1, 0)
    t.ok(same(c1.waiBorder.edges[1].color, { 0.12, 1, 0 }), "uncommon icon border")
    t.ok(same(c1.Name.textColor, { 0.12, 1, 0 }), "uncommon name")
    c2.IconBorder:SetVertexColor(1, 1, 1)
    t.ok(same(c2.Name.textColor, C.text), "common name stays off-white")
    c2.scripts.OnEnter(c2)
    t.ok(same(c2.waiTile.edges[1].color, C.goldDim), "tile hairline lifts on hover")
    c2.scripts.OnLeave(c2)
    QuestInfoItem_OnClick(c2)
    t.ok(c2.waiChosen and same(c2.waiTile.edges[1].color, C.goldSoft), "chosen reward framed goldSoft")
    t.ok(not c1.waiChosen and same(c1.waiTile.edges[1].color, C.line), "the others plain")
    t.eq(QuestInfoItemHighlight.alpha, 0, "Blizzard's glow hidden")
    QuestInfoItem_OnClick(r1)
    t.ok(c2.waiChosen and not r1.waiChosen, "a fixed reward can't be chosen")
    QuestInfo_Display()
    t.ok(not c2.waiChosen, "a new quest clears the pick")
    t.eq(W.progressItem.waiSkin, "item", "required items are tiles")

    -- The greeting page: rows lit from parchment black, the break a faded rule.
    QuestFrameGreetingPanel:Show()
    t.eq(#W.greetRows, 2, "greeting rows acquired")
    for _, b in ipairs(W.greetRows) do
      t.ok(b.waiRowSkin and b.waiWash and b.waiDisc, "greeting row styled")
      t.ok(not b:GetText():find("|cff000000"), "parchment black gone: " .. b:GetText())
      t.eq(b:GetHighlightTexture().alpha, 0, "row highlight art hidden")
    end
    t.eq(W.greetRows[1].waiWash.layer, "HIGHLIGHT", "hover wash on the highlight layer")
    t.ok(QuestFrameGreetingPanel.waiBreak, "faded rule for the break")
    t.eq(QuestGreetingFrameHorizontalBreak.alpha, 0, "scroll-paper break hidden")
    t.ok(same(CurrentQuestsText.textColor, C.gold), "greeting section heading gold")
    t.eq(GreetingText.font, T.font("regular", 13), "greeting in Geist")
    clean(q, "greeting page")

    -- Ask wai: a pill in the title bar replaces ask.lua's gold button on the next open.
    local askOld = CreateFrame("Button", nil, q)
    ns.ask = { questDialog = function() W.asked = true end, questButton = askOld }
    q:Show()
    t.ok(q.waiAsk, "Ask wai pill built on open")
    t.eq(q.waiAsk.label.text, "Ask wai", "pill caption")
    t.eq(q.waiAsk:GetPoint(1), "TOPRIGHT", "pill in the title bar")
    t.ok(q.waiAsk.waiIcon, "pill carries wai's portrait")
    t.eq(askOld.shown, false, "the old gold button hidden")
    q.waiAsk.scripts.OnClick(q.waiAsk, "LeftButton")
    t.ok(W.asked, "pill asks wai about the quest")
    askOld:Show()
    q:Hide()
    q:Show()
    t.eq(askOld.shown, false, "stays hidden on every open")
    q:Hide()

    -- The NPC model panel.
    t.eq(QuestModelScene.waiSkin, "questModel", "model scene skinned")
    clean(QuestModelScene, "model scene")
    t.ok(same(QuestNPCModelNameText.textColor, C.gold), "model name gold")

    -- Gossip ----------------------------------------------------------------------------------------
    local g = _G.GossipFrame
    t.eq(g.waiSkin, "frame", "gossip skinned")
    g.GreetingPanel.ScrollBox:Update()
    local greet, opt1, opt2 = W.gossipRows[1], W.gossipRows[2], W.gossipRows[3]
    t.eq(greet.measuredWith, T.font("regular", 13), "greeting in Geist before Blizzard sizes the row")
    t.ok(same(greet.GreetingText.textColor, C.text), "greeting off-white")
    t.ok(opt1.waiRowSkin and opt1.waiDisc and opt1.waiRing, "option row with a ringed icon")
    t.eq(opt1.waiDisc.points[1][2], opt1.Icon, "disc sits under the icon")
    t.eq(opt1.Text.text, "|cff7fbfffMake this inn your home.|r", "dark quest blue lightened")
    t.eq(opt2.Text.text, "|cffece6d6Let me browse your goods.|r", "parchment black lightened")
    opt2.scripts.OnEnter(opt2)
    t.ok(same(opt2.Text.textColor, C.gold), "option gold on hover")
    opt2.scripts.OnLeave(opt2)
    t.ok(same(opt2.Text.textColor, C.text), "and back")
    clean(g, "gossip")

    -- The quest log ---------------------------------------------------------------------------------
    local log = _G.QuestMapFrame
    t.ok(log.waiFill and same(log.waiFill.color, C.bg), "slate behind the log")
    QuestLogQuests_Update()
    for _, b in ipairs(W.logTitles) do t.ok(b.waiRowSkin, "quest title row styled: " .. b.Text.text) end
    t.ok(same(W.logTitles[1].Text.textColor, { 1, 0.5, 0.25 }), "difficulty colour kept")
    local h = W.logHeaders[1]
    t.ok(h.waiLogHeader and h.waiRule, "zone header with a faded rule")
    t.ok(same(h.ButtonText.textColor, C.gold), "zone header gold")
    t.ok(same(h.CollapseButton.Icon.color, C.goldSoft), "collapse icon goldSoft")
    local d = log.DetailsFrame
    t.eq(d.AbandonButton.waiSkin, "button", "abandon skinned")
    d.AbandonButton.scripts.OnEnter(d.AbandonButton)
    t.ok(same(d.AbandonButton.Text.textColor, C.red), "abandon warns red on hover")
    d.AbandonButton.scripts.OnLeave(d.AbandonButton)
    t.ok(same(d.AbandonButton.Text.textColor, C.text), "abandon calm again")
    t.eq(d.ShareButton.waiSkin, "button", "share skinned")
    t.ok(d.CompleteQuestFrame.CompleteButton.waiPrimary, "complete from the log is the call to action")
    t.eq(QuestScrollFrame.SearchBox.waiSkin, "edit", "search is an inset field")
    t.eq(QuestScrollFrame.QuestCountFrame.waiSkin, "plate", "quest count's bronze box is a hairline inset")
    clean(log, "quest log")

    local pop = _G.QuestLogPopupDetailFrame
    t.eq(pop.waiSkin, "frame", "quest popup skinned")
    t.ok(same(pop.ShowMapButton.Text.textColor, C.goldSoft), "show map link goldSoft")
    t.eq(pop.ShowMapButton.Highlight.alpha, 0, "show map glow hidden")
    clean(pop, "quest popup", { [pop.ShowMapButton.Texture] = true })

    -- Books ---------------------------------------------------------------------------------------------
    local it = _G.ItemTextFrame
    t.eq(it.waiSkin, "frame", "book skinned")
    it.scripts.OnEvent(it, "ITEM_TEXT_READY")
    t.ok(same(W.pageColorAtText, C.text), "page ink is ours before the text lays out")
    t.ok(same(ItemTextPageText.colors.H1, C.gold), "chapter titles gold")
    t.eq(ItemTextPageText.fonts.P, T.font("regular", 13), "page in Geist 13")
    t.eq(ItemTextPrevPageButton.waiChevron.text, "‹", "prev chevron")
    ItemTextNextPageButton.off = true
    ItemTextNextPageButton.scripts.OnDisable(ItemTextNextPageButton)
    t.ok(same(ItemTextNextPageButton.waiChevron.textColor, C.subtle), "no next page: subtle chevron")
    clean(it, "book")

    -- Charters and the registrar ------------------------------------------------------------------
    t.ok(PetitionFrameSignButton.waiPrimary, "sign is the call to action")
    t.ok(same(PetitionFrameCharterTitle.textColor, C.gold), "charter heading gold")
    t.ok(same(PetitionFrameInstructions.textColor, C.muted), "instructions muted")
    clean(PetitionFrame, "charter")
    t.ok(GuildRegistrarFramePurchaseButton.waiPrimary, "purchase is the call to action")
    clean(GuildRegistrarFrame, "registrar")

    -- The flight map: chrome gone, the map kept and framed.
    local taxi = _G.TaxiFrame
    t.eq(taxi.waiSkin, "frame", "flight map skinned")
    t.eq(taxi.TaxiMap.alpha, 1, "map art kept")
    t.ok(taxi.waiMapEdge, "map framed with a hairline")
    t.ok(same(taxi.TitleContainer.TitleText.textColor, C.gold), "flight map title gold")
    clean(taxi, "flight map", { [taxi.TaxiMap] = true, [taxi.Bg] = true })

    t.eq(#(W.protected or {}), 0, "no protected calls")
    t.ok(K and true, "kit")
  end,
}
