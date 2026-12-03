-- Generates hud/worldmap/data.lua from the game's own files:
--   - every zone map's explored-area pieces (where each sits on its zone's art and its texture files).
--     The client only hands addons the pieces you've explored (C_MapExplorationInfo); the stitched map
--     needs all of them to draw the land you haven't seen, dimmed.
--   - the minimap texture of every terrain tile of Eastern Kingdoms (map 0) and Kalimdor (map 1), drawn
--     at the closest zoom for street-level detail. A continent's WDT lists them: its MAIN chunk says
--     which of the 64x64 tiles have terrain, its MAID chunk gives each tile's files (the eighth is its
--     minimap texture). Tile (x, y) is 533.33 yards square, x running east and y south.
-- The client loads every texture itself by file ID; nothing of Blizzard's is shipped. Run from apps/addon
-- with the tables and WDTs for Forever's build in a folder:
--
--   B=1.60.1.70245; D=/tmp/wmdata; mkdir -p $D
--   for t in UiMapXMapArt WorldMapOverlay WorldMapOverlayTile Map; do
--     curl -s -o $D/$t.csv "https://wago.tools/db2/$t/csv?build=$B"; done
--   (each continent's WdtFileDataID from Map.csv: 775971 and 782779 on this build)
--   for f in 775971 782779; do curl -s -o $D/$f.wdt "https://wago.tools/api/casc/$f?download&version=$B"; done
--   luajit tools/worldmap_data.lua $D $B
--
-- Regenerate after a client patch that changes map art; pieces the client reports that this table
-- doesn't know are still drawn (stitch.lua), so a stale table only loses the unexplored ones.

local dir, build = arg[1], arg[2]
assert(dir and build, "usage: luajit tools/worldmap_data.lua <csv dir> <build>")

-- The tables are plain numbers: split on commas, keyed by the header row.
local function read(name)
    local f = assert(io.open(dir .. "/" .. name .. ".csv", "r"))
    local header, rows = nil, {}
    for line in f:lines() do
        local cells = {}
        for cell in (line:gsub("\r$", "") .. ","):gmatch("([^,]*),") do cells[#cells + 1] = cell end
        if not header then
            header = cells
        else
            local row = {}
            for i, key in ipairs(header) do row[key] = tonumber(cells[i]) or cells[i] end
            rows[#rows + 1] = row
        end
    end
    f:close()
    return rows
end

local art = {}
for _, r in ipairs(read("UiMapXMapArt")) do
    if r.PhaseID == 0 then art[r.UiMapID] = r.UiMapArtID end
end

local overlays, byArt = {}, {}
for _, r in ipairs(read("WorldMapOverlay")) do
    overlays[r.ID] = { w = r.TextureWidth, h = r.TextureHeight, x = r.OffsetX, y = r.OffsetY, art = r.UiMapArtID, tiles = {} }
end
for _, r in ipairs(read("WorldMapOverlayTile")) do
    local o = overlays[r.WorldMapOverlayID]
    if o and r.LayerIndex == 0 then o.tiles[#o.tiles + 1] = r end
end
-- Only the art a map uses now: the tables keep older art no map points at.
local used = {}
for _, a in pairs(art) do used[a] = true end
for id, o in pairs(overlays) do
    if #o.tiles > 0 and used[o.art] then
        -- Row-major, as the client lists an explored piece's files.
        table.sort(o.tiles, function(a, b)
            if a.RowIndex ~= b.RowIndex then return a.RowIndex < b.RowIndex end
            return a.ColIndex < b.ColIndex
        end)
        o.id = id
        byArt[o.art] = byArt[o.art] or {}
        table.insert(byArt[o.art], o)
    end
end

local CONTINENTS = { 0, 1 }

-- Map.csv: the continents' WDT file IDs. Its names can hold commas in quotes, so split carefully.
local function cells(line)
    local out, i, n = {}, 1, #line
    while i <= n + 1 do
        if line:sub(i, i) == '"' then
            local j = i + 1
            local buf = {}
            while j <= n do
                local ch = line:sub(j, j)
                if ch == '"' and line:sub(j + 1, j + 1) == '"' then
                    buf[#buf + 1] = '"'
                    j = j + 2
                elseif ch == '"' then
                    break
                else
                    buf[#buf + 1] = ch
                    j = j + 1
                end
            end
            out[#out + 1] = table.concat(buf)
            i = j + 2
        else
            local j = line:find(",", i, true) or n + 1
            out[#out + 1] = line:sub(i, j - 1)
            i = j + 1
        end
    end
    return out
end

local wdt = {}
do
    local f = assert(io.open(dir .. "/Map.csv", "r"))
    local header
    for line in f:lines() do
        local c = cells(line:gsub("\r$", ""))
        if not header then
            header = {}
            for i, k in ipairs(c) do header[k] = i end
        else
            local id = tonumber(c[header.ID])
            if id then wdt[id] = tonumber(c[header.WdtFileDataID]) end
        end
    end
    f:close()
end

local function u32(s, at)
    local a, b, c, d = s:byte(at, at + 3)
    return a + b * 256 + c * 65536 + d * 16777216
end

local function chunks(data)
    local out, i = {}, 1
    while i + 8 <= #data do
        local tag = data:sub(i, i + 3):reverse()
        local size = u32(data, i + 4)
        out[tag] = data:sub(i + 8, i + 7 + size)
        i = i + 8 + size
    end
    return out
end

local out = {
    "-- Every zone map's explored-area pieces: [UiMapArtID] = { { width, height, x, y, files... } } on the zone's",
    "-- art (1002x668), files row-major in 256-pixel tiles; and each map's art: [uiMapID] = UiMapArtID.",
    ("-- Generated by tools/worldmap_data.lua from the game's tables and WDTs (build %s); regenerate, don't edit."):format(build),
    "",
    "local _, ns = ...",
    "local M = ns.E.modules.worldmap",
    "",
    "M.DATA = {",
    ("    build = %q,"):format(build),
    "    art = {",
}
local maps = {}
for map in pairs(art) do maps[#maps + 1] = map end
table.sort(maps)
local line = {}
for _, map in ipairs(maps) do
    line[#line + 1] = ("[%d] = %d,"):format(map, art[map])
    if #line == 8 then
        out[#out + 1] = "        " .. table.concat(line, " ")
        line = {}
    end
end
if #line > 0 then out[#out + 1] = "        " .. table.concat(line, " ") end
out[#out + 1] = "    },"
out[#out + 1] = "    pieces = {"
local arts = {}
for a in pairs(byArt) do arts[#arts + 1] = a end
table.sort(arts)
for _, a in ipairs(arts) do
    local list = byArt[a]
    table.sort(list, function(p, q) return p.id < q.id end)
    out[#out + 1] = ("        [%d] = {"):format(a)
    for _, o in ipairs(list) do
        local files = {}
        for _, t in ipairs(o.tiles) do files[#files + 1] = tostring(t.FileDataID) end
        out[#out + 1] = ("            { %d, %d, %d, %d, %s },"):format(o.w, o.h, o.x, o.y, table.concat(files, ", "))
    end
    out[#out + 1] = "        },"
end
out[#out + 1] = "    },"
out[#out + 1] = "}"
out[#out + 1] = ""
out[#out + 1] = "-- The game's minimap texture for each terrain tile of each continent: [map][x * 64 + y] = file ID"
out[#out + 1] = "-- (x runs east, y south; 533.33 yards a tile). The stitched map draws them up close (stitch.lua)."
out[#out + 1] = "M.MINIMAP = {"
local total = 0
for _, map in ipairs(CONTINENTS) do
    local id = assert(wdt[map], "no WDT for map " .. map)
    local f = assert(io.open(("%s/%d.wdt"):format(dir, id), "rb"))
    local c = chunks(f:read("*a"))
    f:close()
    assert(c.MAIN and c.MAID, "no MAIN/MAID in WDT " .. id)
    out[#out + 1] = ("    [%d] = {"):format(map)
    local row = {}
    for n = 0, 64 * 64 - 1 do
        local y, x = math.floor(n / 64), n % 64 -- both chunks run row by row: y, then x
        local has = u32(c.MAIN, n * 8 + 1) % 2 == 1
        local mini = u32(c.MAID, n * 32 + 28 + 1)
        if has and mini > 0 then
            row[#row + 1] = ("[%d] = %d,"):format(x * 64 + y, mini)
            total = total + 1
            if #row == 8 then
                out[#out + 1] = "        " .. table.concat(row, " ")
                row = {}
            end
        end
    end
    if #row > 0 then out[#out + 1] = "        " .. table.concat(row, " ") end
    out[#out + 1] = "    },"
end
out[#out + 1] = "}"

local f = assert(io.open("hud/worldmap/data.lua", "w"))
f:write(table.concat(out, "\n"), "\n")
f:close()
print(("hud/worldmap/data.lua: %d maps, %d zone arts, %d minimap tiles"):format(#maps, #arts, total))
