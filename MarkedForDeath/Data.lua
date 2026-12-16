-- Marked for Death - Data.lua
-- The saved list. One entry per player, holding both sides of the feud:
--   deaths = times they killed me, kills = times I killed them.
-- A player is "marked" (alerts when nearby) once they have killed me. The Alert
-- checkbox in the list (or /mfd add) overrides that per player, either way:
--   e.alert = nil  follow the rule,  true  always alert,  false  never alert.
-- db.stats holds the lifetime totals; they survive removing players.
-- db.history is every kill and death, oldest first, never trimmed:
--   { t = time(), k = "k" kill | "d" death, n = name, c = class, l = level,
--     rc = race, z = zone, v = how it was detected, r = true for a revenge kill,
--     ml = my own level then, w = "w" world | "b" battleground | "i" other instance,
--     a = players on my side in the fight (me included), f = enemy players in it,
--     cb = on a kill: the combat it was made in (the time that combat began),
--     b = on a kill: the group members who were there, { names } }
-- A death pinned on several players is one entry per player, all with the same t.
local _, ns = ...
local U = ns.U

local Data = {}
ns.Data = Data

local DEFAULTS = {
    sound = true,   -- alert sound
    flash = true,   -- red screen flash
    chat = true,    -- chat line on alerts
    brag = true,    -- banner and fanfare for a world PvP kill
    realert = 30,   -- seconds a marked player must be out of sight before alerting again
}
local LOG_MAX = 25
local SESSION_GAP = 300 -- seconds logged out that end a play session

Data.rev = 0 -- goes up whenever the list changes (Alert rebuilds its macro then)

function Data:Init()
    local db = _G.MarkedForDeathDB
    if type(db) ~= "table" then db = {} end
    _G.MarkedForDeathDB = db
    db.v = db.v or 1
    if type(db.players) ~= "table" then db.players = {} end
    if type(db.settings) ~= "table" then db.settings = {} end
    for k, v in pairs(DEFAULTS) do
        if db.settings[k] == nil then db.settings[k] = v end
    end
    local st = type(db.stats) == "table" and db.stats or {}
    db.stats = st
    st.since = st.since or time()
    for _, k in ipairs({ "kills", "deaths", "revenge" }) do st[k] = st[k] or 0 end
    for _, k in ipairs({ "killZones", "deathZones" }) do
        if type(st[k]) ~= "table" then st[k] = {} end
    end
    if type(db.history) ~= "table" then
        -- first run with a history: start it from what the players' own logs hold
        local h = {}
        for _, e in pairs(db.players) do
            for _, l in ipairs(e.log or {}) do
                h[#h + 1] = { t = l.t, k = l.k, n = e.name, c = e.class, l = e.level, z = l.z, v = l.via }
            end
        end
        table.sort(h, function(a, b) return a.t < b.t end)
        db.history = h
    end
    -- A play session: it carries on through a /reload or a quick relog, and a
    -- new one starts after more than a few minutes away.
    local now = time()
    if not db.sessionStart or not db.lastLogout or now - db.lastLogout > SESSION_GAP then db.sessionStart = now end
    self.db = db
end

-- PLAYER_LOGOUT (also fired by a /reload)
function Data:Logout() self.db.lastLogout = time() end

-- kills and deaths since a time(); a death shared by several players counts once
function Data:Since(from)
    local h, kills, deaths, died = self.db.history, 0, 0, {}
    for i = #h, 1, -1 do
        local ev = h[i]
        if ev.t < from then break end
        if ev.k == "k" then
            kills = kills + 1
        elseif not died[ev.t] then
            died[ev.t] = true
            deaths = deaths + 1
        end
    end
    return kills, deaths
end

function Data:Settings() return self.db.settings end

function Data:Get(name)
    local key = U.Key(name)
    return key and self.db.players[key] or nil
end

-- details the game shows about a player, kept on their entry
local FIELDS = { "class", "className", "race", "sex", "guild", "faction", "hp" }

-- info: { name =, class = "MAGE", level = 60, race =, ... verified = "seen" } -
-- whatever is known, may be nil
local function entry(self, name, info)
    local key = U.Key(name)
    if not key then return nil end
    local e = self.db.players[key]
    if not e then
        e = { name = U.Trim(name), deaths = 0, kills = 0, added = time(), log = {} }
        self.db.players[key] = e
    end
    if info then
        if info.name then e.name = info.name end
        for _, f in ipairs(FIELDS) do
            if info[f] ~= nil then e[f] = info[f] end
        end
        if info.level and info.level > 0 then e.level = info.level end
        -- the game itself showed this player ("seen" as a unit, "who" in /who)
        if info.verified then e.verified, e.verifiedBy = time(), info.verified end
    end
    return e
end

-- what the game showed about a player goes onto their entry (creating it)
function Data:Update(name, info)
    self.rev = self.rev + 1
    return entry(self, name, info)
end

-- "Level 60 Orc Rogue", from whatever is known
function Data.Describe(e)
    local parts = {}
    if e.level then parts[#parts + 1] = "Level " .. e.level end
    if e.race then parts[#parts + 1] = e.race end
    local class = e.className or (e.class and (e.class:sub(1, 1) .. e.class:sub(2):lower()))
    if class then parts[#parts + 1] = class end
    return table.concat(parts, " ")
end

local function log(e, kind, zone, via, when, revenge)
    e.log[#e.log + 1] = { t = when, k = kind, z = zone, via = via }
    local h = Data.db.history
    h[#h + 1] = { t = when, k = kind, n = e.name, c = e.class, l = e.level, rc = e.race, z = zone, v = via,
        r = revenge or nil, ml = Data.myLevel, w = Data.where, a = Data.allies, f = Data.foes, cb = Data.fight,
        b = Data.BuddyNames() }
    Data.rev = Data.rev + 1
    while #e.log > LOG_MAX do table.remove(e.log, 1) end
end

-- "Sub zone, Zone" -> "Zone"
local function mainZone(zone)
    if type(zone) ~= "string" then return "Unknown" end
    return zone:match(", ([^,]+)$") or zone
end

-- I died in PvP. Once per death, however many players it is pinned on.
function Data:CountDeath(zone)
    local st = self.db.stats
    local z = mainZone(zone)
    st.deaths = st.deaths + 1
    st.deathZones[z] = (st.deathZones[z] or 0) + 1
end

-- A death nobody is blamed for (a battleground fight with several enemies on
-- me, or none seen): it counts, and shows in the history without a player.
function Data:RecordUnknownDeath(zone, via)
    self:CountDeath(zone)
    local h = self.db.history
    h[#h + 1] = { t = time(), k = "d", n = "(unknown)", z = zone, v = via, ml = Data.myLevel, w = Data.where,
        a = Data.allies, f = Data.foes }
    self.rev = self.rev + 1
end

-- The latest kill of this player turned out to be my own killing blow (it was
-- first reported by the honor message, which does not say whose kill it was).
function Data:MarkBlow(name)
    local key = U.Key(name)
    local e = key and self.db.players[key]
    if not e then return nil end
    local h = self.db.history
    for i = #h, 1, -1 do
        if h[i].k == "k" and U.Key(h[i].n) == key then h[i].v = "blow" break end
    end
    for i = #e.log, 1, -1 do
        if e.log[i].k == "k" then e.log[i].via = "blow" break end
    end
    return e
end

-- they killed me (also call CountDeath once for the death)
function Data:RecordDeath(name, info, zone, via)
    local e = entry(self, name, info)
    if not e then return nil end
    local now = time()
    e.deaths = e.deaths + 1
    if not e.verified then e.verified, e.verifiedBy = now, "combat" end
    e.lastDeath, e.deathZone = now, zone
    log(e, "d", zone, via, now)
    return e
end

-- I killed them
function Data:RecordKill(name, info, zone, via)
    local e = entry(self, name, info)
    if not e then return nil end
    local now = time()
    local st, z = self.db.stats, mainZone(zone)
    st.kills = st.kills + 1
    st.killZones[z] = (st.killZones[z] or 0) + 1
    local revenge = e.deaths > 0
    if revenge then st.revenge = st.revenge + 1 end
    e.kills = e.kills + 1
    if not e.verified then e.verified, e.verifiedBy = now, "combat" end
    e.lastKill, e.killZone = now, zone
    log(e, "k", zone, via, now, revenge)
    return e
end

-- a known player was seen: keep their details fresh
function Data:Seen(name, info, zone)
    local e = self:Get(name)
    if not e then return end
    entry(self, name, info)
    e.lastSeen, e.seenZone = time(), zone
end

local function alerts(e)
    if e.alert ~= nil then return e.alert end
    return e.deaths > 0
end

-- on = true / false, or nil to go back to the rule (alert if they killed me)
function Data:SetAlert(name, on)
    local e = entry(self, name)
    if not e then return nil end
    e.alert = on
    self.rev = self.rev + 1
    -- added by hand, no history, alert off again: nothing left to keep
    if on == false and e.deaths == 0 and e.kills == 0 then self.db.players[U.Key(name)] = nil end
    return e
end

function Data:Mark(name) return self:SetAlert(name, true) end

function Data:Remove(name)
    local key = U.Key(name)
    if not key or not self.db.players[key] then return false end
    self.db.players[key] = nil
    self.rev = self.rev + 1
    return true
end

function Data:IsMarked(name)
    local e = self:Get(name)
    return (e and alerts(e)) and true or false
end

-- "marked": everyone who killed me or alerts, latest death first
-- "kills":  everyone I have killed, latest kill first
function Data:List(kind)
    local out = {}
    for _, e in pairs(self.db.players) do
        if kind == "kills" then
            if e.kills > 0 then out[#out + 1] = e end
        elseif e.deaths > 0 or e.alert then
            out[#out + 1] = e
        end
    end
    local field = (kind == "kills") and "lastKill" or "lastDeath"
    table.sort(out, function(a, b)
        local ta, tb = a[field] or a.added or 0, b[field] or b.added or 0
        if ta ~= tb then return ta > tb end
        return a.name < b.name
    end)
    return out
end

-- Groups, from the history.
--   Deaths: entries with the same time stamp are one death pinned on several
--           players. Each distinct set of players is a group that killed me.
--   Kills:  kills made in the same combat (never out of combat between them),
--           or that follow each other within GROUP_WINDOW seconds, are one
--           fight. Each distinct set of players is a group I killed.
-- A player can be in several groups, and can have a kill or death alone too.
-- Returns {
--   d = groups that killed me, k = groups I killed, latest first, each
--       { key =, kind = "d" | "k", names = { ... }, count = times, last = time(), zone =,
--         events = set of the history entries },
--   with = history entry -> names of the others in the same death / fight,
--   inst = history entry -> that one death / fight:
--          { id =, kind =, names =, events = { entries, oldest first }, t = time(), group = },
--   solo = { d = set of player keys who killed me alone, k = whom I killed alone },
--   grouped = { d =, k = } set of player keys who are in a group of that kind,
-- }
local GROUP_WINDOW = 30
local groupCache, groupRev, groupSize

function Data:Groups()
    local h = self.db.history
    if groupCache and groupRev == self.rev and groupSize == #h then return groupCache end
    local out = { d = {}, k = {}, with = {}, inst = {}, solo = { d = {}, k = {} }, grouped = { d = {}, k = {} } }
    local byKey = { d = {}, k = {} }
    local function close(kind, events)
        local names, seenName = {}, {}
        for _, ev in ipairs(events) do
            local key = U.Key(ev.n)
            if key and ev.n ~= "(unknown)" and not seenName[key] then
                seenName[key] = true
                names[#names + 1] = ev.n
            end
        end
        if #names < 2 then
            if names[1] then out.solo[kind][U.Key(names[1])] = true end
            return
        end
        for _, n in ipairs(names) do out.grouped[kind][U.Key(n)] = true end
        table.sort(names, function(a, b) return a:lower() < b:lower() end)
        local key = table.concat(names, "|"):lower()
        local g = byKey[kind][key]
        if not g then
            g = { key = key, kind = kind, names = names, count = 0, events = {} }
            byKey[kind][key] = g
            out[kind][#out[kind] + 1] = g
        end
        local lastEv = events[#events]
        g.count, g.last, g.zone = g.count + 1, lastEv.t, lastEv.z
        local inst = { id = kind .. events[1].t .. events[1].n, kind = kind, names = names, events = events, t = lastEv.t, group = g }
        for _, ev in ipairs(events) do
            g.events[ev] = true
            out.inst[ev] = inst
            local others = {}
            for _, n in ipairs(names) do
                if U.Key(n) ~= U.Key(ev.n) then others[#others + 1] = n end
            end
            out.with[ev] = others
        end
    end
    local death, fight = {}, {}
    for _, ev in ipairs(h) do -- oldest first
        if ev.k == "d" then
            if death[1] and death[1].t ~= ev.t then close("d", death); death = {} end
            death[#death + 1] = ev
        else
            local prev = fight[#fight]
            if prev and not ((ev.cb and ev.cb == prev.cb) or ev.t - prev.t <= GROUP_WINDOW) then close("k", fight); fight = {} end
            fight[#fight + 1] = ev
        end
    end
    close("d", death)
    close("k", fight)
    for _, kind in ipairs({ "d", "k" }) do
        table.sort(out[kind], function(a, b)
            if a.last ~= b.last then return a.last > b.last end
            return a.key < b.key
        end)
    end
    groupCache, groupRev, groupSize = out, self.rev, #h
    return out
end

-- the groups of one kind that a player is in
function Data:GroupsOf(name, kind)
    local key, out = U.Key(name), {}
    for _, g in ipairs(self:Groups()[kind]) do
        for _, n in ipairs(g.names) do
            if U.Key(n) == key then out[#out + 1] = g break end
        end
    end
    return out
end

-- names that alert, most important first: the players who killed me most
-- recently lead
function Data:SweepNames()
    local names = {}
    for _, e in ipairs(self:List("marked")) do
        if alerts(e) then names[#names + 1] = e.name end
    end
    return names
end

-------------------------------------------------------------------------------
-- History
-------------------------------------------------------------------------------
-- Track sets these before it records anything: my level, where I am, and the
-- size of the fight (my side including me, their side)
Data.myLevel, Data.where, Data.allies, Data.foes = nil, "w", nil, nil

-- the group members with me at a kill, as the history keeps them; their class
-- goes to db.buddies (name key -> { name =, class = })
function Data.BuddyNames()
    local list = Data.buddies
    if not list or #list == 0 then return nil end
    local names = {}
    Data.db.buddies = Data.db.buddies or {}
    for _, m in ipairs(list) do
        names[#names + 1] = m.n
        local key = U.Key(m.n)
        local rec = Data.db.buddies[key] or { name = m.n }
        rec.class = m.c or rec.class
        Data.db.buddies[key] = rec
    end
    return names
end

-- Battle buddies: who was in my group at my kills, most kills together first.
-- scope "w" (world, the default), "b", "i" or "all".
-- Returns { { name =, class =, kills =, last = time() }, ... }
function Data:Buddies(scope)
    scope = scope or "w"
    local by, out = {}, {}
    for _, ev in ipairs(self.db.history) do
        if ev.k == "k" and ev.b and (scope == "all" or (ev.w or "w") == scope) then
            for _, n in ipairs(ev.b) do
                local key = U.Key(n)
                local m = by[key]
                if not m then
                    local rec = self.db.buddies and self.db.buddies[key]
                    m = { name = n, class = rec and rec.class, kills = 0 }
                    by[key] = m
                    out[#out + 1] = m
                end
                m.kills, m.last = m.kills + 1, ev.t
            end
        end
    end
    table.sort(out, function(a, b)
        if a.kills ~= b.kills then return a.kills > b.kills end
        return a.name < b.name
    end)
    return out
end

-- "1v3" for a history entry, nil when the fight's size was not recorded
function Data.Odds(ev)
    if not (ev.a and ev.f) then return nil end
    return ev.a .. "v" .. ev.f
end

-- Entries from before the history kept my level, the place and the race get
-- them now, once: my level as it is today and "world", which is right for a
-- history that is days old and wrong only for old battleground entries.
function Data:Backfill(myLevel)
    local db = self.db
    if (db.v or 1) >= 2 or not myLevel or myLevel < 1 then return end
    for _, ev in ipairs(db.history) do
        ev.ml = ev.ml or myLevel
        ev.w = ev.w or "w"
        if not ev.rc then
            local e = self:Get(ev.n)
            ev.rc = e and e.race or nil
        end
    end
    db.v = 2
end

local LEVELS = { -- how their level compares with mine: bracket, label, lowest difference
    { "above5", "5 or more levels above you", 5 }, { "above1", "1 to 4 levels above you", 1 },
    { "same", "Your level", 0 }, { "below1", "1 to 4 levels below you", -4 },
    { "below5", "5 or more levels below you", -math.huge },
}

-- How I do against whom. scope: "w" world PvP, "b" battlegrounds, "all".
--   classes  { key = "MAGE", k =, d = } best first (kills minus deaths)
--   races    { key = "Orc", k =, d = } most met first
--   levels   { key =, label =, k =, d = } one per bracket that has entries, highest first
--   level    { above = { k, d }, below = { k, d } } the brackets summed
--   odds     { key =, label =, k =, d = } outnumbered / even / with the numbers, where known,
--            counted in fights: a fight with several kills is one win, a group death one loss
--   best / worst  the class rows at either end (nil without a kill / a death)
--   total    entries counted
-- A death pinned on several players counts against each of them.
function Data:Matchups(scope)
    local classes, races, levels, odds, total = {}, {}, {}, {}, 0
    local G, done = self:Groups(), {} -- a group death or a fight with several kills counts once
    local function tally(t, key, ev)
        if not key then return end
        local m = t[key]
        if not m then m = { key = key, k = 0, d = 0 }; t[key] = m end
        if ev.k == "k" then m.k = m.k + 1 else m.d = m.d + 1 end
    end
    for _, ev in ipairs(self.db.history) do
        if (scope == "all" or (ev.w or "w") == scope) and ev.n ~= "(unknown)" then
            total = total + 1
            tally(classes, ev.c, ev)
            tally(races, ev.rc, ev)
            local diff = ev.l and ev.ml and ev.l - ev.ml
            local bracket = "unknown"
            if diff then
                for _, b in ipairs(LEVELS) do
                    if diff >= b[3] then bracket = b[1] break end
                end
            end
            tally(levels, bracket, ev)
            local inst = G.inst[ev]
            if not (inst and done[inst]) then
                local a, f = ev.a, ev.f
                if inst then
                    done[inst] = true
                    for _, other in ipairs(inst.events) do
                        if other.a and (not a or other.a > a) then a = other.a end
                        if other.f and (not f or other.f > f) then f = other.f end
                    end
                    -- killed by a group: at least that many enemies were on me (kills in
                    -- one fight may have come one after another, so they prove nothing)
                    if inst.kind == "d" and a and (not f or #inst.names > f) then f = #inst.names end
                end
                if a and f then tally(odds, f > a and "out" or (f < a and "adv" or "even"), ev) end
            end
        end
    end
    local out = { classes = {}, races = {}, levels = {}, total = total }
    for _, m in pairs(classes) do out.classes[#out.classes + 1] = m end
    table.sort(out.classes, function(a, b)
        local na, nb = a.k - a.d, b.k - b.d
        if na ~= nb then return na > nb end
        if a.k ~= b.k then return a.k > b.k end
        return a.key < b.key
    end)
    for _, m in pairs(races) do out.races[#out.races + 1] = m end
    table.sort(out.races, function(a, b)
        local ta, tb = a.k + a.d, b.k + b.d
        if ta ~= tb then return ta > tb end
        return a.key < b.key
    end)
    for _, b in ipairs(LEVELS) do
        if levels[b[1]] then levels[b[1]].label = b[2]; out.levels[#out.levels + 1] = levels[b[1]] end
    end
    if levels.unknown then levels.unknown.label = "Level unknown"; out.levels[#out.levels + 1] = levels.unknown end
    out.odds = {}
    for _, o in ipairs({ { "out", "Outnumbered" }, { "even", "Even numbers" }, { "adv", "With the numbers" } }) do
        if odds[o[1]] then odds[o[1]].label = o[2]; out.odds[#out.odds + 1] = odds[o[1]] end
    end
    local function sum(a, b)
        a, b = levels[a] or { k = 0, d = 0 }, levels[b] or { k = 0, d = 0 }
        return { k = a.k + b.k, d = a.d + b.d }
    end
    out.level = { above = sum("above5", "above1"), below = sum("below5", "below1") }
    local first, last = out.classes[1], out.classes[#out.classes]
    if first and first.k > 0 then out.best = first end
    if last and last.d > 0 and last ~= out.best then out.worst = last end
    return out
end
-- The history, newest first, narrowed by any of:
--   f.text  part of a player's name or of the zone (any case)
--   f.kind  "k" kills only, "d" deaths only
--   f.from / f.to  time() range, from <= t < to
function Data:History(f)
    f = f or {}
    local text = f.text and f.text ~= "" and f.text:lower() or nil
    local out, h = {}, self.db.history
    for i = #h, 1, -1 do
        local ev = h[i]
        if (not f.kind or ev.k == f.kind)
            and (not f.from or ev.t >= f.from) and (not f.to or ev.t < f.to)
            and (not text or ev.n:lower():find(text, 1, true) or (ev.z and ev.z:lower():find(text, 1, true))) then
            out[#out + 1] = ev
        end
    end
    return out
end

-- Counts events into n equal spans of time starting at `from`, each `width`
-- seconds: { { from =, to =, kills =, deaths = }, ... }. A death shared by
-- several players counts once.
function Data.Buckets(events, from, width, n)
    local out, died = {}, {}
    for i = 1, n do out[i] = { from = from + (i - 1) * width, to = from + i * width, kills = 0, deaths = 0 } end
    for _, ev in ipairs(events) do
        local b = out[math.floor((ev.t - from) / width) + 1]
        if b then
            if ev.k == "k" then
                b.kills = b.kills + 1
            elseif not died[ev.t] then
                died[ev.t] = true
                b.deaths = b.deaths + 1
            end
        end
    end
    return out
end

local function less(counts, z)
    counts[z] = (counts[z] or 1) - 1
    if counts[z] <= 0 then counts[z] = nil end
end

-- Takes one entry out of the history, and out of the player's counts and the
-- lifetime stats with it (a death blamed on the wrong player, say).
function Data:DeleteEvent(ev)
    local h, at = self.db.history, nil
    for i = #h, 1, -1 do
        if h[i] == ev then at = i break end
    end
    if not at then return false end
    table.remove(h, at)
    local st, z = self.db.stats, mainZone(ev.z)
    if ev.k == "k" then
        st.kills = math.max(0, st.kills - 1)
        less(st.killZones, z)
        if ev.r then st.revenge = math.max(0, st.revenge - 1) end
    else
        local shared = false -- the same death is still pinned on someone else
        for _, o in ipairs(h) do
            if o.k == "d" and o.t == ev.t then shared = true break end
        end
        if not shared then
            st.deaths = math.max(0, st.deaths - 1)
            less(st.deathZones, z)
        end
    end
    local key = U.Key(ev.n)
    local e = key and self.db.players[key]
    if e then
        for i = #e.log, 1, -1 do
            if e.log[i].t == ev.t and e.log[i].k == ev.k then table.remove(e.log, i) break end
        end
        local last -- their latest remaining entry of this kind
        for i = #h, 1, -1 do
            if h[i].k == ev.k and U.Key(h[i].n) == key then last = h[i] break end
        end
        if ev.k == "k" then
            e.kills = math.max(0, e.kills - 1)
            e.lastKill, e.killZone = last and last.t, last and last.z
        else
            e.deaths = math.max(0, e.deaths - 1)
            e.lastDeath, e.deathZone = last and last.t, last and last.z
        end
    end
    self.rev = self.rev + 1
    return true
end

-- players that alert, lifetime deaths, lifetime kills
function Data:Totals()
    local marked = 0
    for _, e in pairs(self.db.players) do
        if alerts(e) then marked = marked + 1 end
    end
    return marked, self.db.stats.deaths, self.db.stats.kills
end

local function top(counts)
    local best, n = nil, 0
    for k, v in pairs(counts) do
        if v > n or (v == n and best and k < best) then best, n = k, v end
    end
    return best, n
end

-- Lifetime stats as { label, value } lines for the Stats tab and /mfd stats
function Data:Stats()
    local st = self.db.stats
    local victims, killers, alerting = 0, 0, 0
    local nemesis, prey
    for _, e in pairs(self.db.players) do
        if e.kills > 0 then victims = victims + 1 end
        if e.deaths > 0 then killers = killers + 1 end
        if alerts(e) then alerting = alerting + 1 end
        if e.deaths > 0 and (not nemesis or e.deaths > nemesis.deaths or (e.deaths == nemesis.deaths and e.name < nemesis.name)) then nemesis = e end
        if e.kills > 0 and (not prey or e.kills > prey.kills or (e.kills == prey.kills and e.name < prey.name)) then prey = e end
    end
    local kz, kzn = top(st.killZones)
    local dz, dzn = top(st.deathZones)
    -- from the game's own statistics: the kills from before the addon was installed too
    local hk, kb, chars = ns.Life:Totals()
    local function allTime(n, count)
        if not n then return "-" end
        return count > 1 and ("%d (%d characters)"):format(n, count) or tostring(n)
    end
    local ratio = st.deaths > 0 and ("%.2f"):format(st.kills / st.deaths) or (st.kills > 0 and "flawless" or "-")
    local lines = {
        { "Tracking since", date("%Y-%m-%d", st.since) },
        { "Kills", st.kills }, -- recorded by the addon
        { "All-time honorable kills", allTime(hk, chars) },
        { "Deaths", st.deaths },
        { "Kills per death", ratio },
        { "Revenge kills", st.revenge },
        { "Different players killed", victims },
        { "Different players who killed you", killers },
        { "Players you get alerts for", alerting },
        { "Nemesis", nemesis and ("%s (killed you %d, you killed them %d)"):format(nemesis.name, nemesis.deaths, nemesis.kills) or "-" },
        { "Favorite prey", prey and ("%s (%d kills)"):format(prey.name, prey.kills) or "-" },
        { "Best hunting ground", kz and ("%s (%d kills)"):format(kz, kzn) or "-" },
        { "Deadliest zone", dz and ("%s (%d deaths)"):format(dz, dzn) or "-" },
    }
    -- on players only: "-" where the game has no such count
    table.insert(lines, 4, { "All-time PvP killing blows", allTime(kb, chars) })
    local goats = {}
    for i, m in ipairs(self:Buddies("w")) do
        if i > 5 then break end
        goats[#goats + 1] = ("%s (%d)"):format(m.name, m.kills)
    end
    lines[#lines + 1] = { "Battle buddies", #goats > 0 and table.concat(goats, ", ") or "-" }
    return lines
end
