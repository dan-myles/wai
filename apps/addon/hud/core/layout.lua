-- How wai (the agent) reads and changes the UI. It asks the game for the layout (the `layout` game
-- query, describe() below) and changes it with a [[layout:...]] token in a finished reply, applied
-- here through the same E.set() the settings window uses, so it can't set anything a player couldn't.
--
--   [[layout:unitframes.party.width=180; movers.Party=LEFT,LEFT,24,0; plates.debuffs.onlyMine=true]]
--   [[layout:profile=Healer from Default]]   switch to a profile, creating it as a copy
--   [[layout:reset=plates]]              a module's defaults (reset=all for everything)
--   [[layout:edit=on]]                       open edit mode for the player to drag things
--   [[layout:enable=bags]] / disable=...     which parts run (after /reload)

local _, ns = ...
local E = ns.E

-- "true" / "12" / "#C9A24B" / "0.2,0.4,1" / "Some text" -> a Lua value.
local function parse(raw)
    local v = strtrim(raw)
    if v == "true" then return true end
    if v == "false" then return false end
    local n = tonumber(v)
    if n then return n end
    local hex = v:match("^#(%x%x%x%x%x%x)$")
    if hex then return E.T.hex(hex) end
    if v:match("^[%d%.]+,[%d%.]+,[%d%.]+,?[%d%.]*$") then
        local c = {}
        for part in v:gmatch("[^,]+") do c[#c + 1] = tonumber(part) end
        return c
    end
    return (v:gsub('^"(.*)"$', "%1"))
end

-- "LEFT,LEFT,24,0" -> { "LEFT", "LEFT", 24, 0 }; "reset" -> false (back to the default spot).
local function parseMover(raw)
    local v = strtrim(raw)
    if v == "reset" or v == "false" then return false end
    local p, r, x, y = v:match("^(%u+),(%u+),(-?[%d%.]+),(-?[%d%.]+)$")
    if not p then
        p, x, y = v:match("^(%u+),(-?[%d%.]+),(-?[%d%.]+)$")
        r = p
    end
    if not p then return v end
    return { p, r, tonumber(x), tonumber(y) }
end

-- Applies one [[layout:...]] body. Returns a list of problems (empty when all went in).
function E.applyLayout(body)
    local problems = {}
    local reload = false
    for part in (body .. ";"):gmatch("([^;]+);") do
        local key, raw = part:match("^%s*([%w_%.]+)%s*=%s*(.-)%s*$")
        local ok, err = true, nil
        if not key then
            ok, err = false, "can't read \"" .. strtrim(part) .. "\""
        elseif key == "profile" then
            local name, from = raw:match("^(.-)%s+from%s+(.+)$")
            ok, err = E.setProfile(name or raw, from)
        elseif key == "reset" then
            ok, err = E.resetProfile(raw ~= "all" and raw or nil)
        elseif key == "edit" then
            E.unlock(raw ~= "off")
        elseif key == "enable" or key == "disable" then
            if raw == "ui" or raw == "all" then
                E.setEnabled(nil, key == "enable")
            elseif E.modules[raw] then
                E.setEnabled(raw, key == "enable")
            else
                ok, err = false, "no part of the UI is called " .. raw
            end
            reload = ok
        elseif key:match("^movers%.") then
            ok, err = E.set(key, parseMover(raw))
        else
            ok, err = E.set(key, parse(raw))
        end
        if not ok then problems[#problems + 1] = err end
    end
    if reload then E.print("Type /reload to apply that.") end
    for _, p in ipairs(problems) do E.print(p) end
    return problems
end

local function show(v)
    if type(v) == "table" then
        if type(v[1]) == "number" then
            return ("#%02X%02X%02X"):format(v[1] * 255 + 0.5, v[2] * 255 + 0.5, v[3] * 255 + 0.5)
        end
        local parts = {}
        for _, x in ipairs(v) do parts[#parts + 1] = tostring(x) end
        return table.concat(parts, ",")
    end
    return tostring(v)
end

local function flatten(t, prefix, out)
    for k, v in pairs(t) do
        local path = prefix .. "." .. k
        if type(v) == "table" and v[1] == nil then flatten(v, path, out) else out[#out + 1] = path .. "=" .. show(v) end
    end
    return out
end

-- What the agent sees. No name: the profile, the parts, what differs from the defaults and where
-- everything is. With a module's name: every option it has, with limits and current values.
function E.describe(name)
    if not E.db then return "The wai UI hasn't loaded yet." end
    if name and name ~= "" then
        local m = E.modules[name]
        if not m then return "No part of the UI is called " .. name .. "." end
        local lines = { ("%s (%s), %s"):format(m.label, E.nameOf(m), E.enabled(E.nameOf(m)) and "on" or "off") }
        for _, group in ipairs(m.options or {}) do
            lines[#lines + 1] = "# " .. group.title
            for _, row in ipairs(group.rows or {}) do
                local path = E.nameOf(m) .. "." .. row.key
                local limits = ""
                if row.min then limits = (" %s-%s"):format(row.min, row.max) end
                if row.values then
                    local vs = {}
                    for _, v in ipairs(row.values) do vs[#vs + 1] = tostring(v[1]) end
                    limits = " " .. table.concat(vs, "|")
                end
                lines[#lines + 1] = ("%s %s%s = %s (%s)"):format(path, row.type, limits, show(E.get(path)), row.label)
            end
        end
        return table.concat(lines, "\n")
    end
    local parts = {}
    for _, m in ipairs(E.list) do parts[#parts + 1] = E.nameOf(m) .. (E.enabled(E.nameOf(m)) and "" or " (off)") end
    local lines = {
        ("wai UI %s, profile %s (profiles: %s)"):format(E.enabled() and "on" or "off (the default UI is showing)", E.profileName(), table.concat(E.profiles(), ", ")),
        "parts: " .. table.concat(parts, ", "),
        ("screen %dx%d, UI scale %.2f"):format(UIParent:GetWidth(), UIParent:GetHeight(), UIParent:GetScale()),
    }
    local changed = {}
    for _, m in ipairs(E.list) do
        local d = E.diff(E.db[E.nameOf(m)], E.defaults[E.nameOf(m)])
        if d then flatten(d, E.nameOf(m), changed) end
    end
    lines[#lines + 1] = "changed from defaults: " .. (#changed > 0 and table.concat(changed, "; ") or "nothing")
    local movers = {}
    for mname, m in pairs(E.movers) do
        local p = m.pos or m.default
        movers[#movers + 1] = ("%s=%s,%s,%d,%d %dx%d"):format(mname, p[1], p[2], p[3], p[4], m:GetWidth(), m:GetHeight())
    end
    table.sort(movers)
    lines[#lines + 1] = "movers (point,relativePoint,x,y size): " .. table.concat(movers, "; ")
    return table.concat(lines, "\n")
end

-- Profile strings -------------------------------------------------------------------------------------
-- Profiles travel as "!wai1!" + a small JSON-like encoding, never as code: importing runs nothing.

local function encode(v)
    local t = type(v)
    if t == "number" then return (("%.4f"):format(v):gsub("%.?0+$", "")) end
    if t == "boolean" then return tostring(v) end
    if t == "string" then return '"' .. v:gsub('[\\"]', "\\%0") .. '"' end
    local parts = {}
    if v[1] ~= nil then
        for _, x in ipairs(v) do parts[#parts + 1] = encode(x) end
        return "[" .. table.concat(parts, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(keys) do parts[#parts + 1] = encode(tostring(k)) .. ":" .. encode(v[k]) end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function decode(s)
    local i = 1
    local value
    local function ws() i = s:find("%S", i) or #s + 1 end
    local function str()
        local out, j = {}, i + 1
        while j <= #s do
            local ch = s:sub(j, j)
            if ch == "\\" then
                out[#out + 1] = s:sub(j + 1, j + 1)
                j = j + 2
            elseif ch == '"' then
                i = j + 1
                return table.concat(out)
            else
                out[#out + 1] = ch
                j = j + 1
            end
        end
        error("unfinished text")
    end
    function value()
        ws()
        local ch = s:sub(i, i)
        if ch == "{" or ch == "[" then
            local close, t, n = ch == "{" and "}" or "]", {}, 0
            i = i + 1
            ws()
            if s:sub(i, i) == close then
                i = i + 1
                return t
            end
            while true do
                if close == "}" then
                    ws()
                    local k = str()
                    ws()
                    if s:sub(i, i) ~= ":" then error("expected :") end
                    i = i + 1
                    t[tonumber(k) or k] = value()
                else
                    n = n + 1
                    t[n] = value()
                end
                ws()
                local sep = s:sub(i, i)
                i = i + 1
                if sep == close then return t end
                if sep ~= "," then error("expected , or " .. close) end
            end
        end
        if ch == '"' then return str() end
        local word = s:match("^[%w%.%-]+", i)
        if not word then error("unexpected " .. ch) end
        i = i + #word
        if word == "true" then return true end
        if word == "false" then return false end
        local n = tonumber(word)
        if not n then error("unexpected " .. word) end
        return n
    end
    local ok, out = pcall(value)
    if not ok then return nil, out end
    return out
end
E.encode, E.decode = encode, decode

function E.exportProfile()
    E.save()
    return "!wai1!" .. encode({ name = E.profileName(), profile = WaiDB.hud.profiles[E.profileName()] or {} })
end

-- Imports a profile string as a new profile and switches to it. Unknown settings are dropped.
function E.importProfile(text)
    local body = tostring(text or ""):match("^%s*!wai1!(.+)$")
    if not body then return false, "that isn't a wai UI profile" end
    local data, err = decode(body)
    if type(data) ~= "table" or type(data.profile) ~= "table" then return false, "the profile is damaged: " .. tostring(err) end
    local name = tostring(data.name or "Imported")
    while WaiDB.hud.profiles[name] do name = name .. "+" end
    local clean = {}
    -- Keep only settings that exist, with the right types.
    local function keep(t, prefix)
        for k, v in pairs(t) do
            local path = prefix == "" and tostring(k) or prefix .. "." .. k
            if type(v) == "table" and v[1] == nil and not path:match("^movers%.") then
                keep(v, path)
            elseif path:match("^movers%.") or E.check(path, v) then
                local parent, key = E.walk(clean, path, true)
                parent[key] = v
            end
        end
    end
    keep(data.profile, "")
    WaiDB.hud.profiles[name] = clean
    E.setProfile(name)
    return true, name
end
