-- The loot feed: what the player loots rises on screen like combat text, but calm. Each line is
-- "+ [icon] Item Name ×N" in the item's quality colour (money as coins, quest items marked, the gear
-- part's upgrade mark on gear that beats what's worn); it slides in, stacks over older lines, then
-- floats up and fades. Loot of the same thing while its line is up adds to that line.
--
-- Sources are the client's own loot messages (CHAT_MSG_LOOT / MONEY / CURRENCY), matched against
-- the global format strings for the player's own loot (LOOT_ITEM_SELF and friends), so other
-- people's loot never shows; group roll results (who won, with what) come from the same messages.
-- Nothing here reads chat the player types, and nothing leaves the game. A message that arrives as
-- a secret value is skipped (it can't be matched).
--
-- The holder (the "LootFeed" mover) sits right of the cluster, above the player's portrait, clear of
-- the damage meter and minimap (bottom right) and the chat (bottom left). The loot prompt (loot.lua)
-- sits on top of it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local M = E.modules.misc
local CL = E.cluster

local WIDTH, LINE, GAP, ICON = 300, 24, 4, 20
local ENTER, LEAVE, RISE, SLIDE = 0.28, 0.7, 18, 16
local MAXNAME = 180
local QUEST = T.hex("FFFF00")

local holder, driver
-- Room kept at the bottom for the loot prompt (loot.lua); lines rise above it.
local base, baseTarget = 0, 0
local lines, pool = {}, {}
-- Rolls in flight, by item link: the best roll seen so far, the items the player rolled on (not
-- passed), and the roll text of the player's own wins until the item lands.
local won, best = {}, {}
M.mine = {}

-- Format strings ---------------------------------------------------------------------------------
-- A global format string ("You receive loot: %sx%d.") as an anchored Lua pattern, with the order
-- its arguments come in (some locales use "%2$s"), so captures come back in argument order.
-- Forever's roll strings (the retail engine's) start with a loot history link,
-- "|HlootHistory:%d|h[Loot]|h: %s won: %s": that prefix is dropped from the format and the message
-- alike, so the captures are only the parts that mean something (who, the roll, the item).
local HISTORY = "^|HlootHistory:%%[%d%$]*d|h.-|h:%s*"
local HISTORY_MSG = "^|HlootHistory:%d+|h.-|h:%s*"

local compiled = {}
local function compile(fmt)
    local out, order, auto, i = { "^" }, {}, 0, 1
    while i <= #fmt do
        local _, b, n, kind = fmt:find("^%%(%d)%$([sd])", i)
        if not b then
            _, b, kind = fmt:find("^%%([sd])", i)
            if b then auto = auto + 1 end
            n = auto
        end
        if b then
            out[#out + 1] = kind == "d" and "(%-?%d+)" or "(.-)"
            order[#order + 1] = tonumber(n)
            i = b + 1
        elseif fmt:sub(i, i + 1) == "%%" then
            out[#out + 1] = "%%"
            i = i + 2
        else
            local c = fmt:sub(i, i)
            out[#out + 1] = c:find("[%^%$%(%)%.%[%]%*%+%-%?%%]") and "%" .. c or c
            i = i + 1
        end
    end
    out[#out + 1] = "$"
    -- Positions left after the prefix went ("%2$s", "%3$s") count from 1 again.
    local sorted = {}
    for j, pos in ipairs(order) do sorted[j] = pos end
    table.sort(sorted)
    local rank = {}
    for j, pos in ipairs(sorted) do rank[pos] = j end
    for j, pos in ipairs(order) do order[j] = rank[pos] end
    return { pattern = table.concat(out), order = order }
end

-- Matches `msg` against the global format string called `name`; returns its arguments in order.
function M.parse(name, msg)
    local fmt = _G[name]
    if type(fmt) ~= "string" or type(msg) ~= "string" then return nil end
    compiled[fmt] = compiled[fmt] or compile((fmt:gsub(HISTORY, "")))
    local c = compiled[fmt]
    local caps = { (msg:gsub(HISTORY_MSG, "")):match(c.pattern) }
    if caps[1] == nil then return nil end
    local args = {}
    for j, pos in ipairs(c.order) do args[pos] = caps[j] end
    return unpack(args, 1, #c.order)
end

-- Loot messages arrive as plain strings; a secret one can't be matched or shown, so it's dropped.
local function plain(msg)
    if type(msg) ~= "string" then return nil end
    if issecretvalue and issecretvalue(msg) then return nil end
    return msg
end

-- Items --------------------------------------------------------------------------------------------

local function call(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k, l = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k, l end
end

local quality = M.quality

-- What the feed shows for an item link: name, icon, quality, quest item.
local function item(link)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, _, q = call(info, link)
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, _, icon, class = call(instant, link)
    if type(q) ~= "number" and C_Item and C_Item.GetItemQualityByID then q = call(C_Item.GetItemQualityByID, link) end
    local questClass = Enum and Enum.ItemClass and Enum.ItemClass.Questitem or 12
    return {
        name = name or link:match("%[(.-)%]") or link,
        icon = icon or call(GetItemIcon, link) or 134400,
        quality = type(q) == "number" and q or 1,
        quest = class == questClass,
    }
end

local function currency(link)
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfoFromLink and call(C_CurrencyInfo.GetCurrencyInfoFromLink, link)
    return {
        name = (info and info.name) or link:match("%[(.-)%]") or link,
        icon = (info and info.iconFileID) or 134400,
        quality = (info and info.quality) or 1,
    }
end

-- Money ---------------------------------------------------------------------------------------------

local COINS = {
    { "GOLD_AMOUNT", 10000, "Interface\\MoneyFrame\\UI-GoldIcon" },
    { "SILVER_AMOUNT", 100, "Interface\\MoneyFrame\\UI-SilverIcon" },
    { "COPPER_AMOUNT", 1, "Interface\\MoneyFrame\\UI-CopperIcon" },
}

-- Copper in a money string ("1 Gold, 23 Silver, 4 Copper"), read with the client's own words.
local function copper(text)
    local total = 0
    for _, c in ipairs(COINS) do
        local fmt = _G[c[1]]
        if type(fmt) == "string" then
            local n = text:match((fmt:gsub("([%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%d", "(%%d+)")))
            if n then total = total + tonumber(n) * c[2] end
        end
    end
    return total
end

-- "1 [g] 23 [s] 4 [c]" with Blizzard's coin glyphs inline.
function M.money(amount)
    local parts = {}
    local left = amount
    for _, c in ipairs(COINS) do
        local n = math.floor(left / c[2])
        left = left - n * c[2]
        if n > 0 or (c[2] == 1 and #parts == 0) then parts[#parts + 1] = ("%d|T%s:12:12:2:0|t"):format(n, c[3]) end
    end
    return table.concat(parts, "  ")
end

local function coinIcon(amount)
    if amount >= 10000 then return "Interface\\Icons\\INV_Misc_Coin_01" end
    if amount >= 100 then return "Interface\\Icons\\INV_Misc_Coin_03" end
    return "Interface\\Icons\\INV_Misc_Coin_05"
end

-- Lines ----------------------------------------------------------------------------------------------

local function build()
    local l = CreateFrame("Frame", nil, holder)
    l:SetSize(WIDTH, LINE)
    l:EnableMouse(false)
    -- A soft dark wash from the left so the text reads over any ground; no box.
    l.wash = l:CreateTexture(nil, "BACKGROUND")
    l.wash:SetTexture(T.SOLID)
    l.wash:SetPoint("TOPLEFT", 0, -2)
    l.wash:SetPoint("BOTTOMLEFT", 0, 2)
    l.wash:SetWidth(WIDTH * 0.8)
    T.gradient(l.wash, "HORIZONTAL", { 0, 0, 0, 0.34 }, { 0, 0, 0, 0 })
    l.accent = T.solid(l, "ARTWORK", C.goldSoft)
    l.accent:SetWidth(2)
    l.accent:SetPoint("TOPLEFT", 0, -3)
    l.accent:SetPoint("BOTTOMLEFT", 0, 3)
    l.plus = E.text(l, "display", 14, C.goldSoft)
    l.plus:SetPoint("LEFT", 8, 1)
    l.plus:SetText("+")
    l.glyph = l:CreateTexture(nil, "ARTWORK")
    l.glyph:SetSize(13, 13)
    l.glyph:SetPoint("CENTER", l.plus, "CENTER", 0, -1)
    l.icon = E.icon(l, ICON)
    l.icon:SetPoint("LEFT", 22, 0)
    l.icon.timer:Hide()
    l.title = E.text(l, "display", 13, C.text)
    l.title:SetPoint("LEFT", l.icon, "RIGHT", 7, 0)
    l.title:SetJustifyH("LEFT")
    l.count = E.text(l, "display", 12, C.muted)
    l.count:SetPoint("LEFT", l.title, "RIGHT", 4, 0)
    l.detail = E.text(l, "regular", 11, C.muted)
    l.detail:SetPoint("LEFT", l.count, "RIGHT", 7, 0)
    l.markHost = CreateFrame("Frame", nil, l)
    l.markHost:SetSize(60, LINE)
    l.markHost:SetPoint("LEFT", l.detail, "RIGHT", 2, 0)
    l.mark = ns.gear.mark(l.markHost, { point = "LEFT", size = 10, text = 11 })
    return l
end

local function sizeName(l, text)
    l.title:SetWidth(0)
    l.title:SetText(text)
    local w = l.title:GetStringWidth() or 0
    if w > MAXNAME then l.title:SetWidth(MAXNAME) end
end

local function paintCount(l)
    if l.what == "money" then
        l.title:SetText(M.money(l.amount))
        l.icon.icon:SetTexture(coinIcon(l.amount))
        l.count:SetText("")
        return
    end
    l.count:SetText((l.amount or 1) > 1 and ("×" .. l.amount) or "")
end

-- Fills a line. d: { kind = "item"|"currency"|"money"|"roll", key, name, icon, quality, amount,
-- quest, link, detail, detailColor }
local function fill(l, d)
    l.what, l.key, l.amount = d.kind, d.key, d.amount or 1
    local c = d.kind == "money" and C.text or quality(d.quality)
    local roll = d.kind == "roll"
    l.plus:SetShown(not roll)
    l.glyph:SetShown(roll)
    if roll then
        l.glyph:SetTexture(M.glyphs.need)
        l.glyph:SetVertexColor(C.goldSoft[1], C.goldSoft[2], C.goldSoft[3], 0.9)
    end
    -- The quality line only for green and up; common and money stay plain.
    l.accent:SetVertexColor(c[1], c[2], c[3], d.kind ~= "money" and (d.quality or 1) > 1 and 0.9 or 0)
    l.icon.icon:SetTexture(d.icon)
    l.icon:SetBorderColor(d.kind ~= "money" and (d.quality or 1) > 1 and c or C.line)
    l.title:SetTextColor(c[1], c[2], c[3])
    if d.kind == "money" then l.title:SetWidth(0) else sizeName(l, d.name) end
    paintCount(l)
    local dc = d.detailColor or (d.quest and QUEST) or C.muted
    l.detail:SetTextColor(dc[1], dc[2], dc[3])
    l.detail:SetText(d.detail or (d.quest and "Quest item") or "")
    ns.gear.show(l.mark, d.kind == "item" and ns.gear.on("loot") and ns.gear.plain(d.link) or nil, { later = true })
end

local function release(l)
    l:Hide()
    l.key = nil
    pool[#pool + 1] = l
end

-- Where each live line goes: the newest at the bottom, older ones stacked over it.
local function restack()
    local n = 0
    for i = #lines, 1, -1 do
        local l = lines[i]
        if not l.leaving then
            l.ty = n * (LINE + GAP)
            n = n + 1
        end
    end
end

local function ease(t) return 1 - (1 - t) ^ 3 end

local function step(_, dt)
    local hold = (M.db and M.db.feedTime) or 5
    base = base + (baseTarget - base) * math.min(1, dt * 12)
    if math.abs(baseTarget - base) < 0.5 then base = baseTarget end
    local i = 1
    while i <= #lines do
        local l = lines[i]
        l.age = l.age + dt
        if not l.leaving and l.age >= ENTER + hold then
            l.leaving = 0
            restack()
        end
        l.y = l.y + (l.ty - l.y) * math.min(1, dt * 10)
        local x, a, rise = 0, 1, 0
        if l.age < ENTER then
            local e = ease(l.age / ENTER)
            x, a = -SLIDE * (1 - e), e
        end
        if l.leaving then
            l.leaving = l.leaving + dt
            local t = math.min(1, l.leaving / LEAVE)
            a, rise = 1 - t, RISE * ease(t)
        end
        if l.flash then
            l.flash = l.flash - dt
            local f = math.max(0, l.flash / 0.4)
            local c = C.gold
            l.count:SetTextColor(C.muted[1] + (c[1] - C.muted[1]) * f, C.muted[2] + (c[2] - C.muted[2]) * f, C.muted[3] + (c[3] - C.muted[3]) * f)
            if f <= 0 then l.flash = nil end
        end
        l:ClearAllPoints()
        l:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", x, base + l.y + rise)
        l:SetAlpha(a)
        if l.leaving and l.leaving >= LEAVE then
            table.remove(lines, i)
            release(l)
        else
            i = i + 1
        end
    end
    if #lines == 0 and base == baseTarget then driver:Hide() end
end

-- The loot prompt's height (0 when it's closed): the lines make room for it.
function M.feedRoom(h)
    baseTarget = h > 0 and h + 8 or 0
    if not driver then return end
    if #lines == 0 then base = baseTarget else driver:Show() end
end

-- Adds to a live line with the same key, else starts a new one.
function M.feed(d)
    if not (holder and M.db and M.db.feed) then return end
    if d.key then
        for _, l in ipairs(lines) do
            if l.key == d.key and not l.leaving then
                l.amount = l.amount + (d.amount or 1)
                if d.detail then
                    l.detail:SetText(d.detail)
                    local dc = d.detailColor or C.muted
                    l.detail:SetTextColor(dc[1], dc[2], dc[3])
                end
                paintCount(l)
                l.age = math.min(l.age, ENTER)
                l.flash = 0.4
                return l
            end
        end
    end
    local l = table.remove(pool) or build()
    fill(l, d)
    l.age, l.y, l.leaving, l.flash = 0, 0, nil, nil
    l.ty = 0
    lines[#lines + 1] = l
    -- Too many: the oldest leave now.
    local live = 0
    for k = #lines, 1, -1 do
        if not lines[k].leaving then
            live = live + 1
            if live > (M.db.feedLines or 6) then lines[k].leaving = 0 end
        end
    end
    restack()
    l.y = 0
    l:SetAlpha(0)
    l:Show()
    driver:Show()
    return l
end

-- Messages ------------------------------------------------------------------------------------------

local ITEMS = { "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF" }
local ROLLED = { { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "Need" }, { "LOOT_ROLL_ROLLED_NEED", "Need" },
    { "LOOT_ROLL_ROLLED_GREED", "Greed" }, { "LOOT_ROLL_ROLLED_DE", "Disenchant" } }

local function rollText(link)
    local b = best[link]
    if not b then return nil end
    return b.kind .. " " .. b.roll
end

local function onItem(link, count)
    local info = item(link)
    if not info.quest and info.quality < ((M.db and M.db.feedQuality) or 0) then return end
    local detail = won[link] and ("Won · " .. won[link]) or nil
    won[link] = nil
    M.feed({ kind = "item", key = "item:" .. link, link = link, name = info.name, icon = info.icon, quality = info.quality,
        quest = info.quest, amount = count, detail = detail, detailColor = detail and C.goldSoft or nil })
end

local function linked(link)
    return type(link) == "string" and link:find("|H", 1, true) ~= nil
end

-- The player's own picks: what they rolled on (so they hear who beat them) and what they passed.
local PICKS = { { "LOOT_ROLL_NEED_SELF", true }, { "LOOT_ROLL_GREED_SELF", true }, { "LOOT_ROLL_DISENCHANT_SELF", true },
    { "LOOT_ROLL_PASSED_SELF", false } }

-- Roll messages. Only the player's own outcome reaches the feed: their win marks the item when it
-- lands, a loss shows only for an item they rolled on. Everyone else's results are opt-in
-- (feedRolls, "Group roll results").
local function onRoll(msg)
    for _, p in ipairs(PICKS) do
        local link = M.parse(p[1], msg)
        if linked(link) then
            M.mine[link] = p[2] or nil
            return true
        end
    end
    for _, r in ipairs(ROLLED) do
        local roll, link, who = M.parse(r[1], msg)
        if roll and linked(link) and tonumber(roll) then
            local b = best[link]
            if not b or tonumber(roll) > b.n then best[link] = { n = tonumber(roll), roll = roll, kind = r[2], who = who } end
            return true
        end
    end
    local link = M.parse("LOOT_ROLL_YOU_WON", msg)
    if linked(link) then
        won[link] = rollText(link) or "roll"
        best[link], M.mine[link] = nil, nil
        return true
    end
    local who
    who, link = M.parse("LOOT_ROLL_WON", msg)
    if who and linked(link) then
        local roll = rollText(link)
        local lost = M.mine[link]
        best[link], M.mine[link] = nil, nil
        if not (lost or M.db.feedRolls) then return true end
        local info = item(link)
        local detail = who .. (roll and (" · " .. roll) or "")
        M.feed({ kind = "roll", link = link, name = info.name, icon = info.icon, quality = info.quality,
            detail = lost and ("Lost to " .. detail) or detail, detailColor = lost and C.muted or C.text })
        return true
    end
    link = M.parse("LOOT_ROLL_ALL_PASSED", msg)
    if linked(link) then
        best[link], M.mine[link] = nil, nil
        if not M.db.feedRolls then return true end
        local info = item(link)
        M.feed({ kind = "roll", link = link, name = info.name, icon = info.icon, quality = info.quality, detail = "Everyone passed" })
        return true
    end
end

local function onLoot(_, msg)
    msg = plain(msg)
    if not msg then return end
    for _, name in ipairs(ITEMS) do
        local link, count = M.parse(name, msg)
        if link then return onItem(link, tonumber(count) or 1) end
    end
    onRoll(msg)
end

local function onMoney(_, msg)
    msg = plain(msg)
    if not (msg and M.db.feedMoney) then return end
    local text = M.parse("YOU_LOOT_MONEY", msg) or M.parse("LOOT_MONEY_SPLIT", msg) or M.parse("LOOT_MONEY_SPLIT_GUILD", msg)
    if not text then return end
    local amount = copper(text)
    if amount <= 0 then return end
    M.feed({ kind = "money", key = "money", amount = amount })
end

local function onCurrency(_, msg)
    msg = plain(msg)
    if not msg then return end
    local link, count = M.parse("CURRENCY_GAINED_MULTIPLE", msg)
    if not link then link = M.parse("CURRENCY_GAINED", msg) end
    if not link then return end
    local info = currency(link)
    M.feed({ kind = "currency", key = "currency:" .. link, name = info.name, icon = info.icon, quality = info.quality, amount = tonumber(count) or 1 })
end

M.part("feed", function()
    holder = CreateFrame("Frame", "WaiLootFeed", UIParent)
    holder:SetSize(WIDTH, 6 * (LINE + GAP) - GAP)
    holder:EnableMouse(false)
    -- Short screens have no room between the cluster and the minimap: it goes left of the minimap's
    -- column, over the debuffs.
    local home = E.compact and { "BOTTOMRIGHT", "BOTTOMRIGHT", -(CL.map + 68), CL.cast } or { "BOTTOMLEFT", "BOTTOM", CL.outer + 50, CL.auras + 20 }
    E.mover(holder, "LootFeed", "Loot feed", home,
        { keys = { "feed", "feedTime", "feedLines", "feedQuality", "feedMoney", "feedRolls", "loot" } })
    driver = CreateFrame("Frame", nil, holder)
    driver:SetScript("OnUpdate", ns.core.guard(step))
    driver:Hide()
    E.on("CHAT_MSG_LOOT", onLoot)
    E.on("CHAT_MSG_MONEY", onMoney)
    E.on("CHAT_MSG_CURRENCY", onCurrency)
    -- Roll bookkeeping only lives for the rolls in flight.
    E.on("CANCEL_ALL_LOOT_ROLLS", function()
        wipe(best)
        wipe(M.mine)
    end)
    M.feedHolder = holder
end, function()
    if not holder then return end
    if not M.db.feed then
        for i = #lines, 1, -1 do release(lines[i]); lines[i] = nil end
        driver:Hide()
    end
end)

M.feedRows = lines
