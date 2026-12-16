-- Marked for Death - Compact.lua
-- A small tracker to keep on screen: kills and deaths this session and today,
-- the kill streak, and the latest kill or death. /mfd compact shows or hides it.
-- Click opens the full window, drag moves it, right-click hides it.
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

-- The lines shown: session, today, the latest kill or death, and what the scan sees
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
    local n = ns.Track.inSight or 0
    local fourth = n > 0 and ("|cffffd11a%d enemy %s in sight|r"):format(n, n == 1 and "player" or "players")
        or "|cff8c8c94Scanning: no enemy players in sight|r"
    return score("Session", sk, sd, streak > 1 and ("   |cffffd11astreak " .. streak .. "|r") or ""), score("Today", tk, td), third, fourth
end

local function build()
    frame = CreateFrame("Button", "MarkedForDeathCompact", UIParent)
    frame:SetSize(220, 78)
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
    for i = 1, 4 do
        local fs = W.label(frame, "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 12, -8 - (i - 1) * 16)
        frame.lines[i] = fs
    end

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
        GameTooltip:AddLine("In sight: enemy players with a nameplate, each checked against your list", 0.8, 0.8, 0.8)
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
