-- Marked for Death - Compact.lua
-- A small tracker to keep on screen: kills and deaths this session and today,
-- the kill streak, and the latest kill or death. /mfd compact shows or hides it.
-- Click opens the full window, drag moves it, right-click hides it. A switch
-- at the bottom turns Kill on Sight on and off.
-- Under it, one line says where I stand on the leaderboard: me against my
-- friends and guild by kills, or, during The Purge and for an hour after, the
-- Purge's killing blows. A click on it opens bars as in a damage meter (the
-- setting, or /mfd meter); a right-click switches world PvP, battlegrounds,
-- both (or, for The Purge, opens its tab).
local _, ns = ...
local U, Data, W = ns.U, ns.Data, ns.W

local Compact = {}
ns.Compact = Compact

local frame
local METER_ROWS, BAR_H = 5, 15
local BASE_H = 82
local SCOPES = { w = { "World kills", "b" }, b = { "BG killing blows", "all" }, all = { "Total kills", "w" } }

local function midnight(now)
    local d = date("*t", now)
    d.hour, d.min, d.sec = 0, 0, 0
    return time(d)
end

local function score(label, kills, deaths, extra)
    return ("|cff8c8c94%s|r   |cff6be67a%d|r K   |cffff5c5c%d|r D%s"):format(label, kills, deaths, extra or "")
end

-- The lines shown: session, today, and the latest kill or death
function Compact.Lines(now)
    local sk, sd = Data:Since(Data.db.sessionStart or now)
    local tk, td = Data:Since(midnight(now))
    local streak = ns.Track.streak or 0
    local last = Data.db.history[#Data.db.history]
    local third = "|cff8c8c94No kills or deaths yet|r"
    if last then
        local ago = U.Ago(last.t, now)
        third = ("%s %s   |cff8c8c94%s|r"):format(last.k == "k" and "|cff6be67aKilled|r" or "|cffff5c5cDied to|r", last.n,
            ago == "now" and "just now" or (ago .. " ago"))
    end
    return score("Session", sk, sd, streak > 1 and ("   |cffffd11astreak " .. streak .. "|r") or ""), score("Today", tk, td), third
end

local function meterScope()
    local sc = Data:Settings().meterScope
    return SCOPES[sc] and sc or "w"
end

-- What the meter shows: { title = the one line (where I stand), rows = the
-- bars { { name, class, value, frac, rank, me } }, the top few and me in the
-- last place when I am further down (as a damage meter does) }
function Compact.Meter(now)
    now = now or time()
    local all, head, tail = {}, nil, nil
    local P = ns.Purge and ns.Purge.Shown(now)
    if P then
        head = "|cffff4040" .. (ns.Purge.ShortName or ns.Purge.Name)(P) .. "|r" .. ((P.sc == "party" or P.sc == "raid") and (" |cffff4040(" .. P.sc .. ")|r") or "")
        tail = ns.Purge.Status(P, now) .. (P.goal and ("  first to " .. P.goal) or "")
            .. (P.lms and P.s and ("  " .. ns.Purge.Standing(P) .. " standing") or "")
        local standings = ns.Purge.Standings(P)
        for i, r in ipairs(standings) do
            local board = Data.db.board and Data.db.board[U.Key(r.name) or ""]
            all[#all + 1] = { name = r.name, value = r.kb, me = r.me, out = r.out, rank = ns.Purge.Place(standings, i),
                class = r.me and U.Str(select(2, U.Call(_G.UnitClass, "player"))) or (board and board.class) }
        end
    else
        local sc = meterScope()
        head, tail = "Leaderboard", SCOPES[sc][1]
        for _, p in ipairs(ns.Social:Board("all", sc, "k")) do
            all[#all + 1] = { name = p.name, class = p.class, value = p[sc].k, me = p.me }
        end
    end
    local rows, top, mine = {}, 0, nil
    for _, r in ipairs(all) do top = math.max(top, r.value) end -- (Last One Standing: the top is who stands, not who has most)
    for i, r in ipairs(all) do
        r.rank = r.rank or i -- (an event's: ties share a place, as Purge.Place has it)
        r.frac = top > 0 and r.value / top or 0
        if r.me then mine = r end
        if i <= METER_ROWS then rows[#rows + 1] = r end
        if r.me and i > METER_ROWS then rows[METER_ROWS] = r end
    end
    -- where I stand: "#3 of 12", or how many there are when I'm not in it
    local stand
    if #all == 0 then
        stand = "no players yet"
    elseif mine and #all == 1 then
        stand = "no one else yet"
    elseif mine then
        stand = ("|cffffffff#%d|r of %d"):format(mine.rank, #all)
    else
        stand = ns.Purge.Players(#all)
    end
    local title = ("%s  %s  |cff8c8c94%s|r"):format(head, stand, tail)
    return { title = title, rows = rows, mine = mine, total = #all }
end

local function buildMeter()
    local m = CreateFrame("Frame", nil, frame)
    m:SetPoint("TOPLEFT", 0, -BASE_H + 4)
    m:SetPoint("RIGHT")
    local rule = W.fill(m, "BORDER", W.LINE or { 1, 1, 1 }, 0.12)
    rule:SetPoint("TOPLEFT", 12, 0)
    rule:SetPoint("TOPRIGHT", -8, 0)
    rule:SetHeight(1)
    -- the one line: where I stand. Click: the bars; right-click: the next view
    local head = CreateFrame("Button", "MarkedForDeathCompactMeter", m)
    head:SetPoint("TOPLEFT", 12, -4)
    head:SetSize(180, 14)
    head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- a plus that turns into a minus when the bars are open
    head.h = W.fill(head, "ARTWORK", W.DIM)
    head.h:SetSize(8, 2)
    head.h:SetPoint("LEFT", 0, 0)
    head.v = W.fill(head, "ARTWORK", W.DIM)
    head.v:SetSize(2, 8)
    head.v:SetPoint("CENTER", head.h, "CENTER", 0, 0)
    head.label = W.label(head, "GameFontHighlightSmall")
    head.label:SetPoint("LEFT", 14, 0)
    head:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            local P = ns.Purge and ns.Purge.Shown()
            if P then ns.UI:ShowPurge(P.id) return end
            Data:Settings().meterScope = SCOPES[meterScope()][2]
            Compact:Refresh()
        else
            ns.Settings.Set("meter", not Data:Settings().meter)
        end
    end)
    head:SetScript("OnEnter", function(self)
        U.TipFor(self)
        local open = Data:Settings().meter
        local P = ns.Purge and ns.Purge.Shown()
        if P then
            GameTooltip:AddLine(ns.Purge.Name(P))
            GameTooltip:AddLine("Players ranked by killing blows on " .. ns.Purge.Prey(P) .. " in world PvP. " .. ns.Purge.Rules(P), 0.8, 0.8, 0.8, true)
            GameTooltip:AddLine((open and "Click to hide the bars." or "Click to show the bars.") .. "  Right-click: its tab.", 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine("Leaderboard")
            GameTooltip:AddLine("You vs. friends and guildies with the addon.", 0.8, 0.8, 0.8, true)
            GameTooltip:AddLine((open and "Click to hide the bars." or "Click to show the bars.") .. "  Right-click: world PvP, BGs or total.", 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m.head = head
    m.bars = {}
    for i = 1, METER_ROWS do
        local b = CreateFrame("Frame", nil, m)
        b:SetPoint("TOPLEFT", 12, -22 - (i - 1) * BAR_H)
        b:SetPoint("RIGHT", -8, 0)
        b:SetHeight(BAR_H - 1)
        b.back = W.fill(b, "BACKGROUND", { 1, 1, 1 }, 0.05)
        b.back:SetAllPoints()
        b.fill = W.fill(b, "BORDER", { 0.5, 0.5, 0.5 }, 0.6)
        b.fill:SetPoint("TOPLEFT")
        b.fill:SetPoint("BOTTOMLEFT")
        b.name = W.label(b, "GameFontHighlightSmall")
        b.name:SetPoint("LEFT", 4, 0)
        b.value = W.label(b, "GameFontHighlightSmall")
        b.value:SetPoint("RIGHT", -4, 0)
        b.value:SetJustifyH("RIGHT")
        m.bars[i] = b
    end
    frame.meter = m
end

local function build()
    frame = CreateFrame("Button", "MarkedForDeathCompact", UIParent)
    frame:SetSize(220, 82)
    local pos = Data:Settings().compactPos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -220)
    end
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    local bg = W.fill(frame, "BACKGROUND", { 0.06, 0.06, 0.07 }, 0.82)
    bg:SetAllPoints()
    local edge = W.fill(frame, "BORDER", W.ACCENT)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("BOTTOMLEFT")
    edge:SetWidth(3)
    frame.lines = {}
    for i = 1, 3 do
        local fs = W.label(frame, "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 12, -8 - (i - 1) * 16)
        frame.lines[i] = fs
    end

    -- switches: a track with a knob that slides right when on
    local function switch(name, y, key, title, what)
        local b = CreateFrame("Button", name, frame)
        b:SetSize(150, 16)
        b:SetPoint("TOPLEFT", 12, y)
        b.track = W.fill(b, "BACKGROUND", { 1, 1, 1 }, 0.15)
        b.track:SetSize(24, 10)
        b.track:SetPoint("LEFT", 0, 0)
        b.knob = W.fill(b, "ARTWORK", W.DIM)
        b.knob:SetSize(10, 10)
        b.label = W.label(b, "GameFontHighlightSmall")
        b.label:SetPoint("LEFT", 32, 0)
        b:SetScript("OnClick", function() ns.Settings.Set(key, not Data:Settings()[key]) end)
        b:SetScript("OnEnter", function(self)
            U.TipFor(self)
            GameTooltip:AddLine(title)
            GameTooltip:AddLine(what, 0.8, 0.8, 0.8, true)
            GameTooltip:AddLine("Click to turn it " .. (Data:Settings()[key] and "off." or "on."), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    frame.kos = switch("MarkedForDeathCompactKoS", -60, "kos", "Kill on Sight",
        "In world PvP, every enemy player you can attack counts as marked: the alert, and the target key targets them.")

    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint(1)
        if U.Str(point) and U.Num(x) and U.Num(y) then Data:Settings().compactPos = { point, rel, x, y } end
    end)
    frame:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Compact:Toggle() else ns.UI:Toggle() end
    end)
    frame:SetScript("OnEnter", function(self)
        U.TipFor(self) -- wherever it was dragged to, the tooltip opens towards the middle
        GameTooltip:AddLine("Marked for Death")
        GameTooltip:AddLine("K: players killed (in battlegrounds this includes assists)", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("D: times killed by players", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Click: open the list.  Drag: move.  Right-click: hide.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- "2m ago" and the day rolling over
    C_Timer.NewTicker(30, function() Compact:Refresh() end)
    buildMeter()
end

function Compact:Refresh()
    if not frame or not frame:IsShown() then return end
    local widest = 0
    for i, text in ipairs({ Compact.Lines(time()) }) do
        frame.lines[i]:SetText(text)
        widest = math.max(widest, U.Num(frame.lines[i]:GetStringWidth()) or 190)
    end
    -- the line under it, always; the bars only when opened
    local open = Data:Settings().meter and true or false
    local m = Compact.Meter(time())
    local mt = frame.meter
    mt.head.label:SetText(m.title)
    widest = math.max(widest, (U.Num(mt.head.label:GetStringWidth()) or 0) + 14) -- (the sign before it)
    local width = math.max(open and 210 or 180, widest + 24) -- as wide as its text
    frame:SetWidth(width)
    mt.head:SetWidth(width - 24)
    if open then mt.head.v:Hide() else mt.head.v:Show() end
    local top, shown = 22, 0
    for i, b in ipairs(mt.bars) do
        local r = open and m.rows[i]
        if r then
            shown = shown + 1
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 12, -top - (i - 1) * BAR_H)
            b:SetPoint("RIGHT", -8, 0)
            local c = r.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
            local col = c and { c.r, c.g, c.b } or { 0.55, 0.55, 0.6 }
            local dim = r.me and 0.75 or 0.55 -- dark enough for white text; mine a little brighter
            b.fill:SetColorTexture(col[1] * dim, col[2] * dim, col[3] * dim, 0.95)
            b.fill:SetWidth(math.max(1, (width - 20) * r.frac))
            if r.frac > 0 then b.fill:Show() else b.fill:Hide() end
            b.name:SetText(("%d. %s"):format(r.rank, r.me and ("|cffffffff" .. r.name .. "|r") or r.name))
            b.value:SetText(tostring(r.value))
            b:Show()
        else
            b:Hide()
        end
    end
    mt:SetHeight(top + shown * BAR_H + (shown > 0 and 4 or 0))
    mt:Show()
    frame:SetHeight(BASE_H + top + shown * BAR_H + (shown > 0 and 2 or -2))
    local function knob(b, on, onText, offText)
        b.knob:ClearAllPoints()
        b.knob:SetPoint(on and "RIGHT" or "LEFT", b.track, on and "RIGHT" or "LEFT", 0, 0)
        local c = on and W.ACCENT or W.DIM
        b.knob:SetColorTexture(c[1], c[2], c[3], 1)
        b.label:SetText(on and onText or offText)
    end
    knob(frame.kos, Data:Settings().kos, "|cffff4040Kill on Sight: ON|r", "|cff8c8c94Kill on Sight: off|r")
end

function Compact:Show(on)
    Data:Settings().compact = on and true or false
    if on and not frame then build() end
    if not frame then return end
    if on then frame:Show() else frame:Hide() end
    self:Refresh()
end

function Compact:Toggle() self:Show(not Data:Settings().compact) end

-- the bars under the tracker's leaderboard line; opening them brings the tracker up
function Compact:SetMeter(on)
    Data:Settings().meter = on and true or false
    if on and not Data:Settings().compact then self:Show(true) else self:Refresh() end
end

-- at login: back on screen if it was left on
function Compact:Init()
    if Data:Settings().compact then self:Show(true) end
end
