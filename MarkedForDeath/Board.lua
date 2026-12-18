-- Marked for Death - Board.lua
-- The Leaderboard tab: you against the friends and guild members who run the
-- addon (Social.lua gets their numbers). World PvP and battlegrounds are
-- separate boards (in battlegrounds a kill is a killing blow, so there is one
-- column for both); a click on a column ranks by it; the search box narrows the
-- list to matching names (or a class) without changing anyone's rank.
local _, ns = ...
local U, Data, Social, W = ns.U, ns.Data, ns.Social, ns.W

local Board = {}
ns.Board = Board

local GROUPS = { { "all", "Both" }, { "f", "Friends" }, { "g", "Guild" } }
local SCOPES = { { "w", "World" }, { "b", "BGs" }, { "all", "Total" } }
local KILL_TIPS = {
    b = "Kills where the last hit was theirs, all time, from the game's Statistics tab. Honorable kills are not counted in battlegrounds: most of those are somebody else's.",
    all = "World PvP kills and battleground killing blows together.",
}
local COLS = {
    { key = "rank", title = "#", x = 4, w = 24 },
    { key = "name", title = "Player", x = 32, w = 138, sort = "name" },
    { key = "level", title = "Lvl", x = 174, w = 30, sort = "level" },
    -- (wide enough for "Killing blows", its heading in battlegrounds)
    { key = "k", title = "Kills", x = 208, w = 92, sort = "k", tip = "World honorable kills, all time: the game's own count from the Statistics tab, so kills from before the addon are in." },
    { key = "d", title = "Deaths", x = 304, w = 52, sort = "d", tip = "Deaths to players, all time, from the game's Statistics tab. Battlegrounds: its count for each battleground, added up. World PvP: its total of deaths to players, less those." },
    { key = "kd", title = "K / D", x = 360, w = 50, sort = "kd", tip = "Kills per death. All time when the game counts both; otherwise from what the addon has recorded." },
    { key = "kb", title = "Killing blows", x = 414, w = 86, sort = "kb", tip = "Kills where the last hit was theirs, since the addon was installed (the game's own count for the world includes mobs)." },
    { key = "bs", title = "Best streak", x = 504, w = 76, sort = "bs", tip = "Most kills in a row without dying." },
    { key = "o", title = "Outnumbered", x = 584, w = 88, sort = "o", tip = "Fights won against more enemy players than they had on their side." },
    { key = "u", title = "Players killed", x = 676, w = 84, sort = "u", tip = "Different players killed." },
    { key = "dk", title = "Crimes", x = 764, w = 70, sort = "dk", tip = "Crimes are dishonorable kills: of players so far below their level that the kill gave no honor. Counted since the addon was installed, and only when the killing blow was theirs." },
}
local ROWS, ROW_H, TOP = 13, 22, 62
local POST_ROWS = 5 -- players in a post to chat
local POST_GAP = 0.4 -- seconds between the lines of a post, so they arrive in order
local CLICK_ONLY = { SAY = true, YELL = true, CHANNEL = true }
local posting = false
local EXTRA = { dk = "%d crimes", bs = "best streak %d", o = "%d won outnumbered", u = "%d players killed", kb = "%d killing blows" }
local SORT_NAMES = { k = "kills", d = "deaths", kd = "kills per death", kb = "killing blows", bs = "best streak", o = "fights won outnumbered", u = "players killed", dk = "crimes", name = "name", level = "level" }
-- where a post may go: the kind of chat the chat box is set to
local CHATS = { SAY = "say", YELL = "yell", PARTY = "party", RAID = "raid", GUILD = "guild chat", OFFICER = "officer chat", INSTANCE_CHAT = "instance chat", WHISPER = "a whisper", CHANNEL = "a channel" }

local pane
local group, scope, sort, rev, offset, search = "all", "w", "k", false, 0, ""
local list = {}

local function buildRow(i)
    local row = CreateFrame("Button", nil, pane)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, -TOP - (i - 1) * ROW_H)
    if i % 2 == 0 then
        local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
        stripe:SetAllPoints()
    end
    row.mine = W.fill(row, "BORDER", W.ACCENT, 0.22) -- my own row
    row.mine:SetAllPoints()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", COLS[2].x, 0)
    row.f = {}
    for _, col in ipairs(COLS) do
        local fs = W.label(row, "GameFontHighlightSmall")
        fs:SetPoint("LEFT", col.x + (col.key == "name" and 20 or 0), 0)
        fs:SetWidth(col.w - (col.key == "name" and 20 or 0))
        row.f[col.key] = fs
    end
    row:SetScript("OnEnter", function(self)
        local p = self.player
        if not p then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(p.name)
        local from = p.me and "You" or ((p.friend and p.guild) and "Friend, guild member" or (p.friend and "Friend" or "Guild member"))
        GameTooltip:AddLine(from, 0.8, 0.8, 0.8)
        for _, s in ipairs(SCOPES) do
            local n = p[s[1]]
            if not n then
                -- (nothing for this one)
            elseif s[1] == "b" then
                GameTooltip:AddLine(("%s: %d killing blows, %d deaths"):format(s[2], n.k, n.d), 1, 1, 1)
            else
                GameTooltip:AddLine(("%s: %d kills (%d killing blows), %d deaths"):format(s[2], n.k, n.kb, n.d), 1, 1, 1)
            end
        end
        GameTooltip:AddLine("Shift-click to put this in the chat box", 0.6, 0.6, 0.6)
        if not p.me then
            local ago = U.Ago(p.t, time())
            GameTooltip:AddLine(ago == "now" and "Numbers from just now" or ("Numbers from " .. ago .. " ago"), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- shift-click: this player's line into the chat box, as with an item link
    row:SetScript("OnClick", function(self)
        if self.player and U.True(U.Call(_G.IsShiftKeyDown)) then Board.Link(Board.Line(self.player)) end
    end)
    return row
end

function Board:Build(frame)
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()
    local function pick(set)
        return function(key)
            if set == "group" then group = key else scope = key end
            offset = 0
            Board:Refresh()
        end
    end
    pane.groups = W.choice(pane, GROUPS, W.SUB, 70, pick("group"))
    pane.scopes = W.choice(pane, SCOPES, W.SUB + 3 * 74 + 20, 70, pick("scope"))
    W.tip(pane.groups.all, "Friends and guild", "Everyone: your friends and your guild.")
    W.tip(pane.scopes.w, "World PvP")
    W.tip(pane.scopes.b, "Battlegrounds", "Killing blows only: honorable kills there are mostly somebody else's.")
    W.tip(pane.scopes.all, "Total", "World PvP and battlegrounds together.")
    pane.status = W.label(pane, "GameFontDisableSmall")
    pane.status:SetPoint("LEFT", frame, "BOTTOMLEFT", 14, 21) -- in the window's footer

    local post = W.button(pane, "Post to chat", 110, 22)
    post:SetSize(110, 24)
    post:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 9) -- the footer, on the right
    post:SetScript("OnClick", function() Board:Post() end)
    post:SetScript("OnEnter", function(self)
        self.hover(true)
        local _, _, where = Board.Chat()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Post to chat")
        GameTooltip:AddLine(("Sends the top %d of this board, as it is ranked now, to %s: wherever your chat box is set to talk. Shift-click a player for just their line."):format(POST_ROWS, where or "chat"), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    post:SetScript("OnLeave", function(self) self.hover(false); GameTooltip:Hide() end)

    local head = CreateFrame("Frame", nil, pane)
    head:SetSize(W.WIDTH - 24, 20)
    head:SetPoint("TOPLEFT", 0, -TOP + 24)
    local rule = W.fill(head, "BORDER", W.LINE)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    pane.heads = {}
    for _, col in ipairs(COLS) do
        local h = CreateFrame("Button", nil, head)
        h:SetSize(col.w, 20)
        h:SetPoint("LEFT", head, "LEFT", col.x, 0)
        h.label = W.label(h, "GameFontNormalSmall", W.DIM)
        h.label:SetPoint("LEFT")
        h.col = col
        if col.sort then
            h:SetScript("OnClick", function() Board.Sort(col.sort); Board:Refresh() end)
            h:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                local bgKills = scope == "b" and col.key == "k"
                GameTooltip:AddLine(bgKills and "Killing blows" or col.title)
                local text = (col.key == "k" and KILL_TIPS[scope]) or col.tip
                if text then GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true) end
                GameTooltip:AddLine("Click to rank by this, again to reverse", 0.6, 0.6, 0.6)
                GameTooltip:Show()
            end)
            h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        pane.heads[#pane.heads + 1] = h
    end

    pane.rows = {}
    for i = 1, ROWS do pane.rows[i] = buildRow(i) end
    pane.note = W.label(pane, "GameFontDisable")
    pane.note:SetPoint("TOP", 0, -TOP - 3 * ROW_H)
    pane.note:SetJustifyH("CENTER")
    return pane
end

-- a click on a column: rank by it, a second click turns the order round
function Board.Sort(key)
    if sort == key then rev = not rev else sort, rev = key, false end
    offset = 0
end

function Board:Scroll(delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #list - ROWS)))
    self:Refresh()
end

-- what the cells of a row say: { rank =, name =, k =, ... } (also for the tests)
function Board.Cells(p, rank, sc)
    local s = p[sc]
    return {
        rank = tostring(rank), name = p.name, level = p.level and tostring(p.level) or "?",
        k = tostring(s.k), d = tostring(s.d), kb = tostring(s.kb), bs = tostring(s.bs), o = tostring(s.o), u = tostring(s.u),
        dk = tostring(s.dk or 0),
        kd = s.d > 0 and ("%.2f"):format((s.rk or s.k) / s.d) or ((s.rk or s.k) > 0 and "flawless" or "-"),
    }
end

function Board.SearchText() return search end

-------------------------------------------------------------------------------
-- Into chat
-------------------------------------------------------------------------------
local function scopeName() return scope == "b" and "Battlegrounds" or (scope == "all" and "Total" or "World PvP") end

-- "#2 Ann - 221 kills, 65 deaths, K/D 3.40, 4 crimes" (and the column ranked by, when it is another).
-- Crimes always (kills of players too low to give honor are no boast), but
-- not for battlegrounds, which match players by level: none happen there.
function Board.Standing(p)
    local c = Board.Cells(p, p.rank or 0, scope)
    local s = p[scope]
    local text = ("#%s %s - %s %s, %s %s"):format(c.rank, p.name, c.k,
        scope == "b" and (s.k == 1 and "killing blow" or "killing blows") or (s.k == 1 and "kill" or "kills"),
        c.d, s.d == 1 and "death" or "deaths")
    if s.d > 0 then text = text .. ", K/D " .. c.kd end
    local dk = s.dk or 0
    if scope ~= "b" then text = text .. ", " .. dk .. (dk == 1 and " crime" or " crimes") end
    if sort ~= "dk" and EXTRA[sort] and not (scope == "b" and sort == "kb") then text = text .. ", " .. EXTRA[sort]:format(s[sort] or 0) end
    return text
end

-- one player's line, for the chat box
function Board.Line(p)
    return ("Marked for Death, %s: %s"):format(scopeName(), Board.Standing(p))
end

-- the lines of a post: a heading, then the top players as the board is ranked now
function Board.Lines()
    local all = Board:List()
    local group_ = group == "f" and "friends" or (group == "g" and "guild" or "friends and guild")
    local lines = { ("Marked for Death - %s leaderboard (%s), by %s:"):format(scopeName(), group_,
        (scope == "b" and sort == "k") and "killing blows" or SORT_NAMES[sort] or sort) }
    for i = 1, math.min(POST_ROWS, #all) do lines[#lines + 1] = Board.Standing(all[i]) end
    return lines
end

-- where the chat box is set to talk: chat type, target, and that in words
function Board.Chat()
    local box = U.Call(_G.ChatEdit_GetActiveWindow)
    if type(box) ~= "table" then box = _G.DEFAULT_CHAT_FRAME and _G.DEFAULT_CHAT_FRAME.editBox end
    local kind = type(box) == "table" and U.Str(U.Call(box.GetAttribute, box, "chatType")) or nil
    if not kind or not CHATS[kind] then return nil end
    local target
    if kind == "WHISPER" then target = U.Str(U.Call(box.GetAttribute, box, "tellTarget")) end
    if kind == "CHANNEL" then target = U.Call(box.GetAttribute, box, "channelTarget") end
    if (kind == "WHISPER" or kind == "CHANNEL") and not target then return nil end
    return kind, target, CHATS[kind] .. (kind == "WHISPER" and (" to " .. target) or "")
end

-- text into the chat box at the cursor; the box is opened when it is not
function Board.Link(text)
    local box = U.Call(_G.ChatEdit_GetActiveWindow)
    if type(box) == "table" then
        U.Call(box.Insert, box, text)
    elseif _G.ChatFrame_OpenChat then
        U.Call(_G.ChatFrame_OpenChat, text)
    else
        ns.Print(text)
    end
end

function Board:Post()
    local kind, target, where = Board.Chat()
    if not kind then
        ns.Print("Pick where to talk in your chat box first (say, party, guild, a whisper ...), then post.")
        return
    end
    if posting then return end -- the last post is still going out
    -- Lines sent in the same instant can arrive in any order, so each goes out
    -- a moment after the one before. Say, yell and channels are the exception:
    -- the game only lets those be sent by the click itself.
    local lines = Board.Lines()
    local gap = CLICK_ONLY[kind] and 0 or POST_GAP
    for i, line in ipairs(lines) do
        if gap == 0 or i == 1 then
            U.Call(_G.SendChatMessage, line, kind, nil, target)
        else
            posting = true
            C_Timer.After((i - 1) * gap, function()
                U.Call(_G.SendChatMessage, line, kind, nil, target)
                if i == #lines then posting = false end
            end)
        end
    end
    ns.Print("Leaderboard posted to " .. where .. ".")
end

function Board:Search(text)
    search, offset = U.Trim(text or ""):lower(), 0
    self:Refresh()
end

-- The ranked players that match the search, each with .rank: the place on the
-- whole board, which a search does not change. Also returns how many there
-- are in all.
function Board:List()
    local all, out = Social:Board(group, scope, sort, rev), {}
    for i, p in ipairs(all) do
        p.rank = i
        if search == "" or p.name:lower():find(search, 1, true) or (p.class and p.class:lower():find(search, 1, true)) then
            out[#out + 1] = p
        end
    end
    return out, #all
end

function Board:Refresh()
    if not pane or not pane:IsShown() then return end
    W.setActive(pane.groups, group)
    W.setActive(pane.scopes, scope)
    local total
    list, total = self:List()
    offset = math.max(0, math.min(offset, math.max(0, #list - ROWS)))
    for _, h in ipairs(pane.heads) do
        local on = h.col.sort == sort
        local title = h.col.title
        if scope == "b" and h.col.key == "k" then title = "Killing blows" end
        if scope == "b" and h.col.key == "kb" then h:Hide() else h:Show() end
        h.label:SetText(title .. (on and (rev and "  ^" or "  v") or ""))
        if on then h.label:SetTextColor(1, 1, 1) else h.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
    end
    local others = total - 1
    pane.status:SetText(others .. (others == 1 and " other player" or " other players"))
    if #list == 0 then
        pane.note:SetText("Nobody matches that search.")
        pane.note:Show()
    elseif others == 0 then
        pane.note:SetText("Nobody else here yet.\nFriends and guild members who run Marked for Death show up on this board.")
        pane.note:Show()
    else
        pane.note:Hide()
    end
    for i, row in ipairs(pane.rows) do
        local p = list[offset + i]
        row.player = p
        if p then
            local cells = Board.Cells(p, p.rank, scope)
            for key, fs in pairs(row.f) do fs:SetText((scope == "b" and key == "kb") and "" or cells[key]) end
            local c = p.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class]
            if c then row.f.name:SetTextColor(c.r, c.g, c.b) else row.f.name:SetTextColor(1, 1, 1) end
            local tc = p.class and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[p.class]
            if tc then
                row.icon:SetTexture(W.CLASS_ICONS)
                row.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
                row.icon:Show()
            else
                row.icon:Hide()
            end
            if p.me then row.mine:Show() else row.mine:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
end
