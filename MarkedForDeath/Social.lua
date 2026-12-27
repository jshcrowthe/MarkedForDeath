-- Marked for Death - Social.lua
-- The leaderboard's data: my numbers go to friends and guild members who run
-- the addon, and theirs are kept in db.board.
--
-- Over the wire (addon messages, prefix "MFD", one message per player):
--   S1;n=Name;c=ROGUE;l=60;w=k,d,kb,bs,o,u,rk,dk;b=k,d,kb,bs,o,u,rk,dk[;i=mark][;q=1]
--     w = world PvP, b = battlegrounds, each:
--       k kills, d deaths, kb killing blows, bs best streak (kills in a row
--       without a death), o fights won outnumbered, u different players killed,
--       rk the kills to set against d for kills per death (see Data:Score),
--       dk dishonorable kills (of players too low to give honor)
--     q=1 asks for the receiver's numbers in return (sent at login)
--     i= the sender's mark for this session (MARK, below): my own messages,
--       coming back on the guild channel, are known by it
--   R1;n=Name;c=..;l=..;w=..;b=..;t=1797438939;i=mark
--     a relay, guild channel only: the numbers I hold for another guild
--     member, and when they were theirs (t). So the guild's board fills in for
--     someone who was never on at the same time as that member: when a guild
--     member says hello, those who are on pass along what they hold. Each
--     waits a few seconds, a different time for everyone, and leaves out any
--     member somebody else has passed along meanwhile, so a hello is answered
--     with about one copy of the list, not one per player. The one who said
--     hello does the same a little later, with whatever nobody passed along
--     in the meantime: what they hold that the others do not, or hold newer.
-- Sent on the guild channel, as a whisper to each online friend, and to
-- Battle.net friends who are in the game. Received numbers are only kept from
-- the guild channel or from someone on a friends list.
--   db.board[key] = { name, class, level, w = {..}, b = {..}, t = when,
--     g = the guild it came through, f = true (friend) | "bn" (Battle.net friend) }
local _, ns = ...
local U, Data = ns.U, ns.Data

local Social = {}
ns.Social = Social

local PREFIX = "MFD"
local FIELDS = { "k", "d", "kb", "bs", "o", "u", "rk", "dk" }
local MAX_FRIENDS = 50     -- whispers per broadcast
local REPLY_GUILD, REPLY_ONE = 30, 10 -- seconds between answers to the guild / to one player
local MAX = 9999999
local RELAY_WAIT = { 2, 10 } -- seconds to wait before passing the guild's numbers along (a random time between)
local HELLO_WAIT = { 12, 18 } -- the same after my own hello: longer, so those already on go first
local HEARD = 30             -- seconds a pass by somebody else counts as just made
local RELAY_EVERY = 60       -- at most one such pass per this many seconds
local RELAY_MAX = 60         -- members per pass, the most recently heard from first
local RELAY_AGE = 30 * 86400 -- numbers older than this are not passed along any more

local outbox, lastSent, answered = {}, nil, {}
local due = {}      -- key -> { how =, to =, at = }: an ask that came too soon after my last answer, answered at
local answer
local relayAt, relayed, pending = nil, nil, nil -- when to pass along, when I last did, key -> true still to send
local heard = {}    -- key -> { t = how new the numbers somebody just passed along were, at = when }
local owed = false  -- my own pass after login, still to be planned (the guild has no name yet)
local untagged = {} -- key -> true: came over the guild channel before the game knew my guild's name

-------------------------------------------------------------------------------
-- Who I am, who my friends are
-------------------------------------------------------------------------------
-- The game can name me differently in different places (UnitName gives one
-- form, the sender of an addon message another), so my own messages are known
-- by a mark made up for this session, and the name they arrive under is the
-- one I go by on the board: db.myNames[my id (Data.Me)] = that name. Older
-- versions kept it by UnitName, which characters of one name share: that one
-- is only taken by the character that has the old history (Data:Claim).
local MARK = ("%06x"):format(math.random(0, 0xffffff))
local function unitName() return U.Str(U.Call(_G.UnitName, "player")) end
local function myName()
    local name = unitName()
    local names = Data.db and type(Data.db.myNames) == "table" and Data.db.myNames
    if not names or not name then return name end
    local me = Data.Me()
    local known = me and names[me] or ((not me or Data.db.legacy == me) and names[name])
    return known or name
end
local function isMe(key)
    return key ~= nil and (key == U.Key(myName()) or key == U.Key(unitName()))
end
local function myGuild() return U.Str(U.Call(_G.GetGuildInfo, "player")) end
Social.MyName, Social.IsMe = myName, isMe

-- One of my own messages came back (it has my mark) under this name: it is
-- the one I go by. Guild and group messages both teach it, so a character in
-- no guild knows it too once it is in a group.
function Social.Learn(sender)
    sender = Social.Short and Social.Short(sender) or U.Str(sender)
    local mine = Data.Me() or unitName()
    if not sender or not mine or type(Data.db.myNames) ~= "table" or Data.db.myNames[mine] == sender then return end
    Data.db.myNames[mine] = sender
    Data.db.board[U.Key(sender)] = nil
    if ns.Board then ns.Board:Refresh() end
end

-- For the first seconds after login the game does not know my guild's name,
-- and that is just when the answers to my hello arrive. They are filed under
-- the guild as soon as it has a name.
local function tagGuild()
    if not next(untagged) then return end
    local guild = myGuild()
    if not guild then return end
    for key in pairs(untagged) do
        local e = Data.db.board[key]
        if e then e.g = guild end
    end
    untagged = {}
    Social.rev = (Social.rev or 0) + 1
end

-- "Name-MyRealm" -> "Name"; a player of another realm keeps the realm
function Social.Short(name)
    name = U.Str(name)
    if not name then return nil end
    local who, realm = name:match("^(.-)%-([^%-]+)$")
    if not who then return name end
    local mine = U.Str(U.Call(_G.GetNormalizedRealmName)) or U.Str(U.Call(_G.GetRealmName))
    if mine and realm:gsub("[%s%-]", "") == mine:gsub("[%s%-]", "") then return who end
    return name
end

-- One name, however the game writes it: the friends list and the unit
-- functions say "Name-Realm", chat and addon messages may say "Name Realm"
-- (on some servers the realm reads as a surname), and my own realm can be
-- left off. -> "name realm", or "name" on my realm.
function Social.Same(name)
    name = U.Key(name)
    if not name then return nil end
    name = name:gsub("%-", " "):gsub("%s+", " ")
    local realm = U.Key(U.Str(U.Call(_G.GetNormalizedRealmName)) or U.Str(U.Call(_G.GetRealmName)))
    if realm then
        realm = realm:gsub("[%s%-]", "")
        local who, r = name:match("^(.+) (%S+)$")
        if who and r == realm then name = who end
    end
    return name
end

-- every friend's key -> true, looked up by Social.Same (so any spelling of the
-- name finds them)
local function sameSet()
    return setmetatable({}, { __index = function(t, k) return k ~= nil and rawget(t, Social.Same(k) or "") or nil end })
end

-- online character friends: { { name = , key = } }, and every friend's key -> true
local function friends()
    local online, all = {}, sameSet()
    local F = _G.C_FriendList
    local n = F and U.Num(U.Call(F.GetNumFriends)) or 0
    for i = 1, n do
        local info = U.Call(F.GetFriendInfoByIndex, i)
        local name = type(info) == "table" and U.Str(info.name)
        if name then
            local key = U.Key(Social.Short(name))
            rawset(all, Social.Same(name), true)
            if U.True(info.connected) then online[#online + 1] = { name = name, key = key } end
        end
    end
    return online, all, n
end

-- Battle.net friends playing this game: { { id = game account, name = character } }
local function bnFriends()
    local out = {}
    local B = _G.C_BattleNet
    local n = B and U.Num(U.Call(_G.BNGetNumFriends)) or 0
    for i = 1, n do
        local acc = U.Call(B.GetFriendAccountInfo, i)
        local g = type(acc) == "table" and acc.gameAccountInfo
        if type(g) == "table" and U.True(g.isOnline) and U.Str(g.clientProgram) == "WoW"
            and (not _G.WOW_PROJECT_ID or U.Num(g.wowProjectID) == _G.WOW_PROJECT_ID) then
            local id, name = U.Num(g.gameAccountID), U.Str(g.characterName)
            if id and name then out[#out + 1] = { id = id, name = name } end
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- My numbers
-------------------------------------------------------------------------------
function Social:Mine()
    return {
        name = myName() or "Me", me = true,
        class = U.Str(select(2, U.Call(_G.UnitClass, "player"))),
        level = U.Num(U.Call(_G.UnitLevel, "player")),
        w = Data:Score("w", true), b = Data:Score("b", true), t = time(),
    }
end

local function pack(s)
    local out = {}
    for i, f in ipairs(FIELDS) do out[i] = s[f] or 0 end
    return table.concat(out, ",")
end

function Social.Encode(p, ask)
    local parts = { "S1", "n=" .. p.name }
    if p.class then parts[#parts + 1] = "c=" .. p.class end
    if p.level then parts[#parts + 1] = "l=" .. p.level end
    parts[#parts + 1] = "w=" .. pack(p.w)
    parts[#parts + 1] = "b=" .. pack(p.b)
    if p.me then parts[#parts + 1] = "i=" .. MARK end
    if ask then parts[#parts + 1] = "q=1" end
    return table.concat(parts, ";")
end

local function unpackScore(text)
    local s, i = {}, 0
    for n in (text or ""):gmatch("[^,]+") do
        i = i + 1
        local v = tonumber(n)
        if not v or v < 0 or v > MAX or v ~= math.floor(v) then return nil end
        if FIELDS[i] then s[FIELDS[i]] = v end -- (more than we know: a newer version's, the ones we know still count)
    end
    if i < #FIELDS then return nil end
    return s
end

-- the player a message describes, or nil when it is not one of ours / is malformed
function Social.Decode(text)
    local head = type(text) == "string" and text:sub(1, 3)
    if head ~= "S1;" and head ~= "R1;" then return nil end
    local f = {}
    for k, v in text:gmatch(";(%a+)=([^;]*)") do f[k] = v end
    local w, b = unpackScore(f.w), unpackScore(f.b)
    local name = f.n and U.Trim(f.n)
    if not w or not b or not name or name == "" or #name > 48 or name:find("|", 1, true) then return nil end
    local level = tonumber(f.l)
    return {
        name = name, w = w, b = b, ask = f.q == "1", mine = f.i == MARK,
        relay = head == "R1;", t = tonumber(f.t),
        class = f.c and f.c:match("^%u+$") and #f.c <= 20 and f.c or nil,
        level = level and level >= 1 and level <= 999 and math.floor(level) or nil,
    }
end

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------
-- what is sent, in order of how urgent (first: a number, the higher the sooner; true
-- is the most urgent, a call for help), and in the order queued within that.
-- SOON: what is about a fight going on now (a groupmate's kill, a sighting, an
-- event), which must not wait behind the leaderboard's numbers and relays.
-- mine: my own numbers, of which only the newest to each place is worth sending.
local URGENT, SOON = 2, 1
Social.SOON = SOON
local function queue(how, to, text, first, mine)
    local m = { how = how, to = to, text = text, prio = first == true and URGENT or tonumber(first) or 0, mine = mine }
    if mine then
        for i = #outbox, 1, -1 do
            local o = outbox[i]
            if o.mine and o.how == how and o.to == to then table.remove(outbox, i) end
        end
    end
    local at = #outbox + 1
    while at > 1 and outbox[at - 1].prio < m.prio do at = at - 1 end
    table.insert(outbox, at, m)
end
Social.Queue, Social.Friends, Social.BNFriends, Social.MARK = queue, friends, bnFriends, MARK -- also for Bounty.lua

-- The game lets an addon send a burst of about 10 messages, then about 1 a second,
-- and drops (or refuses) the rest. Spend no more than that: a budget that fills
-- back up at that rate. A message the game refuses for being too fast goes back
-- to the front of the line and waits a moment; anything else refused is dropped.
local BURST, PER_SECOND = 8, 1
local budget, budgetAt, waitUntil = BURST, nil, 0
local RETRIES = 5
-- Enum.SendAddonMessageResult: too many, too fast (on the addon, or on the channel)
local THROTTLED = { [3] = true, [8] = true }
local function refused(result)
    if result == nil or result == true or result == 0 then return false end
    if result == false then return "dropped" end
    if type(result) == "number" then return THROTTLED[result] and "throttled" or "dropped" end
    return false
end
function Social.Budget() return budget end -- (for the tests)
function Social.Refill() budget, budgetAt, waitUntil = BURST, nil, 0 end -- (for the tests: time stands still there)

function Social:Pump()
    if owed and myGuild() then
        owed = false
        self:PlanRelay(nil, HELLO_WAIT)
    end
    if relayAt and GetTime() >= relayAt then self:Relay() end
    local now = GetTime()
    for key, d in pairs(due) do
        if now >= d.at then due[key] = nil; answer(d.how, d.to, key) end
    end
    budget = math.min(BURST, budget + (budgetAt and math.max(0, now - budgetAt) * PER_SECOND or 0))
    budgetAt = now
    if budget < 1 or now < waitUntil then return end
    local m = table.remove(outbox, 1)
    if not m then return end
    local result
    if m.how == "BN" then
        result = U.Call(_G.BNSendGameData, m.to, PREFIX, m.text)
    else
        local C = _G.C_ChatInfo
        result = U.Call(C and C.SendAddonMessage, PREFIX, m.text, m.how, m.to)
    end
    budget = budget - 1
    if refused(result) == "throttled" then
        m.tries = (m.tries or 0) + 1
        if m.tries <= RETRIES then table.insert(outbox, 1, m) end
        budget, waitUntil = 0, now + 1
    end
end

-- My numbers to the guild and to every friend who is on. ask: theirs in return.
function Social:Broadcast(ask)
    local text = Social.Encode(self:Mine(), ask)
    lastSent = Social.Encode(self:Mine())
    -- (a hello asks for theirs too: nothing newer of mine takes its place)
    local mine = not ask
    if U.InGuild() then queue("GUILD", nil, text, nil, mine) end
    local online = friends()
    for i, f in ipairs(online) do
        if i > MAX_FRIENDS then break end
        queue("WHISPER", f.name, text, nil, mine)
    end
    for _, f in ipairs(bnFriends()) do queue("BN", f.id, text, nil, mine) end
end

-- At login: my numbers, a request for everyone else's, and then what I hold
-- of the guild for those who are on (they may never have met those members).
function Social:Hello()
    self:Broadcast(true)
    if U.InGuild() then owed = true end
end

-- every half minute: tell the others when my numbers have changed
function Social:Tick()
    tagGuild()
    if U.True(U.Call(_G.InCombatLockdown)) then return end
    ns.Life:Read() -- the game's own counts are part of my numbers
    if Social.Encode(self:Mine()) ~= lastSent then self:Broadcast() end
end

-- too soon after my last answer there: answered once the wait is over (one
-- answer then covers every ask in between)
answer = function(how, to, key)
    local now, wait = GetTime(), how == "GUILD" and REPLY_GUILD or REPLY_ONE
    if answered[key] and now - answered[key] < wait then
        due[key] = { how = how, to = to, at = answered[key] + wait }
        return
    end
    answered[key] = now
    lastSent = Social.Encode(Social:Mine())
    queue(how, to, lastSent, nil, true)
end

-------------------------------------------------------------------------------
-- Receiving
-------------------------------------------------------------------------------
local function keep(p, via, when)
    local key = U.Key(p.name)
    local board = Data.db.board
    local e = board[key] or {}
    e.name, e.class, e.level = p.name, p.class or e.class, p.level or e.level
    e.w, e.b, e.t = p.w, p.b, when or time()
    if via == "GUILD" then
        local guild = myGuild()
        if guild then e.g = guild else untagged[key] = true end
    end
    if via == "WHISPER" then e.f = e.f or true end
    if via == "BN" then e.f = "bn" end
    board[key] = e
    Social.rev = (Social.rev or 0) + 1
    ns.Debug("leaderboard: numbers from", p.name, via)
    if ns.Board then ns.Board:Refresh() end
    if ns.Compact then ns.Compact:Refresh() end -- its meter
end

-- CHAT_MSG_ADDON
function Social:OnMessage(prefix, text, channel, sender)
    if U.Str(prefix) ~= PREFIX then return end
    text, channel, sender = U.Str(text), U.Str(channel), Social.Short(sender)
    local p = Social.Decode(text)
    if not p or not sender or not channel then return end
    local key = U.Key(sender)
    if p.mine then -- my own guild message: this is what the game calls me
        Social.Learn(sender)
        return
    end
    if isMe(key) then return end
    if p.relay then
        if channel == "GUILD" then self:OnRelay(p) end
        return
    end
    p.name = sender -- the game says who sent it; the message does not get to
    if channel == "GUILD" then
        keep(p, "GUILD")
        heard[key] = { t = math.huge, at = GetTime() } -- they are here themselves
        if pending then pending[key] = nil end
        if p.ask then
            answer("GUILD", nil, "GUILD")
            self:PlanRelay(key)
        end
    elseif channel == "WHISPER" then
        local _, all = friends()
        if not all[key] then return end -- not on my friends list: not kept
        keep(p, "WHISPER")
        if p.ask then answer("WHISPER", sender, key) end
    end
end

-- A guild member's numbers, passed along by another member. Kept when newer
-- than what I hold; never about me. What the member sends themselves always
-- wins (that is stamped with now).
function Social:OnRelay(p)
    local key = U.Key(p.name)
    local now = time()
    if not key or isMe(key) or not p.t or p.t > now + 300 or p.t < now - RELAY_AGE then return end
    local e = Data.db.board[key]
    local h = heard[key]
    if not h or h.t <= p.t or GetTime() - h.at > HEARD then heard[key] = { t = p.t, at = GetTime() } end
    if pending and e and (e.t or 0) <= p.t then pending[key] = nil end -- somebody has passed these along already
    if e and (e.t or 0) >= p.t then
        -- nothing new, but a row saved without my guild (see tagGuild) is filed under it
        local guild = myGuild()
        if e.g == nil or (guild and e.g ~= guild) then
            untagged[key] = true
            tagGuild()
            if ns.Board then ns.Board:Refresh() end
        end
        return
    end
    keep(p, "GUILD", p.t)
end

-- A guild member said hello (or I did: then asker is nil): in a few seconds,
-- pass along what I hold of the guild. Not of the asker, who knows their own,
-- and not what somebody else has passed along just now, as new or newer.
function Social:PlanRelay(asker, wait)
    local now = GetTime()
    wait = wait or RELAY_WAIT
    if relayAt or (relayed and now - relayed < RELAY_EVERY) then return end
    tagGuild()
    local guild, list = myGuild(), {}
    for key, e in pairs(Data.db.board) do
        local h = heard[key]
        local just = h and now - h.at <= HEARD and h.t >= (e.t or 0)
        if key ~= asker and not just and e.g ~= nil and e.g == guild and (e.t or 0) >= time() - RELAY_AGE then list[#list + 1] = key end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b) return (Data.db.board[a].t or 0) > (Data.db.board[b].t or 0) end)
    pending = {}
    for i = 1, math.min(RELAY_MAX, #list) do pending[list[i]] = true end
    relayAt = now + wait[1] + math.random() * (wait[2] - wait[1])
end

-- the wait is over: send whatever nobody else has sent meanwhile
function Social:Relay()
    local todo = pending
    relayAt, pending, relayed = nil, nil, GetTime()
    if not todo then return end
    local keys = {}
    for key in pairs(todo) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local e = Data.db.board[key]
        if e and type(e.w) == "table" and type(e.b) == "table" then
            local text = Social.Encode({ name = e.name, class = e.class, level = e.level, w = e.w, b = e.b })
            queue("GUILD", nil, "R1" .. text:sub(3) .. ";t=" .. (e.t or 0) .. ";i=" .. MARK)
        end
    end
end

-- BN_CHAT_MSG_ADDON: from a Battle.net friend's game account
function Social:OnBNMessage(prefix, text, _, id)
    if U.Str(prefix) ~= PREFIX then return end
    id = U.Num(id)
    local p = Social.Decode(U.Str(text))
    if not p or not id then return end
    for _, f in ipairs(bnFriends()) do
        if f.id == id then
            p.name = f.name
            if p.mine or isMe(U.Key(p.name)) then return end
            keep(p, "BN")
            if p.ask then answer("BN", id, "bn" .. id) end
            return
        end
    end
end

-- FRIENDLIST_UPDATE, PLAYER_GUILD_UPDATE, GUILD_ROSTER_UPDATE: who is a friend
-- or in my guild decides who is on the board, and neither is known at once
-- after login. Shown again only when that has changed (the guild roster
-- updates often).
local listsSeen
function Social:ListsChanged()
    local _, all = friends()
    local keys = {}
    for k in pairs(all) do keys[#keys + 1] = k end
    table.sort(keys)
    local now = (myGuild() or "-") .. "|" .. table.concat(keys, ",")
    if now == listsSeen then return end
    listsSeen = now
    tagGuild()
    Social.rev = (Social.rev or 0) + 1
    if ns.Board then ns.Board:Refresh() end
    if ns.Compact then ns.Compact:Refresh() end
end

function Social:Init()
    if type(Data.db.board) ~= "table" then Data.db.board = {} end
    if type(Data.db.myNames) ~= "table" then Data.db.myNames = {} end
    -- rows of my own, kept by a version that did not know my other name
    for _, n in pairs(Data.db.myNames) do Data.db.board[U.Key(n) or ""] = nil end
    local C = _G.C_ChatInfo
    U.Call(C and C.RegisterAddonMessagePrefix, PREFIX)
end

-------------------------------------------------------------------------------
-- The board
-------------------------------------------------------------------------------
-- World PvP and battlegrounds as one: everything added up (the best streak is
-- the better of the two). Kills are then world kills plus battleground
-- killing blows.
function Social.Combined(w, b)
    local s = {}
    for _, f in ipairs(FIELDS) do s[f] = (w[f] or 0) + (b[f] or 0) end
    s.bs = math.max(w.bs or 0, b.bs or 0)
    s.rk = (w.rk or w.k or 0) + (b.rk or b.k or 0)
    return s
end

-- kills per death; with no deaths, the kills themselves
function Social.Ratio(s) return (s.rk or s.k) / math.max(1, s.d) end

local function value(row, scope, key)
    if key == "name" then return row.name:lower() end
    if key == "level" then return row.level or 0 end
    if key == "kd" then return Social.Ratio(row[scope]) end
    return row[scope][key] or 0
end

-- The players to show, best first, me among them.
--   group  "all" friends and guild | "f" friends | "g" guild
--   scope  "w" world PvP | "b" battlegrounds | "all" both together
--   sort   a FIELDS key, "kd", "name" or "level" (default kills): numbers high
--          first, names A to Z; rev turns that round
function Social:Board(group, scope, sort, rev)
    tagGuild()
    local rows = { self:Mine() }
    local guild = myGuild()
    local _, friendKeys, known = friends()
    local mine = U.Key(rows[1].name)
    for key, e in pairs(Data.db.board or {}) do
        local g = e.g ~= nil and e.g == guild
        -- a character friend I have since removed is dropped (when the list has loaded)
        local f = e.f == "bn" or (e.f and (known == 0 or friendKeys[key])) or false
        local show = (group == "g" and g) or (group == "f" and f) or (group ~= "g" and group ~= "f" and (g or f))
        if show and key ~= mine and not isMe(key) and type(e.w) == "table" and type(e.b) == "table" then
            rows[#rows + 1] = { name = e.name, class = e.class, level = e.level, w = e.w, b = e.b, t = e.t, guild = g, friend = f and true or false }
        end
    end
    for _, r in ipairs(rows) do r.all = Social.Combined(r.w, r.b) end
    sort = sort or "k"
    table.sort(rows, function(a, b)
        local va, vb = value(a, scope, sort), value(b, scope, sort)
        if va ~= vb then
            local first
            if sort == "name" then first = va < vb else first = va > vb end
            if rev then return not first end
            return first
        end
        if a[scope].k ~= b[scope].k then return a[scope].k > b[scope].k end
        if a[scope].kb ~= b[scope].kb then return a[scope].kb > b[scope].kb end
        return a.name:lower() < b.name:lower()
    end)
    return rows
end
