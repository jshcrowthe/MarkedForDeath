-- Marked for Death - Guilds.lua
-- The Guilds view (Enemies > Guilds): the enemy guilds of the players who
-- killed me or I killed (Data:Guilds, from the guild kept on each kill and
-- death), the way to put a whole guild on kill on sight, and to start a Guild
-- War on one (Events > Guild War). That is a Bounty
-- entry (kind "g"): shared with friends and guild like kill on sight on a
-- player, and alerting on any member of the guild in world PvP.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Guilds = {}
ns.Guilds = Guilds

local W
local ROWS, ROW_H, TOP = 13, 24, 50
local COLS = {
    { key = "name", title = "Guild", x = 4, w = 190 },
    { key = "count", title = "Members met", x = 198, w = 80 },
    { key = "killedMe", title = "Killed me", x = 282, w = 64 },
    { key = "iKilled", title = "I killed", x = 350, w = 64 },
    { key = "last", title = "Last fight", x = 418, w = 76 },
    { key = "kos", title = "Kill on sight", x = 498, w = 140 },
}
local pane
local offset, rows, current = 0, {}, {}

-- what the cells of a row say (also for the tests)
function Guilds.Cells(g, now)
    now = now or time()
    local w = ns.Bounty:OnGuild(g.name, g.faction) -- (mine first: its Take down stays)
    local kos = ""
    if w then
        kos = (ns.Bounty.Mine(w) and "By you" or ("By " .. w.by)) .. ", " .. ns.Bounty.Left(w, now)
    end
    return {
        name = "<" .. g.name .. ">", count = tostring(g.count), killedMe = tostring(g.killedMe),
        iKilled = tostring(g.iKilled), last = U.Ago(g.last, now) .. " ago", kos = kos,
        -- the row's button: put up, take down, or (someone else's) none
        action = not w and "Kill on sight" or (ns.Bounty.Mine(w) and "Take down" or nil), entry = w,
    }
end

-- Puts a guild on kill on sight (name typed, or my target's guild). Returns
-- the entry, or nil and why not.
function Guilds.Put(name)
    name = U.Trim(name or "")
    if name == "" then
        local info = ns.Track:Describe("target")
        if info then
            if not ns.Track:IsEnemyPlayer("target") then return nil, "Target an enemy player, or type the guild's name." end
            if not info.guild then return nil, (info.name .. " is not in a guild.") end
            name = info.guild
        end
    end
    local w, why = ns.Bounty:Place(name, "g")
    if not w then return nil, why end
    ns.Print(("Kill on sight on the guild |cffff4040<%s>|r for %s: sent to your friends and guild."):format(w.n, ns.Bounty.Left(w)))
    return w
end

local function buildRow(i)
    local row = CreateFrame("Button", nil, pane)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, -TOP - (i - 1) * ROW_H)
    if i % 2 == 0 then
        local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
        stripe:SetAllPoints()
    end
    row.on = W.fill(row, "BORDER", W.ACCENT, 0.15)
    row.on:SetAllPoints()
    row.f = {}
    for _, col in ipairs(COLS) do
        local fs = W.label(row, "GameFontHighlightSmall")
        fs:SetPoint("LEFT", col.x, 0)
        fs:SetWidth(col.w)
        row.f[col.key] = fs
    end
    row.act = W.button(row, "", 104, 20)
    row.act:SetPoint("RIGHT", -4, 0)
    -- a Guild War on them: the Events tab, with this guild picked
    row.war = W.button(row, "Guild War", 84, 20)
    row.war:SetPoint("RIGHT", row.act, "LEFT", -6, 0)
    row.war:SetScript("OnClick", function()
        if not row.guild then return end
        ns.Purge.Pick("war", row.guild.name)
        ns.Purge.NewForm("war")
        ns.UI:ShowPurge(nil, "war")
    end)
    W.tip(row.war, "Guild War", "Challenge your party, raid or guild to the most killing blows on this guild's members, or the first to a number.")
    row.act:SetScript("OnClick", function()
        local g, w = row.guild, row.kos
        if not g then return end
        if w then
            ns.Bounty:Remove(w.id)
        else
            local _, why = Guilds.Put(g.name)
            if why then ns.Print(why) end
        end
        ns.Alert:Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        local g = self.guild
        if not g then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("<" .. g.name .. ">")
        local names = {}
        for n, fights in pairs(g.members) do names[#names + 1] = { n, fights } end
        table.sort(names, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
        for j = 1, math.min(10, #names) do
            GameTooltip:AddDoubleLine(names[j][1], names[j][2] .. (names[j][2] == 1 and " fight" or " fights"), 1, 1, 1, 0.7, 0.7, 0.7)
        end
        if #names > 10 then GameTooltip:AddLine(("and %d more"):format(#names - 10), 0.7, 0.7, 0.7) end
        GameTooltip:AddLine("Kill on sight on a guild alerts you, and friends and guild members who run the addon, when any member is in sight in world PvP.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

function Guilds:Build(frame)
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
    pane.note:SetText("No enemy guilds yet.\nThe guild of every player who kills you or you kill is kept, and listed here.\nType a guild's name below to put it on kill on sight anyway.")

    -- the footer: any guild by name (nothing typed: my target's guild)
    local name = ns.Bounty.Box(pane, 200, "Guild name (or your target's)", 48)
    name:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 9)
    local put = W.button(pane, "Kill on sight", 110, 24)
    put:SetPoint("LEFT", name, "RIGHT", 6, 0)
    local function submit()
        local w, why = Guilds.Put(name:GetText())
        if not w then ns.Print(why) return end
        name:SetText("")
        name:ClearFocus()
        ns.Alert:Refresh()
    end
    put:SetScript("OnClick", submit)
    name:SetScript("OnEnterPressed", submit)
    W.tip(put, "Kill on sight on a guild", "Every member of the guild named (or of your target's guild) counts as kill on sight: you, and friends and guild members who run the addon, are alerted when one is in sight in world PvP. Lasts as long as the Bounties view says (Lasts N days); take it down here or there.")
    pane.name = name
    return pane
end

function Guilds:Scroll(delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #current - ROWS)))
    self:Refresh()
end

function Guilds:Refresh()
    if not pane or not pane:IsShown() then return end
    current = Data:Guilds()
    offset = math.max(0, math.min(offset, math.max(0, #current - ROWS)))
    local now = time()
    for i, row in ipairs(rows) do
        local g = current[offset + i]
        row.guild = g
        if g then
            local cells = Guilds.Cells(g, now)
            for key, fs in pairs(row.f) do fs:SetText(cells[key]) end
            row.kos = cells.entry
            if cells.entry then
                row.on:Show()
                row.f.name:SetTextColor(1, 0.25, 0.25)
            else
                row.on:Hide()
                row.f.name:SetTextColor(1, 1, 1)
            end
            row.f.killedMe:SetTextColor(W.RED[1], W.RED[2], W.RED[3])
            row.f.iKilled:SetTextColor(W.GREEN[1], W.GREEN[2], W.GREEN[3])
            if cells.action then
                row.act.label:SetText(cells.action)
                row.act:Show()
            else
                row.act:Hide()
            end
            row:Show()
        else
            row:Hide()
        end
    end
    if #current == 0 then pane.note:Show() else pane.note:Hide() end
end
