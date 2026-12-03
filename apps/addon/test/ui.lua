-- Headless tests for the wai UI (hud/) against the client stub in test/wow.lua.
-- Usage: luajit test/ui.lua <addonDir> [suite]
--
-- Each test/ui/<suite>.lua returns { stubs = function(W) end, run = function(t) end }. test/boot.lua
-- runs every suite's stubs (the client is one world), loads the addon and logs in with the UI on;
-- then each suite runs. t has W (the stub), ns, E (the engine) and ok/eq assertions.
local dir = arg[1] or "."
local only = arg[2]
local say = function(s) io.write(s, "\n") end -- the stub captures print
local env = dofile(dir .. "/test/boot.lua")(dir)
local W, ns, E, suites, failedFiles = env.W, env.ns, env.E, env.suites, env.failed

local failures = 0

-- Secret values the stub can't catch: in the client, `a and UnitPower(u) or b` truth-tests a
-- secret, and comparing one (even with nil) throws. Flag those shapes in the source.
local RISKY = {
  { "Unit[HP]%a*%b()%s*[<>~=]=?", "compares a health/power value that can be secret" },
  -- Text widths can come back secret (a label near a secret name, in instances): maths on one throws
  -- "numeric conversion on a secret number value". Use M.textWidth or check issecretvalue first.
  { "math%.%a+%([^)]*GetStringWidth%(", "does maths on a text width that can be secret", only = { "hud/units/", "hud/bars/", "hud/auras/", "hud/maps/" } },
  -- A unit's level, health or power formatted with %d throws when it's secret.
  { ":format%([^)]*Unit%a+%(", "formats a unit value that can be secret" },
  -- Plates draw auras with the client's AuraContainer; reading aura data there errors in combat
  -- ("Auras cannot be accessed when secret while tainted").
  { "C_UnitAuras%.Get%a*Aura", "reads aura data on a plate (use the AuraContainer)", only = { "hud/plates/" } },
}
-- Aura fields that are secret in combat: only ever through plain() before anything tests them.
local AURA_FIELDS = { "applications", "dispelName", "expirationTime", "canActivePlayerDispel" }
for _, api in ipairs({ "UnitHealth%a*", "UnitPower%a*", "UnitIs%a+", "UnitReaction", "UnitThreat%a*", "UnitInRange", "UnitCanAttack", "UnitClass%a*" }) do
  RISKY[#RISKY + 1] = { "and%s+" .. api .. "%b()%s+or", "truth-tests a unit value that can be secret" }
end
local scan = io.popen('find "' .. dir .. '/hud" -name "*.lua"')
for path in scan:lines() do
  local n = 0
  for line in io.lines(path) do
    n = n + 1
    local code = line:gsub("%-%-.*$", "")
    local rel = path:gsub("^.-/hud/", "hud/")
    for _, r in ipairs(RISKY) do
      local applies = not r.only
      for _, prefix in ipairs(r.only or {}) do
        if rel:sub(1, #prefix) == prefix then applies = true end
      end
      if applies and code:find(r[1]) then
        say(("FAIL secret %s:%d %s: %s"):format(path:gsub("^.-/hud/", "hud/"), n, r[2], strtrim(line)))
        failures = failures + 1
      end
    end
    for _, field in ipairs(AURA_FIELDS) do
      for at in code:gmatch("()[%w_]+%." .. field .. "%f[^%w_]") do
        if not code:sub(1, at - 1):find("plain%($") then
          say(("FAIL secret %s:%d uses the secret aura field %s without plain(): %s"):format(rel, n, field, strtrim(line)))
          failures = failures + 1
        end
      end
    end
  end
end
scan:close()
-- Nothing may take the keyboard at login: it would block movement, chat and keybinds.
local eaters = W.keyEaters()
if #eaters > 0 then
  say("FAIL keyboard: visible frames swallow every key at login: " .. table.concat(eaters, ", "))
  failures = failures + 1
end
-- Running one suite (named like its hud/ folder) only fails on that folder's files.
for _, f in ipairs(failedFiles) do
  if not only or f:match("^hud/" .. only .. "/") then
    say("FAIL load " .. f)
    failures = failures + 1
  end
end
for _, s in ipairs(suites) do
  if not only or s.name == only then
    local t = { W = W, ns = ns, E = E, name = s.name, dir = dir }
    function t.ok(cond, msg) if not cond then error(msg or "assertion failed", 2) end end
    function t.eq(a, b, msg) if a ~= b then error(("%s: expected %s, got %s"):format(msg or "values differ", tostring(b), tostring(a)), 2) end end
    local before = #W.errors
    local ok, err = xpcall(function()
      s.def.run(t)
      local eaters = W.keyEaters()
      if #eaters > 0 then error("frames left swallowing the keyboard: " .. table.concat(eaters, ", ")) end
    end, debug.traceback)
    if ok and #W.errors > before then ok, err = false, "a guarded handler threw:\n" .. table.concat(W.errors, "\n", before + 1) end
    if ok then
      say("ok   " .. s.name)
    else
      failures = failures + 1
      say("FAIL " .. s.name .. "\n" .. tostring(err))
    end
  end
end
if #W.errors > 0 then
  say("errors during login:\n" .. table.concat(W.errors, "\n"))
  if not only then failures = failures + 1 end
end
if failures > 0 then os.exit(1) end
say("ui ok")
