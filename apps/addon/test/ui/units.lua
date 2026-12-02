-- Unit frames: every frame builds, Blizzard's go away, health/power/casts/auras stay secret-safe,
-- options and profiles re-apply, secure changes wait for combat, and the HUD ring builds either way.
-- Text without colour codes (the maximum in "4,210 / 4,800" is muted grey).
local function bare(s)
  if type(s) ~= "string" then return s end
  return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function commas(n)
  local s = tostring(math.floor(n))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

return {
  stubs = function(W)
    _G.MAX_BOSS_FRAMES = 5
    for i = 1, 5 do _G["Boss" .. i .. "TargetFrame"] = W.new("Frame", UIParent, "Boss" .. i .. "TargetFrame") end
    for _, n in ipairs({ "ComboFrame", "TargetofFocusFrame", "CompactPartyFrame" }) do
      _G[n] = _G[n] or W.new("Frame", UIParent, n)
    end
    _G.CompactRaidFrameManager_SetSetting = function(k, v) W.raidManager = { k, v } end
    -- The client's formatters take secrets and return secret strings that concatenate; the shared
    -- stub hands the secret back, so give secret inputs a realistic answer.
    local breakUp, abbreviate = BreakUpLargeNumbers, AbbreviateNumbers
    _G.BreakUpLargeNumbers = function(n) if issecretvalue(n) then return commas(W.reveal(n)) end return breakUp(n) end
    _G.AbbreviateNumbers = function(n)
      if not issecretvalue(n) then return abbreviate(n) end
      local v = W.reveal(n)
      return v >= 1000 and ("%.1fK"):format(v / 1000) or tostring(v)
    end
    _G.C_StringUtil = _G.C_StringUtil or {}
    C_StringUtil.RoundToNearestString = C_StringUtil.RoundToNearestString or function(v) return tostring(math.floor(W.reveal(v) + 0.5)) end
    _G.MANA = _G.MANA or "Mana"
    _G.UnitXP = _G.UnitXP or function() return 3000 end
    _G.UnitXPMax = _G.UnitXPMax or function() return 10000 end
    _G.GetXPExhaustion = _G.GetXPExhaustion or function() return nil end
    _G.GetMaxPlayerLevel = _G.GetMaxPlayerLevel or function() return 60 end
    _G.GetPetHappiness = _G.GetPetHappiness or function() return W.happiness or 3, 0, 0 end
    _G.SetPortraitTexture = _G.SetPortraitTexture or function(tex, unit) tex.portraitOf = unit end
    _G.SetRaidTargetIconTexture = _G.SetRaidTargetIconTexture or function(tex, i) tex.markIndex = i end
    _G.GetReadyCheckStatus = _G.GetReadyCheckStatus or function(u) return W.readyCheck and W.readyCheck[u] end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local M = E.modules.units
    t.ok(M.running, "units module running")
    local errors = #W.errors
    -- Other suites reshape the shared units; start from the concept's.
    local saved = { target = W.units.target, targettarget = W.units.targettarget, pet = W.units.pet, player = {} }
    local me = { name = "Sylvaeth", level = 34, class = "HUNTER", health = 4210, maxHealth = 4800, power = 3456, maxPower = 4800, powerType = 0, powerToken = "MANA", dead = false }
    for k, v in pairs(me) do saved.player[k] = W.units.player[k]; W.units.player[k] = v end
    W.units.target = { name = "Thistlefur Shaman", level = 35, classification = "elite", creatureType = "Humanoid", health = 1148, maxHealth = 2800, power = 900, maxPower = 1000, powerType = 0, powerToken = "MANA", guid = "Creature-0-1", reaction = 2, canAttack = true }
    W.units.targettarget = W.units.player
    W.units.pet = { name = "Shadowclaw", level = 33, health = 1300, maxHealth = 1500, power = 72, maxPower = 100, powerType = 2, powerToken = "FOCUS", guid = "Pet-0-1", reaction = 5 }
    W.fire("PLAYER_TARGET_CHANGED")
    W.fire("UNIT_PET", "player")

    -- Frames for every unit, secure and click-targeting --------------------------------------------
    local names = { "WaiUnitPlayer", "WaiUnitPet", "WaiUnitTarget", "WaiUnitTargetTarget", "WaiUnitFocus", "WaiUnitPartyPlayer" }
    for i = 1, 4 do names[#names + 1] = "WaiUnitParty" .. i end
    for i = 1, 40 do names[#names + 1] = "WaiUnitRaid" .. i end
    for i = 1, 5 do names[#names + 1] = "WaiUnitBoss" .. i end
    for _, n in ipairs(names) do
      local b = _G[n]
      t.ok(b, n .. " built")
      t.ok(b.template:find("SecureUnitButtonTemplate"), n .. " is a secure unit button")
      t.ok(b:GetAttribute("unit"), n .. " has a unit")
      t.eq(b:GetAttribute("*type1"), "target", n .. " left-click targets")
      t.eq(b:GetAttribute("*type2"), "togglemenu", n .. " right-click menu")
    end
    t.eq(WaiUnitRaid40:GetAttribute("unit"), "raid40", "raid40 unit")
    for _, n in ipairs({ "WaiUnitTarget", "WaiUnitFocus", "WaiUnitPet", "WaiUnitTargetTarget", "WaiUnitParty1", "WaiUnitRaid1", "WaiUnitBoss1" }) do
      t.ok(_G[n].unitWatch, n .. " shown by unit watch")
    end
    t.ok(not WaiUnitPartyPlayer.unitWatch and not WaiUnitPartyPlayer:IsShown(), "player isn't in the party list by default")
    t.eq(WaiUnitParty.drivers.visibility, "[group:raid] hide; [group:party] show; hide", "party hides in raids")
    t.eq(WaiUnitRaid.drivers.visibility, "[group:raid] show; hide", "raid grid only in raids")

    -- Blizzard's frames are gone --------------------------------------------------------------------
    for _, n in ipairs({ "PlayerFrame", "TargetFrame", "TargetFrameToT", "FocusFrame", "TargetofFocusFrame", "PetFrame", "ComboFrame",
      "PartyFrame", "PartyMemberFrame1", "PartyMemberFrame4", "CompactPartyFrame", "CompactRaidFrameContainer", "CompactRaidFrameManager",
      "CastingBarFrame", "PlayerCastingBarFrame", "Boss1TargetFrame", "Boss5TargetFrame" }) do
      t.eq(_G[n]:GetParent(), E.hidden, n .. " killed")
      t.ok(not _G[n]:IsShown(), n .. " hidden")
    end
    -- Blizzard's code re-parents and re-shows some of them (the pet frame on UNIT_PET, Edit Mode
    -- re-anchoring unit frames): they go straight back.
    for _, n in ipairs({ "PlayerFrame", "PetFrame", "TargetFrame", "FocusFrame", "TargetFrameToT", "PartyFrame", "CompactPartyFrame", "CompactRaidFrameContainer" }) do
      local f = _G[n]
      f:SetParent(UIParent)
      f:Show()
      t.eq(f:GetParent(), E.hidden, n .. " re-parented by Blizzard goes back")
      t.ok(not f:IsShown(), n .. " re-shown by Blizzard hides again")
      f:SetShown(true)
      t.ok(not f:IsShown(), n .. " SetShown(true) hides again")
    end
    t.ok(PetFrame.unitWatch == nil, "the pet frame's unit watch is off")
    t.eq(W.raidManager and W.raidManager[2], "0", "raid manager setting off")

    -- Movers --------------------------------------------------------------------------------------------
    for _, n in ipairs({ "Player", "Pet", "PlayerCastbar", "Target", "TargetCastbar", "TargetTarget", "Focus", "FocusCastbar", "Party", "Raid", "Boss" }) do
      t.ok(E.movers[n], "mover " .. n)
    end
    local CL = E.cluster
    t.eq(E.movers.Player:GetPoint(1), "BOTTOMRIGHT", "player's block right-aligned to the ring")
    t.eq(select(4, E.movers.Player:GetPoint(1)), -CL.side, "player's block flush with bar 1's inner edge")
    t.eq(select(4, E.movers.Pet:GetPoint(1)), CL.side, "pet's block mirrors it")
    t.eq(select(5, E.movers.Target:GetPoint(1)), -50, "target default y")
    t.eq(E.movers.PlayerCastbar.frame, M.playerCast, "player cast bar on its mover")

    -- Health and power with secrets -----------------------------------------------------------------------
    W.fire("UNIT_HEALTH", "player")
    W.fire("UNIT_HEALTH", "target")
    W.fire("UNIT_POWER_FREQUENT", "player", "MANA")
    W.fire("UNIT_MAXHEALTH", "target")
    local p, tg = M.player, M.target
    t.eq(bare(p.healthValue:GetText()), "4,210 / 4,800", "player health numbers")
    t.eq(p.healthPercent:GetText(), "88% health", "player health percent, labelled")
    t.eq(p.healthPercent.textColor[2], E.colors.health[2], "in the health arc's green")
    t.ok(issecretvalue(p.health:GetValue()), "player bar holds the secret")
    t.eq(bare(tg.healthValue:GetText()), "1,148 / 2,800", "target health inside the bar")
    t.eq(tg.healthPercent:GetText(), "41%", "target percent")
    t.ok(issecretvalue(tg.health:GetValue()) and issecretvalue(select(2, tg.health:GetMinMaxValues())), "target bar secret value and max")
    t.eq(bare(p.powerValue:GetText()), "3,456 / 4,800", "player power numbers by the pet")
    -- The ring's arcs are the bars: the blocks carry numbers, labelled in their arc's colour.
    t.ok(not p.health:IsShown() and not p.power:IsShown(), "no second health or power bar by default")
    t.eq(p.healthValue:GetPoint(1), "BOTTOMRIGHT", "health numbers right-aligned to the ring")
    t.eq(p.powerValue:GetPoint(1), "BOTTOMLEFT", "power numbers left-aligned to the ring")
    t.eq(p.powerValue.textColor[1], E.C.text[1], "power numbers in plain text")
    t.eq(p.powerPercent.textColor[3], E.colors.power.MANA[3], "their label in mana blue")
    t.eq(select(5, E.movers.Player:GetPoint(1)), CL.info, "player's block above bar 1")
    t.eq(select(5, E.movers.Pet:GetPoint(1)), CL.info, "pet's block mirrors it")
    t.eq(M.petBlock:GetHeight(), p:GetHeight(), "blocks the same height")
    t.eq(p.powerPercent:GetText(), "72% mana", "power percent with its name")
    E.set("units.player.bar", true)
    t.ok(p.health:IsShown() and p.power:IsShown(), "optional slim lines")
    E.set("units.player.bar", false)
    t.eq(p.nameText:GetText(), "Sylvaeth", "player name")
    t.eq(p.levelText:GetText(), "34", "player level")
    t.eq(tg.nameText:GetText(), "Thistlefur Shaman", "target name")
    t.ok(tg.classChip:IsShown() and tg.classChip.text:GetText() == "ELITE", "elite chip")
    t.ok(tg.sub:GetText():find("Level") and tg.sub:GetText():find("35") and tg.sub:GetText():find("Humanoid"), "target line: " .. tg.sub:GetText())
    t.ok(tg.sub:GetText():find("targeting you"), "target is on you")
    local r, g = tg.health:GetStatusBarColor()
    t.ok(r > 0.8 and g < 0.4, "hostile target is red")
    r, g = p.health:GetStatusBarColor()
    t.ok(math.abs(r - 0.67) < 0.01 and math.abs(g - 0.83) < 0.01, "player in hunter colour")
    t.eq(M.pet.nameText:GetText(), "Shadowclaw", "pet name")
    t.ok(M.pet.nameText:GetWidth() >= M.pet.nameText:GetStringWidth(), "the whole name fits")
    -- The pet's strip: mood ring, health over focus, command and autocasts.
    W.happiness = 1
    M.pet:Refresh()
    t.eq(M.pet.portrait.ring.color[1], E.colors.reaction[1][1], "unhappy: a red ring")
    W.happiness = 3
    M.pet:Refresh()
    t.eq(M.pet.portrait.ring.color[2], E.colors.health[2], "happy: a green ring")
    t.ok(M.pet.health:IsShown() and M.pet.focus:IsShown(), "health and focus lines")
    t.ok(issecretvalue(M.pet.focus:GetValue()), "focus holds the secret")
    t.eq(#W.errors, errors, "no secret misuse so far")

    -- Text formats never throw ---------------------------------------------------------------------------------
    local expect = { none = "", percent = "41%", current = "1,148", ["current-max"] = "1,148 / 2,800", ["current-percent"] = "1,148 · 41%", deficit = "-1,652" }
    for mode, want in pairs(expect) do t.eq(bare(M.text("target", mode)), want, "format " .. mode) end
    t.eq(bare(M.text("pet", "current-max", true)), "72 / 100", "power format")
    local breakUp, round = BreakUpLargeNumbers, C_StringUtil.RoundToNearestString
    _G.BreakUpLargeNumbers = function(n) return n end -- a formatter that hands back a raw secret
    C_StringUtil.RoundToNearestString = nil
    for mode in pairs(expect) do
      local ok, v = pcall(M.text, "player", mode)
      t.ok(ok and v ~= nil, "format " .. mode .. " survives a raw secret")
    end
    t.eq(M.text("player", "percent"), "", "no formatter for a secret percent: blank")
    _G.BreakUpLargeNumbers, C_StringUtil.RoundToNearestString = breakUp, round
    W.units.party1 = { name = "Kazzrik", class = "ROGUE", player = true, dead = true, health = 0, maxHealth = 3000, power = 0, maxPower = 100, powerType = 3, powerToken = "ENERGY", party = true }
    t.eq(M.text("party1", "current-max"), "Dead", "dead beats numbers")
    W.units.party1 = nil

    -- Cast bars -------------------------------------------------------------------------------------------------
    local pc = M.playerCast
    W.units.player.cast = { name = "Aimed Shot", start = W.now * 1000, duration = 3000 }
    W.fire("UNIT_SPELLCAST_START", "player")
    t.ok(pc:IsShown(), "cast bar shows")
    t.eq(pc.name:GetText(), "Aimed Shot", "spell name")
    W.tick(1)
    t.eq(pc.time:GetText(), "2.0", "time left")
    t.ok(math.abs(pc.bar:GetValue() - 1) < 0.01, "bar fills with elapsed time")
    t.ok(pc.lag:IsShown(), "latency shading on the player")
    W.fire("UNIT_SPELLCAST_START", "target") -- someone else's cast doesn't touch it
    W.units.player.cast = nil
    W.fire("UNIT_SPELLCAST_STOP", "player")
    t.ok(not pc:IsShown(), "cast bar hides on stop")

    local tc = M.targetCast
    W.units.target.channel = { name = "Healing Wave", start = W.now * 1000, duration = 2000, notInterruptible = true }
    W.fire("UNIT_SPELLCAST_CHANNEL_START", "target")
    t.ok(tc:IsShown() and tc.channel, "target channel shows")
    t.eq(tc.shield:GetAlpha(), 1, "can't interrupt: shield")
    W.units.target.channel = nil
    W.fire("UNIT_SPELLCAST_INTERRUPTED", "target")
    t.eq(tc.name:GetText(), "Interrupted", "interrupted shows briefly")
    t.ok(tc:IsShown(), "still visible for a beat")
    W.tick(0.7)
    t.ok(not tc:IsShown(), "then gone")

    -- The client's way: duration objects and secret times.
    local obj = { kind = "duration" }
    local castInfo = UnitCastingInfo
    _G.UnitCastingDuration = function() return obj end
    W.Obj.SetTimerDuration = function(self, d) self.timer = d end
    W.Obj.SetAlphaFromBoolean = function(self, flag, a, b) self.fromBoolean = { flag, a, b } end
    _G.UnitCastingInfo = function(u)
      if u ~= "player" then return castInfo(u) end
      return "Frostbolt", "Frostbolt", 135846, W.secret(1), W.secret(2), false, "g", W.secret(false), 116
    end
    W.fire("UNIT_SPELLCAST_START", "player")
    t.ok(pc:IsShown(), "secret cast shows")
    t.eq(pc.bar.timer, obj, "bar driven by the duration object")
    t.eq(pc.start, nil, "no OnUpdate maths on secret times")
    t.ok(pc.shield.fromBoolean and issecretvalue(pc.shield.fromBoolean[1]), "shield from the secret flag")
    _G.UnitCastingInfo = castInfo
    _G.UnitCastingDuration = nil
    W.Obj.SetTimerDuration = nil
    W.fire("UNIT_SPELLCAST_STOP", "player")
    t.ok(not pc:IsShown(), "secret cast stops")

    -- Auras ------------------------------------------------------------------------------------------------------
    W.auras.target = {
      { icon = 136207, sourceUnit = "player", isHelpful = false, auraInstanceID = 1, duration = 30, expirationTime = W.now + 30, applications = 3, dispelName = "Magic" },
      { icon = 135817, sourceUnit = "party1", isHelpful = false, auraInstanceID = 2, duration = 10, expirationTime = W.now + 10 },
      { icon = 136118, sourceUnit = "player", isHelpful = false, auraInstanceID = 3, duration = W.secret(8), expirationTime = W.secret(W.now + 8), applications = W.secret(2), dispelName = W.secret("Curse") },
    }
    W.fire("UNIT_AURA", "target", { isFullUpdate = true })
    local ta = tg.auras
    t.eq(ta.count, 2, "only my debuffs on the target")
    t.eq(ta.icons[1].icon:GetTexture(), 136207, "first icon")
    t.eq(ta.icons[1].count:GetText(), "3", "stacks")
    W.tick(0.3)
    t.eq(ta.icons[1].timer:GetText(), "30s", "timer under the icon")
    local magic = E.colors.debuff.Magic
    t.eq(ta.icons[1].border.edges[1].color[3], magic[3], "magic border")
    t.ok(ta.icons[2]:IsShown() and ta.icons[2].count:GetText() == "", "secret aura shown without stacks")
    t.ok(E.set("units.target.auras.onlyMine", false), "show everyone's")
    t.eq(ta.count, 3, "all debuffs")
    E.set("units.target.auras.onlyMine", true)
    -- The auras module owns your buffs by default; the row above the frame is opt-in.
    t.ok(E.set("units.player.auras.enabled", true), "player buff row on")
    W.auras.player = { { icon = 135932, isHelpful = true, auraInstanceID = 10, duration = 600, expirationTime = W.now + 600 } }
    W.fire("UNIT_AURA", "player")
    t.eq(p.auras.count, 1, "player buff above the frame")
    W.tick(0.3)
    t.eq(p.auras.icons[1].timer:GetText(), "10m", "buff timer in minutes")
    W.auras.player, W.auras.target = nil, nil

    -- Target change ------------------------------------------------------------------------------------------
    local mob = W.units.target
    W.units.target = { name = "Brannoc", player = true, class = "WARRIOR", className = "Warrior", race = "Dwarf", level = 30, health = 900, maxHealth = 1000, power = 10, maxPower = 100, powerType = 1, powerToken = "RAGE", guid = "Player-2", reaction = 5 }
    W.units.targettarget = nil
    W.fire("PLAYER_TARGET_CHANGED")
    t.eq(tg.nameText:GetText(), "Brannoc", "new target's name")
    t.ok(not tg.classChip:IsShown(), "no chip for a normal unit")
    t.ok(tg.sub:GetText():find("Dwarf Warrior") and not tg.sub:GetText():find("targeting you"), "player target line: " .. tg.sub:GetText())
    t.eq(tg.healthPercent:GetText(), "90%", "new target's percent")
    t.eq(tg.portrait.art.portraitOf, "target", "portrait set")
    E.set("units.target.classIcon", true)
    t.ok(tg.portrait.art:GetTexture():find("CHARACTERCREATE"), "class icon for players")
    E.set("units.target.classIcon", false)
    W.units.target = nil
    W.fire("PLAYER_TARGET_CHANGED")
    W.units.target, W.units.targettarget = mob, W.units.player
    W.fire("PLAYER_TARGET_CHANGED")
    t.eq(tg.nameText:GetText(), "Thistlefur Shaman", "back to the mob")
    M.tick()
    t.eq(M.tot.nameText:GetText(), "Sylvaeth", "target of target polled")

    -- Combo points, threat, badges --------------------------------------------------------------------------------
    W.units.player.class = "ROGUE"
    W.combo = 3
    W.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    t.ok(tg.pips:IsShown(), "combo points for a rogue")
    t.eq(tg.pips.pips[3].color[1], E.C.gold[1], "third point lit")
    t.ok(tg.pips.pips[4].color[1] ~= E.C.gold[1], "fourth point dark")
    W.units.player.class, W.combo = "HUNTER", 0
    W.fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    t.ok(not tg.pips:IsShown(), "no combo points for a hunter")
    local threat = UnitThreatSituation
    _G.UnitThreatSituation = function() return 3 end
    W.fire("UNIT_THREAT_LIST_UPDATE", "target")
    t.ok(tg.glow:IsShown(), "threat glow")
    _G.UnitThreatSituation = function() return W.secret(3) end
    W.fire("UNIT_THREAT_LIST_UPDATE", "target")
    t.ok(not tg.glow:IsShown(), "secret threat: no glow")
    _G.UnitThreatSituation = threat

    W.combat(true)
    t.ok(p.combat:IsShown(), "combat badge")
    W.combat(false)
    t.ok(not p.combat:IsShown(), "badge gone after combat")

    -- Party -----------------------------------------------------------------------------------------------------------
    W.group, W.groupSize = "party", 4
    W.units.party1 = { name = "Brannoc", class = "WARRIOR", player = true, health = 2760, maxHealth = 3000, power = 50, maxPower = 100, powerType = 1, powerToken = "RAGE", party = true, role = "TANK", leader = true }
    W.units.party2 = { name = "Elowen", class = "PRIEST", player = true, health = 1420, maxHealth = 2000, power = 900, maxPower = 1000, powerType = 0, powerToken = "MANA", party = true }
    W.units.party3 = { name = "Kazzrik", class = "ROGUE", player = true, dead = true, health = 0, maxHealth = 2000, power = 0, maxPower = 100, powerType = 3, powerToken = "ENERGY", party = true }
    W.auras.party2 = { { icon = 136071, isHelpful = false, auraInstanceID = 50, dispelName = "Magic", duration = 0, expirationTime = 0 } }
    W.fire("GROUP_ROSTER_UPDATE")
    local p1, p2, p3 = WaiUnitParty1, WaiUnitParty2, WaiUnitParty3
    t.eq(p1.nameText:GetText(), "Brannoc", "party member name")
    t.eq(p1.healthValue:GetText(), "92%", "party percent")
    t.ok(p1.leader:IsShown(), "leader crown")
    t.eq(p3.healthValue:GetText(), "Dead", "dead member")
    t.ok(p3.nameText:GetAlpha() < 1, "dead member greyed")
    t.ok(p2.halo:IsShown(), "dispellable debuff lights the ring")
    t.eq(p2.portrait.ring.color[3], E.colors.debuff.Magic[3], "ring in the debuff's colour")
    t.eq(p2.debuffs.count, 1, "debuff marker beside the member")
    t.ok(not p1.halo:IsShown(), "no halo without a debuff")
    local inRange = UnitInRange
    _G.UnitInRange = function(u) return u ~= "party1", true end
    M.tick()
    t.eq(p1:GetAlpha(), E.get("units.rangeAlpha"), "out of range fades")
    t.eq(p2:GetAlpha(), 1, "in range stays")
    _G.UnitInRange = function() return W.secret(false), W.secret(true) end
    M.tick()
    t.ok(p1.fromBoolean and issecretvalue(p1.fromBoolean[1]), "secret range goes to the client")
    _G.UnitInRange = inRange
    W.Obj.SetAlphaFromBoolean = nil
    t.ok(E.set("units.party.player", true), "include yourself")
    t.ok(WaiUnitPartyPlayer:IsShown(), "you in the party list")
    t.eq(select(3, WaiUnitParty1:GetPoint(1)), -18 - (26 + 10), "party1 moves down under you")
    E.set("units.party.player", false)

    -- Raid arrangement -----------------------------------------------------------------------------------------------
    local roster = GetRaidRosterInfo
    _G.GetRaidRosterInfo = function(i) return "m" .. i, 0, (i - 1) % 2 + 1 end
    M.arrange()
    local w, gap = E.get("units.raid.width"), E.get("units.raid.spacing")
    t.eq(select(2, WaiUnitRaid2:GetPoint(1)), w + gap, "raid2 in group 2's column")
    t.eq(select(3, WaiUnitRaid3:GetPoint(1)), -(E.get("units.raid.height") + gap), "raid3 second in group 1")
    _G.GetRaidRosterInfo = roster
    W.combat(true)
    W.fire("GROUP_ROSTER_UPDATE")
    t.ok(E.queue["units:arrange"], "raid layout waits for combat")
    W.combat(false)
    t.ok(not E.queue["units:arrange"], "and runs after")
    W.group, W.groupSize = nil, nil
    W.units.party1, W.units.party2, W.units.party3, W.auras.party2 = nil, nil, nil, nil

    -- Options re-apply -------------------------------------------------------------------------------------------------
    t.ok(E.set("units.target.width", 260), "target width")
    t.eq(tg:GetWidth(), 260, "frame resized")
    t.eq(tg.health:GetWidth(), 260, "bar resized")
    t.eq(E.movers.Target:GetWidth(), 260, "mover follows")
    t.ok(E.set("units.player.healthText", "percent"), "player text format")
    t.eq(p.healthValue:GetText(), "88%", "re-applied text")
    t.ok(E.set("units.numbers", "short"), "short numbers")
    t.eq(bare(p.powerValue:GetText()), "3.5K / 4.8K", "short power")
    E.set("units.numbers", "full")
    t.ok(not E.set("units.target.width", 9000), "out of range refused")
    t.ok(not E.set("units.party.glyph", "spikes"), "unknown choice refused")
    t.ok(E.set("units.target.powerHeight", 0), "no power bar")
    t.ok(not tg.power:IsShown(), "power bar hidden")
    E.set("units.target.powerHeight", 3)
    t.ok(E.set("units.focus.enabled", false), "focus off")
    t.ok(not M.focus.unitWatch and not M.focus:IsShown(), "focus hidden and unwatched")
    E.set("units.focus.enabled", true)
    t.ok(M.focus.unitWatch, "focus back")

    -- Every option row matches a default of the same type ------------------------------------------------------------
    for _, group in ipairs(M.options) do
      for _, row in ipairs(group.rows) do
        local v = E.get("units." .. row.key)
        t.ok(v ~= nil, "default for " .. row.key)
        t.ok(row.label and row.label ~= "", "label for " .. row.key)
        local kind = ({ toggle = "boolean", range = "number", select = "string", color = "table" })[row.type]
        t.eq(type(v), kind, "type of " .. row.key)
      end
    end

    -- Profiles -------------------------------------------------------------------------------------------------------
    t.ok(E.setProfile("UnitsTest", "Default"), "new profile")
    t.eq(tg:GetWidth(), 260, "copied width")
    E.set("units.target.width", 400)
    E.set("units.party.debuffs", "none")
    t.eq(tg:GetWidth(), 400, "profile's own width")
    t.ok(E.setProfile("Default"), "back to Default")
    t.eq(tg:GetWidth(), 260, "Default's width re-applied")
    t.eq(E.get("units.party.debuffs"), "dispellable", "Default's choices")
    E.deleteProfile("UnitsTest")

    -- Secure changes wait for combat ------------------------------------------------------------------------------------
    W.combat(true)
    t.ok(E.set("units.focus.width", 200), "set in combat")
    t.eq(M.focus:GetWidth(), 160, "not resized in combat")
    W.combat(false)
    t.eq(M.focus:GetWidth(), 200, "resized after combat")

    -- Identity and state secrets everywhere: nothing may compare, index or test them ----------------------
    local names = { "UnitIsDead", "UnitIsGhost", "UnitIsDeadOrGhost", "UnitIsConnected", "UnitReaction", "UnitIsPlayer", "UnitLevel",
      "UnitClassification", "UnitIsTapDenied", "UnitCanAttack", "UnitIsEnemy", "UnitIsUnit", "GetRaidTargetIndex", "UnitIsGroupLeader",
      "UnitCreatureType", "UnitRace", "UnitThreatSituation", "UnitGroupRolesAssigned", "UnitAffectingCombat" }
    local real = {}
    for _, n in ipairs(names) do
      real[n] = _G[n]
      local fn = _G[n]
      _G[n] = function(...) return W.secret((fn(...))) end
    end
    real.UnitClass, real.UnitName = UnitClass, UnitName
    _G.UnitClass = function(u) local a, b = real.UnitClass(u); return W.secret(a), W.secret(b) end
    _G.UnitName = function(u) return W.secret((real.UnitName(u))) end
    W.units.party1 = { name = "Brannoc", class = "WARRIOR", player = true, health = 2760, maxHealth = 3000, power = 50, maxPower = 100, powerType = 1, powerToken = "RAGE", party = true }
    W.auras.party1 = { { icon = 1, isHelpful = false, auraInstanceID = 70, dispelName = W.secret("Magic"), duration = W.secret(5), expirationTime = W.secret(1) } }
    local before = #W.errors
    W.fire("PLAYER_TARGET_CHANGED")
    W.fire("GROUP_ROSTER_UPDATE")
    W.fire("UNIT_AURA", "party1")
    W.fire("UNIT_HEALTH", "player")
    M.refreshAll()
    M.tick()
    t.eq(#W.errors, before, "secret identity and state never throw: " .. table.concat(W.errors, "\n", before + 1))
    for n, fn in pairs(real) do _G[n] = fn end
    W.units.party1, W.auras.party1 = nil, nil
    W.fire("GROUP_ROSTER_UPDATE")
    W.fire("PLAYER_TARGET_CHANGED")

    -- The HUD ring -------------------------------------------------------------------------------------------------------
    local ring = M.ring
    t.ok(ring, "ring built")
    t.eq(ring.anchor, E.movers.Minimap and "minimap" or "mover", "ring anchor matches the minimap module")
    t.ok(issecretvalue(ring.health:GetValue()) and issecretvalue(ring.power:GetValue()), "arcs filled with secrets")
    t.eq(ring.power.barColor[3], E.colors.power.MANA[3], "power arc in mana blue")
    local xpFns = { UnitXP, UnitXPMax, GetXPExhaustion }
    _G.UnitXP, _G.UnitXPMax, _G.GetXPExhaustion = function() return 7500 end, function() return 10000 end, function() return 1000 end
    W.fire("PLAYER_XP_UPDATE", "player")
    t.eq(ring.xpLeft:GetValue(), 1, "xp: left half full")
    t.eq(ring.xpRight:GetValue(), 0.5, "xp: right half half")
    t.ok(ring.restRight:IsShown() and math.abs(ring.restRight:GetValue() - 0.7) < 1e-9, "rested ahead of xp")
    -- XP halves are cropped textures (a reverse-filled StatusBar drew a sliver outside the ring).
    t.ok(ring.xpRight:GetObjectType() ~= "StatusBar", "right xp half isn't a reverse-filled bar")
    t.eq(ring.xpRight.fill:GetHeight(), ring.size * 0.5, "right half revealed top-down to its value")
    t.eq(select(1, ring.xpRight.fill:GetPoint(1)), "TOPRIGHT", "right half fills from the top")
    _G.UnitXP = function() return 2000 end
    W.fire("PLAYER_XP_UPDATE", "player")
    t.ok(not ring.xpRight.fill:IsShown(), "an empty half draws nothing")
    _G.UnitXP = function() return 7500 end
    W.units.player.level = 60
    W.fire("PLAYER_LEVEL_UP", 60)
    t.ok(not ring.xpLeft:IsShown(), "no xp ring at max level")
    W.units.player.level = 34
    _G.UnitXP, _G.UnitXPMax, _G.GetXPExhaustion = xpFns[1], xpFns[2], xpFns[3]
    if ring.anchor == "minimap" then
      -- Round the minimap the ring fits the map: the map's edge on the bezel's inner edge.
      t.eq(ring:GetWidth(), math.floor(Minimap:GetWidth() / 0.778 + 0.5), "ring fits the minimap")
      t.eq(ring.health:GetWidth(), ring:GetWidth() / 2, "arc halves follow")
    else
      t.ok(E.set("units.ring.size", 200), "ring size")
      t.eq(ring:GetWidth(), 200, "ring resized")
      E.set("units.ring.size", 180)
    end

    local hadMap, hadRing = E.movers.Minimap, E.movers.Ring
    E.movers.Minimap = hadMap or CreateFrame("Frame")
    local onMap = M.buildRing()
    t.eq(onMap.anchor, "minimap", "ring on the minimap")
    t.eq(select(2, onMap:GetPoint(1)), Minimap, "centred on Minimap")
    E.movers.Minimap = nil
    local alone = M.buildRing()
    t.eq(alone.anchor, "mover", "ring on its own")
    t.ok(E.movers.Ring and E.movers.Ring.frame == alone, "Ring mover")
    t.eq(E.movers.Ring.default[1], "BOTTOM", "Ring at the bottom")
    E.movers.Minimap, E.movers.Ring = hadMap, hadRing
    onMap:Hide()
    alone:Hide()

    E.resetProfile("units")
    W.units.target, W.units.targettarget, W.units.pet = saved.target, saved.targettarget, saved.pet
    for k, v in pairs(saved.player) do W.units.player[k] = v end
  end,
}
