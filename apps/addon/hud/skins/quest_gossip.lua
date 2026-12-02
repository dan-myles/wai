-- Gossip: the NPC's words as Geist prose on the page, every option a list row with its icon on a
-- dark disc in a dim ring. Rows live in a ScrollBox and are pooled, so they're shaped once when the
-- box acquires them (before Blizzard sizes them to their text) and re-inked on every update.

local _, ns = ...
local E = ns.E
local C = E.C
local K = ns.skinKit
local Q = ns.questSkin
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end

local function shape(row)
    if not row or row.waiGossip then return end
    row.waiGossip = true
    local greet = K.key(row, "GreetingText")
    if greet then Q.body(greet, 13) end
    if row.GetObjectType and row:GetObjectType() == "Button" then Q.row(row) end
end

local function ink(row)
    shape(row)
    local greet = K.key(row, "GreetingText")
    if greet then K.paint(greet, C.text) end
    local fs = row.GetFontString and row:GetFontString()
    if not fs then return end
    K.paint(fs, C.text)
    local light = Q.lighten(fs:GetText())
    if light then row:SetText(light) end
end

local function watch(f, box)
    if not box or box.waiGossipBox then return end
    box.waiGossipBox = true
    -- Acquired frames are shaped before their initializer measures the text.
    -- No catching up on existing rows here (that walks a box that may have no view yet): all() does.
    if ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
        pcall(ScrollUtil.AddAcquiredFrameCallback, box, guard(function(_, row) shape(row) end), f, false)
    end
    local function all() K.rows(box, ink) end
    if box.Update then hooksecurefunc(box, "Update", guard(all)) end
    guard(all)()
end

M.add("gossip", {
    label = "Gossip",
    hint = "NPC text on a slate page and options as clean rows with ringed icons",
    frames = { "GossipFrame" },
    apply = function(_, f)
        K.frame(f)
        Q.page(f)
        K.hide(K.key(f, "Background"))
        local panel = K.key(f, "GreetingPanel")
        if panel then
            K.strip(panel)
            K.scroll(K.key(panel, "ScrollBar"))
            K.button(K.key(panel, "GoodbyeButton"))
            watch(f, K.key(panel, "ScrollBox"))
        end
        K.walk(f)
    end,
})
