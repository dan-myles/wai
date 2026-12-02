-- The character sheet, spell book, talents, inspect and stable skins against stubs shaped like
-- Forever's own frames (Blizzard_UIPanels_Game, Blizzard_PlayerSpells, Blizzard_StableUI: Camelot
-- flavour). Runs after skins.lua's stubs, so it adds Forever's parts to that suite's CharacterFrame.

local function tex(parent, key, atlas)
  local t = parent:CreateTexture()
  if key then parent[key] = t end
  if atlas then t:SetAtlas(atlas) end
  return t
end

local function text(parent, key, s)
  local fs = parent:CreateFontString()
  fs.text = s or ""
  if key then parent[key] = fs end
  return fs
end

local function frame(parent, key, name, kind)
  local f = CreateFrame(kind or "Frame", name, parent)
  if key then parent[key] = f end
  return f
end

local function states(b)
  local n, p, h, d = tex(b), tex(b), tex(b), tex(b)
  b.GetNormalTexture = function() return n end
  b.GetPushedTexture = function() return p end
  b.GetHighlightTexture = function() return h end
  b.GetDisabledTexture = function() return d end
end

-- A WowScrollBoxList: rows come from ForEachFrame; Update is what the kit post-hooks.
local function scrollBox(parent, rows)
  local box = frame(parent, "ScrollBox")
  box.rows = rows or {}
  box.ForEachFrame = function(self, fn) for _, r in ipairs(self.rows) do fn(r) end end
  box.Update = function() end
  local lines = frame(box) -- the scroll line art, a plain child frame
  tex(lines, nil, "UI-Character-Info-ScrollLine-Long")
  return box
end

local function scrollBar(parent)
  local sb = frame(parent, "ScrollBar")
  sb.Track = frame(sb)
  sb.Track.Thumb = frame(sb.Track, nil, nil, "Button")
  sb.Back = frame(sb, nil, nil, "Button")
  sb.Forward = frame(sb, nil, nil, "Button")
  return sb
end

-- ColoredProgressBarTemplate: FillArea (backplate) + a masked Fill + Text.
local function bar(parent, key)
  local b = frame(parent, key)
  b.FillArea = frame(b)
  tex(b.FillArea, nil, "common-stat-bar-BG")
  b.Fill = tex(b, nil, "common-stat-bar-white")
  b.Text = text(b, "Text", "120 / 150")
  b.SetFillTextureByColorType = function(self, kind) self.Fill:SetAtlas("common-stat-bar-" .. kind) end
  return b
end

-- LargeSideTabButtonTemplate.
local function sideTab(parent)
  local t = frame(parent)
  for _, k in ipairs({ "Background", "SelectedTexture", "TabGlow", "HighlightTexture" }) do tex(t, k, "common-sidetab") end
  tex(t, "Icon")
  return t
end

-- CharacterFrameSidePaneTemplate.
local function sidePane(parent, key)
  local p = frame(parent, key)
  text(p, "Title", "Stormwind")
  text(p, "Subtitle", "Honored")
  text(p, "EmptyText", "")
  tex(p, "Divider", "UI-Character-Info-ScrollLine")
  p.Content = frame(p)
  p.LayoutRows = function() end
  return p
end

-- A list entry (reputation / skills / currency).
local function entry(barKey)
  local row = frame(nil)
  row.Content = frame(row)
  local hl = frame(row.Content, "BackgroundHighlight")
  hl.TextureRegions = { tex(hl), tex(hl), tex(hl) }
  text(row.Content, "Name", "Darnassus")
  if barKey then bar(row.Content, barKey) end
  row.RefreshBackgroundHighlightColor = function() end
  return row
end

local function header()
  local row = frame(nil, nil, nil, "Button")
  tex(row, nil, "common-button-list-collapseExpand")
  tex(row, nil, "common-button-list-collapseExpand")
  tex(row, "StateIcon")
  text(row, "Name", "Alliance")
  states(row)
  return row
end

return {
  stubs = function(W)
    _G.EventRegistry = _G.EventRegistry or {
      callbacks = {},
      RegisterCallback = function(self, event, fn) self.callbacks[event] = self.callbacks[event] or {}; table.insert(self.callbacks[event], fn) end,
      TriggerEvent = function(self, event, ...) for _, fn in ipairs(self.callbacks[event] or {}) do fn(nil, ...) end end,
    }
    _G.PagedContentFrameBaseMixin = { Event = { OnUpdate = "OnUpdate" } }
    _G.TalentButtonUtil = { BaseVisualState = { Normal = 1, Selectable = 2, Maxed = 3, Gated = 4, Locked = 5, Disabled = 6, RefundInvalid = 7, DisplayError = 8 } }

    -- Forever's character window on top of skins.lua's: panes, mode tabs, the stats list, pages.
    local char = _G.CharacterFrame
    char.ModeTabs = frame(char)
    char.ModeTabs.Tabs = {}
    for i = 1, 6 do char.ModeTabs.Tabs[i] = sideTab(char.ModeTabs) end
    char.LeftPaneHost = frame(char)
    tex(char.LeftPaneHost, nil, "UI-Character-Info-General-BG")
    char.RightPaneHost = frame(char)
    tex(char.RightPaneHost, nil, "UI-Character-Info-Stat-BG")
    tex(char.RightPaneHost, "StoneBg", "UI-Character-Info-Stat-StoneBG3")
    tex(frame(char.RightPaneHost), nil, "common-framedivider")
    local toggle = frame(char, "RightPaneToggleButton", nil, "Button")
    states(toggle)
    W.collapsed = false
    char.IsRightPaneCollapsed = function() return W.collapsed end
    char.UpdateRightPaneToggleButton = function() end
    char.SetTitleColor = function(self, c) self.TitleContainer.TitleText:SetTextColor(c.r, c.g, c.b) end
    char.UpdateTitle = function(self) self:SetTitleColor({ r = 1, g = 1, b = 1 }) end

    local stats = frame(char, nil, "CharacterStatsPaneScrollBox")
    tex(stats, "Border", "common-insideframe")
    tex(stats, "ClassBackground", "UI-Character-Info-WARRIOR-BG")
    local cat = frame(nil)
    tex(cat, "Background", "UI-Character-Info-Title")
    text(cat, "Title", "Attributes")
    local stat = frame(nil)
    tex(stat, "Background", "UI-Character-Info-Line-Bounce2")
    text(stat, "Label", "Strength:")
    text(stat, "Value", "120")
    scrollBox(stats, { cat, stat })
    scrollBar(stats)
    W.statRows = { cat = cat, stat = stat }

    local doll = frame(char, nil, "PaperDollFrame")
    local scene = frame(doll, nil, "CharacterModelScene", "ModelScene")
    for _, k in ipairs({ "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft", "BackgroundBotRight", "BackgroundOverlay", "PetOverlay" }) do tex(scene, k) end
    bar(scene, nil)
    _G.PetPaperDollFrameExpBar = scene.children[#scene.children]
    local side = frame(doll, nil, "PaperDollSidebarTab1", "CheckButton")
    tex(side, "Icon")
    tex(side, nil, "UI-Character-Info-StatTab")
    text(doll, nil, "Level 42 Night Elf Hunter")
    _G.CharacterLevelText = doll.regions[#doll.regions]
    _G.CharacterHeadSlot.BorderFrame = frame(_G.CharacterHeadSlot)
    tex(_G.CharacterHeadSlot.BorderFrame, nil, "UI-Character-Info-GearSlot")

    local rep = frame(char, nil, "ReputationFrame")
    W.rep = { header = header(), entry = entry("ReputationBar") }
    scrollBox(rep, { W.rep.header, W.rep.entry })
    scrollBar(rep)
    sidePane(rep, "ReputationDetailFrame")
    bar(rep.ReputationDetailFrame, "StandingBar")

    local skills = frame(char, nil, "SkillsFrame")
    W.skill = entry("SkillsBar")
    scrollBox(skills, { W.skill })
    sidePane(skills, "SkillDetailFrame")

    local pvp = frame(char, nil, "PVPRankFrame")
    text(pvp, "SeasonTimerField", "Week ends in 3 days")
    pvp.MainInfoFrame = frame(pvp)
    text(pvp.MainInfoFrame, "CurrentRankField", "Sergeant")
    tex(pvp.MainInfoFrame, "Line", "UI-Character-Info-Honor-LevelBG")
    local ring = frame(pvp.MainInfoFrame, "RankProgressBarDisplay", nil, "Cooldown")
    tex(ring, "Background")
    tex(ring, "FactionBadge")
    ring.SetSwipeColor = function(self, r, g, b, a) self.swipe = { r, g, b, a } end
    sidePane(pvp, "DetailFrame")

    -- Inspect's slots exist before skins.lua's run opens InspectFrame.
    local slot = CreateFrame("Button", "InspectHeadSlot", UIParent)
    slot.icon = tex(slot)
    slot.IconBorder = tex(slot)
    states(slot)

    _G.GetInventorySlotInfo = _G.GetInventorySlotInfo or function(name) return ({ HeadSlot = 1, ChestSlot = 5 })[name] end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local T, C = E.T, E.C
    local M = E.modules.skins
    local function same(a, b) return a and b and math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01 end
    local char = _G.CharacterFrame
    t.eq(char.waiSkin, "frame", "character window skinned")

    -- Mode tabs: tiles; the checked one gold with its bar.
    local tab = char.ModeTabs.Tabs[2]
    t.eq(tab.waiSkin, "sidetab", "mode tab skinned")
    t.eq(tab.Background.alpha, 0, "side tab art hidden")
    t.eq(tab.SelectedTexture.alpha, 0, "selected art hidden")
    tab:SetChecked(true)
    t.ok(tab.waiLine:IsShown() and same(tab.waiBorder.edges[1].color, C.goldSoft), "checked tab gold")
    tab:SetChecked(false)
    t.ok(not tab.waiLine:IsShown() and same(tab.waiBorder.edges[1].color, C.line), "unchecked tab quiet")

    -- Panes: Blizzard's backdrops gone, a recessed stats card, a chevron that follows the collapse.
    t.eq(char.LeftPaneHost.regions[1].alpha, 0, "left pane art hidden")
    t.eq(char.RightPaneHost.StoneBg.alpha, 0, "stone backdrop hidden")
    t.eq(char.RightPaneHost.children[1].regions[1].alpha, 0, "pane divider art hidden")
    t.ok(char.RightPaneHost.waiCard, "stats card drawn")
    local toggle = char.RightPaneToggleButton
    t.eq(toggle.waiLabel.text, "‹", "chevron points at the open pane")
    W.collapsed = true
    char:UpdateRightPaneToggleButton()
    t.eq(toggle.waiLabel.text, "›", "chevron flips when collapsed")

    -- The title stays gold when Blizzard recolours it for the paper doll.
    char:UpdateTitle()
    t.ok(same(char.TitleContainer.TitleText.textColor, C.gold), "title repainted gold")

    -- Stats rows.
    local cat, stat = W.statRows.cat, W.statRows.stat
    t.eq(_G.CharacterStatsPaneScrollBox.Border.alpha, 0, "stats border hidden")
    t.eq(_G.CharacterStatsPaneScrollBox.ClassBackground.alpha, 0, "class backdrop hidden")
    t.eq(cat.Background.alpha, 0, "category bar hidden")
    t.ok(same(cat.Title.textColor, C.gold), "category label gold")
    t.eq(stat.Background.texture, T.SOLID, "stat zebra flat")
    t.ok(same(stat.Label.textColor, C.muted), "stat label muted")
    t.ok(same(stat.Value.textColor, C.text), "stat value off-white")
    t.eq(_G.CharacterStatsPaneScrollBox.ScrollBar.waiSkin, "scroll", "stats scroll bar skinned")

    -- Paper doll.
    local scene = _G.CharacterModelScene
    t.eq(scene.BackgroundTopLeft.alpha, 0, "race backdrop hidden")
    t.ok(scene.waiStage, "model stage drawn")
    t.eq(_G.PetPaperDollFrameExpBar.waiSkin, "bar", "pet experience bar skinned")
    t.eq(_G.PaperDollSidebarTab1.waiSkin, "sidebar", "sidebar tab skinned")
    t.eq(_G.PaperDollSidebarTab1.regions[2].alpha, 0, "sidebar art hidden")
    t.ok(same(_G.CharacterLevelText.textColor, C.muted), "level line muted")
    local head = _G.CharacterHeadSlot
    t.eq(head.BorderFrame.alpha, 0, "slot frame art hidden")

    -- Item levels: shown in the quality colour when the sheet opens, gone when the slot empties.
    local old = { GetInventoryItemLink, GetInventoryItemQuality, C_Item }
    _G.GetInventoryItemLink = function(_, id) if id == 1 then return "|Hitem:1|h" end end
    _G.GetInventoryItemQuality = function() return 3 end
    _G.ITEM_QUALITY_COLORS[3] = { r = 0, g = 0.44, b = 0.87 }
    _G.C_Item = setmetatable({ GetDetailedItemLevelInfo = function() return 52 end }, { __index = old[3] })
    char:Hide()
    char:Show()
    t.eq(head.waiLevel and head.waiLevel.text, "52", "head item level shown")
    t.ok(same(head.waiLevel.textColor, { 0, 0.44, 0.87 }), "item level in its quality colour")
    _G.GetInventoryItemLink = function() return nil end
    W.fire("PLAYER_EQUIPMENT_CHANGED", 1)
    t.eq(head.waiLevel.text, "", "empty slot, no level")
    _G.GetInventoryItemLink, _G.GetInventoryItemQuality, _G.C_Item = old[1], old[2], old[3]
    char:Hide()

    -- Reputation: header and entry rows, standing bars, the detail pane.
    local rh, re = W.rep.header, W.rep.entry
    t.eq(rh.regions[1].alpha, 0, "header plate hidden")
    t.eq(rh.StateIcon.alpha, 1, "expand icon kept")
    t.ok(same(rh.StateIcon.color, C.goldSoft), "expand icon goldSoft")
    t.ok(same(rh.Name.textColor, C.gold), "header gold")
    t.eq(re.Content.BackgroundHighlight.TextureRegions[2].alpha, 0, "row highlight art hidden")
    t.ok(re.waiWash, "row wash drawn")
    local rbar = re.Content.ReputationBar
    t.eq(rbar.waiSkin, "bar", "standing bar skinned")
    t.eq(rbar.Fill.texture, T.SOLID, "standing bar flat")
    t.eq(rbar.FillArea.regions[1].alpha, 0, "bar backplate hidden")
    rbar.Fill:SetAtlas("common-stat-bar-white")
    t.eq(rbar.Fill.texture, T.SOLID, "re-atlased fill stays flat")
    local pane = _G.ReputationFrame.ReputationDetailFrame
    t.eq(pane.Divider.alpha, 0, "pane divider art hidden")
    t.eq(pane.StandingBar.waiSkin, "bar", "pane standing bar skinned")
    local row = frame(pane.Content)
    tex(row, "Background", "UI-Character-Info-Title")
    text(row, "Label", "Bonuses")
    pane:LayoutRows()
    t.eq(row.Background.alpha, 0, "new pane category art hidden")
    t.ok(same(row.Label.textColor, C.goldDim), "pane category label goldDim")

    -- Skills: Blizzard's colour types map to wai's.
    local sbar = W.skill.Content.SkillsBar
    sbar:SetFillTextureByColorType(1)
    t.ok(same(sbar.Fill.color, C.red), "red skill bar")
    t.eq(sbar.Fill.texture, T.SOLID, "skill bar flat")

    -- PvP.
    local main = _G.PVPRankFrame.MainInfoFrame
    t.eq(main.Line.alpha, 0, "honor line art hidden")
    t.ok(same(main.CurrentRankField.textColor, C.gold), "rank gold")
    t.ok(main.RankProgressBarDisplay.swipe and same(main.RankProgressBarDisplay.swipe, C.goldSoft), "rank ring goldSoft")
    t.eq(main.RankProgressBarDisplay.FactionBadge.alpha, 1, "faction badge kept")

    -- Inspect (skins.lua's suite opens it; on its own, open it here).
    if not _G.InspectFrame then
      CreateFrame("Frame", "InspectFrame", UIParent):Hide()
      M.try("inspect")
    end
    t.eq(_G.InspectHeadSlot.waiSkin, "item", "inspect slot skinned")

    -- Spell book and talents: Blizzard_PlayerSpells loads on demand.
    local ps = CreateFrame("Frame", "PlayerSpellsFrame", UIParent)
    ps:Hide()
    ps.TabSystem = frame(ps)
    ps.TabSystem.tabs = { frame(ps.TabSystem, nil, nil, "Button") }
    ps.TabSystem.tabs[1].Text = text(ps.TabSystem.tabs[1], nil, "Spellbook")
    ps.TabSystem.AddTab = function() end
    local book = frame(ps, "SpellBookFrame")
    tex(book, "TopBar")
    book.maximizedArt = { tex(book, nil, "spellbook-Page-Left-C60"), tex(book, nil, "spellbook-Page-Right-C60") }
    book.minimizedArt = { tex(book, nil, "spellbook-Page-Right-C60") }
    book.CategoryTabSystem = frame(book)
    book.CategoryTabSystem.tabs = {}
    book.CategoryTabSystem.AddTab = function(self)
      local b = frame(self, nil, nil, "Button")
      b.Text = text(b, nil, "Pet")
      table.insert(self.tabs, b)
    end
    local paged = frame(book, "PagedSpellsFrame")
    paged.ViewFrames = { frame(paged), frame(paged) }
    paged.PagingControls = frame(paged)
    for _, k in ipairs({ "PrevPageButton", "NextPageButton" }) do
      local b = frame(paged.PagingControls, k, nil, "Button")
      states(b)
    end
    text(paged.PagingControls, "PageText", "Page 1")
    paged.items = {}
    paged.EnumerateFrames = function(self) local i = 0 return function() i = i + 1 if self.items[i] then return i, self.items[i] end end end
    paged.RegisterCallback = function(self, event, fn) self.onUpdate = fn end
    local function spellItem(passive)
      local it = frame(paged)
      tex(it, "Backplate", "spellbook-item-backplate")
      text(it, "Name", "Fireball")
      text(it, "SubName", "Rank 4")
      text(it, "RequiredLevel", "")
      it.Button = frame(it, nil, nil, "Button")
      for _, k in ipairs({ "Icon", "Border", "BorderShadow", "IconHighlight" }) do tex(it.Button, k) end
      it.spellBookItemInfo = { isPassive = passive }
      table.insert(paged.items, it)
      return it
    end
    local active, passive = spellItem(false), spellItem(true)
    local head2 = frame(paged)
    text(head2, "Text", "Fire")
    tex(head2, "Border", "spellbook-divider")
    tex(head2, "Backplate", "spellbook-list-backplate")
    table.insert(paged.items, head2)

    local tal = frame(ps, "TalentsFrame")
    for _, k in ipairs({ "Background", "Clouds1", "BackgroundBorder", "DividerVerticalLeft" }) do tex(tal, k) end
    tal.specBackgrounds = { tex(tal, nil, "talents-background-warrior") }
    tal.TabSystem = frame(tal)
    tal.TabSystem.tabs = {}
    tal.ClassCurrencyDisplay = frame(tal)
    tex(tal.ClassCurrencyDisplay, "Border", "Talents-Square-Box-c60")
    text(tal.ClassCurrencyDisplay, "UnspentLabel", "Unspent")
    local buttons = {}
    local function talentButton()
      local b = frame(tal, nil, nil, "Button")
      for _, k in ipairs({ "Shadow", "Icon", "StateBorder", "StateBorderHover", "Glow" }) do tex(b, k) end
      text(b, "SpendText", "0/5")
      b.vs = 2
      b.GetVisualState = function(self) return self.vs end
      b.UpdateStateBorder = function() end
      table.insert(buttons, b)
      return b
    end
    talentButton()
    tal.EnumerateAllTalentButtons = function() local i = 0 return function() i = i + 1 return buttons[i] end end
    local edges = {}
    local function edgeFrame(on)
      local e = frame(tal)
      e.Line = tex(e, nil, "talents-arrow-line-gray")
      e.Line.GetAtlas = function(self) return self.atlas end
      e.ArrowHead = tex(e, nil, "talents-arrow-head-gray")
      e.edgeInfo = { isActive = on }
      e.UpdateState = function() end
      table.insert(edges, e)
      return e
    end
    local lit, dim = edgeFrame(true), edgeFrame(false)
    tal.edgePool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return edges[i] end end }
    tal.treeHeaders = {}
    tal.RefreshTreeHeaders = function(self)
      self.treeHeaders = {}
      for i = 1, 3 do
        local h = frame(self)
        for _, k in ipairs({ "Icon", "MainRing", "TextBackground", "Divider" }) do tex(h, k) end
        text(h, "Name", "Arms")
        text(h, "Text", "11")
        h:SetPoint("CENTER", self.BackgroundBorder, "TOPLEFT", 140 + (i - 1) * 400, -100)
        self.treeHeaders[i] = h
      end
    end
    tal:RefreshTreeHeaders()

    W.addons = W.addons or {}
    W.addons.Blizzard_PlayerSpells = true
    W.fire("ADDON_LOADED", "Blizzard_PlayerSpells")
    t.eq(ps.waiSkin, "frame", "spells window skinned on load")
    t.eq(ps.TabSystem.tabs[1].waiSkin, "tab", "spells tabs skinned")

    -- Book art is gone for good, even after Blizzard re-atlases it.
    t.eq(book.TopBar.alpha, 0, "top bar hidden")
    t.eq(book.maximizedArt[1].texture, nil, "book page erased")
    book.maximizedArt[1]:SetAtlas("spellbook-Page-Left-C60")
    t.eq(book.maximizedArt[1].texture, nil, "re-atlased page stays erased")
    book.CategoryTabSystem:AddTab()
    t.eq(book.CategoryTabSystem.tabs[1].waiSkin, "tab", "a category tab added later is skinned")
    t.eq(paged.PagingControls.PrevPageButton.waiLabel.text, "‹", "pager glyph")
    t.eq(paged.ViewFrames[2].children[1].waiSkip, true, "fold rule on the second page")

    -- Spells: hairline squares for actives, rings for passives, gold on hover; headers gold.
    t.eq(active.waiSkin, "spell", "spell item skinned")
    t.eq(active.Button.Border.alpha, 0, "spell border art hidden")
    t.eq(active.Backplate.alpha, 0, "spell backplate hidden")
    t.ok(active.waiSquare.edges[1]:IsShown() and not active.waiRing:IsShown(), "active spell in a square")
    t.ok(passive.waiRing:IsShown() and not passive.waiSquare.edges[1]:IsShown(), "passive spell in a ring")
    t.ok(same(active.Name.textColor, C.text) and same(active.SubName.textColor, C.muted), "name off-white, rank muted")
    active.Button.scripts.OnEnter(active.Button)
    t.ok(same(active.waiSquare.edges[1].color, C.goldSoft), "spell hairline gold on hover")
    active.Button.scripts.OnLeave(active.Button)
    t.ok(same(head2.Text.textColor, C.gold), "spell header gold")
    t.eq(head2.Border.alpha, 0, "header divider art hidden")
    -- A page flip fills new frames from the pool.
    local late = spellItem(false)
    paged.onUpdate()
    t.eq(late.waiSkin, "spell", "a spell shown on a later page is skinned")

    -- Talents.
    t.eq(tal.Background.alpha, 0, "talent backdrop hidden")
    t.eq(tal.Clouds1.texture, nil, "animated clouds erased")
    tal.specBackgrounds[1]:SetAtlas("talents-background-mage")
    t.eq(tal.specBackgrounds[1].texture, nil, "spec backdrop stays erased")
    t.ok(tal.waiStage, "trees on a slate stage")
    t.eq(tal.ClassCurrencyDisplay.Border.alpha, 0, "points box art hidden")
    local b1 = buttons[1]
    t.eq(b1.waiSkin, "talent", "talent button skinned")
    t.eq(b1.StateBorder.alpha, 0, "talent state art hidden")
    t.ok(same(b1.waiBorder.edges[1].color, { 0.298, 0.761, 0.416 }), "selectable talent green")
    b1:UpdateStateBorder(3)
    t.ok(same(b1.waiBorder.edges[1].color, C.gold), "maxed talent gold")
    b1:UpdateStateBorder(5)
    t.ok(same(b1.waiBorder.edges[1].color, C.line), "locked talent quiet")
    t.ok(same(lit.Line.color, C.goldSoft) and same(lit.ArrowHead.color, C.goldSoft), "met requirement arrow gold")
    t.ok(same(dim.Line.color, C.lineStrong), "unmet arrow quiet")
    dim.Line:SetAtlas("talents-arrow-line-red")
    dim:UpdateState()
    t.ok(same(dim.Line.color, C.red), "error arrow red")
    local h1 = tal.treeHeaders[1]
    t.eq(h1.MainRing.texture, nil, "tree header ring art erased")
    t.ok(same(h1.Name.textColor, C.gold), "tree name gold")
    t.eq(#tal.waiRules, 2, "a rule between each pair of trees")
    tal:RefreshTreeHeaders()
    t.eq(tal.treeHeaders[2].waiSkin, "treeheader", "refreshed headers skinned")
    -- New buttons (a respec, another tree) arrive with ButtonsUpdated.
    local b2 = talentButton()
    ps:Show()
    tal:Show()
    EventRegistry:TriggerEvent("TalentFrameBase.ButtonsUpdated")
    t.eq(b2.waiSkin, "talent", "a button made later is skinned")
    ps:Hide()

    -- The stable: slots, model stage, experience bar.
    local stable = CreateFrame("Frame", "PetStableFrame", UIParent)
    stable:Hide()
    local pet = CreateFrame("CheckButton", "PetStableStabledPet1", stable)
    pet.IconTexture = tex(pet)
    for _, k in ipairs({ "currentGlow", "unlockedBackground", "currentBackground", "lockedBackground", "lockIcon" }) do tex(pet, k) end
    states(pet)
    stable.modelScene = frame(stable, nil, nil, "ModelScene")
    tex(stable.modelScene, "Background", "ui-stables-pet-model-bg")
    stable.expBar = bar(stable, "expBar")
    M.try("stable") -- "waiting": the classic StableFrame name never comes
    t.eq(stable.waiSkin, "frame", "stable skinned")
    t.eq(pet.waiSkin, "item", "stable slot skinned")
    t.eq(pet.unlockedBackground.alpha, 0, "slot plate hidden")
    t.eq(pet.lockIcon.alpha, 1, "padlock kept")
    t.eq(stable.modelScene.Background.alpha, 0, "stable backdrop hidden")
    t.eq(stable.expBar.waiSkin, "bar", "stable experience bar skinned")

    -- A list Blizzard hasn't filled yet has no view: the kit waits for its first Update.
    local empty = CreateFrame("Frame", nil, UIParent)
    empty.GetView = function() return nil end
    empty.ForEachFrame = function() error("ScrollBox.lua:595: attempt to index a nil value") end
    local before = #W.errors
    t.ns.skinKit.list(empty, function() end)
    t.eq(#W.errors, before, "a viewless list isn't walked")

    t.eq(#W.protected, 0, "protected calls: " .. table.concat(W.protected, ", "))
  end,
}
