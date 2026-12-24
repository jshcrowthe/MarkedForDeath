-- Marked for Death - History.lua
-- The History tab: every kill and death, newest first, with a chart of kills
-- and deaths over time above it.
--   range    how far back the chart and the list go
--   type     kills, deaths or both (the list only: the chart always shows both)
--   search   part of a player's name or of a zone; narrows chart and list
--   a click on a chart column narrows the list to that span of time
--   Earlier / Later page the chart (and the list with it) back through time, one
--   range at a time: 12 weeks of weekly columns, week by week, back to the first kill
local _, ns = ...
local U, Data, W = ns.U, ns.Data, ns.W

local History = {}
ns.History = History

local DAY = 86400
local HROWS, ROW_H = 8, 22
local CHART_H, MAX_BARS = 84, 30
-- key, button text, number of columns, days per column (nil: fitted to the data)
-- (12 weeks: calendar weeks, Monday to Sunday)
local RANGES = {
    { "7d", "7 days", 7, 1 }, { "30d", "30 days", 30, 1 }, { "12w", "12 weeks", 12, 7, weeks = true },
    { "1y", "1 year", 12, 30 }, { "all", "All time" },
}
local KINDS = { { "all", "All" }, { "k", "Kills" }, { "d", "Deaths" } }
local HOW = {
    honor = "honor kill", blow = "killing blow", target = "had you targeted",
    recap = "death recap", mytarget = "your target",
    crowd = "several on you", unseen = "nobody seen",
}
local COLS = {
    { key = "when", title = "When", x = 8, w = 112 },
    { key = "what", title = "", x = 124, w = 56 },
    { key = "name", title = "Player", x = 206, w = 190 },
    { key = "level", title = "Lvl", x = 400, w = 30 },
    { key = "odds", title = "Fight", x = 434, w = 44 },
    { key = "zone", title = "Where", x = 482, w = 300 },
}

local pane, rows, bars = nil, {}, {}
local range, kindFilter, search, drill, offset = "30d", "all", "", nil, 0
local page = 0 -- how many ranges back the chart shows (0: up to today)
local group      -- a Data:Groups() group: only its deaths / kills are shown
local rangeBefore -- the range in use before a single player was focused: restored on the way back
local shown = {} -- the rows as filtered now
local opened = {} -- id of a death / fight -> true while its entries are shown

-- The list as rows: a death pinned on several players, or a fight with several
-- kills, is one row that opens to show its entries ({ ev =, inside = true });
-- everything else is { ev = }. A group row is
--   { inst =, evs = all of its entries, main = how many of them are in the list }
-- with the entries that are in the list first: narrowed to one player, that
-- player leads the row and the others in the group follow.
function History.Rows(list)
    local G, out, done, listed = Data:Groups(), {}, {}, {}
    for _, ev in ipairs(list) do listed[ev] = true end
    for _, ev in ipairs(list) do
        local inst = G.inst[ev]
        if inst then
            if not done[inst] then
                done[inst] = true
                local evs, main = {}, 0
                for _, other in ipairs(inst.events) do
                    if listed[other] then evs[#evs + 1] = other end
                end
                main = #evs
                for _, other in ipairs(inst.events) do
                    if not listed[other] then evs[#evs + 1] = other end
                end
                out[#out + 1] = { inst = inst, evs = evs, main = main }
                if opened[inst.id] then
                    for _, other in ipairs(evs) do out[#out + 1] = { ev = other, inside = true } end
                end
            end
        else
            out[#out + 1] = { ev = ev }
        end
    end
    return out
end
function History.Open(inst, on) opened[inst.id] = on or nil end

-- midnight, `days` days after the day `now` is in (by the calendar: a day
-- with a clock change is 23 or 25 hours, and the edges stay on midnight)
local function midnight(now, days)
    local d = date("*t", now)
    return time({ year = d.year, month = d.month, day = d.day + days, hour = 0, min = 0, sec = 0 })
end
-- how many days after `now`'s day the week after it starts (Monday)
local function toNextWeek(now)
    local back = (date("*t", now).wday + 5) % 7 -- days since Monday (wday: 1 is Sunday)
    return 7 - back
end
-- the start of the day after `now`: where the chart ends
local function tomorrow(now) return midnight(now, 1) end
-- the start of the week after the one `now` is in (Monday, midnight)
local function nextWeek(now) return midnight(now, toNextWeek(now)) end
History.NextWeek = nextWeek

-- Where the chosen range starts and how it is cut into columns: from, column
-- width in days (as seconds), number of columns, and the columns' edges (n + 1
-- times, each a midnight). back: how many ranges back (Earlier), 0 for the one
-- up to today.
local function edges(now, stopDay, per, n)
    local out = {}
    for i = 0, n do out[i + 1] = midnight(now, stopDay - (n - i) * per) end
    return out[1], per * DAY, n, out
end
function History.Span(key, now, first, back)
    back = back or 0
    for _, r in ipairs(RANGES) do
        if r[1] == key and r[3] then
            local stopDay = (r.weeks and toNextWeek(now) or 1) - back * r[3] * r[4]
            return edges(now, stopDay, r[4], r[3])
        end
    end
    -- all time: whole days per column, as few columns as cover it, at most MAX_BARS;
    -- over two months, whole weeks (Monday to Sunday). (+1: a clock change in
    -- between makes the count an hour short of whole days)
    local days = math.max(1, math.ceil((tomorrow(now) - (first or now) + 3600) / DAY))
    if days > 60 then
        local stopDay = toNextWeek(now)
        days = math.ceil((nextWeek(now) - (first or now) + 3600) / DAY)
        local per = 7 * math.ceil(days / (7 * MAX_BARS))
        return edges(now, stopDay, per, math.ceil(days / per))
    end
    local per = math.ceil(days / MAX_BARS)
    return edges(now, 1, per, math.max(7, math.ceil(days / per)))
end

local function span(b)
    if b.to - b.from <= DAY + 3600 then return date("%a %b %d", b.from) end
    local weekly = b.to - b.from <= 7 * DAY + 3600 and b.to - b.from >= 7 * DAY - 3600
    return (weekly and "Week of " or "") .. date("%b %d", b.from) .. " - " .. date("%b %d", b.to - 1)
end

local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- what one chart column covers, as in "most kills in a day"
local function unit(c)
    local days = math.floor((c.to - c.from) / DAY + 0.5)
    if days <= 1 then return "a day" end
    if days == 7 then return "a week" end
    if days >= 28 and days <= 31 then return "a month" end
    return days .. " days"
end

-- The totals line and the chart's scale, from its columns:
--   period  what the totals are for: "Past 30 days", "All time", the dates of
--           an earlier range, or the one column picked
--   kills, deaths  in that period
--   most    { kills =, deaths = } the most in one column, and unit, what one covers
function History.Summary(cols, key, back, picked)
    local out = { kills = 0, deaths = 0, most = { kills = 0, deaths = 0 }, unit = cols[1] and unit(cols[1]) or "a day" }
    for _, c in ipairs(cols) do
        if not picked or picked.from == c.from then
            out.kills, out.deaths = out.kills + c.kills, out.deaths + c.deaths
        end
        out.most.kills, out.most.deaths = math.max(out.most.kills, c.kills), math.max(out.most.deaths, c.deaths)
    end
    if picked then
        out.period = span(picked)
    elseif key == "all" then
        out.period = "All time"
    elseif (back or 0) > 0 and cols[1] then
        out.period = date("%b %d, %Y", cols[1].from) .. " - " .. date("%b %d, %Y", cols[#cols].to - 1)
    else
        for _, r in ipairs(RANGES) do
            if r[1] == key then out.period = "Past " .. (key == "1y" and "year" or r[2]) end
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function setActive(buttons, key)
    for k, b in pairs(buttons) do
        local on = k == key
        if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
        if on then b.under:Show() else b.under:Hide() end
    end
end

local function choice(parent, list, x, w, pick)
    local buttons = {}
    for i, c in ipairs(list) do
        local b = W.button(parent, c[2], w, 22)
        -- the sub menu sits close under the tabs; what it filters starts lower
        b:SetPoint("TOPLEFT", x + (i - 1) * (w + 4), 8)
        b.under = W.fill(b, "ARTWORK", W.ACCENT)
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        b:SetScript("OnClick", function() pick(c[1]) end)
        buttons[c[1]] = b
    end
    return buttons
end

local function buildRow(i)
    local row = CreateFrame("Button", nil, pane)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, -182 - (i - 1) * ROW_H)
    if i % 2 == 0 then
        local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
        stripe:SetAllPoints()
    end
    row.glow = W.fill(row, "BORDER", W.ACCENT, 0.18)
    row.glow:SetAllPoints()
    row.glow:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", 186, 0)
    row.f = {}
    for _, col in ipairs(COLS) do
        local fs = W.label(row, "GameFontHighlightSmall", col.key ~= "name" and col.key ~= "what" and W.DIM or nil)
        fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
        fs:SetWidth(col.w)
        row.f[col.key] = fs
    end
    row:SetScript("OnEnter", function(self)
        self.glow:Show()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local ev = self.ev
        if self.inst then
            local inst = self.inst
            GameTooltip:AddLine(inst.kind == "k" and ("Killed " .. #self.evs .. " players in one fight") or ("Killed by " .. #self.evs .. " players together"))
            for _, e in ipairs(self.evs) do
                local c = e.c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.c]
                GameTooltip:AddDoubleLine(e.n, date("%H:%M:%S", e.t), c and c.r or 1, c and c.g or 1, c and c.b or 1, 0.7, 0.7, 0.7)
            end
            GameTooltip:AddLine(("This group: %d %s in all"):format(inst.group.count, inst.group.count == 1 and "time" or "times"), 1, 0.82, 0.1)
            GameTooltip:AddLine((opened[inst.id] and "Click to close" or "Click to see each player") .. ". Right-click for only this group.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
            return
        end
        if ev then
            GameTooltip:AddLine((ev.k == "k" and "Killed " or "Died to ") .. ev.n)
            if ev.b then GameTooltip:AddLine("Battle buddies: " .. table.concat(ev.b, ", "), 0.42, 0.9, 0.48, true) end
            if ev.v then GameTooltip:AddLine("Detected by: " .. (HOW[ev.v] or ev.v), 0.7, 0.7, 0.7) end
        end
        GameTooltip:AddLine((search ~= "" or group) and "Use the red button (top left) to go back to everyone."
            or "Click to show only this player", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self) self.glow:Hide(); GameTooltip:Hide() end)
    U.Call(row.RegisterForClicks, row, "LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, mouse)
        if self.inst then
            if mouse == "RightButton" then
                History:Search("", self.inst.group)
            else
                History.Open(self.inst, not opened[self.inst.id])
            end
            History:Refresh()
        elseif self.ev then
            History:Search(self.ev.n)
            History:Refresh()
        end
    end)
    row.del = nil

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
        if row.ev and Data:DeleteEvent(row.ev) then
            ns.Alert:Refresh()
            ns.UI:Refresh()
        end
    end)
    row.del = del
    W.tip(del, "Delete this entry", "Takes it out of the history, the player's counts and your lifetime stats. For a kill or death that was recorded wrongly.")
    return row
end

W.choice, W.setActive = choice, setActive -- also used by Matchups.lua

function History:Build(frame)
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()
    local width = W.WIDTH - 24

    -- controls
    pane.ranges = choice(pane, RANGES, W.SUB, 74, function(key)
        range, drill, offset, page = key, nil, 0, 0
        History:Refresh()
    end)
    pane.kinds = choice(pane, KINDS, W.SUB + 402, 62, function(key)
        kindFilter, offset = key, 0
        History:Refresh()
    end)
    -- the way back from a narrowed view, in plain sight at the start of the summary line
    local back = W.button(pane, "", 150, 20)
    back:SetPoint("TOPLEFT", 0, -29)
    back.bg:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], 0.85)
    back.label:SetTextColor(1, 1, 1)
    back.hover = function(on) back.bg:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], on and 1 or 0.85) end
    back:SetScript("OnClick", function() History:ShowAll() end)
    W.tip(back, "Back to the full history", "Clears the player or zone search and any chart column picked.")
    pane.back = back

    -- chart
    pane.summary = W.label(pane, "GameFontHighlightSmall")
    pane.summary:SetPoint("TOPLEFT", 0, -32)
    pane.scale = W.label(pane, "GameFontDisableSmall")
    pane.scale:SetPoint("TOPRIGHT", 0, -32)
    local chart = CreateFrame("Frame", nil, pane)
    chart:SetPoint("TOPLEFT", 0, -50)
    chart:SetSize(width, CHART_H)
    local cbg = W.fill(chart, "BACKGROUND", W.PANEL)
    cbg:SetAllPoints()
    W.outline(chart, W.LINE)
    pane.chart = chart
    for i = 1, MAX_BARS do
        local b = CreateFrame("Button", nil, chart)
        b:EnableMouse(true)
        b:SetFrameLevel((chart:GetFrameLevel() or 1) + 2) -- (over the chart's own outline)
        b.glow = W.fill(b, "BACKGROUND", { 1, 1, 1 }, 0.07)
        b.glow:SetAllPoints()
        b.glow:Hide()
        b.pick = W.fill(b, "BORDER", W.ACCENT, 0.22)
        b.pick:SetAllPoints()
        b.pick:Hide()
        b.kills = W.fill(b, "ARTWORK", W.GREEN, 0.9)
        b.deaths = W.fill(b, "ARTWORK", W.RED, 0.9)
        b:SetScript("OnEnter", function(self)
            self.glow:Show()
            local d = self.data
            if not d then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(d.to - d.from <= DAY + 3600 and date("%A, %b %d", d.from) or span(d))
            GameTooltip:AddLine(count(d.kills, "kill", "kills"), W.GREEN[1], W.GREEN[2], W.GREEN[3])
            GameTooltip:AddLine(count(d.deaths, "death", "deaths"), W.RED[1], W.RED[2], W.RED[3])
            if d.deaths > 0 then GameTooltip:AddLine(("%.2f kills per death"):format(d.kills / d.deaths), 0.8, 0.8, 0.8) end
            GameTooltip:AddLine("Click to list just this", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self) self.glow:Hide(); GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            local d = self.data
            if not d then return end
            if drill and drill.from == d.from then drill = nil else drill = { from = d.from, to = d.to } end
            offset = 0
            History:Refresh()
        end)
        bars[i] = b
    end
    -- back and forth through time, a range at a time
    local function pager(text, tipTitle, tipText, step)
        local b = W.button(pane, text, 74, 18)
        b:SetScript("OnClick", function()
            page, drill, offset = math.max(0, page + step), nil, 0
            History:Refresh()
        end)
        W.tip(b, tipTitle, tipText)
        return b
    end
    pane.earlier = pager("< Earlier", "Earlier", "The range before this one: the 12 weeks before, the 30 days before, and so on.", 1)
    pane.earlier:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -3)
    pane.later = pager("Later >", "Later", "The range after this one, back towards today.", -1)
    pane.later:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, -3)
    pane.axisFrom = W.label(pane, "GameFontDisableSmall")
    pane.axisFrom:SetPoint("LEFT", pane.earlier, "RIGHT", 8, 0)
    pane.axisTo = W.label(pane, "GameFontDisableSmall")
    pane.axisTo:SetPoint("RIGHT", pane.later, "LEFT", -8, 0)

    -- list
    local head = CreateFrame("Frame", nil, pane)
    head:SetSize(width, 18)
    head:SetPoint("TOPLEFT", 0, -160)
    local rule = W.fill(head, "BORDER", W.LINE)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    for _, col in ipairs(COLS) do
        local fs = W.label(head, "GameFontNormalSmall", W.DIM)
        fs:SetPoint("LEFT", head, "LEFT", col.x, 0)
        fs:SetText(col.title)
    end
    pane.showing = W.label(head, "GameFontDisableSmall")
    pane.showing:SetPoint("RIGHT", -6, 0)
    for i = 1, HROWS do rows[i] = buildRow(i) end
    pane.empty = W.label(pane, "GameFontDisable")
    pane.empty:SetPoint("TOP", 0, -250)
    pane.empty:SetText("No kills or deaths here.")
    return pane
end

-------------------------------------------------------------------------------
-- Refresh
-------------------------------------------------------------------------------
-- Works out what the tab shows. Returns the list (newest first) and the chart
-- columns; also used by the tests.
function History.Compute(now)
    local h = Data.db.history
    local from, width, n, cuts = History.Span(range, now, h[1] and h[1].t, page)
    local base = Data:History({ text = search, from = from, to = page > 0 and cuts[n + 1] or nil })
    if group then
        local only = {}
        for _, ev in ipairs(base) do
            if group.events[ev] then only[#only + 1] = ev end
        end
        base = only
    end
    local cols = Data.Buckets(base, from, width, n, cuts)
    local list = {}
    for _, ev in ipairs(base) do
        if (kindFilter == "all" or ev.k == kindFilter)
            and (not drill or (ev.t >= drill.from and ev.t < drill.to)) then
            list[#list + 1] = ev
        end
    end
    return list, cols
end

function History:Refresh()
    if not pane then return end
    local now = time()
    local list, cols = History.Compute(now)
    list = History.Rows(list)
    shown = list
    offset = math.max(0, math.min(offset, math.max(0, #list - HROWS)))
    setActive(pane.ranges, range)
    setActive(pane.kinds, kindFilter)

    -- chart
    local sum = History.Summary(cols, range, page, drill)
    local kills, deaths = sum.kills, sum.deaths
    local top = math.max(1, sum.most.kills, sum.most.deaths)
    local ratio = deaths > 0 and ("%.2f"):format(kills / deaths) or "-"
    -- narrowed to a player / zone or to one chart column: say so, with the way back first
    local narrowed = search ~= "" or drill ~= nil or group ~= nil
    pane.summary:ClearAllPoints()
    if narrowed then
        pane.back.label:SetText((search ~= "" or group) and "< Show all players" or "< Show whole range")
        pane.back:Show()
        pane.summary:SetPoint("LEFT", pane.back, "RIGHT", 10, 0)
    else
        pane.back:Hide()
        pane.summary:SetPoint("TOPLEFT", 0, -32)
    end
    pane.summary:SetPoint("RIGHT", pane.scale, "LEFT", -12, 0)
    pane.summary:SetText(("%s%s|cffffffff%s:|r  |cff6be67a%s|r   |cffff5c5c%s|r   %s per death"):format(
        group and ("|cffffffffOnly the group " .. table.concat(group.names, ", ") .. "|r   ") or "",
        search ~= "" and ("|cffffffffOnly \"" .. search .. "\"|r   ") or "",
        sum.period or "", count(kills, "kill", "kills"), count(deaths, "death", "deaths"), ratio))
    pane.scale:SetText(("Most in %s: |cff6be67a%s|r, |cffff5c5c%s|r"):format(sum.unit,
        count(sum.most.kills, "kill", "kills"), count(sum.most.deaths, "death", "deaths")))
    pane.axisFrom:SetText(cols[1] and date("%b %d, %Y", cols[1].from) or "")
    pane.axisTo:SetText(page == 0 and "today" or (cols[#cols] and date("%b %d, %Y", cols[#cols].to - 1) or ""))
    -- Earlier while there is history before the chart (not for all time); Later once gone back
    local first = Data.db.history[1]
    if range ~= "all" and first and cols[1] and first.t < cols[1].from then pane.earlier:Show() else pane.earlier:Hide() end
    if range ~= "all" and page > 0 then pane.later:Show() else pane.later:Hide() end
    -- the dates sit beside the buttons, or at the chart's edges without them
    pane.axisFrom:ClearAllPoints()
    if pane.earlier:IsShown() then pane.axisFrom:SetPoint("LEFT", pane.earlier, "RIGHT", 8, 0)
    else pane.axisFrom:SetPoint("TOPLEFT", pane.chart, "BOTTOMLEFT", 0, -6) end
    pane.axisTo:ClearAllPoints()
    if pane.later:IsShown() then pane.axisTo:SetPoint("RIGHT", pane.later, "LEFT", -8, 0)
    else pane.axisTo:SetPoint("TOPRIGHT", pane.chart, "BOTTOMRIGHT", 0, -6) end
    local slot = (W.WIDTH - 24) / #cols
    local bw = math.max(2, math.floor((slot - 6) / 2))
    for i, b in ipairs(bars) do
        local c = cols[i]
        b.data = c
        if c then
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", pane.chart, "BOTTOMLEFT", (i - 1) * slot, 1)
            b:SetSize(slot, CHART_H - 2)
            for _, side in ipairs({ { b.kills, c.kills, 2 }, { b.deaths, c.deaths, 3 + bw } }) do
                local tex, v, x = side[1], side[2], side[3]
                if v > 0 then
                    tex:ClearAllPoints()
                    tex:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", x, 0)
                    tex:SetSize(bw, math.max(2, (CHART_H - 12) * v / top))
                    tex:Show()
                else
                    tex:Hide()
                end
            end
            if drill and drill.from == c.from then b.pick:Show() else b.pick:Hide() end
            b:Show()
        else
            b:Hide()
        end
    end

    -- list
    if #list == 0 then pane.empty:Show() else pane.empty:Hide() end
    pane.showing:SetText(#list > 0 and ("%d-%d of %d"):format(offset + 1, math.min(offset + HROWS, #list), #list) or "")
    for i, row in ipairs(rows) do
        local it = list[offset + i]
        local ev = it and it.ev
        row.ev, row.inst, row.evs = ev, it and it.inst, it and it.evs
        row.f.name:SetWidth(COLS[3].w)
        row.f.zone:SetWidth(COLS[6].w)
        if it and it.inst then
            -- one death by several players / one fight with several kills
            local inst, evs = it.inst, it.evs
            local names, best = {}, evs[1]
            -- the player(s) being looked at lead; the rest of the group follows, dimmer
            local lead = it.main < #evs
            for n, e in ipairs(evs) do
                local c = e.c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.c]
                local text = c and ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, e.n) or e.n
                if lead and n > it.main then text = "|cff8c8c94" .. e.n .. "|r" end
                names[#names + 1] = (lead and n == it.main + 1 and "|cff8c8c94with|r " or "") .. text
                if (e.f or 0) > (best.f or 0) then best = e end
            end
            row.icon:SetTexture(W.SKULL)
            row.icon:SetTexCoord(0, 1, 0, 1)
            row.icon:SetAlpha(1)
            row.f.when:SetText(date("%b %d  %H:%M", inst.t))
            row.f.what:SetText(inst.kind == "k" and "|cff6be67aKilled|r" or "|cffff5c5cDied to|r")
            -- names across player, level and fight; the fight's size goes in front of the zone
            row.f.name:SetWidth(COLS[5].x + COLS[5].w - COLS[3].x)
            row.f.name:SetText((opened[inst.id] and "|cffffd11a-  Group of " or "|cffffd11a+  Group of ") .. #evs .. "|r  "
                .. table.concat(names, ", "):gsub(", (|cff8c8c94with|r)", "  %1"))
            row.f.name:SetTextColor(1, 1, 1)
            row.f.level:SetText("")
            local odds = Data.Odds(best)
            row.f.odds:SetText("")
            row.f.zone:SetText((odds and ((best.f > best.a and "|cffffd11a" or "|cff8c8c94") .. odds .. "|r  ") or "") .. (evs[1].z or ""))
            row.del:Hide()
            row:Show()
        elseif ev then
            row.del:Show()
            local c = ev.c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[ev.c]
            local tc = ev.c and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[ev.c]
            if tc then
                row.icon:SetTexture(W.CLASS_ICONS)
                row.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
                row.icon:SetAlpha(1)
            else
                row.icon:SetTexture(W.SKULL)
                row.icon:SetTexCoord(0, 1, 0, 1)
                row.icon:SetAlpha(0.35)
            end
            row.f.when:SetText(date("%b %d  %H:%M", ev.t))
            row.f.what:SetText(ev.k == "k" and "|cff6be67aKilled|r" or "|cffff5c5cDied to|r")
            row.f.name:SetText((it.inside and "      " or "") .. ev.n)
            if c then row.f.name:SetTextColor(c.r, c.g, c.b) else row.f.name:SetTextColor(1, 1, 1) end
            row.f.level:SetText(ev.l and tostring(ev.l) or "")
            row.f.zone:SetText(ev.z or "")
            local odds = Data.Odds(ev)
            row.f.odds:SetText(odds and ((ev.f > ev.a and "|cffffd11a" or "|cff8c8c94") .. odds .. "|r") or "")
            row:Show()
        else
            row:Hide()
        end
    end
end

function History:Scroll(delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #shown - HROWS)))
    self:Refresh()
end

-- Back to everything: no search, no chart column, the range as it was before
function History:ShowAll()
    self:Search("")
    self:Refresh()
end

-- Narrow to a player or zone, or to one group (a Data:Groups() group), over
-- all time; "" and no group goes back to everything and to the range that was
-- in use before.
function History:Search(text, onlyGroup)
    local was = search ~= "" or group ~= nil
    search, drill, offset, page = U.Trim(text or ""), nil, 0, 0
    group = onlyGroup
    if search ~= "" or group then
        if not was then rangeBefore = range end
        range = "all"
    elseif rangeBefore then
        range, rangeBefore = rangeBefore, nil
    end
    ns.UI:SyncSearch()
end

-- typed into the window's search box: narrows what is shown, the range stays
function History:Type(text)
    search, drill, offset, page = U.Trim(text or ""), nil, 0, 0 -- (a search starts from today, as a new range does)
    self:Refresh()
end

-- tests
function History.Set(r, k, s, d, back) range, kindFilter, search, drill, page = r, k, s or "", d, back or 0 end
function History.Get() return range, search, drill, group end
