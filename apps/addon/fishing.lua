-- Fishing mode: a calm panel (skill, lure, what's biting here, the session) and fishing-aware
-- replies. It only reads: the Fishing channel, fishing loot as it opens, skill, pole and lure. The
-- player casts, hooks and loots every fish themselves; nothing here casts, loots, clicks or binds.
-- There's no event for a bite, so the only cue is quieter music and ambience while the mode is on,
-- which lets the game's own splash stand out.
--
-- Everything is wai's own: client state, the catches it counts per character, and zone ranges, lures
-- and the levelling route from Wowhead's public guide (fishingdata.lua). Inspired by Forever Fishing
-- (Hamish336, the Forever Addon Family); none of its code or data is used. Fish lists per zone aren't
-- bundled; the agent looks those up on Wowhead and Everloot when asked.

local _, ns = ...
local T = ns.theme
local C = T.C
local fishing = {}
ns.fishing = fishing

local POLE_CLASS, POLE_SUBCLASS = 2, 20 -- Weapon, Fishing Poles
local FISHING_LINE = 356
local ACTIVE = 60 -- seconds after a cast that still count as fishing time
local QUIET = 0.25 -- music and ambience volume while fishing, as a share of the player's own
local ROWS = 5

local D = ns.fishingData
local usable = ns.context.usable
local function num(v) return usable(v) and type(v) == "number" and v or nil end
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return unpack(r, 2)
end

local function db()
    WaiCharDB.fishing = WaiCharDB.fishing or {}
    local d = WaiCharDB.fishing
    d.session = d.session or { casts = 0, catches = 0, seconds = 0, zones = {} }
    d.zones = d.zones or {}
    d.names = d.names or {}
    d.perPoint = d.perPoint or {}
    d.sinceUp = d.sinceUp or 0
    return d
end

function fishing.on() return WaiCharDB and WaiCharDB.fishing and WaiCharDB.fishing.on or false end

-- Client state ----------------------------------------------------------------------------------------

local function spellName()
    local name = C_Spell and C_Spell.GetSpellName and call(C_Spell.GetSpellName, 7620)
    if usable(name) and type(name) == "string" then return name end
    return _G.FISHING or "Fishing"
end

local function triple(rank, max, mod)
    rank, max = num(rank), num(max)
    if rank and rank > 0 and max and max > 0 then return { rank = rank, max = max, mod = num(mod) or 0 } end
end

-- { rank, max, mod } for Fishing, or nil if it isn't learned. The structured APIs include gear and
-- lure bonuses in mod; the old skill list is the fallback.
function fishing.skill()
    local info = C_TradeSkillUI and call(C_TradeSkillUI.GetProfessionInfoBySkillLineID, FISHING_LINE)
    local s = type(info) == "table" and triple(info.skillLevel, info.maxSkillLevel, info.skillModifier)
    if s then return s end
    info = C_SkillInfo and call(C_SkillInfo.GetSkillLineInfoByID, FISHING_LINE)
    s = type(info) == "table" and triple(info.rank, info.maxRank, info.modifier)
    if s then return s end
    local index = select(4, call(GetProfessions))
    if num(index) then
        local _, _, rank, max, _, _, _, mod = call(GetProfessionInfo, index)
        s = triple(rank, max, mod)
        if s then return s end
    end
    if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
    local wanted = spellName()
    for i = 1, GetNumSkillLines() do
        local name, header, _, rank, _, mod, max = GetSkillLineInfo(i)
        if usable(name) and not header and name == wanted then return triple(rank, max, mod) end
    end
end

-- The main-hand item's name, and whether it's a fishing pole.
function fishing.pole()
    local link = GetInventoryItemLink and GetInventoryItemLink("player", 16)
    if not (usable(link) and type(link) == "string") then return nil, false end
    local name = link:match("%[(.-)%]") or "?"
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, _, _, class, sub = call(instant, link)
    if num(class) and num(sub) then return name, class == POLE_CLASS and sub == POLE_SUBCLASS end
    local subType = select(7, call(GetItemInfo, link))
    return name, subType == "Fishing Poles"
end

-- Seconds left on the main hand's temporary enchant (a lure on a pole), or nil.
function fishing.lure()
    local has, ms = call(GetWeaponEnchantInfo)
    if usable(has) and has and num(ms) and ms > 0 then return ms / 1000 end
end

function fishing.clock(s)
    s = math.floor(s)
    if s >= 3600 then return ("%dh %dm"):format(s / 3600, (s % 3600) / 60) end
    if s >= 60 then return ("%dm"):format(s / 60) end
    return ("%ds"):format(s)
end

local function timer(s) return ("%d:%02d"):format(s / 60, s % 60) end

local function zone()
    local z = GetZoneText and GetZoneText()
    return usable(z) and z or "?"
end

local function subzone()
    local z = GetSubZoneText and GetSubZoneText()
    return usable(z) and z ~= "" and z or nil
end

-- Base plus gear, lure and food: what the zone ranges are measured against.
local function effective(s) return s and (s.rank + s.mod) end

-- This spot's range and how the player stands against it: "low" (can't fish), "some" (some get
-- away) or "full"; nil when the guide doesn't list it.
function fishing.spot()
    local min, full = D.range(zone(), subzone())
    if not min then return nil end
    local e = effective(fishing.skill()) or 0
    return { min = min, full = full, state = e < min and "low" or e < full and "some" or "full" }
end

-- Session tracking ------------------------------------------------------------------------------------

local lastCast = nil -- GetTime() of the latest cast; fishing time accrues within ACTIVE of it

local function checkSkill()
    local d, s = db(), fishing.skill()
    if not s then return end
    if d.lastRank and s.rank > d.lastRank and d.sinceUp > 0 then
        -- Catches that bought this point, kept for an average (the last ten).
        table.insert(d.perPoint, d.sinceUp)
        while #d.perPoint > 10 do table.remove(d.perPoint, 1) end
        d.sinceUp = 0
    end
    d.lastRank = s.rank
end

local function catch()
    local d = db()
    local z = zone()
    local sz = d.session.zones[z] or {}
    d.session.zones[z] = sz
    local life = d.zones[z] or {}
    d.zones[z] = life
    for slot = 1, (call(GetNumLootItems) or 0) do
        local link = call(GetLootSlotLink, slot)
        local id = usable(link) and type(link) == "string" and tonumber(link:match("item:(%d+)"))
        if id then
            local _, name, qty = call(GetLootSlotInfo, slot)
            qty = num(qty) or 1
            sz[id] = (sz[id] or 0) + qty
            life[id] = (life[id] or 0) + qty
            if usable(name) and type(name) == "string" then d.names[id] = name end
        end
    end
    d.session.catches = d.session.catches + 1
    d.sinceUp = d.sinceUp + 1
    checkSkill()
end

function fishing.newSession()
    db().session = { casts = 0, catches = 0, seconds = 0, zones = {} }
    lastCast = nil
    fishing.refresh()
end

-- Sound: quieter music and ambience while the mode is on -------------------------------------------

local VOLUMES = { music = "Sound_MusicVolume", ambience = "Sound_AmbienceVolume" }

-- Puts back only what is still ours: a slider the player moved since stays where they put it.
local function restoreSound()
    local d = WaiCharDB and WaiCharDB.fishing
    local saved = d and d.sound
    if not saved then return end
    for key, cvar in pairs(VOLUMES) do
        local now, set = tonumber(GetCVar(cvar)), tonumber(saved.set[key])
        if saved[key] and now and set and math.abs(now - set) < 0.006 then SetCVar(cvar, saved[key]) end
    end
    d.sound = nil
end

local function quietSound()
    local d = db()
    if d.sound or d.loud then return end
    local saved = { set = {} }
    for key, cvar in pairs(VOLUMES) do
        local v = tonumber(GetCVar(cvar))
        if v then
            saved[key] = GetCVar(cvar)
            saved.set[key] = ("%.2f"):format(v * QUIET)
            SetCVar(cvar, saved.set[key])
        end
    end
    d.sound = saved
end

function fishing.quiet() return not db().loud end

function fishing.setQuiet(on)
    db().loud = (not on) or nil
    restoreSound()
    if on and fishing.on() then quietSound() end
end

-- The panel -------------------------------------------------------------------------------------------

local panel

local function row(parent)
    local r = {}
    r.name = T.label(parent, "regular", 11, C.text)
    r.name:SetWordWrap(false)
    r.count = T.label(parent, "regular", 11, C.muted)
    r.count:SetJustifyH("RIGHT")
    return r
end

local function build()
    panel = CreateFrame("Frame", "WaiFishing", UIParent)
    panel:SetSize(240, 252)
    panel:SetFrameStrata("MEDIUM")
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        WaiDB.fishPos = { x = x, y = y }
    end)
    T.panel(panel, 10)

    panel.title = T.label(panel, "display", 11, C.gold)
    panel.title:SetPoint("TOPLEFT", 12, -10)
    panel.title:SetText("FISHING MODE")
    local close = T.button(panel, "ghost", nil, { width = 22, height = 22, radius = 11, onClick = function() fishing.setMode(false) end })
    close:SetPoint("TOPRIGHT", -6, -5)
    close.label = T.label(close, "regular", 15, C.goldSoft)
    close.label:SetPoint("CENTER", 0, 1)
    close.label:SetText("×")
    close.Paint(false)

    panel.skill = T.label(panel, "display", 13, C.text)
    panel.skill:SetPoint("TOPLEFT", 12, -32)
    panel.track = T.solid(panel, "ARTWORK", C.line)
    panel.track:SetHeight(2)
    panel.track:SetPoint("TOPLEFT", 12, -52)
    panel.track:SetPoint("TOPRIGHT", -12, -52)
    panel.fill = T.solid(panel, "OVERLAY", C.goldSoft)
    panel.fill:SetHeight(2)
    panel.fill:SetPoint("TOPLEFT", panel.track, "TOPLEFT")
    panel.next = T.label(panel, "regular", 11, C.muted)
    panel.next:SetPoint("TOPLEFT", 12, -60)
    panel.next:SetPoint("RIGHT", -12, 0)
    panel.gear = T.label(panel, "regular", 11, C.muted)
    panel.gear:SetPoint("TOPLEFT", 12, -76)
    panel.gear:SetPoint("RIGHT", -12, 0)
    panel.gear:SetWordWrap(false)

    local line = T.fadedLine(panel, T.alpha(C.goldDim, 0.7))
    line:SetPoint("TOPLEFT", 12, -96)
    line:SetPoint("TOPRIGHT", -12, -96)
    panel.range = T.label(panel, "display", 10, C.muted)
    panel.range:SetPoint("TOPRIGHT", -12, -104)
    panel.range:SetJustifyH("RIGHT")
    panel.zone = T.label(panel, "display", 10, C.goldDim)
    panel.zone:SetPoint("TOPLEFT", 12, -104)
    panel.zone:SetPoint("RIGHT", panel.range, "LEFT", -8, 0)
    panel.zone:SetWordWrap(false)
    panel.rows = {}
    for i = 1, ROWS do
        local r = row(panel)
        local y = -120 - (i - 1) * 15
        r.count:SetPoint("TOPRIGHT", -12, y)
        r.name:SetPoint("TOPLEFT", 12, y)
        r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
        panel.rows[i] = r
    end
    panel.empty = T.label(panel, "regular", 11, C.muted)
    panel.empty:SetPoint("TOPLEFT", 12, -120)
    panel.empty:SetPoint("RIGHT", -12, 0)
    panel.empty:SetSpacing(3)

    local line2 = T.fadedLine(panel, T.alpha(C.goldDim, 0.7))
    line2:SetPoint("TOPLEFT", 12, -200)
    line2:SetPoint("TOPRIGHT", -12, -200)
    panel.session = T.label(panel, "regular", 11, C.text)
    panel.session:SetPoint("TOPLEFT", 12, -208)
    panel.session:SetPoint("RIGHT", -12, 0)

    local reset = T.button(panel, "ghost", "New session", { height = 20, size = 11, onClick = function() fishing.newSession() end })
    reset:SetPoint("BOTTOMLEFT", 6, 6)

    local acc = 0
    panel:SetScript("OnUpdate", ns.core.guard(function(_, elapsed)
        if lastCast and GetTime() - lastCast < ACTIVE then
            local d = db()
            d.session.seconds = d.session.seconds + elapsed
        end
        acc = acc + elapsed
        if acc >= 1 then
            acc = 0
            fishing.refresh()
        end
    end))
end

local function place()
    panel:ClearAllPoints()
    if WaiDB.fishPos then
        panel:SetPoint("CENTER", UIParent, "BOTTOMLEFT", WaiDB.fishPos.x, WaiDB.fishPos.y)
    else
        panel:SetPoint("RIGHT", UIParent, "RIGHT", -40, 80)
    end
end

-- Session counts for a zone, most caught first: { { id, name, n } }, and their total.
local function counts(zones, z)
    local list, total = {}, 0
    for id, n in pairs(zones[z] or {}) do
        list[#list + 1] = { id = id, name = db().names[id] or ("item " .. id), n = n }
        total = total + n
    end
    table.sort(list, function(a, b) return a.n > b.n or (a.n == b.n and a.name < b.name) end)
    return list, total
end

local function average(list)
    if #list == 0 then return nil end
    local sum = 0
    for _, n in ipairs(list) do sum = sum + n end
    return sum / #list
end

function fishing.refresh()
    if not (panel and panel:IsShown()) then return end
    local d, s = db(), fishing.skill()
    if s then
        panel.skill:SetText(("Fishing %d / %d%s"):format(s.rank, s.max, s.mod > 0 and ("  |cff9298a3+" .. s.mod .. "|r") or ""))
        panel.fill:SetWidth(math.max(1, (panel:GetWidth() - 24) * math.min(1, s.rank / s.max)))
        local avg = average(d.perPoint)
        if s.rank >= s.max then
            panel.next:SetText(D.CAP_SHORT[s.max] and ("At your cap: " .. D.CAP_SHORT[s.max] .. ".") or "At the top of Fishing.")
        else
            panel.next:SetText(("%d catch%s since your last point%s"):format(d.sinceUp, d.sinceUp == 1 and "" or "es",
                avg and (" · about %d per point lately"):format(math.floor(avg + 0.5)) or ""))
        end
    else
        panel.skill:SetText("Fishing not learned")
        panel.fill:SetWidth(1)
        panel.next:SetText("A Fishing trainer teaches it.")
    end
    local pole, isPole = fishing.pole()
    local lure = fishing.lure()
    if not isPole then
        panel.gear:SetText("|cffff5a5aNo fishing pole equipped|r")
    else
        panel.gear:SetText((lure and ("|cffc9a24bLure " .. timer(lure) .. "|r") or "No lure") .. " · " .. pole)
    end

    local z, sub = zone(), subzone()
    panel.zone:SetText((sub and (sub .. ", " .. z) or z):upper())
    local spot = fishing.spot()
    local tone = spot and (spot.state == "low" and C.red or spot.state == "some" and C.goldSoft) or C.muted
    panel.range:SetTextColor(tone[1], tone[2], tone[3])
    panel.range:SetText(spot and (spot.state == "low" and ("NEEDS %d"):format(spot.min) or ("%d-%d"):format(spot.min, spot.full)) or "")
    local list, total = counts(d.session.zones, z)
    for i, r in ipairs(panel.rows) do
        local e = list[i]
        r.name:SetShown(e ~= nil)
        r.count:SetShown(e ~= nil)
        if e then
            r.name:SetText(e.name)
            r.count:SetText(("%d  %d%%"):format(e.n, math.floor(e.n / total * 100 + 0.5)))
        end
    end
    if #list == 0 then
        local before, names = counts(d.zones, z), {}
        for i = 1, math.min(#before, 3) do names[i] = before[i].name end
        panel.empty:SetText("Nothing caught here this session." .. (#names > 0 and ("\nCaught here before: " .. table.concat(names, ", ")) or "")
            .. "\nAsk wai what bites here.")
    end
    panel.empty:SetShown(#list == 0)

    local se = d.session
    local rate = se.seconds >= 60 and (" · %d/h"):format(math.floor(se.catches / se.seconds * 3600 + 0.5)) or ""
    panel.session:SetText(("%d catch%s · %d cast%s · %s%s"):format(se.catches, se.catches == 1 and "" or "es",
        se.casts, se.casts == 1 and "" or "s", fishing.clock(se.seconds), rate))
end

function fishing.setMode(on)
    local d = db()
    d.on = on or nil
    if on then
        if not panel then build() end
        place()
        panel:Show()
        quietSound()
        fishing.refresh()
    else
        if panel then panel:Hide() end
        restoreSound()
    end
end

function fishing.place()
    if panel and panel:IsShown() then place() end
end

-- What the agent hears ----------------------------------------------------------------------------------

-- One line for the [game] block.
function fishing.summary()
    local d, s = db(), fishing.skill()
    local parts = {}
    if s then
        parts[#parts + 1] = ("skill %d/%d%s"):format(s.rank, s.max, s.mod > 0 and (" (+" .. s.mod .. " from gear and lure)") or "")
        if s.rank < s.max then
            local avg = average(d.perPoint)
            parts[#parts + 1] = ("%d catches since the last point%s"):format(d.sinceUp, avg and (", about %d per point lately"):format(math.floor(avg + 0.5)) or "")
        else
            parts[#parts + 1] = "at the cap for their rank"
        end
    else
        parts[#parts + 1] = "Fishing not learned"
    end
    local pole, isPole = fishing.pole()
    parts[#parts + 1] = isPole and ("pole " .. pole) or "no pole equipped"
    local lure = fishing.lure()
    if isPole then parts[#parts + 1] = lure and ("lure " .. fishing.clock(lure) .. " left") or "no lure" end
    local se = d.session
    parts[#parts + 1] = ("session %d catches of %d casts in %s"):format(se.catches, se.casts, fishing.clock(se.seconds))
    local spot = fishing.spot()
    if spot then
        parts[#parts + 1] = ("this zone needs %d to fish and %d for every catch (%s)"):format(spot.min, spot.full,
            spot.state == "low" and "they're below it" or spot.state == "some" and "some will get away" or "they catch everything")
    end
    local list = counts(se.zones, zone())
    if #list > 0 then
        local fish = {}
        for i = 1, math.min(#list, 4) do fish[i] = list[i].name .. " " .. list[i].n end
        parts[#parts + 1] = "caught here: " .. table.concat(fish, ", ")
    end
    return table.concat(parts, "; ")
end

-- The `fishing` game query. a: { name = a zone (else the current one), skill = an effective skill
-- to plan for (else theirs) }.
function fishing.describe(a)
    local d = db()
    local out = { "Fishing mode is " .. (fishing.on() and "on" or "off") .. "; " .. fishing.summary() }
    local list, total = counts(d.session.zones, zone())
    if #list > 0 then
        local rows = {}
        for _, e in ipairs(list) do rows[#rows + 1] = ("%s [item %d] %d (%d%%)"):format(e.name, e.id, e.n, math.floor(e.n / total * 100 + 0.5)) end
        out[#out + 1] = "This session in " .. zone() .. ": " .. table.concat(rows, ", ")
    end
    local named = type(a.name) == "string" and a.name ~= "" and a.name or nil
    local z = named or zone()
    local life = counts(d.zones, z)
    local rows = {}
    for i = 1, math.min(#life, 8) do rows[i] = ("%s [item %d] %d"):format(life[i].name, life[i].id, life[i].n) end
    out[#out + 1] = "Caught in " .. z .. " with wai running (all time): " .. (#rows > 0 and table.concat(rows, ", ") or "nothing yet")
    if #d.perPoint > 0 then
        out[#out + 1] = "Catches it took per skill point lately (oldest first): " .. table.concat(d.perPoint, ", ")
    end
    local zones = {}
    for name, fish in pairs(d.zones) do
        local n = 0
        for _, c in pairs(fish) do n = n + c end
        zones[#zones + 1] = { name = name, n = n }
    end
    table.sort(zones, function(x, y) return x.n > y.n end)
    if #zones > 0 then
        local rows = {}
        for i = 1, math.min(#zones, 8) do rows[i] = zones[i].name .. " " .. zones[i].n end
        out[#out + 1] = "Zones fished with wai running (fish caught, all time): " .. table.concat(rows, ", ")
    end
    local s = fishing.skill()
    local e = tonumber(a.skill) or effective(s)
    local min, full = D.range(z, not named and subzone() or nil)
    out[#out + 1] = min and ("%s needs %d to fish and %d for a 100%% catch rate."):format(z, min, full)
        or (z .. " isn't in the guide's zone table; check Wowhead.")
    if e then
        local now, almost = {}, {}
        for _, r in ipairs(D.zones()) do
            if r.full <= e then now[#now + 1] = r elseif r.min <= e then almost[#almost + 1] = r end
        end
        table.sort(now, function(x, y) return x.full > y.full or (x.full == y.full and x.name < y.name) end)
        table.sort(almost, function(x, y) return x.full < y.full or (x.full == y.full and x.name < y.name) end)
        local function names(list)
            local t = {}
            for i = 1, math.min(#list, 10) do t[i] = ("%s %d-%d"):format(list[i].name, list[i].min, list[i].full) end
            return #t > 0 and table.concat(t, ", ") or "none"
        end
        out[#out + 1] = ("At effective skill %d, every catch lands in: %s"):format(e, names(now))
        out[#out + 1] = ("At effective skill %d, fishable but some get away in: %s"):format(e, names(almost))
    end
    if s then
        for _, step in ipairs(D.ROUTE) do
            if s.rank >= step[1] and s.rank < step[2] then out[#out + 1] = ("Levelling from %d: %s."):format(s.rank, step[3]) end
        end
        if s.rank >= s.max and D.CAPS[s.max] then out[#out + 1] = ("At their cap of %d: %s."):format(s.max, D.CAPS[s.max]) end
    end
    local bags = {}
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    for id, l in pairs(D.LURES) do
        local n = num(call(count, id))
        if n and n > 0 then bags[#bags + 1] = ("%s [item %d] x%d (+%d, needs %d)"):format(l[1], id, n, l[2], l[3]) end
    end
    table.sort(bags)
    out[#out + 1] = "Lures in their bags: " .. (#bags > 0 and table.concat(bags, ", ") or "none")
    out[#out + 1] = D.PACE .. " Fish lists and pools per zone aren't bundled: look them up on Wowhead (Forever) and Everloot."
    out[#out + 1] = "Source: the client, wai's own catch counts and " .. D.SOURCE .. "."
    return table.concat(out, "\n")
end

-- Events ------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_LOGOUT", "UNIT_SPELLCAST_CHANNEL_START",
    "LOOT_OPENED", "SKILL_LINES_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "ZONE_CHANGED",
    "ZONE_CHANGED_NEW_AREA" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", ns.core.guard(function(_, event, unit)
    if event == "PLAYER_LOGIN" then
        -- A crash can leave the quiet volumes behind: put them back, then quiet again if still on.
        restoreSound()
        if fishing.on() then fishing.setMode(true) end
        db().lastRank = (fishing.skill() or {}).rank
        return
    end
    if event == "PLAYER_LOGOUT" then
        -- The client saves sound settings at logout; save the player's own, not the quiet ones.
        restoreSound()
        return
    end
    if event == "UNIT_SPELLCAST_CHANNEL_START" and unit == "player" then
        local name = call(UnitChannelInfo, "player")
        if usable(name) and name == spellName() then
            lastCast = GetTime()
            db().session.casts = db().session.casts + 1
        end
    elseif event == "LOOT_OPENED" then
        local fish = call(IsFishingLoot)
        if usable(fish) and fish then catch() end
    elseif event == "SKILL_LINES_CHANGED" then
        -- Loot usually opens first; a moment later the catch that earned the point is counted.
        C_Timer.After(1, ns.core.guard(function() checkSkill(); fishing.refresh() end))
    end
    fishing.refresh()
end))
