-- The world map: wai's own map window. One stitched map of the whole world (stitch.lua): every zone's
-- art sits in its place on one canvas, so you scroll and zoom from both continents down to a zone's
-- streets without ever switching maps. A floating quest log rides on it (questlog.lua).
-- Inspired by OpenMap (jigrobbulus; credited in the README), studied, not copied: its code and its baked
-- textures aren't used. wai's map draws the game's own art, read through C_Map at run time, plus a table
-- of every zone's explored-area pieces generated from the game's tables (data.lua).
--
-- It's a window of wai's, not Blizzard's WorldMapFrame restyled. Forever's map is the Mainline one, and
-- its gamepad interface reads the map's tables and pins from secure code as it opens and closes, so
-- anything an addon writes into WorldMapFrame (a data provider, a pin, a field) taints that code and
-- the game blocks actions. So this module never touches WorldMapFrame: the map and quest log keys are
-- pointed at this window with override bindings (the player's own bindings are left as they are), and
-- the micro menu's quest log button clicks WaiQuestLogToggle. Other addons' pins (Questie, Polestar)
-- live on Blizzard's map and don't show here; see PARKING_LOT.md.
--
-- Files: worldmap.lua (module, options, keys, public API), data.lua (generated), view.lua (zoom and pan
-- maths), stitch.lua (the canvas, layers, culling, fog, labels, map tree), pins.lua (everything on the
-- map), questlog.lua (the floating quest log), window.lua (chrome and input). Information only: nothing
-- here acts in the game except setting wai's waypoint and tracking.

local _, ns = ...
local E = ns.E

local M = E.module("worldmap", {
    label = "World map",
    -- Before the bars (35): the micro menu's quest log button looks for WaiQuestLogToggle as it's built.
    order = 32,
    defaults = {
        width = 1040,
        height = 680,
        alpha = 1,
        fade = true,
        fadeAlpha = 0.35,
        zoom = 1.5,
        mapKey = true,
        fog = "dim",
        questLog = true,
        questsFolded = false,
        layers = { wai = true, quests = true, flights = true, party = true, labels = true, street = true, coords = true },
    },
    options = {
        { title = "Window", rows = {
            { key = "mapKey", type = "toggle", label = "Open with the map and quest log keys", hint = "Your world map key (M) and quest log key (L) open this map. Off: they open the game's map." },
            { key = "width", type = "range", min = 480, max = 3000, step = 10, label = "Width", hint = "How wide the map is. Or drag its bottom-right corner." },
            { key = "height", type = "range", min = 320, max = 2000, step = 10, label = "Height", hint = "How tall the map is. Its top edge moves it." },
            { key = "alpha", type = "range", min = 0.3, max = 1, step = 0.05, label = "Opacity", hint = "How see-through the map is." },
            { key = "fade", type = "toggle", label = "Fade while moving", hint = "The map turns see-through while you run, so you can see where you're going." },
            { key = "fadeAlpha", type = "range", min = 0.1, max = 0.9, step = 0.05, label = "Faded opacity", hint = "How see-through it gets while you move." },
            { key = "zoom", type = "range", min = 1, max = 6, step = 0.5, label = "Opening zoom", hint = "How close the map opens on you. 1 shows your whole zone." },
        } },
        { title = "On the map", rows = {
            { key = "fog", type = "select", values = { { "show", "Show" }, { "dim", "Dim" }, { "hide", "Hide" } },
                label = "Unexplored areas", hint = "Places you haven't been yet: drawn as they are, dimmed, or left blank." },
            { key = "questLog", type = "toggle", label = "Quest log", hint = "Your quests in a panel on the map. Click one to go to it." },
            { key = "layers.labels", type = "toggle", label = "Zone names", hint = "Zone names and level ranges, as you zoom." },
            { key = "layers.street", type = "toggle", label = "Street detail", hint = "Zoomed right in, the game's minimap of the ground is mixed into the map." },
            { key = "layers.wai", type = "toggle", label = "wai's pins", hint = "Your waypoint and the places wai pointed out in chat." },
            { key = "layers.quests", type = "toggle", label = "Quests", hint = "Objectives and turn-ins from your quest log." },
            { key = "layers.flights", type = "toggle", label = "Flight paths", hint = "Flight masters for your faction." },
            { key = "layers.party", type = "toggle", label = "Party and raid", hint = "Where your group is, in class colours." },
            { key = "layers.coords", type = "toggle", label = "Coordinates", hint = "Your position and the cursor's, in a corner of the map." },
        } },
    },
})

M.MEDIA = "Interface\\AddOns\\wai\\hud\\worldmap\\media\\"
M.MARKER = M.MEDIA .. "marker.tga"
M.GLOW = M.MEDIA .. "glow.tga"
M.VIGNETTE = M.MEDIA .. "vignette.tga"
M.OVAL = M.MEDIA .. "oval.tga"
M.FEATHER = M.MEDIA .. "feather.tga"

-- Secret first: even comparing a secret with nil can throw.
function M.usable(v)
    if issecretvalue and issecretvalue(v) then return false end
    return v ~= nil
end

-- A client call that may be missing or throw on this build: its results, or nothing.
function M.call(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h end
end

-- The keys ----------------------------------------------------------------------------------------------

local owner, bound
-- Keys bound to these game commands open the map here: the map key the map, the quest log key the map
-- with its quest log.
local KEYS = {
    { "TOGGLEWORLDMAP", "WaiWorldMapToggle" },
    { "TOGGLEWORLDMAPSIZE", "WaiWorldMapToggle" },
    { "TOGGLEQUESTLOG", "WaiQuestLogToggle" },
}

-- Points every key bound to the game's map and quest log at this window, or gives them back. Override
-- bindings leave the player's own bindings alone and can't change in combat.
function M.bindKeys()
    if not owner then return end
    if InCombatLockdown() then return E.afterCombat("worldmap:keys", M.bindKeys) end
    local pairsOf = {}
    if M.db.mapKey and GetBindingKey then
        for _, k in ipairs(KEYS) do
            for _, key in ipairs({ GetBindingKey(k[1]) }) do pairsOf[#pairsOf + 1] = { key, k[2] } end
        end
    end
    local parts = {}
    for _, p in ipairs(pairsOf) do parts[#parts + 1] = p[1] .. "=" .. p[2] end
    local sig = table.concat(parts, " ")
    -- Setting an override fires UPDATE_BINDINGS again: only redo it when the keys changed.
    if sig == bound then return end
    bound = sig
    if ClearOverrideBindings then ClearOverrideBindings(owner) end
    for _, p in ipairs(pairsOf) do SetOverrideBindingClick(owner, false, p[1], p[2]) end
end

-- The quest log key: opens the map with the quest log unfolded; again (or Esc) closes it.
function M.toggleQuests()
    if M.frame:IsShown() and M.db.questLog and not M.db.questsFolded then return M.frame:Hide() end
    if not M.db.questLog then E.set("worldmap.questLog", true) end
    if M.db.questsFolded then M.foldQuestLog(false) end
    if not M.frame:IsShown() then M.open() end
end

-- Public API: chat links, the agent's [[map:...]], the info strip's coordinates and the quest card.
local api = {}

function api.toggle() M.toggle() end
function api.quests() M.toggleQuests() end

-- x, y are map percentages (0..100), optional.
function api.open(mapID, x, y)
    if x and y then return M.open(mapID, { x = x / 100, y = y / 100, zoom = 3 }) end
    M.open(mapID)
end

-- Zone by name ("" or nil: where you are). Returns ok, err like ns.way.setByZone.
function api.openZone(zone, x, y)
    local mapID
    if zone and strtrim(zone) ~= "" then
        mapID = ns.way and ns.way.findMap(zone)
        if not mapID then return false, ("I don't know a zone called %s."):format(zone) end
    end
    api.open(mapID or M.playerMap(), x, y)
    return true
end

-- A quest from the tracker or the quest card: the map, gliding to it.
function api.quest(q)
    if not M.frame:IsShown() then M.open() end
    M.focusQuest(q.id, q)
end

local function toggleButton(name, fn)
    local b = CreateFrame("Button", name, UIParent)
    b:SetSize(1, 1)
    b:SetAlpha(0)
    b:EnableMouse(false)
    b:SetScript("OnClick", ns.core.guard(fn))
    return b
end

function M:Initialize()
    owner = toggleButton("WaiWorldMapToggle", function() M.toggle() end)
    toggleButton("WaiQuestLogToggle", function() M.toggleQuests() end)
    self:Build()
    E.on("UPDATE_BINDINGS", M.bindKeys)
    ns.worldmap = api
    self:Update()
end

function M:Update()
    M.bindKeys()
    M.applySettings()
end
