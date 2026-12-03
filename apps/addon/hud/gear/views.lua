-- The gear window's tabs (window.lua owns the chrome and the shared rows):
--   Best in slot  your slots against the best you can get (left), one slot's ranked candidates by source (right)
--   Dungeons      each dungeon's loot by boss and the quests picked up for it, with upgrade counts
--   Quests        quest rewards by zone, with a "for you now" list of the best ones in reach
--   Crafting      crafted gear by profession, yours first
--   Wishlist      what you've starred: where it comes from and what it would gain you
-- Every tab rates through the catalogue (catalog.lua) for the plan in the header.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local G = ns.gear
local M = G.module
local W = G.win
local guard = ns.core.guard
local paint = W.paint

local PAD = W.PAD
local LEFT_W = 316
local RIGHT_X = PAD + LEFT_W + 22
local RIGHT_W = W.WIDTH - RIGHT_X - PAD

local function upgrade(r) return r and not r.worn and G.passes(r.gain, r.pct) end

-- A zone on wai's map (a dungeon's: the zone it's in).
local function showZone(zone)
    if not (zone and ns.worldmap and ns.worldmap.openZone) then return end
    local ok, err = ns.worldmap.openZone(zone.location or zone.name)
    if not ok and err then E.print(err) end
end

-- A quest header's click: wai's waypoint on whoever starts it (Questie knows where), else its zone on
-- the map. Returns the hint for its tooltip.
local function questAction(q)
    local qd = G.questInfo(q.id)
    local zoneOf = qd and qd.zone and G.zone(qd.zone)
    local start = (qd and qd.x and zoneOf) and { name = qd.giver, zone = zoneOf.name, x = qd.x, y = qd.y }
        or (ns.query and ns.query.questStart and ns.query.questStart(q.id))
    if start and ns.way then
        return "Click: waypoint to " .. (start.name or "the quest giver") .. " in " .. start.zone .. ".", function()
            local ok, err = ns.way.setByZone(start.zone, start.x, start.y, start.name or q.name)
            if not ok and err then E.print(err) end
        end
    end
    local zone = G.zone(q.zoneId)
    if zone then return "Click: show " .. (zone.location or zone.name) .. " on the map.", function() showZone(zone) end end
end

-- A vertical faded rule between the panes.
local function divider(parent)
    local line = T.solid(parent, "ARTWORK", C.clear)
    line:SetWidth(T.px())
    line:SetPoint("TOPLEFT", PAD + LEFT_W + 10, -4)
    line:SetPoint("BOTTOMLEFT", PAD + LEFT_W + 10, 4)
    T.gradient(line, "VERTICAL", T.alpha(C.goldDim, 0), T.alpha(C.goldDim, 0.55))
    return line
end

-- The right pane's title block: a gold Friz title, a muted line, switches on the right.
local function titleBlock(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", RIGHT_X, -2)
    f:SetSize(RIGHT_W, 50)
    f.title = E.text(f, "display", 16, C.gold)
    f.title:SetPoint("TOPLEFT", 4, -4)
    f.sub = E.text(f, "regular", 11, C.muted)
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
    f.sub:SetPoint("RIGHT", -4, 0)
    return f
end

local function switchRow(parent, switches, x, y)
    local prev
    for _, c in ipairs(switches) do
        if prev then c:SetPoint("LEFT", prev, "RIGHT", 12, 0) else c:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y) end
        prev = c
    end
end

local function optionSwitch(parent, text, path, tip, icon)
    return W.switch(parent, text, { icon = icon, tip = tip, get = function() return E.get(path) end, set = function(on)
        E.set(path, on)
        W.refresh()
    end })
end

local function refreshSwitches(switches) for _, c in ipairs(switches) do c:Refresh() end end

-- Best in slot ------------------------------------------------------------------------------------------------

local bis = {}
W.views.bis = bis

local SLOT_ROW = 26

local function makeSlot(row)
    row.wash = T.solid(row, "BACKGROUND", C.clear)
    row.wash:SetAllPoints()
    row.edge = T.solid(row, "ARTWORK", C.goldSoft)
    row.edge:SetWidth(2)
    row.edge:SetPoint("TOPLEFT", 0, -2)
    row.edge:SetPoint("BOTTOMLEFT", 0, 2)
    row.iconFrame = CreateFrame("Frame", nil, row)
    row.iconFrame:SetSize(20, 20)
    row.iconFrame:SetPoint("LEFT", 8, 0)
    row.iconBorder = E.border(row.iconFrame, C.line, C.inset)
    row.icon = row.iconFrame:CreateTexture(nil, "ARTWORK")
    row.icon:SetPoint("TOPLEFT", 1, -1)
    row.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.slot = E.text(row, "display", 8, C.subtle)
    row.slot:SetPoint("LEFT", row.iconFrame, "RIGHT", 8, 0)
    row.slot:SetWidth(70)
    row.nameText = E.text(row, "regular", 11, C.text)
    row.nameText:SetPoint("LEFT", row.slot, "RIGHT", 2, 0)
    row.nameText:SetPoint("RIGHT", -96, 0)
    -- How close the worn piece is to the best: a slim bar, then the gain the best would bring.
    row.meter = E.bar(row, { color = C.goldSoft, sheen = false, border = false })
    row.meter:SetSize(34, 3)
    row.meter:SetPoint("RIGHT", -56, 0)
    row.gain = E.text(row, "display", 11, C.uncommon)
    row.gain:SetPoint("RIGHT", -8, 0)
    row.gain:SetWidth(44)
    row.gain:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", function(self)
        local e = self.entry
        if not e then return end
        if not e.selected then self.wash:SetVertexColor(1, 1, 1, 0.035) end
        if e.link then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(e.link)
            GameTooltip:Show()
        else
            T.tooltip(self, G.SLOT_LABEL[e.slot] or e.slot, "Nothing worn here.")
        end
    end)
    row:SetScript("OnLeave", function(self)
        local e = self.entry
        if e and not e.selected then self.wash:SetVertexColor(0, 0, 0, 0) end
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", guard(function(self)
        local e = self.entry
        if not e then return end
        if e.link and W.modifiedClick(tonumber(e.link:match("item:(%d+)"))) then return end
        W.slot = e.slot
        W.refresh()
    end))
end

local function drawSlot(row, e)
    local o = e.o
    row.slot:SetText((G.SLOT_LABEL[e.slot] or e.slot):upper())
    local id = e.link and tonumber(e.link:match("item:(%d+)"))
    local rec = id and G.item(id)
    local name = e.link and (e.link:match("%[(.-)%]") or (rec and rec.name)) or nil
    if id then
        row.icon:SetTexture(W.icon(id))
        row.icon:Show()
        local qc = W.quality(W.linkQuality(e.link))
        row.iconBorder:SetBorder(T.alpha(qc, 0.85))
        row.nameText:SetText(name or "")
        paint(row.nameText, qc)
    else
        row.icon:Hide()
        row.iconBorder:SetBorder(C.line)
        row.nameText:SetText(e.blocked and "Two-hander" or "Empty")
        paint(row.nameText, C.subtle)
    end
    local pctOf = o and o.pctOfBest
    row.meter:SetShown(pctOf ~= nil)
    if pctOf then
        row.meter:SetValue(pctOf)
        row.meter:SetColor(pctOf >= 0.97 and C.gold or pctOf >= 0.85 and C.goldSoft or C.goldDim)
    end
    local best = o and o.best
    if best and upgrade(best) then
        local text = W.gainText(best)
        row.gain:SetText(text)
        paint(row.gain, C.uncommon)
    elseif o and o.next and upgrade(o.next) then
        -- The same figure, in blue: better gear a few levels on (its tooltip names the level).
        local text = W.gainText(o.next)
        row.gain:SetText(text)
        paint(row.gain, C.rare)
    elseif best then
        row.gain:SetText("Best")
        paint(row.gain, C.goldSoft)
    else
        row.gain:SetText("")
    end
    row.edge:SetShown(e.selected and true or false)
    if e.selected then
        row.wash:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.07)
        paint(row.slot, C.goldSoft)
    else
        row.wash:SetVertexColor(0, 0, 0, 0)
        paint(row.slot, C.subtle)
    end
end

-- A comparison card: a caps label, the item's icon in its quality hairline, its name and a muted
-- line, and (on the best card) the gain in large Friz. Hover for the item; clicks as on rows.
local function card(parent, label)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize((RIGHT_W - 34) / 2, 54)
    c.bg = E.border(c, C.line, T.alpha(C.panel, 0.9))
    c.label = E.text(c, "display", 9, C.goldDim)
    c.label:SetPoint("TOPLEFT", 12, -8)
    c.label:SetText(label)
    c.iconFrame = CreateFrame("Frame", nil, c)
    c.iconFrame:SetSize(30, 30)
    c.iconFrame:SetPoint("BOTTOMLEFT", 12, 6)
    c.border = E.border(c.iconFrame, C.line, C.inset)
    c.icon = c.iconFrame:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    E.depth(c.iconFrame, 1, 3, 0.4)
    c.gain = E.text(c, "display", 18, C.uncommon)
    c.gain:SetPoint("RIGHT", -12, -4)
    c.gain:SetJustifyH("RIGHT")
    c.nameText = E.text(c, "regular", 12, C.text)
    c.nameText:SetPoint("TOPLEFT", c.iconFrame, "TOPRIGHT", 10, -1)
    c.nameText:SetPoint("RIGHT", c.gain, "LEFT", -8, 0)
    c.sub = E.text(c, "regular", 10, C.muted)
    c.sub:SetPoint("BOTTOMLEFT", c.iconFrame, "BOTTOMRIGHT", 10, 1)
    c.sub:SetPoint("RIGHT", c.gain, "LEFT", -8, 0)
    c:SetScript("OnEnter", function(self)
        if not self.id then return end
        self.bg:SetBorder(C.goldDim)
        W.tooltip(self, self.id)
    end)
    c:SetScript("OnLeave", function(self)
        self.bg:SetBorder(self.edge or C.line)
        GameTooltip:Hide()
    end)
    c:SetScript("OnClick", guard(function(self) if self.id then W.modifiedClick(self.id) end end))
    function c:Show_(id, name, quality, sub, gain, gainColor, edge)
        self.id, self.edge = id, edge
        self.bg:SetBorder(edge or C.line)
        if id then
            self.icon:SetTexture(W.icon(id))
            self.icon:Show()
            local q = W.quality(quality)
            self.border:SetBorder(T.alpha(q, 0.85))
            self.nameText:SetText(name)
            paint(self.nameText, q)
        else
            self.icon:Hide()
            self.border:SetBorder(C.line)
            self.nameText:SetText(name or "Nothing")
            paint(self.nameText, C.subtle)
        end
        self.sub:SetText(sub or "")
        self.gain:SetText(gain or "")
        if gainColor then paint(self.gain, gainColor) end
    end
    return c
end

function bis.build(f)
    -- Left: your gear, how far from the best it is.
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", PAD, -2)
    head:SetSize(LEFT_W, 50)
    local label = E.text(head, "display", 10, C.goldDim)
    label:SetPoint("TOPLEFT", 4, -6)
    label:SetText("YOUR GEAR")
    bis.total = E.text(head, "display", 15, C.gold)
    bis.total:SetPoint("TOPRIGHT", -4, -2)
    bis.total:SetJustifyH("RIGHT")
    bis.bar = E.bar(head, { color = C.goldSoft })
    bis.bar:SetPoint("TOPLEFT", 4, -24)
    bis.bar:SetPoint("TOPRIGHT", -4, -24)
    bis.bar:SetHeight(5)
    bis.summary = E.text(head, "regular", 10, C.muted)
    bis.summary:SetPoint("TOPLEFT", 4, -36)
    bis.summary:SetPoint("RIGHT", -4, 0)
    bis.slots = W.list(f, LEFT_W, #G.ORDER * SLOT_ROW + 2, SLOT_ROW, makeSlot, drawSlot)
    bis.slots:SetPoint("TOPLEFT", PAD, -56)
    divider(f)

    -- Right: the slot's candidates.
    bis.title = titleBlock(f)
    bis.switches = {
        optionSwitch(f, "Upgrades only", "gear.upgradesOnly", "Only gear better than what you wear."),
        optionSwitch(f, "One list", "gear.oneList", "Rank every source together."),
    }
    bis.switches[2]:SetPoint("TOPRIGHT", -PAD - 4, -6)
    bis.switches[1]:SetPoint("RIGHT", bis.switches[2], "LEFT", -16, 0)
    bis.sources = {}
    for _, k in ipairs(G.KINDS) do
        bis.sources[#bis.sources + 1] = optionSwitch(f, G.KIND_SHORT[k], "gear.sources." .. k, "Include " .. G.KIND_LABEL[k]:lower() .. ".", W.SOURCE_ICON[k])
    end
    bis.sources[#bis.sources + 1] = W.switch(f, "Hidden", { icon = W.HIDE, get = function() return W.showHidden end, set = function(on)
        W.showHidden = on
        W.refresh()
    end, tip = "Show the items you've hidden (right-click one to hide or show it)." })
    bis.wearing = card(f, "WEARING")
    bis.wearing:SetPoint("TOPLEFT", RIGHT_X + 4, -50)
    bis.arrow = f:CreateTexture(nil, "OVERLAY")
    bis.arrow:SetTexture(W.CHEVRON)
    bis.arrow:SetSize(12, 12)
    bis.arrow:SetPoint("LEFT", bis.wearing, "RIGHT", 7, 0)
    bis.arrow:SetVertexColor(C.goldDim[1], C.goldDim[2], C.goldDim[3])
    bis.best = card(f, "BEST NOW")
    bis.best:SetPoint("LEFT", bis.wearing, "RIGHT", 26, 0)
    switchRow(f, bis.sources, RIGHT_X + 4, -114)
    bis.list = W.list(f, RIGHT_W, W.BODY_H - 144, W.ROW, W.makeRow, W.drawRow)
    bis.list:SetPoint("TOPLEFT", RIGHT_X, -144)
end

-- The entries for one slot's list: grouped by source (each group its top N) or one ranked list.
function bis.entries(ctx, slot)
    local db = M.db
    local list = G.ranked(ctx, slot, { search = W.query, upgrades = db.upgradesOnly, hidden = W.showHidden })
    if G.PAIR[slot] then
        -- The second ring or trinket: everything but the one ranked first.
        local first
        for _, r in ipairs(list) do if not r.later then first = r.rec.id break end end
        local rest = {}
        for _, r in ipairs(list) do if r.rec.id ~= first then rest[#rest + 1] = r end end
        list = rest
    end
    local out = {}
    if db.oneList or W.query then
        for i, r in ipairs(list) do
            if i > math.max(db.top * 4, 30) then break end
            out[#out + 1] = { r = r, rank = i }
        end
        return out, #list
    end
    local groups = {}
    for _, r in ipairs(list) do
        local kind
        for _, src in ipairs(r.rec.sources) do
            if ctx.sources[src.what] ~= false then kind = src.what break end
        end
        kind = kind or r.rec.kind
        groups[kind] = groups[kind] or {}
        table.insert(groups[kind], r)
    end
    for _, kind in ipairs(G.KINDS) do
        local g = groups[kind]
        if g then
            local best = g[1]
            local note = #g .. (#g == 1 and " item" or " items")
            if upgrade(best) then note = note .. "  ·  best " .. W.gainText(best) end
            out[#out + 1] = { header = G.KIND_LABEL[kind], count = note }
            for i, r in ipairs(g) do
                if i > db.top then break end
                out[#out + 1] = { r = r, rank = i }
            end
        end
    end
    return out, #list
end

function bis.refresh()
    local ctx = W.context()
    local over = G.overview(ctx)
    W.overview = over
    -- The left column, and your progress: the worn total against the best total now.
    local entries, worn, best, ups = {}, 0, 0, 0
    for _, slot in ipairs(G.ORDER) do
        local o = over[slot]
        local blocked = slot == "SecondaryHand" and ctx.setup == "2h"
        entries[#entries + 1] = { slot = slot, o = o, link = G.wornLink(slot), selected = slot == W.slot, blocked = blocked }
        if o and o.best and not blocked then
            worn = worn + math.min(o.worn, o.best.score)
            best = best + o.best.score
            if upgrade(o.best) then ups = ups + 1 end
        end
    end
    bis.slots:SetEntries(entries, true)
    local p = best > 0 and worn / best or 0
    bis.bar:SetValue(p)
    bis.total:SetText(("%d%%"):format(math.floor(p * 100 + 0.5)))
    bis.summary:SetText(("of the best you can get at %d  ·  %s%s"):format(ctx.level,
        ups == 0 and "nothing better in reach" or (ups == 1 and "1 slot to upgrade" or (ups .. " slots to upgrade")),
        ctx.ahead > 0 and "  ·  |cff3fa0ffblue: a few levels on|r" or ""))

    -- The slot.
    local slot = W.slot
    local label = G.SLOT_LABEL[slot] or slot
    if slot == "Finger1" or slot == "Trinket1" then label = label .. " (second)" end
    bis.title.title:SetText(label)
    local o = over[slot]
    local wornLink = G.wornLink(slot)
    local line
    if o and o.pctOfBest then
        line = ("Your %s is %d%% of the best you can get at %d"):format(label:lower(), math.floor(o.pctOfBest * 100 + 0.5), ctx.level)
    elseif wornLink then
        line = "Nothing in reach for this slot"
    else
        line = "Nothing worn here yet"
    end
    local setupLabel
    for _, s in ipairs(G.SETUPS) do if s[1] == ctx.setup then setupLabel = s[2] end end
    if slot == "MainHand" or slot == "SecondaryHand" then line = line .. "  ·  |cff5f6672" .. (setupLabel or "") .. "|r" end
    bis.title.sub:SetText(line)

    -- Wearing -> the best now (or soon, when a level or two buys a better one).
    local wid = wornLink and tonumber(wornLink:match("item:(%d+)"))
    local wrec = wid and G.item(wid)
    bis.wearing:Show_(wid, wornLink and (wornLink:match("%[(.-)%]") or (wrec and wrec.name)) or "Nothing worn",
        wornLink and W.linkQuality(wornLink),
        wornLink and ("score " .. W.scoreText(o and o.worn or 0)) or "Empty slot")
    local best = o and o.best
    local soon = o and o.next
    local pickR = (soon and (not best or soon.score > best.score)) and soon or best
    if pickR then
        bis.best.label:SetText(pickR.later and ("BEST AT LEVEL " .. pickR.need) or "BEST NOW")
        local text, color = W.gainText(pickR)
        if pickR.worn then text, color = "You wear it", C.goldSoft end
        bis.best:Show_(pickR.rec.id, pickR.rec.name, pickR.rec.quality, G.sourceText(pickR.rec.sources[1], true), text, color,
            upgrade(pickR) and T.alpha(pickR.later and C.rare or C.uncommon, 0.45) or nil)
    else
        bis.best.label:SetText("BEST NOW")
        bis.best:Show_(nil, "Nothing in reach", nil, "Look ahead further or turn on more sources", "")
    end
    refreshSwitches(bis.switches)
    refreshSwitches(bis.sources)
    if slot == "SecondaryHand" and ctx.setup == "2h" then
        return bis.list:SetEntries({}, false, "Your two-hander takes both hands.", "To plan an off hand, pick another weapon setup in Gear settings (the cog, top right).")
    end
    local list, total = bis.entries(ctx, slot)
    local keep = bis.lastSlot == slot and bis.lastLevel == ctx.level
    bis.lastSlot, bis.lastLevel = slot, ctx.level
    bis.list:SetEntries(list, keep, W.query and ("Nothing called \"" .. W.query .. "\" for this slot.") or ("Nothing for this slot at level " .. ctx.level .. "."),
        total == 0 and "Look further ahead, turn more sources on, or show hidden items." or nil)
end

-- Dungeons ------------------------------------------------------------------------------------------------------

local dun = {}
W.views.dungeons = dun

function dun.build(f)
    dun.nav = W.list(f, LEFT_W, W.BODY_H - 4, 40, W.makeNav, W.drawNav)
    dun.nav:SetPoint("TOPLEFT", PAD, -2)
    divider(f)
    dun.title = titleBlock(f)
    dun.switches = { optionSwitch(f, "Upgrades only", "gear.upgradesOnly", "Only gear better than what you wear.") }
    dun.switches[1]:SetPoint("TOPRIGHT", -PAD - 4, -6)
    dun.map = T.button(f, "ghost", "Show on map", { height = 22, size = 11, onClick = function() showZone(dun.zone) end })
    dun.map:SetPoint("RIGHT", dun.switches[1], "LEFT", -8, 0)
    dun.list = W.list(f, RIGHT_W, W.BODY_H - 58, W.ROW, W.makeRow, W.drawRow)
    dun.list:SetPoint("TOPLEFT", RIGHT_X, -58)
end

local function countUps(rated)
    local n = 0
    for _, r in ipairs(rated) do if upgrade(r) then n = n + 1 end end
    return n
end

function dun.refresh()
    local ctx = W.context()
    local all = G.dungeons()
    local now, later, earlier = {}, {}, {}
    local pick
    for _, d in ipairs(all) do
        local items = {}
        for _, b in ipairs(d.bosses) do for _, rec in ipairs(b.items) do items[#items + 1] = rec end end
        for _, q in ipairs(d.quests) do for _, rec in ipairs(q.items) do items[#items + 1] = rec end end
        local ups = countUps(G.rateAll(ctx, items))
        local z = d.zone
        local e = {
            label = z.name, d = d, sub = (z.lo and ("Level " .. z.lo .. (z.hi and z.hi ~= z.lo and ("–" .. z.hi) or "")) or "") .. (z.type == "Raid" and "  ·  Raid" or "") .. (z.location and ("  ·  " .. z.location) or ""),
            count = ups > 0 and (ups .. (ups == 1 and " upgrade" or " upgrades")) or "", selected = W.dungeon == z.id,
            onClick = function() W.dungeon = z.id W.refresh() end,
        }
        if z.lo and z.lo > ctx.level + 3 then
            e.dim = true
            later[#later + 1] = e
        elseif z.hi and z.hi + 4 < ctx.level then
            e.dim = true
            earlier[#earlier + 1] = e
        else
            now[#now + 1] = e
            pick = pick or e
        end
        if e.selected then pick = e end
    end
    if not W.dungeon and pick then
        W.dungeon = pick.d.zone.id
        pick.selected = true
    end
    local nav = {}
    local function add(title, list)
        if #list == 0 then return end
        nav[#nav + 1] = { header = title }
        for _, e in ipairs(list) do nav[#nav + 1] = e end
    end
    add("For your level", now)
    add("Later", later)
    add("Earlier", earlier)
    dun.nav:SetEntries(nav, true, "No dungeon loot in the catalogue.")
    refreshSwitches(dun.switches)

    local chosen
    for _, d in ipairs(all) do if d.zone.id == W.dungeon then chosen = d end end
    if not chosen then
        dun.title.title:SetText("Dungeons")
        dun.title.sub:SetText("")
        return dun.list:SetEntries({}, false, "Pick a dungeon.")
    end
    local z = chosen.zone
    dun.zone = z
    dun.map:SetShown(z.location ~= nil and ns.worldmap ~= nil)
    dun.title.title:SetText(z.name)
    local entries, total = {}, 0
    local function group(title, recs, sub, keepCase, tip, act)
        local rated = G.rateAll(ctx, recs)
        local shown = {}
        for _, r in ipairs(rated) do
            if (not M.db.upgradesOnly or upgrade(r)) and (W.showHidden or not G.hidden(r.rec.id))
                and (not W.query or r.rec.name:lower():find(W.query, 1, true)) then
                shown[#shown + 1] = r
            end
        end
        if #shown == 0 then return end
        local ups = countUps(shown)
        entries[#entries + 1] = { header = title, keepCase = keepCase, color = keepCase and C.goldSoft or nil, tip = tip, onClick = act,
            count = ups > 0 and (ups .. (ups == 1 and " upgrade" or " upgrades")) or (#shown .. " for you") }
        for i, r in ipairs(shown) do
            entries[#entries + 1] = { r = r, rank = i, sub = sub and sub(r) or (G.SLOT_LABEL[r.slot] or r.slot) }
            total = total + 1
        end
    end
    for _, b in ipairs(chosen.bosses) do
        group(b.name .. (b.level and ("  ·  " .. b.level) or ""), b.items, function(r)
            local pct = b.pct and b.pct[r.rec.id]
            return (G.SLOT_LABEL[r.slot] or r.slot) .. (pct and ("  ·  %s%% drop"):format(pct >= 10 and tostring(math.floor(pct + 0.5)) or ("%.1f"):format(pct)) or "")
        end)
    end
    for _, q in ipairs(chosen.quests) do
        if not (M.db.hideDone and G.questDone(q.id)) then
            local tip, act = questAction(q)
            group((q.level and ("[" .. q.level .. "] ") or "") .. q.name, q.items, nil, true, tip, act)
        end
    end
    dun.title.sub:SetText(("%s%s%s  ·  %d items for you"):format(z.type == "Raid" and "Raid" or "Dungeon",
        z.lo and ("  ·  level " .. z.lo .. (z.hi and z.hi ~= z.lo and ("–" .. z.hi) or "")) or "",
        z.location and ("  ·  " .. z.location) or "", total))
    dun.list:SetEntries(entries, dun.last == z.id, "Nothing here for you at level " .. ctx.level .. ".", "Try a higher planning level or looking further ahead.")
    dun.last = z.id
end

-- Quests --------------------------------------------------------------------------------------------------------

local qv = {}
W.views.quests = qv
local SUGGESTED = -1

function qv.build(f)
    qv.nav = W.list(f, LEFT_W, W.BODY_H - 4, 40, W.makeNav, W.drawNav)
    qv.nav:SetPoint("TOPLEFT", PAD, -2)
    divider(f)
    qv.title = titleBlock(f)
    qv.switches = {
        optionSwitch(f, "Upgrades only", "gear.upgradesOnly", "Only gear better than what you wear."),
        optionSwitch(f, "Hide finished", "gear.hideDone", "Quests you've turned in drop out."),
    }
    qv.switches[2]:SetPoint("TOPRIGHT", -PAD - 4, -6)
    qv.switches[1]:SetPoint("RIGHT", qv.switches[2], "LEFT", -16, 0)
    qv.list = W.list(f, RIGHT_W, W.BODY_H - 58, W.ROW, W.makeRow, W.drawRow)
    qv.list:SetPoint("TOPLEFT", RIGHT_X, -58)
end

-- The quest groups for a zone (or the suggestions: every quest in reach with an upgrade, best first).
local function questEntries(ctx, quests, suggested)
    local groups = {}
    for _, q in ipairs(quests) do
        local lvl = q.level or 0
        local reach = not suggested or (lvl <= ctx.level + 2 and lvl >= ctx.level - 10)
        if reach and not (M.db.hideDone and G.questDone(q.id)) then
            local rated, best = {}, nil
            for _, r in ipairs(G.rateAll(ctx, q.items)) do
                if (not (M.db.upgradesOnly or suggested) or upgrade(r)) and (W.showHidden or not G.hidden(r.rec.id))
                    and (not W.query or r.rec.name:lower():find(W.query, 1, true) or q.name:lower():find(W.query, 1, true)) then
                    rated[#rated + 1] = r
                    if not best or r.gain > best.gain then best = r end
                end
            end
            if #rated > 0 then groups[#groups + 1] = { q = q, rated = rated, best = best } end
        end
    end
    if suggested then
        table.sort(groups, function(a, b)
            local ga, gb = a.best.pct or a.best.gain, b.best.pct or b.best.gain
            if ga ~= gb then return ga > gb end
            return (a.q.level or 0) < (b.q.level or 0)
        end)
    end
    local entries = {}
    for _, g in ipairs(groups) do
        local q = g.q
        local zone = suggested and G.zone(q.zoneId)
        local done = G.questDone(q.id)
        local tip, act = questAction(q)
        entries[#entries + 1] = {
            header = (q.level and ("[" .. q.level .. "] ") or "") .. q.name, keepCase = true, tip = tip, onClick = act,
            count = (done and "Done  ·  " or "") .. (zone and zone.name or (#g.rated .. (#g.rated == 1 and " reward" or " rewards"))),
            color = done and C.subtle or C.goldSoft,
        }
        for _, r in ipairs(g.rated) do
            entries[#entries + 1] = { r = r, sub = (G.SLOT_LABEL[r.slot] or r.slot) .. (#q.items > 1 and "  ·  one of " .. #q.items .. " choices" or "") }
        end
    end
    return entries, #groups
end

function qv.refresh()
    local ctx = W.context()
    local zones = G.questZones()
    local nav = { { label = "For you now", sub = "The best quest rewards in reach", selected = W.questZone == nil or W.questZone == SUGGESTED,
        onClick = function() W.questZone = SUGGESTED W.refresh() end } }
    nav[#nav + 1] = { header = "By zone" }
    local chosen
    for _, z in ipairs(zones) do
        local ups = 0
        for _, q in ipairs(z.quests) do
            if not (M.db.hideDone and G.questDone(q.id)) then
                for _, r in ipairs(G.rateAll(ctx, q.items)) do if upgrade(r) then ups = ups + 1 break end end
            end
        end
        local zone = z.zone
        local selected = W.questZone == zone.id
        if selected then chosen = z end
        nav[#nav + 1] = {
            label = zone.name, sub = zone.lo and ("Level " .. zone.lo .. (zone.hi and zone.hi ~= zone.lo and ("–" .. zone.hi) or "")) or "",
            count = ups > 0 and (ups .. (ups == 1 and " quest" or " quests")) or "", selected = selected,
            dim = (zone.lo and zone.lo > ctx.level + 3) or (zone.hi and zone.hi + 6 < ctx.level),
            onClick = function() W.questZone = zone.id W.refresh() end,
        }
    end
    qv.nav:SetEntries(nav, true)
    refreshSwitches(qv.switches)
    local entries, n
    if chosen then
        qv.title.title:SetText(chosen.zone.name)
        entries, n = questEntries(ctx, chosen.quests, false)
        qv.title.sub:SetText(("%d quests with gear for you%s"):format(n, chosen.zone.type ~= "Zone" and ("  ·  " .. chosen.zone.type) or ""))
    else
        qv.title.title:SetText("Quests for you now")
        entries, n = questEntries(ctx, (function()
            local all = {}
            for _, z in ipairs(zones) do for _, q in ipairs(z.quests) do all[#all + 1] = q end end
            return all
        end)(), true)
        qv.title.sub:SetText(("%d quests near level %d reward an upgrade, best first"):format(n, ctx.level))
    end
    local key = W.questZone or SUGGESTED
    qv.list:SetEntries(entries, qv.last == key, chosen and "No quest gear for you here." or "No quest rewards in reach beat your gear.",
        chosen and "Turn off Upgrades only or Hide finished to see more." or "Try a higher planning level, or the zones on the left.")
    qv.last = key
end

-- Crafting -------------------------------------------------------------------------------------------------------

local cv = {}
W.views.crafting = cv

function cv.build(f)
    cv.nav = W.list(f, LEFT_W, W.BODY_H - 4, 40, W.makeNav, W.drawNav)
    cv.nav:SetPoint("TOPLEFT", PAD, -2)
    divider(f)
    cv.title = titleBlock(f)
    cv.switches = { optionSwitch(f, "Upgrades only", "gear.upgradesOnly", "Only gear better than what you wear.") }
    cv.switches[1]:SetPoint("TOPRIGHT", -PAD - 4, -6)
    cv.list = W.list(f, RIGHT_W, W.BODY_H - 58, W.ROW, W.makeRow, W.drawRow)
    cv.list:SetPoint("TOPLEFT", RIGHT_X, -58)
end

function cv.refresh()
    local ctx = W.context()
    local mine = G.myProfessions()
    local profs = G.crafts()
    local yours, others = {}, {}
    local chosen
    for _, p in ipairs(profs) do
        local rated = G.rateAll(ctx, p.items)
        local ups = countUps(rated)
        local rank = mine[p.name]
        local e = {
            label = p.name, sub = rank and ("Yours  ·  skill " .. rank) or (#p.items .. " patterns"),
            count = ups > 0 and (ups .. (ups == 1 and " upgrade" or " upgrades")) or "", p = p, rated = rated,
            selected = W.profession == p.skill, onClick = function() W.profession = p.skill W.refresh() end,
        }
        if rank then yours[#yours + 1] = e else others[#others + 1] = e end
    end
    if not W.profession then
        local first = yours[1] or others[1]
        if first then
            W.profession = first.p.skill
            first.selected = true
        end
    end
    local nav = {}
    if #yours > 0 then
        nav[#nav + 1] = { header = "Your professions" }
        for _, e in ipairs(yours) do nav[#nav + 1] = e end
    end
    nav[#nav + 1] = { header = #yours > 0 and "Others (ask a crafter)" or "Professions" }
    for _, e in ipairs(others) do nav[#nav + 1] = e end
    for _, e in ipairs(nav) do if e.p and e.p.skill == W.profession then chosen = e end end
    cv.nav:SetEntries(nav, true)
    refreshSwitches(cv.switches)
    if not chosen then
        cv.title.title:SetText("Crafting")
        cv.title.sub:SetText("")
        return cv.list:SetEntries({}, false, "No crafted gear in the catalogue.")
    end
    cv.title.title:SetText(chosen.p.name)
    local entries = {}
    for _, r in ipairs(chosen.rated) do
        if (not M.db.upgradesOnly or upgrade(r)) and (W.showHidden or not G.hidden(r.rec.id))
            and (not W.query or r.rec.name:lower():find(W.query, 1, true)) then
            entries[#entries + 1] = { r = r, rank = #entries + 1, sub = (G.SLOT_LABEL[r.slot] or r.slot) .. "  ·  " .. chosen.p.name }
        end
    end
    cv.title.sub:SetText(("%d pieces for you, best gain first%s"):format(#entries, mine[chosen.p.name] and "" or "  ·  not one of yours: a crafter can make them"))
    cv.list:SetEntries(entries, cv.last == chosen.p.skill, "Nothing " .. chosen.p.name .. " makes beats your gear.", "Turn off Upgrades only to see everything.")
    cv.last = chosen.p.skill
end

-- Wishlist --------------------------------------------------------------------------------------------------------

local wv = {}
W.views.wishlist = wv

function wv.build(f)
    wv.title = CreateFrame("Frame", nil, f)
    wv.title:SetPoint("TOPLEFT", PAD, -2)
    wv.title:SetSize(W.WIDTH - 2 * PAD, 50)
    wv.title.title = E.text(wv.title, "display", 16, C.gold)
    wv.title.title:SetPoint("TOPLEFT", 4, -4)
    wv.title.title:SetText("Wishlist")
    wv.title.sub = E.text(wv.title, "regular", 11, C.muted)
    wv.title.sub:SetPoint("TOPLEFT", wv.title.title, "BOTTOMLEFT", 0, -6)
    wv.switches = {
        optionSwitch(f, "On screen", "gear.tracker", "Your wishlist in a small list on screen. Move it in edit mode."),
        optionSwitch(f, "Tell me when I get one", "gear.wishAlert", "A note in chat and a sound when a starred item reaches your bags."),
    }
    wv.clear = T.button(f, "ghost", "Clear all", { height = 22, size = 11, onClick = function()
        if not wv.confirm then
            wv.confirm = true
            wv.clear.label:SetText("Click again to clear")
            return
        end
        wv.confirm = nil
        for _, w in ipairs(G.wishlist()) do G.wish(w.id, false) end
        W.refresh()
    end })
    wv.clear:SetScript("OnHide", function()
        wv.confirm = nil
        wv.clear.label:SetText("Clear all")
    end)
    wv.clear:SetPoint("TOPRIGHT", -PAD - 4, -6)
    wv.switches[2]:SetPoint("RIGHT", wv.clear, "LEFT", -10, 0)
    wv.switches[1]:SetPoint("RIGHT", wv.switches[2], "LEFT", -16, 0)
    wv.list = W.list(f, W.WIDTH - 2 * PAD, W.BODY_H - 58, W.ROW, W.makeRow, W.drawRow)
    wv.list:SetPoint("TOPLEFT", PAD, -58)
end

-- A wished item's rating for the plan, wherever its level is (a placeholder when the class can't use it).
function G.wishRating(ctx, rec)
    local far = {}
    for k, v in pairs(ctx) do far[k] = v end
    far.ahead = 60
    far.worn = ctx.worn
    local slots = G.SLOTS_OF[rec.loc or ""]
    local r = slots and G.rate(far, rec, slots[1])
    if r then
        r.slot = slots[1]
        return r
    end
    return { rec = rec, score = 0, gain = 0, need = rec.req, slot = slots and slots[1] or "", unusable = true }
end

function wv.refresh()
    local ctx = W.context()
    refreshSwitches(wv.switches)
    local entries = {}
    local list = G.wishlist()
    for _, w in ipairs(list) do
        if w.rec then
            local r = G.wishRating(ctx, w.rec)
            local src = w.rec.sources[1]
            local sub = (G.SLOT_LABEL[r.slot] or "") .. "  ·  " .. G.sourceText(src)
            if r.unusable then sub = "Not for your class or faction  ·  " .. G.sourceText(src) end
            entries[#entries + 1] = { r = r, sub = sub, onClick = function() G.open("bis", r.slot) end }
        end
    end
    table.sort(entries, function(a, b)
        if a.r.need ~= b.r.need then return a.r.need < b.r.need end
        return a.r.rec.id < b.r.rec.id
    end)
    local ready = 0
    for _, e in ipairs(entries) do if not e.r.later and not e.r.unusable then ready = ready + 1 end end
    wv.title.sub:SetText(#entries == 0 and "Star gear anywhere in this window to keep track of it."
        or ("%d starred  ·  %d wearable now  ·  click one to see its slot"):format(#entries, ready))
    wv.list:SetEntries(entries, true, "Nothing starred yet.", "Click the star on any item in the other tabs. Starred gear shows here, on screen if you like, and in its tooltip.")
end
