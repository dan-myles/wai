-- Headless tests for the wai UI (hud/) against the client stub in test/wow.lua.
-- Usage: luajit test/ui.lua <addonDir> [suite]
--
-- Each test/ui/<suite>.lua returns { stubs = function(W) end, run = function(t) end }. Every suite's
-- stubs run first (the client is one world), then the addon loads and logs in with the UI on, then
-- each suite runs. t has W (the stub), ns, E (the engine) and ok/eq assertions.
local dir = arg[1] or "."
local only = arg[2]
local say = function(s) io.write(s, "\n") end -- the stub captures print
local W = dofile(dir .. "/test/wow.lua")

local suites = {}
local listing = io.popen('ls "' .. dir .. '/test/ui" 2>/dev/null')
for file in listing:lines() do
  local name = file:match("^(.+)%.lua$")
  if name then suites[#suites + 1] = { name = name, def = assert(loadfile(dir .. "/test/ui/" .. file))() } end
end
listing:close()
table.sort(suites, function(a, b) return a.name < b.name end)
for _, s in ipairs(suites) do if s.def.stubs then s.def.stubs(W) end end

-- The UI only needs wai's theme and guard; the chat plumbing has its own suite (headless.lua).
local ns = {}
W.errors = {}
ns.core = {
  guard = function(fn) return function(...) local ok, err = xpcall(fn, debug.traceback, ...); if not ok then table.insert(W.errors, err) end end end,
  report = function(err) table.insert(W.errors, tostring(err)) end,
  note = function(text) W.notes = W.notes or {}; table.insert(W.notes, text) end,
}
_G.WaiDB = { settings = {} }
_G.WaiCharDB = { hud = { enabled = true, offered = true } }

local failedFiles = {}
local function loadLua(file)
  local chunk, err = loadfile(dir .. "/" .. file)
  local ok = chunk ~= nil
  if ok then ok, err = pcall(chunk, "wai", ns) end
  if not ok then
    failedFiles[#failedFiles + 1] = file .. ": " .. tostring(err)
    if file:match("^hud/core/") or file == "theme.lua" then error("core failed to load: " .. file .. ": " .. tostring(err)) end
  end
end
-- Like the client: <Script file> runs a Lua file, <Include file> another XML, both relative.
local function loadXml(file)
  local base = file:match("^(.*/)") or ""
  local f = assert(io.open(dir .. "/" .. file), "missing " .. file)
  local xml = f:read("*a")
  f:close()
  for tag, path in xml:gmatch("<(%a+)%s+file=\"([^\"]+)\"") do
    path = base .. path:gsub("\\", "/")
    if tag == "Script" then loadLua(path) elseif tag == "Include" then loadXml(path) end
  end
end
for line in io.lines(dir .. "/wai.toc") do
  local file = line:gsub("\\", "/")
  if file == "theme.lua" then loadLua(file) elseif file:match("^hud/.*%.xml$") then loadXml(file) end
end
local E = ns.E

W.fire("ADDON_LOADED", "wai")
W.fire("PLAYER_LOGIN")
W.fire("PLAYER_ENTERING_WORLD", true, false)
W.tick(0.1, 5)

local failures = 0

-- Secret values the stub can't catch: in the client, `a and UnitPower(u) or b` truth-tests a
-- secret, and comparing one (even with nil) throws. Flag those shapes in the source.
local RISKY = { { "Unit[HP]%a*%b()%s*[<>~=]=?", "compares a health/power value that can be secret" } }
for _, api in ipairs({ "UnitHealth%a*", "UnitPower%a*", "UnitIs%a+", "UnitReaction", "UnitThreat%a*", "UnitInRange", "UnitCanAttack", "UnitClass%a*" }) do
  RISKY[#RISKY + 1] = { "and%s+" .. api .. "%b()%s+or", "truth-tests a unit value that can be secret" }
end
local scan = io.popen('find "' .. dir .. '/hud" -name "*.lua"')
for path in scan:lines() do
  local n = 0
  for line in io.lines(path) do
    n = n + 1
    local code = line:gsub("%-%-.*$", "")
    for _, r in ipairs(RISKY) do
      if code:find(r[1]) then
        say(("FAIL secret %s:%d %s: %s"):format(path:gsub("^.-/hud/", "hud/"), n, r[2], strtrim(line)))
        failures = failures + 1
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
    local t = { W = W, ns = ns, E = E, name = s.name }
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
