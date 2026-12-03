-- The plate lifecycle: build ours when Blizzard creates a plate, take a unit when one is added,
-- let it go when it's removed. Also hides Blizzard's own plate art, tracks the target and
-- mouseover, and keeps the nameplate and floating-name CVars (saving the player's own values to put
-- back).

local _, ns = ...
local E = ns.E
local M = E.modules.plates
local ask, try = M.ask, M.try

-- Unit events each plate listens to, and the method that handles them.
local EVENTS = {
    UNIT_HEALTH = "Health", UNIT_MAXHEALTH = "Health",
    UNIT_NAME_UPDATE = "Refresh", UNIT_FACTION = "Refresh",
    UNIT_FLAGS = "Color", UNIT_THREAT_LIST_UPDATE = "Color",
    UNIT_LEVEL = "Level", UNIT_CLASSIFICATION_CHANGED = "Level",
    UNIT_SPELLCAST_START = "CastStart", UNIT_SPELLCAST_DELAYED = "CastStart",
    UNIT_SPELLCAST_CHANNEL_START = "CastStart", UNIT_SPELLCAST_CHANNEL_UPDATE = "CastStart",
    UNIT_SPELLCAST_STOP = "CastStop", UNIT_SPELLCAST_CHANNEL_STOP = "CastStop", UNIT_SPELLCAST_FAILED = "CastStop",
    UNIT_SPELLCAST_INTERRUPTED = "CastInterrupted",
    UNIT_SPELLCAST_INTERRUPTIBLE = "CastShield", UNIT_SPELLCAST_NOT_INTERRUPTIBLE = "CastShield",
    UNIT_TARGET = "CastTarget",
}

-- Unit tokens are reused, so a late event for the last unit on this plate is dropped here.
M.onEvent = ns.core.guard(function(f, event, unit, ...)
    if unit ~= f.unit then return end
    local method = EVENTS[event]
    if method then f[method](f, event, ...) end
end)

local function plates()
    return C_NamePlate or {}
end

-- Blizzard's plate art ---------------------------------------------------------------------------------
-- Its UnitFrame re-shows itself whenever the plate is reused, so the hook hides it again. Protected
-- ones can't be hidden, only emptied out of the way (Plater does the same on Forever).

local hooked = setmetatable({}, { __mode = "k" })

local function hide(uf)
    if uf:IsProtected() then
        pcall(uf.SetAlpha, uf, 0)
        if not InCombatLockdown() then
            pcall(uf.ClearAllPoints, uf)
            pcall(uf.SetParent, uf, nil)
        end
        return
    end
    uf:Hide()
end
local hideGuarded = ns.core.guard(hide)

function M.hideBlizzard(plate)
    local uf = plate.UnitFrame
    if not uf then return end
    if not hooked[uf] then
        hooked[uf] = true
        hooksecurefunc(uf, "Show", hideGuarded)
    end
    hide(uf)
end

-- Plates -----------------------------------------------------------------------------------------------

function M:Build(plate)
    local f = self.built[plate]
    if f then return f end
    f = M.Create(plate)
    self.built[plate] = f
    self.frames[#self.frames + 1] = f
    return f
end

-- The client hit-tests and stacks plates by these frames; ours cover the bar and the name.
function M:HitTest(f)
    local plate = f.plate
    if ask(plate.CanChangeHitTestPoints, plate) then
        pcall(plate.ClearAllHitTestPoints, plate)
        pcall(plate.SetAllHitTestPoints, plate, f.hit)
    end
    if plate.SetStackingBoundsFrame then pcall(plate.SetStackingBoundsFrame, plate, f.hit) end
end

function M:Add(unit)
    local plate = try(plates().GetNamePlateForUnit, unit)
    if not plate then return end
    local f = self:Build(plate)
    if f.unit and f.unit ~= unit then self:Remove(f.unit) end
    local old = self.units[unit]
    if old and old ~= f then self:Remove(unit) end
    M.hideBlizzard(plate)
    -- The personal resource plate is off: the player's own plate shows nothing.
    if ask(UnitIsUnit, unit, "player") then
        f:Hide()
        return
    end
    local mgr = C_NamePlateManager
    if mgr and mgr.SetNamePlateSimplified then pcall(mgr.SetNamePlateSimplified, unit, false) end
    self.units[unit] = f
    f.unit = unit
    f:UnregisterAllEvents()
    for event in pairs(EVENTS) do pcall(f.RegisterUnitEvent, f, event, unit) end
    self:HitTest(f)
    f.isTarget = self:Is(f, "target")
    f.isFocus = self:Is(f, "focus")
    f.isMouse = false
    f.fresh = true
    f:Refresh()
    f.fresh = nil
    f:Show()
end

function M:Remove(unit)
    local f = self.units[unit]
    if not f then return end
    self.units[unit] = nil
    f:UnregisterAllEvents()
    f:CastHide()
    f:ClearAuras()
    f.unit, f.isTarget, f.isFocus, f.isMouse, f.match = nil, nil, nil, nil, nil
    f:Hide()
end

-- Whether a plate shows "target" / "mouseover". Compares plate frames, which are never secret,
-- where UnitIsUnit on a nameplate unit can be.
function M:Is(f, which)
    local p = try(plates().GetNamePlateForUnit, which)
    return p ~= nil and p == f.plate
end

function M:Targets()
    self.hasTarget = ask(UnitExists, "target") == true
    -- One lookup each, not one per plate.
    local target, focus = try(plates().GetNamePlateForUnit, "target"), try(plates().GetNamePlateForUnit, "focus")
    for _, f in pairs(self.units) do
        f.isTarget = target ~= nil and target == f.plate
        f.isFocus = focus ~= nil and focus == f.plate
        f:Emphasis()
    end
end

-- Mouseover has no "left" event, so one watcher polls while a plate is lit and stops after.
local wait = 0
M.mouseTick = ns.core.guard(function(_, elapsed)
    wait = wait + (elapsed or 0)
    if wait < 0.1 then return end
    wait = 0
    M:Mouseover()
end)

function M:Mouseover()
    local lit = false
    local over = self.db.mouseover and try(plates().GetNamePlateForUnit, "mouseover") or nil
    for _, f in pairs(self.units) do
        local on = over ~= nil and over == f.plate
        if on ~= (f.isMouse or false) then
            f.isMouse = on
            f:Emphasis()
        end
        lit = lit or on
    end
    self.watch:SetScript("OnUpdate", lit and M.mouseTick or nil)
end

-- Quest progress changes a lot while you kill things; refresh the markers once it settles.
function M:QuestSoon()
    if self.questPending then return end
    self.questPending = true
    C_Timer.After(0.5, ns.core.guard(function()
        M.questPending = false
        for _, f in pairs(M.units) do f:Quest() end
    end))
end

function M:Each(method)
    for _, f in pairs(self.units) do f[method](f) end
end

-- Size and CVars -------------------------------------------------------------------------------------

-- The client's plate size sets the click area and stacking for every plate.
function M:Size()
    local db = self.db
    local api = plates().SetNamePlateSize
    if api then pcall(api, db.width, db.health.height + db.name.size + M.GAP * 3 + 6) end
end

-- Option key -> the CVar (first one this client has wins: Forever renamed some).
local CVARS = {
    { "enemyMinions", "nameplateShowEnemyMinions" },
    { "enemyPets", "nameplateShowEnemyPets" },
    { "friendlyPlayers", "nameplateShowFriendlyPlayers" },
    { "friendlyNPCs", "nameplateShowFriendlyNPCs" },
    { "friendlyMinions", "nameplateShowFriendlyPlayerMinions", "nameplateShowFriendlyMinions" },
    { "friendlyPets", "nameplateShowFriendlyPlayerPets", "nameplateShowFriendlyPets" },
}

-- The player's own values from before wai changed them, account-wide like the profiles.
local function saved()
    local hud = WaiDB and WaiDB.hud
    if not hud then return nil end
    hud.global = hud.global or {}
    hud.global.plateCVars = hud.global.plateCVars or {}
    return hud.global.plateCVars
end

local function getCVar(name)
    return ask(C_CVar and C_CVar.GetCVar or GetCVar, name)
end

local function remember(name, value)
    local s = saved()
    if s and s[name] == nil then s[name] = value end
end

local function setCVar(name, value)
    local now = getCVar(name)
    if now == nil or now == value then return end
    remember(name, now)
    pcall(C_CVar and C_CVar.SetCVar or SetCVar, name, value)
end

function M.restoreCVars()
    local s = saved()
    if not s then return end
    local set = C_CVar and C_CVar.SetCVar or SetCVar
    for name, value in pairs(s) do
        pcall(set, name, value)
        s[name] = nil
    end
end

-- The names the game floats over units, separate from plates. Each is off where wai's plates
-- already show that name (friendly players and NPCs, name-only by default), so there's never a
-- second, default-looking name over a unit; your own and your pet's are options. NPC names also
-- cover hostile mobs, whose wai plates carry their names. UnitNameFocused forces your target's
-- floating name on whatever the categories say: a huge "Pet <Owner's Pet>" over a targeted pet, a
-- corpse's name; the target frame already names it.
local function floatingNames(self)
    local plates, names = self.db.cvars, self.db.names
    local pets = names.pets and "1" or "0"
    return {
        { "UnitNameOwn", names.own and "1" or "0" },
        { "UnitNameFocused", names.target and "1" or "0" },
        { "UnitNameFriendlyPetName", pets },
        { "UnitNameFriendlyGuardianName", pets },
        { "UnitNameFriendlyTotemName", pets },
        { "UnitNameFriendlyMinionName", pets },
        { "UnitNameFriendlyPlayerName", plates.friendlyPlayers and "0" or "1" },
        { "UnitNameNPC", plates.friendlyNPCs and "0" or "1" },
    }
end

function M:CVars()
    local db = self.db.cvars
    if not db.manage then return M.restoreCVars() end
    for _, row in ipairs(CVARS) do
        for i = 2, #row do
            if getCVar(row[i]) ~= nil then
                setCVar(row[i], db[row[1]] and "1" or "0")
                break
            end
        end
    end
    -- Friendly plates (the player's Shift-V switch) must be on for wai's names to replace the game's.
    if db.friendlyPlayers or db.friendlyNPCs then setCVar("nameplateShowFriends", "1") end
    for _, row in ipairs(floatingNames(self)) do setCVar(row[1], row[2]) end
    -- Midnight-engine stacking is a bitfield per plate type; older clients use nameplateMotion.
    local types = Enum and Enum.NamePlateStackType
    local field = C_CVar and C_CVar.SetCVarBitfield
    local current = getCVar("nameplateStackingTypes")
    if types and types.Enemy and field and current ~= nil then
        remember("nameplateStackingTypes", current)
        pcall(field, "nameplateStackingTypes", types.Enemy, db.stacking)
        return
    end
    setCVar("nameplateMotion", db.stacking and "1" or "0")
end

-- Module ------------------------------------------------------------------------------------------------

function M:Initialize()
    self.watch = CreateFrame("Frame")
    -- Plate auras are native containers (auras.lua); load them now, while out of combat.
    M.loadAuras()
    E.on("NAME_PLATE_CREATED", function(_, plate) if plate then M:Build(plate) end end)
    E.on("NAME_PLATE_UNIT_ADDED", function(_, unit) M:Add(unit) end)
    E.on("NAME_PLATE_UNIT_REMOVED", function(_, unit) M:Remove(unit) end)
    -- Forbidden plates belong to the game (we can't touch them); drop ours if the token had one.
    E.on("FORBIDDEN_NAME_PLATE_UNIT_ADDED", function(_, unit) M:Remove(unit) end)
    E.on("PLAYER_TARGET_CHANGED", function() M:Targets() end)
    E.on("PLAYER_FOCUS_CHANGED", function() M:Targets() end)
    E.on("UPDATE_MOUSEOVER_UNIT", function() M:Mouseover() end)
    E.on("RAID_TARGET_UPDATE", function() M:Each("Raid") end)
    E.on("QUEST_LOG_UPDATE", function() M:QuestSoon() end)
    -- Threat events name the unit whose threat moved (you, your group), not the mob.
    E.on("UNIT_THREAT_SITUATION_UPDATE", function()
        if M.db.threat.mode ~= "off" then M:Each("Color") end
    end)
    -- Plates already on screen (a /reload in a crowd).
    for _, plate in ipairs(try(plates().GetNamePlates) or {}) do
        self:Build(plate)
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if type(unit) == "string" then self:Add(unit) end
    end
    self:Update()
end

function M:Update()
    wipe(self.curves)
    for _, f in ipairs(self.frames) do f:Layout() end
    for _, f in pairs(self.units) do f:Refresh() end
    self:Targets()
    E.afterCombat("plates:size", function() M:Size() end)
    E.afterCombat("plates:cvars", function() M:CVars() end)
end

-- With the plates part (or the whole UI) off, put back the CVars wai changed last time.
E.on("PLAYER_LOGIN", function()
    if not M.running then E.afterCombat("plates:cvars", M.restoreCVars) end
end)
