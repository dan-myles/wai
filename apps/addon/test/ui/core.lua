-- The engine: profiles, option checks, movers, the agent's layout tokens, profile strings.
return {
  stubs = function(W)
    -- A module the core suite owns, so it doesn't depend on the real ones.
    W.coreProbe = { updates = 0 }
  end,
  run = function(t)
    local E, W = t.E, t.W
    local probe = E.module("probe", {
      label = "Probe",
      defaults = { size = 10, on = true, color = { 1, 0, 0 }, mode = "a" },
      options = { { title = "Probe", rows = {
        { key = "size", type = "range", min = 4, max = 40, step = 1, label = "Size" },
        { key = "on", type = "toggle", label = "On" },
        { key = "color", type = "color", label = "Colour" },
        { key = "mode", type = "select", values = { { "a", "A" }, { "b", "B" } }, label = "Mode" },
      } } },
    })
    function probe:Update() W.coreProbe.updates = W.coreProbe.updates + 1 end
    E.resetProfile("probe")
    probe.running = true

    -- Option checks
    t.ok(E.set("probe.size", 20), "set a number")
    t.eq(E.get("probe.size"), 20, "number stored")
    t.ok(W.coreProbe.updates >= 1, "module updated")
    t.ok(not E.set("probe.size", 99), "out of range refused")
    t.ok(not E.set("probe.size", "big"), "wrong type refused")
    t.ok(not E.set("probe.nope", 1), "unknown key refused")
    t.ok(not E.set("probe.mode", "z"), "unknown choice refused")
    t.ok(not E.set("probe.color", { 2, 0, 0 }), "bad colour refused")
    t.ok(E.set("probe.color", { 0, 1, 0 }), "colour ok")

    -- Only differences are saved
    E.save()
    local saved = WaiDB.hud.profiles[E.profileName()]
    t.eq(saved.probe.size, 20, "difference saved")
    t.eq(saved.probe.on, nil, "defaults not saved")

    -- Profiles: copy, switch back, delete
    t.ok(E.setProfile("Healer", "Default"), "new profile from Default")
    t.eq(E.get("probe.size"), 20, "copied")
    E.set("probe.size", 30)
    t.ok(E.setProfile("Default"), "back")
    t.eq(E.get("probe.size"), 20, "Default kept its own value")
    t.ok(E.deleteProfile("Healer"), "delete")

    -- Movers
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(120, 40)
    local m = E.mover(f, "Probe", "Probe frame", { "BOTTOM", "BOTTOM", 0, 40 })
    t.eq(m:GetPoint(1), "BOTTOM", "mover at its default")
    t.ok(E.set("movers.Probe", { "LEFT", "LEFT", 24, 0 }), "agent moves it")
    t.eq(select(4, m:GetPoint(1)), 24, "mover moved")
    t.eq(f:GetPoint(1), "LEFT", "frame follows the mover's anchor")
    t.ok(not E.set("movers.Nope", { "LEFT", "LEFT", 0, 0 }), "unknown mover refused")
    E.unlock(true)
    t.eq(m:GetAlpha(), 1, "edit mode shows movers")
    t.ok(#W.texts("^Edit mode$") == 1, "toolbar shown")
    W.combat(true)
    t.ok(not E.unlocked(), "combat locks movers")
    W.combat(false)

    -- [[layout:...]] bodies
    local problems = E.applyLayout("probe.size=12; probe.mode=b; movers.Probe=TOP,TOP,0,-80; probe.color=#C9A24B; probe.on=false")
    t.eq(#problems, 0, "layout applied: " .. table.concat(problems, ", "))
    t.eq(E.get("probe.size"), 12, "size via layout")
    t.eq(E.get("probe.mode"), "b", "choice via layout")
    t.eq(E.get("probe.on"), false, "boolean via layout")
    t.ok(math.abs(E.get("probe.color")[1] - 0xC9 / 255) < 0.001, "hex colour via layout")
    t.eq(m:GetPoint(1), "TOP", "mover via layout")
    problems = E.applyLayout("probe.size=500; nonsense")
    t.eq(#problems, 2, "bad parts reported")
    E.applyLayout("movers.Probe=reset")
    t.eq(m:GetPoint(1), "BOTTOM", "mover reset")

    -- What the agent reads
    local summary = E.describe()
    t.ok(summary:find("profile Default"), "summary names the profile")
    t.ok(summary:find("probe.size=12"), "summary lists changes: " .. summary)
    t.ok(summary:find("Probe=BOTTOM,BOTTOM,0,40"), "summary lists movers")
    local detail = E.describe("probe")
    t.ok(detail:find("probe.size range 4%-40 = 12"), "detail lists options: " .. detail)

    -- Profile strings round-trip, and junk is dropped
    local text = E.exportProfile()
    t.ok(text:match("^!wai1!"), "export prefix")
    E.set("probe.size", 33)
    local ok, name = E.importProfile(text)
    t.ok(ok, "import ok: " .. tostring(name))
    t.eq(E.get("probe.size"), 12, "imported values")
    t.ok(not E.importProfile("!wai1!{\"profile\":"), "damaged string refused")
    local hostile = E.encode({ name = "X", profile = { probe = { size = "big", mode = "b" }, junk = { a = 1 } } })
    t.ok(E.importProfile("!wai1!" .. hostile), "import with bad values")
    t.eq(E.get("probe.size"), 10, "bad value dropped")
    t.eq(E.get("probe.mode"), "b", "good value kept")
    E.setProfile("Default")

    -- wai's settings window: the Interface pages sit beside wai's own, and every page builds
    local S = t.ns.settings
    E.options()
    t.ok(_G.WaiSettings:IsShown() and S.page() == "ui", "E.options opens settings on Interface > General")
    t.ok(#W.texts("Use the wai UI") == 1, "general page")
    E.options()
    t.ok(not _G.WaiSettings:IsShown(), "a second call closes it")
    for _, mod in ipairs(E.list) do
      if mod.options then
        E.options(mod.name)
        t.eq(S.page(), "ui:" .. mod.name, "page for " .. mod.name)
        t.ok(#W.texts("^" .. mod.label:gsub("%p", "%%%0") .. "$") >= 1, mod.name .. " page titled")
      end
    end
    for _, id in ipairs({ "chat", "fun", "about", "dev", "ui" }) do
      S.open(id)
      t.eq(S.page(), id, "opens " .. id)
    end
    t.ok(#W.texts("^WAI$") == 1 and #W.texts("^INTERFACE$") == 1, "the nav groups wai and Interface")
    t.ok(#W.texts("^Bridge: ") == 1 and #W.texts("^wai ") >= 1, "footer: version and bridge")
    t.ok(#W.texts("Edit layout") == 1 and #W.texts("Keybind mode") == 1 and #W.texts("Run setup again") == 1, "the tools are buttons")

    -- Search filters rows across every page, and the nav down to the pages that have them
    S.search("killstreak")
    t.eq(S.page(), "fun", "jumps to the page with a match")
    t.ok(#W.texts("^Killstreaks$") == 1 and #W.texts("^TikTok mode$") == 0, "only matching rows show")
    t.ok(#W.texts("^Chat & agent$") == 0 and #W.texts("^INTERFACE$") == 0, "nav keeps only pages with matches")
    S.search("whisper")
    t.eq(S.page(), "chat", "wai's own page first")
    t.ok(#W.texts("^Whisper replies$") == 1 and #W.texts("^Typing speed$") == 0, "rows filtered")
    t.ok(#W.texts("^Chat$") == 1 and #W.texts("^INTERFACE$") == 1, "the chat part's whisper rows count too")
    S.search("only show")
    t.ok(S.page():match("^ui"), "finds Interface rows: " .. S.page())
    S.search("nameplates")
    S.open("ui:plates")
    local first = E.modules.plates.options[1].rows[1].label
    t.ok(#W.texts("^" .. first:gsub("%p", "%%%0") .. "$") >= 1, "a page's name matches the whole page")
    S.search("zzzz nothing")
    t.ok(#W.texts("Nothing matches") == 1, "empty state")
    S.search("")
    t.ok(#W.texts("^Fun$") == 1 and #W.texts("^INTERFACE$") == 1 and #W.texts("Nothing matches") == 0, "clearing brings everything back")
    t.ok(not _G.WaiSettingsSearch.keyboard, "the search box doesn't take the keyboard until clicked")
    _G.WaiSettings:Hide()

    -- Every part's switch on the General page turns it off and on again, shows its state and stores
    -- it per character (on is the default, stored as nothing).
    t.ns.settings.open("ui")
    local rows = {}
    for _, f in ipairs(W.frames) do
      if f.kind == "Button" and f.label and type(f.label.text) == "string" and f.Refresh and f.scripts and f.scripts.OnClick and f.parent and f.parent.spec and f.parent.spec.id == "ui" then
        rows[f.label.text] = rows[f.label.text] or f
      end
    end
    local checked = 0
    for _, m in ipairs(E.list) do
      local name = E.nameOf(m)
      local row = (m.options or m.Initialize) and name ~= "probe" and rows[m.label]
      if (m.options or m.Initialize) and name ~= "probe" then
        t.ok(row, "a switch for " .. name)
        t.ok(E.enabled(name), name .. " on to start")
        row.scripts.OnClick(row)
        t.ok(not E.enabled(name), name .. " switched off")
        t.eq(WaiCharDB.hud.modules[name], false, name .. " stored off")
        row.scripts.OnClick(row)
        t.ok(E.enabled(name), name .. " switched back on")
        t.eq(WaiCharDB.hud.modules[name], nil, name .. " stored as the default")
        checked = checked + 1
      end
    end
    t.ok(checked > 10, "every part's switch checked: " .. checked)
    -- The same through the engine, as the agent's layout tokens do.
    E.setEnabled("worldmap", false)
    E.setEnabled("worldmap", true)
    t.ok(E.enabled("worldmap"), "setEnabled turns a part back on")
    _G.WaiSettings:Hide()

    -- Combat queue
    W.combat(true)
    local ran = false
    E.afterCombat("probe", function() ran = true end)
    t.ok(not ran, "waits for combat")
    W.combat(false)
    t.ok(ran, "runs after combat")
  end,
}
