-- The combat timeline: your cast and swings on one time axis. Swings come from PLAYER_SWING (Auto
-- Shot's spell as a fallback, never counted twice), haste rescales a swing in flight, hunters see
-- the Auto Shot wind-up and when a cast clips it, casts show latency and the queue window, end in a
-- flash or a red "Interrupted", survive secret times, and Blizzard's cast bar and swing timers go.

return {
  stubs = function(W)
    Enum.PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 }
    W.speeds = { 2.6, nil, 2.9 }
    _G.UnitAttackSpeed = function() return W.speeds[1], W.speeds[2], W.speeds[3] end
    W.cvars = W.cvars or {}
    W.cvars.showSwingTimer = "1"
    W.cvars.SpellQueueWindow = "400"
    W.rangeChecks = {}
    _G.C_SwingTimer = {
      EnableRangeCheck = function(kind, on) W.rangeChecks[kind] = on end,
      IsTargetWithinSwingRange = function() return true end,
    }
  end,

  run = function(t)
    local W, E = t.W, t.E
    local M = E.modules.timeline
    local K = M.clock
    local f = M.frame
    t.ok(M and M.running, "timeline runs")
    local function near(a, b, msg) t.ok(math.abs(a - b) < 0.05, ("%s: expected %s, got %s"):format(msg, b, a)) end

    -- Placement and what it replaces
    t.eq(E.movers.Timeline.frame, f, "on its own mover")
    t.eq(select(5, E.movers.Timeline:GetPoint(1)), M.Y, "over the cluster")
    t.eq(M.Y, E.cluster.cast, "above the buff and debuff rows")
    t.eq(PlayerCastingBarFrame:GetParent(), E.hidden, "Blizzard's cast bar gone")
    t.eq(W.cvars.showSwingTimer, "0", "Blizzard's swing timers off through their CVar")
    t.eq(WaiDB.hud.global.swingCVar, "1", "the player's own value remembered")
    t.eq(W.rangeChecks[2], true, "range checks asked for")

    -- Lines: a hunter's Auto Shot first, no off hand without one
    local lines = M.lines()
    t.eq(lines[1], "ranged", "Auto Shot on top for hunters")
    t.eq(lines[2], "mainhand", "then the main hand")
    t.eq(#lines, 2, "no off-hand line without an off hand")
    t.eq(f.lanes.ranged.label:GetText(), "SHOT", "labelled")

    -- Idle: nothing shows
    W.tick(0.1, 10)
    t.eq(f:GetAlpha(), 0, "hidden while idle")

    -- A shot: the line runs from now to the next landing
    W.fire("PLAYER_SWING", 2.9, 2)
    local landAt = W.now + 2.9
    near(K.swings.ranged.land, landAt, "next shot")
    W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-0", 75)
    near(K.swings.ranged.land, landAt, "the spell for the same shot doesn't count twice")
    W.tick(0.05, 20)
    t.ok(f:GetAlpha() > 0.9, "shows when you shoot")
    near(f.span, 3, "the width fits the slowest weapon")
    local ranged = f.lanes.ranged
    near(ranged.bar:GetValue(), landAt - W.now, "the line ends where the shot lands")
    t.ok(ranged.windup:IsShown(), "Auto Shot's wind-up at its end")
    t.ok(not ranged.ghost:IsShown(), "nothing clips it")
    local r, g = ranged.windup:GetVertexColor()
    t.ok(r > 0.9 and g > 0.5, "wind-up in amber")

    -- Haste mid-swing: what's left shrinks with it
    local left = landAt - W.now
    W.speeds[3] = 2.9 * 0.5
    W.fire("UNIT_ATTACK_SPEED", "player")
    near(K.swings.ranged.land - W.now, left * 0.5, "rescaled")
    W.speeds[3] = 2.9
    W.fire("UNIT_ATTACK_SPEED", "player")

    -- Aimed Shot that clips the shot: the wind-up turns red, a mark where it lands instead
    W.fire("PLAYER_SWING", 2.9, 2)
    W.units.player.cast = { name = "Aimed Shot", start = W.now * 1000, duration = 3000, icon = 135130 }
    W.fire("UNIT_SPELLCAST_START", "player")
    W.tick(0.05)
    t.eq(f.spell:GetText(), "Aimed Shot", "spell name")
    t.eq(f.icon:GetTexture(), 135130, "spell icon")
    near(f.cast:GetValue(), 2.95, "the cast ends 3s out")
    t.ok(f.remain:GetText() == "3.0" or f.remain:GetText() == "2.9", "time left")
    t.ok(f.drop:IsShown(), "a hairline from the cast's end through the lines")
    t.ok(f.lag:IsShown(), "latency at the cast's end")
    t.ok(f.queue:IsShown(), "spell queue window too")
    t.ok(f.lag:GetWidth() < f.queue:GetWidth(), "lag inside the queue band")
    r, g = ranged.windup:GetVertexColor()
    t.ok(r > 0.9 and g < 0.5, "clipped: wind-up red")
    W.tick(0.05, 20)
    t.ok(ranged.ghost:IsShown(), "where the shot lands instead")

    -- The cast lands: gold flash, then quiet
    W.units.player.cast = nil
    W.tick(0.1, 30)
    W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 19434)
    t.ok(M.state.ended and M.state.ended.kind == "done", "finished")
    t.ok(f.flash:GetAlpha() >= 0, "flash")
    W.fire("UNIT_SPELLCAST_STOP", "player")
    W.tick(0.1, 5)
    t.eq(f.spell:GetText(), "", "text gone after the flash")

    -- Interrupted: STOP arrives first, then INTERRUPTED
    W.units.player.cast = { name = "Aimed Shot", start = W.now * 1000, duration = 3000 }
    W.fire("UNIT_SPELLCAST_START", "player")
    W.tick(0.5)
    W.units.player.cast = nil
    W.fire("UNIT_SPELLCAST_STOP", "player")
    W.fire("UNIT_SPELLCAST_INTERRUPTED", "player")
    W.tick(0.05)
    t.eq(f.spell:GetText(), "Interrupted", "says why")
    near(M.state.ended.value, 2.5, "the red bar stays where the cast stood")
    local cr = f.cast:GetStatusBarColor()
    t.ok(cr > 0.9, "and turns red")
    W.tick(0.1, 8)
    t.eq(M.state.ended, nil, "then clears")
    -- A failed second press while casting leaves the cast alone.
    W.units.player.cast = { name = "Frostbolt", start = W.now * 1000, duration = 2000 }
    W.fire("UNIT_SPELLCAST_START", "player")
    W.fire("UNIT_SPELLCAST_FAILED", "player")
    t.eq(f.spell:GetText(), "Frostbolt", "failed press ignored mid-cast")
    W.units.player.cast = nil
    W.fire("UNIT_SPELLCAST_STOP", "player")

    -- Channels count down too, and end in the flash
    W.units.player.channel = { name = "Volley", start = W.now * 1000, duration = 6000 }
    W.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
    W.tick(0.05, 30)
    t.ok(M.state.cast and M.state.cast.channel, "channel")
    near(f.span, 6, "the width eases out to fit it")
    W.units.player.channel = nil
    W.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    t.eq(M.state.ended.kind, "stop", "a channel cut short just goes")
    W.units.player.channel = { name = "Volley", start = W.now * 1000, duration = 1000 }
    W.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
    W.tick(0.1, 10)
    W.units.player.channel = nil
    W.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    t.eq(M.state.ended.kind, "done", "one that ran its course flashes")

    -- Secret times: the bar runs on the duration object, nothing measured
    local obj = { kind = "duration" }
    local castInfo = UnitCastingInfo
    _G.UnitCastingDuration = function() return obj end
    W.Obj.SetTimerDuration = function(self, d) self.timer = d end
    _G.UnitCastingInfo = function(u)
      if u ~= "player" then return castInfo(u) end
      return "Multi-Shot", "Multi-Shot", 132330, W.secret(1), W.secret(2), false, "g", W.secret(false), 2643
    end
    W.fire("UNIT_SPELLCAST_START", "player")
    W.tick(0.05, 3)
    t.eq(f.cast.timer, obj, "bar driven by the duration object")
    t.ok(not f.drop:IsShown(), "no landing hairline without a readable end")
    _G.UnitCastingInfo, _G.UnitCastingDuration, W.Obj.SetTimerDuration = castInfo, nil, nil
    W.fire("UNIT_SPELLCAST_STOP", "player")

    -- A melee swing lands: a pulse at the now line
    W.fire("PLAYER_SWING", 0.2, 0)
    W.tick(0.05, 6)
    local mh = f.lanes.mainhand
    t.ok(mh.pulseAt ~= nil, "landing pulses")
    t.ok(mh.pulse:GetAlpha() > 0, "visible")

    -- Dual wield: an off-hand line appears; options hide lines
    W.speeds[2] = 1.8
    W.fire("UNIT_INVENTORY_CHANGED", "player")
    t.eq(#M.lines(), 3, "off-hand line with an off hand")
    t.ok(f.lanes.offhand.bar:IsShown(), "drawn")
    t.ok(E.set("timeline.ranged", false), "option set")
    t.ok(not f.lanes.ranged.bar:IsShown(), "ranged line off")
    E.set("timeline.ranged", true)
    W.speeds[2] = nil
    W.fire("UNIT_INVENTORY_CHANGED", "player")

    -- Out of range: the line dims, its label turns red
    W.fire("PLAYER_SWING_RANGE_UPDATE", 2, false, true)
    t.eq(K.range.ranged, "out", "out of range")
    W.fire("PLAYER_SWING_RANGE_UPDATE", 2, true, true)
    t.eq(K.range.ranged, nil, "back in range")

    -- In a dungeon the speeds can turn secret: the last plain ones stand in, the lines stay
    W.speeds = { W.secret(2.6), nil, W.secret(2.9) }
    W.fire("PLAYER_ENTERING_WORLD")
    t.eq(M.lines()[1], "ranged", "Auto Shot line kept with secret speeds")
    local _, _, rg = K.speeds()
    t.eq(rg, 2.9, "last plain ranged speed")
    W.fire("PLAYER_SWING", W.secret(2.9), 2)
    near(K.swings.ranged.land - W.now, 2.9, "a secret duration falls back to it")
    W.speeds = { 2.6, nil, 2.9 }
    -- Not a hunter, no wand read yet: a ranged swing brings its line
    local class = W.units.player.class
    W.units.player.class = "MAGE"
    W.speeds = { 2.6, nil, nil }
    K.swings.ranged = nil
    W.fire("PLAYER_ENTERING_WORLD")
    t.ok(not f.lanes.ranged.bar:IsShown(), "no wand line without a wand")
    W.fire("PLAYER_SWING", 1.5, 2)
    t.ok(f.lanes.ranged.bar:IsShown(), "a wand shot adds it")
    t.eq(f.lanes.ranged.label:GetText(), "WAND", "labelled")
    W.units.player.class = class
    W.speeds = { 2.6, nil, 2.9 }
    W.fire("PLAYER_ENTERING_WORLD")

    -- And it goes quiet after
    W.tick(0.25, 40)
    t.eq(f:GetAlpha(), 0, "fades out when idle")
  end,
}
