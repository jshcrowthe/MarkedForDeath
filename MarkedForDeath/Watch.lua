-- Marked for Death - Watch.lua
-- The Watching view (Enemies > Watching): my own watch list, the players I
-- want to be alerted about who have not killed me (yet). Just mine: never
-- sent anywhere, never runs out. The entries are kept by Bounty.lua (kind
-- "w"); a player can be on it and on Killed me / My kills at once. The name
-- box at the bottom is the window's (UI.lua), with its Watch button.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Watch = {}
ns.Watch = Watch

local W
local ROWS, ROW_H, TOP = 13, 24, 50
local COLS = {
    { key = "n", title = "Name", x = 4, w = 190 },
    { key = "lv", title = "Lvl", x = 198, w = 40 },
    { key = "what", title = "Race and class", x = 242, w = 170 },
    { key = "since", title = "Watching since", x = 416, w = 110 },
    { key = "seen", title = "Last seen", x = 530, w = 90 },
    { key = "where", title = "Where", x = 624, w = 190 },
}
local pane
local offset, rows, current = 0, {}, {}

local function className(token)
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    return token and ((names and names[token]) or (token:sub(1, 1) .. token:sub(2):lower())) or nil
end

-- what the cells of a row say (also for the tests). What the game showed of
-- them: from the last sighting, or from the list when they are on it.
function Watch.Cells(w, now)
    now = now or time()
    local e = Data:Get(w.n)
    local class, level, race = w.c or (e and e.class), w.lv or (e and e.level), w.rc or (e and e.race)
    -- (mine, or the guild's if newer: "Tarren Mill (Xeph)")
    local seen, where = ns.Sightings.Newest(w.n, w.ls or (e and e.lastSeen), w.lz or (e and e.seenZone), now)
    local what = {}
    if race then what[#what + 1] = race end
    if class then what[#what + 1] = className(class) end
    return {
        n = w.n, lv = level and tostring(level) or "?", what = table.concat(what, " "),
        since = U.Ago(w.t, now) .. " ago",
        seen = seen and (U.Ago(seen, now) == "now" and "just now" or (U.Ago(seen, now) .. " ago")) or "not yet",
        where = where or "",
        class = class,
    }
end

local function buildRow(i)
    local row = CreateFrame("Button", nil, pane)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, -TOP - (i - 1) * ROW_H)
    if i % 2 == 0 then
        local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
        stripe:SetAllPoints()
    end
    row.f = {}
    for _, col in ipairs(COLS) do
        local fs = W.label(row, "GameFontHighlightSmall")
        fs:SetPoint("LEFT", col.x, 0)
        fs:SetWidth(col.w)
        row.f[col.key] = fs
    end
    local del = CreateFrame("Button", nil, row)
    del:SetSize(18, 18)
    del:SetPoint("RIGHT", -6, 0)
    del.label = W.label(del, "GameFontNormal", W.DIM)
    del.label:SetPoint("CENTER", 0, 1)
    del.label:SetText("x")
    del.hover = function(on)
        if on then del.label:SetTextColor(1, 0.3, 0.3) else del.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
    end
    del:SetScript("OnClick", function()
        if row.entry and ns.Bounty:Remove(row.entry.id) then
            ns.Alert:Forget(U.Key(row.entry.n))
            ns.Alert:Refresh()
        end
    end)
    W.tip(del, "Stop watching", "No more alerts for this player (unless they kill you).")
    row:SetScript("OnEnter", function(self)
        local w = self.entry
        if not w then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(w.n)
        GameTooltip:AddLine("On your watch list: you are alerted when they are in sight. Only you: nothing is sent to friends or guild.", 0.8, 0.8, 0.8, true)
        local e = Data:Get(w.n)
        if e and (e.kills > 0 or e.deaths > 0) then
            GameTooltip:AddLine(("Killed you %d, you killed them %d (Killed me / My kills)"):format(e.deaths, e.kills), 1, 0.82, 0.1)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

function Watch:Build(frame)
    W = ns.W
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()
    local head = CreateFrame("Frame", nil, pane)
    head:SetSize(W.WIDTH - 24, 20)
    head:SetPoint("TOPLEFT", 0, -TOP + 24)
    local rule = W.fill(head, "BORDER", W.LINE)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    for _, col in ipairs(COLS) do
        local h = W.label(head, "GameFontNormalSmall", W.DIM)
        h:SetPoint("LEFT", head, "LEFT", col.x, 0)
        h:SetText(col.title)
    end
    for i = 1, ROWS do rows[i] = buildRow(i) end
    pane.note = W.label(pane, "GameFontDisable")
    pane.note:SetPoint("TOP", 0, -TOP - 3 * ROW_H)
    pane.note:SetJustifyH("CENTER")
    pane.note:SetText("Nobody on your watch list.\nType a name below (or target someone) and press Watch: you are alerted\nwhen they are in sight, like someone who killed you. Only you see it.")
    return pane
end

function Watch:Scroll(delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #current - ROWS)))
    self:Refresh()
end

function Watch:Refresh()
    if not pane or not pane:IsShown() then return end
    current = ns.Bounty:List("w")
    -- seen most recently first, then by name
    table.sort(current, function(a, b)
        if (a.ls or 0) ~= (b.ls or 0) then return (a.ls or 0) > (b.ls or 0) end
        return a.n < b.n
    end)
    offset = math.max(0, math.min(offset, math.max(0, #current - ROWS)))
    local now = time()
    for i, row in ipairs(rows) do
        local w = current[offset + i]
        row.entry = w
        if w then
            local cells = Watch.Cells(w, now)
            for key, fs in pairs(row.f) do fs:SetText(cells[key]) end
            local c = cells.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cells.class]
            if c then row.f.n:SetTextColor(c.r, c.g, c.b) else row.f.n:SetTextColor(1, 1, 1) end
            if w.ls then row.f.seen:SetTextColor(1, 1, 1) else row.f.seen:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
            row:Show()
        else
            row:Hide()
        end
    end
    if #current == 0 then pane.note:Show() else pane.note:Hide() end
end
