-- Marked for Death - Matchups.lua
-- The Matchups tab: how you do against each class, each race, and players
-- above or below your level, from the history. World PvP by default (a
-- battleground "kill" is often an assist); the scope buttons change that.
local _, ns = ...
local Data, W = ns.Data, ns.W

local Matchups = {}
ns.Matchups = Matchups

local SCOPES = { { "w", "World PvP" }, { "b", "Battlegrounds" }, { "all", "Everything" } }
local CLASS_ROWS, ROW_H = 14, 18
local pane
local scope = "w"

local function title(parent, text, x, y)
    local fs = W.label(parent, "GameFontNormalSmall", W.DIM)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    local rule = W.fill(parent, "BORDER", W.LINE)
    rule:SetPoint("TOPLEFT", x, y - 15)
    rule:SetSize(380, 1)
end

-- a line: icon, name, "kills - deaths", and a bar split green / red
local function row(parent, x, y)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(380, ROW_H)
    r:SetPoint("TOPLEFT", x, y)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(14, 14)
    r.icon:SetPoint("LEFT", 0, 0)
    r.name = W.label(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 20, 0)
    r.name:SetWidth(140)
    r.score = W.label(r, "GameFontHighlightSmall")
    r.score:SetPoint("LEFT", 164, 0)
    r.score:SetWidth(60)
    local back = W.fill(r, "BACKGROUND", { 1, 1, 1 }, 0.06)
    back:SetPoint("LEFT", 228, 0)
    back:SetSize(150, 8)
    r.won = W.fill(r, "ARTWORK", W.GREEN, 0.9)
    r.won:SetPoint("LEFT", 228, 0)
    r.won:SetHeight(8)
    r.lost = W.fill(r, "ARTWORK", W.RED, 0.9)
    r.lost:SetPoint("RIGHT", back, "RIGHT", 0, 0)
    r.lost:SetHeight(8)
    return r
end

local function fillRow(r, m, label, color, class)
    if not m then r:Hide() return end
    local tc = class and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[class]
    if tc then
        r.icon:SetTexture(W.CLASS_ICONS)
        r.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
        r.icon:Show()
    else
        r.icon:Hide()
    end
    r.name:SetText(label)
    if color then r.name:SetTextColor(color.r, color.g, color.b) else r.name:SetTextColor(1, 1, 1) end
    r.score:SetText(("|cff6be67a%d|r - |cffff5c5c%d|r"):format(m.k, m.d))
    local total = m.k + m.d
    for _, side in ipairs({ { r.won, m.k }, { r.lost, m.d } }) do
        if side[2] > 0 then
            side[1]:SetWidth(math.max(2, 150 * side[2] / total))
            side[1]:Show()
        else
            side[1]:Hide()
        end
    end
    r:Show()
end

local function className(token)
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    return (names and names[token]) or (token:sub(1, 1) .. token:sub(2):lower())
end

function Matchups:Build(frame)
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -72)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()
    pane.scopes = W.choice(pane, SCOPES, 0, 110, function(key)
        scope = key
        Matchups:Refresh()
    end)
    pane.summary = W.label(pane, "GameFontHighlight")
    pane.summary:SetPoint("TOPLEFT", 0, -34)
    pane.summary:SetPoint("RIGHT", pane, "RIGHT", 0, 0)

    title(pane, "By class (best first)", 0, -60)
    title(pane, "By level, theirs against yours", 440, -60)
    title(pane, "By the size of the fight (fights won - lost)", 440, -196)
    title(pane, "By race (most met first)", 440, -278)
    pane.classes, pane.levels, pane.odds, pane.races = {}, {}, {}, {}
    for i = 1, CLASS_ROWS do pane.classes[i] = row(pane, 0, -80 - (i - 1) * ROW_H) end
    for i = 1, 6 do pane.levels[i] = row(pane, 440, -80 - (i - 1) * ROW_H) end
    for i = 1, 3 do
        pane.odds[i] = row(pane, 440, -216 - (i - 1) * ROW_H)
        pane.races[i] = row(pane, 440, -298 - (i - 1) * ROW_H)
    end
    pane.empty = W.label(pane, "GameFontDisable")
    pane.empty:SetPoint("TOP", 0, -150)
    pane.empty:SetText("No kills or deaths recorded here yet.")
    return pane
end

function Matchups:Refresh()
    if not pane then return end
    W.setActive(pane.scopes, scope)
    local m = Data:Matchups(scope)
    if m.total == 0 then pane.empty:Show() else pane.empty:Hide() end

    local parts = {}
    if m.best then
        parts[#parts + 1] = ("Best against |cff6be67a%s|r (%d - %d)"):format(className(m.best.key), m.best.k, m.best.d)
    end
    if m.worst then
        parts[#parts + 1] = ("Worst against |cffff5c5c%s|r (%d - %d)"):format(className(m.worst.key), m.worst.k, m.worst.d)
    end
    local up, down = m.level.above, m.level.below
    if up.k + up.d > 0 then parts[#parts + 1] = ("Higher levels %d - %d"):format(up.k, up.d) end
    if down.k + down.d > 0 then parts[#parts + 1] = ("Lower levels %d - %d"):format(down.k, down.d) end
    pane.summary:SetText(table.concat(parts, "     "))

    for i, r in ipairs(pane.classes) do
        local c = m.classes[i]
        fillRow(r, c, c and className(c.key), c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.key], c and c.key)
    end
    for i, r in ipairs(pane.levels) do
        local l = m.levels[i]
        fillRow(r, l, l and l.label)
    end
    for i, r in ipairs(pane.odds) do
        local o = m.odds[i]
        fillRow(r, o, o and o.label)
    end
    for i, r in ipairs(pane.races) do
        local rc = m.races[i]
        fillRow(r, rc, rc and rc.key)
    end
end
