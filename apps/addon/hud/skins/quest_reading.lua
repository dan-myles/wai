-- Reading and signing: books, plaques and letters (ItemTextFrame), guild charters (PetitionFrame),
-- the guild registrar, and the flight master's map (TaxiFrame, or Blizzard_FlightMap's window).

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local K = ns.skinKit
local Q = ns.questSkin
local M = E.modules.skins

local guard = function(fn) return ns.core.guard(fn) end

-- Books -------------------------------------------------------------------------------------------
-- The page is a SimpleHTML: each text type (P, H1...) has its own font and colour, which Blizzard
-- sets per material (parchment, stone, marble...) before every page. Ours are set again straight
-- after each of its calls, so they're in place before the page's text is laid out.

local INK = { P = C.text, H1 = C.gold, H2 = C.gold, H3 = C.gold }
local FACE = { P = { "regular", 13 }, H1 = { "display", 17 }, H2 = { "display", 15 }, H3 = { "display", 13 } }

local function page(html)
    if not html or html.waiPage then return end
    html.waiPage = true
    local busy = false
    local function apply()
        if busy then return end
        busy = true
        for kind, c in pairs(INK) do
            -- Forever's SimpleHTML takes a Color (SetTextColor(textType, color[, a])); older ones r, g, b.
            if not (CreateColor and pcall(html.SetTextColor, html, kind, CreateColor(c[1], c[2], c[3], 1))) then
                pcall(html.SetTextColor, html, kind, c[1], c[2], c[3])
            end
        end
        for kind, f in pairs(FACE) do pcall(html.SetFontObject, html, kind, T.font(f[1], f[2])) end
        pcall(html.SetSpacing, html, "P", 3)
        for kind in pairs(FACE) do
            if kind ~= "P" then pcall(html.SetShadowOffset, html, kind, 1, -1) end
        end
        busy = false
    end
    for _, m in ipairs({ "SetTextColor", "SetFontObject", "SetFont" }) do
        if html[m] then hooksecurefunc(html, m, guard(apply)) end
    end
    apply()
    return apply
end

-- Prev / next: Blizzard's page-curl arrows become goldSoft chevrons, subtle when there's no page.
local function chevron(b, glyph)
    if not b or b.waiChevron or K.secure(b) then return end
    for _, g in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
        K.hide(b[g] and b[g](b))
    end
    local x = T.label(b, "regular", 18, C.goldSoft)
    x:SetPoint("CENTER", 0, 1)
    x:SetJustifyH("CENTER")
    x:SetText(glyph)
    b.waiChevron = x
    local function draw(hover)
        local on = not b.IsEnabled or b:IsEnabled() ~= false
        K.paint(x, not on and C.subtle or hover and C.gold or C.goldSoft)
    end
    b:HookScript("OnEnter", guard(function() draw(true) end))
    b:HookScript("OnLeave", guard(function() draw(false) end))
    b:HookScript("OnEnable", guard(function() draw(false) end))
    b:HookScript("OnDisable", guard(function() draw(false) end))
    draw(false)
end

M.add("itemtext", {
    label = "Books and letters",
    hint = "Pages in Geist on a slate card, chapter titles in gold",
    frames = { "ItemTextFrame" },
    apply = function(_, f)
        K.frame(f)
        Q.page(f)
        for _, n in ipairs({ "ItemTextMaterialTopLeft", "ItemTextMaterialTopRight", "ItemTextMaterialBotLeft",
            "ItemTextMaterialBotRight", "ItemTextFramePageBg" }) do K.hide(_G[n]) end
        for _, k in ipairs({ "MaterialTopLeft", "MaterialTopRight", "MaterialBotLeft", "MaterialBotRight", "PageBg" }) do
            K.hide(K.key(f, k))
        end
        local scroll = _G.ItemTextScrollFrame
        if scroll then
            K.strip(scroll)
            K.scroll(K.key(scroll, "ScrollBar") or _G.ItemTextScrollFrameScrollBar)
        end
        local apply = page(_G.ItemTextPageText)
        -- Some clients set the material straight on the event without the setters: ink after it too.
        if apply then f:HookScript("OnEvent", guard(apply)) end
        chevron(_G.ItemTextPrevPageButton, "‹")
        chevron(_G.ItemTextNextPageButton, "›")
        Q.body(_G.ItemTextCurrentPage, 11, C.muted)
        K.bar(_G.ItemTextStatusBar)
        K.walk(f)
    end,
})

-- Charters ----------------------------------------------------------------------------------------

local function charter(spec)
    return function(_, f)
        K.frame(f)
        Q.page(f)
        Q.each(spec.headings or {}, Q.heading, 13, C.gold)
        Q.each(spec.body or {}, Q.body, 13, C.text)
        Q.each(spec.hints or {}, Q.body, 12, C.muted)
        Q.each(spec.primary or {}, Q.primary)
        K.walk(f)
    end
end

M.add("petition", {
    label = "Charters",
    hint = "Guild and arena charters on a slate page",
    frames = { "PetitionFrame" },
    apply = charter({
        headings = { "PetitionFrameCharterTitle", "PetitionFrameMasterTitle", "PetitionFrameMemberTitle" },
        body = { "PetitionFrameCharterName", "PetitionFrameMasterName" },
        hints = { "PetitionFrameInstructions" },
        primary = { "PetitionFrameSignButton", "PetitionFrameRequestButton" },
    }),
})

M.add("registrar", {
    label = "Guild registrar",
    frames = { "GuildRegistrarFrame" },
    apply = charter({
        headings = { "AvailableServicesText" },
        body = { "GuildRegistrarText", "GuildRegistrarPurchaseText" },
        primary = { "GuildRegistrarFramePurchaseButton" },
    }),
})

-- Flight map ----------------------------------------------------------------------------------------
-- The map art is content: only the window's chrome goes (strip = false), and a hairline frames it.

M.add("taxi", {
    label = "Flight master",
    hint = "The flight map in the wai window frame",
    frames = { "TaxiFrame", "FlightMapFrame" },
    apply = function(_, f, path)
        if path == "FlightMapFrame" then
            -- A map canvas: its BorderFrame is the whole of its chrome.
            local border = K.key(f, "BorderFrame")
            if border then K.frame(border, { fill = false }) end
            return
        end
        K.frame(f, { strip = false })
        for _, k in ipairs({ "TopLeftCorner", "TopRightCorner", "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
            "BotLeftCorner", "BotRightCorner", "TitleBg", "Border" }) do K.hide(K.part(f, k)) end
        local map = K.key(f, "TaxiMap") or _G.TaxiMap
        if map then f.waiMapEdge = K.border(f, map, C.line, nil, "OVERLAY") end
        K.walk(f)
    end,
})
