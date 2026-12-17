-- Marked for Death - Compact.lua
-- A small tracker to keep on screen: kills and deaths this session and today,
-- the kill streak, and the latest kill or death. /mfd compact shows or hides it.
-- Click opens the full window, drag moves it, right-click hides it. A switch
-- at the bottom turns Kill on Sight on and off.
local _, ns = ...
local U, Data, W = ns.U, ns.Data, ns.W

local Compact = {}
ns.Compact = Compact

local frame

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

    -- the Kill on Sight switch: a track with a knob that slides right when on
    local kos = CreateFrame("Button", "MarkedForDeathCompactKoS", frame)
    kos:SetSize(150, 16)
    kos:SetPoint("TOPLEFT", 12, -60)
    kos.track = W.fill(kos, "BACKGROUND", { 1, 1, 1 }, 0.15)
    kos.track:SetSize(24, 10)
    kos.track:SetPoint("LEFT", 0, 0)
    kos.knob = W.fill(kos, "ARTWORK", W.DIM)
    kos.knob:SetSize(10, 10)
    kos.label = W.label(kos, "GameFontHighlightSmall")
    kos.label:SetPoint("LEFT", 32, 0)
    kos:SetScript("OnClick", function() ns.Settings.Set("kos", not Data:Settings().kos) end)
    kos:SetScript("OnEnter", function(self)
        U.TipFor(self)
        GameTooltip:AddLine("Kill on Sight")
        GameTooltip:AddLine("In world PvP, every enemy player you can attack counts as marked: the alert, and the target key targets them.", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine("Click to turn it " .. (Data:Settings().kos and "off." or "on."), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    kos:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.kos = kos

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
end

function Compact:Refresh()
    if not frame or not frame:IsShown() then return end
    local widest = 0
    for i, text in ipairs({ Compact.Lines(time()) }) do
        frame.lines[i]:SetText(text)
        widest = math.max(widest, U.Num(frame.lines[i]:GetStringWidth()) or 190)
    end
    frame:SetWidth(math.max(180, widest + 24)) -- as wide as its text
    local on, kos = Data:Settings().kos, frame.kos
    kos.knob:ClearAllPoints()
    kos.knob:SetPoint(on and "RIGHT" or "LEFT", kos.track, on and "RIGHT" or "LEFT", 0, 0)
    local c = on and W.ACCENT or W.DIM
    kos.knob:SetColorTexture(c[1], c[2], c[3], 1)
    kos.label:SetText(on and "|cffff4040Kill on Sight: ON|r" or "|cff8c8c94Kill on Sight: off|r")
end

function Compact:Show(on)
    Data:Settings().compact = on and true or false
    if on and not frame then build() end
    if not frame then return end
    if on then frame:Show() else frame:Hide() end
    self:Refresh()
end

function Compact:Toggle() self:Show(not Data:Settings().compact) end

-- at login: back on screen if it was left on
function Compact:Init()
    if Data:Settings().compact then self:Show(true) end
end
