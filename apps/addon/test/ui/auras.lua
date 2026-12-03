-- Player buffs and debuffs on Blizzard's native AuraContainer. The stub container plays the
-- client's part: it makes AuraButtons, runs our initializeFrame on each and fills in icon, stacks
-- and time left itself (from secret values our Lua never touches).
local function fill(W, c)
  for _, g in pairs(c.groups) do
    local list = {}
    for _, a in ipairs(W.auras[c.unit] or {}) do
      local helpful = a.isHelpful ~= false
      if (g.filter == "HELPFUL") == helpful then list[#list + 1] = a end
    end
    for i, a in ipairs(list) do
      if i > g.opts.maxFrameCount then break end
      local b = g.buttons[i]
      if not b then
        b = W.new("Button", c)
        b.dispel = {}
        b.SetCancelAuraButtons = function(self, v) self.cancel = v end
        b.SetMouseClickEnabled = function(self, v) self.clicks = v end
        b.SetIcon = function(self, tex) self.iconTex = tex end
        b.SetDurationCooldown = function(self, cd) self.cd = cd end
        b.SetDurationText = function(self, fs, opts) self.durationFs, self.durationOpts = fs, opts end
        b.SetApplicationCount = function(self, fs) self.countFs = fs end
        b.AddDispelTypeTexture = function(self, tex, opts) self.dispel[#self.dispel + 1] = { tex, opts } end
        g.opts.initializeFrame(b)
        g.buttons[i] = b
      end
      if b.iconTex then b.iconTex:SetTexture(a.icon) end
      local stacks = W.reveal(a.applications) or 0
      if b.countFs then b.countFs:SetText(stacks > 1 and tostring(stacks) or "") end
      local dur = W.reveal(a.duration) or 0
      local left = math.floor((W.reveal(a.expirationTime) or 0) - W.now + 0.5)
      if b.durationFs then b.durationFs:SetText(dur == 0 and "" or left < 60 and ("%ds"):format(left) or ("%dm"):format(left / 60)) end
      b:Show()
    end
    for i = #list + 1, #g.buttons do g.buttons[i]:Hide() end
  end
end

return {
  stubs = function(W)
    W.containers = {}
    _G.AuraContainerSortMethod = _G.AuraContainerSortMethod or { Default = 0, Expiration = 1, Name = 2, AuraInstanceIDOnly = 3 }
    _G.AuraContainerSortDirection = _G.AuraContainerSortDirection or { Normal = 0, Reverse = 1 }
    _G.AuraContainerItemEnchantmentSlot = _G.AuraContainerItemEnchantmentSlot or { MainHand = 1, OffHand = 2, Ranged = 3 }
    _G.AuraContainerItemEnchantmentSortMethod = _G.AuraContainerItemEnchantmentSortMethod or { Slot = 0 }
    _G.CustomAuraContainerItemEnchantmentPlacement = _G.CustomAuraContainerItemEnchantmentPlacement or { BeforeAuraGroups = 0 }
    _G.AnchorUtil = _G.AnchorUtil or {}
    AnchorUtil.FlowLayoutAxis = AnchorUtil.FlowLayoutAxis or { Horizontal = 0, Vertical = 1 }
    AnchorUtil.FlowDirection = AnchorUtil.FlowDirection or { Left = 0, Right = 1, Up = 2, Down = 3 }
    Enum.CustomAuraButtonDispelTypeTextureStyle = Enum.CustomAuraButtonDispelTypeTextureStyle or { PreserveAsset = 0, CustomAsset = 1 }
    Enum.LuaCurveType = Enum.LuaCurveType or { Linear = 0, Step = 1 }
    Enum.NumericRuleFormatRounding = Enum.NumericRuleFormatRounding or { Down = 0, Nearest = 1, Up = 2 }
    _G.C_CurveUtil = _G.C_CurveUtil or {}
    C_CurveUtil.CreateColorCurve = C_CurveUtil.CreateColorCurve or function()
      return { points = {}, SetType = function() end, AddPoint = function(self, x, c) self.points[x] = c end }
    end
    _G.C_StringUtil = _G.C_StringUtil or {}
    C_StringUtil.CreateNumericRuleFormatter = C_StringUtil.CreateNumericRuleFormatter or function()
      return { SetBreakpoints = function(self, p) self.points = p end }
    end
    _G.C_DurationUtil = _G.C_DurationUtil or {}
    C_DurationUtil.CreateDurationTextBinding = C_DurationUtil.CreateDurationTextBinding or function()
      return { SetUpdateInterval = function() end, SetZeroDurationText = function() end }
    end
    W.templates.CustomAuraContainerTemplate = function(c)
      c.groups, c.enchants, c.flow = {}, {}, {}
      W.containers[#W.containers + 1] = c
      c.AddAuraGroup = function(self, key, filter, opts) self.groups[key] = { filter = filter, opts = opts, buttons = {} } return true end
      c.AddItemEnchantment = function(self, slot, opts) self.enchants[#self.enchants + 1] = { slot = slot, opts = opts } return W.new("Button", self) end
      c.SetItemEnchantmentLayout = function(self, l) self.enchantLayout = l end
      c.SetUnit = function(self, u) self.unit = u end
      c.SetEnabled = function(self, on) self.enabled = on end
      c.SetFlowLayoutAnchorPoint = function(self, p) self.flow.anchor = p end
      c.SetFlowLayoutGrowthDirection = function(self, h, v) self.flow.h, self.flow.v = h, v end
      c.SetFlowLayoutMaximumLineSize = function(self, n) self.flow.line = n end
      c.UpdateAllAuras = function(self) fill(W, self) end
    end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local M = E.modules.auras
    t.ok(M and M.running, "auras module runs")
    t.ok(M.native, "uses the native aura container")

    -- Over the mana bar: buffs from its left end, debuffs from its right end.
    t.ok(E.movers.Buffs and E.movers.Debuffs, "Buffs and Debuffs movers")
    t.eq(E.movers.Buffs:GetPoint(1), "BOTTOMLEFT", "buffs from the mana bar's left end")
    t.eq(E.movers.Debuffs:GetPoint(1), "BOTTOMRIGHT", "debuffs from its right end")
    t.eq(_G.WaiBuffs:GetWidth(), 10 * 24 + 9 * 4, "holder fits a row of ten")
    t.ok(_G.WaiBuffs:GetWidth() <= E.cluster.outer, "buffs stop short of the middle")

    -- Blizzard's frames are gone
    t.eq(BuffFrame:GetParent(), E.hidden, "BuffFrame killed")
    t.eq(TemporaryEnchantFrame:GetParent(), E.hidden, "TemporaryEnchantFrame killed")

    local buffs, debuffs = M.containers.buffs, M.containers.debuffs
    t.eq(buffs.unit, "player", "player's auras")
    t.ok(buffs.enabled, "container enabled")
    t.eq(buffs.groups.auras.filter, "HELPFUL", "buff filter")
    t.eq(debuffs.groups.auras.filter, "HARMFUL", "debuff filter")
    t.eq(buffs.groups.auras.opts.maxFrameCount, 20, "rows x per row")
    t.eq(buffs.groups.auras.opts.sortMethod, AuraContainerSortMethod.Expiration, "sorted by time left")
    t.eq(buffs.flow.anchor, "BOTTOMLEFT", "buffs grow right and up from the bottom left")
    t.eq(debuffs.flow.anchor, "BOTTOMRIGHT", "debuffs grow left and up from the bottom right")
    local CL = E.cluster
    t.eq(select(5, E.movers.Buffs:GetPoint(1)), CL.auras, "buffs over the mana bar")
    t.eq(select(5, E.movers.Debuffs:GetPoint(1)), CL.auras, "debuffs level with them")
    t.eq(select(4, E.movers.Buffs:GetPoint(1)), -CL.outer, "flush with the mana bar's left end")
    t.eq(select(4, E.movers.Debuffs:GetPoint(1)), CL.outer, "and its right end")
    t.eq(select(5, buffs:GetPoint(2)), 14, "first row sits above its timers' room")
    t.eq(buffs.flow.h, AnchorUtil.FlowDirection.Right, "buffs grow right")
    t.eq(#buffs.enchants, 3, "weapon enchant slots")
    t.eq(buffs.enchantLayout.placement, CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups, "enchants first")

    -- The client fills the buttons; we style them. Stacks and times are secret.
    W.auras.player = {
      { name = "Arcane Intellect", icon = 135932, applications = W.secret(3), duration = W.secret(1800), expirationTime = W.secret(W.now + 45), isHelpful = true, auraInstanceID = 101 },
      { name = "Trueshot Aura", icon = 132329, applications = W.secret(0), duration = W.secret(0), expirationTime = W.secret(0), isHelpful = true, auraInstanceID = 102 },
      { name = "Curse of Agony", icon = 136139, applications = W.secret(0), duration = W.secret(24), expirationTime = W.secret(W.now + 600), isHelpful = false, dispelName = W.secret("Curse"), auraInstanceID = 103 },
    }
    buffs:UpdateAllAuras()
    debuffs:UpdateAllAuras()
    local b = buffs.groups.auras.buttons[1]
    t.ok(b and b:IsShown(), "a buff button")
    t.eq(b:GetWidth(), 24, "buff size")
    t.eq(#b.waiBorder.edges, 4, "1px border")
    t.eq(b.cancel, "RightButtonUp", "right-click cancels (secure, native)")
    t.ok(b.clicks, "buffs take clicks")
    t.eq(b.iconTex:GetTexture(), 135932, "icon set by the client")
    t.eq(b.countFs:GetText(), "3", "stacks shown")
    t.eq(b.durationFs:GetText(), "45s", "time left under the icon")
    t.ok(b.durationOpts and b.durationOpts.binding, "time left via a duration binding")
    t.ok(b.durationOpts.textFormatter and b.durationOpts.textFormatter.points, "with our formatter")
    t.eq(select(2, b.durationFs:GetPoint(1)), b, "timer anchored to the icon")
    t.eq(buffs.groups.auras.buttons[2].durationFs:GetText(), "", "permanent buffs have no timer")
    t.ok(#W.texts("^45s$") == 1, "timer visible")
    t.eq(b.cd:GetObjectType(), "Cooldown", "cooldown swirl handed to the button")

    local d = debuffs.groups.auras.buttons[1]
    t.eq(d:GetWidth(), 24, "debuff size, matching the buffs")
    t.eq(d.cancel, nil, "debuffs can't be cancelled")
    t.eq(#d.dispel, 4, "border edges take the dispel colour")
    t.eq(d.dispel[1][2].style, Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset, "border kept, only recoloured")
    t.ok(d.dispel[1][2].customDispelColorCurve, "dispel colour curve")
    t.eq(d.durationFs:GetText(), "10m", "debuff time left")

    -- Options rebuild the container (buttons snapshot their style)
    local count = #W.containers
    t.ok(E.set("auras.buffs.size", 40), "set size")
    t.ok(#W.containers == count + 1 and M.containers.buffs ~= buffs, "new container")
    t.ok(not buffs.enabled, "old container off")
    t.eq(_G.WaiBuffs:GetWidth(), 10 * 40 + 9 * 4, "holder resized")
    M.containers.buffs:UpdateAllAuras()
    t.eq(M.containers.buffs.groups.auras.buttons[1]:GetWidth(), 40, "bigger icons")
    t.ok(E.set("auras.debuffs.sort", "name"), "sort by name")
    t.eq(M.containers.debuffs.groups.auras.opts.sortMethod, AuraContainerSortMethod.Name, "name sort")
    t.ok(E.set("auras.debuffs.reverse", true), "reverse")
    t.eq(M.containers.debuffs.groups.auras.opts.sortDirection, AuraContainerSortDirection.Reverse, "reversed")
    t.ok(E.set("auras.buffs.grow", "RIGHT"), "grow right")
    t.eq(M.containers.buffs.flow.anchor, "BOTTOMLEFT", "starts bottom left")
    E.set("auras.buffs.grow", "LEFT")
    t.ok(not E.set("auras.buffs.sort", "random"), "unknown sort refused")
    t.ok(not E.set("auras.buffs.rows", 99), "too many rows refused")
    local before = M.containers.buffs
    t.ok(E.set("auras.buffs.size", 40), "same value")
    t.eq(M.containers.buffs, before, "unchanged options keep the container")

    -- Turning off right-click cancelling waits for combat to end
    W.combat(true)
    before = M.containers.buffs
    t.ok(E.set("auras.cancel", false), "cancel off")
    t.eq(M.containers.buffs, before, "not rebuilt in combat")
    W.combat(false)
    t.ok(M.containers.buffs ~= before, "rebuilt after combat")
    M.containers.buffs:UpdateAllAuras()
    local nb = M.containers.buffs.groups.auras.buttons[1]
    t.eq(nb.cancel, nil, "no cancel binding")
    t.ok(not nb.clicks, "clicks off")
    E.set("auras.cancel", true)

    -- Timers off: no text under the icons
    t.ok(E.set("auras.timers", false), "timers off")
    M.containers.buffs:UpdateAllAuras()
    t.eq(M.containers.buffs.groups.auras.buttons[1].durationFs, nil, "no timer text")
    E.resetProfile("auras")

    -- Options page
    E.options("auras")
    t.ok(#W.texts("Right%-click cancels a buff") == 1, "options page")
    _G.WaiSettings:Hide()
  end,
}
