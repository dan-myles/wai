-- Boots the wai UI headless: the client stub (test/wow.lua), every suite's stubs (the client is one
-- world), wai's theme, its settings window and every hud/ file in TOC order, then a login with the UI on. Shared by the
-- test runner (test/ui.lua) and the layout renderer (test/render.lua).
-- Usage: local boot = dofile(dir .. "/test/boot.lua"); local env = boot(dir, { before = fn(W) })
return function(dir, opts)
  opts = opts or {}
  local W = dofile(dir .. "/test/wow.lua")
  if opts.screen then opts.screen(W) end

  local suites = {}
  local listing = io.popen('ls "' .. dir .. '/test/ui" 2>/dev/null')
  for file in listing:lines() do
    local name = file:match("^(.+)%.lua$")
    if name then suites[#suites + 1] = { name = name, def = assert(loadfile(dir .. "/test/ui/" .. file))() } end
  end
  listing:close()
  table.sort(suites, function(a, b) return a.name < b.name end)
  for _, s in ipairs(suites) do if s.def.stubs then s.def.stubs(W) end end
  if opts.before then opts.before(W) end

  -- The UI needs wai's theme, guard and settings window (its Interface pages live there); the chat
  -- plumbing has its own suite (headless.lua), so the chat-side calls wai's own pages make are stubs.
  local ns = {}
  W.errors = {}
  ns.core = {
    guard = function(fn) return function(...) local ok, err = xpcall(fn, debug.traceback, ...); if not ok then table.insert(W.errors, err) end end end,
    report = function(err) table.insert(W.errors, tostring(err)) end,
    note = function(text) W.notes = W.notes or {}; table.insert(W.notes, text) end,
    agent = function() return "claude" end, setAgent = function() end,
    track = function() return "stable" end, setTrack = function() end,
    lastContact = function() return nil end, pendingReports = function() return {} end,
    requestUpdate = function() end,
  }
  ns.ui = { show = function() end, isShown = function() return false end }
  ns.fishing = { on = function() return false end, quiet = function() return false end, setMode = function() end, setQuiet = function() end }
  _G.WaiDB = opts.db or { settings = {} }
  _G.WaiCharDB = { hud = { enabled = true, offered = true } }

  local failed = {}
  local function loadLua(file)
    local chunk, err = loadfile(dir .. "/" .. file)
    local ok = chunk ~= nil
    if ok then ok, err = pcall(chunk, "wai", ns) end
    if not ok then
      failed[#failed + 1] = file .. ": " .. tostring(err)
      if file:match("^hud/core/") or file == "theme.lua" or file == "settings.lua" then error("core failed to load: " .. file .. ": " .. tostring(err)) end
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
    if file == "theme.lua" or file == "settings.lua" then loadLua(file) elseif file:match("^hud/.*%.xml$") then loadXml(file) end
  end

  W.fire("ADDON_LOADED", "wai")
  W.fire("PLAYER_LOGIN")
  W.fire("PLAYER_ENTERING_WORLD", true, false)
  W.tick(0.1, 5)
  return { W = W, ns = ns, E = ns.E, suites = suites, failed = failed }
end
