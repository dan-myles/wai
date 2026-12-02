-- The world map: wai's own map window, drawn from C_Map's art with eased zoom, panning and pins.
-- Inspired by OpenMap (a zoomable world map addon for Forever, credited in the README); the code and
-- its techniques here are wai's own, built only on the game's map APIs.
--
-- It's a window of wai's, not Blizzard's WorldMapFrame restyled. Forever's map is the Mainline one, and
-- its gamepad interface reads the map's tables and pins from secure code as it opens and closes, so
-- anything an addon writes into WorldMapFrame (a data provider, a pin, a field) taints that code and
-- the game blocks actions. So this module never touches WorldMapFrame: the map key is pointed at this
-- window with an override binding (the game's own binding is left as it is), and Blizzard's map still
-- opens for the quest log, quest links and other addons. Other addons' pins (Questie, Polestar) live on
-- Blizzard's map and don't show here; see PARKING_LOT.md.
--
-- Files: worldmap.lua (module, options, key, public API), view.lua (zoom and pan maths), art.lua
-- (tiles, explored areas, highlight, map tree), pins.lua (everything on the map), window.lua (chrome
-- and input). Information only: nothing here acts in the game except setting wai's waypoint.

local _, ns = ...
local E = ns.E

local M = E.module("worldmap", {
    label = "World map",
    order = 60,
    defaults = {
        width = 960,
        scale = 1,
        alpha = 1,
        fade = true,
        fadeAlpha = 0.35,
        zoom = 1.5,
        mapKey = true,
        layers = { wai = true, quests = true, flights = true, party = true, coords = true },
    },
    options = {
        { title = "Window", rows = {
            { key = "mapKey", type = "toggle", label = "Open with the map key", hint = "Your world map key (M) opens this map. Off: it opens the game's map." },
            { key = "width", type = "range", min = 600, max = 1600, step = 10, label = "Size", hint = "How wide the map window is." },
            { key = "scale", type = "range", min = 0.6, max = 1.5, step = 0.05, label = "Scale", hint = "Makes the whole window, text and all, bigger or smaller." },
            { key = "alpha", type = "range", min = 0.3, max = 1, step = 0.05, label = "Opacity", hint = "How see-through the map is." },
            { key = "fade", type = "toggle", label = "Fade while moving", hint = "The map turns see-through while you run, so you can see where you're going." },
            { key = "fadeAlpha", type = "range", min = 0.1, max = 0.9, step = 0.05, label = "Faded opacity", hint = "How see-through it gets while you move." },
            { key = "zoom", type = "range", min = 1, max = 4, step = 0.5, label = "Opening zoom", hint = "How close the map starts on you. 1 shows your whole zone." },
        } },
        { title = "On the map", rows = {
            { key = "layers.wai", type = "toggle", label = "wai's pins", hint = "Your waypoint and the places wai pointed out in chat." },
            { key = "layers.quests", type = "toggle", label = "Quests", hint = "Objectives and turn-ins from your quest log." },
            { key = "layers.flights", type = "toggle", label = "Flight paths", hint = "Flight masters for your faction." },
            { key = "layers.party", type = "toggle", label = "Party and raid", hint = "Where your group is, in class colours." },
            { key = "layers.coords", type = "toggle", label = "Coordinates", hint = "Your position and the cursor's, under the map." },
        } },
    },
})

M.MEDIA = "Interface\\AddOns\\wai\\hud\\worldmap\\media\\"
M.MARKER = M.MEDIA .. "marker.tga"
M.GLOW = M.MEDIA .. "glow.tga"
M.VIGNETTE = M.MEDIA .. "vignette.tga"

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

-- The map key -------------------------------------------------------------------------------------------

local owner, bound
-- Points every key bound to the game's world map at this window, or gives them back. Override bindings
-- leave the player's own bindings alone and can't change in combat.
function M.bindKeys()
    if not owner then return end
    if InCombatLockdown() then return E.afterCombat("worldmap:keys", M.bindKeys) end
    local keys = {}
    if M.db.mapKey and GetBindingKey then keys = { GetBindingKey("TOGGLEWORLDMAP") } end
    local sig = table.concat(keys, " ")
    -- Setting an override fires UPDATE_BINDINGS again: only redo it when the keys changed.
    if sig == bound then return end
    bound = sig
    if ClearOverrideBindings then ClearOverrideBindings(owner) end
    for _, key in ipairs(keys) do SetOverrideBindingClick(owner, false, key, "WaiWorldMapToggle") end
end

-- Public API: chat links, the agent's [[map:...]] and the info strip's coordinates use it.
local api = {}

function api.toggle() M.toggle() end

-- x, y are map percentages (0..100), optional.
function api.open(mapID, x, y)
    if x and y then return M.open(mapID, { u = x / 100, t = y / 100, zoom = 4 }) end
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

function M:Initialize()
    owner = CreateFrame("Button", "WaiWorldMapToggle", UIParent)
    owner:SetSize(1, 1)
    owner:SetAlpha(0)
    owner:EnableMouse(false)
    owner:SetScript("OnClick", ns.core.guard(function() M.toggle() end))
    self:Build()
    E.on("UPDATE_BINDINGS", M.bindKeys)
    ns.worldmap = api
    self:Update()
end

function M:Update()
    M.bindKeys()
    M.applySettings()
end
