-- Info: each datatext renders from stubbed client data, gold session maths, the strip and left panel,
-- the XP bar, and options re-applying. Client calls are overridden inside run (and put back), so
-- other suites' stubs don't change these numbers.
return {
  stubs = function(W)
    _G.GetInventoryItemDurability = _G.GetInventoryItemDurability or function() return nil end
    _G.UnitXP = _G.UnitXP or function() return 0 end
    _G.UnitXPMax = _G.UnitXPMax or function() return 1 end
    _G.GetXPExhaustion = _G.GetXPExhaustion or function() return nil end
  end,

  run = function(t)
    local E, W = t.E, t.W
    local M = E.modules.info
    t.ok(M.running, "info module running")

    local saved = {}
    local function stub(name, fn)
      if saved[name] == nil then saved[name] = _G[name] or false end
      _G[name] = fn
    end
    local function restore()
      for name, fn in pairs(saved) do _G[name] = fn or nil end
    end

    local durability = { [1] = { 86, 100 }, [5] = { 90, 100 }, [16] = { 110, 110 } }
    stub("GetInventoryItemDurability", function(slot) local d = durability[slot]; if d then return d[1], d[2] end end)
    stub("GetInventoryItemLink", function(_, slot) return "|cffffffff|Hitem:" .. slot .. "|h[Item " .. slot .. "]|h|r" end)
    stub("GetFramerate", function() return 59.6 end)
    stub("GetNetStats", function() return 0, 0, 48, 52 end)
    stub("C_Container", { GetContainerNumFreeSlots = function(bag) return bag == 0 and 7 or bag == 1 and 4 or 0, bag == 2 and 1 or 0 end, GetContainerNumSlots = function() return 16 end })
    stub("UnitXP", function() return 1000 end)
    stub("UnitXPMax", function() return 4000 end)
    stub("GetXPExhaustion", function() return 500 end)
    stub("GetMaxPlayerLevel", function() return 60 end)

    -- Each datatext renders a value from the stubs
    local D = M.texts
    t.eq(D.gold.value(M.db), "14g 32s", "gold")
    t.eq((D.durability.value(M.db)), "86%", "durability: worst item")
    t.eq(D.system.value(M.db), "60 fps · 48ms", "fps and latency")
    t.eq((D.bags.value(M.db)), "11 free", "free slots in general bags only")
    t.eq(D.xp.value(M.db), "XP 25% · R 12%", "xp datatext")
    t.eq(D.coords.value(M.db), "36.0, 49.0", "coordinates")
    t.eq(D.zone.value(M.db), "Astranaar", "zone")
    stub("GetInventoryItemTexture", function() return nil end)
    stub("GetInventoryItemCount", function() return 1 end)
    t.eq(D.ammo.value(M.db), "Ammo 0", "hunter ammo (none equipped)")
    stub("GetInventoryItemTexture", function(_, slot) return slot == 0 and 132382 or nil end)
    stub("GetInventoryItemCount", function() return 812 end)
    t.eq(D.ammo.value(M.db), "Ammo 812", "hunter ammo")
    -- Fishing reads fishing.lua (loaded by the chat side, so faked here); its click toggles the mode.
    t.eq(D.fishing.value(M.db), "No fishing", "no fishing module")
    local mode, skill = false, { rank = 75, max = 75, mod = 0 }
    t.ns.fishing = {
      skill = function() return skill end, pole = function() return "Fishing Pole", true end,
      lure = function() return nil end, clock = function(s) return s .. "s" end,
      on = function() return mode end, setMode = function(on) mode = on end,
    }
    local value, tint = D.fishing.value(M.db)
    t.eq(value, "Fishing 75/75", "fishing skill")
    t.ok(tint and tint[1] > 0.8 and tint[2] < 0.6, "orange at the cap")
    skill = { rank = 40, max = 75, mod = 25 }
    t.eq((D.fishing.value(M.db)), "Fishing 40/75", "fishing below cap")
    D.fishing.tooltip(WaiInfoInfoStrip)
    D.fishing.click()
    t.ok(mode, "click turns fishing mode on")
    t.ns.fishing = nil
    t.eq(D.rep.value(M.db), "No faction", "no watched faction")
    stub("GetWatchedFactionInfo", function() return "Darnassus", 5, 3000, 9000, 4500 end)
    t.eq(D.rep.value(M.db), "Darnassus 25%", "watched faction")
    t.eq(D.guild.value(M.db), "No guild", "no guild")
    t.eq(D.played.value(M.db), "Played ?", "played before asking")
    W.fire("TIME_PLAYED_MSG", 90000, 3600)
    t.eq(D.played.value(M.db), "Played 1d 1h", "played after the answer")
    E.set("info.clock.realm", true)
    t.eq(D.clock.value(M.db), "21:47", "realm clock")
    E.set("info.clock.hours24", false)
    t.eq(D.clock.value(M.db), "9:47 PM", "12-hour clock")

    -- Durability red under 25%
    durability[5] = { 20, 100 }
    local text, color = D.durability.value(M.db)
    t.eq(text, "20%", "worst item drives it")
    t.ok(color and color[1] > 0.9 and color[2] < 0.5, "red under 25%")

    -- The strip is off by default (nothing floats at the bottom right); turned on, it shows them.
    M.refresh()
    t.ok(not WaiInfoInfoStrip:IsShown(), "strip off by default")
    t.eq(#W.texts("^14g 32s$"), 0, "no gold on screen while off")
    t.ok(E.set("info.strip.enabled", true), "turn the strip on")
    t.ok(WaiInfoInfoStrip:IsShown(), "strip shown")
    t.eq(#W.texts("^14g 32s$"), 1, "gold on screen")
    t.eq(#W.texts("^20%%$"), 1, "durability on screen")
    t.eq(#W.texts("^60 fps · 48ms$"), 1, "system on screen")
    t.eq(#W.texts("^11 free$"), 1, "bags on screen")
    t.ok(not WaiInfoInfoLeft:IsShown(), "left panel off by default")
    local items = WaiInfoInfoStrip.items
    t.eq(items[1].inner:GetPoint(1), "LEFT", "first slot hugs the left")
    t.eq(items[4].inner:GetPoint(1), "RIGHT", "last slot hugs the right")
    t.ok(not items[5]:IsShown(), "empty slot hidden")
    t.ok(items[1].glyphs.coin and items[1].glyphs.coin:IsShown(), "gold glyph")

    -- Gold: session maths and per-character totals
    t.eq(M.goldSession(), 0, "no change yet")
    stub("GetMoney", function() return 143232 + 10500 end)
    W.fire("PLAYER_MONEY")
    t.eq(M.goldSession(), 10500, "session profit")
    t.eq(M.money(M.goldSession()), "1g 5s", "profit formatted")
    t.eq(M.money(-205), "-2s 5c", "loss formatted")
    t.eq(M.money(12345678), "1,234g 56s", "thousands grouped")
    t.eq(WaiDB.hudGold.Forever.Sylvaeth.money, 153732, "this character's gold stored")
    WaiDB.hudGold.Forever.Alt = { money = 50000, class = "MAGE" }
    items[1].scripts.OnEnter(items[1]) -- tooltip with totals, no errors
    items[1].scripts.OnLeave(items[1])
    t.eq(#W.texts("^15g 37s$"), 1, "strip follows PLAYER_MONEY")

    -- Clicks
    local opened = 0
    stub("ToggleAllBags", function() opened = opened + 1 end)
    items[1].scripts.OnClick(items[1], "LeftButton")
    t.eq(opened, 1, "gold opens bags")
    stub("ToggleCharacter", function(tab) W.charTab = tab end)
    items[2].scripts.OnClick(items[2], "LeftButton")
    t.eq(W.charTab, "PaperDollFrame", "durability opens the character sheet")
    stub("UpdateAddOnMemoryUsage", function() W.memMeasured = (W.memMeasured or 0) + 1 end)
    stub("GetAddOnMemoryUsage", function(i) return ({ 2048, 300 })[i] end)
    stub("C_AddOns", setmetatable({ GetNumAddOns = function() return 2 end, GetAddOnInfo = function(i) return "a" .. i, ({ "wai", "Bagnon" })[i] end }, { __index = C_AddOns }))
    t.eq(W.memMeasured, nil, "memory not measured until asked")
    items[3].scripts.OnEnter(items[3])
    t.eq(W.memMeasured, 1, "memory measured on hover")
    items[3].scripts.OnLeave(items[3])
    items[3].scripts.OnClick(items[3], "LeftButton")
    t.ok(WaiInfoMemory:IsShown(), "fps opens the memory list")
    t.ok(WaiInfoMemory.names:GetText():find("^wai\nBagnon"), "biggest first")
    t.eq(WaiInfoMemory.values:GetText(), "2.0 MB\n300 KB", "sizes")
    items[3].scripts.OnClick(items[3], "LeftButton")
    t.ok(not WaiInfoMemory:IsShown(), "click again closes it")

    -- XP bar: on by default, filled from the stubs
    t.ok(WaiInfoXPBar:IsShown(), "xp bar on by default (nothing else shows XP)")
    t.ok(E.movers.XPBar and E.movers.RepBar and E.movers.InfoStrip and E.movers.InfoLeft, "movers exist")
    t.eq(E.movers.XPBar:GetPoint(1), "BOTTOM", "xp bar at the bottom")
    E.set("info.xp.enabled", true)
    local bar = WaiInfoXPBar
    t.ok(bar:IsShown(), "xp bar on")
    t.eq(bar.bar:GetValue(), 1000, "xp value")
    t.eq(select(2, bar.bar:GetMinMaxValues()), 4000, "xp max")
    t.ok(bar.extra:IsShown(), "rested stretch shown")
    t.eq(bar.extra:GetWidth(), 50 * E.get("info.xp.width") / 400, "rested stretch width")
    t.ok(bar.text:GetText():find("Level 34 · 1,000 / 4,000 %(25%%%) · Rested 12%%"), "xp text: " .. bar.text:GetText())
    t.ok(not bar.text:IsShown(), "text hidden until hover")
    bar.scripts.OnEnter(bar)
    t.ok(bar.text:IsShown(), "text on hover")
    bar.scripts.OnLeave(bar)
    E.set("info.bars.text", "always")
    t.ok(bar.text:IsShown(), "text always")
    stub("UnitLevel", function() return 60 end)
    M.updateBars()
    t.ok(not bar:IsShown(), "hidden at the level cap")
    saved.UnitLevel, _G.UnitLevel = nil, saved.UnitLevel

    -- Reputation bar follows the watched faction
    W.fire("UPDATE_FACTION")
    t.ok(WaiInfoRepBar:IsShown(), "rep bar shown when watching")
    t.eq(WaiInfoRepBar.bar:GetValue(), 1500, "rep progress")
    stub("GetWatchedFactionInfo", function() return nil end)
    W.fire("UPDATE_FACTION")
    t.ok(not WaiInfoRepBar:IsShown(), "rep bar hidden when not watching")
    t.ok(not WaiInfoHonorBar:IsShown(), "no honor bar on this client")

    -- Options re-apply
    E.set("info.strip.slot1", "clock")
    t.eq(items[1].id, "clock", "slot 1 now the clock")
    t.ok(items[1].glyphs.clock:IsShown() and not items[1].glyphs.coin:IsShown(), "glyph swapped")
    E.set("info.strip.slot5", "zone")
    t.ok(items[5]:IsShown(), "fifth slot filled")
    E.set("info.left.enabled", true)
    t.ok(WaiInfoInfoLeft:IsShown(), "left panel on")
    t.eq(#W.texts("^36.0, 49.0$"), 1, "left panel shows coordinates")
    E.set("info.strip.width", 400)
    t.eq(WaiInfoInfoStrip:GetWidth(), 400, "strip resized")
    E.set("info.size", 13)
    t.eq(WaiInfoInfoStrip:GetHeight(), 18, "height follows text size")
    E.set("info.glyphs", false)
    t.ok(not items[1].glyphs.clock:IsShown(), "glyphs off")
    t.ok(not E.set("info.strip.slot1", "nonsense"), "unknown datatext refused")
    E.set("info.strip.enabled", false)
    t.ok(not WaiInfoInfoStrip:IsShown(), "strip off")
    -- Back to the defaults key by key (E.resetProfile would re-run every other part too).
    for k, v in pairs(E.defaults.info) do t.ok(E.set("info." .. k, v), "reset " .. k) end
    t.ok(not WaiInfoInfoStrip:IsShown() and WaiInfoXPBar:IsShown(), "reset re-applies")
    restore()
  end,
}
