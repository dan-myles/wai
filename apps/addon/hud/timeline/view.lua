-- The combat timeline's look (HUD.md, "Combat timeline"). One time axis for everything you do:
-- "now" is the left edge and time runs right, so each bar ends where its thing lands. The cast is
-- the thick bar on top (name and time over it), each auto-attack a thin line under it, and a
-- hairline drops from the cast's end through the lines, so "does my auto land before my cast?" is
-- one glance: whatever ends first is further left. Hunters see Auto Shot's wind-up at the end of
-- its line, red when the cast will hold the shot, with a mark where it lands instead.
--
-- Motion is one OnUpdate that idles while nothing shows; the scale eases when it changes, a landing
-- swing pulses at the now line, a finished cast flashes there, and a broken one turns red.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.timeline
local K = M.clock
local num, secret, try = M.num, M.secret, M.try
local px = T.px

local ICON = 24       -- the spell icon beside the name and cast bar
local GUTTER = ICON + 6 -- left of the axis: the icon, and the lines' labels under it
local TEXT = 14       -- the name and time row over the cast bar
local LANEGAP = 4
local PITCH = 10      -- lines at least this far apart, so their labels don't touch
local TICKS = 3       -- second marks under the last line

local LANES = {
    mainhand = { color = C.text, label = "MH" },
    offhand = { color = C.muted, label = "OH" },
    ranged = { color = C.text, label = "WAND" },
}
local WINDUP = { 0.95, 0.62, 0.22 }
local RED = C.red
local FLASH, FAIL, PULSE = 0.35, 0.6, 0.3

-- Default spot: centred over the cluster, just above the buff and debuff rows (E.cluster.cast keeps
-- room over two rows of each), so your casts and swings sit with the bars you press, on the
-- screen's centre line.
M.Y = E.cluster.cast

local f -- the frame, built in Initialize

local function ease(cur, target, dt, rate)
    if not cur then return target end
    local d = target - cur
    if math.abs(d) < 0.002 then return target end
    return cur + d * math.min(1, dt * rate)
end

local function setWidth(tex, w)
    if w <= 0.5 then tex:Hide() return end
    tex:SetWidth(w)
    tex:Show()
end

-- Seconds the network adds to a cast (world latency, else home) and the spell queue window.
local function lagSeconds()
    if not GetNetStats then return 0 end
    local _, _, home, world = GetNetStats()
    home, world = num(home) or 0, num(world) or 0
    return (world > 0 and world or home) / 1000
end
local function queueSeconds()
    local v = tonumber(num(try(C_CVar and C_CVar.GetCVar or GetCVar, "SpellQueueWindow")) or "")
    return (v or 400) / 1000
end

-- Building -------------------------------------------------------------------------------------------

local function lane(parent, kind)
    local l = { kind = kind }
    l.bar = E.bar(parent, { sheen = false, border = false })
    l.bar.bg:SetVertexColor(1, 1, 1, 0.06)
    l.fill = l.bar:GetStatusBarTexture()
    -- The wind-up: the end of Auto Shot's line, where moving or casting holds the shot.
    l.windup = T.solid(l.bar, "ARTWORK", WINDUP, 2)
    l.windup:SetPoint("TOPRIGHT", l.fill, "TOPRIGHT")
    l.windup:SetPoint("BOTTOMRIGHT", l.fill, "BOTTOMRIGHT")
    l.windup:Hide()
    -- Where a clipped Auto Shot lands instead.
    l.ghost = T.solid(l.bar, "OVERLAY", RED, 1)
    l.ghost:SetWidth(2)
    l.ghost:Hide()
    -- The landing: a short glow at the now line.
    l.pulse = l.bar:CreateTexture(nil, "OVERLAY", nil, 2)
    l.pulse:SetTexture(T.SOLID)
    l.pulse:SetPoint("LEFT", l.bar, "LEFT", 0, 0)
    l.pulse:SetAlpha(0)
    -- Auto on and the swing due: a dot breathing at the now line.
    l.ready = T.solid(l.bar, "OVERLAY", LANES[kind].color, 3)
    l.ready:SetPoint("CENTER", l.bar, "LEFT", 1, 0)
    l.ready:SetAlpha(0)
    l.label = E.text(parent, "medium", 8, C.subtle)
    l.label:SetJustifyH("RIGHT")
    l.label:SetPoint("RIGHT", l.bar, "LEFT", -5, 0)
    l.alpha = 0
    return l
end

function M.build()
    f = CreateFrame("Frame", "WaiTimeline", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetAlpha(0)
    M.frame = f
    f.axis = CreateFrame("Frame", nil, f)
    f.axis:SetPoint("TOPLEFT", GUTTER, 0)
    f.axis:SetPoint("BOTTOMRIGHT")

    f.iconFrame = CreateFrame("Frame", nil, f)
    f.iconFrame:SetSize(ICON, ICON)
    f.iconFrame:SetPoint("TOPLEFT", 0, 0)
    E.border(f.iconFrame, T.alpha(C.shadow, 0.9), C.inset)
    f.icon = f.iconFrame:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", px(), -px())
    f.icon:SetPoint("BOTTOMRIGHT", -px(), px())
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    f.spell = E.text(f.axis, "display", 11, C.text)
    f.spell:SetPoint("TOPLEFT", 0, -1)
    f.remain = E.text(f.axis, "medium", 10, C.muted)
    f.remain:SetPoint("TOPRIGHT", 0, -1)
    f.remain:SetJustifyH("RIGHT")
    f.spell:SetPoint("RIGHT", f.remain, "LEFT", -6, 0)

    f.cast = E.bar(f.axis)
    f.cast:SetPoint("TOPLEFT", 0, -(TEXT + 2))
    f.cast:SetPoint("TOPRIGHT", 0, -(TEXT + 2))
    f.cast.bg:SetVertexColor(C.inset[1], C.inset[2], C.inset[3], 0.55)
    f.fill = f.cast:GetStatusBarTexture()
    -- The end of the cast: the spell queue window, then what lag eats.
    f.queue = T.solid(f.cast, "ARTWORK", { 1, 1, 1, 0.16 }, 1)
    f.queue:SetPoint("TOPRIGHT", f.fill, "TOPRIGHT")
    f.queue:SetPoint("BOTTOMRIGHT", f.fill, "BOTTOMRIGHT")
    f.lag = T.solid(f.cast, "ARTWORK", { RED[1], RED[2], RED[3], 0.5 }, 2)
    f.lag:SetPoint("TOPRIGHT", f.fill, "TOPRIGHT")
    f.lag:SetPoint("BOTTOMRIGHT", f.fill, "BOTTOMRIGHT")
    -- A bright edge where the cast lands, and a hairline from it down through the swing lines.
    f.spark = T.solid(f.cast, "OVERLAY", { 1, 0.95, 0.8, 0.95 }, 3)
    f.spark:SetWidth(2)
    f.spark:SetPoint("TOP", f.fill, "TOPRIGHT")
    f.spark:SetPoint("BOTTOM", f.fill, "BOTTOMRIGHT")
    f.drop = T.solid(f.axis, "ARTWORK", T.alpha(C.goldSoft, 0.55), 4)
    f.drop:SetWidth(px())
    f.drop:SetPoint("TOP", f.fill, "BOTTOMRIGHT")
    -- Can't be interrupted: a light hairline round the bar.
    f.shield = CreateFrame("Frame", nil, f.cast)
    f.shield:SetAllPoints()
    E.border(f.shield, T.alpha(C.text, 0.8), nil, "OVERLAY")
    f.shield:SetAlpha(0)
    -- A finished cast flashes at the now line.
    f.flash = f.cast:CreateTexture(nil, "OVERLAY", nil, 4)
    f.flash:SetTexture(T.SOLID)
    f.flash:SetPoint("TOPLEFT")
    f.flash:SetPoint("BOTTOMLEFT")
    f.flash:SetWidth(28)
    f.flash:SetAlpha(0)

    -- "Now": the axis' left edge, from the cast bar down.
    f.now = T.solid(f.axis, "OVERLAY", T.alpha(C.goldDim, 0.9), 5)
    f.now:SetWidth(px())
    f.now:SetPoint("TOPLEFT", f.cast, "TOPLEFT", 0, 0)
    f.now:SetPoint("BOTTOMLEFT", f.axis, "BOTTOMLEFT", 0, 0)

    f.lanes = {}
    for _, kind in ipairs(M.KINDS) do f.lanes[kind] = lane(f.axis, kind) end
    f.ticks = {}
    f:SetScript("OnUpdate", M.tick)
end

-- Which lines show, top to bottom: hunters' Auto Shot first, then the hands. A line shows for a
-- weapon worn, a swing on record, or (hunters) always for Auto Shot: their speeds can read as
-- secret or not yet loaded, and a hunter without a bow is rare enough to show an empty line.
function M.lines()
    local db, out = M.db, {}
    local _, oh, rg = K.speeds()
    local hunter = K.class() == "HUNTER"
    local list = hunter and { "ranged", "mainhand", "offhand" } or { "mainhand", "offhand", "ranged" }
    for _, kind in ipairs(list) do
        local has = kind == "mainhand" or K.swings[kind] ~= nil or (kind == "offhand" and oh)
            or (kind == "ranged" and (rg or hunter))
        if db[kind] and has then out[#out + 1] = kind end
    end
    return out
end

-- Size and lines from the options (and the weapons worn).
function M.relayout()
    if not f then return end
    local db = M.db
    local w, ch, lh = db.width, db.castHeight, db.laneHeight
    f.cast:SetHeight(ch)
    f.iconFrame:SetShown(db.icon and true or false)
    f.iconFrame:SetSize(TEXT + 2 + ch, TEXT + 2 + ch)
    local hunter = K.class() == "HUNTER"
    f.hunter = hunter
    LANES.ranged.label = hunter and "SHOT" or "WAND"
    local shown = M.lines()
    f.shown = shown
    local mh, oh, rg = K.speeds()
    f.speeds = { mainhand = mh, offhand = oh, ranged = rg }
    local top = TEXT + 2 + ch
    local y = top + LANEGAP
    for _, l in pairs(f.lanes) do l.bar:Hide(); l.label:Hide(); l.on = false end
    for _, kind in ipairs(shown) do
        local l = f.lanes[kind]
        local c = LANES[kind].color
        l.on = true
        l.bar:ClearAllPoints()
        l.bar:SetPoint("TOPLEFT", 0, -y)
        l.bar:SetPoint("TOPRIGHT", 0, -y)
        l.bar:SetHeight(lh)
        l.bar:SetStatusBarColor(c[1], c[2], c[3], 0.9)
        l.bar:Show()
        l.ghost:SetHeight(lh + 4)
        l.pulse:SetSize(14, lh + 6)
        T.gradient(l.pulse, "HORIZONTAL", { c[1], c[2], c[3], 0.9 }, { c[1], c[2], c[3], 0 })
        l.ready:SetSize(lh + 2, lh + 2)
        l.label:SetText(LANES[kind].label)
        l.label:SetShown(db.labels and true or false)
        y = y + math.max(PITCH, lh + LANEGAP)
        f.lanesBottom = y
    end
    local bottom = top
    if #shown > 0 then bottom = y - math.max(PITCH, lh + LANEGAP) + lh end
    local h = bottom + (db.ticks and #shown > 0 and TICKS + 2 or 0)
    f.lanesBottom = bottom
    f:SetSize(GUTTER + w, h)
    f:SetScale(db.scale)
    f.width = w
    f.drop:SetHeight(math.max(1, bottom - top))
    local c = db.color
    f.cast:SetStatusBarColor(c[1], c[2], c[3], 1)
    T.gradient(f.flash, "HORIZONTAL", { 1, 0.95, 0.8, 0.9 }, { c[1], c[2], c[3], 0 })
    M.wake()
end

-- Second marks along the bottom: one per second of the span.
local function ticks(span)
    local db = M.db
    local n = (db.ticks and #f.shown > 0) and math.floor(span) or 0
    for i = 1, math.max(n, #f.ticks) do
        local t = f.ticks[i]
        if i <= n then
            if not t then
                t = T.solid(f.axis, "ARTWORK", T.alpha(C.subtle, 0.7))
                t:SetSize(px(), TICKS)
                f.ticks[i] = t
            end
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", f.axis, "TOPLEFT", f.width * i / span, -(f.lanesBottom + 2))
            t:Show()
        elseif t then
            t:Hide()
        end
    end
end

-- The cast ----------------------------------------------------------------------------------------

local state = { cast = nil, ended = nil } -- ended: { kind = "done"|"fail", at, reason }
M.state = state

local function shield(flag)
    if secret(flag) then
        if f.shield.SetAlphaFromBoolean then pcall(f.shield.SetAlphaFromBoolean, f.shield, flag, 1, 0) end
        return
    end
    f.shield:SetAlpha(flag and 1 or 0)
end

local function start()
    local c = K.readCast()
    if not c then return false end
    state.cast, state.ended = c, nil
    f.spell:SetText(c.name)
    f.spell:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
    f.icon:SetTexture(c.icon)
    local col = M.db.color
    f.cast:SetStatusBarColor(col[1], col[2], col[3], 1)
    E.unbindTime(f)
    f.remain:SetText("")
    if not c.finish then
        -- Secret times: the bar runs on its own scale from the duration object, off the shared axis.
        local I, D = Enum and Enum.StatusBarInterpolation, Enum and Enum.StatusBarTimerDirection
        c.timed = c.duration and f.cast.SetTimerDuration
            and pcall(f.cast.SetTimerDuration, f.cast, c.duration, I and I.Immediate, D and D.RemainingTime) or false
        if c.timed then E.bindTime(f, f.remain, c.duration, true) end
        if not c.timed then f.cast:SetMinMaxValues(0, 1); f.cast:SetValue(1) end
    end
    shield(c.shield)
    M.wake()
    return true
end

local function clear()
    state.cast = nil
    E.unbindTime(f)
    if f.cast.ClearTimerDuration then pcall(f.cast.ClearTimerDuration, f.cast) end
    f.cast:SetValue(0)
    f.shield:SetAlpha(0)
end

local function ended(kind, reason)
    local c, was = state.cast, state.ended
    -- Where the bar stood: from the cast, or from the STOP just before an INTERRUPTED.
    local value = c and c.finish and math.max(0, c.finish - GetTime()) or (was and was.value) or 0
    state.ended = { kind = kind, at = GetTime(), reason = reason, value = value }
    clear()
    if kind == "fail" then
        f.spell:SetText(reason)
        f.remain:SetText("")
    end
    M.wake()
end

-- Cast events from clock.lua. STOP can come a moment before INTERRUPTED, and a FAILED can be a
-- second press while the first cast goes on, so both check what's casting now.
function M.onCast(event)
    if not f then return end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
        or event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        if not start() then clear() end
        return
    end
    if event == "UNIT_SPELLCAST_INTERRUPTIBLE" then return shield(false) end
    if event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" then return shield(true) end
    if event == "succeeded" then
        -- Instants (and Auto Shot) succeed too; only the end of the cast on the bar counts.
        if state.cast and not state.cast.channel and not K.readCast() then ended("done") end
        return
    end
    if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
        if K.readCast() then return end
        local recent = state.ended and state.ended.kind == "stop" and GetTime() - state.ended.at < 0.3
        if not (state.cast or recent) then return end
        return ended("fail", event == "UNIT_SPELLCAST_INTERRUPTED" and "Interrupted" or "Failed")
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if K.readCast() then return start() end
        local c = state.cast
        if not c then return end
        -- A cast or channel that ran its course finished (a cast's SUCCEEDED may come after STOP);
        -- one stopped early just goes. A channel with secret times can't tell: it finished.
        local due = c.finish and GetTime() >= c.finish - 0.15
        if due or (c.channel and not c.finish) then return ended("done") end
        ended("stop")
    end
end

-- The frame each tick ----------------------------------------------------------------------------

-- The span the width covers: the option, else the slowest swing shown or the cast, in half seconds.
-- `extra`: seconds from now something else must fit (a clipped Auto Shot's real landing).
local function spanTarget(shown, extra)
    local db = M.db
    if db.span > 0 then return db.span end
    local s = math.max(1, extra or 0)
    for _, kind in ipairs(shown) do
        local sw = K.swings[kind]
        local v = sw and sw.speed or f.speeds[kind] or K.known[kind]
        if v then s = math.max(s, v) end
    end
    local c = state.cast
    if c and c.finish then s = math.max(s, c.finish - c.start) end
    return math.ceil(s * 2) / 2
end

local idle = 0
function M.tick(_, dt)
    dt = dt or 0
    local now, db = GetTime(), M.db
    local c = state.cast
    local en = state.ended
    if en and now - en.at > (en.kind == "fail" and FAIL or FLASH) then state.ended, en = nil, nil end
    local active = K.active(now, c) or en ~= nil or (E.unlocked and E.unlocked())
    -- Asleep: look again four times a second.
    if not active and f.alpha == 0 then
        idle = idle + dt
        if idle < 0.25 then return end
        idle = 0
        if f:GetAlpha() > 0 then f:SetAlpha(0) end
        return
    end
    f.alpha = ease(f.alpha, (active or not db.fade) and 1 or 0, dt, 10)
    f:SetAlpha(f.alpha)

    local shown = f.shown
    local windup = (f.hunter and db.ranged) and db.windup or 0
    local plan = windup > 0 and { K.plan(now, windup, c) }
    local delayed = plan and plan[3]
    f.span = ease(f.span, spanTarget(shown, delayed and delayed - now + 0.1), dt, 6)
    local span, w = f.span, f.width
    local scale = w / span

    -- Cast
    if c and c.finish then
        local left = math.max(0, c.finish - now)
        f.cast:SetMinMaxValues(0, span)
        f.cast:SetValue(math.min(span, left))
        f.remain:SetText(("%.1f"):format(left))
        f.spark:Show()
        local rem = math.min(span, left) * scale
        setWidth(f.queue, db.queue and math.min(rem, queueSeconds() * scale) or 0)
        setWidth(f.lag, db.latency and math.min(rem, lagSeconds() * scale) or 0)
        f.drop:SetShown(#shown > 0 and left > 0)
    else
        f.queue:Hide(); f.lag:Hide(); f.drop:Hide()
        f.spark:SetShown(c ~= nil and c.timed and true or false)
        if not c then
            if en and en.kind == "fail" then
                f.cast:SetMinMaxValues(0, span)
                f.cast:SetValue(math.min(span, en.value))
                f.cast:SetStatusBarColor(RED[1], RED[2], RED[3], 1)
            else
                f.cast:SetValue(0)
            end
        end
    end
    -- The cast's own text fades with its flash; idle shows none.
    if en then
        local t = (now - en.at) / (en.kind == "fail" and FAIL or FLASH)
        local fade = math.max(0, 1 - t)
        if en.kind == "fail" then
            f.spell:SetTextColor(RED[1], RED[2], RED[3], fade)
        elseif en.kind == "done" then
            f.spell:SetTextColor(C.gold[1], C.gold[2], C.gold[3], fade)
            f.remain:SetText("")
        else
            f.spell:SetTextColor(C.text[1], C.text[2], C.text[3], fade * 0.5)
        end
        f.flash:SetAlpha(en.kind == "done" and fade or 0)
        f.iconFrame:SetAlpha(fade)
        f.cast:SetAlpha(en.kind == "fail" and fade or 1)
    elseif c then
        f.flash:SetAlpha(0)
        f.iconFrame:SetAlpha(1)
        f.cast:SetAlpha(1)
    else
        -- No cast: an empty track, quiet, so the swing lines read on their own.
        f.spell:SetText("")
        f.remain:SetText("")
        f.flash:SetAlpha(0)
        f.iconFrame:SetAlpha(0)
        f.cast:SetAlpha(0.5)
    end

    -- Swings
    for _, kind in ipairs(shown) do
        local l = f.lanes[kind]
        local left = K.remaining(kind, now)
        local s = K.swings[kind]
        l.bar:SetMinMaxValues(0, span)
        l.bar:SetValue(math.min(span, left or 0))
        local auto = (kind == "ranged" and K.auto.ranged) or (kind ~= "ranged" and K.auto.melee)
        local live = auto or (s and s.land + 1.5 > now)
        l.alpha = ease(l.alpha, live and (K.range[kind] == "out" and 0.4 or 1) or 0.25, dt, 10)
        l.bar:SetAlpha(l.alpha)
        l.label:SetTextColor(K.range[kind] == "out" and RED[1] or C.subtle[1], K.range[kind] == "out" and RED[2] or C.subtle[2],
            K.range[kind] == "out" and RED[3] or C.subtle[3], 1)
        -- A swing that just landed pulses at the now line.
        if left and left == 0 and l.was and l.was > 0 then l.pulseAt = now end
        l.was = left
        local p = l.pulseAt and (now - l.pulseAt) / PULSE
        if p and p < 1 then
            l.pulse:SetAlpha(1 - p)
            l.pulse:SetWidth(8 + 16 * p)
        else
            l.pulse:SetAlpha(0)
        end
        l.ready:SetAlpha((auto and left == 0) and (0.55 + 0.45 * math.sin(now * 6)) or 0)
        -- Auto Shot's wind-up, and the clip.
        l.windup:Hide()
        l.ghost:Hide()
        -- (Also while the shot is due: a cast going on holds it.)
        if kind == "ranged" and windup > 0 and left and (left > 0 or auto) then
            local from, land = plan[1], plan[2]
            local wl = math.min(span, land - now) - math.min(span, from - now)
            setWidth(l.windup, wl * scale)
            local col = delayed and RED or WINDUP
            l.windup:SetVertexColor(col[1], col[2], col[3], 1)
            if delayed and delayed - now <= span then
                l.ghost:ClearAllPoints()
                l.ghost:SetPoint("CENTER", l.bar, "LEFT", (delayed - now) * scale, 0)
                l.ghost:Show()
            end
        end
    end
    ticks(span)
end

-- Wakes the timeline (an event happened while it slept).
function M.wake()
    idle = 1
end

-- A swing went off: wake up so its line runs (and add its line if it wasn't there).
function M.onSwing(kind)
    if f and f.shown and M.db[kind] then
        local there = false
        for _, k in ipairs(f.shown) do if k == kind then there = true end end
        if not there then M.relayout() end
    end
    M.wake()
end

-- Lifecycle ---------------------------------------------------------------------------------------

function M:Initialize()
    M.build()
    f.alpha, f.span = 0, nil
    M.events()
    -- Blizzard's cast bar and swing timers: wai's timeline replaces both.
    for _, name in ipairs({ "PlayerCastingBarFrame", "CastingBarFrame" }) do pcall(E.kill, name) end
    E.afterCombat("timeline:cvar", M.hideBlizzard)
    -- Over the cluster, centred above the buff and debuff row.
    -- Centred, icon and all.
    E.mover(f, "Timeline", "Combat timeline", { "BOTTOM", "BOTTOM", 0, M.Y })
    self:Update()
    if K.readCast() then start() end
end

function M:Update()
    M.relayout()
    M.watchRange(true)
end
