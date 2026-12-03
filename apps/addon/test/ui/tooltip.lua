-- Tooltip skin, unit/item/spell post-calls (secret-safe), the health bar, anchors and options.
return {
  stubs = function(W)
    W.tt = { calls = {} }
    _G.Enum.TooltipDataType = _G.Enum.TooltipDataType or { Item = 0, Spell = 1, Unit = 2, UnitAura = 7 }
    _G.TooltipDataProcessor = _G.TooltipDataProcessor or {
      AllTypes = "ALL",
      AddTooltipPostCall = function(kind, fn) W.tt.calls[kind] = W.tt.calls[kind] or {}; table.insert(W.tt.calls[kind], fn) end,
    }
    _G.Enum.TooltipDataLineType = _G.Enum.TooltipDataLineType or { None = 0, UnitName = 2 }
    W.tt.pre = {}
    TooltipDataProcessor.AddLinePreCall = function(kind, fn) W.tt.pre[kind] = W.tt.pre[kind] or {}; table.insert(W.tt.pre[kind], fn) end
    local function post(tt, kind, data)
      for _, fn in ipairs(W.tt.calls[kind] or {}) do fn(tt, data) end
    end

    -- A tooltip that keeps numbered TextLeft/TextRight lines, like the client's.
    local function tooltip(name)
      local tt = _G[name] or CreateFrame("GameTooltip", name, UIParent)
      tt.NineSlice = CreateFrame("Frame", nil, tt)
      tt.count = 0
      local function fs(side, i)
        local key = name .. side .. i
        _G[key] = _G[key] or tt:CreateFontString(nil, "ARTWORK")
        return _G[key]
      end
      function tt:NumLines() return self.count end
      function tt:AddLine(text, r, g, b)
        self.count = self.count + 1
        local l = fs("TextLeft", self.count)
        l:SetText(text); l:SetTextColor(r, g, b); l:Show()
        fs("TextRight", self.count):SetText("")
      end
      function tt:AddDoubleLine(left, right, lr, lg, lb, rr, rg, rb)
        self:AddLine(left, lr, lg, lb)
        fs("TextRight", self.count):SetText(right)
      end
      function tt:ClearLines()
        for i = 1, self.count do fs("TextLeft", i):SetText(""); fs("TextLeft", i):Hide(); fs("TextRight", i):SetText("") end
        self.count = 0
        if self.scripts.OnTooltipCleared then self.scripts.OnTooltipCleared(self) end
      end
      function tt:SetText(text, r, g, b) self:ClearLines(); self:AddLine(text, r, g, b) end
      function tt:SetOwner(owner, anchor) self.owner, self.anchorType = owner, anchor; self:ClearAllPoints() end
      function tt:GetOwner() return self.owner end
      function tt:IsForbidden() return false end
      function tt:GetUnit() local u = self.unit; if u then return UnitName(u), u end end
      function tt:GetItem() local d = self.item; if d then return d.name, d.link, d.id end end
      function tt:SetPadding(r, b, l, t) self.pad = { r, b, l, t } end
      -- What SetUnit does in the client: Blizzard's lines, then the post-calls with data.type secret.
      function tt:SetUnit(unit, extra)
        self:ClearLines()
        self.unit, self.item = unit, nil
        local d = W.units[unit]
        -- Like the client: each line through the line pre-calls (any answering true drops it).
        local function add(text)
          local data = { type = 0, leftText = text }
          for _, kind in ipairs({ 0, "ALL" }) do
            for _, fn in ipairs(W.tt.pre[kind] or {}) do if fn(self, data) == true then return end end
          end
          self:AddLine(text, 1, 1, 1)
        end
        self:AddLine(d.name, 1, 1, 1)
        if d.guild then add(W.reveal(d.guild)) end
        -- Forever's player line: class-coloured, "(Player)" on the end, then the class again on its own.
        local what = d.player and (d.race .. " |cffc69b6d" .. d.className .. "|r (Player)") or (d.creatureType or "")
        add("Level " .. W.reveal(d.level) .. " " .. what) -- the client can read its own secrets
        if d.player then add(d.className) end
        for _, l in ipairs(extra or {}) do if W.tt.noPre then self:AddLine(l, 1, 1, 1) else add(l) end end
        self:Show()
        if self == GameTooltip then GameTooltipStatusBar:Show() end
        post(self, Enum.TooltipDataType.Unit, { type = W.secret(2) })
      end
      function tt:SetItemByID(id)
        self:ClearLines()
        if self == GameTooltip then GameTooltipStatusBar:Hide() end
        self.unit, self.item = nil, { name = "Owlbeard Bracers", link = "item:" .. id, id = id }
        self:AddLine("Owlbeard Bracers", 1, 1, 1)
        self:Show()
        post(self, Enum.TooltipDataType.Item, { type = W.secret(0), id = id })
      end
      function tt:SetSpellByID(id)
        self:ClearLines()
        self:AddLine("Aimed Shot", 1, 1, 1)
        self:Show()
        post(self, Enum.TooltipDataType.Spell, { type = W.secret(1), id = id })
      end
      return tt
    end
    for _, n in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }) do tooltip(n) end
    W.tt.make = tooltip
    CreateFrame("StatusBar", "GameTooltipStatusBar", GameTooltip)
    for _, n in ipairs({ "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall" }) do
      local f = CreateFont(n)
      function f:SetFont(path, size) self.path, self.size = path, size; return true end
    end

    _G.GameTooltip_SetDefaultAnchor = function(tt, parent)
      tt:SetOwner(parent, "ANCHOR_NONE")
      tt:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -13, 64)
    end
    -- Other suites stub some of these too (one world): ours answer for our units and items, and
    -- defer to theirs for everything else.
    local function chain(t, key, fn)
      local prior = t[key]
      t[key] = function(...)
        local a, b, c = fn(...)
        if a ~= nil or not prior then return a, b, c end
        return prior(...)
      end
    end
    chain(_G, "GetGuildInfo", function(u) local d = W.units[u]; if d and d.guild then return d.guild, d.guildRank, 1 end end)
    chain(_G, "UnitFactionGroup", function() return "Alliance", "Alliance" end)
    chain(_G, "GetCreatureDifficultyColor", function(level)
      local d = level - UnitLevel("player")
      if d >= 5 then return { r = 1, g = 0.1, b = 0.1 } elseif d >= 3 then return { r = 1, g = 0.5, b = 0.25 } elseif d >= -2 then return { r = 1, g = 1, b = 0 } end
      return { r = 0.25, g = 0.75, b = 0.25 }
    end)
    _G.C_Item = _G.C_Item or {}
    local ours = function(item) return item == 4545 or item == "item:4545" end
    chain(C_Item, "GetItemQualityByID", function(item) if ours(item) then return 3 end end)
    chain(C_Item, "IsEquippableItem", function(item) if ours(item) then return true end end)
    chain(C_Item, "GetDetailedItemLevelInfo", function(item) if ours(item) then return 34 end end)
    chain(C_Item, "GetItemIconByID", function(item) if ours(item) then return 132606 end end)
    rawset(ITEM_QUALITY_COLORS, 3, { r = 0, g = 0.44, b = 0.87 })

    W.units.mouseover = { name = "Brannoc", level = 35, class = "WARRIOR", className = "Warrior", race = "Human", player = true, guild = "Wardens", guildRank = "Officer", guid = "Player-1-0002", reaction = 5 }
    W.units.mouseovertarget = W.units.player
  end,

  run = function(t)
    local E, W = t.E, t.W
    local M = E.modules.tooltip
    local near = function(a, b) return math.abs(a - b) < 0.01 end
    -- Back to the defaults through E.set, so only this module re-applies (resetProfile refreshes all).
    local function reset()
      for k, v in pairs(E.defaults.tooltip) do E.set("tooltip." .. k, E.copy(v)) end
    end
    local function text(i) local l = _G["GameTooltipTextLeft" .. i]; return l and l:GetText() end
    local function find(pattern)
      for i = 1, GameTooltip:NumLines() do
        local s = text(i)
        if type(s) == "string" and s:find(pattern) then return i, _G["GameTooltipTextLeft" .. i] end
      end
    end
    t.ok(M.running, "tooltip module running")

    -- Skin
    for _, n in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }) do
      local tt = _G[n]
      t.ok(tt.waiSkin and tt.waiBorder, n .. " skinned")
      t.eq(tt.NineSlice:GetAlpha(), 0, n .. " NineSlice hidden")
    end
    GameTooltip.NineSlice:SetAlpha(1)
    GameTooltip:Hide(); GameTooltip:Show()
    t.eq(GameTooltip.NineSlice:GetAlpha(), 0, "NineSlice re-hidden on show")
    t.eq(GameTooltipHeaderText.size, 13, "title size")
    t.eq(GameTooltipHeaderText.path, STANDARD_TEXT_FONT, "title in Friz")
    t.eq(GameTooltipText.size, 12, "text size")

    -- Health bar: flush inside the bottom edge, the tooltip padded by its height while it shows
    local bar = GameTooltipStatusBar
    t.ok(bar.waiStyled, "health bar restyled")
    t.eq(bar:GetHeight(), 3, "slim bar")
    local point, rel, relPoint = bar:GetPoint(1)
    t.eq(rel, GameTooltip, "on the tooltip")
    t.eq(point .. relPoint, "BOTTOMLEFTBOTTOMLEFT", "inside the bottom edge, not hanging under it")
    bar:SetValue(UnitHealth("mouseover")) -- secrets go straight in

    -- Units: class colour on the name only, level line, guild, no duplicate class line
    W.units.mouseovertarget = W.units.mouseover
    GameTooltip:SetUnit("mouseover")
    local r, g, b = _G.GameTooltipTextLeft1:GetTextColor()
    t.ok(near(r, 0.78) and near(g, 0.61) and near(b, 0.43), "warrior-coloured name")
    local i, lvl = find("^|c%x+Level 35|r")
    t.ok(i, "level line rewritten: " .. tostring(text(3)))
    t.eq(lvl:GetText(), "|cffffd100Level 35|r Human Warrior", "level in its colour, then race and class")
    r, g = lvl:GetTextColor()
    t.ok(near(r, E.C.text[1]) and near(g, E.C.text[2]), "the rest in body text")
    t.ok(not find("%(Player%)"), "no (Player)")
    t.ok(not find("^Warrior$"), "class-only line hidden")
    t.eq(GameTooltip:NumLines(), 3, "the class line never added, so no empty row: name, guild, level")
    t.ok(find("^<Wardens>$"), "guild in brackets")
    t.ok(not find("^Targeting"), "targeting themselves: no line")
    t.eq(GameTooltip.pad and GameTooltip.pad[2], 6, "padded for the bar")
    local c = GameTooltip.waiBorder.edges[1].color
    t.ok(near(c[1], E.C.line[1]) and near(c[2], E.C.line[2]), "neutral border on units")
    c = bar.barColor
    t.ok(near(c[1], E.colors.health[1]) and near(c[2], E.colors.health[2]), "health bar green")

    -- Targeting you: red from someone who can attack you, gold from a friend
    W.units.mouseovertarget = W.units.player
    GameTooltip:SetUnit("mouseover")
    local _, you = find("^Targeting you$")
    t.ok(you, "targeting you")
    r, g = you:GetTextColor()
    t.ok(near(r, E.C.goldSoft[1]) and near(g, E.C.goldSoft[2]), "a friend targeting you: gold")

    E.set("tooltip.guildRank", true)
    GameTooltip:SetUnit("mouseover")
    t.ok(find("^<Wardens>  |cff9298a3Officer|r$"), "guild rank option")

    -- Item tooltip after a unit: the padding goes with the bar
    GameTooltip:SetItemByID(4545)
    t.eq(GameTooltip.pad and GameTooltip.pad[2], 0, "padding back to none off units")
    GameTooltip:SetUnit("mouseover")

    -- NPC: reaction colour, "Level 35 Elite Humanoid", targeting someone else
    W.units.targettarget = W.units.pet
    GameTooltip.unit = nil
    GameTooltip:SetUnit("target", { "PvP" })
    r, g = _G.GameTooltipTextLeft1:GetTextColor()
    t.ok(r > 0.8 and g < 0.3, "hostile NPC in red")
    t.ok(find("^|cffffd100Level 35|r |cffc9a24bElite|r Humanoid$"), "NPC level line")
    t.ok(find("^Targeting |cff4fbf6aShadowclaw|r$"), "targeting another unit, coloured")
    t.ok(not find("^PvP$"), "PvP line hidden")
    -- A line that gets past the pre-calls is still hidden afterwards.
    W.tt.noPre = true
    GameTooltip:SetUnit("target", { "PvP" })
    t.ok(not find("^PvP$"), "PvP line hidden after the fact too")
    W.tt.noPre = nil
    W.units.targettarget = W.units.player
    GameTooltip:SetUnit("target")
    _, you = find("^Targeting you$")
    t.ok(you and you:GetTextColor() > 0.9 and select(2, you:GetTextColor()) < 0.5, "an enemy targeting you: red")
    E.set("tooltip.hidePvP", false)
    GameTooltip:SetUnit("target", { "PvP" })
    t.ok(find("^PvP$"), "PvP line kept when the option is off")
    E.set("tooltip.targeting", false)
    GameTooltip:SetUnit("target")
    t.ok(not find("^Targeting"), "targeting option off")

    -- Difficulty colours, worked out from both levels
    local function same(a, b) return near(a[1], b[1]) and near(a[2], b[2]) and near(a[3], b[3]) end
    t.ok(same(M.difficulty(39), { 1, 0.1, 0.1 }), "+5: red")
    t.ok(same(M.difficulty(37), { 1, 0.5, 0.25 }), "+3: orange")
    t.ok(same(M.difficulty(34), { 1, 0.82, 0 }), "same level: yellow")
    t.ok(same(M.difficulty(30), { 0.25, 0.75, 0.25 }), "-4: green")
    t.ok(same(M.difficulty(20), { 0.5, 0.5, 0.5 }), "far below: grey")

    -- Secrets: guild, a line, the target's name and the unit's level can be secret; nothing throws.
    local before = #W.errors
    W.units.mouseover.guild = W.secret("Wardens")
    E.set("tooltip.targeting", true)
    W.units.mouseovertarget = { name = W.secret("Elowen"), level = 34, player = true, class = "PRIEST" }
    GameTooltip:SetUnit("mouseover", { W.secret("PvP") })
    t.eq(#W.errors, before, "secret fields don't throw: " .. table.concat(W.errors, "\n", before + 1))
    t.ok(not find("^Targeting"), "secret target name: no targeting line")
    W.units.mouseover.level = W.secret(35)
    GameTooltip:SetUnit("mouseover")
    t.eq(#W.errors, before, "secret level doesn't throw")
    t.ok(find("^Level 35"), "secret level: Blizzard's line kept")
    W.units.mouseover.level, W.units.mouseover.guild = 35, "Wardens"
    W.units.mouseovertarget = W.units.player
    GameTooltip.GetUnit = function() return W.secret("Brannoc"), W.secret("mouseover") end
    GameTooltip:SetUnit("mouseover")
    t.eq(#W.errors, before, "secret unit token doesn't throw")
    GameTooltip.GetUnit = nil
    _G.GameTooltip.GetUnit = function(self) local u = self.unit; if u then return UnitName(u), u end end

    -- Items: quality border, icon beside the name, item level on the right
    GameTooltip:SetItemByID(4545)
    c = GameTooltip.waiBorder.edges[1].color
    t.ok(near(c[1], 0) and near(c[2], 0.44), "border in quality colour")
    t.eq(text(1), "|T132606:16:16:0:0:64:64:5:59:5:59|t  Owlbeard Bracers", "icon beside the name")
    t.eq(_G.GameTooltipTextRight1:GetText(), "|cff9298a3iLvl|r 34", "item level beside the name")
    t.ok(not find("^Item Level"), "no item level line at the bottom")
    t.ok(not find("^Item ID$"), "item ID off by default")
    E.set("tooltip.itemID", true)
    GameTooltip:SetItemByID(4545)
    local idLine = find("^Item ID$")
    t.ok(idLine, "item ID line")
    t.eq(_G["GameTooltipTextRight" .. idLine]:GetText(), "4545", "item ID value")
    E.set("tooltip.itemIcon", false)
    E.set("tooltip.itemLevel", false)
    GameTooltip:SetItemByID(4545)
    t.eq(text(1), "Owlbeard Bracers", "icon off")
    t.eq(_G.GameTooltipTextRight1:GetText(), "", "item level off")
    GameTooltip:Hide()
    c = GameTooltip.waiBorder.edges[1].color
    t.ok(near(c[1], E.C.line[1]), "border reset on hide")
    GameTooltip:SetSpellByID(19434)
    t.ok(not find("^Spell ID$"), "spell ID off by default")
    E.set("tooltip.spellID", true)
    GameTooltip:SetSpellByID(19434)
    t.ok(find("^Spell ID$"), "spell ID line")
    E.set("tooltip.tint", false)
    GameTooltip:SetItemByID(4545)
    c = GameTooltip.waiBorder.edges[1].color
    t.ok(near(c[1], E.C.line[1]), "tint off")

    -- Other addons' tooltips stay untouched
    local scan = W.tt.make("SomeAddonScanTooltip")
    scan:SetItemByID(4545)
    t.eq(scan:NumLines(), 1, "unskinned tooltip left alone")

    -- Anchors
    local mover = E.movers.Tooltip
    t.ok(mover, "Tooltip mover")
    t.eq(mover:GetPoint(1), "BOTTOMRIGHT", "mover bottom right")
    t.eq(select(4, mover:GetPoint(1)), -24, "mover x")
    t.eq(select(5, mover:GetPoint(1)), 470, "mover y")
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    t.eq(GameTooltip:GetNumPoints(), 1, "one anchor")
    t.eq(select(2, GameTooltip:GetPoint(1)), M.anchor, "the fixed spot by default")
    t.eq(GameTooltip:GetPoint(1), "BOTTOMRIGHT", "grows from the mover's corner")
    E.set("movers.Tooltip", { "TOPLEFT", "TOPLEFT", 40, -200 })
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    t.eq(GameTooltip:GetPoint(1), "TOPLEFT", "grows away from a top-left mover")
    E.set("movers.Tooltip", false)
    E.set("tooltip.anchor", "cursor")
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    t.eq(GameTooltip.anchorType, "ANCHOR_CURSOR_RIGHT", "cursor anchor")
    E.set("tooltip.cursorOOC", true)
    W.combat(true)
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    t.eq(select(2, GameTooltip:GetPoint(1)), M.anchor, "in combat: back to the mover")
    W.combat(false)
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    t.eq(GameTooltip.anchorType, "ANCHOR_CURSOR_RIGHT", "out of combat: cursor again")

    -- Hide in combat
    E.set("tooltip.hideCombat", "units")
    W.combat(true)
    GameTooltip:SetUnit("mouseover")
    t.ok(not GameTooltip:IsShown(), "unit tooltip hidden in combat")
    GameTooltip:SetItemByID(4545)
    t.ok(GameTooltip:IsShown(), "item tooltip still shows")
    E.set("tooltip.hideCombat", "all")
    GameTooltip:Hide()
    GameTooltip:SetItemByID(4545)
    t.ok(not GameTooltip:IsShown(), "all tooltips hidden in combat")
    W.combat(false)
    GameTooltip:SetUnit("mouseover")
    t.ok(GameTooltip:IsShown(), "shown again out of combat")

    -- Options re-apply
    E.set("tooltip.header", 16)
    t.eq(GameTooltipHeaderText.size, 16, "title size option")
    E.set("tooltip.text", 14)
    t.eq(GameTooltipText.size, 14, "text size option")
    E.set("tooltip.healthHeight", 6)
    t.eq(bar:GetHeight(), 6, "bar height option")
    E.set("tooltip.healthBar", false)
    t.eq(bar:GetAlpha(), 0, "bar off")
    reset()
    t.eq(bar:GetAlpha(), 1, "bar back after reset")
    t.eq(GameTooltipHeaderText.size, 13, "sizes back after reset")
    t.eq(bar:GetHeight(), 3, "bar height back after reset")
    GameTooltip:Hide()
  end,
}
