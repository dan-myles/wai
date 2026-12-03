-- The wishlist on screen (gear.tracker, off by default): a small slate card on the `GearWishlist`
-- mover listing what the player starred in the gear window, with where each comes from and what it
-- would gain them (blue: the level it needs). Hover for the item; click opens the gear window on it.

local _, ns = ...
local E = ns.E
local T, C = E.T, E.C
local G = ns.gear
local M = G.module
local W = G.win
local guard = ns.core.guard

local WIDTH, ROW, MAX = 240, 30, 8
local card, rows, title, more

local function draw()
    if not card then return end
    local show = M.running and M.db.tracker
    local list = show and G.wishlist() or {}
    card:SetShown(show and #list > 0)
    if not card:IsShown() then return end
    local ctx = G.context()
    local n = math.min(#list, MAX)
    for i, row in ipairs(rows) do
        local w = list[i]
        row:SetShown(i <= n and w.rec ~= nil)
        if i <= n and w.rec then
            local rec = w.rec
            local r = G.wishRating(ctx, rec)
            row.id, row.slot = rec.id, r.slot
            row.icon:SetTexture(W.icon(rec.id))
            local q = W.quality(rec.quality)
            row.border:SetBorder(T.alpha(q, 0.85))
            row.nameText:SetText(rec.name)
            row.nameText:SetTextColor(q[1], q[2], q[3])
            row.sub:SetText(G.sourceText(rec.sources[1], true))
            if r.unusable then
                row.gain:SetText("")
            elseif r.later then
                row.gain:SetText("Lv " .. r.need)
                row.gain:SetTextColor(C.rare[1], C.rare[2], C.rare[3])
            else
                local text, color = W.gainText(r)
                row.gain:SetText(text)
                row.gain:SetTextColor(color[1], color[2], color[3])
            end
        end
    end
    more:SetShown(#list > MAX)
    more:SetText(("+%d more in the gear window"):format(#list - MAX))
    title:SetText(("WISHLIST  |cff5f6672%d|r"):format(#list))
    card:SetHeight(30 + n * ROW + (#list > MAX and 18 or 0) + 6)
end
G.drawTracker = draw

function G.buildTracker()
    card = CreateFrame("Button", "WaiGearWishlist", UIParent)
    card:SetSize(WIDTH, 80)
    card:SetFrameStrata("MEDIUM")
    E.panel(card, "transparent")
    title = E.text(card, "display", 10, C.goldDim)
    title:SetPoint("TOPLEFT", 10, -10)
    local rule = T.fadedLine(card, T.alpha(C.goldDim, 0.5))
    rule:SetPoint("LEFT", title, "RIGHT", 8, 0)
    rule:SetPoint("RIGHT", -10, 0)
    rows = {}
    for i = 1, MAX do
        local row = CreateFrame("Button", nil, card)
        row:SetSize(WIDTH - 12, ROW)
        row:SetPoint("TOPLEFT", 6, -26 - (i - 1) * ROW)
        local iconFrame = CreateFrame("Frame", nil, row)
        iconFrame:SetSize(22, 22)
        iconFrame:SetPoint("LEFT", 4, 0)
        row.border = E.border(iconFrame, C.line, C.inset)
        row.icon = iconFrame:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("TOPLEFT", 1, -1)
        row.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.gain = E.text(row, "display", 11, C.uncommon)
        row.gain:SetPoint("RIGHT", -4, 0)
        row.gain:SetJustifyH("RIGHT")
        row.nameText = E.text(row, "regular", 11, C.text)
        row.nameText:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 8, 0)
        row.nameText:SetPoint("RIGHT", row.gain, "LEFT", -6, 0)
        row.sub = E.text(row, "regular", 9, C.muted)
        row.sub:SetPoint("BOTTOMLEFT", iconFrame, "BOTTOMRIGHT", 8, 0)
        row.sub:SetPoint("RIGHT", row.gain, "LEFT", -6, 0)
        row.wash = T.solid(row, "BACKGROUND", C.clear)
        row.wash:SetAllPoints()
        row:SetScript("OnEnter", function(self)
            self.wash:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 0.06)
            if self.id then W.tooltip(self, self.id) end
        end)
        row:SetScript("OnLeave", function(self)
            self.wash:SetVertexColor(0, 0, 0, 0)
            GameTooltip:Hide()
        end)
        row:SetScript("OnClick", guard(function(self)
            if self.id and W.modifiedClick(self.id) then return end
            G.open("wishlist")
        end))
        rows[i] = row
    end
    more = E.text(card, "regular", 10, C.subtle)
    more:SetPoint("BOTTOMLEFT", 12, 8)
    card:Hide()
    E.mover(card, "GearWishlist", "Wishlist", { "RIGHT", "RIGHT", -40, 60 }, { keys = { "tracker", "wishAlert" } })
    G.onChange(draw)
    draw()
end
