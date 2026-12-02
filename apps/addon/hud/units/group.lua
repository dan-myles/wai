-- Party and raid. Each member is its own secure button with a fixed unit (party1..4, raid1..40) shown
-- by RegisterUnitWatch, inside a holder whose visibility a state driver sets: the party list outside
-- raids, the raid grid inside them. No group headers: their config snippets need the restricted
-- compiler this client doesn't have. Raid cells are placed out of combat on roster changes.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.units
local plain = M.plain

local ROW = 26
local function noop() end

-- Party -----------------------------------------------------------------------------------------------

-- What a member looks like now: greyed when dead or offline, the ring in class colour unless a
-- debuff you can dispel (its colour) or threat (orange to red) asks for attention.
local function partyState(self)
    local conf, u = self:conf(), self.unit
    local status = M.status(u)
    local gone = status ~= nil
    self.nameText:SetAlpha(gone and 0.55 or 1)
    self.health:SetAlpha(gone and 0.4 or 1)
    if self.portrait.art.SetDesaturated then self.portrait.art:SetDesaturated(gone) end
    if status == "Dead" or status == "Ghost" then
        self.healthValue:SetTextColor(C.red[1], C.red[2], C.red[3])
    else
        self.healthValue:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    end
    local ring = gone and C.subtle or M.unitClassColor(u) or C.goldSoft
    local halo
    local debuff = not gone and M.firstDebuff(u, true)
    if debuff then
        ring = M.dispelColor(u, debuff)
        halo = ring
    elseif conf.threat and not gone then
        halo = M.threat(u)
    end
    self.portrait.ring:SetVertexColor(ring[1], ring[2], ring[3])
    self.halo:SetShown(halo ~= nil)
    if halo then self.halo:SetVertexColor(halo[1], halo[2], halo[3], 0.35) end
end

local function partyConfAuras()
    local conf = M.db.party
    return {
        enabled = conf.debuffs ~= "none", size = conf.debuffSize, max = 2, onlyMine = false, timers = "none",
        kind = conf.debuffs == "all" and "debuffs" or "dispellable",
    }
end

local function partyRow(holder, unit, name)
    local b = M.button("party", unit, name, holder)
    b:SetSize(160, ROW)
    b.halo = T.dot(b, ROW + 12, C.clear, "BACKGROUND")
    b.portrait = T.portrait(b, ROW, noop)
    b.portrait:SetPoint("LEFT")
    b.halo:SetPoint("CENTER", b.portrait)
    b.halo:Hide()
    b.nameText = E.text(b, "display", 11, C.text)
    b.nameText:SetPoint("TOPLEFT", b.portrait, "TOPRIGHT", 8, -2)
    b.nameText:SetPoint("RIGHT", -34, 0)
    b.nameClass = true
    b.healthValue = E.text(b, "display", 10, C.muted)
    b.healthValue:SetPoint("TOPRIGHT", 0, -3)
    b.healthValue:SetJustifyH("RIGHT")
    b.health = E.bar(b, { sheen = false, border = false })
    b.health:SetPoint("BOTTOMLEFT", b.portrait, "BOTTOMRIGHT", 8, 3)
    b.health:SetPoint("BOTTOMRIGHT", 0, 3)
    M.addPrediction(b)
    M.addLeader(b, b, 10):SetPoint("CENTER", b.portrait, "TOPLEFT", 3, -3)
    M.addMark(b, b, 12):SetPoint("CENTER", b.portrait, "TOPRIGHT", -3, -3)
    M.addReady(b, b, 16):SetPoint("CENTER", b.portrait)
    b.debuffs = M.auras(b, unit, partyConfAuras, { grow = "RIGHT", width = 60 })
    b.debuffs:SetPoint("LEFT", b, "RIGHT", 8, 0)
    b.cast = M.castbar(unit, b, function()
        local conf = M.db.party
        return { enabled = conf.castbar, width = conf.width - ROW - 8, height = 2, icon = false, style = "bare" }
    end)
    b.cast:SetPoint("TOPLEFT", b.health, "BOTTOMLEFT", 0, -2)
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, function(self) M.portrait(self, self:conf().glyph) end, { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" })
    M.update(b, partyState, { "UNIT_AURA", "UNIT_THREAT_SITUATION_UPDATE" })
    b.onHealth = partyState
    b.updates[#b.updates + 1] = function(self) self.debuffs.Update(self.debuffs) end
    b:on("GROUP_ROSTER_UPDATE", function(self) self:Refresh() end)
    b:on("PLAYER_ROLES_ASSIGNED", function(self) self:Refresh() end)
    b.poll = function(self) M.range(self, self:conf().range) end
    b:on("UNIT_IN_RANGE_UPDATE", function(self) self:poll() end)
    holder.rows[#holder.rows + 1] = b
    return b
end

local function buildParty()
    local holder = CreateFrame("Frame", "WaiUnitParty", UIParent)
    holder:SetSize(160, 16 + 5 * (ROW + 10))
    holder.rows = {}
    holder.label = E.text(holder, "display", 10, C.goldDim)
    holder.label:SetPoint("TOPLEFT", 2, 0)
    holder.label:SetText("PARTY")
    partyRow(holder, "player", "WaiUnitPartyPlayer")
    for i = 1, 4 do partyRow(holder, "party" .. i, "WaiUnitParty" .. i) end
    M.party = holder
    E.mover(holder, "Party", "Party", { "LEFT", "LEFT", 22, 39 })
end

local function applyParty(db)
    local holder, conf = M.party, db.party
    local top = conf.label and 18 or 0
    holder.label:SetShown(conf.label)
    local slot = 0
    for i, b in ipairs(holder.rows) do
        local mine = i == 1
        b:SetSize(conf.width, ROW)
        b.health:SetHeight(conf.height)
        M.sizePrediction(b, conf.width - ROW - 8, conf.height)
        b.cast:Layout()
        b:ClearAllPoints()
        if mine and not conf.player then
            b:SetPoint("TOPLEFT", 0, -top)
            M.watch(b, false)
        else
            b:SetPoint("TOPLEFT", 0, -top - slot * (ROW + conf.spacing))
            slot = slot + 1
            if mine then b:SetShown(conf.enabled) else M.watch(b, conf.enabled) end
        end
    end
    holder:SetSize(conf.width, top + 5 * (ROW + conf.spacing))
    if not conf.enabled then
        if UnregisterStateDriver then UnregisterStateDriver(holder, "visibility") end
        holder:Hide()
        return
    end
    -- In a raid the grid takes over, unless raid frames are off.
    RegisterStateDriver(holder, "visibility", db.raid.enabled and "[group:raid] hide; [group:party] show; hide" or "[group] show; hide")
end

-- Raid --------------------------------------------------------------------------------------------------

local function raidState(self)
    local conf, u = self:conf(), self.unit
    local status = M.status(u)
    self.nameText:SetAlpha(status and 0.55 or 1)
    local edge
    local debuff = conf.dispel and not status and M.firstDebuff(u, true)
    if debuff then edge = M.dispelColor(u, debuff)
    elseif conf.threat and not status then edge = M.threat(u) end
    self.cell:SetBorder(edge or C.line)
    self.glow:SetShown(edge ~= nil)
    if edge then self.glow:SetVertexColor(edge[1], edge[2], edge[3], 0.22) end
end

local function raidCell(holder, i)
    local unit = "raid" .. i
    local b = M.button("raid", unit, "WaiUnitRaid" .. i, holder)
    b:SetSize(72, 34)
    b.cell = E.border(b, C.line, T.alpha(C.inset, 0.9))
    b.health = E.bar(b, { sheen = false, border = false })
    b.health:SetPoint("TOPLEFT", T.px(), -T.px())
    b.health:SetPoint("BOTTOMRIGHT", -T.px(), T.px())
    b.health.bg:SetVertexColor(0, 0, 0, 0)
    M.addPrediction(b)
    b.glow = T.solid(b, "OVERLAY", C.clear)
    b.glow:SetAllPoints()
    b.glow:Hide()
    local text = CreateFrame("Frame", nil, b)
    text:SetAllPoints()
    text:SetFrameLevel(b.health:GetFrameLevel() + 3)
    b.nameText = E.text(text, "display", 10, C.text, { outline = true })
    b.nameText:SetPoint("CENTER", 0, 4)
    b.nameText:SetWidth(66)
    b.nameText:SetJustifyH("CENTER")
    b.healthValue = E.text(text, "display", 9, C.muted, { outline = true })
    b.healthValue:SetPoint("TOP", b.nameText, "BOTTOM", 0, -2)
    b.healthValue:SetJustifyH("CENTER")
    M.addLeader(b, text, 9):SetPoint("TOPLEFT", 2, -2)
    M.addMark(b, text, 10):SetPoint("TOPRIGHT", -2, -2)
    M.addReady(b, text, 14):SetPoint("CENTER")
    M.update(b, M.health, M.HEALTH)
    M.update(b, M.title, M.NAME)
    M.update(b, raidState, { "UNIT_AURA", "UNIT_THREAT_SITUATION_UPDATE" })
    b.onHealth = raidState
    b:on("GROUP_ROSTER_UPDATE", function(self) self:Refresh() end)
    b.poll = function(self) M.range(self, self:conf().range) end
    holder.cells[i] = b
end

local function buildRaid()
    local holder = CreateFrame("Frame", "WaiUnitRaid", UIParent)
    holder:SetSize(8 * 75, 5 * 37)
    holder.cells = {}
    for i = 1, 40 do raidCell(holder, i) end
    M.raid = holder
    E.mover(holder, "Raid", "Raid", { "LEFT", "LEFT", 22, 39 })
end

-- Places raid cells: by raid group (a column each) or in join order. Out of combat only.
function M.arrange()
    local holder = M.raid
    if not holder or not M.db then return end
    local conf = M.db.raid
    local w, h, gap = conf.width, conf.height, conf.spacing
    local per = conf.perColumn
    local count = {}
    local cols = 1
    for i, b in ipairs(holder.cells) do
        local col, row
        local group = conf.groupBy == "group" and GetRaidRosterInfo and plain(select(3, GetRaidRosterInfo(i)))
        if group then
            count[group] = (count[group] or 0) + 1
            col, row = group - 1, count[group] - 1
            per = 5
        else
            col, row = math.floor((i - 1) / conf.perColumn), (i - 1) % conf.perColumn
        end
        cols = math.max(cols, col + 1)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", col * (w + gap), -row * (h + gap))
    end
    holder:SetSize(math.max(1, cols) * (w + gap) - gap, math.min(per, 40) * (h + gap) - gap)
end

local function applyRaid(db)
    local holder, conf = M.raid, db.raid
    for _, b in ipairs(holder.cells) do
        b:SetSize(conf.width, conf.height)
        b.nameText:SetWidth(conf.width - 6)
        b.healthValue:SetShown(conf.healthText ~= "none")
        M.sizePrediction(b, conf.width - 2 * T.px(), conf.height - 2 * T.px())
        M.watch(b, conf.enabled)
    end
    M.arrange()
    if not conf.enabled then
        if UnregisterStateDriver then UnregisterStateDriver(holder, "visibility") end
        holder:Hide()
        return
    end
    RegisterStateDriver(holder, "visibility", "[group:raid] show; hide")
end

M.add(buildParty, applyParty)
M.add(buildRaid, applyRaid)
