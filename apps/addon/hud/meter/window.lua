-- The meter's window: minimal (a caps header over a faded gold rule, then one line per player, name
-- and amount over a thin class-coloured bar, no panel), and it stays that way on hover: only a caret
-- after the title (the mode menu), the fight's name on the right (recent fights) and three dots at
-- the end (report, reset, options) ease in, in the same type. A click on a player lists their
-- spells; a click on the header goes back.
--
-- Motion runs from one OnUpdate on the holder that idles when nothing moves: bars glide to their new
-- length, plain numbers count up, rows slide to a new rank (rows are keyed by who they show), new rows
-- fade in from the right and leaving ones fade out, and (if the player turns fading on) the whole
-- meter comes up in combat and fades after. Secret values (in combat) can't be tweened or keyed by us: their bars use the client's own
-- interpolation and their rows stay in place.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.meter
local guard = ns.core.guard

local HEADER = 20
local CLASSES = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local NEUTRAL = T.hex("7C8491")

local holder, body, bg, header, empty
local pool, live = {}, {} -- spare rows; rows on screen in slot order
local state = {
    dirty = true, since = 1, -- data to re-read, seconds since the last read
    alpha = 1, hover = 0, idle = 0, moving = true,
    offset = 0, -- scrolled rows
}
M.state = state
M.live = live

local function secret(v) return M.secret(v) end
local function ease(dt, speed) return 1 - math.exp(-dt * speed) end

local function paintText(fs, c) fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end

local function rowHeight(db) return db.textSize + 5 + db.thickness + 6 end

-- Colours --------------------------------------------------------------------------------------------

-- A class colour, or nil. Secret tokens go through C_ClassColor (widgets take secret colours).
local function classColor(class)
    if class == nil then return nil end
    if secret(class) then
        local c = C_ClassColor and M.try(C_ClassColor.GetClassColor, class)
        if not c then return nil end
        local r, g, b = M.try(c.GetRGBA, c)
        if r == nil then return nil end
        return { r, g, b, 1, secret = true }
    end
    local c = type(class) == "string" and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and { c.r, c.g, c.b, 1 } or nil
end

-- Rows -------------------------------------------------------------------------------------------------

local function tooltip(r)
    local e = r.entry
    if not e or M.db.locked then return end
    if e.spell then
        GameTooltip:SetOwner(r, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPRIGHT", r, "TOPLEFT", -10, 0)
        if not pcall(GameTooltip.SetSpellByID, GameTooltip, e.spell) then GameTooltip:SetText(e.name or "") end
        GameTooltip:Show()
        return
    end
    local info = M.modeInfo(M.db.mode)
    GameTooltip:SetOwner(r, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPRIGHT", r, "TOPLEFT", -10, 0)
    local c = (e.color and not e.color.secret) and e.color or C.text
    GameTooltip:SetText(e.name or "", c[1], c[2], c[3])
    GameTooltip:AddLine(info.label .. " · " .. M.segmentLabel(), C.muted[1], C.muted[2], C.muted[3])
    if info.kind == "death" then
        for _, h in ipairs(M.lastHits(e.source) or {}) do
            local left = h.by and (h.name .. "  |cff9298a3" .. h.by .. "|r") or h.name
            GameTooltip:AddDoubleLine(left, h.amount and M.short(h.amount) or "", C.text[1], C.text[2], C.text[3], C.red[1], C.red[2], C.red[3])
        end
    elseif e.who then
        local d = M.spells(M.db.mode, M.db.segment, state.sessionID, e.who)
        for i, sp in ipairs(d and d.spells or {}) do
            if i > 6 then break end
            local pct = d.total > 0 and (" |cff9298a3%d%%|r"):format(math.floor(sp.amount / d.total * 100 + 0.5)) or ""
            GameTooltip:AddDoubleLine(("|T%s:14:14:0:0:64:64:5:59:5:59|t %s"):format(sp.icon, sp.name), M.short(sp.amount) .. pct,
                C.text[1], C.text[2], C.text[3], C.text[1], C.text[2], C.text[3])
        end
        GameTooltip:AddLine("Click for every spell", C.subtle[1], C.subtle[2], C.subtle[3])
    else
        GameTooltip:AddLine("Spells show once the fight ends", C.subtle[1], C.subtle[2], C.subtle[3])
    end
    GameTooltip:Show()
end

local function newRow()
    local r = CreateFrame("Button", nil, body)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 0, 0)
    r.rank = E.text(r, "regular", 10, C.subtle)
    r.rank:SetJustifyH("RIGHT")
    r.nameText = E.text(r, "medium", 11, C.text)
    r.rate = E.text(r, "regular", 10, C.muted)
    r.rate:SetJustifyH("RIGHT")
    r.pct = E.text(r, "regular", 10, C.subtle)
    r.pct:SetJustifyH("RIGHT")
    r.amount = E.text(r, "medium", 11, C.text)
    r.amount:SetJustifyH("RIGHT")
    -- The bar: a faint track, a flat class-coloured fill and a bright tip where it ends.
    r.bar = CreateFrame("StatusBar", nil, r)
    r.bar:SetStatusBarTexture(T.SOLID)
    r.bar:SetMinMaxValues(0, 1)
    r.bar:SetValue(0)
    r.track = T.solid(r.bar, "BACKGROUND", T.alpha(C.text, 0.06))
    r.track:SetAllPoints()
    local fill = r.bar:GetStatusBarTexture()
    r.tip = r.bar:CreateTexture(nil, "OVERLAY")
    r.tip:SetTexture(T.SOLID)
    r.tip:SetVertexColor(1, 1, 1, 0.7)
    r.tip:SetWidth(T.px() * 2)
    r.tip:SetPoint("TOP", fill, "TOPRIGHT")
    r.tip:SetPoint("BOTTOM", fill, "BOTTOMRIGHT")
    r:SetScript("OnEnter", function(self)
        if M.db.locked then return end
        tooltip(self)
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", guard(function(self, button)
        if button == "RightButton" then
            if state.drill then return M.back() end
            return M.actions(self)
        end
        local e = self.entry
        if not state.drill and e and e.who and M.modeInfo(M.db.mode).kind ~= "death" then M.drill(e) end
    end))
    return r
end

-- Lays one row's widgets out for the current settings (on creation and after an option change).
local function shape(r, db, drill)
    local size, thick = db.textSize, db.thickness
    local w = db.width
    local icons = drill or db.icons
    r:SetSize(w, rowHeight(db) - 6)
    r.icon:SetShown(icons)
    r.icon:SetSize(size + 4, size + 4)
    local left = icons and (size + 9) or 0
    for _, fs in ipairs({ r.nameText, r.amount }) do fs:SetFontObject(T.font("medium", size)) end
    for _, fs in ipairs({ r.rate, r.pct, r.rank }) do fs:SetFontObject(T.font("regular", size - 1)) end
    r.rank:ClearAllPoints()
    r.rank:SetPoint("TOPLEFT", left, 0)
    r.rank:SetWidth(size + 2)
    local rank = db.rank and not drill
    r.rank:SetShown(rank)
    r.nameText:ClearAllPoints()
    r.nameText:SetPoint("TOPLEFT", left + (rank and size + 7 or 0), 0)
    r.nameText:SetPoint("RIGHT", r.amount, "LEFT", -8, 0)
    -- Right to left: share, per second, amount; a hidden column takes no room.
    local x = 0
    r.pct:ClearAllPoints()
    r.pct:SetPoint("TOPRIGHT", 0, 0)
    r.pct:SetWidth(size * 3)
    if r.showPct then x = x + size * 3 + 4 end
    r.rate:ClearAllPoints()
    r.rate:SetPoint("TOPRIGHT", -x, 0)
    r.rate:SetWidth(size * 4)
    if r.showRate then x = x + size * 4 + 4 end
    r.amount:ClearAllPoints()
    r.amount:SetPoint("TOPRIGHT", -x, 0)
    r.bar:ClearAllPoints()
    r.bar:SetPoint("BOTTOMLEFT", left, 0)
    r.bar:SetPoint("BOTTOMRIGHT", 0, 0)
    r.bar:SetHeight(thick)
end

local function take()
    local r = table.remove(pool) or newRow()
    r.a, r.slide, r.leaving = 0, 10, nil
    r.frac, r.val, r.rateVal, r.secretBar = nil, nil, nil, nil
    r:EnableMouse(not M.db.locked)
    r:SetAlpha(0)
    r:Show()
    return r
end

local function place(r)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", body, "TOPLEFT", (r.slide or 0), -(HEADER + 4 + r.y))
end

function M.placeHeader()
    header:ClearAllPoints()
    header:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(state.top or 0))
    header:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -(state.top or 0))
end

local function numbers(r)
    local e = r.entry
    if r.val then r.amount:SetText(e.clock and M.clock(r.val) or M.short(r.val)) end
    if r.rateVal then r.rate:SetText(M.short(r.rateVal)) end
end

-- Puts an entry on a row: text and colours now, bar and numbers as tween targets.
local function fill(r, e, db, motion)
    r.entry = e
    r.showRate = db.rate and (e.rate ~= nil or e.rawRate ~= nil)
    r.showPct = db.percent and e.pct ~= nil
    shape(r, db, state.drill ~= nil)
    r.rank:SetText(e.rank and tostring(e.rank) or "")
    r.nameText:SetText(e.name or "")
    paintText(r.nameText, e.me and C.gold or C.text)
    local c = e.color or NEUTRAL
    pcall(r.bar.SetStatusBarColor, r.bar, c[1], c[2], c[3], 0.9)
    if e.icon then
        r.icon:SetTexture(e.icon)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    elseif e.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[e.class] then
        local t = CLASS_ICON_TCOORDS[e.class]
        r.icon:SetTexture(CLASSES)
        r.icon:SetTexCoord(t[1] + 0.02, t[2] - 0.02, t[3] + 0.02, t[4] - 0.02)
    else
        r.icon:SetTexture(T.CIRCLE)
        r.icon:SetTexCoord(0, 1, 0, 1)
    end
    r.pct:SetShown(r.showPct)
    r.rate:SetShown(r.showRate)
    if r.showPct then r.pct:SetText(("%d%%"):format(math.floor(e.pct + 0.5))) end
    -- Bar: a plain fraction we ease ourselves, or a secret the client eases.
    if e.frac then
        r.target = e.frac
        if r.secretBar or not motion or not r.frac then r.frac = e.frac end
        r.secretBar = nil
        r.bar:SetMinMaxValues(0, 1)
        r.bar:SetValue(r.frac)
    else
        r.secretBar = true
        r.target, r.frac = nil, nil
        pcall(r.bar.SetMinMaxValues, r.bar, 0, e.max or 1)
        local I = motion and Enum and Enum.StatusBarInterpolation
        if I and I.ExponentialEaseOut ~= nil then pcall(r.bar.SetValue, r.bar, e.raw, I.ExponentialEaseOut)
        else pcall(r.bar.SetValue, r.bar, e.raw) end
    end
    -- Numbers: plain ones count up from where they were; secret ones are set as they are.
    if e.amount then
        r.goal = e.amount
        if not r.val or not motion or e.clock then r.val = e.amount end
    else
        r.goal, r.val = nil, nil
        r.amount:SetText(e.text or M.amount(e.rawAmount))
    end
    if e.rate then
        r.rateGoal = e.rate
        if not r.rateVal or not motion then r.rateVal = e.rate end
    else
        r.rateGoal, r.rateVal = nil, nil
        r.rate:SetText(r.showRate and M.amount(e.rawRate) or "")
    end
    numbers(r)
end

-- Data to entries ------------------------------------------------------------------------------------

function M.segmentLabel()
    if state.sessionID then return state.sessionName or "Earlier fight" end
    return M.db.segment == "overall" and "Overall" or "Current fight"
end

-- Players (or one player's spells) as display entries, and the duration to show.
local function entries(db)
    local list = {}
    if state.drill then
        local d = M.spells(db.mode, db.segment, state.sessionID, state.drill)
        state.drillEmpty = not d or #d.spells == 0
        for i, sp in ipairs(d and d.spells or {}) do
            list[i] = {
                key = "s" .. tostring(sp.id or sp.name), spell = sp.id, name = sp.name, icon = sp.icon,
                color = state.drill.color, amount = sp.amount, rate = sp.rate,
                frac = d.max > 0 and sp.amount / d.max or 0,
                pct = d.total > 0 and sp.amount / d.total * 100 or nil,
            }
        end
        return list
    end
    local view = M.read(db.mode, db.segment, state.sessionID)
    state.view = view
    state.duration = view.duration
    local info = M.modeInfo(db.mode)
    for i, s in ipairs(view.sources) do
        local e = { source = s, rank = i, me = M.isMe(s), who = M.identify(s) }
        local id = e.who and (e.who.guid or e.who.creature)
        local name = s.name
        e.key = id and ("g" .. tostring(id)) or ((not secret(name) and type(name) == "string") and ("n" .. name)) or ("#" .. i)
        e.name = name
        e.class = (not secret(s.classFilename) and type(s.classFilename) == "string") and s.classFilename or nil
        e.color = classColor(s.classFilename)
        if e.who then e.who.color = e.color end
        local total, rate = s.totalAmount, s.amountPerSecond
        local plainTotal = M.num(total)
        if info.kind == "death" then
            e.frac = 1
            local t = M.num(s.deathTimeSeconds)
            if t and t >= 0 then e.amount, e.clock = t, true
            elseif secret(s.deathTimeSeconds) then e.rawAmount = s.deathTimeSeconds
            else e.text = "" end
        else
            if plainTotal then
                local max = M.num(view.max)
                e.frac = (max and max > 0) and plainTotal / max or 0
                if view.total and view.total > 0 then e.pct = plainTotal / view.total * 100 end
            else
                e.raw, e.max = total, view.max
            end
            -- Per-second modes lead with the rate; counts have none.
            local first, second = total, rate
            if info.kind == "rate" then first, second = rate, total end
            if M.num(first) then e.amount = first else e.rawAmount = first end
            if info.kind ~= "count" then
                if M.num(second) then e.rate = second elseif second ~= nil then e.rawRate = second end
            end
        end
        list[#list + 1] = e
    end
    return list
end

-- Which entries get a row: a scrolled window, with you kept in the last slot when you're below it.
local function visible(list, n)
    state.offset = math.max(0, math.min(state.offset, math.max(0, #list - n)))
    local out = {}
    for i = state.offset + 1, math.min(#list, state.offset + n) do out[#out + 1] = list[i] end
    if not state.drill and #out == n then
        local shown = false
        for _, e in ipairs(out) do if e.me then shown = true end end
        if not shown then
            for i = state.offset + n + 1, #list do
                if list[i].me then out[n] = list[i] break end
            end
        end
    end
    return out
end

-- Re-reads the data and gives every visible entry a row: rows keep their player (so they slide when
-- ranks change), new players get a fresh row that fades in, rows left over fade out.
function M.render()
    if not holder then return end
    local db = M.db
    local motion = db.motion
    local list = M.available() and entries(db) or {}
    local shown = visible(list, db.rows)
    local byKey = {}
    for _, r in ipairs(live) do
        if r.key and not r.leaving then byKey[r.key] = r end
    end
    local step = rowHeight(db)
    local keep = {}
    -- The list hugs the meter's bottom edge (its spot is over the minimap), so more players grow it
    -- upward; the header slides up with them.
    local lift = (db.rows - math.max(#shown, 1)) * step
    state.topGoal = lift
    if not motion or state.top == nil then state.top = lift; M.placeHeader() end
    -- Rows keep their player; when the keys change kind (a fight starts and hides who's who, or
    -- ends and shows it again), a row stays with its slot instead of crossfading with a new one.
    local rows = {}
    for i, e in ipairs(shown) do
        rows[i] = byKey[e.key]
        byKey[e.key] = nil
    end
    for i, e in ipairs(shown) do
        if not rows[i] then
            for k, r in pairs(byKey) do
                if r.slot == i and (k:sub(1, 1) == "#" or e.key:sub(1, 1) == "#") then
                    rows[i] = r
                    r.key = e.key
                    byKey[k] = nil
                    break
                end
            end
        end
    end
    for i, e in ipairs(shown) do
        local r = rows[i]
        if not r then
            r = take()
            r.key = e.key
            r.y = lift + (i - 1) * step
            if not motion then r.a, r.slide = 1, 0 end
        end
        r.leaving = nil
        r.ty = lift + (i - 1) * step
        r.slot = i
        if not motion then r.y = r.ty end
        fill(r, e, db, motion)
        -- The driver moves rows from here; this puts them right when nothing will move.
        place(r)
        r:SetAlpha(r.a)
        keep[#keep + 1] = r
    end
    for _, r in pairs(byKey) do
        r.leaving = true
        r.key = nil
        if not motion then r.a = 0 end
        keep[#keep + 1] = r
    end
    for _, r in ipairs(live) do
        if r.leaving and not r.key then
            local found = false
            for _, k in ipairs(keep) do if k == r then found = true end end
            if not found then keep[#keep + 1] = r end
        end
    end
    wipe(live)
    for i, r in ipairs(keep) do live[i] = r end
    -- Header and empty state.
    M.paintHeader()
    local none = #shown == 0
    empty:SetShown(none)
    if none then
        if state.drill then empty:SetText("Spells show once the fight ends")
        elseif not M.available() then empty:SetText("No combat data on this client")
        else empty:SetText("No fights yet") end
    end
    state.moving = true
    state.dirty, state.since = false, 0
end

-- Header -------------------------------------------------------------------------------------------

function M.paintHeader()
    local info = M.modeInfo(M.db.mode)
    local drill = state.drill
    header.title:SetText(drill and (drill.name or "Spells") or info.label:upper())
    header.back:SetShown(drill ~= nil)
    header.title:ClearAllPoints()
    header.title:SetPoint("LEFT", drill and 12 or 0, 0)
    local c = drill and (drill.color and not drill.color.secret and drill.color) or C.goldSoft
    paintText(header.title, drill and c or C.goldDim)
    if not drill then M.paintHover() end
    header.segment:SetText(M.segmentLabel())
    local d = state.duration
    header.clock:SetText(d and M.clock(d) or "")
end

local function buildHeader()
    header = CreateFrame("Frame", nil, body)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(HEADER)
    header.back = header:CreateTexture(nil, "ARTWORK")
    header.back:SetTexture(T.ARROW)
    header.back:SetSize(8, 8)
    header.back:SetRotation(math.pi / 2)
    header.back:SetVertexColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3])
    header.back:SetPoint("LEFT", 0, 0)
    header.title = E.text(header, "display", 10, C.goldDim)
    header.chev = header:CreateTexture(nil, "ARTWORK")
    header.chev:SetTexture(T.ARROW)
    header.chev:SetSize(7, 7)
    header.chev:SetRotation(math.pi)
    header.chev:SetVertexColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3])
    header.chev:SetPoint("LEFT", header.title, "RIGHT", 5, 0)
    header.clock = E.text(header, "regular", 10, C.subtle)
    header.clock:SetPoint("RIGHT", 0, 0)
    header.clock:SetJustifyH("RIGHT")
    -- The actions: three small dots at the right end, shown on hover (the clock steps aside for them).
    header.dots = CreateFrame("Button", nil, header)
    header.dots:SetSize(12, HEADER)
    header.dots:SetPoint("RIGHT", 0, 0)
    header.dots:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    header.dots.marks = {}
    for i = 1, 3 do
        local d = T.dot(header.dots, 3, C.muted, "OVERLAY")
        d:SetPoint("CENTER", (i - 2) * 4, 0)
        header.dots.marks[i] = d
    end
    header.dots:SetScript("OnEnter", function(self) for _, d in ipairs(self.marks) do d:SetVertexColor(C.gold[1], C.gold[2], C.gold[3]) end end)
    header.dots:SetScript("OnLeave", function(self) for _, d in ipairs(self.marks) do d:SetVertexColor(C.muted[1], C.muted[2], C.muted[3]) end end)
    header.dots:SetScript("OnClick", guard(function(self) M.actions(self) end))
    header.dots:SetAlpha(0)
    header.segment = E.text(header, "regular", 10, C.muted)
    header.segment:SetPoint("RIGHT", header.clock, "LEFT", -8, 0)
    header.segment:SetJustifyH("RIGHT")
    header.rule = T.fadedLine(header, T.alpha(C.goldDim, 0.55))
    header.rule:SetPoint("BOTTOMLEFT", 0, 1)
    header.rule:SetPoint("BOTTOMRIGHT", 0, 1)
    -- Two click areas: the title (modes, or back) and the fight (recent fights). Right-click: actions.
    local function area(onLeft)
        local b = CreateFrame("Button", nil, header)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", guard(function(self, button)
            if button == "RightButton" then return M.actions(self) end
            onLeft(self)
        end))
        return b
    end
    header.modeArea = area(function(self)
        if state.drill then return M.back() end
        M.modeMenu(self)
    end)
    header.modeArea:SetPoint("TOPLEFT")
    header.modeArea:SetPoint("BOTTOMRIGHT", header, "BOTTOM")
    header.segArea = area(function(self) M.segmentMenu(self) end)
    header.segArea:SetPoint("TOPLEFT", header, "TOP")
    header.segArea:SetPoint("BOTTOMRIGHT", -16, 0)
    header.dots:SetFrameLevel(header.segArea:GetFrameLevel() + 2)
end

-- Menus ----------------------------------------------------------------------------------------------

function M.modeMenu(owner)
    local items = {}
    for _, m in ipairs(M.modes()) do
        local key = m[1]
        items[#items + 1] = { text = m[2], icon = m[3], checked = key == M.db.mode, onClick = function()
            state.offset = 0
            E.set("meter.mode", key)
        end }
    end
    E.menu(owner, items, { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", y = -6, width = 170 })
end

function M.segmentMenu(owner)
    local function pick(segment, id, name)
        return function()
            state.sessionID, state.sessionName, state.drill, state.offset = id, name, nil, 0
            if segment and segment ~= M.db.segment then E.set("meter.segment", segment) else M.render() end
        end
    end
    local items = {
        { text = "Current fight", checked = not state.sessionID and M.db.segment == "current", onClick = pick("current") },
        { text = "Overall", checked = not state.sessionID and M.db.segment == "overall", onClick = pick("overall") },
    }
    local recent = M.sessions(10)
    if #recent > 0 then
        items[#items + 1] = { header = "Recent fights" }
        for _, s in ipairs(recent) do
            items[#items + 1] = { text = s.name, right = s.duration and M.clock(s.duration) or nil,
                checked = state.sessionID == s.id, onClick = pick(nil, s.id, s.name) }
        end
    end
    E.menu(owner, items, { point = "TOPRIGHT", relativePoint = "BOTTOMRIGHT", y = -6, width = 190 })
end

-- Reports go out only on the player's click, only to their own group (or their own chat frame when
-- solo), and only once the fight's numbers are plain.
function M.report()
    local lines = state.view and M.reportLines(state.view, 5)
    if not lines then return E.print("The numbers are hidden until the fight ends.") end
    local head = ("%s · %s"):format(M.modeInfo(M.db.mode).label, M.segmentLabel())
    local channel = (IsInRaid and IsInRaid()) and "RAID" or ((IsInGroup and IsInGroup()) and "PARTY") or nil
    local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not channel or not send then
        E.print(head)
        for _, l in ipairs(lines) do E.print(l) end
        return
    end
    send(head, channel)
    for _, l in ipairs(lines) do send(l, channel) end
end

function M.actions(owner)
    local solo = not (IsInGroup and IsInGroup())
    E.menu(owner, {
        { text = solo and "Show the top five in chat" or "Report to your group", onClick = M.report },
        { text = "Reset every fight", color = C.red, onClick = function()
            if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then M.try(C_DamageMeter.ResetAllCombatSessions) end
            state.sessionID, state.drill = nil, nil
            state.dirty = true
        end },
        { text = "Meter options", onClick = function() E.options("meter") end },
    }, { point = "TOPRIGHT", relativePoint = "BOTTOMRIGHT", y = -6, width = 190 })
end

function M.drill(e)
    state.drill, state.offset = e.who, 0
    M.render()
end

function M.back()
    state.drill, state.offset = nil, 0
    M.render()
end

-- The driver -----------------------------------------------------------------------------------------

-- One OnUpdate for everything: data refresh (throttled), row motion, number count-up, hover reveal
-- and the out-of-combat fade. Nothing allocates per frame except number text while it counts.
local textClock = 0
local function drive(_, dt)
    local db = M.db
    if not db then return end
    state.since = state.since + dt
    if state.dirty and state.since >= 0.2 then M.render() end
    -- Live fights tick even when the client sends no event (the clock, secret bars).
    if M.fighting and state.since >= 0.5 then M.render() end

    local over = holder:IsMouseOver() or E.menuOpen()
    local unlocked = E.unlocked and E.unlocked()
    -- Hover reveal (controls, the faint panel).
    local hoverGoal = (over and not db.locked) and 1 or 0
    if state.hover ~= hoverGoal then
        state.hover = state.hover + (hoverGoal - state.hover) * ease(dt, 14)
        if math.abs(state.hover - hoverGoal) < 0.01 then state.hover = hoverGoal end
        M.paintHover()
    end
    -- Fade: full in combat, while pointed at or in edit mode; quiet a while after.
    local goal = 1
    if db.fade and not M.fighting and not over and not unlocked then
        state.idle = state.idle + dt
        if state.idle >= db.fadeDelay then goal = db.fadeAlpha end
    else
        state.idle = 0
    end
    if state.alpha ~= goal then
        local speed = goal > state.alpha and 10 or 2.5
        state.alpha = state.alpha + (goal - state.alpha) * (db.motion and ease(dt, speed) or 1)
        if math.abs(state.alpha - goal) < 0.005 then state.alpha = goal end
        holder:SetAlpha(state.alpha)
    end

    if not state.moving then return end
    local k, kSlow = ease(dt, 9), ease(dt, 6)
    textClock = textClock + dt
    local tickText = textClock >= 0.04
    if tickText then textClock = 0 end
    local still = true
    if state.topGoal and state.top ~= state.topGoal then
        state.top = state.top + (state.topGoal - state.top) * kSlow
        if math.abs(state.top - state.topGoal) < 0.3 then state.top = state.topGoal end
        M.placeHeader()
        still = false
    end
    for i = #live, 1, -1 do
        local r = live[i]
        local aGoal = r.leaving and 0 or 1
        if r.a ~= aGoal then
            r.a = r.a + (aGoal - r.a) * k
            if math.abs(r.a - aGoal) < 0.01 then r.a = aGoal end
            r:SetAlpha(r.a)
            still = false
        end
        if r.leaving and r.a == 0 then
            r:Hide()
            r.entry, r.leaving = nil, nil
            table.remove(live, i)
            pool[#pool + 1] = r
        else
            local moved = false
            if r.y ~= r.ty then
                r.y = r.y + (r.ty - r.y) * kSlow
                if math.abs(r.y - r.ty) < 0.3 then r.y = r.ty end
                moved = true
            end
            if r.slide ~= 0 then
                r.slide = r.slide * (1 - k)
                if math.abs(r.slide) < 0.2 then r.slide = 0 end
                moved = true
            end
            if moved then place(r) still = false end
            if r.target and r.frac ~= r.target then
                r.frac = r.frac + (r.target - r.frac) * kSlow
                if math.abs(r.frac - r.target) < 0.001 then r.frac = r.target end
                r.bar:SetValue(r.frac)
                still = false
            end
            local counting = false
            if r.goal and r.val ~= r.goal then
                r.val = r.val + (r.goal - r.val) * kSlow
                if math.abs(r.val - r.goal) < 0.5 then r.val = r.goal end
                counting = true
            end
            if r.rateGoal and r.rateVal ~= r.rateGoal then
                r.rateVal = r.rateVal + (r.rateGoal - r.rateVal) * kSlow
                if math.abs(r.rateVal - r.rateGoal) < 0.05 then r.rateVal = r.rateGoal end
                counting = true
            end
            if counting then
                still = false
                if tickText or (r.val == r.goal and r.rateVal == r.rateGoal) then numbers(r) end
            end
        end
    end
    if still then state.moving = false end
end

function M.paintHover()
    local h = state.hover
    header.chev:SetAlpha(state.drill and 0 or h)
    -- The fight's name is a control, shown on hover; it stays when it isn't the current fight.
    local pinned = state.sessionID ~= nil or M.db.segment ~= "current"
    header.segment:SetAlpha(pinned and math.max(0.75, h) or h)
    if not state.drill then
        local a, b = C.goldDim, C.goldSoft
        header.title:SetTextColor(a[1] + (b[1] - a[1]) * h, a[2] + (b[2] - a[2]) * h, a[3] + (b[3] - a[3]) * h)
    end
    -- The dots ease in at the right end and the clock steps aside for them; nothing else changes,
    -- so pointing at the meter keeps its resting look.
    header.dots:SetAlpha(h)
    header.clock:SetPoint("RIGHT", -16 * h, 0)
end

-- The panel behind it: only ever the player's own opacity (0 by default), never a hover flash.
function M.paintPanel()
    local a = M.db.opacity
    bg:SetFill(T.alpha(C.bg, a))
    bg:SetBorder(T.alpha(C.line, math.min(1, a * 1.4)))
end

-- Build and settings ---------------------------------------------------------------------------------

function M.layout()
    local db = M.db
    local w = db.width
    local h = HEADER + 4 + db.rows * rowHeight(db)
    body:SetSize(w, h)
    body:SetScale(db.scale)
    holder:SetSize(w * db.scale, h * db.scale)
    local mouse = not db.locked
    for _, f in ipairs({ header.modeArea, header.segArea, header.dots }) do f:EnableMouse(mouse) end
    body:EnableMouseWheel(mouse)
    for _, r in ipairs(live) do r:EnableMouse(mouse) end
    for _, r in ipairs(pool) do r:EnableMouse(mouse) end
    M.paintHover()
    M.paintPanel()
    if not db.fade then state.alpha = 1 holder:SetAlpha(1) end
end

-- Its default spot: over the minimap in the bottom-right corner, centred on it (the minimap's own
-- default, so the two can't drift apart); the corner itself without the minimap part.
function M.home()
    local mm = E.movers and E.movers.Minimap
    local d = mm and mm.default
    if not (d and d[1] == "BOTTOMRIGHT" and d[2] == "BOTTOMRIGHT") then
        return { "BOTTOMRIGHT", "BOTTOMRIGHT", -16, E.cluster.margin }
    end
    local size = mm.frame:GetWidth() or 0
    local w = holder:GetWidth() or 0
    -- Over the minimap's whole footprint: its frame and the zone and clock line above it.
    local maps = E.modules.maps
    local headroom = maps and maps.running and maps.headroom and maps.headroom() or 0
    return { "BOTTOMRIGHT", "BOTTOMRIGHT", math.floor(d[3] - size / 2 + w / 2 + 0.5), d[4] + (mm.frame:GetHeight() or 0) + headroom + 6 }
end

function M.build()
    holder = CreateFrame("Frame", "WaiMeter", UIParent)
    holder:SetFrameStrata("LOW")
    body = CreateFrame("Frame", nil, holder)
    body:SetPoint("TOPLEFT")
    -- No panel unless the player asks for one (the opacity option); hovering never brings one up.
    local p = CreateFrame("Frame", nil, body)
    p:SetPoint("TOPLEFT", -8, 6)
    p:SetPoint("BOTTOMRIGHT", 8, -4)
    p:SetFrameLevel(math.max(0, (body:GetFrameLevel() or 1) - 1))
    bg = T.box(p, 8, T.alpha(C.bg, 0), T.alpha(C.line, 0))
    M.panel = p
    buildHeader()
    empty = E.text(body, "regular", 11, C.subtle)
    empty:SetPoint("TOP", header, "BOTTOM", 0, -6)
    empty:SetJustifyH("CENTER")
    body:SetScript("OnMouseWheel", guard(function(_, delta)
        state.offset = math.max(0, state.offset - delta)
        M.render()
    end))
    holder:SetScript("OnUpdate", guard(drive))
    M.holder, M.body, M.header = holder, body, header
    M.layout()
    E.mover(holder, "Meter", "Damage meter", M.home())
end

function M:Initialize()
    M.build()
    M.hideBlizzard()
    local function dirty() state.dirty = true end
    E.on("DAMAGE_METER_COMBAT_SESSION_UPDATED", dirty)
    E.on("DAMAGE_METER_CURRENT_SESSION_UPDATED", dirty)
    E.on("DAMAGE_METER_RESET", function()
        state.sessionID, state.sessionName, state.drill, state.offset = nil, nil, nil, 0
        dirty()
    end)
    E.on("PLAYER_ENTERING_WORLD", dirty)
    E.on("PLAYER_REGEN_DISABLED", function()
        M.fighting = true
        if M.db.autoCurrent then state.sessionID, state.sessionName, state.drill, state.offset = nil, nil, nil, 0 end
        dirty()
    end)
    E.on("PLAYER_REGEN_ENABLED", function()
        M.fighting = false
        state.idle = 0
        dirty()
    end)
    M.fighting = InCombatLockdown()
    -- Out of combat at login it starts quiet, as if the last fight had faded.
    state.idle = M.db.fadeDelay
    state.alpha = (M.db.fade and not M.fighting) and M.db.fadeAlpha or 1
    holder:SetAlpha(state.alpha)
    self:Update()
end

function M:Update()
    if not holder then return end
    M.layout()
    state.dirty = true
    M.render()
end
