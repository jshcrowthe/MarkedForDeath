-- Marked for Death - Bounty.lua
-- Bounties and kill on sight, shared with friends and guild members who run
-- the addon: the wanted list, and its tab in the window.
--
-- An entry is put up by one player (its owner) on one enemy player:
--   a bounty        open until somebody kills them (claims it) or it runs out;
--                   may carry a reward, which is only words ("50g", "a pint")
--   kill on sight   stays up until it runs out or the owner takes it down
--   watch           just mine: never sent anywhere, never runs out (what
--                   adding a player by hand makes, /mfd add)
-- or by one player on a whole enemy guild:
--   guild kill on sight  (kind "g", n = the guild's name) as kill on sight,
--                   for every member of that guild (Enemies > Guilds, /mfd kosguild)
-- Bounties and kill on sight last Settings().wantedDays days (7 by default).
-- Everyone who has the entry is alerted when that player is in sight (in
-- world PvP; setting "wanted"), as for a marked player.
-- Only the owner can change or take down an entry. A bounty is claimed by the
-- killing blow (or a kill made alone, when the game does not say whose blow
-- it was), outside battlegrounds and dungeons. A claim goes to guild chat
-- (setting guildPosts) and tells the owner.
--
--   db.wanted[id] = { id = <owner key>">"<target key> (a guild: ">guild:"<guild key>), n = target,
--     k = "b" bounty | "k" kill on sight | "w" watch (mine only) | "g" guild kill on sight,
--     by = owner, r = reward, t = put up, e = runs out, u = last changed (newest wins),
--     x = true (taken down), cb = claimed by, ct = when, via = "me" | "g" (guild) | "f" (a friend),
--     fa = a guild's faction ("Alliance" | "Horde"; guild names are only unique within one),
--     ch = the character (Data.Me) that put up one of mine, gk = the key of the guild
--     it came from or was put up in (the saved list is the account's: an alt
--     neither owns another character's entries nor passes them to its own guild) }
--
-- Over the wire (prefix "MFD", Social's outbox), one entry per message:
--   W1;n=Target;k=b|k|g;by=Owner;t=..;e=..;u=..[;r=reward][;x=1][;cb=Claimer;ct=..][;fa=Faction][;y=1];i=<mark>
--   (an entry on a guild without fa, from an older version, matches that name in either faction)
--     y=1: passed along by someone else (from the guild channel only)
--   W1;a=q;i=<mark>  at login: what is up? The guild is answered like the
--     leaderboard's relay (each waits a few seconds and leaves out what
--     somebody else has sent meanwhile); a friend gets my own entries.
-- My own entries go to the guild and to every friend who is on. One from a
-- guild member is passed along on the guild channel only, and one from a
-- friend to nobody: a friend's bounty is not shown to my guild.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Bounty = {}
ns.Bounty = Bounty

local PREFIX = "MFD"
local DAY = 86400
Bounty.DAYS = { 1, 3, 7, 14, 30 }
local MAX_DAYS = 31
local KEEP_GONE = DAY     -- a taken down, claimed or run out entry is kept this long (so a late copy cannot bring it back)
local FOREVER = 100 * 365 * DAY -- how long a watch lasts
local CLAIM_HOLD = 2      -- seconds before a kill is claimed: the "you have slain" message may come after the honor one
local FRESH = 600         -- an entry put up this recently is news ("X put a bounty on Y")
local RELAY_WAIT = { 2, 10 }
local RELAY_EVERY = 60
local REPLY_GAP = 10      -- seconds between two answers to the same friend

local relayAt, relayed, pending = nil, nil, nil
local answered = {}       -- friend -> GetTime()
local claims = {}         -- { key =, at = }: kills waiting to be claimed

local function list()
    if type(Data.db.wanted) ~= "table" then Data.db.wanted = {} end
    return Data.db.wanted
end

-- the entries on players, by the player's name key: { [key] = { id, ... } }, for the
-- lookup each enemy seen makes (many a second in a crowd). Built again when anything
-- is added (or the count changes some other way); one taken out is just not found.
local index, indexFor, indexN
local function forget() index = nil end
local function idsFor(key)
    local all, n = list(), 0
    for _ in pairs(all) do n = n + 1 end
    if not index or indexFor ~= all or indexN ~= n then
        index, indexFor, indexN = {}, all, n
        for id, w in pairs(all) do
            local k = w.k ~= "g" and U.Key(w.n)
            if k then index[k] = index[k] or {}; table.insert(index[k], id) end
        end
    end
    return index[key]
end

local function clean(text, max)
    text = U.Trim((U.Str(text) or ""):gsub("[;|\n\r]", ""))
    if text == "" then return nil end
    return text:sub(1, max)
end

local function me() return ns.Social.MyName() or "Me" end
-- an entry's id: one per owner and target (a guild apart from a player of the same name)
local function idOf(by, kind, name)
    return U.Key(by) .. ">" .. (kind == "g" and "guild:" or "") .. U.Key(name)
end
local function same(a, b)
    a, b = U.Key(a), U.Key(b)
    if not a or not b then return false end
    return a == b or a:match("^%S+") == b:match("^%S+")
end
-- (an entry of mine from before characters were told apart is the character's
-- its owner names: by is what that character went by)
local function mine(w)
    local me = Data.Me()
    if w.via == "me" and w.k == "w" then return true end
    if w.via == "me" and w.ch and me then return w.ch == me end
    return ns.Social.IsMe(U.Key(w.by))
end
Bounty.Mine = mine

local FACTIONS = { Alliance = "Horde", Horde = "Alliance" }
-- the key of my own guild, or nil
local function myGuild() return U.Key(U.Str(U.Call(_G.GetGuildInfo, "player"))) end
local function myFaction() return U.Str(U.Call(_G.UnitFactionGroup, "player")) end
-- the faction I fight: the one a guild on kill on sight belongs to
local function enemyFaction() return FACTIONS[myFaction() or ""] end

-- Players of my own faction are never put on kill on sight, a bounty or my
-- watch list: all of it is for enemies. What is known of whose side someone is on:
local UNITS = { "target", "mouseover", "focus" }
for i = 1, 4 do UNITS[#UNITS + 1] = "party" .. i end
for i = 1, 40 do UNITS[#UNITS + 1] = "raid" .. i end
for i = 1, 40 do UNITS[#UNITS + 1] = "nameplate" .. i end

-- the factions of the players the game shows right now that match(unit) accepts
local function shown(match, out)
    for _, unit in ipairs(UNITS) do
        if U.True(U.Call(_G.UnitIsPlayer, unit)) and match(unit) then
            local f = U.Str(U.Call(_G.UnitFactionGroup, unit))
            if f then out[f] = true end
        end
    end
    return out
end

-- A player's faction, or nil when not known: as the game shows them now, as
-- last seen, or mine for a friend or a guild member.
function Bounty.FactionOf(name)
    local key = U.Key(name)
    if not key then return nil end
    local now = shown(function(unit)
        return U.Key(U.Str(U.Call(_G.GetUnitName, unit, true))) == key or U.Key(U.Str(U.Call(_G.UnitName, unit))) == key
    end, {})
    local f = next(now)
    if f then return f end
    local rec = ns.Track.recent[key]
    if rec and U.Str(rec.faction) then return rec.faction end
    local e = Data:Get(key)
    if e and U.Str(e.faction) then return e.faction end
    local _, friends = ns.Social.Friends()
    local board = Data.db.board
    if friends[key] or (board and board[key] and board[key].g) then return myFaction() end
    return nil
end

-- the factions a guild's members are known to be in: { Alliance = true, ... }
-- (two guilds, one on each side, can share a name)
function Bounty.GuildFactions(guild)
    local key = U.Key(guild)
    local out = {}
    if not key then return out end
    if key == myGuild() and myFaction() then out[myFaction()] = true end
    shown(function(unit) return U.Key(U.Str(U.Call(_G.GetGuildInfo, unit))) == key end, out)
    for _, e in pairs(Data.db.players) do
        if U.Key(e.guild) == key and U.Str(e.faction) then out[e.faction] = true end
    end
    return out
end

-- why an entry on this player or guild cannot be, or nil: on my own side
local function ownSide(name, kind)
    local mineF = myFaction()
    if not mineF then return nil end
    if kind == "g" then
        local fs = Bounty.GuildFactions(name)
        if fs[mineF] and not fs[FACTIONS[mineF]] then return "Kill on sight can't be set for guilds from your own faction." end
    elseif Bounty.FactionOf(name) == mineF then
        local what = ({ b = "Bounties", k = "Kill on sight", w = "Watching" })[kind] or "Kill on sight"
        return what .. " can't be set for members of your own faction."
    end
    return nil
end

-- up and wanted: not taken down, not run out, a bounty not claimed yet
function Bounty.Open(w, now)
    now = now or time()
    return not w.x and w.e > now and not (w.k == "b" and w.cb) and true or false
end

local function changed()
    Data.rev = Data.rev + 1
    if ns.UI then ns.UI:Refresh() end
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
function Bounty.Encode(w, relay)
    local parts = { "W1", "n=" .. w.n, "k=" .. w.k, "by=" .. w.by, "t=" .. w.t, "e=" .. w.e, "u=" .. w.u }
    if w.r then parts[#parts + 1] = "r=" .. w.r end
    if w.x then parts[#parts + 1] = "x=1" end
    if w.cb then parts[#parts + 1] = "cb=" .. w.cb .. ";ct=" .. (w.ct or w.u) end
    if w.fa then parts[#parts + 1] = "fa=" .. w.fa end
    if relay then parts[#parts + 1] = "y=1" end
    parts[#parts + 1] = "i=" .. ns.Social.MARK
    local text = table.concat(parts, ";")
    -- (the game refuses a message over 255 bytes: the reward gives way, the rest is needed)
    if #text > 255 and w.r then
        local keep = math.max(0, #w.r - (#text - 255))
        local short = U.Trim(w.r:sub(1, keep)) or ""
        local copy = {}
        for k, v in pairs(w) do copy[k] = v end
        copy.r = short ~= "" and short or nil
        return Bounty.Encode(copy, relay)
    end
    return text
end

local function fields(text)
    local f = {}
    for k, v in text:gmatch(";(%a+)=([^;]*)") do f[k] = v end
    return f
end

-- an entry from a message, or nil when it is not one / is malformed
function Bounty.Decode(text)
    if type(text) ~= "string" or text:sub(1, 3) ~= "W1;" then return nil end
    local f = fields(text)
    local n, by = clean(f.n, 48), clean(f.by, 48)
    local t, e, u = tonumber(f.t), tonumber(f.e), tonumber(f.u)
    if not n or not by or (f.k ~= "b" and f.k ~= "k" and f.k ~= "g") or not t or not e or not u then return nil end
    if e <= t or e - t > MAX_DAYS * DAY or u < t then return nil end
    -- (from the future, past a clock set a day wrong: made up, and it would win every merge for good)
    local soon = time() + DAY
    if t > soon or u > soon or (tonumber(f.ct) or 0) > soon then return nil end
    local w = { n = n, k = f.k, by = by, t = t, e = e, u = u, r = clean(f.r, 40), x = f.x == "1" or nil }
    w.id = idOf(by, w.k, n)
    if w.k ~= "b" then w.r = nil end
    if w.k == "g" and FACTIONS[f.fa or ""] then w.fa = f.fa end
    local cb, ct = clean(f.cb, 48), tonumber(f.ct)
    if cb and ct then w.cb, w.ct = cb, ct end
    return w, f.y == "1", f.i
end

local function queue(how, to, text, first) ns.Social.Queue(how, to, text, first) end
local inGuild = U.InGuild

-- one entry to whoever should have it (a watch: nobody)
-- (a change made just now, a claim most of all, goes ahead of the leaderboard's numbers)
local function send(w)
    if w.k == "w" then return end
    local text, soon = Bounty.Encode(w), ns.Social.SOON
    if inGuild() and w.via ~= "f" then queue("GUILD", nil, text, soon) end
    if w.via == "me" then
        for _, f in ipairs((ns.Social.Friends())) do queue("WHISPER", f.name, text, soon) end
        for _, f in ipairs(ns.Social.BNFriends()) do queue("BN", f.id, text, soon) end
    elseif w.via == "f" then
        -- my claim on a friend's bounty: to that friend
        for _, f in ipairs((ns.Social.Friends())) do
            if same(f.name, w.by) then queue("WHISPER", f.name, text, soon) end
        end
        for _, f in ipairs(ns.Social.BNFriends()) do
            if same(f.name, w.by) then queue("BN", f.id, text, soon) end
        end
    end
end

-- At login: ask what is up
function Bounty:Hello()
    local text = "W1;a=q;i=" .. ns.Social.MARK
    if inGuild() then queue("GUILD", nil, text) end
    for _, f in ipairs((ns.Social.Friends())) do queue("WHISPER", f.name, text) end
    for _, f in ipairs(ns.Social.BNFriends()) do queue("BN", f.id, text) end
end

-------------------------------------------------------------------------------
-- The list
-------------------------------------------------------------------------------
-- forgets what has been gone a while
function Bounty:Prune(now)
    now = now or time()
    local all = list()
    for id, w in pairs(all) do
        local gone = w.x and w.u or (w.cb and w.ct) or w.e
        if (w.x or w.cb or w.e <= now) and now - gone > KEEP_GONE then all[id] = nil end
    end
end

-- Puts up a bounty (kind "b", reward optional) or kill on sight (kind "k") on
-- a player, or kill on sight on a whole guild (kind "g", name = the guild),
-- for days (default: the setting). Mine to own; one per player or guild: a
-- second one replaces the first. Returns the entry, or nil and why not.
function Bounty:Place(name, kind, reward, days)
    kind = (kind == "k" or kind == "w" or kind == "g") and kind or "b"
    name = clean(name, 48)
    if kind == "g" then
        if not name then return nil, "Which guild? Type its name (or target one of its members)." end
        if myGuild() == U.Key(name) then return nil, "Not on your own guild." end
    else
        if not name then return nil, "Whose? Type a player's name (or target them)." end
        if ns.Social.IsMe(U.Key(name)) then return nil, "Not on yourself." end
    end
    local why = ownSide(name, kind)
    if why then return nil, why end
    days = tonumber(days) or Data:Settings().wantedDays or 7
    days = math.max(1, math.min(MAX_DAYS, days))
    local now, by = time(), me()
    local id = idOf(by, kind, name)
    local old = list()[id]
    local w = { id = id, n = name, k = kind, by = by, r = kind == "b" and clean(reward, 40) or nil,
        t = now, e = now + (kind == "w" and FOREVER or days * DAY), u = math.max(now, old and old.u + 1 or 0), via = "me",
        fa = kind == "g" and enemyFaction() or nil, ch = Data.Me(), gk = myGuild() }
    list()[id] = w
    forget()
    send(w)
    changed()
    return w
end

-- takes down one of my entries
function Bounty:Remove(id)
    local w = list()[id]
    if not w or not mine(w) or w.x then return false end
    w.x, w.u = true, math.max(time(), w.u + 1)
    send(w) -- (a watch: to nobody)
    changed()
    return true
end

-- the open entries on a player (key), bounties first, then the newest
function Bounty:On(key)
    local out, now, all = {}, time(), list()
    for _, id in ipairs(idsFor(key) or {}) do
        local w = all[id]
        if w and w.k ~= "g" and U.Key(w.n) == key and Bounty.Open(w, now) then out[#out + 1] = w end
    end
    local rank = { b = 1, k = 2, w = 3 }
    table.sort(out, function(a, b)
        if a.k ~= b.k then return rank[a.k] < rank[b.k] end
        return a.t > b.t
    end)
    return out
end

-- The open kill on sight on a guild (by its name, any case), or nil: mine
-- first (so I can always take it down), then the newest. faction: the guild's,
-- when known - an entry for the other faction's guild of that name does not
-- count. Never my own guild, whoever put it up.
function Bounty:OnGuild(guild, faction)
    local key = U.Key(guild)
    if not key or key == myGuild() then return nil end
    faction = U.Str(faction)
    local best, now = nil, time()
    for _, w in pairs(list()) do
        if w.k == "g" and U.Key(w.n) == key and Bounty.Open(w, now) and not (faction and w.fa and w.fa ~= faction) then
            local better = not best or (mine(w) and not mine(best)) or (mine(w) == mine(best) and w.t > best.t)
            if better then best = w end
        end
    end
    return best
end

-- The entry that makes this player wanted (alerts on: setting "wanted"), or nil
-- (my own watch list alerts whatever the setting). guild, faction: theirs, when
-- known - a kill on sight on their guild counts after anything on them by name.
-- Only pass the guild of an enemy player.
function Bounty:Wanted(key, guild, faction)
    if not key then return nil end
    local all = Data:Settings().wanted
    for _, w in ipairs(idsFor(key) and self:On(key) or {}) do
        if all or w.k == "w" then return w end
    end
    return all and guild and self:OnGuild(guild, faction) or nil
end

-- the names of every wanted player, for the target button's long range scan
function Bounty:Names()
    local out, seen, now, all = {}, {}, time(), Data:Settings().wanted
    for _, w in pairs(list()) do
        local key = U.Key(w.n)
        if w.k ~= "g" and Bounty.Open(w, now) and not seen[key] and (all or w.k == "w") then
            seen[key] = true
            out[#out + 1] = w.n
        end
    end
    table.sort(out)
    return out
end

-- What the Bounties view shows: open entries, then those claimed in the last
-- day. kind: "b" | "k" | "g" | nil for all three; "w" my watch list (the Watching view,
-- Watch.lua), which is never among the others. Newest first.
function Bounty:List(kind)
    self:Prune()
    local out, now = {}, time()
    for _, w in pairs(list()) do
        local show = Bounty.Open(w, now) or (w.k == "b" and w.cb and not w.x and now - w.ct < KEEP_GONE)
        local want = (kind == "w" and w.k == "w") or (kind ~= "w" and w.k ~= "w" and (not kind or kind == "all" or w.k == kind))
        if show and want then out[#out + 1] = w end
    end
    table.sort(out, function(a, b)
        local oa, ob = Bounty.Open(a, now), Bounty.Open(b, now)
        if oa ~= ob then return oa end
        if a.k ~= b.k then return ({ b = 1, k = 2, g = 3 })[a.k] < ({ b = 1, k = 2, g = 3 })[b.k] end
        return a.t > b.t
    end)
    return out
end

-- open entries: bounties and kill on sight, or ("w") my watch list
function Bounty:Count(kind)
    local n, now = 0, time()
    for _, w in pairs(list()) do
        if Bounty.Open(w, now) and ((kind == "w") == (w.k == "w")) then n = n + 1 end
    end
    return n
end

local function left(w, now)
    if w.k == "w" then return "no end" end
    local s = w.e - (now or time())
    if s >= 2 * DAY then return math.floor(s / DAY) .. " days" end
    if s >= 2 * 3600 then return math.floor(s / 3600) .. " hours" end
    return math.max(1, math.floor(s / 60)) .. " min"
end
Bounty.Left = left

local function from(w)
    if mine(w) then return "you" end
    return w.by .. (w.via == "f" and " (friend)" or "")
end

-- one line about an entry, for the alert and the target badge
function Bounty.Describe(w)
    if w.k == "w" then return "On your watch list (just you)" end
    if w.k == "h" then return ns.Help.Describe(w) end -- (a call for help I answered)
    if w.k == "g" then
        return ("Guild <%s> is kill on sight, put up by %s  -  %s left"):format(w.n, from(w), left(w))
    end
    if w.k == "b" then
        return ("Bounty by %s%s  -  %s left"):format(from(w), w.r and (": " .. w.r) or "", left(w))
    end
    return ("Kill on sight, put up by %s  -  %s left"):format(from(w), left(w))
end

-------------------------------------------------------------------------------
-- Receiving
-------------------------------------------------------------------------------
-- Takes in an entry. Returns: news (new, or put up again), just claimed,
-- and whether anything changed. Newer (u) wins; for the same bounty (put up
-- at the same t) the first claim stands, whichever copy brought it.
local function merge(w, via)
    local all = list()
    local cur = all[w.id]
    if not cur then
        w.via = ns.Social.IsMe(U.Key(w.by)) and "me" or via
        if w.via == "me" then w.ch = Data.Me() end
        w.gk = w.via ~= "f" and myGuild() or nil
        all[w.id] = w
        forget()
        return not w.x, w.cb ~= nil and not w.x, true
    end
    local same = w.t == cur.t
    if w.u > cur.u then
        local keepVia, keepCh, keepGk, cb, ct, wasClaimed = cur.via, cur.ch, cur.gk, cur.cb, cur.ct, cur.cb ~= nil
        for k in pairs(cur) do cur[k] = nil end
        for k, v in pairs(w) do cur[k] = v end
        cur.via, cur.ch, cur.gk = keepVia, keepCh, keepGk
        if same and cb and (not cur.cb or ct < (cur.ct or math.huge)) then cur.cb, cur.ct = cb, ct end
        return not same and not cur.x, not wasClaimed and cur.cb ~= nil and not cur.x, true
    end
    if same and w.cb and cur.k == "b" and not cur.x and (not cur.cb or w.ct < cur.ct) then
        local first = not cur.cb
        cur.cb, cur.ct = w.cb, w.ct
        return false, first, true
    end
    return false, false, false
end

local function announce(w, isNew, claimed)
    if claimed and mine(w) then
        local text = ("%s claimed your bounty on %s%s."):format(w.cb, w.n, w.r and (" (reward: " .. w.r .. ")") or "")
        ns.Print("|cffffd11a" .. text .. "|r")
        if ns.Alert.Toast then ns.Alert.Toast("BOUNTY CLAIMED", text, { 1, 0.82, 0.1 }) end
    elseif isNew and not w.x and not w.cb and Bounty.Open(w) and time() - w.t < FRESH and Data:Settings().wanted then
        if w.k == "g" then
            ns.Print(("%s put the guild |cffff4040<%s>|r on kill on sight (%s)."):format(w.by, w.n, left(w)))
        elseif w.k == "b" then
            ns.Print(("%s put a bounty on |cffff4040%s|r%s (%s)."):format(w.by, w.n, w.r and (": " .. w.r) or "", left(w)))
        else
            ns.Print(("%s put |cffff4040%s|r on kill on sight (%s)."):format(w.by, w.n, left(w)))
        end
    end
end

-- what to send a friend who asked: my own entries
local function answerFriend(how, to, who)
    local now = GetTime()
    if answered[who] and now - answered[who] < REPLY_GAP then return end
    answered[who] = now
    Bounty:Prune()
    for _, w in pairs(list()) do
        if w.via == "me" and mine(w) and w.k ~= "w" then queue(how, to, Bounty.Encode(w)) end
    end
end

-- a guild member said hello: in a few seconds, send the guild's entries that
-- nobody else has sent meanwhile
function Bounty:PlanRelay()
    local now = GetTime()
    if relayAt or (relayed and now - relayed < RELAY_EVERY) then return end
    self:Prune()
    pending = {}
    local any, guild = false, myGuild()
    for id, w in pairs(list()) do
        -- (only this guild's: an entry another character had from its own guild stays there)
        if w.via ~= "f" and w.k ~= "w" and (w.gk or guild) == guild then pending[id], any = true, true end
    end
    if not any then pending = nil return end
    relayAt = now + RELAY_WAIT[1] + math.random() * (RELAY_WAIT[2] - RELAY_WAIT[1])
end

function Bounty:Relay()
    local todo = pending
    relayAt, pending, relayed = nil, nil, GetTime()
    if not todo then return end
    local ids = {}
    for id in pairs(todo) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local w = list()[id]
        -- (another character's, though put up on this account, is passed along like anyone's)
        if w then queue("GUILD", nil, Bounty.Encode(w, not mine(w))) end
    end
end

local function take(text, channel, sender, reply)
    local f = fields(text)
    if f.i == ns.Social.MARK then return end -- my own, back to me
    if f.a == "q" then
        if channel == "GUILD" then Bounty:PlanRelay() else reply() end
        return
    end
    local w, relay = Bounty.Decode(text)
    if not w then return end
    -- straight from someone: their own entry, or their claim
    if not relay and not same(sender, w.by) and not (w.cb and same(sender, w.cb)) then return end
    if relay and channel ~= "GUILD" then return end
    -- on my own side (my guild, a player or guild of my faction): not here
    if w.k == "g" and (U.Key(w.n) == myGuild() or (w.fa and w.fa == myFaction())) then return end
    if ownSide(w.n, w.k) then return end
    local cur = list()[w.id]
    if pending and cur and cur.u <= w.u then pending[w.id] = nil end
    local isNew, claimed, touched = merge(w, channel == "GUILD" and "g" or "f")
    if touched then
        local cur2 = list()[w.id]
        announce(cur2, isNew, claimed)
        -- my bounty, claimed: everyone I shared it with hears (the claimer
        -- may have told only me, being my friend and not in my guild)
        if claimed and mine(cur2) then send(cur2) end
        changed()
    end
end

-- CHAT_MSG_ADDON
function Bounty:OnMessage(prefix, text, channel, sender)
    if U.Str(prefix) ~= PREFIX then return end
    text, channel, sender = U.Str(text), U.Str(channel), ns.Social.Short(sender)
    if not text or text:sub(1, 3) ~= "W1;" or not sender then return end
    if ns.Social.IsMe(U.Key(sender)) then return end
    if channel == "GUILD" then
        take(text, channel, sender, nil)
    elseif channel == "WHISPER" then
        local _, all = ns.Social.Friends()
        if not all[U.Key(sender)] then return end -- not on my friends list
        take(text, channel, sender, function() answerFriend("WHISPER", sender, U.Key(sender)) end)
    end
end

-- BN_CHAT_MSG_ADDON
function Bounty:OnBNMessage(prefix, text, _, id)
    if U.Str(prefix) ~= PREFIX then return end
    text, id = U.Str(text), U.Num(id)
    if not text or text:sub(1, 3) ~= "W1;" or not id then return end
    for _, f in ipairs(ns.Social.BNFriends()) do
        if f.id == id then
            if ns.Social.IsMe(U.Key(f.name)) then return end
            take(text, "BN", f.name, function() answerFriend("BN", id, "bn" .. id) end)
            return
        end
    end
end

-- When a wanted player is seen: what the game shows of them, kept on the
-- entry for the Watching view (never sent)
function Bounty.Seen(w, rec, zone)
    w.ls, w.lz = time(), zone
    w.c, w.lv, w.rc = rec.class or w.c, (rec.level and rec.level > 0) and rec.level or w.lv, rec.race or w.rc
end

-- At login: players added by hand to the list (nobody who killed me or I
-- killed, alert on) were a watch list all along: they move to it.
function Bounty:Init()
    local players = Data.db.players
    for key, e in pairs(players) do
        if e.alert == true and (e.deaths or 0) == 0 and (e.kills or 0) == 0 and e.name then
            local w = self:Place(e.name, "w")
            if w then
                w.t = e.added or w.t
                players[key] = nil
            end
        end
    end
end

-- /mfd remove: my watch on them (not a bounty or kill on sight: those come down from the tab)
function Bounty:Unwatch(name)
    local key = U.Key(name)
    for _, w in ipairs(self:On(key or "")) do
        if w.k == "w" and mine(w) then return self:Remove(w.id) end
    end
    return false
end

-------------------------------------------------------------------------------
-- Kills
-------------------------------------------------------------------------------
-- Track recorded a world PvP kill of this player (key): a bounty on them is
-- claimed once it is clear the blow was mine
function Bounty:Kill(key)
    for _, w in ipairs(self:On(key)) do
        if w.k == "b" then
            claims[#claims + 1] = { key = key, at = GetTime() + CLAIM_HOLD }
            return
        end
    end
end

-- false while it is not yet known whose blow it was
local function claim(key, final)
    local inGroup = U.True(U.Call(_G.IsInGroup)) or U.True(U.Call(_G.IsInRaid))
    if inGroup and ns.Track.LastVia(key) ~= "blow" then return final end -- a groupmate's blow: theirs to claim
    local now = time()
    for _, w in ipairs(Bounty:On(key)) do
        if w.k == "b" then
            w.cb, w.ct, w.u = me(), now, math.max(now, w.u + 1)
            send(w)
            local reward = w.r and (" (reward: " .. w.r .. ")") or ""
            if mine(w) then
                ns.Print(("You collected your own bounty on %s."):format(w.n))
            else
                ns.Print(("|cffffd11aYou claimed %s's bounty on %s%s.|r"):format(w.by, w.n, reward))
                if ns.Alert.Toast then ns.Alert.Toast("BOUNTY CLAIMED", ("%s's bounty on %s%s"):format(w.by, w.n, reward), { 1, 0.82, 0.1 }) end
            end
            if w.via ~= "f" and Data:Settings().guildPosts and inGuild() then
                ns.Announce.GuildSay(mine(w) and ("%s collected their own bounty on %s"):format(me(), w.n)
                    or ("%s claimed %s's bounty on %s%s"):format(me(), w.by, w.n, reward))
            end
        end
    end
    changed()
    return true
end

-- a ticker: the guild relay and the claims whose wait is over (in a group a
-- claim waits for the "you have slain" until the kill's messages stop)
function Bounty:Pump()
    local now = GetTime()
    if relayAt and now >= relayAt then self:Relay() end
    local i = 1
    while claims[i] and now >= claims[i].at do
        local c = claims[i]
        if claim(c.key, now >= c.at + ns.Track.KILL_DEDUPE) then table.remove(claims, i) else i = i + 1 end
    end
end

-------------------------------------------------------------------------------
-- The Bounties tab
-------------------------------------------------------------------------------
local W
local ROWS, ROW_H, TOP = 12, 22, 62
local KINDS = { { "all", "All" }, { "b", "Bounty" }, { "k", "Kill on sight" }, { "g", "Guilds" } }
local COLS = {
    { key = "n", title = "Player or guild", x = 4, w = 150 },
    { key = "k", title = "Kind", x = 158, w = 90 },
    { key = "r", title = "Reward", x = 252, w = 150 },
    { key = "by", title = "Put up by", x = 406, w = 160 },
    { key = "left", title = "Time left", x = 570, w = 80 },
    { key = "state", title = "", x = 654, w = 170 },
}
local pane
local show, offset, rows = "all", 0, {}

-- an open one: where they were last seen, by me or the guild ("Seen 5m ago, Tarren Mill")
local function seenText(w, now)
    if w.k == "g" then return nil end
    local e = Data:Get(w.n)
    local t, _, place = ns.Sightings.Newest(w.n, w.ls or (e and e.lastSeen), w.lz or (e and e.seenZone), now)
    if not t or now - t > DAY then return nil end
    return ("Seen %s, %s"):format(U.Ago(t, now) == "now" and "just now" or (U.Ago(t, now) .. " ago"), place or "?")
end

-- what the cells of a row say (also for the tests)
function Bounty.Cells(w, now)
    now = now or time()
    local open = Bounty.Open(w, now)
    return {
        n = w.k == "g" and ("<" .. w.n .. ">") or w.n,
        k = ({ b = "Bounty", k = "Kill on sight", w = "Watch", g = "Guild KoS" })[w.k], r = w.r or "",
        by = w.k == "w" and "You (just you)" or (mine(w) and "You" or (w.by .. (w.via == "f" and "  (friend)" or ""))),
        left = open and left(w, now) or "",
        state = w.cb and ("Claimed by " .. (ns.Social.IsMe(U.Key(w.cb)) and "you" or w.cb)) or seenText(w, now) or "Open",
    }
end

local function box(parent, width, hint, letters)
    local b = CreateFrame("EditBox", nil, parent)
    b:SetSize(width, 24)
    b:SetAutoFocus(false)
    b:SetMaxLetters(letters)
    b:SetFontObject("GameFontHighlightSmall")
    b:SetTextInsets(8, 8, 0, 0)
    local bg = W.fill(b, "BACKGROUND", W.PANEL)
    bg:SetAllPoints()
    W.outline(b, W.LINE)
    b.ghost = W.label(b, "GameFontDisableSmall")
    b.ghost:SetPoint("LEFT", 8, 0)
    b.ghost:SetText(hint)
    b:SetScript("OnTextChanged", function(self)
        if (self:GetText() or "") == "" then self.ghost:Show() else self.ghost:Hide() end
    end)
    b:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return b
end

Bounty.Box = function(...) W = ns.W return box(...) end -- (Guilds.lua's footer)

local function buildRow(i)
    local row = CreateFrame("Button", nil, pane)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, -TOP - (i - 1) * ROW_H)
    if i % 2 == 0 then
        local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
        stripe:SetAllPoints()
    end
    row.mine = W.fill(row, "BORDER", W.ACCENT, 0.15)
    row.mine:SetAllPoints()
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
        if row.entry then Bounty:Remove(row.entry.id) end
    end)
    W.tip(del, "Take it down", "Removes it for everyone: your friends and guild members stop being alerted.")
    row.del = del
    row:SetScript("OnEnter", function(self)
        local w = self.entry
        if not w then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(w.n)
        GameTooltip:AddLine(Bounty.Describe(w), 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(("Put up %s ago%s"):format(U.Ago(w.t, time()),
            mine(w) and "" or (w.via == "f" and ", by a friend" or ", in your guild")), 0.6, 0.6, 0.6)
        if w.cb then GameTooltip:AddLine(("Claimed by %s, %s ago"):format(w.cb, U.Ago(w.ct, time())), 1, 0.82, 0.1) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

-- the name in the box (the window's name box, UI.lua), or my target's
local function nameFrom()
    local b = ns.UI.NameBox
    local typed = b and U.Trim(b:GetText() or "") or ""
    if typed ~= "" then return typed end
    if U.True(U.Call(_G.UnitIsPlayer, "target")) and U.True(U.Call(_G.UnitCanAttack, "player", "target")) then
        return U.Str(U.Call(_G.GetUnitName, "target", true))
    end
    return nil
end

function Bounty:Build(frame)
    W = ns.W
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()
    pane.kinds = W.choice(pane, KINDS, W.SUB, 96, function(key)
        show, offset = key, 0
        Bounty:Refresh()
    end)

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

    -- the footer: the window's name box and its Watch button (UI.lua) come
    -- first; then a reward, and the two ways to put one up for friends and guild
    local reward = box(pane, 140, "Reward (optional)", 40)
    reward:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 218, 9)
    local function put(kind)
        local w, why = Bounty:Place(nameFrom(), kind, U.Trim(reward:GetText() or ""))
        if not w then ns.Print(why) return end
        local who = ns.UI.NameBox
        if who then who:SetText(""); who:ClearFocus(); if who.ghost then who.ghost:Show() end end
        reward:SetText("")
        reward:ClearFocus()
        ns.Print(("%s on |cffff4040%s|r for %s: sent to your friends and guild."):format(kind == "b" and "Bounty" or "Kill on sight", w.n, left(w)))
    end
    local b1 = W.button(pane, "Put up a bounty", 110, 24)
    b1:SetPoint("LEFT", reward, "RIGHT", 6, 0)
    b1:SetScript("OnClick", function() put("b") end)
    W.tip(b1, "Put up a bounty", "On the player named (or your target). Friends and guild members who run the addon are alerted when they see them; the first to kill them claims it, and your guild hears about it.")
    local b2 = W.button(pane, "Kill on sight", 96, 24)
    b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
    b2:SetScript("OnClick", function() put("k") end)
    W.tip(b2, "Kill on sight", "Friends and guild members who run the addon are alerted whenever they see this player, until it runs out or you take it down. Nothing to claim.")
    reward:SetScript("OnEnterPressed", function() put("b") end)
    -- how long new ones last: each click the next choice
    local lasts = W.button(pane, "", 96, 24)
    lasts:SetPoint("LEFT", b2, "RIGHT", 6, 0)
    lasts:SetScript("OnClick", function()
        local cur, list_ = Data:Settings().wantedDays or 7, Bounty.DAYS
        local nextDays = list_[1]
        for i, d in ipairs(list_) do
            if d == cur then nextDays = list_[i % #list_ + 1] end
        end
        Data:Settings().wantedDays = nextDays
        Bounty:Refresh()
    end)
    W.tip(lasts, "How long they last", "For the next bounty or kill on sight you put up. Click for the next choice: 1, 3, 7, 14 or 30 days.")
    pane.lasts = lasts
    pane.status = W.label(pane, "GameFontDisableSmall")
    pane.status:SetPoint("LEFT", lasts, "RIGHT", 12, 0)
    pane.status:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    return pane
end

local current = {}

function Bounty:Scroll(delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #current - ROWS)))
    self:Refresh()
end

function Bounty:Refresh()
    if not pane or not pane:IsShown() then return end
    W.setActive(pane.kinds, show)
    local days = Data:Settings().wantedDays or 7
    pane.lasts.label:SetText("Lasts " .. days .. (days == 1 and " day" or " days"))
    current = self:List(show)
    offset = math.max(0, math.min(offset, math.max(0, #current - ROWS)))
    local now = time()
    for i, row in ipairs(rows) do
        local w = current[offset + i]
        row.entry = w
        if w then
            local cells = Bounty.Cells(w, now)
            for key, fs in pairs(row.f) do fs:SetText(cells[key]) end
            local open = Bounty.Open(w, now)
            row.f.n:SetTextColor(open and 1 or 0.6, open and 0.25 or 0.6, open and 0.25 or 0.6)
            if w.cb then row.f.state:SetTextColor(1, 0.82, 0.1) else row.f.state:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
            if mine(w) then row.mine:Show() else row.mine:Hide() end
            if mine(w) and open then row.del:Show() else row.del:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
    if #current == 0 then
        pane.note:SetText(show == "all" and "Nothing up yet.\nPut up a bounty or kill on sight below: friends and guild members\nwho run Marked for Death are alerted when they see that player.\nA whole enemy guild can be put on kill on sight from Enemies > Guilds."
            or "None of these up right now.")
        pane.note:Show()
    else
        pane.note:Hide()
    end
    pane.status:SetText(Data:Settings().wanted and "" or "Alerts for these are off (Settings).")
end
