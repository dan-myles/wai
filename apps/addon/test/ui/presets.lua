-- The setup's layout presets and the agent's view, against the real modules.
return {
  run = function(t)
    local E, W = t.E, t.W
    for _, p in ipairs(E.presets) do
      local problems = E.applyLayout(p.layout)
      t.eq(#problems, 0, p.id .. " preset applies: " .. table.concat(problems, "; "))
    end
    t.eq(E.get("units.party.width"), 200, "healer party width")
    t.eq(E.movers.Party:GetPoint(1), "BOTTOM", "healer party in the middle")
    E.applyLayout(E.presets[1].layout)
    t.eq(E.get("units.party.width"), E.defaults.units.party.width, "solo resets units")
    t.eq(E.movers.Party:GetPoint(1), "LEFT", "solo party back on the left")

    -- Every part describes its options for the agent, and every option has a label and a default.
    for _, m in ipairs(E.list) do
      local name = E.nameOf(m)
      t.ok(E.describe(name):find(m.label, 1, true), name .. " describes itself")
      for _, group in ipairs(m.options or {}) do
        for _, row in ipairs(group.rows or {}) do
          t.ok(row.label and row.label ~= "", name .. "." .. row.key .. " has a label")
          t.ok(E.get(name .. "." .. row.key) ~= nil, name .. "." .. row.key .. " has a default")
        end
      end
    end
    local summary = E.describe()
    t.ok(summary:find("movers"), "summary lists movers")
    t.ok(#summary < 3000, "summary fits one answer: " .. #summary)

    -- Setup card
    E.install()
    t.ok(#W.texts("Solo & dungeons") == 1 and #W.texts("Healer") >= 1, "setup shows presets")
    _G.WaiUISetup:Hide()
  end,
}
