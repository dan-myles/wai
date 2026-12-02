-- The spell book and talents: Forever's PlayerSpellsFrame (Blizzard_PlayerSpells, Camelot flavour),
-- a TabSystem window holding SpellBookFrame (a paged grid) and TalentsFrame (the classic three trees
-- on the shared trait-tree frame). The book's pages, the talent backdrops and their animated art go;
-- spells sit as cropped icons in hairlines (passives in a ring) with Friz names and muted rank text,
-- trees sit on a recessed slate split by faded rules under ringed headers, talents take a border
-- that says their state and arrows that turn gold when they're met. Spell and talent buttons stay
-- Blizzard's: only their art changes, through post-hooks.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local H = ns.charSkin
local M = E.modules.skins

local key, hide, alpha, guard = K.key, K.hide, T.alpha, H.guard

-- Spell book ------------------------------------------------------------------------------------------------

local function header(item)
    if item.waiSkin then return end
    item.waiSkin = "spellheader"
    H.erase(key(item, "Backplate"))
    K.text(key(item, "Text"), "display", 15, C.gold)
    local border = key(item, "Border")
    H.erase(border)
    if border then
        local rule = H.rule(item)
        rule:SetPoint("LEFT", border, "LEFT")
        rule:SetPoint("RIGHT", border, "RIGHT")
    end
end

local function paintSpell(item)
    local info = rawget(item, "spellBookItemInfo")
    local passive = type(info) == "table" and info.isPassive and true or false
    local c = item.waiHover and C.goldSoft or rawget(item, "isUnlearned") and C.line or C.lineStrong
    item.waiSquare:SetShown(not passive)
    item.waiSquare:SetBorder(c)
    item.waiRing:SetShown(passive)
    E.paint(item.waiRing, item.waiHover and C.gold or alpha(C.goldDim, 0.9))
end

local function spell(item)
    local b = key(item, "Button")
    if not b then
        if key(item, "Text") then header(item) end
        return
    end
    if not item.waiSkin then
        item.waiSkin = "spell"
        H.erase(key(item, "Backplate"))
        for _, k in ipairs({ "Border", "BorderShadow", "TrainableShadow", "TrainableBackplate", "BorderSheen", "IconHighlight" }) do
            H.erase(key(b, k))
        end
        local icon = key(b, "Icon")
        item.waiSquare = K.border(b, K.rect(b, icon, -1, 1, 1, -1), C.lineStrong, nil, "OVERLAY")
        item.waiRing = b:CreateTexture(nil, "OVERLAY", nil, 6)
        item.waiRing:SetTexture(T.RING)
        item.waiRing:SetPoint("TOPLEFT", icon or b, "TOPLEFT", -2, 2)
        item.waiRing:SetPoint("BOTTOMRIGHT", icon or b, "BOTTOMRIGHT", 2, -2)
        K.text(key(item, "Name"), "display", 12, C.text)
        K.text(key(item, "SubName"), "regular", 11, C.muted)
        K.text(key(item, "RequiredLevel"), "regular", 10, C.goldSoft)
        b:HookScript("OnEnter", guard(function() item.waiHover = true paintSpell(item) end))
        b:HookScript("OnLeave", guard(function() item.waiHover = false paintSpell(item) end))
    end
    paintSpell(item)
end

local function spells(paged)
    if not (paged and paged.EnumerateFrames) then return end
    for _, frame in paged:EnumerateFrames() do spell(frame) end
end

local function book(b)
    if not b or b.waiSkin then return end
    b.waiSkin = "book"
    H.erase(key(b, "TopBar"))
    H.erase(key(b, "BookCornerFlipbook"))
    H.eraseAll(key(b, "minimizedArt"))
    H.eraseAll(key(b, "maximizedArt"))
    H.tabSystem(key(b, "CategoryTabSystem"))
    local paged = key(b, "PagedSpellsFrame")
    if not paged then return end
    H.pager(key(paged, "PagingControls"))
    -- Two pages side by side when maximised: a faded rule down the fold, shown with the second page.
    local views = key(paged, "ViewFrames")
    local second = views and views[2]
    if second then
        local rule = H.vrule(second)
        rule:SetPoint("TOPRIGHT", second, "TOPLEFT", -12, -8)
        rule:SetPoint("BOTTOMRIGHT", second, "BOTTOMLEFT", -12, 8)
    end
    -- Pages are filled from a pool on every flip, search and category change.
    if paged.RegisterCallback and PagedContentFrameBaseMixin and PagedContentFrameBaseMixin.Event then
        pcall(paged.RegisterCallback, paged, PagedContentFrameBaseMixin.Event.OnUpdate, guard(function() spells(paged) end), {})
    end
    b:HookScript("OnShow", guard(function() spells(paged) end))
    spells(paged)
end

-- Talents --------------------------------------------------------------------------------------------------

local STATE
local function stateColor(vs)
    STATE = STATE or (TalentButtonUtil and TalentButtonUtil.BaseVisualState) or {}
    if vs == STATE.Maxed then return C.gold end
    if vs == STATE.RefundInvalid or vs == STATE.DisplayError then return C.red end
    if vs == STATE.Gated or vs == STATE.Locked or vs == STATE.Disabled then return C.line end
    if vs == STATE.Selectable then return T.hex("4CC26A") end
    if vs == STATE.Normal then return C.goldSoft end
    return C.lineStrong
end

local function paintTalent(b, vs)
    if not b.waiBorder then return end
    if vs == nil and b.GetVisualState then
        local ok, v = pcall(b.GetVisualState, b)
        if ok then vs = v end
    end
    b.waiBorder:SetBorder(stateColor(vs))
end

local function talent(b)
    if b.waiSkin then return end
    b.waiSkin = "talent"
    for _, k in ipairs({ "Shadow", "StateBorder", "StateBorderHover", "Glow" }) do H.erase(key(b, k)) end
    local icon = key(b, "Icon")
    b.waiBorder = K.border(b, K.rect(b, icon, -1, 1, 1, -1), C.lineStrong, nil, "OVERLAY")
    if b.UpdateStateBorder then
        hooksecurefunc(b, "UpdateStateBorder", guard(function(self, vs) paintTalent(self, vs) end))
    end
    paintTalent(b)
end

-- Arrows between talents: goldSoft once the requirement is met, a quiet line until then, red on error.
local function paintEdge(e)
    local info = rawget(e, "edgeInfo")
    local line, head = key(e, "Line"), key(e, "ArrowHead")
    local atlas = line and line.GetAtlas and line:GetAtlas()
    local c = type(atlas) == "string" and atlas:find("red") and C.red
        or type(info) == "table" and info.isActive and C.goldSoft or C.lineStrong
    for _, t in ipairs({ line, head }) do
        if t then
            if t.SetDesaturated then t:SetDesaturated(true) end
            E.paint(t, c)
        end
    end
end

local function edge(e)
    if not key(e, "Line") then return end
    if not e.waiSkin then
        e.waiSkin = "edge"
        if e.UpdateState then hooksecurefunc(e, "UpdateState", guard(paintEdge)) end
    end
    paintEdge(e)
end

-- Tree headers: the tree's icon in a gold ring, its name in gold Friz, points spent beneath.
local function treeHeader(h)
    if h.waiSkin then return end
    h.waiSkin = "treeheader"
    for _, k in ipairs({ "MainRing", "TextBackground", "Divider" }) do H.erase(key(h, k)) end
    local icon = key(h, "Icon")
    if icon then
        local ring = h:CreateTexture(nil, "OVERLAY")
        ring:SetTexture(T.RING)
        ring:SetPoint("TOPLEFT", icon, "TOPLEFT", -3, 3)
        ring:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)
        E.paint(ring, C.goldSoft)
        pcall(function()
            local mask = h:CreateMaskTexture()
            mask:SetTexture(T.CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(icon)
            icon:AddMaskTexture(mask)
        end)
    end
    local name, spent = key(h, "Name"), key(h, "Text")
    K.text(name, "display", 14, C.gold)
    -- Points spent sat on the ring's art box; it reads as a muted count after the tree's name.
    K.text(spent, "display", 12, C.muted)
    if name and spent then
        spent:ClearAllPoints()
        spent:SetPoint("LEFT", name, "RIGHT", 6, 0)
    end
end

-- Faded rules between the trees, halfway between neighbouring headers (Blizzard places each header
-- at a fixed offset from BackgroundBorder's top left).
local function treeRules(t)
    local headers = rawget(t, "treeHeaders")
    local border = key(t, "BackgroundBorder")
    if type(headers) ~= "table" or not border then return end
    t.waiRules = t.waiRules or {}
    local n = 0
    for i = 1, #headers - 1 do
        local _, _, _, x1 = headers[i]:GetPoint(1)
        local _, _, _, x2 = headers[i + 1]:GetPoint(1)
        if type(x1) == "number" and type(x2) == "number" then
            n = n + 1
            local rule = t.waiRules[n] or H.vrule(t)
            t.waiRules[n] = rule
            rule:ClearAllPoints()
            rule:SetPoint("TOP", border, "TOPLEFT", (x1 + x2) / 2, -24)
            rule:SetPoint("BOTTOM", border, "BOTTOMLEFT", (x1 + x2) / 2, 24)
            rule:Show()
        end
    end
    for i = n + 1, #t.waiRules do t.waiRules[i]:Hide() end
end

local function treeHeaders(t)
    for _, h in ipairs(rawget(t, "treeHeaders") or {}) do treeHeader(h) end
    treeRules(t)
end

local function refresh(t)
    if t.EnumerateAllTalentButtons then
        for b in t:EnumerateAllTalentButtons() do talent(b) end
    end
    local pool = rawget(t, "edgePool")
    if pool and pool.EnumerateActive then
        for e in pool:EnumerateActive() do edge(e) end
    end
end

local function currency(d)
    if not d then return end
    H.erase(key(d, "Border"))
    K.text(key(d, "UnspentLabel"), "display", 10, C.goldDim)
    local amount = key(d, "CurrentAmountContainer")
    K.text(amount and key(amount, "CurrencyAmount"), "display", 22, C.gold)
end

local function talents(t)
    if not t or t.waiSkin then return end
    t.waiSkin = "talents"
    for _, k in ipairs({ "Background", "Clouds1", "Clouds2", "AirParticlesClose", "AirParticlesFar", "ActivationExpandFx",
        "BackgroundBorder", "DividerHorizontalLeft", "DividerHorizontalRight", "DividerVerticalLeft", "DividerVerticalRight" }) do
        H.erase(key(t, k))
    end
    for _, k in ipairs({ "specBackgrounds", "classActivationTextures", "Textures" }) do H.eraseAll(key(t, k)) end
    -- The trees sit on a recessed slate where the art was.
    local area = key(t, "BackgroundBorder")
    t.waiStage = K.border(t, area and K.rect(t, area, 2, -2, -2, 2), C.line, alpha(C.inset, 0.75))
    H.tabSystem(key(t, "TabSystem"))
    currency(key(t, "ClassCurrencyDisplay"))
    local spec = key(t, "ActiveSpec")
    if spec then K.text(key(spec, "ActiveLabel"), "display", 13, C.gold) end
    if t.RefreshTreeHeaders then hooksecurefunc(t, "RefreshTreeHeaders", guard(treeHeaders)) end
    treeHeaders(t)
    -- Our own owner key: the registry keeps one callback per owner, so Blizzard's are never replaced.
    if EventRegistry and EventRegistry.RegisterCallback then
        local owner = {}
        for _, event in ipairs({ "TalentFrameBase.ButtonsUpdated", "TalentFrameBase.ConfigUpdated" }) do
            pcall(EventRegistry.RegisterCallback, EventRegistry, event, guard(function() if t:IsShown() then refresh(t) end end), owner)
        end
    end
    t:HookScript("OnShow", guard(function() refresh(t) end))
    refresh(t)
end

M.add("spells", {
    label = "Spell book and talents",
    hint = "Spells as clean icon tiles with their rank, talent trees on slate with state borders",
    frames = { "PlayerSpellsFrame", "SpellBookFrame", "PlayerTalentFrame", "TalentFrame" },
    apply = function(_, f, path)
        K.frame(f)
        K.tabs(f)
        H.maxmin(key(f, "MaximizeMinimizeButton"))
        if path == "PlayerSpellsFrame" then
            H.tabSystem(key(f, "TabSystem"))
            book(key(f, "SpellBookFrame"))
            talents(key(f, "TalentsFrame"))
            K.strip(key(f, "SpecFrame"))
        end
        -- Classic-layout side tabs (SpellBookSkillLineTabN), if a client has them.
        for i = 1, 8 do
            local tab = _G["SpellBookSkillLineTab" .. i]
            if tab and not tab.waiSkin then
                tab.waiSkin = "sidebar"
                K.strip(tab)
                local icon = tab.GetNormalTexture and tab:GetNormalTexture()
                if icon and icon.SetTexCoord then
                    icon:SetAlpha(1)
                    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
                tab.waiBorder = K.border(tab, nil, C.line)
            end
        end
        K.walk(f)
    end,
})
