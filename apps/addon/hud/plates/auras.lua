-- Debuffs on the plate: by default only yours, as a centred row of slightly wide icons above the
-- name, with the client's countdown numbers, stacks and a border in the debuff type's colour.
-- UNIT_AURA's updateInfo keeps it incremental: auras we don't show are ignored, timers on shown
-- ones refresh in place, and only adds/removes that matter rescan.

local _, ns = ...
local E = ns.E
local C = E.C
local M = E.modules.plates
local P = M.Plate
local secret, plain, ask, try = M.secret, M.plain, M.ask, M.try
local GAP = M.GAP

local BUFFS = 3 -- enemy buffs shown after the debuffs, when that's on

function M.CreateAuras(f)
    f.auras = CreateFrame("Frame", nil, f)
    f.auras:SetSize(1, 1)
    f.auras:SetFrameLevel(f:GetFrameLevel() + 4)
    f.icons = {}
    f.live = {} -- auraInstanceID -> icon
end

local function filter()
    return M.db.debuffs.onlyMine and "HARMFUL|PLAYER" or "HARMFUL"
end

function P:LayoutAuras()
    local db = M.db
    local a = self.auras
    a:ClearAllPoints()
    if db.debuffs.position == "below" then
        a:SetPoint("TOP", self.health, "BOTTOM", 0, -(GAP * 2 + db.cast.height))
    else
        a:SetPoint("BOTTOM", self.health, "TOP", 0, db.name.size + GAP * 2)
    end
    for _, icon in ipairs(self.icons) do self:SizeIcon(icon) end
    self:PlaceIcons()
end

-- Icons are a little wider than tall, so a row of them reads as a band over the name.
function P:SizeIcon(icon)
    local w = M.db.debuffs.size
    if icon.size == w then return end
    icon.size = w
    local h = math.floor(w * 0.78 + 0.5)
    icon:SetSize(w, h)
    local crop = 0.42 * h / w
    icon.icon:SetTexCoord(0.08, 0.92, 0.5 - crop, 0.5 + crop)
    E.cooldownText(icon.cooldown, math.max(8, math.floor(h * 0.55)))
end

function P:Icon(i)
    local icon = self.icons[i]
    if icon then return icon end
    icon = E.icon(self.auras, M.db.debuffs.size)
    icon.timer:Hide()
    if icon.EnableMouse then icon:EnableMouse(false) end
    self:SizeIcon(icon)
    self.icons[i] = icon
    return icon
end

function P:PlaceIcons()
    local db = M.db.debuffs
    local n = 0
    for _, icon in ipairs(self.icons) do
        if icon:IsShown() then n = n + 1 end
    end
    local w, gap = db.size, 2
    local x = -(n * w + (n - 1) * gap) / 2
    local point, rel = "BOTTOMLEFT", "BOTTOM"
    if db.position == "below" then point, rel = "TOPLEFT", "TOP" end
    for _, icon in ipairs(self.icons) do
        if icon:IsShown() then
            icon:ClearAllPoints()
            icon:SetPoint(point, self.auras, rel, x, 0)
            x = x + w + gap
        end
    end
end

function P:ClearAuras()
    for _, icon in ipairs(self.icons) do icon:Hide() end
    wipe(self.live)
end

-- Whether the client says an aura passes a filter; nil when it can't say.
local function passes(u, id, f)
    local api = C_UnitAuras and C_UnitAuras.IsAuraFilteredOutByInstanceID
    local out = api and ask(api, u, id, f)
    if type(out) == "boolean" then return not out end
    return nil
end

-- Whether a newly added aura could be one we show (unknown counts: a rescan is the safe side).
function P:Wants(aura)
    if type(aura) ~= "table" or secret(aura) then return true end
    local id = plain(aura.auraInstanceID)
    if not id then return true end
    local ok = passes(self.unit, id, filter())
    if ok == nil then return true end
    if ok then return true end
    return M.db.debuffs.buffs and self.hostile and passes(self.unit, id, "HELPFUL") ~= false
end

-- UNIT_AURA. No updateInfo (or a full update) rescans; otherwise only what touches our icons does.
function P:Auras(_, info)
    local db = M.db.debuffs
    if not self.unit or not db.enabled or self.nameOnly then return self:ClearAuras() end
    if type(info) == "table" and not info.isFullUpdate then
        local rescan = false
        for _, id in ipairs(info.removedAuraInstanceIDs or {}) do
            if not secret(id) and self.live[id] then rescan = true end
        end
        for _, aura in ipairs(info.addedAuras or {}) do
            if not rescan and self:Wants(aura) then rescan = true end
        end
        if not rescan then
            for _, id in ipairs(info.updatedAuraInstanceIDs or {}) do
                local icon = not secret(id) and self.live[id]
                if icon then self:FillIcon(icon) end
            end
            return
        end
    end
    self:ScanAuras()
end

-- Collects up to `max` auras for a filter with whichever API this client has.
local function collect(u, f, max, out, kind)
    local api = C_UnitAuras
    if not api or max <= 0 then return end
    local n = 0
    local function add(aura)
        if secret(aura) or type(aura) ~= "table" then return false end
        n = n + 1
        out[#out + 1] = { id = plain(aura.auraInstanceID), icon = aura.icon, kind = kind, data = aura }
        return n >= max
    end
    if api.GetUnitAuras then
        local sort = Enum and Enum.UnitAuraSortRule and Enum.UnitAuraSortRule.Expiration
        local list = try(api.GetUnitAuras, u, f, max, sort)
        if type(list) == "table" and not secret(list) then
            for _, aura in ipairs(list) do
                if add(aura) then break end
            end
            return
        end
    end
    if api.GetAuraDataByIndex then
        for i = 1, 40 do
            local aura = try(api.GetAuraDataByIndex, u, i, f)
            if aura == nil or add(aura) then break end
        end
        return
    end
    if api.GetAuraSlots and api.GetAuraDataBySlot then
        -- The first return is a continuation token; slots follow it.
        local slots = { try(api.GetAuraSlots, u, f, max) }
        for i = 2, table.maxn(slots) do
            local aura = try(api.GetAuraDataBySlot, u, slots[i])
            if aura ~= nil and add(aura) then break end
        end
    end
end

function P:ScanAuras()
    local db = M.db.debuffs
    local list = {}
    collect(self.unit, filter(), db.count, list, "debuff")
    if db.buffs and self.hostile then collect(self.unit, "HELPFUL", BUFFS, list, "buff") end
    wipe(self.live)
    for i, entry in ipairs(list) do
        local icon = self:Icon(i)
        icon.aura, icon.group = entry.id, entry.kind
        icon.icon:SetTexture(entry.icon)
        self:FillIcon(icon, entry.data)
        icon:Show()
        if entry.id then self.live[entry.id] = icon end
    end
    for i = #list + 1, #self.icons do self.icons[i]:Hide() end
    self:PlaceIcons()
end

local function tint(icon, col)
    local r, g, b, a = col:GetRGBA()
    for _, edge in ipairs(icon.border.edges) do edge:SetVertexColor(r, g, b, a) end
end

-- Swirl and countdown, stacks and the border colour for one icon.
function P:FillIcon(icon, aura)
    local u, id, api = self.unit, icon.aura, C_UnitAuras or {}
    if aura == nil and id then aura = try(api.GetAuraDataByAuraInstanceID, u, id) end
    if secret(aura) or type(aura) ~= "table" then aura = nil end

    local cd = icon.cooldown
    local d = id and try(api.GetAuraDuration, u, id)
    if not (M.has(d) and pcall(cd.SetCooldownFromDurationObject, cd, d)) then
        local dur, exp = aura and plain(aura.duration), aura and plain(aura.expirationTime)
        if type(dur) == "number" and type(exp) == "number" and dur > 0 then
            cd:SetCooldown(exp - dur, dur)
        else
            cd:Clear()
        end
    end

    local count = id and try(api.GetAuraApplicationDisplayCount, u, id, 2, 1000)
    if M.has(count) then
        M.text(icon.count, count)
    else
        local n = aura and plain(aura.applications)
        icon.count:SetText(type(n) == "number" and n > 1 and tostring(n) or "")
    end

    local k = id and M.dispelCurve(icon.group)
    local col = k and try(api.GetAuraDispelTypeColor, u, id, k)
    if not secret(col) and type(col) == "table" and col.GetRGBA and pcall(tint, icon, col) then return end
    local kind = aura and plain(aura.dispelName)
    local c = kind and E.colors.debuff[kind] or (icon.group == "buff" and C.lineStrong or E.colors.debuff.none)
    icon:SetBorderColor(c)
end
