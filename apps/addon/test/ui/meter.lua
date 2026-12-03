-- The damage meter: reads C_DamageMeter, ranks players, animates (bars glide, numbers count up, rows
-- slide to a new rank, new rows fade in), survives secret values in combat, lists one player's
-- spells, keeps you on screen, switches modes and fights, reports only on a click, fades out of
-- combat, and hides Blizzard's meter through its CVar (restoring the player's value).

local function src(name, class, amount, rate, guid, extra)
  local s = { name = name, classFilename = class, totalAmount = amount, amountPerSecond = rate, sourceGUID = guid }
  for k, v in pairs(extra or {}) do s[k] = v end
  return s
end

return {
  stubs = function(W)
    Enum.DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9, EnemyDamageTaken = 10 }
    Enum.DamageMeterSessionType = { Overall = 0, Current = 1, Expired = 2 }
    W.cvars = W.cvars or {}
    W.cvars.damageMeterEnabled = "1"
    W.meter = {
      calls = {},
      sources = {
        src("Sylvaeth", "HUNTER", 12400, 310, "Player-1-0001", { isLocalPlayer = true, deathRecapID = 7, deathTimeSeconds = 83 }),
        src("Brannock", "WARRIOR", 9800, 245, "Player-1-0002"),
        src("Elune", "PRIEST", 3100, 77, "Player-1-0003"),
      },
      sessions = { { sessionID = 4, name = "Thistlefur Shaman", durationSeconds = 40 }, { sessionID = 5, name = "Thistlefur Avenger", durationSeconds = 31 } },
      spells = { { spellID = 75, totalAmount = 7000, amountPerSecond = 175 }, { spellID = 2973, totalAmount = 5400, amountPerSecond = 135 } },
    }
    local function session(kind, id, mt)
      table.insert(W.meter.calls, { kind, id, mt })
      local list, max = {}, 0
      for i, s in ipairs(W.meter.sources) do list[i] = s; local a = W.reveal(s.totalAmount); if type(a) == "number" and a > max then max = a end end
      return { combatSources = list, maxAmount = W.meter.secretMax and W.secret(max) or max, durationSeconds = W.meter.secretMax and W.secret(42) or 42 }
    end
    _G.C_DamageMeter = {
      GetCombatSessionFromType = function(st, mt) return session("type", st, mt) end,
      GetCombatSessionFromID = function(id, mt) return session("id", id, mt) end,
      GetAvailableCombatSessions = function() return W.meter.sessions end,
      GetSessionDurationSeconds = function() return 42 end,
      GetCombatSessionSourceFromType = function(_, _, guid) W.meter.asked = guid; return { combatSpells = W.meter.spells } end,
      GetCombatSessionSourceFromID = function(_, _, guid) W.meter.asked = guid; return { combatSpells = W.meter.spells } end,
      ResetAllCombatSessions = function() W.meter.reset = true end,
    }
    _G.C_DeathRecap = { GetRecapEvents = function() return { { spellName = "Lightning Bolt", amount = 312, sourceName = "Thistlefur Shaman" } } end }
    _G.C_Spell = _G.C_Spell or {}
    C_Spell.GetSpellName = C_Spell.GetSpellName or function(id) return ({ [75] = "Auto Shot", [2973] = "Raptor Strike" })[id] end
    C_Spell.GetSpellTexture = C_Spell.GetSpellTexture or function() return 135489 end
    W.sent = {}
    _G.C_ChatInfo = _G.C_ChatInfo or {}
    C_ChatInfo.SendChatMessage = function(msg, channel) table.insert(W.sent, { msg, channel }) end
  end,

  run = function(t)
    local W, E = t.W, t.E
    local M = E.modules.meter
    t.ok(M and M.running, "meter module runs")
    local function settle(n) W.tick(0.05, n or 60) end
    local function row(name)
      for _, r in ipairs(M.live) do
        if not r.leaving and r.entry and W.reveal(r.entry.name) == name then return r end
      end
    end
    -- An update event, past the render throttle.
    local function refresh() W.fire("DAMAGE_METER_CURRENT_SESSION_UPDATED"); M.state.since = 1; settle(1) end

    -- Placement and Blizzard's meter
    t.ok(E.movers.Meter and E.movers.Meter.frame == _G.WaiMeter, "meter on its own mover")
    t.eq(W.cvars.damageMeterEnabled, "0", "Blizzard's meter switched off through its CVar")
    t.eq(WaiDB.hud.global.meterCVar, "1", "the player's own value remembered")

    -- Rows: ranked, with names, amounts and the header
    settle()
    t.ok(#W.texts("^DAMAGE DONE$") == 1, "header names the mode")
    local you, war, pri = row("Sylvaeth"), row("Brannock"), row("Elune")
    t.ok(you and war and pri, "a row per player")
    t.eq(you.amount:GetText(), "12.4K", "amount abbreviated")
    t.eq(you.rate:GetText(), "310", "per second beside it")
    t.ok(you.y < war.y and war.y < pri.y, "ranked top to bottom")
    local step = M.db.textSize + 5 + M.db.thickness + 6
    t.eq(pri.y, (M.db.rows - 1) * step, "the list hugs the bottom edge")
    local top3 = (M.db.rows - 3) * step
    t.eq(M.state.top, top3, "the header sits right over it")
    t.eq(you.bar:GetValue(), 1, "the top bar fills")
    t.ok(math.abs(war.bar:GetValue() - 9800 / 12400) < 0.01, "others in proportion")

    -- Motion: numbers count up, bars glide, rows slide to their new rank
    W.meter.sources[3].totalAmount = 20000
    refresh()
    t.ok(pri.val > 3100 and pri.val < 20000, "the number counts up rather than jumping")
    t.ok(pri.y > top3, "the row is still sliding up")
    settle(80)
    t.eq(row("Elune"), pri, "the same row follows the player")
    t.eq(pri.y, top3, "and lands at the top")
    t.eq(pri.amount:GetText(), "20.0K", "number settles on the total")
    t.ok(math.abs(you.bar:GetValue() - 12400 / 20000) < 0.01, "the old leader's bar shrinks to its share")

    -- A new player fades in; one who leaves fades out and goes back to the pool
    table.insert(W.meter.sources, src("Tamsin", "MAGE", 500, 20, "Player-1-0004"))
    refresh()
    local mage = row("Tamsin")
    t.ok(mage and mage.a < 1, "new row starts faded")
    settle(80)
    t.eq(mage.a, 1, "and fades in")
    t.eq(M.state.top, top3 - step, "a fourth player grows the list upward")
    t.eq(mage.y, (M.db.rows - 1) * step, "and the bottom stays put")
    table.remove(W.meter.sources, 4)
    refresh()
    settle(80)
    t.ok(not row("Tamsin") and not mage:IsShown(), "a player gone from the list fades out")

    -- Animate off: everything lands at once
    E.set("meter.motion", false)
    W.meter.sources[2].totalAmount = 30000
    refresh()
    t.eq(row("Brannock").y, top3, "no motion: straight to the new rank")
    table.insert(W.meter.sources, src("Tamsin", "MAGE", 500, 20, "Player-1-0004"))
    refresh()
    t.eq(row("Tamsin"):GetAlpha(), 1, "no motion: a new row shows at once")
    t.ok(row("Tamsin"):GetPoint(1) == "TOPLEFT", "and is placed")
    table.remove(W.meter.sources, 4)
    refresh()
    settle(5)
    E.set("meter.motion", true)

    -- Secret values in combat: no maths on them, rows stay, bars go to the client
    local top = row("Brannock")
    W.combat(true)
    local plain = W.meter.sources
    W.meter.sources = {}
    for i, s in ipairs(plain) do
      W.meter.sources[i] = src(W.secret(s.name), W.secret(s.classFilename), W.secret(s.totalAmount), W.secret(s.amountPerSecond), W.secret(s.sourceGUID), { isLocalPlayer = W.secret(i == 1) })
    end
    W.meter.secretMax = true
    refresh()
    t.eq(#M.live, 3, "a row per hidden player, no crossfade")
    t.eq(M.live[1], top, "the top row stays the top row when names hide")
    settle(60)
    for _, r in ipairs(M.live) do
      t.ok(r.secretBar and W.reveal(r.bar:GetValue()) ~= nil, "secret amount handed to the bar")
      t.ok(not r.pct:IsShown(), "no share while hidden")
    end
    t.ok(M.reportLines(M.state.view) == nil, "nothing to report while hidden")
    W.meter.sources, W.meter.secretMax = plain, nil
    W.combat(false)
    refresh()
    t.eq(#M.live, 3, "names back: rows kept, no crossfade")
    settle(80)

    -- Modes and fights
    E.set("meter.mode", "HealingDone")
    settle(2)
    t.ok(#W.texts("^HEALING DONE$") == 1, "header follows the mode")
    t.eq(W.meter.calls[#W.meter.calls][3], Enum.DamageMeterType.HealingDone, "asks for healing")
    E.set("meter.mode", "DamageDone")
    M.segmentMenu(M.header.segArea)
    local picked
    for _, r in ipairs(_G.WaiHudMenu.rows) do
      if r:IsShown() and r.item.text == "Thistlefur Avenger" then picked = r end
    end
    t.ok(picked, "recent fights listed, newest first")
    picked.scripts.OnClick(picked)
    settle(2)
    local last = W.meter.calls[#W.meter.calls]
    t.ok(last[1] == "id" and last[2] == 5, "an older fight read by its ID")
    t.ok(#W.texts("^Thistlefur Avenger$") == 1, "header names the fight")
    t.ok(not _G.WaiHudMenu:IsShown(), "menu closes on a pick")

    -- One player's spells, and back
    settle(80)
    local r1 = row("Brannock")
    r1.scripts.OnClick(r1, "LeftButton")
    settle(80)
    t.eq(W.meter.asked, "Player-1-0002", "spells asked for that player")
    t.ok(row("Auto Shot") and row("Raptor Strike"), "their spells as rows")
    t.ok(#W.texts("^Brannock$") == 1, "header names the player")
    M.header.modeArea.scripts.OnClick(M.header.modeArea, "LeftButton")
    settle(80)
    t.ok(row("Sylvaeth") and not row("Auto Shot"), "header click goes back")

    -- Combat brings it back to the current fight
    W.combat(true)
    settle(2)
    t.eq(M.state.sessionID, nil, "a new fight shows the current one")
    W.combat(false)

    -- You keep a bar when you rank below the visible ones
    E.set("meter.rows", 3)
    table.insert(W.meter.sources, src("Tamsin", "MAGE", 99999, 20, "Player-1-0004"))
    plain[1].totalAmount = 10
    refresh()
    settle(80)
    local mine = row("Sylvaeth")
    local lowest = 0
    for _, r in ipairs(M.live) do if not r.leaving then lowest = math.max(lowest, r.ty) end end
    t.ok(mine and mine.ty == lowest and lowest > 0, "you're pinned in the last slot")
    t.eq(mine.rank:GetText(), "4", "with your real rank")
    E.set("meter.rows", 5)
    table.remove(W.meter.sources, 4)
    plain[1].totalAmount = 12400

    -- Tooltips don't throw (spells, deaths)
    refresh()
    settle(80)
    row("Sylvaeth").scripts.OnEnter(row("Sylvaeth"))
    E.set("meter.mode", "Deaths")
    refresh()
    settle(80)
    t.eq(row("Sylvaeth").amount:GetText(), "1:23", "deaths show when")
    row("Sylvaeth").scripts.OnEnter(row("Sylvaeth"))
    E.set("meter.mode", "DamageDone")

    -- Reports: only on a click; your group, else your own chat frame
    refresh()
    M.report()
    t.eq(#W.sent, 0, "solo: nothing sent")
    W.group = "party"
    M.report()
    t.ok(#W.sent >= 2 and W.sent[1][2] == "PARTY", "in a group: sent to it")
    t.ok(W.sent[2][1]:find("^1%. "), "ranked lines")
    W.group = nil

    -- Always visible by default; fading is the player's choice
    W.tick(0.1, 120)
    t.eq(_G.WaiMeter:GetAlpha(), 1, "no fade unless asked for")

    -- Hover: the dots ease in and the clock steps aside; no panel comes up
    local panel = {}
    for _, f in ipairs(W.frames) do
      if f.kind == "Texture" and f.parent == M.panel then panel[#panel + 1] = f end
    end
    _G.WaiMeter.IsMouseOver = function() return true end
    W.tick(0.05, 30)
    t.eq(M.header.dots:GetAlpha(), 1, "actions dots on hover")
    t.ok(#panel > 0, "found the panel")
    for _, tex in ipairs(panel) do t.eq(tex.color[4], 0, "no panel on hover") end
    _G.WaiMeter.IsMouseOver = nil
    W.tick(0.05, 30)
    t.eq(M.header.dots:GetAlpha(), 0, "dots go with the pointer")
    M.header.dots.scripts.OnClick(M.header.dots)
    t.ok(_G.WaiHudMenu:IsShown(), "dots open the actions")
    E.closeMenu()

    -- Fade out of combat, back in combat
    E.set("meter.fade", true)
    E.set("meter.fadeDelay", 1)
    W.tick(0.1, 80)
    t.ok(math.abs(_G.WaiMeter:GetAlpha() - M.db.fadeAlpha) < 0.02, "fades when idle")
    W.combat(true)
    W.tick(0.05, 40)
    t.ok(_G.WaiMeter:GetAlpha() > 0.97, "comes up in combat")
    W.combat(false)

    -- Lock: click-through
    E.set("meter.locked", true)
    for _, r in ipairs(M.live) do t.ok(not r:IsMouseEnabled(), "rows ignore the mouse") end
    t.ok(not M.header.modeArea:IsMouseEnabled(), "and so does the header")
    E.set("meter.locked", false)

    -- Reset from the actions menu
    M.actions(M.header)
    for _, r in ipairs(_G.WaiHudMenu.rows) do
      if r:IsShown() and r.item.text == "Reset every fight" then r.scripts.OnClick(r) end
    end
    t.ok(W.meter.reset, "reset asks the client")

    -- Off: the player's CVar comes back
    M.restoreBlizzard()
    t.eq(W.cvars.damageMeterEnabled, "1", "Blizzard's meter restored")
    t.eq(WaiDB.hud.global.meterCVar, nil, "and forgotten")
  end,
}
