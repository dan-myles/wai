-- A stub of the WoW client for the wai UI tests (test/ui.lua). Frames record what's done to them;
-- any capitalised method nobody defined is a no-op, so tests only stub what they look at. Secret
-- values behave like the client's: comparing them, doing maths on them or measuring them throws.
local W = { frames = {}, events = {}, updaters = {}, timers = {}, now = 1000, units = {} }

-- Secrets ------------------------------------------------------------------------------------------
local secretMeta = {}
local function nope() error("attempt to use a secret value", 2) end
for _, k in ipairs({ "__lt", "__le", "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__len", "__concat", "__index", "__newindex", "__call" }) do
  secretMeta[k] = nope
end
secretMeta.__tostring = function() return "<secret>" end
function W.secret(v) return setmetatable({ value = v }, secretMeta) end
function W.reveal(v) if getmetatable(v) == secretMeta then return rawget(v, "value") end return v end
_G.issecretvalue = function(v) return getmetatable(v) == secretMeta end
_G.canaccessvalue = function(v) return getmetatable(v) ~= secretMeta end

-- Frames -------------------------------------------------------------------------------------------
local Obj = {}
Obj.__index = function(t, k)
  local v = rawget(Obj, k)
  if v ~= nil then return v end
  if type(k) == "string" and k:match("^%u") then return function() end end
  return nil
end
W.Obj = Obj
-- Client frames have no AttachTexture: only Blizzard's menu compositor adds it (E.locked).
Obj.AttachTexture = false

local function new(kind, parent, name, template)
  local o = setmetatable({ kind = kind, shown = true, scripts = {}, attrs = {}, w = 0, h = 0, text = "", parent = parent, name = name, template = template, points = {}, regions = {}, children = {}, alpha = 1, scale = 1, value = 0, min = 0, max = 1 }, Obj)
  W.frames[#W.frames + 1] = o
  if parent and type(parent) == "table" and parent.children then
    if kind == "Texture" or kind == "FontString" or kind == "Mask" then parent.regions[#parent.regions + 1] = o else parent.children[#parent.children + 1] = o end
  end
  return o
end
W.new = new

function Obj:GetObjectType() return self.kind end
function Obj:IsObjectType(k) return self.kind == k end
function Obj:GetName() return self.name end
-- A key handler switches keyboard input on, as in the client.
function Obj:SetScript(name, fn) self.scripts[name] = fn; if name == "OnUpdate" then W.updaters[self] = fn end; if fn and (name == "OnKeyDown" or name == "OnKeyUp") then self.keyboard = true end end
function Obj:EnableMouse(on) self.mouseOn = on and true or false end
function Obj:IsMouseEnabled() return self.mouseOn == true end
function Obj:EnableKeyboard(on) self.keyboard = on and true or false end
function Obj:IsKeyboardEnabled() return self.keyboard == true end
function Obj:SetPropagateKeyboardInput(on) self.propagate = on and true or false end
function Obj:GetPropagateKeyboardInput() return self.propagate == true end
function Obj:HookScript(name, fn) local old = self.scripts[name]; self.scripts[name] = function(...) if old then old(...) end fn(...) end; if name == "OnUpdate" then W.updaters[self] = self.scripts[name] end end
function Obj:GetScript(name) return self.scripts[name] end
function Obj:RegisterEvent(e) W.events[e] = W.events[e] or {}; W.events[e][self] = true end
function Obj:RegisterUnitEvent(e, ...) self.unitEvents = self.unitEvents or {}; self.unitEvents[e] = { ... }; self:RegisterEvent(e) end
function Obj:UnregisterEvent(e) if W.events[e] then W.events[e][self] = nil end end
function Obj:UnregisterAllEvents() for _, set in pairs(W.events) do set[self] = nil end end
function Obj:IsEventRegistered(e) return W.events[e] and W.events[e][self] or false end
function Obj:CreateTexture(name, layer, _, sublevel) local t = new("Texture", self, name); t.layer = layer; t.sublevel = sublevel; return t end
function Obj:CreateMaskTexture() return new("Mask", self) end
function Obj:CreateFontString(name, layer, _, sublevel) local t = new("FontString", self, name); t.layer = layer; return t end
function Obj:CreateAnimationGroup() local g = new("AnimationGroup", self); g.CreateAnimation = function(grp) return new("Animation", grp) end; return g end
function Obj:GetRegions() return unpack(self.regions) end
function Obj:GetChildren() return unpack(self.children) end
function Obj:GetNumRegions() return #self.regions end
function Obj:SetText(t) self.text = t; if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end end
function Obj:SetFormattedText(fmt, ...) self.fmt = fmt; self.args = { ... }; local plain = {}; for i, a in ipairs(self.args) do plain[i] = W.reveal(a) end; self.text = fmt:format(unpack(plain)) end
function Obj:GetText() return self.text end
function Obj:SetSize(w, h) self.w, self.h = w, h; if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end end
function Obj:SetWidth(w) self.w = w end
function Obj:SetHeight(h) self.h = h end
function Obj:GetWidth() return self.w end
function Obj:GetHeight() return self.h end
function Obj:GetSize() return self.w, self.h end
-- Roughly half the font size per character (the layout renderer, test/geometry.lua, measures a
-- little wider, so it errs towards finding overlaps).
local function fontSize(fs) return fs.fontSize or (fs.font and fs.font.fontSize) or 12 end
local function textWidth(fs)
  local t = W.reveal(fs.text)
  t = type(t) == "string" and t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", "") or tostring(t)
  local face = fs.fontPath or (fs.font and fs.font.fontPath) or ""
  local _ = face
  return #t * fontSize(fs) * 0.5
end
function Obj:GetStringWidth() return textWidth(self) end
function Obj:GetUnboundedStringWidth() return textWidth(self) end
function Obj:GetStringHeight() return 14 end
function Obj:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function Obj:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function Obj:SetShown(s) if s then self:Show() else self:Hide() end end
function Obj:IsShown() return self.shown end
function Obj:IsVisible() local f = self; while f do if not f.shown then return false end; f = f.parent end; return true end
function Obj:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Obj:ClearAllPoints() self.points = {} end
function Obj:GetPoint(i) local p = self.points[i or 1]; if p then return unpack(p) end end
function Obj:GetNumPoints() return #self.points end
function Obj:SetAllPoints(f) self.points = { { "ALL", f } } end
function Obj:SetParent(p) self.parent = p end
function Obj:GetParent() return self.parent end
function Obj:SetAlpha(a) self.alpha = a end
function Obj:GetAlpha() return self.alpha end
function Obj:SetScale(s) self.scale = s end
function Obj:GetScale() return self.scale end
function Obj:GetEffectiveScale() return self.scale end
function Obj:IsMouseOver() return false end
function Obj:GetLeft() return self.left or 100 end
function Obj:GetRight() return (self.left or 100) + self.w end
function Obj:GetBottom() return self.bottom or 100 end
function Obj:GetTop() return (self.bottom or 100) + self.h end
function Obj:GetCenter() return (self.left or 100) + self.w / 2, (self.bottom or 100) + self.h / 2 end
function Obj:GetFrameLevel() return self.frameLevel or 1 end
function Obj:SetFrameLevel(l) self.frameLevel = l end
function Obj:GetFrameStrata() return self.frameStrata or "MEDIUM" end
function Obj:SetFrameStrata(s) self.frameStrata = s end
-- Fonts, texture coordinates, gradients and fills are recorded for the layout renderer (render.lua).
function Obj:SetFont(path, size, flags) self.fontPath, self.fontSize, self.fontFlags = path, size, flags; return true end
function Obj:GetFont() return self.fontPath or "Fonts\\FRIZQT__.TTF", self.fontSize or 12, self.fontFlags or "" end
function Obj:SetFontObject(f) self.font = f; self.fontPath, self.fontSize, self.fontFlags = nil, nil, nil end
function Obj:SetJustifyH(j) self.justifyH = j end
function Obj:SetJustifyV(j) self.justifyV = j end
function Obj:SetShadowOffset(x, y) self.shadow = { x, y } end
function Obj:SetTexCoord(...) self.texCoord = { ... } end
function Obj:SetGradient(orientation, from, to) self.gradient = { orientation, from, to } end
function Obj:SetOrientation(o) self.orientation = o end
function Obj:SetReverseFill(r) self.reverseFill = r end
function Obj:SetDesaturated(d) self.desaturated = d end
function Obj:SetBlendMode(m) self.blend = m end
function Obj:SetRotation(r) self.rotation = r end
-- Button state textures only show on hover, press or check; the renderer leaves them out.
function Obj:SetHighlightTexture(t) self.highlight = t end
function Obj:GetHighlightTexture() return self.highlight end
function Obj:SetPushedTexture(t) self.pushed = t end
function Obj:SetCheckedTexture(t) self.checked = t end
function Obj:GetCheckedTexture() return self.checked end
function Obj:AddMaskTexture(m) self.masks = self.masks or {}; self.masks[#self.masks + 1] = m end
function Obj:SetTexture(t) self.texture = t end
function Obj:GetTexture() return self.texture end
function Obj:SetAtlas(a) self.atlas = a end
function Obj:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
function Obj:GetVertexColor() local c = self.color or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] end
function Obj:SetColorTexture(r, g, b, a) self.color = { r, g, b, a }; self.colorTexture = true end
function Obj:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function Obj:GetTextColor() local c = self.textColor or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] end
function Obj:SetDrawLayer(l, s) self.layer = l; self.sublevel = s end
function Obj:GetDrawLayer() return self.layer, self.sublevel end
function Obj:SetAttribute(k, v) self.attrs[k] = v; if self.scripts.OnAttributeChanged then self.scripts.OnAttributeChanged(self, k, v) end end
function Obj:GetAttribute(k) return self.attrs[k] end
function Obj:IsProtected() return self.template ~= nil and tostring(self.template):find("Secure") ~= nil end
function Obj:SetID(id) self.id = id end
function Obj:GetID() return self.id or 0 end
-- StatusBar: secret values go in, like the client's.
function Obj:SetMinMaxValues(a, b) self.min, self.max = a, b end
function Obj:GetMinMaxValues() return self.min, self.max end
function Obj:SetValue(v) self.value = v end
function Obj:GetValue() return self.value end
function Obj:SetStatusBarTexture(t) self.barTexture = t end
function Obj:GetStatusBarTexture() self.barTex = self.barTex or new("Texture", self); return self.barTex end
function Obj:SetStatusBarColor(r, g, b, a) self.barColor = { r, g, b, a } end
function Obj:GetStatusBarColor() local c = self.barColor or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] end
-- Cooldowns
function Obj:SetCooldown(start, dur) self.cooldown = { start, dur } end
function Obj:Clear() self.cooldown = nil end
-- Scroll / edit
function Obj:GetVerticalScroll() return self.scroll or 0 end
function Obj:SetVerticalScroll(v) self.scroll = v end
function Obj:SetScrollChild(c) self.scrollChild = c end
function Obj:GetScrollChild() return self.scrollChild end
function Obj:Cancel() self.cancelled = true end
function Obj:NumLines() return 0 end
-- Animation groups
function Obj:Play() self.playing = true end
function Obj:Stop() self.playing = false end
function Obj:IsPlaying() return self.playing end

W.templates = {} -- template name -> function(frame) run on CreateFrame, like the client's XML
_G.CreateFrame = function(kind, name, parent, template)
  local f = new(kind, parent, name, template)
  if name then _G[name] = f end
  for t in tostring(template or ""):gmatch("[^,%s]+") do
    if W.templates[t] then W.templates[t](f) end
  end
  return f
end
_G.CreateFont = function(name) local f = new("Font", nil, name); if name then _G[name] = f end; return f end
_G.UIParent = new("Frame", nil, "UIParent"); UIParent.w, UIParent.h = 1365, 768; UIParent.left, UIParent.bottom = 0, 0
_G.WorldFrame = new("Frame", nil, "WorldFrame")
_G.GameTooltip = new("GameTooltip", UIParent, "GameTooltip")
_G.DEFAULT_CHAT_FRAME = new("Frame", UIParent, "ChatFrame1")
_G.ChatFrame1 = DEFAULT_CHAT_FRAME
W.chat = {}
function DEFAULT_CHAT_FRAME:AddMessage(m) W.chat[#W.chat + 1] = m end
_G.Minimap = new("Frame", UIParent, "Minimap"); Minimap.w, Minimap.h = 140, 140
_G.MinimapCluster = new("Frame", UIParent, "MinimapCluster")
_G.ColorPickerFrame = new("Frame", UIParent, "ColorPickerFrame")
for _, n in ipairs({ "PlayerFrame", "TargetFrame", "TargetFrameToT", "PetFrame", "FocusFrame", "PartyFrame", "CompactRaidFrameManager", "CompactRaidFrameContainer", "BuffFrame", "TemporaryEnchantFrame", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight", "StanceBar", "PetActionBar", "MicroButtonAndBagsBar", "CastingBarFrame", "PlayerCastingBarFrame", "QuestFrame", "CharacterFrame", "SpellBookFrame", "MerchantFrame", "GossipFrame", "LootFrame", "ContainerFrame1", "BankFrame", "MainMenuBarArtFrame" }) do
  _G[n] = new("Frame", UIParent, n)
end
for i = 1, 4 do _G["PartyMemberFrame" .. i] = new("Frame", UIParent, "PartyMemberFrame" .. i) end

-- Events, time, combat ----------------------------------------------------------------------------
function W.fire(event, ...)
  local set = W.events[event]
  if not set then return end
  local list = {}
  for f in pairs(set) do list[#list + 1] = f end
  for _, f in ipairs(list) do if f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end end
end
function W.tick(dt, n)
  for _ = 1, n or 1 do
    W.now = W.now + dt
    for f, fn in pairs(W.updaters) do if f.scripts.OnUpdate == fn then fn(f, dt) end end
    local pending = W.timers; W.timers = {}
    for _, t in ipairs(pending) do if t.at <= W.now then t.fn() else W.timers[#W.timers + 1] = t end end
  end
end
function W.combat(on) W.inCombat = on; W.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end
-- Shown FontStrings whose text matches a Lua pattern.
function W.texts(pattern)
  local out = {}
  for _, f in ipairs(W.frames) do
    if f.kind == "FontString" and type(f.text) == "string" and f:IsVisible() and f.text:find(pattern) then out[#out + 1] = f.text end
  end
  return out
end
function W.named(name) return _G[name] end
-- Visible frames that take the keyboard without passing keys on: they'd eat movement, chat, binds.
function W.keyEaters()
  local out = {}
  for _, f in ipairs(W.frames) do
    if f.keyboard and not f.propagate and f:IsVisible() then out[#out + 1] = f.name or tostring(f.kind) end
  end
  return out
end

_G.GetTime = function() return W.now end
_G.time = os.time
_G.date = os.date
_G.debugprofilestop = function() return W.now * 1000 end
_G.InCombatLockdown = function() return W.inCombat == true end
_G.C_Timer = {
  After = function(delay, fn) table.insert(W.timers, { at = W.now + (delay or 0), fn = fn }) end,
  NewTicker = function(_, fn) local t = new("Ticker"); t.fn = fn; W.tickers = W.tickers or {}; table.insert(W.tickers, t); return t end,
  NewTimer = function(delay, fn) local t = new("Ticker"); table.insert(W.timers, { at = W.now + delay, fn = function() if not t.cancelled then fn() end end }); return t end,
}

-- Lua helpers the client adds ----------------------------------------------------------------------
_G.tinsert, _G.tremove, _G.floor, _G.ceil, _G.wipe = table.insert, table.remove, math.floor, math.ceil, function(t) for k in pairs(t) do t[k] = nil end return t end
_G.strtrim = function(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
_G.strsplit = function(sep, s) local out = {}; for p in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = p end; return unpack(out) end
_G.format = string.format
_G.print = function(...) local parts = {}; for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end; W.printed = W.printed or {}; table.insert(W.printed, table.concat(parts, " ")) end
_G.hooksecurefunc = function(a, b, c)
  if type(a) == "table" then local old = a[b] or function() end; a[b] = function(...) local r = { old(...) }; c(...); return unpack(r) end
  else local old = _G[a] or function() end; _G[a] = function(...) local r = { old(...) }; b(...); return unpack(r) end end
end
_G.securecall = function(fn, ...) if type(fn) == "string" then fn = _G[fn] end return fn(...) end
_G.loadstring = loadstring
_G.SlashCmdList = {}
_G.UISpecialFrames = {}
_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.GetPhysicalScreenSize = function() return 2560, 1440 end
_G.GetScreenWidth = function() return UIParent.w end
_G.GetScreenHeight = function() return UIParent.h end
_G.GetCVar = function(k) return W.cvars and W.cvars[k] end
_G.SetCVar = function(k, v) W.cvars = W.cvars or {}; W.cvars[k] = v end
_G.GetCVarBool = function(k) return W.cvars and (W.cvars[k] == "1" or W.cvars[k] == true) end
_G.C_CVar = { GetCVar = GetCVar, SetCVar = SetCVar, GetCVarBool = GetCVarBool }
_G.ReloadUI = function() W.reloaded = true end
_G.IsShiftKeyDown = function() return W.shift end
_G.IsAltKeyDown = function() return W.alt end
_G.IsControlKeyDown = function() return W.ctrl end
_G.GetCursorPosition = function() return 0, 0 end
_G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGB = function(c) return c.r, c.g, c.b end, GetRGBA = function(c) return c.r, c.g, c.b, c.a end } end
_G.GetBuildInfo = function() return "1.60.1", "70790", "Nov 1 2026", 16001 end
_G.GetLocale = function() return "enUS" end
_G.GetRealmName = function() return "Forever" end
_G.GetMoney = function() return 1432 * 100 + 32 end
_G.GetFramerate = function() return 60 end
_G.GetNetStats = function() return 0, 0, 48, 52 end
_G.GetZoneText = function() return "Ashenvale" end
_G.GetSubZoneText = function() return "Astranaar" end
_G.GetMinimapZoneText = function() return "Astranaar" end
_G.GetGameTime = function() return 21, 47 end
_G.Enum = { PowerType = { Mana = 0, Rage = 1, Focus = 2, Energy = 3, ComboPoints = 4, Happiness = 4 }, UIMapType = { Zone = 3 } }
_G.RAID_CLASS_COLORS = {
  HUNTER = { r = 0.67, g = 0.83, b = 0.45, colorStr = "ffaad372" }, PRIEST = { r = 1, g = 1, b = 1, colorStr = "ffffffff" },
  WARRIOR = { r = 0.78, g = 0.61, b = 0.43, colorStr = "ffc69b6d" }, MAGE = { r = 0.25, g = 0.78, b = 0.92, colorStr = "ff3fc7eb" },
  ROGUE = { r = 1, g = 0.96, b = 0.41, colorStr = "fffff468" }, DRUID = { r = 1, g = 0.49, b = 0.04, colorStr = "ffff7c0a" },
  SHAMAN = { r = 0, g = 0.44, b = 0.87, colorStr = "ff0070dd" }, WARLOCK = { r = 0.53, g = 0.53, b = 0.93, colorStr = "ff8788ee" },
  PALADIN = { r = 0.96, g = 0.55, b = 0.73, colorStr = "fff48cba" },
}
_G.CLASS_ICON_TCOORDS = setmetatable({}, { __index = function() return { 0, 0.25, 0, 0.25 } end })
_G.ITEM_QUALITY_COLORS = setmetatable({}, { __index = function(_, q) return { r = 1, g = 1, b = 1, hex = "|cffffffff" } end })

-- Units: W.units[unit] = { name, level, class, health, maxHealth, power, ... }. Health and power
-- come back secret, like the client's; everything else is plain.
W.units.player = { name = "Sylvaeth", level = 34, class = "HUNTER", className = "Hunter", race = "Night Elf", health = 4210, maxHealth = 4800, power = 3456, maxPower = 4800, powerType = 0, powerToken = "MANA", guid = "Player-1-0001", player = true, reaction = 5 }
W.units.target = { name = "Thistlefur Shaman", level = 35, classification = "elite", creatureType = "Humanoid", health = 1148, maxHealth = 2800, power = 900, maxPower = 1000, powerType = 0, powerToken = "MANA", guid = "Creature-0-1", reaction = 2, canAttack = true }
W.units.pet = { name = "Shadowclaw", level = 33, health = 1300, maxHealth = 1500, power = 72, maxPower = 100, powerType = 2, powerToken = "FOCUS", guid = "Pet-0-1", reaction = 5 }
W.units.targettarget = W.units.player
local function U(unit) return unit and W.units[unit] end
_G.UnitExists = function(u) return U(u) ~= nil end
_G.UnitGUID = function(u) return U(u) and U(u).guid end
_G.UnitName = function(u) local d = U(u); if d then return d.name, d.realm end end
_G.UnitLevel = function(u) return U(u) and U(u).level or 0 end
_G.UnitEffectiveLevel = UnitLevel
_G.UnitClass = function(u) local d = U(u); if d and d.class then return d.className or d.class, d.class end end
_G.UnitClassBase = function(u) local d = U(u); return d and d.class end
_G.UnitRace = function(u) return U(u) and U(u).race end
_G.UnitIsPlayer = function(u) return U(u) and U(u).player or false end
_G.UnitIsUnit = function(a, b) return U(a) ~= nil and U(a) == U(b) end
_G.UnitHealth = function(u) return W.secret(U(u) and U(u).health or 0) end
_G.UnitHealthMax = function(u) return W.secret(U(u) and U(u).maxHealth or 0) end
_G.UnitPower = function(u) return W.secret(U(u) and U(u).power or 0) end
_G.UnitPowerMax = function(u) return W.secret(U(u) and U(u).maxPower or 0) end
_G.UnitPowerType = function(u) local d = U(u); return d and d.powerType or 0, d and d.powerToken or "MANA" end
_G.UnitHealthPercent = function(u) local d = U(u); return W.secret(d and d.maxHealth > 0 and d.health / d.maxHealth * 100 or 0) end
_G.UnitPowerPercent = function(u) local d = U(u); return W.secret(d and d.maxPower > 0 and d.power / d.maxPower * 100 or 0) end
_G.UnitHealthMissing = function(u) local d = U(u); return W.secret(d and d.maxHealth - d.health or 0) end
_G.UnitGetIncomingHeals = function() return nil end
_G.UnitIsDead = function(u) return U(u) and U(u).dead or false end
_G.UnitIsGhost = function(u) return U(u) and U(u).ghost or false end
_G.UnitIsDeadOrGhost = function(u) return UnitIsDead(u) or UnitIsGhost(u) end
_G.UnitIsConnected = function(u) return U(u) and not U(u).offline end
_G.UnitIsAFK = function() return false end
_G.UnitAffectingCombat = function(u) return U(u) and U(u).combat or false end
_G.UnitReaction = function(u) return U(u) and U(u).reaction end
_G.UnitCanAttack = function(_, u) return U(u) and U(u).canAttack or false end
_G.UnitIsFriend = function(_, u) return U(u) and (U(u).reaction or 0) >= 4 end
_G.UnitIsEnemy = function(_, u) return U(u) and (U(u).reaction or 5) <= 2 end
_G.UnitClassification = function(u) return U(u) and U(u).classification or "normal" end
_G.UnitCreatureType = function(u) return U(u) and U(u).creatureType end
_G.UnitIsTapDenied = function(u) return U(u) and U(u).tapped or false end
_G.UnitThreatSituation = function() return nil end
_G.UnitDetailedThreatSituation = function() return nil end
_G.UnitInRange = function() return true, true end
_G.UnitIsVisible = function(u) return U(u) ~= nil end
_G.UnitInParty = function(u) return U(u) and U(u).party or false end
_G.UnitInRaid = function() return nil end
_G.UnitIsGroupLeader = function(u) return U(u) and U(u).leader or false end
_G.UnitIsGroupAssistant = function() return false end
_G.UnitGroupRolesAssigned = function(u) return U(u) and U(u).role or "NONE" end
_G.GetRaidTargetIndex = function(u) return U(u) and U(u).mark end
_G.UnitIsPVP = function() return false end
_G.UnitIsCharmed = function() return false end
_G.UnitIsPossessed = function() return false end
_G.IsResting = function() return false end
_G.UnitCastingInfo = function(u) local c = U(u) and U(u).cast; if c then return c.name, c.name, c.icon or 136243, c.start or W.now * 1000, (c.start or W.now * 1000) + (c.duration or 2000), false, "cast-1", c.notInterruptible or false, c.spellID or 403 end end
_G.UnitChannelInfo = function(u) local c = U(u) and U(u).channel; if c then return c.name, c.name, c.icon or 136243, c.start or W.now * 1000, (c.start or W.now * 1000) + (c.duration or 3000), false, c.notInterruptible or false, c.spellID or 5143 end end
_G.GetComboPoints = function() return W.combo or 0 end
_G.IsInGroup = function() return W.group ~= nil end
_G.IsInRaid = function() return W.group == "raid" end
_G.GetNumGroupMembers = function() return W.groupSize or 0 end
_G.GetNumSubgroupMembers = function() return math.max(0, (W.groupSize or 1) - 1) end
_G.RegisterUnitWatch = function(f) f.unitWatch = true end
_G.UnregisterUnitWatch = function(f) f.unitWatch = nil end
_G.RegisterStateDriver = function(f, state, cond) f.drivers = f.drivers or {}; f.drivers[state] = cond end
_G.UnregisterStateDriver = function(f, state) if f.drivers then f.drivers[state] = nil end end
_G.RegisterAttributeDriver = RegisterStateDriver
_G.SecureHandlerWrapScript = function() end
_G.SecureHandlerSetFrameRef = function() end
_G.PowerBarColor = setmetatable({ MANA = { r = 0, g = 0, b = 1 }, RAGE = { r = 1, g = 0, b = 0 }, ENERGY = { r = 1, g = 1, b = 0 }, FOCUS = { r = 1, g = 0.5, b = 0.25 } }, { __index = function() return { r = 0, g = 0, b = 1 } end })
_G.FACTION_BAR_COLORS = setmetatable({}, { __index = function() return { r = 0.3, g = 0.7, b = 0.3 } end })
_G.AbbreviateNumbers = function(n) return n end
_G.AbbreviateLargeNumbers = function(n) return n end
_G.BreakUpLargeNumbers = function(n) return n end

-- Auras: W.auras[unit] = { { name, icon, count, dispelName, duration, expirationTime, sourceUnit, spellId, isHelpful, auraInstanceID } }
W.auras = {}
_G.C_UnitAuras = {
  GetAuraDataByIndex = function(unit, i, filter)
    local n = 0
    for _, a in ipairs(W.auras[unit] or {}) do
      local helpful = a.isHelpful ~= false
      if (filter or "HELPFUL"):find("HARMFUL") then helpful = not helpful end
      if helpful and (not (filter or ""):find("PLAYER") or a.sourceUnit == "player") then
        n = n + 1
        if n == i then return a end
      end
    end
  end,
  GetAuraDataByAuraInstanceID = function(unit, id) for _, a in ipairs(W.auras[unit] or {}) do if a.auraInstanceID == id then return a end end end,
  GetAuraSlots = function() return nil end,
  IsAuraFilteredOutByInstanceID = function() return false end,
  GetAuraDuration = function() return nil end,
  GetAuraApplicationDisplayCount = function(unit, id) local a = C_UnitAuras.GetAuraDataByAuraInstanceID(unit, id); return a and a.applications and a.applications > 1 and tostring(a.applications) or "" end,
}
_G.UnitAura = function() return nil end
_G.UnitBuff = function() return nil end
_G.UnitDebuff = function() return nil end

-- Add-ons
_G.C_AddOns = {
  GetAddOnMetadata = function(_, field) return field == "Version" and "9.9.9" or nil end,
  IsAddOnLoaded = function(name) return W.addons and W.addons[name] or false end,
  LoadAddOn = function() return true end,
  GetAddOnEnableState = function() return 0 end,
}
_G.IsAddOnLoaded = C_AddOns.IsAddOnLoaded
_G.C_Map = { GetBestMapForUnit = function() return 1440 end, GetPlayerMapPosition = function() return { x = 0.36, y = 0.49, GetXY = function(v) return v.x, v.y end } end, GetMapInfo = function() return { name = "Ashenvale", mapType = 3 } end }
_G.GetPlayerFacing = function() return 0 end

return W
