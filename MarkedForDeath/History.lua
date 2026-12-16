-- Marked for Death - History.lua
-- The History tab: every kill and death, newest first, with a chart of kills
-- and deaths over time above it.
--   range    how far back the chart and the list go
--   type     kills, deaths or both (the list only: the chart always shows both)
--   search   part of a player's name or of a zone; narrows chart and list
--   a click on a chart column narrows the list to that span of time
local _, ns = ...
local U, Data, W = ns.U, ns.Data, ns.W

local History = {}
ns.History = History

local DAY = 86400
local HROWS, ROW_H = 8, 22
local CHART_H, MAX_BARS = 84, 30
-- key, button text, number of columns, days per column (nil: fitted to the data)
local RANGES = {
    { "7d", "7 days", 7, 1 }, { "30d", "30 days", 30, 1 }, { "12w", "12 weeks", 12, 7 },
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

-- the start of the day after `now`: where the chart ends
local function tomorrow(now)
    local d = date("*t", now)
    d.hour, d.min, d.sec = 0, 0, 0
    return time(d) + DAY
end

-- Where the chosen range starts and how it is cut into columns:
-- from, column width in seconds, number of columns.
function History.Span(key, now, first)
    local stop = tomorrow(now)
    for _, r in ipairs(RANGES) do
        if r[1] == key and r[3] then return stop - r[3] * r[4] * DAY, r[4] * DAY, r[3] end
    end
    -- all time: whole days per column, as few columns as cover it, at most MAX_BARS
    local days = math.max(1, math.ceil((stop - (first or now)) / DAY))
    local per = math.ceil(days / MAX_BARS)
    local n = math.max(7, math.ceil(days / per))
    return stop - n * per * DAY, per * DAY, n
end

local function span(b)
    if b.to - b.from <= DAY then return date("%a %b %d", b.from) end
    return date("%b %d", b.from) .. " - " .. date("%b %d", b.to - 1)
end

local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end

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
        b:SetPoint("TOPLEFT", x + (i - 1) * (w + 4), 0)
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
    pane:SetPoint("TOPLEFT", 12, -72)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()
    local width = W.WIDTH - 24

    -- controls
    pane.ranges = choice(pane, RANGES, 0, 74, function(key)
        range, drill, offset = key, nil, 0
        History:Refresh()
    end)
    pane.kinds = choice(pane, KINDS, 402, 62, function(key)
        kindFilter, offset = key, 0
        History:Refresh()
    end)
    local box = CreateFrame("EditBox", "MarkedForDeathHistorySearch", pane)
    box:SetSize(200, 22)
    box:SetPoint("TOPRIGHT", 0, 0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(48)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(8, 8, 0, 0)
    local bbg = W.fill(box, "BACKGROUND", W.PANEL)
    bbg:SetAllPoints()
    W.outline(box, W.LINE)
    box.ghost = W.label(box, "GameFontDisableSmall")
    box.ghost:SetPoint("LEFT", 8, 0)
    box.ghost:SetText("Search player or zone")
    box:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        if t == "" then self.ghost:Show() else self.ghost:Hide() end
        if user then
            search, drill, offset = U.Trim(t), nil, 0
            History:Refresh()
        end
    end)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        search, drill, offset = "", nil, 0
        History:Refresh()
    end)
    pane.box = box
    -- an x inside the search box, there whenever something is typed
    local wipe = CreateFrame("Button", nil, box)
    wipe:SetSize(18, 18)
    wipe:SetPoint("RIGHT", -3, 0)
    wipe.label = W.label(wipe, "GameFontNormal", W.DIM)
    wipe.label:SetPoint("CENTER", 0, 1)
    wipe.label:SetText("x")
    wipe.hover = function(on)
        if on then wipe.label:SetTextColor(1, 0.3, 0.3) else wipe.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
    end
    wipe:SetScript("OnClick", function() History:ShowAll() end)
    W.tip(wipe, "Clear the search", "Back to every player.")
    pane.wipe = wipe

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
            GameTooltip:AddLine(span(d))
            GameTooltip:AddLine(count(d.kills, "kill", "kills"), W.GREEN[1], W.GREEN[2], W.GREEN[3])
            GameTooltip:AddLine(count(d.deaths, "death", "deaths"), W.RED[1], W.RED[2], W.RED[3])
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
    pane.axisFrom = W.label(pane, "GameFontDisableSmall")
    pane.axisFrom:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -3)
    pane.axisTo = W.label(pane, "GameFontDisableSmall")
    pane.axisTo:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, -3)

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
    local from, width, n = History.Span(range, now, h[1] and h[1].t)
    local base = Data:History({ text = search, from = from })
    if group then
        local only = {}
        for _, ev in ipairs(base) do
            if group.events[ev] then only[#only + 1] = ev end
        end
        base = only
    end
    local cols = Data.Buckets(base, from, width, n)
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
    local kills, deaths, top = 0, 0, 1
    for _, c in ipairs(cols) do
        kills, deaths = kills + c.kills, deaths + c.deaths
        top = math.max(top, c.kills, c.deaths)
    end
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
    if search ~= "" then pane.wipe:Show() else pane.wipe:Hide() end
    pane.summary:SetText(("%s%s%s|cff6be67a%s|r   |cffff5c5c%s|r   %s per death"):format(
        group and ("|cffffffffOnly the group " .. table.concat(group.names, ", ") .. "|r   ") or "",
        search ~= "" and ("|cffffffffOnly \"" .. search .. "\"|r   ") or "",
        drill and ("|cffffffffOnly " .. span(drill) .. "|r   ") or "",
        count(kills, "kill", "kills"), count(deaths, "death", "deaths"), ratio))
    pane.scale:SetText("tallest column: " .. top)
    pane.axisFrom:SetText(cols[1] and date("%b %d, %Y", cols[1].from) or "")
    pane.axisTo:SetText("today")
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
    search, drill, offset = U.Trim(text or ""), nil, 0
    group = onlyGroup
    if search ~= "" or group then
        if not was then rangeBefore = range end
        range = "all"
    elseif rangeBefore then
        range, rangeBefore = rangeBefore, nil
    end
    if pane then
        pane.box:SetText(search)
        if search == "" then pane.box.ghost:Show() else pane.box.ghost:Hide() end
    end
end

-- tests
function History.Set(r, k, s, d) range, kindFilter, search, drill = r, k, s or "", d end
function History.Get() return range, search, drill, group end
