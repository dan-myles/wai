-- Nameplates: plate lifecycle and pooling, Blizzard's plate hidden, secret-safe health and colours,
-- target and mouseover, cast bars, debuffs, options, name-only friends, style filters, CVars.
--
-- C_NamePlate and the plates themselves are stubbed before login (stubs). The newer client APIs
-- this suite asserts on (curves, duration objects, *FromBoolean, string formatters) are installed
-- only while it runs and put back after, so other suites see the shared stub unchanged.
return {
  stubs = function(W)
    W.plates = {} -- unit token -> Blizzard plate
    W.simplified = {}
    _G.C_NamePlate = {
      GetNamePlateForUnit = function(unit)
        local data = W.units[unit]
        if not data then return nil end
        for token, plate in pairs(W.plates) do
          if W.units[token] == data then return plate end
        end
      end,
      GetNamePlates = function()
        local out = {}
        for _, plate in pairs(W.plates) do out[#out + 1] = plate end
        return out
      end,
      SetNamePlateSize = function(w, h) W.plateSize = { w, h } end,
    }
    _G.C_NamePlateManager = { SetNamePlateSimplified = function(unit, on) W.simplified[unit] = on end }
    -- The aura container (stubbed by the auras suite) learns the client's filter tokens: PLAYER is
    -- the caster, CROWD_CONTROL and BIG_DEFENSIVE come from flags on the test aura, and candidate
    -- filters narrow by source. It fills buttons from secret fields our Lua never sees.
    local base = W.templates.CustomAuraContainerTemplate
    local function passes(a, filter, cand)
      local helpful = a.isHelpful ~= false
      if filter:find("HELPFUL") and not helpful then return false end
      if filter:find("HARMFUL") and helpful then return false end
      if filter:find("PLAYER") and a.sourceUnit ~= "player" then return false end
      if filter:find("CROWD_CONTROL") and not a.cc then return false end
      if filter:find("BIG_DEFENSIVE") and not a.defensive then return false end
      if cand and cand.isFromPlayerOrPlayerPet == false and a.sourceUnit == "player" then return false end
      return true
    end
    W.templates.CustomAuraContainerTemplate = function(c)
      base(c)
      local parent = c:GetParent()
      if not (parent and parent.plate) then return end
      c.UpdateAllAuras = function(self)
        for _, g in pairs(self.groups) do
          local n = 0
          for _, a in ipairs(W.auras[self.unit] or {}) do
            if n < g.opts.maxFrameCount and passes(a, g.filter, g.opts.candidateFilters) then
              n = n + 1
              local b = g.buttons[n]
              if not b then
                b = W.new("Button", self)
                b.dispel = {}
                b.SetIcon = function(btn, tex) btn.iconTex = tex end
                b.SetDurationCooldown = function(btn, cd) btn.cd = cd end
                b.SetApplicationCount = function(btn, fs) btn.countFs = fs end
                b.SetMouseClickEnabled = function() end
                b.SetMouseMotionEnabled = function() end
                b.AddDispelTypeTexture = function(btn, tex, opts) btn.dispel[#btn.dispel + 1] = { tex, opts } end
                g.opts.initializeFrame(b)
                g.buttons[n] = b
              end
              if b.iconTex then b.iconTex:SetTexture(a.icon) end
              local stacks = W.reveal(a.applications) or 0
              if b.countFs then b.countFs:SetText(stacks > 1 and tostring(stacks) or "") end
              b:Show()
            end
          end
          for i = n + 1, #g.buttons do g.buttons[i]:Hide() end
        end
      end
    end
    -- The player's own nameplate CVars before wai touches them.
    W.cvars = W.cvars or {}
    for k, v in pairs({
      nameplateShowEnemyMinions = "1", nameplateShowEnemyPets = "1", nameplateShowFriendlyPlayers = "0",
      nameplateShowFriendlyNPCs = "0", nameplateShowFriendlyMinions = "1", nameplateShowFriendlyPets = "1",
      nameplateMotion = "0", nameplateShowFriends = "0",
      -- The game's floating names, all on.
      UnitNameOwn = "1", UnitNameFocused = "1", UnitNameFriendlyPetName = "1", UnitNameFriendlyGuardianName = "1", UnitNameFriendlyTotemName = "1",
      UnitNameFriendlyPlayerName = "1", UnitNameNPC = "1",
    }) do
      if W.cvars[k] == nil then W.cvars[k] = v end
    end
  end,

  run = function(t)
    local W, E = t.W, t.E
    local M = E.modules.plates
    local C = E.C
    t.ok(M and M.running, "plates module running")

    local saved = {}
    local function stub(tbl, key, value)
      saved[#saved + 1] = { tbl, key, rawget(tbl, key) }
      rawset(tbl, key, value)
    end
    local reveal = W.reveal
    local function near(a, b) return math.abs(reveal(a) - b) < 0.002 end
    local function same(rgb, c, msg)
      t.ok(rgb and near(rgb[1], c[1]) and near(rgb[2], c[2]) and near(rgb[3], c[3]),
        (msg or "colour") .. (rgb and (": got %.3f %.3f %.3f"):format(reveal(rgb[1]), reveal(rgb[2]), reveal(rgb[3])) or ": none"))
    end

    -- Client APIs ----------------------------------------------------------------------------------
    stub(Enum, "StatusBarInterpolation", { Immediate = 0, ExponentialEaseOut = 1 })
    stub(Enum, "StatusBarTimerDirection", { ElapsedTime = 0, RemainingTime = 1 })
    stub(Enum, "LuaCurveType", { Linear = 0, Step = 1 })
    stub(Enum, "TooltipDataLineType", { QuestObjective = 8, QuestTitle = 17 })
    stub(_G, "CurveConstants", { ScaleTo100 = { scaleTo100 = true } })
    -- Colour curves evaluate like the client's step curves; results come back with secret parts.
    stub(_G, "C_CurveUtil", {
      CreateColorCurve = function()
        local k = { points = {} }
        function k:SetType(kind) self.kind = kind end
        function k:AddPoint(x, c)
          table.insert(self.points, { x, c })
          table.sort(self.points, function(a, b) return a[1] < b[1] end)
        end
        function k:Evaluate(x)
          local out
          for _, p in ipairs(self.points) do if p[1] <= x then out = p[2] end end
          return out or (self.points[1] and self.points[1][2])
        end
        return k
      end,
    })
    local basePercent = UnitHealthPercent
    stub(_G, "UnitHealthPercent", function(u, usePrediction, curve)
      local pct = basePercent(u, usePrediction)
      if type(curve) == "table" and curve.Evaluate then
        local c = curve:Evaluate(reveal(pct) / 100)
        return { GetRGBA = function() return W.secret(c.r), W.secret(c.g), W.secret(c.b), W.secret(c.a or 1) end }
      end
      return pct
    end)
    W.bindings = {}
    stub(_G, "C_StringUtil", {
      RoundToNearestString = function(v) return W.secret(tostring(math.floor(reveal(v) + 0.5))) end,
      WrapString = function(s, pre, post) return W.secret(pre .. reveal(s) .. post) end,
      CreateNumericRuleFormatter = function() return { SetBreakpoints = function(self, bp) self.bp = bp end } end,
    })
    stub(_G, "C_DurationUtil", {
      CreateDurationTextBinding = function()
        local b = {}
        function b:SetFontString(fs) self.fs = fs end
        function b:SetFormatter(f) self.formatter = f end
        function b:SetDuration(d) self.duration = d; self.fs:SetText("1.9") end
        function b:SetUpdateInterval(s) self.interval = s end
        function b:SetEnabled(on) self.enabled = on end
        W.bindings[#W.bindings + 1] = b
        return b
      end,
    })
    stub(_G, "UnitCastingDuration", function(u) if W.units[u] and W.units[u].cast then return { unit = u, kind = "cast" } end end)
    stub(_G, "UnitChannelDuration", function(u) if W.units[u] and W.units[u].channel then return { unit = u, kind = "channel" } end end)
    stub(_G, "GetCreatureDifficultyColor", function() return { r = 1, g = 0.82, b = 0 } end)
    stub(_G, "C_ClassColor", {
      GetClassColor = function(class)
        local c = RAID_CLASS_COLORS[reveal(class)]
        return { GetRGB = function() return W.secret(c.r), W.secret(c.g), W.secret(c.b) end }
      end,
    })
    W.tooltips = {}
    stub(_G, "C_TooltipInfo", { GetUnit = function(u) return W.tooltips[u] end })
    stub(W.Obj, "SetAlphaFromBoolean", function(self, b, yes, no) self.alpha = reveal(b) and (yes or 1) or (no or 0); self.fromBoolean = true end)
    stub(W.Obj, "SetVertexColorFromBoolean", function(self, b, yes, no)
      local c = reveal(b) and yes or no
      self.color = { c.r, c.g, c.b, c.a }
      self.fromBoolean = true
    end)
    stub(W.Obj, "SetTimerDuration", function(self, d, mode, dir) self.timer = { d = d, mode = mode, dir = dir } end)
    stub(W.Obj, "SetCooldownFromDurationObject", function(self, d) self.durationObject = d end)
    stub(W.units, "target", nil)
    stub(W.units, "mouseover", nil)

    -- Units on plates
    for token, data in pairs({
      nameplate1 = { name = "Thistlefur Avenger", level = 35, classification = "elite", health = 1148, maxHealth = 2800, guid = "Creature-0-4170-1-12-3925-0000ABCD", reaction = 2, canAttack = true },
      nameplate2 = { name = "Thistlefur Shaman", level = 34, health = 900, maxHealth = 900, guid = "Creature-0-4170-1-12-3924-0000ABCE", reaction = 2, canAttack = true },
      nameplate3 = { name = "Aelindra", level = 30, class = "PALADIN", className = "Paladin", player = true, reaction = 5, health = 100, maxHealth = 100, guid = "Player-1-0002" },
      nameplate4 = { name = "Grimtusk", level = 33, class = "MAGE", className = "Mage", player = true, reaction = 2, canAttack = true, health = 50, maxHealth = 100, guid = "Player-1-0003" },
      nameplate5 = W.units.player,
      nameplate6 = { name = "Foulweald Totemic", level = 25, classification = "rare", health = 10, maxHealth = 10, guid = "Creature-0-4170-1-12-3750-0000ABCF", reaction = 4, canAttack = true },
      nameplate7 = { name = "Unseen", level = 40, health = 30, maxHealth = 60, guid = "Creature-0-1-1-1-1-1", reaction = 2, canAttack = true },
    }) do stub(W.units, token, data) end

    local count = 0
    local function newPlate(protected)
      count = count + 1
      local plate = CreateFrame("Frame", "WaiTestNamePlate" .. count, WorldFrame)
      plate.UnitFrame = CreateFrame("Frame", nil, plate, protected and "SecureFrameTemplate" or nil)
      plate.UnitFrame:SetPoint("CENTER")
      plate:SetFrameStrata("BACKGROUND")
      plate.CanChangeHitTestPoints = function() return true end
      plate.ClearAllHitTestPoints = function(self) self.hitFrame = nil end
      plate.SetAllHitTestPoints = function(self, f) self.hitFrame = f end
      W.fire("NAME_PLATE_CREATED", plate)
      return plate
    end
    local function add(token, plate)
      W.plates[token] = plate
      plate.namePlateUnitToken = token
      W.fire("NAME_PLATE_UNIT_ADDED", token)
    end
    local function remove(token)
      W.fire("NAME_PLATE_UNIT_REMOVED", token)
      W.plates[token] = nil
    end
    local function shown(c)
      local n = 0
      for _, g in pairs(c.groups) do
        for _, b in ipairs(g.buttons) do if b:IsShown() then n = n + 1 end end
      end
      return n
    end

    local tests = function()
      local db = M.db

      -- Creation and pooling ----------------------------------------------------------------------
      local before = #M.frames
      local p1 = newPlate()
      local f1 = M.built[p1]
      t.eq(#M.frames, before + 1, "one frame per Blizzard plate")
      t.ok(f1 and f1:GetParent() == p1, "built on the Blizzard plate")
      t.ok(not f1:IsShown(), "hidden until it has a unit")
      W.fire("NAME_PLATE_CREATED", p1)
      t.eq(#M.frames, before + 1, "a plate is only built once")

      -- Adding a unit
      add("nameplate1", p1)
      t.eq(f1.unit, "nameplate1", "plate took the unit")
      t.eq(M.units.nameplate1, f1, "unit maps to the plate")
      t.ok(f1:IsShown(), "shown with a unit")
      t.ok(not p1.UnitFrame:IsShown(), "Blizzard's unit frame hidden")
      p1.UnitFrame:Show()
      t.ok(not p1.UnitFrame:IsShown(), "re-hidden when Blizzard shows it again")
      t.eq(W.simplified.nameplate1, false, "plate not simplified")
      t.eq(p1.hitFrame, f1.hit, "hit-test area is ours")
      t.ok(not f1:IsEventRegistered("UNIT_AURA"), "plates have no aura handler")
      t.ok(f1.unitEvents and f1.unitEvents.UNIT_HEALTH and f1.unitEvents.UNIT_HEALTH[1] == "nameplate1", "unit events registered for its unit")

      -- Health and text, all from secret values
      t.ok(W.secret ~= nil and reveal(f1.health.value) == 1148, "health value passed through")
      t.eq(reveal(f1.health.max), 2800, "max health passed through")
      t.eq(reveal(f1.hp.text), "41%", "health percent from the client's formatter")
      same(f1.health.barColor, db.colors.hostile, "hostile NPC is red")
      t.eq(f1.label.text, "Thistlefur Avenger", "name")
      t.ok(#W.texts("^Thistlefur Avenger$") == 1, "name visible")
      t.ok(f1.badge.text:find("35") and not f1.badge.text:find("%+"), "level alone, no +: " .. f1.badge.text)
      t.ok(f1.mark:IsShown(), "elite marked with art")
      same(f1.mark.color, C.gold, "a gold marker (diamond where the client has no dragon atlas)")
      t.ok(math.abs((f1.mark.rotation or 0) - math.pi / 4) < 1e-6, "turned into a diamond")
      t.eq(select(2, f1.badge:GetPoint(1)), f1.mark, "level right of the marker")
      W.units.nameplate1.health = 700
      W.fire("UNIT_HEALTH", "nameplate1")
      t.eq(reveal(f1.health.value), 700, "health updates on UNIT_HEALTH")
      t.eq(reveal(f1.hp.text), "25%", "percent follows")
      local healths, health = 0, f1.Health
      f1.Health = function(...) healths = healths + 1; return health(...) end
      W.fire("UNIT_HEALTH", "nameplate2")
      t.eq(healths, 0, "other units' events ignored")
      f1.Health = health
      W.units.nameplate1.health = 1148
      W.fire("UNIT_HEALTH", "nameplate1")

      -- A protected Blizzard frame is moved out of the way instead
      local p2 = newPlate(true)
      add("nameplate2", p2)
      local f2 = M.built[p2]
      t.eq(p2.UnitFrame:GetParent(), nil, "protected unit frame unparented")
      t.eq(p2.UnitFrame:GetNumPoints(), 0, "protected unit frame unanchored")
      t.eq(p2.UnitFrame:GetAlpha(), 0, "protected unit frame transparent")

      -- Rare, neutral
      local p6 = newPlate()
      add("nameplate6", p6)
      local f6 = M.built[p6]
      t.ok(not f6.badge.text:find("R"), "no R: " .. f6.badge.text)
      t.ok(f6.mark:IsShown(), "rare marked")
      same(f6.mark.color, E.T.hex("C7CDD6"), "silver for rares")
      stub(_G, "C_Texture", { GetAtlasInfo = function(name) return name:find("^nameplates%-icon") and {} or nil end })
      W.fire("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
      t.eq(f1.mark.atlas, "nameplates-icon-elite-gold", "the client's gold dragon when it has one")
      t.eq(f1.mark.rotation, 0, "upright")
      t.eq(f1.mark.color[1], 1, "untinted")
      W.units.nameplate1.level = -1
      W.fire("UNIT_LEVEL", "nameplate1")
      t.ok(f1.mark:IsShown() and not f1.badge:IsShown(), "a skull instead of ??")
      W.units.nameplate1.level = 35
      W.fire("UNIT_LEVEL", "nameplate1")
      same(f6.health.barColor, db.colors.neutral, "neutral NPC is yellow")

      -- Target --------------------------------------------------------------------------------------
      W.units.target = W.units.nameplate2
      W.fire("PLAYER_TARGET_CHANGED")
      t.ok(f2.isTarget and not f1.isTarget, "target found by plate")
      t.ok(f2.glow:IsShown(), "target glows")
      t.ok(not f1.glow:IsShown(), "others don't")
      t.ok(math.abs(f2:GetScale() - db.scale * db.targetScale) < 1e-6, "target is larger")
      t.eq(f2:GetAlpha(), 1, "target at full alpha")
      t.eq(f1:GetAlpha(), db.alpha, "others fade")
      same(f2.health.border.edges[1].color, C.goldSoft, "gold border on the target")
      same(f2.label.textColor, C.gold, "target name in gold")
      t.eq(reveal(f2.hp.text), "100%", "target keeps its percent")
      t.ok(f2.hv:IsShown(), "and shows its value"); t.eq(tostring(reveal(f2.hv.text)), "900", "its health value left of it")
      t.ok(not f1.hv:IsShown(), "others no value")
      t.eq(select(2, f2.label:GetPoint(2)), f2.hv, "the name runs up to the value, not a fixed reserve")
      t.eq(select(2, f1.label:GetPoint(2)), f1.hp, "or up to the percent")
      t.eq(reveal(f1.hp.text), "41%", "others just the percent")
      t.eq(f2:GetFrameStrata(), "LOW", "target drawn a stratum above the plates")
      t.eq(f1:GetFrameStrata(), "BACKGROUND", "others stay")
      t.ok(not f2.arrowL:IsShown(), "arrows off by default")
      t.ok(E.set("plates.target.arrows", true), "arrows on")
      t.ok(f2.arrowL:IsShown() and f2.arrowR:IsShown(), "target arrows")
      t.ok(not f1.arrowL:IsShown(), "no arrows on others")
      W.units.target = W.units.nameplate1
      W.fire("PLAYER_TARGET_CHANGED")
      t.ok(f1.isTarget and not f2.isTarget, "target switched")
      t.ok(f1.glow:IsShown() and not f2.glow:IsShown(), "glow moved")
      t.eq(f2:GetAlpha(), db.alpha, "old target fades")
      t.eq(f2:GetScale(), db.scale, "old target back to size")
      W.units.target = nil
      W.fire("PLAYER_TARGET_CHANGED")
      t.eq(f2:GetFrameStrata(), "BACKGROUND", "back down")
      t.ok(not f1.glow:IsShown(), "no glow without a target")
      t.eq(reveal(f2.hp.text), "100%", "percent only once it isn't the target")

      -- Focus
      W.units.focus = W.units.nameplate1
      W.fire("PLAYER_FOCUS_CHANGED")
      same(f1.health.border.edges[1].color, E.T.hex("8FB8FF"), "focus in pale blue")
      W.units.focus = nil
      W.fire("PLAYER_FOCUS_CHANGED")
      same(f1.health.border.edges[1].color, M.BORDER, "focus cleared")

      -- Cast target
      W.units.nameplate1target = W.units.player
      W.units.nameplate1.cast = { name = "Fireball" }
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      t.ok(f1.cast.target:IsShown() and f1.cast.target.text == "YOU", "aimed at you")
      W.units.nameplate1target = W.units.nameplate3
      W.fire("UNIT_TARGET", "nameplate1")
      t.eq(f1.cast.target.text, "Aelindra", "switched to a friend mid-cast")
      local pal = RAID_CLASS_COLORS.PALADIN
      same(f1.cast.target.textColor, { pal.r, pal.g, pal.b }, "in class colour")
      W.units.nameplate1.cast = nil
      W.fire("UNIT_SPELLCAST_STOP", "nameplate1")
      t.ok(not f1.cast.target:IsShown(), "gone with the cast")
      W.units.nameplate1target = nil
      t.eq(f1:GetAlpha(), 1, "full alpha without a target")
      t.eq(f2:GetAlpha(), 1, "full alpha without a target (2)")
      E.set("plates.target.arrows", false)

      -- Mouseover
      W.units.mouseover = W.units.nameplate1
      W.fire("UPDATE_MOUSEOVER_UNIT")
      t.ok(f1.isMouse and f1.wash:IsShown(), "mouseover lit")
      t.ok(M.watch.scripts.OnUpdate ~= nil, "watcher runs while lit")
      W.units.mouseover = nil
      W.tick(0.15)
      t.ok(not f1.isMouse and not f1.wash:IsShown(), "mouseover cleared")
      t.ok(M.watch.scripts.OnUpdate == nil, "watcher stops")

      -- Colours ---------------------------------------------------------------------------------------
      t.ok(E.set("plates.threat.mode", "tank"), "tank threat")
      stub(_G, "UnitThreatSituation", function() return 0 end)
      W.fire("UNIT_THREAT_LIST_UPDATE", "nameplate6")
      same(f6.health.barColor, db.colors.threatBad, "tank without aggro")
      stub(_G, "UnitThreatSituation", function() return 3 end)
      W.fire("UNIT_THREAT_SITUATION_UPDATE", "player")
      same(f6.health.barColor, db.colors.threatGood, "tank with aggro")
      stub(_G, "UnitThreatSituation", function() return W.secret(3) end)
      W.fire("UNIT_THREAT_LIST_UPDATE", "nameplate6")
      same(f6.health.barColor, db.colors.neutral, "secret threat falls back to reaction")
      E.set("plates.threat.mode", "dps")
      stub(_G, "UnitThreatSituation", function() return 3 end)
      W.fire("UNIT_THREAT_LIST_UPDATE", "nameplate6")
      same(f6.health.barColor, db.colors.threatBad, "dps with aggro")
      E.set("plates.threat.mode", "off")
      same(f6.health.barColor, db.colors.neutral, "threat off")

      W.units.nameplate1.tapped = true
      W.fire("UNIT_FLAGS", "nameplate1")
      same(f1.health.barColor, db.colors.tapped, "tapped is grey")
      W.units.nameplate1.tapped = nil
      W.fire("UNIT_FLAGS", "nameplate1")

      local p4 = newPlate()
      add("nameplate4", p4)
      local f4 = M.built[p4]
      local mage = RAID_CLASS_COLORS.MAGE
      same(f4.health.barColor, { mage.r, mage.g, mage.b }, "enemy player in class colour")
      t.ok(not f4.nameOnly, "enemy players get full plates")
      t.ok(f4.mark:IsShown() and f4.mark.texture == "Interface\\WorldStateFrame\\Icons-Classes", "class icon on an enemy player")

      -- Pets and totems: smaller, no level
      stub(W.units, "nameplate9", { name = "Searing Totem", level = 30, health = 5, maxHealth = 5, reaction = 2, canAttack = true, controlled = true, guid = "Creature-0-1-1-1-2523-1" })
      stub(_G, "UnitPlayerControlled", function(u) return W.units[u] ~= nil and W.units[u].controlled == true end)
      local p9 = newPlate()
      add("nameplate9", p9)
      local f9 = M.built[p9]
      t.ok(f9.minion, "a minion")
      t.ok(math.abs(f9:GetScale() - db.scale * db.minionScale) < 1e-6, "drawn smaller")
      t.ok(not f9.badge:IsShown(), "no level on a totem")
      remove("nameplate9")
      local baseClass = UnitClass
      stub(_G, "UnitClass", function(u)
        if u == "nameplate4" then return W.secret("Mage"), W.secret("MAGE") end
        return baseClass(u)
      end)
      W.fire("UNIT_FACTION", "nameplate4")
      same(f4.health.barColor, { mage.r, mage.g, mage.b }, "secret class token coloured through C_ClassColor")

      -- Friendly name-only -------------------------------------------------------------------------
      local p3 = newPlate()
      add("nameplate3", p3)
      local f3 = M.built[p3]
      local paladin = RAID_CLASS_COLORS.PALADIN
      t.ok(f3.nameOnly, "friendly player is name-only")
      t.ok(not f3.health:IsShown(), "no health bar")
      t.ok(not f3.badge:IsShown(), "no level")
      t.ok(f3.label:IsVisible() and f3.label.text == "Aelindra", "name shown")
      same(f3.label.textColor, { paladin.r, paladin.g, paladin.b }, "class-coloured name")
      W.units.nameplate3.cast = { name = "Holy Light" }
      W.fire("UNIT_SPELLCAST_START", "nameplate3")
      t.ok(not f3.cast:IsShown(), "no cast bar in name-only mode")
      W.units.nameplate3.cast = nil
      t.ok(E.set("plates.friendly.players", false), "full plates for friends")
      t.ok(not f3.nameOnly and f3.health:IsShown(), "friendly player has a bar again")
      same(f3.health.barColor, { paladin.r, paladin.g, paladin.b }, "friendly player in class colour")
      E.set("plates.friendly.players", true)
      t.ok(f3.nameOnly, "back to name-only")

      -- Cast bar -----------------------------------------------------------------------------------
      local cb = f1.cast
      W.units.nameplate1.cast = { name = "Fireball", duration = 2000, spellID = 133 }
      W.fire("UNIT_SPELLCAST_START", "nameplate1", "cast-1", 133)
      t.ok(cb:IsShown(), "cast bar shown")
      t.eq(cb.spell.text, "Fireball", "spell name")
      t.ok(cb.icon:IsVisible(), "spell icon shown")
      t.eq(cb.icon.tex.texture, 136243, "spell icon texture")
      t.ok(cb.timer and cb.timer.d.kind == "cast", "fill driven by the duration object")
      t.eq(cb.timer.dir, Enum.StatusBarTimerDirection.ElapsedTime, "casts fill up")
      local binding = W.bindings[#W.bindings]
      t.ok(binding and binding.fs == cb.time and binding.enabled, "time bound to the duration")
      t.eq(cb.time.text, "1.9", "time text from the binding")
      t.eq(cb.lock:GetAlpha(), 0, "interruptible: no grey")
      t.eq(cb.shield:GetAlpha(), 0, "interruptible: no shield")
      same(cb.barColor, db.colors.cast, "interruptible cast colour")

      W.fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
      t.eq(cb.lock:GetAlpha(), 1, "became uninterruptible")
      W.fire("UNIT_SPELLCAST_INTERRUPTIBLE", "nameplate1")
      t.eq(cb.lock:GetAlpha(), 0, "interruptible again")

      local baseCast = UnitCastingInfo
      stub(_G, "UnitCastingInfo", function(u)
        local r = { baseCast(u) }
        if r[1] and W.units[u].cast.secretShield then r[8] = W.secret(true) end
        return unpack(r, 1, 9)
      end)
      W.units.nameplate1.cast.secretShield = true
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      t.ok(cb.lock.fromBoolean and cb.lock:GetAlpha() == 1, "secret notInterruptible drives the grey")
      t.ok(cb.shield.fromBoolean and cb.shield:GetAlpha() == 1, "and the shield")
      W.units.nameplate1.cast.secretShield = nil

      W.units.nameplate1.cast = nil
      W.fire("UNIT_SPELLCAST_STOP", "nameplate1")
      t.ok(not cb:IsShown(), "hidden on stop")
      t.eq(binding.enabled, false, "binding off")

      -- FAILED for a second cast keeps the live one
      W.units.nameplate1.cast = { name = "Fireball" }
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      W.fire("UNIT_SPELLCAST_FAILED", "nameplate1")
      t.ok(cb:IsShown(), "a failed second cast doesn't hide the live one")

      -- Interrupted
      W.fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
      t.ok(cb:IsShown(), "interrupted stays up")
      t.eq(cb.spell.text, "Interrupted", "says so")
      same(cb.barColor, E.T.hex("D8433F"), "red")
      t.ok(cb.fade.playing, "flash")
      W.units.nameplate1.cast = nil
      W.fire("UNIT_SPELLCAST_STOP", "nameplate1")
      t.ok(cb:IsShown(), "a stop after the interrupt doesn't cut it short")
      W.tick(1)
      t.ok(not cb:IsShown(), "gone after a moment")

      -- STOP then INTERRUPTED (either order happens)
      W.units.nameplate1.cast = { name = "Fireball" }
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      W.units.nameplate1.cast = nil
      W.fire("UNIT_SPELLCAST_STOP", "nameplate1")
      W.fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
      t.eq(cb.spell.text, "Interrupted", "interrupt right after stop still shows")
      W.tick(1)
      W.fire("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
      t.ok(not cb:IsShown(), "a stray interrupt with no cast shows nothing")

      -- Channels drain
      W.units.nameplate1.channel = { name = "Arcane Missiles" }
      W.fire("UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
      t.ok(cb:IsShown() and cb.timer.d.kind == "channel", "channel shown")
      t.eq(cb.timer.dir, Enum.StatusBarTimerDirection.RemainingTime, "channels drain")
      W.units.nameplate1.channel = nil
      W.fire("UNIT_SPELLCAST_CHANNEL_STOP", "nameplate1")
      t.ok(not cb:IsShown(), "channel stopped")

      -- Without duration objects, readable times tick the bar
      stub(_G, "UnitCastingDuration", nil)
      W.units.nameplate1.cast = { name = "Fireball", start = W.now * 1000, duration = 2000 }
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      t.ok(cb.scripts.OnUpdate ~= nil, "fallback ticker")
      W.tick(0.5)
      t.ok(math.abs(cb.value - 0.5) < 1e-6, "fallback fill")
      t.eq(cb.time.text, "1.5", "fallback time")
      W.units.nameplate1.cast = nil
      W.fire("UNIT_SPELLCAST_STOP", "nameplate1")
      t.ok(cb.scripts.OnUpdate == nil, "ticker stops with the cast")

      -- Important casts
      t.ok(E.set("plates.filters.casts", "Fireball, 9999"), "important cast list")
      W.units.nameplate1.cast = { name = "Fireball" }
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      same(cb.barColor, db.filters.castColor, "listed cast by name")
      E.set("plates.filters.casts", "")
      W.units.nameplate1.cast = { name = "Frostbolt", spellID = 9999 }
      stub(_G, "C_Spell", { IsSpellImportant = function(id) return W.secret(id == 9999) end })
      W.fire("UNIT_SPELLCAST_START", "nameplate1")
      same(cb:GetStatusBarTexture().color, db.filters.castColor, "Blizzard's secret important flag colours via FromBoolean")
      W.units.nameplate1.cast = nil
      W.fire("UNIT_SPELLCAST_STOP", "nameplate1")

      -- Auras: the client's own containers, never a Lua read ------------------------------------
      local reads = 0
      for _, k in ipairs({ "GetAuraDataByIndex", "GetUnitAuras", "GetAuraSlots", "GetAuraDataBySlot", "GetAuraDataByAuraInstanceID" }) do
        local fn = C_UnitAuras[k]
        stub(C_UnitAuras, k, function(...) reads = reads + 1; return fn(...) end)
      end
      t.ok(not f1:IsEventRegistered("UNIT_AURA"), "no UNIT_AURA handler: the container listens itself")
      local mine, major = f1.rows.debuffs, f1.rows.major
      t.ok(mine and major, "a debuff row and a CC/defensives row")
      t.eq(mine.unit, "nameplate1", "pointed at the plate's unit")
      t.ok(mine.enabled and mine:IsShown(), "enabled")
      t.eq(mine.groups.mine.filter, "HARMFUL|PLAYER", "only my debuffs")
      t.eq(major.groups.cc.filter, "HARMFUL|CROWD_CONTROL", "crowd control")
      t.eq(major.groups.cc.opts.candidateFilters.isFromPlayerOrPlayerPet, false, "others' CC (mine is in my row)")
      t.eq(major.groups.defensive.filter, "HELPFUL|BIG_DEFENSIVE", "big defensives")
      t.eq(select(2, major:GetPoint(1)), f1.health, "left of the bars")
      -- Every field the client would hide in combat is secret here.
      local S = W.secret
      W.auras.nameplate1 = {
        { name = "Serpent Sting", icon = 132204, isHelpful = false, sourceUnit = "player", auraInstanceID = 101, duration = S(15), expirationTime = S(W.now + 12), dispelName = S("Poison"), applications = S(0) },
        { name = "Sunder Armor", icon = 132363, isHelpful = false, sourceUnit = "party1", auraInstanceID = 102, duration = S(30), expirationTime = S(W.now + 20), applications = S(3) },
        { name = "Polymorph", icon = 136071, isHelpful = false, sourceUnit = "party2", auraInstanceID = 103, cc = true, duration = S(20), expirationTime = S(W.now + 9), applications = S(0) },
        { name = "Divine Shield", icon = 135896, isHelpful = true, sourceUnit = "nameplate1", auraInstanceID = 104, defensive = true, duration = S(12), expirationTime = S(W.now + 8), applications = S(0) },
        { name = "Bloodlust", icon = 136012, isHelpful = true, sourceUnit = "nameplate1", auraInstanceID = 105, dispelName = S("Magic"), applications = S(0) },
      }
      W.fire("UNIT_AURA", "nameplate1", { isFullUpdate = true })
      t.eq(reads, 0, "plates never read aura data (secret while tainted)")
      mine:UpdateAllAuras()
      major:UpdateAllAuras()
      local b = mine.groups.mine.buttons[1]
      t.eq(shown(mine), 1, "my sting only")
      t.eq(b.iconTex:GetTexture(), 132204, "the sting's icon, set by the client")
      t.ok(b:GetWidth() > b:GetHeight(), "debuff icons are a little wide")
      t.eq(b.cd:GetObjectType(), "Cooldown", "swipe and countdown on the client's cooldown")
      t.ok(not b:IsMouseEnabled(), "clicks go through to the plate")
      t.ok(b.dispel[1] and b.dispel[1][2].customDispelColorCurve, "border in the dispel type's colour, by the client")
      t.eq(major.groups.cc.buttons[1].iconTex:GetTexture(), 136071, "someone's sheep, large")
      t.eq(major.groups.cc.buttons[1]:GetWidth(), db.major.size, "major size")
      t.eq(major.groups.defensive.buttons[1].iconTex:GetTexture(), 135896, "bubble in the defensives group")
      same(major.groups.defensive.buttons[1].waiBorder.edges[1].color, C.gold, "defensives in gold")

      t.ok(E.set("plates.debuffs.onlyMine", false), "everyone's debuffs")
      local mine2 = f1.rows.debuffs
      t.ok(mine2 ~= mine and not mine.enabled, "a style change builds a fresh container, the old one stops")
      t.eq(mine2.groups.mine.filter, "HARMFUL", "every debuff")
      t.eq(f1.rows.major.groups.cc.opts.candidateFilters, nil, "all CC once my row shows everything")
      mine2:UpdateAllAuras()
      t.eq(mine2.groups.mine.buttons[2].countFs:GetText(), "3", "stacks from the client")
      t.ok(E.set("plates.debuffs.buffs", true), "enemy buffs")
      local g = f1.rows.debuffs.groups.buffs
      t.eq(g and g.filter, "HELPFUL", "buff group after the debuffs")
      t.eq(g.opts.layout.layoutIndex, 2, "after them")
      E.set("plates.debuffs.buffs", false)
      E.set("plates.debuffs.onlyMine", true)
      t.ok(E.set("plates.major.enabled", false), "CC row off")
      t.eq(f1.rows.major, nil, "gone")
      E.set("plates.major.enabled", true)
      t.eq(reads, 0, "still no reads")
      W.auras.nameplate1 = nil

      -- Options re-apply to plates on screen ----------------------------------------------------------
      t.ok(E.set("plates.width", 180), "width")
      t.eq(f1:GetWidth(), 180, "existing plate resized")
      t.eq(f2:GetWidth(), 180, "every plate resized")
      t.eq(W.plateSize[1], 180, "client plate size follows")
      t.ok(E.set("plates.health.height", 14), "height")
      t.eq(f1:GetHeight(), 14, "bar height")
      t.ok(E.set("plates.health.text", "none"), "no health text")
      t.ok(not f1.hp:IsShown(), "health text hidden")
      E.set("plates.health.text", "percent")
      t.ok(f1.hp:IsShown(), "health text back")
      t.ok(E.set("plates.alpha", 0.4), "alpha")
      W.units.target = W.units.nameplate2
      W.fire("PLAYER_TARGET_CHANGED")
      t.eq(f1:GetAlpha(), 0.4, "new alpha on non-targets")
      t.ok(not E.set("plates.alpha", 2), "out of range refused")
      W.units.target = nil
      W.fire("PLAYER_TARGET_CHANGED")
      -- (E.resetProfile would also re-run every other part of the UI, so values go back one by one.)
      E.set("plates.width", 140)
      E.set("plates.health.height", 10)
      E.set("plates.alpha", 0.6)
      t.eq(f1:GetWidth(), 140, "back to the default width")

      -- Style filters -------------------------------------------------------------------------------
      t.ok(E.set("plates.filters.units", "thistlefur avenger"), "highlight by name")
      t.ok(f1.match and not f2.match, "name matched, case-insensitively")
      t.ok(math.abs(f1:GetScale() - db.filters.scale) < 1e-6, "highlight scale")
      same(f1.health.border.edges[1].color, db.filters.color, "highlight border")
      local problems = E.applyLayout('plates.filters.units="3924"')
      t.eq(#problems, 0, "NPC ID list via the agent")
      t.ok(f2.match and not f1.match, "matched by NPC ID")
      E.set("plates.filters.units", "")
      t.ok(not f2.match and f2:GetScale() == db.scale, "cleared")

      t.ok(E.set("plates.filters.execute", 50), "execute range")
      same(f1.health.barColor, db.filters.executeColor, "41% is in execute range")
      same(f2.health.barColor, db.colors.hostile, "full health isn't")
      E.set("plates.filters.execute", 0)
      same(f1.health.barColor, db.colors.hostile, "execute off")

      -- Raid icon and quest marker ------------------------------------------------------------------
      W.units.nameplate1.mark = 8
      W.fire("RAID_TARGET_UPDATE")
      t.ok(f1.raid:IsShown() and f1.raid.index == 8, "skull shown")
      t.eq(select(2, f1.mark:GetPoint(1)), f1.raid, "elite marker right of the raid icon")
      t.eq(select(2, f1.badge:GetPoint(1)), f1.mark, "level after it")
      W.units.nameplate1.mark = nil
      W.fire("RAID_TARGET_UPDATE")
      t.ok(not f1.raid:IsShown(), "icon cleared")

      W.tooltips.nameplate1 = { lines = {
        { type = 17, leftText = "Thistlefur Avengers" },
        { type = 8, leftText = "Thistlefur Avenger slain: 3/8" },
      } }
      W.fire("QUEST_LOG_UPDATE")
      W.fire("QUEST_LOG_UPDATE")
      W.tick(0.6)
      t.ok(f1.quest:IsShown(), "quest mob marked")
      t.ok(not f2.quest:IsShown(), "others aren't")
      W.tooltips.nameplate1.lines[2].leftText = "Thistlefur Avenger slain: 8/8"
      W.fire("QUEST_LOG_UPDATE")
      W.tick(0.6)
      t.ok(not f1.quest:IsShown(), "done objectives don't count")
      W.tooltips.nameplate1 = nil

      -- A unit whose identity is all secret still gets a full plate, without errors
      for _, name in ipairs({ "UnitName", "UnitReaction", "UnitCanAttack", "UnitIsEnemy", "UnitIsFriend", "UnitIsPlayer",
        "UnitLevel", "UnitClassification", "UnitGUID", "GetRaidTargetIndex", "UnitIsTapDenied", "UnitIsUnit" }) do
        local base = _G[name]
        stub(_G, name, function(a, b, ...)
          if a == "nameplate7" or b == "nameplate7" then return W.secret("?") end
          return base(a, b, ...)
        end)
      end
      E.set("plates.filters.units", "Unseen, 1")
      local p7 = newPlate()
      add("nameplate7", p7)
      local f7 = M.built[p7]
      t.ok(f7:IsShown() and not f7.nameOnly, "secret unit gets a full plate")
      t.eq(reveal(f7.label.text), "?", "secret name passed straight to SetText")
      t.ok(not f7.badge:IsShown() and not f7.raid:IsShown(), "secret level and raid icon hidden")
      t.ok(not f7.match, "secret names and GUIDs never match a filter")
      same(f7.health.barColor, db.colors.hostile, "unreadable reaction reads as hostile")
      t.eq(reveal(f7.hp.text), "50%", "percent still shown")
      E.set("plates.filters.units", "")
      remove("nameplate7")

      -- Player's own plate, forbidden plates ---------------------------------------------------------
      local p5 = newPlate()
      add("nameplate5", p5)
      t.ok(not M.built[p5]:IsShown() and M.units.nameplate5 == nil, "personal plate is off")
      t.ok(not p5.UnitFrame:IsShown(), "and Blizzard's is hidden too")
      W.fire("FORBIDDEN_NAME_PLATE_UNIT_ADDED", "nameplate9")
      t.eq(M.units.nameplate9, nil, "forbidden plates ignored")

      -- Removal and reuse --------------------------------------------------------------------------
      local frames = #M.frames
      remove("nameplate1")
      t.ok(not f1:IsShown() and M.units.nameplate1 == nil, "removed")
      t.ok(not (W.events.UNIT_HEALTH and W.events.UNIT_HEALTH[f1]), "stopped listening")
      W.fire("UNIT_HEALTH", "nameplate1")
      add("nameplate6", p1)
      t.eq(M.built[p1], f1, "same frame reused for a new unit")
      t.eq(#M.frames, frames, "no new frame")
      t.eq(M.units.nameplate6, f1, "new unit on the reused frame")
      t.ok(not f6:IsShown(), "the token's old plate let go")
      t.eq(f1.label.text, "Foulweald Totemic", "reused frame shows the new unit")
      t.ok(not f1.raid:IsShown() and not f1.cast:IsShown(), "nothing left over from the old unit")
      for _, token in ipairs({ "nameplate2", "nameplate3", "nameplate4", "nameplate5", "nameplate6" }) do remove(token) end
      t.eq(next(M.units), nil, "all plates released")

      -- CVars ----------------------------------------------------------------------------------------
      t.eq(W.cvars.nameplateShowFriendlyNPCs, "1", "friendly NPC plates on by wai")
      t.eq(W.cvars.nameplateMotion, "1", "stacking on")
      -- No default floating names: yours, your pet's, friendly players' and NPCs' (wai's plates name them).
      t.eq(W.cvars.UnitNameOwn, "0", "own name off")
      t.eq(W.cvars.UnitNameFocused, "0", "no forced name over the target (a targeted pet, a corpse)")
      t.ok(E.set("plates.names.target", true), "target name option")
      t.eq(W.cvars.UnitNameFocused, "1", "target's name back")
      E.set("plates.names.target", false)
      t.eq(W.cvars.UnitNameFriendlyPetName, "0", "pet name off")
      t.eq(W.cvars.UnitNameFriendlyTotemName, "0", "totem names off")
      t.eq(W.cvars.UnitNameFriendlyPlayerName, "0", "friendly player names off")
      t.eq(W.cvars.UnitNameNPC, "0", "NPC names off")
      t.eq(W.cvars.nameplateShowFriends, "1", "friendly plates on, so wai's names show")
      t.eq(W.cvars.UnitNameFriendlyMinionName, nil, "a CVar this client lacks isn't created")
      t.ok(E.set("plates.names.pets", true), "pet names option")
      t.eq(W.cvars.UnitNameFriendlyPetName, "1", "pet names back on")
      E.set("plates.names.pets", false)
      t.ok(E.set("plates.cvars.friendlyNPCs", false), "no friendly NPC plates")
      t.eq(W.cvars.UnitNameNPC, "1", "then the game names NPCs")
      E.set("plates.cvars.friendlyNPCs", true)
      t.ok(E.set("plates.cvars.enemyPets", false), "enemy pets off")
      t.eq(W.cvars.nameplateShowEnemyPets, "0", "CVar set")
      t.ok(E.set("plates.cvars.manage", false), "hands off CVars")
      t.eq(W.cvars.nameplateShowEnemyPets, "1", "player's value back")
      t.eq(W.cvars.nameplateShowFriendlyNPCs, "0", "player's value back (2)")
      t.eq(W.cvars.nameplateMotion, "0", "player's value back (3)")
      t.eq(W.cvars.UnitNameOwn, "1", "own name back")
      t.eq(W.cvars.UnitNameFocused, "1", "target name back")
      t.eq(W.cvars.UnitNameNPC, "1", "NPC names back")
      t.eq(W.cvars.nameplateShowFriends, "0", "friendly plates switch back")
      t.eq(next(WaiDB.hud.global.plateCVars), nil, "nothing left to restore")
      E.set("plates.cvars.enemyPets", true)
      E.set("plates.cvars.manage", true)
      t.eq(W.cvars.nameplateShowFriendlyNPCs, "1", "managed again")
      t.eq(W.cvars.UnitNameFriendlyPetName, "0", "names managed again")

      -- What the agent reads
      local detail = E.describe("plates")
      t.ok(detail:find("plates.filters.units text"), "string option described")
      t.ok(detail:find("Only my debuffs"), "labels described")
    end

    local ok, err = xpcall(tests, debug.traceback)
    for i = #saved, 1, -1 do rawset(saved[i][1], saved[i][2], saved[i][3]) end
    W.plates = {}
    if not ok then error(err, 0) end
  end,
}
