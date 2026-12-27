-- Marked for Death - Purge.lua
-- The Purge: an event for a party, a raid or a whole guild, where the most
-- killing blows on enemy players in world PvP wins. In three steps:
--   1. Proposed: someone picks who it is for and how long it lasts
--      (Events > The Purge, or /mfd purge propose).
--   2. Sign-up: everyone it is for who runs the addon gets a sign-up check, and
--      signs up or declines. The driver (the proposer, to begin with) sees who
--      has, and starts it once two have signed up. It closes instead when the
--      driver cancels it or has not started it within a minute.
--   3. Started: a countdown, then it runs.
--      Anyone it is for can still join while it runs; their killing blows
--      count from then.
-- Several can be on at once in the same guild or group (a few players who
-- want a short one, others a long one), but a player is in at most one event
-- at a time (ns.Events): to join another, leave the one you are in.
-- When the driver leaves (opts out, leaves, goes AFK, or is not heard from:
-- they send a word at least every half minute, every 10s during sign-up), anyone in it can take over
-- and drive: start it, call it off, end it early. A new driver of one not yet
-- started has a minute from then. Only the killing blows of those in it count. Invitations follow a setting: always, not inside dungeons,
-- raids, battlegrounds and arenas (shown on leaving, if sign-up is still open),
-- or never. The leaderboard meter on the compact tracker shows the standings.
--
-- Over the wire (addon messages, prefix "MFD"): a guild Purge on the guild
-- channel, a party or raid one on the group's (party or raid, whichever the
-- group is now, so a party that becomes a raid keeps its Purge). Each message
-- names its Purge by id:
--   P1;a=start;id=..;by=Name;sc=party|raid|guild;len=minutes;at=proposed when[;s=start;e=end][;dr=driver;dt=since]
--       the Purge as it stands: s and e once started; dr when someone else drives it now
--       race=Gnome;rf=Gnome: Pest Control on that race; gw=Guild: a Guild War on that guild;
--       goal=N: the first to N killing blows wins
--   P1;a=in;id=..;kb=N   I am in, with my killing blows so far (and so in no other)
--   P1;a=no;id=..        I opted out
--   P1;a=out;id=..       I have left it (after opting in)
--   P1;a=stop;id=..[;r=time|few]  called off (r: not started in time, too few signed up), or ended
--                        early (only its driver can)
--   P1;a=lead;id=..;dt=N I drive it now (the driver had left)
--   P1;a=drop;id=..      I stop driving it (gone AFK)
--   P1;a=post;id=..      I posted the wrap-up
--   P1;a=ask             at login, or on joining a group: which Purges are on?
-- Answers to an ask wait a few seconds, a different time for everyone, and are
-- not sent when somebody else has answered meanwhile.
--   db.purges = { [id] = { id, by, sc, len, at, s, e, dr = driver (when not by), dt = driving since,
--                gone = true (the driver has left), jt = when I joined,
--                me = true (in), no = true (opted out),
--                stop = true (called off or ended early), off = why it never ran, endAt = when it stopped,
--                done = true (results shown), seen = true (invitation shown or not needed),
--                asked = true (sign-up check shown), told = true (told in chat instead),
--                hid = true / pull = true (sign-up check closed / reopened), was = true (took part),
--                bank = killing blows from before I left,
--                ch = the character (Data.Me) the fields about me are for; another
--                character's are kept in mine = { [ch] = { me =, jt =, ... } },
--                board = { [key] = { name =, kb =, no = true, t = } } } }
local _, ns = ...
local U, Data = ns.U, ns.Data

local Purge = {}
ns.Purge = Purge

local DEFAULT_MIN, MIN_MIN, MAX_MIN = 60, 5, 720
local COUNTDOWN = 10         -- seconds from final to the start
local LAPSE = 60             -- seconds the driver has to start it, else it closes
local GRACE = 15             -- more for the others, so the driver's word that it closed comes first
local BEAT = 30              -- seconds between the driver's words while it is on
local SILENT = 75            -- seconds without a word from the driver: they have left
local BEAT_SIGNUP = 10       -- the same during sign-up, which lasts only a minute,
local SILENT_SIGNUP = 25     -- so a leader who drops can be taken over from in time
local RESEND_EVERY = 60      -- seconds between resending my count when someone asks
local TIE = 10               -- seconds in which two takeovers are settled by name
local MIN_PLAYERS = 2
local MAX_KB = 9999
local MAX_ON = 8             -- Purges on at once that are kept track of (more are ignored)
local KEEP_OFF = 120         -- seconds one that never ran is kept (to say why)
local SEND_EVERY = 5         -- seconds between my count going out
local RESULTS_WAIT = 10      -- seconds after the end for the last counts to arrive
local SHOW_AFTER = 3600      -- the meter and the view keep the results this long after the end
local ANSWER_WAIT = { 1, 8 } -- seconds before answering an ask (a random time between)
local SCOPES = { party = "your party", raid = "your raid", guild = "your guild" }
local ASK_EVERY = 30         -- seconds between asks to a group
local POST_GAP = 5           -- seconds between turns to post the wrap-up, when the one before has not
local WRAP_SOUND = 50111     -- SOUNDKIT.UI_RAID_BOSS_DEFEATED: the wrap-up fanfare
local TAG = "[Marked for Death] "

local lastSent, sentAt = nil, 0 -- my count, as last sent
local resendAt, resentAt = nil, -math.huge -- my count again, for someone who asked
local askedAt = -math.huge
local drawnAt = 0 -- when the meter and view were last redrawn for the time left
local focus -- the id of the one commands act on (when I am in none): the one on screen, or last picked
-- what each Purge needs only while the game runs: id -> { heard = { key -> GetTime() of their last
-- word }, from = since when I have listened, resultsAt, postAt, answerAt (to an ask), ledAt (last takeover) }
local rt = {}
local picks = {} -- what the form has picked for each kind: the race's token, the guild's name (the view, below)

local inGuild, inRaid, inGroup = U.InGuild, U.InRaid, U.InGroup
local function me() return ns.Social.MyName() or "Me" end
local function inBattleground() return ns.Match and ns.Match.InBattleground() end
local function driver(p) return p and (p.dr or p.by) end
-- I drive it (and have not stepped down)
local function mine(p) return p and U.Key(driver(p)) == U.Key(me()) and not p.gone end
local function since(p) return p.dt or p.at end

-- The fields of a Purge that are about me. The saved Purges are the account's,
-- so these are each character's own: on another character they are put away
-- (and back again when that one logs in), and the other character is not in it.
local PERSONAL = { "me", "no", "jt", "was", "bank", "done", "seen", "asked", "told", "hid", "pull" }
local function personal(p, ch)
    if not ch or p.ch == ch then return end
    -- (one from before characters were told apart is the old history's owner's)
    if not p.ch then p.ch = Data.db.legacy or ch end
    if p.ch == ch then return end
    if p.ch then
        local kept = {}
        for _, f in ipairs(PERSONAL) do kept[f], p[f] = p[f], nil end
        if next(kept) then
            p.mine = p.mine or {}
            p.mine[p.ch] = kept
        end
        local back = p.mine and p.mine[ch]
        if back then
            for _, f in ipairs(PERSONAL) do p[f] = back[f] end
            p.mine[ch] = nil
            if not next(p.mine) then p.mine = nil end
        end
    end
    p.ch = ch
end

-- every Purge I know of: id -> Purge
local function all()
    local db = Data.db
    if not db then return {} end
    if type(db.purges) ~= "table" then db.purges = {} end
    db.purge = nil -- (one at a time, before)
    if not Purge.testsCleared then -- made-up ones (/mfd test purge) last one session
        Purge.testsCleared = true
        for id, p in pairs(db.purges) do if p.test then db.purges[id] = nil end end
    end
    local ch = Data.Me()
    for _, p in pairs(db.purges) do personal(p, ch) end
    return db.purges
end
local function R(p)
    local r = rt[p.id]
    if not r then
        r = { heard = {}, from = GetTime(), ledAt = -math.huge }
        rt[p.id] = r
    end
    return r
end

-- the channels a Purge talks on: "guild", or "group" for a party or raid
local function family(sc) return sc == "guild" and "guild" or "group" end
local function heardOn(channel)
    if channel == "GUILD" then return "guild" end
    if channel == "PARTY" or channel == "RAID" then return "group" end
    return nil
end
-- where to send for this family now, or nil (not in one; in a battleground
-- the group channels are the match's)
local function channelFor(fam)
    if fam == "guild" then return inGuild() and "GUILD" or nil end
    if inBattleground() then return nil end
    return inRaid() and "RAID" or (inGroup() and "PARTY") or nil
end

-- "your party", "your raid", "your guild"
function Purge.Who(p) return SCOPES[p and p.sc or "guild"] or SCOPES.guild end

-- "proposed" (sign-up), "countdown", "running", "over" (it ran), "off" (it never did), or nil
local cur
function Purge.Phase(p, now)
    p = p or cur()
    if not p then return nil end
    now = now or time()
    if p.off then return "off" end
    if not p.s then
        if p.stop or now > since(p) + LAPSE + (mine(p) and 0 or GRACE) then return "off" end
        return "proposed"
    end
    if p.stop and now < p.s then return "off" end
    if p.stop or now >= p.e then return "over" end
    if now < p.s then return "countdown" end
    return "running"
end
local phase = Purge.Phase

local function active(p, now)
    local ph = phase(p, now)
    return ph == "proposed" or ph == "countdown" or ph == "running"
end
local function over(p, now)
    local ph = phase(p, now)
    return ph == "over" or ph == "off"
end
-- on, or over within the last hour: the view and the meter show it
local function shown(p, now)
    local ph = phase(p, now)
    if not ph or ph == "off" then return false end
    return ph ~= "over" or (now or time()) < p.e + SHOW_AFTER
end

-- every Purge I know of, newest first
function Purge.List()
    local list = {}
    for _, p in pairs(all()) do list[#list + 1] = p end
    table.sort(list, function(a, b)
        if a.at ~= b.at then return a.at > b.at end
        return a.id > b.id
    end)
    return list
end

-- the one I'm in, while it is on (at most one)
function Purge.Mine(now)
    for _, p in pairs(all()) do
        if p.me and active(p, now) then return p end
    end
    return nil
end

-- the one commands act on: mine, else the one on screen or last picked (while on), else the newest on
cur = function(now)
    local m = Purge.Mine(now)
    if m then return m end
    local t = all()
    local f = focus and t[focus]
    if f and active(f, now) then return f end
    local list = Purge.List()
    for _, p in ipairs(list) do if active(p, now) then return p end end
    if f then return f end -- (just over, or called off: still the one in question)
    for _, p in ipairs(list) do if shown(p, now) then return p end end
    return list[1]
end
function Purge.Current() return cur() end
function Purge.Get(id) return id and all()[id] end

-- who drives it now (starts it, calls it off, ends it early)
function Purge.Driver(p) return driver(p or cur()) end

-- the driver has left: stepped down, opted out or left, or not heard from for a while
function Purge.DriverGone(p)
    p = p or cur()
    if not p then return false end
    if p.gone then return true end
    local key = U.Key(driver(p))
    if key == U.Key(me()) then return false end
    local r = R(p)
    return GetTime() - (r.heard[key] or r.from) > (p.s and SILENT or SILENT_SIGNUP)
end

-- running: started, not yet over
function Purge.Running(now)
    local p = cur(now)
    return phase(p, now) == "running" and p or nil
end

-- how many are on (kind: only Purges, "purge", or only race hunts, "hunt")
function Purge.OnCount(now, kind)
    local n = 0
    for _, p in pairs(all()) do if active(p, now) and (not kind or Purge.Kind(p) == kind) then n = n + 1 end end
    return n
end

-- one I took part in is over, and the final scores are not in yet (or my wrap-up post is still due)
function Purge.Tallying(now)
    for _, p in pairs(all()) do
        if (p.me or p.was) and phase(p, now) == "over" and (not p.done or R(p).postAt ~= nil) then return p end
    end
    return nil
end

-- the one that never ran that I was in or proposed, last: why it did not (for the view)
function Purge.LastOff(now)
    for _, p in ipairs(Purge.List()) do
        if phase(p, now) == "off" and p.off and (p.me or U.Key(p.by) == U.Key(me())) then return p end
    end
    return nil
end

local function span(s)
    s = math.max(0, s)
    if s < 60 then return s .. "s" end
    local m = math.floor(s / 60)
    if m < 60 then return m .. "m" end
    if m % 60 == 0 then return math.floor(m / 60) .. "h" end
    return ("%dh %dm"):format(math.floor(m / 60), m % 60)
end

-- "42m left", "1h 5m left"
function Purge.Left(p, now) return span((p.e or 0) - (now or time())) .. " left" end

-- a few words on where it stands, for the meter: "waiting to start (42s)", "starts in 7s", "42m left", "final"
function Purge.Status(p, now)
    now = now or time()
    local ph = phase(p, now)
    if ph == "proposed" then
        local left = since(p) + LAPSE - now
        return left > 0 and ("waiting to start (" .. span(left) .. ")") or "waiting to start"
    end
    if ph == "countdown" then return "starts in " .. span(p.s - now) end
    if ph == "running" then return Purge.Left(p, now) end
    return p.done and "final" or "tallying"
end

-- "1 hour", "90 min"
local function length(minutes)
    if minutes % 60 == 0 then return minutes == 60 and "1 hour" or (minutes / 60 .. " hours") end
    return minutes .. " min"
end

-------------------------------------------------------------------------------
-- Pest Control (race hunts): a Purge on one race only (Events > Pest Control),
-- named for it: "Pest Control: Gnomes". p.race names the race
-- ("Gnome"), p.rf is its token ("Gnome", "NightElf": the same in every
-- language), and p.goal, when set, makes it a race to that many killing blows
-- instead of the most in the time (which is then only a limit).
-------------------------------------------------------------------------------
-- each race, many of them: by its token or name without spaces, lower case
local HUNTS = {
    gnome = "gnomes", human = "humans", nightelf = "night elves", dwarf = "dwarves", draenei = "draenei",
    worgen = "worgen", highorderskyborne = "High Order Skyborne", orc = "orcs", scourge = "undead", undead = "undead",
    tauren = "tauren", troll = "trolls", bloodelf = "blood elves", goblin = "goblins", pandaren = "pandaren",
}
-- the races of each side, for the races to hunt (any other race seen counts too)
local SIDES = {
    Alliance = { { "Human", "Human" }, { "Dwarf", "Dwarf" }, { "NightElf", "Night Elf" }, { "Gnome", "Gnome" } },
    Horde = { { "Orc", "Orc" }, { "Scourge", "Undead" }, { "Tauren", "Tauren" }, { "Troll", "Troll" } },
}
local function huntOf(race, rf)
    local function k(s) return s and s:lower():gsub("[%s'%-]", "") end
    return (rf and HUNTS[k(rf)]) or (race and HUNTS[k(race)]) or nil
end
Purge.GOALS = { 5, 10, 15, 25 }

-- the race, many of them: "Gnomes", "Night Elves", "Vulpera" (one not listed: as it is),
-- the guild: "<Gank Squad>", or "The Purge" (where room is short: the tracker)
function Purge.ShortName(p)
    if p and p.race then
        local h = huntOf(p.race, p.rf)
        return h and (h:gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end)) or p.race
    end
    if p and p.guild then return "<" .. p.guild .. ">" end
    if p and p.zone then return p.zone end
    if p and p.lms then return "Last Standing" end
    return "The Purge"
end
-- which list it is on: "hunt" (a race), "war" (a guild), "turf" (a place), "lms" (last one standing), or "purge"
function Purge.Kind(p)
    if not p then return "purge" end
    if p.race then return "hunt" end
    if p.guild then return "war" end
    if p.zone then return "turf" end
    if p.lms then return "lms" end
    return "purge"
end
-- "Pest Control: Gnomes", "Guild War: <Gank Squad>", "Turf War: Tarren Mill", "Last One Standing", or "The Purge"
function Purge.Name(p)
    local kind = Purge.Kind(p)
    if kind == "hunt" then return "Pest Control: " .. Purge.ShortName(p) end
    if kind == "war" then return "Guild War: " .. Purge.ShortName(p) end
    if kind == "turf" then return "Turf War: " .. Purge.ShortName(p) end
    if kind == "lms" then return "Last One Standing" end
    return "The Purge"
end
-- in a sentence: "the Purge", "Pest Control: Gnomes"
local function the(p) return Purge.Kind(p) == "purge" and "the Purge" or Purge.Name(p) end
-- "a Purge", "Pest Control: Gnomes"
local function aName(p) return Purge.Kind(p) == "purge" and "a Purge" or Purge.Name(p) end
-- who counts: "gnomes", "night elves", "Vulpera players", "members of <Gank Squad>"
function Purge.Prey(p)
    local kind = Purge.Kind(p)
    if kind == "hunt" then return huntOf(p.race, p.rf) or (p.race .. " players") end
    if kind == "war" then return "members of <" .. p.guild .. ">" end
    if kind == "turf" then return "enemy players in " .. p.zone end
    return "enemy players"
end
-- who wins: "Whoever gets the most killing blows in world PvP wins.",
-- "The first to 10 killing blows on gnomes wins."
function Purge.Rules(p)
    if p and p.lms then
        return "Die to an enemy player and you're out. The last one standing wins (if time runs out, the most killing blows of those still standing)."
    end
    if p and p.zone then
        if p.goal then return ("The first to %d killing blows in %s wins."):format(p.goal, p.zone) end
        return ("Whoever gets the most killing blows in %s wins."):format(p.zone)
    end
    if p and p.goal then return ("The first to %d killing blows on %s wins."):format(p.goal, Purge.Prey(p)) end
    if p and (p.race or p.guild) then return ("Whoever gets the most killing blows on %s wins."):format(Purge.Prey(p)) end
    return "Whoever gets the most killing blows in world PvP wins."
end

-- Each kind of event: its tab, its command and what one is called. Every
-- line that names the kind (rather than the event itself) goes through here,
-- so a Purge and a race hunt read the same way everywhere. pick: the form's
-- row for who counts (none: anyone), only: what the form says about it, goal:
-- it can be won by getting to a number first.
local KINDS = {
    purge = { tab = "The Purge", cmd = "/mfd purge", one = "Purge", many = "Purges", new = "New Purge" },
    -- (one on a race: Pest Control. "hunt" inside the code, /mfd hunt still works)
    hunt = { tab = "Pest Control", cmd = "/mfd pest", one = "Pest Control", many = "Pest Controls", new = "New Pest Control",
        pick = "Race", only = "Only killing blows on that race count.", goal = true, button = true, nothing = "No race to hunt yet.",
        none = "No race to hunt yet: none of the other side's races are known." },
    -- one on a guild: only its members count
    war = { tab = "Guild War", cmd = "/mfd war", one = "Guild War", many = "Guild Wars", new = "New Guild War",
        pick = "Guild", only = "Only killing blows on its members count.", goal = true, button = true, nothing = "No enemy guild picked yet.",
        none = "No enemy guild picked yet: type one's name in the box, or target one of its members." },
    -- one on a place: only killing blows there count
    turf = { tab = "Turf War", cmd = "/mfd turf", one = "Turf War", many = "Turf Wars", new = "New Turf War",
        pick = "Place", only = "Only killing blows there count.", goal = true, nothing = "No place picked yet.",
        none = "No place picked yet: type a subzone's or zone's name in the box." },
    -- an elimination: die to an enemy player and you're out
    lms = { tab = "Last Standing", cmd = "/mfd last", one = "Last One Standing", many = "Last One Standings", new = "New Last Standing",
        closed = true }, -- (closed: nobody can join once it has started)
}
Purge.KINDS = KINDS
-- of an event, or of a kind ("purge", "hunt", "war")
function Purge.KindInfo(p)
    if type(p) == "string" then return KINDS[p] or KINDS.purge end
    return KINDS[Purge.Kind(p)]
end
-- "No Purge is on.", "No Pest Control is on."
local function none(kind) return ("No %s is on."):format(Purge.KindInfo(kind or "purge").one) end

-- "first to 10", or nil (most in the time)
function Purge.GoalText(p) return p and p.goal and ("first to " .. p.goal) or nil end
-- its terms: "1 hour", "1 hour, first to 10" (minutes: how long it ran, when not p.len)
function Purge.Terms(p, minutes)
    local goal = Purge.GoalText(p)
    return length(minutes or p.len) .. (goal and (", " .. goal) or "")
end

-- a player of this race counts in this one: any race in a Purge
function Purge.IsPreyRace(p, race, rf)
    if not p.race then return true end
    if p.rf and rf then return rf:lower() == p.rf:lower() end
    return race ~= nil and U.Key(race) == U.Key(p.race)
end
-- a kill there counts in this one: anywhere, or in its place (z: "Sub zone, Zone"; the
-- place may be either part)
function Purge.InPlace(p, z)
    if not p.zone then return true end
    if type(z) ~= "string" then return false end
    local want = U.Key(p.zone)
    for part in z:gmatch("[^,]+") do if U.Key(part) == want then return true end end
    return false
end

-- a player of this race and guild counts in this one (guild: false or nil when in none)
function Purge.IsPreyPlayer(p, race, rf, guild)
    if p.guild and (not guild or U.Key(guild) ~= U.Key(p.guild)) then return false end
    return Purge.IsPreyRace(p, race, rf)
end

-- the enemy guilds to war on: my target's (when it is an enemy player in one),
-- then those of the players I have fought, most fights first. { { name, name } }
local MAX_PICKS = 5
-- (max: how many; the form's picker lists them all)
function Purge.EnemyGuilds(max)
    max = max or MAX_PICKS
    local out, have = {}, {}
    local function add(name)
        local key = U.Key(name)
        if key and not have[key] and #out < max then have[key] = true; out[#out + 1] = { name, name } end
    end
    if picks.war then add(picks.war) end -- (picked from Enemies > Guilds)
    if ns.Track and ns.Track:IsEnemyPlayer("target") then
        local info = ns.Track:Describe("target")
        if info and info.guild then add(info.guild) end
    end
    local mine = U.Str(U.Call(_G.UnitFactionGroup, "player"))
    for _, g in ipairs(Data:Guilds()) do
        if not (mine and g.faction == mine) then add(g.name) end
    end
    return out
end

-- the places to fight over: the one picked (by name), where I am, then where I have
-- fought most in world PvP. { { name, name } } With all: the zones too, after the
-- subzones (a Turf War on a zone counts anywhere in it).
function Purge.Places(all)
    local max = all and math.huge or MAX_PICKS
    local out, have = {}, {}
    local here = ns.Track and ns.Track.Zone and ns.Track.Zone()
    here = U.Key(U.SubZone(here))
    local function add(name)
        name = type(name) == "string" and U.Trim(name) or nil
        local key = U.Key(name)
        if key and key ~= "unknown" and not have[key] and #out < max then
            have[key] = true
            out[#out + 1] = { name, key == here and (name .. " (here)") or name }
        end
    end
    local place = U.SubZone
    local function zoneOf(z) return type(z) == "string" and U.Trim(z:match(",%s*(.+)$") or "") or nil end
    if picks.turf then add(picks.turf) end
    if ns.Track and ns.Track.Zone then add(place(ns.Track.Zone())) end
    if all and ns.Track and ns.Track.Zone then
        local z = zoneOf(ns.Track.Zone())
        if z and z ~= "" then add(z) end
    end
    local count, list = {}, {}
    for _, ev in ipairs(Data.db and Data.db.history or {}) do
        local z = (ev.w or "w") == "w" and (ev.k == "k" or ev.k == "d") and place(ev.z)
        local key = U.Key(z)
        if key then
            if not count[key] then count[key] = { name = z, n = 0 }; list[#list + 1] = count[key] end
            count[key].n = count[key].n + 1
        end
    end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name:lower() < b.name:lower() end)
    for _, c in ipairs(list) do add(c.name) end
    if all then
        local zones = {}
        for _, ev in ipairs(Data.db and Data.db.history or {}) do
            local z = (ev.w or "w") == "w" and zoneOf(ev.z)
            if z and z ~= "" and not zones[z] then zones[z] = true; zones[#zones + 1] = z end
        end
        table.sort(zones, function(a, b) return a:lower() < b:lower() end)
        for _, z in ipairs(zones) do add(z) end
    end
    return out
end

-- what can be picked for this kind: { { key, text } } (races, guilds, places), and the spec each makes
function Purge.Targets(kind, all)
    if kind == "hunt" then return Purge.Races() end
    if kind == "war" then return Purge.EnemyGuilds(all and math.huge or nil) end
    if kind == "turf" then return Purge.Places(all) end
    return {}
end
local function specOf(kind, t)
    if not t then return nil end
    if kind == "hunt" then return { rf = t[1], race = t[2] } end
    if kind == "war" then return { guild = t[1] } end
    if kind == "turf" then return { zone = t[1] } end
    return nil
end
Purge.SpecOf = specOf

-- the races to hunt: the other side's, then any other race met among enemies
-- in world PvP. Never my own side's (not even one recorded without a faction).
-- { { token, name } }
function Purge.Races()
    local mine = U.Str(U.Call(_G.UnitFactionGroup, "player"))
    local other = mine == "Horde" and "Alliance" or (mine == "Alliance" and "Horde") or nil
    local out, have = {}, {}
    local function skip(r) have[r[1]:lower()] = true; have[r[2]:lower():gsub("%s", "")] = true end
    for _, side in ipairs({ "Alliance", "Horde" }) do
        if side ~= other then for _, r in ipairs(SIDES[side]) do skip(r) end end -- mine (or, not knowing mine, both)
    end
    if other then for _, r in ipairs(SIDES[other]) do out[#out + 1] = { r[1], r[2] }; skip(r) end end
    -- one per race: some records of a race carry its token and some don't
    -- ("High Order Skyborne", "Skyborne"), and a token may come under more than one
    -- name. First what token each name has (if any record says), then one per token
    -- (or per name, with none), named by the first name in the alphabet.
    local met, tokenOf = {}, {}
    for _, e in pairs(Data.db and Data.db.players or {}) do
        local name = U.Str(e.race)
        if name and mine and e.faction ~= mine and (e.kills or 0) + (e.deaths or 0) > 0 then
            local nkey, rf = name:lower():gsub("%s", ""), U.Str(e.raceFile)
            met[nkey] = met[nkey] or name
            if rf then tokenOf[nkey] = rf end
        end
    end
    local extra, byKey = {}, {}
    for nkey, name in pairs(met) do
        local rf = tokenOf[nkey]
        local key = rf and rf:lower():gsub("%s", "") or nkey
        if not have[nkey] and not have[key] then
            local r = byKey[key]
            if not r then
                r = { rf or name, name }
                byKey[key] = r
                extra[#extra + 1] = r
            elseif name < r[2] then
                r[2] = name
            end
        end
    end
    table.sort(extra, function(a, b) return a[2] < b[2] end)
    for _, r in ipairs(extra) do out[#out + 1] = r end
    return out
end

-- "Dara Quill's Purge", "your Purge", "Dara Quill's Pest Control: Humans"
local function whose(p)
    local n = Purge.Kind(p) == "purge" and "Purge" or Purge.Name(p)
    return U.Key(p.by) == U.Key(me()) and ("your " .. n) or (p.by .. "'s " .. n)
end
Purge.Whose = whose

-- a kill that counts: any enemy player, or for a hunt one of that race, for a war one of that guild
function Purge.IsPrey(p, ev) return Purge.IsPreyPlayer(p, ev.rc, ev.rf, ev.g) and Purge.InPlace(p, ev.z) end

-- My killing blows on players in world PvP since it started, or I joined
function Purge.Count(p)
    p = p or cur()
    if not p or not p.me or not p.s then return 0 end
    local from, to, n, h = math.max(p.s, p.jt or p.s), p.e, 0, Data.db.history
    local out = Purge.Out(p) -- (Last One Standing: nothing counts after I'm out)
    for i = #h, 1, -1 do
        local ev = h[i]
        if ev.t < from then break end
        if ev.t < to and (not out or ev.t <= out) and ev.k == "k" and ev.v == "blow" and (ev.w or "w") == "w" and Data:IsMine(ev) and Purge.IsPrey(p, ev) then n = n + 1 end
    end
    return math.min(n + (p.bank or 0), MAX_KB)
end

-- Last One Standing: when an enemy player killed me in world PvP since it started (I'm out), or nil
function Purge.Out(p)
    if not (p and p.lms and p.me and p.s) then return nil end
    local from, to, h, out = p.s, p.e, Data.db.history, nil
    for i = #h, 1, -1 do
        local ev = h[i]
        if ev.t < from then break end
        if ev.t < to and ev.k == "d" and (ev.w or "w") == "w" and Data:IsMine(ev) then out = ev.t end
    end
    return out
end

-- the event I'm in, for ns.Events: at most one at a time, of any kind
if ns.Events then
    ns.Events.Register({ name = "The Purge", Mine = function()
        local p = Purge.Mine()
        if p then return p, whose(p) end
    end })
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
function Purge.Encode(a, p, kb, x)
    if a == "ask" then return "P1;a=ask" end
    -- the kinds older copies of the addon don't know start as P2, which they
    -- don't read (as P1 they would take a Guild War for a Purge, every kill counting);
    -- the rest of what is said about it they drop, not knowing its id
    local v = (a == "start" and (p.guild or p.zone or p.lms)) and "P2;" or "P1;"
    local text = v .. "a=" .. a .. ";id=" .. p.id
    if a == "start" then
        text = text .. (";by=%s;sc=%s;len=%d;at=%d"):format(p.by, p.sc or "guild", p.len, p.at)
        if p.s then text = text .. (";s=%d;e=%d"):format(p.s, p.s + p.len * 60) end
        if p.dr then text = text .. (";dr=%s;dt=%d"):format(p.dr, since(p)) end
        if p.race then text = text .. ";race=" .. p.race .. (p.rf and (";rf=" .. p.rf) or "") end
        if p.guild then text = text .. ";gw=" .. (p.guild:gsub("[;=|]", "")) end
        if p.zone then text = text .. ";tz=" .. (p.zone:gsub("[;=|]", "")) end
        if p.lms then text = text .. ";lms=1" end
        if p.goal then text = text .. ";goal=" .. p.goal end
    end
    if a == "lead" then text = text .. ";dt=" .. since(p) end
    if a == "in" then text = text .. ";kb=" .. (kb or 0) .. (x and (";x=" .. x) or "") end
    if a == "stop" and kb then text = text .. ";r=" .. kb end -- why it was called off
    return text
end

local function int(v)
    v = tonumber(v)
    return v and v == math.floor(v) and math.abs(v) < 2 ^ 31 and v or nil -- (not "inf", nor a time past 2038)
end

function Purge.Decode(text)
    local v = type(text) == "string" and text:sub(1, 3)
    if v ~= "P1;" and v ~= "P2;" then return nil end
    if text:find("|", 1, true) then return nil end -- (no colours, links or textures in the names it brings)
    local f = {}
    for k, v in text:gmatch(";(%a+)=([^;]*)") do f[k] = v end
    local a = f.a
    if a == "ask" then return { a = a } end
    if a ~= "start" and a ~= "in" and a ~= "no" and a ~= "out" and a ~= "stop" and a ~= "lead" and a ~= "drop" and a ~= "post" then return nil end
    if not f.id or f.id == "" or #f.id > 64 then return nil end
    local m = { a = a, id = f.id }
    if a == "start" then
        local len, at, s, e, by = int(f.len), int(f.at), int(f.s), int(f.e), f.by and U.Trim(f.by)
        if not len or len < MIN_MIN or len > MAX_MIN or not at then return nil end
        if not by or by == "" or #by > 48 then return nil end
        if (s == nil) ~= (e == nil) or (s and e - s ~= len * 60) then return nil end
        m.by, m.len, m.at, m.s, m.e = by, len, at, s, e
        local dr, dt = f.dr and U.Trim(f.dr), int(f.dt)
        if dr and dr ~= "" and #dr <= 48 and dt then m.dr, m.dt = dr, dt end
        m.sc = f.sc or "guild"
        if not SCOPES[m.sc] then return nil end
        local race = f.race and U.Trim(f.race)
        if race and race ~= "" and #race <= 40 then
            m.race = race
            m.rf = f.rf and f.rf:match("^[%a]+$") and #f.rf <= 40 and f.rf or nil
        end
        local guild = f.gw and U.Trim(f.gw)
        if guild and guild ~= "" and #guild <= 48 and not m.race then m.guild = guild end
        local zone = f.tz and U.Trim(f.tz)
        if zone and zone ~= "" and #zone <= 64 and not m.race and not m.guild then m.zone = zone end
        m.lms = f.lms == "1" and not m.race and not m.guild and not m.zone or nil
        local goal = int(f.goal)
        m.goal = (m.race or m.guild or m.zone) and goal and goal >= 1 and goal <= MAX_KB and goal or nil
    elseif a == "stop" then
        m.r = (f.r == "time" or f.r == "few" or f.r == "goal" or f.r == "last") and f.r or nil
    elseif a == "lead" then
        m.dt = int(f.dt)
        if not m.dt then return nil end
    elseif a == "in" then
        local kb = int(f.kb)
        if not kb or kb < 0 or kb > MAX_KB then return nil end
        m.kb = kb
        m.x = int(f.x) -- (Last One Standing: when they were knocked out)
    end
    return m
end

-- to everyone in this family of channels ("guild" or "group"); false when there is no way now
local function send(text, fam)
    local channel = channelFor(fam)
    if not channel then return false end
    ns.Social.Queue(channel, nil, text, 1) -- (ahead of the leaderboard's and bounties': an event can't wait)
    return true
end
-- this message about this Purge, to everyone it is for
-- (a made-up one, /mfd test purge, tells nobody)
local function tell(p, a, extra, x)
    if p.test then return true end
    return send(Purge.Encode(a, p, extra, x), family(p.sc))
end

local function changed()
    Purge.rev = (Purge.rev or 0) + 1
    if ns.Compact then ns.Compact:Refresh() end
    if Purge.Refresh then Purge:Refresh() end -- the Purge view
    if Purge.KeepInvite then Purge.KeepInvite() end -- the invitation, while it still fits
    if Purge.ShowCheck then Purge.ShowCheck() end -- the sign-up check
    if ns.HuntTarget then ns.HuntTarget:Refresh() end -- a race hunt's target button
end

-- my count (or my opting in) in this one to the others: now, or at the next pump once SEND_EVERY has passed
local function sendMine(p, force)
    if not p or not p.me or p.done then return end
    local kb, out = Purge.Count(p), Purge.Out(p)
    local key = p.id .. ":" .. kb .. ":" .. tostring(out)
    if not force and (key == lastSent or GetTime() - sentAt < SEND_EVERY) then return end
    if not tell(p, "in", kb, out) then return end -- again once it can go
    lastSent, sentAt = key, GetTime()
    changed() -- my own bar
end

-------------------------------------------------------------------------------
-- What the player does
-------------------------------------------------------------------------------
-- Which a Purge proposed now is for when nobody says: the group I am in, else the guild
function Purge.DefaultScope()
    if inRaid() then return "raid" end
    if inGroup() then return "party" end
    return "guild"
end

-- the event I'm in, other than this one: "You're in Dara Quill's Purge. Leave it first."
local function busyWhy(except)
    if not ns.Events then return nil end
    local e, label = ns.Events.Busy(except) -- (both values: not through an `and`)
    if e then return ("You're in %s. Leave it first."):format(label) end
    return nil
end

-- why one of this kind ("purge", "hunt") for this many cannot be proposed now, or nil when it can
function Purge.Why(sc, kind)
    local k = Purge.KindInfo(kind or "purge")
    if not SCOPES[sc] then return "Pick party, raid or guild." end
    if sc == "guild" and not inGuild() then return "You're not in a guild." end
    if sc == "raid" and not inRaid() then return "You're not in a raid." end
    if sc == "party" and not inGroup() then return "You're not in a party." end
    if sc == "party" and inRaid() then return "You're in a raid. Pick Raid instead." end
    if sc ~= "guild" and inBattleground() then return ("You can't propose a party or raid %s in a battleground."):format(k.one) end
    local busy = busyWhy()
    if busy then return busy end
    local t = Purge.Tallying()
    if t then return ("Wait for %s's results."):format(the(t)) end
    if Purge.OnCount() >= MAX_ON then return "Too many events are on. Wait for one to end." end
    return nil
end

-- Step 1: propose one for my party, raid or guild, and opt in. Returns the
-- Purge, or nil and why not. minutes: how long it runs (for a race to a goal:
-- the limit). hunt: who counts, { race =, rf = } for a race hunt, { guild = } for a
-- guild war, and goal = to make it the first to that many.
function Purge:Propose(sc, minutes, hunt)
    sc = sc or Purge.DefaultScope()
    local no = Purge.Why(sc, type(hunt) == "table" and Purge.Kind(hunt) or "purge")
    if no then return nil, no end
    minutes = math.floor(tonumber(minutes) or DEFAULT_MIN)
    if minutes < MIN_MIN or minutes > MAX_MIN then
        return nil, ("Pick a length from %d minutes to %d hours."):format(MIN_MIN, MAX_MIN / 60)
    end
    local now = time()
    local p = { id = ("%d-%s"):format(now, me()), by = me(), sc = sc, len = minutes, at = now,
        board = {}, me = true, seen = true, asked = true }
    if type(hunt) == "table" then
        if U.Str(hunt.race) then p.race, p.rf = U.Str(hunt.race), U.Str(hunt.rf)
        -- (as it goes over the wire: no ; = | in it, so everyone has the same name)
        elseif U.Str(hunt.guild) then p.guild = U.Trim((hunt.guild:gsub("[;=|]", "")))
        elseif U.Str(hunt.zone) then p.zone = U.Trim((hunt.zone:gsub("[;=|]", "")))
        elseif hunt.lms then p.lms = true end
        local goal = tonumber(hunt.goal)
        p.goal = (p.race or p.guild or p.zone) and goal and goal >= 1 and math.floor(goal) or nil
    end
    all()[p.id] = p
    rt[p.id] = nil
    focus, lastSent = p.id, nil
    tell(p, "start")
    sendMine(p, true)
    changed()
    return p
end
Purge.Start = Purge.Propose -- (the old name)

-- Step 2: opt in (or, once it has started, join: my killing blows count from now)
function Purge:OptIn(p)
    p = p or cur()
    if not p or not active(p) then return nil, none(p) end
    if p.me then return nil, "You're already signed up." end
    if p.s and KINDS[Purge.Kind(p)].closed then return nil, ("%s can't be joined once it has started."):format(Purge.Name(p)) end
    local busy = busyWhy(p)
    if busy then return nil, busy end
    p.me, p.no, p.seen = true, nil, true
    if p.s then p.jt, p.was = time(), true end -- joined one on: it counts from now (on top of any from before)
    focus, lastSent = p.id, nil
    sendMine(p, true)
    changed()
    return p
end
Purge.Join = Purge.OptIn -- (the old name)

-- stop driving it, so someone else can (opting out, leaving, going AFK)
local function stepDown(p)
    if not mine(p) then return end
    p.gone = true
    tell(p, "drop")
end

function Purge:OptOut(p)
    p = p or cur()
    if not p then return nil, none() end
    if phase(p) ~= "proposed" then return nil, "Sign-up is closed." end
    if p.no then return nil, "You've already declined." end
    stepDown(p)
    p.me, p.no, p.seen, p.pull = nil, true, true, nil
    tell(p, "no")
    changed()
    return p
end

-- after the start: drop out (my killing blows stop counting)
function Purge:Leave(p)
    p = p or Purge.Mine() or cur()
    local ph = phase(p)
    if ph == "proposed" then
        local q, why = self:OptOut(p)
        return q, why, "declined"
    end
    if (ph ~= "countdown" and ph ~= "running") or not p.me then return nil, p and ("You're not in %s."):format(the(p)) or none() end
    stepDown(p)
    p.bank, p.was = Purge.Count(p), true -- kept if I join again
    p.me = nil
    tell(p, "out")
    changed()
    return p, nil, "left"
end

-- Step 3: the countdown begins (the driver, when they are ready)
function Purge:Go(p)
    p = p or cur()
    if phase(p) ~= "proposed" then return nil, ("There's no %s waiting to start."):format(Purge.KindInfo(p or "purge").one) end
    if not mine(p) then return nil, ("Only %s can start %s."):format(driver(p), the(p)) end
    local n = #Purge.Standings(p)
    if n < MIN_PLAYERS then -- not yet: sign-up stays open
        local more = MIN_PLAYERS - n
        return nil, ("Waiting for %d more %s."):format(more, more == 1 and "player" or "players")
    end
    p.s = time() + COUNTDOWN
    p.e = p.s + p.len * 60
    tell(p, "start")
    Purge.SayCountdown(p)
    changed()
    return p
end

-- call it off before it starts, or end it early (the driver)
function Purge:Stop(p)
    p = p or Purge.Mine() or cur()
    if not p or not active(p) then return nil, none(p) end
    if not mine(p) then return nil, ("Only %s can cancel or end %s."):format(driver(p), the(p)) end
    tell(p, "stop")
    local ph = phase(p)
    p.stop, p.endAt = true, time()
    if ph == "running" then
        p.e = time()
        sendMine(p, true)
    else
        p.off = ("You cancelled %s."):format(the(p))
    end
    changed()
    return p, nil, ph == "running" and "ended" or "cancelled"
end

-- the driver has left: drive it myself (anyone in it). One not yet started
-- then has a minute from now.
function Purge:TakeOver(p)
    p = p or Purge.Mine() or cur()
    if not p or not active(p) then return nil, none(p) end
    if mine(p) then return nil, ("You're already leading %s."):format(the(p)) end
    if not p.me then return nil, p.s and ("Join %s to take over."):format(the(p)) or "Sign up to take over." end
    if not Purge.DriverGone(p) then return nil, ("%s is still leading %s."):format(driver(p), the(p)) end
    p.dr, p.dt, p.gone = me(), time(), nil
    R(p).ledAt = GetTime()
    tell(p, "lead")
    changed()
    return p
end

-------------------------------------------------------------------------------
-- What the others send
-------------------------------------------------------------------------------
local function heardStart(m, sender, fam)
    if family(m.sc) ~= fam then return end -- a group's Purge on the guild channel, or the other way
    local now = time()
    local p = all()[m.id]
    if p then
        local r = R(p)
        r.answerAt = nil -- somebody answered the ask already
        -- a newer driver: who proposed it or one signed up to it (not from the future)
        local d = m.dr and p.board[U.Key(m.dr) or ""]
        local may = m.dr and ((d and not d.no) or U.Key(m.dr) == U.Key(p.by))
        if may and m.dt and m.dt > since(p) and m.dt <= now + 300 then p.dr, p.dt, p.gone = m.dr, m.dt, nil end
        if m.s and not p.s and not p.stop and U.Key(sender) == U.Key(driver(p)) then -- started: the countdown begins
            p.s, p.e = m.s, m.e
            if p.me then Purge.SayCountdown(p) end
            changed()
        end
        return
    end
    if m.e and m.e <= now then return end -- over
    if m.s and m.s > now + 300 then return end -- (the countdown is seconds: one starting far off is made up)
    if m.dt and m.dt > now + 300 then m.dr, m.dt = nil, nil end
    if not m.s and (now > (m.dt or m.at) + LAPSE + GRACE or m.at > now + 300) then return end -- a proposal nobody started
    if Purge.OnCount(now) >= MAX_ON then return end -- (enough to keep track of)
    p = { id = m.id, by = m.by, sc = m.sc, len = m.len, at = m.at, s = m.s, e = m.e, dr = m.dr, dt = m.dt, board = {},
        race = m.race, rf = m.rf, guild = m.guild, zone = m.zone, goal = m.goal, lms = m.lms }
    all()[m.id] = p
    rt[m.id] = nil
    R(p).heard[U.Key(sender)] = GetTime()
    changed()
end

-- a race to a goal: someone got there (name), so it is over, the same for everyone
-- who hears it. The driver says so too, for those who missed the count.
-- what everyone in it is told (name: who, when known)
local function sayReached(p, name)
    if not (p.me or p.was) then return end
    local who = not name and "Someone" or (U.Key(name) == U.Key(me()) and "You" or name)
    ns.Print(("|cffff4040%s got %d killing blows on %s first. %s is over.|r"):format(who, p.goal or 0, Purge.Prey(p), Purge.Name(p)))
end
local function reached(p, name, now)
    now = now or time()
    if not p.goal or p.stop or phase(p, now) ~= "running" then return end
    p.stop, p.endAt, p.e, p.won = true, now, now, name
    if mine(p) then tell(p, "stop", "goal") end
    sayReached(p, name)
    if p.me then sendMine(p, true) end -- (my final count)
    changed()
end
Purge.Reached = reached

-- Last One Standing: one left (or none), so it is over, the same for everyone who
-- sees it. The driver says so too.
local function sayLast(p)
    if not (p.me or p.was) then return end
    local top = Purge.Standings(p)[1]
    if top and not top.out then
        ns.Print(("|cffff4040%s %s the last one standing. %s is over.|r"):format(top.me and "You" or top.name, top.me and "are" or "is", Purge.Name(p)))
    else
        ns.Print(("|cffff4040Everyone is out. %s is over.|r"):format(Purge.Name(p)))
    end
end
local function lastOne(p, now)
    now = now or time()
    if not p.lms or p.stop or phase(p, now) ~= "running" then return end
    p.stop, p.endAt, p.e = true, now, now
    if mine(p) then tell(p, "stop", "last") end
    sayLast(p)
    if p.me then sendMine(p, true) end
    changed()
end

-- CHAT_MSG_ADDON
function Purge:OnMessage(prefix, text, channel, sender)
    local fam = heardOn(U.Str(channel))
    if U.Str(prefix) ~= "MFD" or not fam then return end
    local m = Purge.Decode(U.Str(text))
    sender = ns.Social.Short(sender)
    if not m or not sender or ns.Social.IsMe(U.Key(sender)) then return end
    if m.a == "ask" then
        -- each one on for the channel it came on gets an answer (from whoever is first)
        for _, on in pairs(all()) do
            local r = R(on)
            if active(on) and family(on.sc) == fam and not r.answerAt then
                r.answerAt = GetTime() + ANSWER_WAIT[1] + math.random() * (ANSWER_WAIT[2] - ANSWER_WAIT[1])
            end
        end
        -- and my count, so they have it too (not more than once a minute)
        local my = Purge.Mine()
        if my and family(my.sc) == fam and not resendAt and GetTime() - resentAt >= RESEND_EVERY then
            resendAt = GetTime() + ANSWER_WAIT[1] + math.random() * (ANSWER_WAIT[2] - ANSWER_WAIT[1])
        end
        return
    end
    if m.a == "start" then return heardStart(m, sender, fam) end
    local p = all()[m.id]
    if not p or family(p.sc) ~= fam then return end
    local key = U.Key(sender)
    local ph = phase(p)
    local r = R(p)
    r.heard[key] = GetTime()
    local drv = key == U.Key(driver(p))
    if m.a == "in" then
        if p.done or ph == "off" then return end -- too late: the results are out
        local had = p.board[key]
        local x = p.lms and p.s and (m.x or (had and had.x)) or nil -- (once out, out)
        p.board[key] = { name = sender, kb = m.kb, t = time(), x = x }
        if (not had or had.no) and mine(p) and p.s and not over(p) then
            ns.Print(("%s joined %s."):format(sender, the(p)))
        end
        if x and not (had and had.x) and (p.me or p.was) and not over(p) then -- knocked out
            ns.Print(("|cffff4040%s is out.|r %s standing."):format(sender, Purge.Players(Purge.Standing(p))))
        end
        if p.goal and m.kb >= p.goal then reached(p, sender) end
        -- in this one, so no longer in any other (in case their word that they left went missing)
        for _, q in pairs(all()) do
            local e = q ~= p and q.board[key]
            if e and not e.no and active(q) then
                q.board[key] = nil
                if key == U.Key(driver(q)) then q.gone = true end
            end
        end
    elseif m.a == "no" then
        if ph ~= "proposed" then return end
        p.board[key] = { name = sender, no = true, t = time() }
        if drv then p.gone = true end
    elseif m.a == "out" then
        p.board[key] = nil
        if drv then p.gone = true end
    elseif m.a == "drop" then
        if not drv or over(p) then return end
        p.gone = true
        if p.me then ns.Print(("%s is no longer leading %s. You can take over."):format(sender, the(p))) end
    elseif m.a == "lead" then
        if over(p) or m.dt > time() + 300 then return end
        local had = p.board[key]
        if not had or had.no then return end -- only those in it
        -- two at once: the one first by name drives, the same for everyone
        if GetTime() - r.ledAt < TIE and p.dr and key > U.Key(p.dr) then return end
        p.dr, p.dt, p.gone = sender, m.dt, nil
        r.ledAt = GetTime()
        if p.me then ns.Print(("%s is now leading %s."):format(sender, the(p))) end
    elseif m.a == "post" then
        p.posted = true -- somebody posted the wrap-up: not me as well
        r.postAt = nil
        return
    elseif m.a == "stop" then
        if not drv or over(p) then return end
        p.stop, p.endAt = true, time()
        if ph == "running" then
            p.e = time()
            if m.r == "goal" then -- someone reached the goal (the count comes, or came, from them)
                sayReached(p, nil)
            elseif m.r == "last" then -- one left standing
                sayLast(p)
            elseif p.me or p.was then ns.Print(("%s ended %s early."):format(sender, the(p))) end
            sendMine(p, true)
        else
            p.off = m.r == "few" and "Not enough players signed up."
                or m.r == "time" and (sender .. " didn't start " .. the(p) .. " within 1 minute.")
                or (sender .. " cancelled " .. the(p) .. ".")
            if p.me or p.asked then ns.Print(m.r and (Purge.Name(p) .. " was cancelled. " .. p.off) or p.off) end
        end
    end
    changed()
end

-------------------------------------------------------------------------------
-- The standings
-------------------------------------------------------------------------------
-- Everybody in it (opted in), most killing blows first: { { name, kb, me } }
function Purge.Standings(p)
    p = p or cur()
    if not p then return {} end
    local rows = {}
    local my = U.Key(me())
    for key, e in pairs(p.board) do
        if key ~= my and not e.no then rows[#rows + 1] = { name = e.name, kb = e.kb or 0, out = p.lms and e.x or nil } end
    end
    if p.me then rows[#rows + 1] = { name = me(), kb = Purge.Count(p), me = true, out = Purge.Out(p) } end
    table.sort(rows, function(a, b)
        -- Last One Standing: those still standing first, then the last to go out
        if (a.out == nil) ~= (b.out == nil) then return a.out == nil end
        if a.out and a.out ~= b.out then return a.out > b.out end
        if a.kb ~= b.kb then return a.kb > b.kb end
        return a.name:lower() < b.name:lower()
    end)
    return rows
end

-- Last One Standing: how many are still in it and not out
function Purge.Standing(p)
    local n = 0
    for _, r in ipairs(Purge.Standings(p)) do if not r.out then n = n + 1 end end
    return n
end

-- Those who opted out: { names }
function Purge.Declined(p)
    p = p or cur()
    local out = {}
    if not p then return out end
    for _, e in pairs(p.board) do if e.no then out[#out + 1] = e.name end end
    if p.no then out[#out + 1] = me() end
    table.sort(out)
    return out
end

-- The Purges the view shows: on, or over within the last hour. The one I'm in
-- (or last took part in) first, then the newest.
function Purge.ShownList(now, kind)
    local list, first = {}, nil
    for _, p in ipairs(Purge.List()) do
        if shown(p, now) and (not kind or Purge.Kind(p) == kind) then
            if not first and (p.me or p.was) then first = p else list[#list + 1] = p end
        end
    end
    if first then table.insert(list, 1, first) end
    return list
end

-- The Purge the meter shows: the one I'm in (or last took part in), else the newest on
function Purge.Shown(now)
    local list = Purge.ShownList(now)
    local p = list[1]
    if p and (p.me or p.was) then return p end
    for _, q in ipairs(list) do if active(q, now) then return q end end
    return p
end

local function blows(n) return n == 1 and "killing blow" or "killing blows" end
function Purge.Players(n) return n == 1 and "1 player" or (n .. " players") end

-- a place in the standings: ties share it ("2 2 4"), as on a scoreboard
-- two rows level with each other: the same killing blows and, in Last One Standing, out at the same time
local function level(a, b) return a ~= nil and b ~= nil and a.kb == b.kb and a.out == b.out end
function Purge.Place(rows, i)
    local place = i
    while place > 1 and level(rows[place - 1], rows[i]) do place = place - 1 end
    return place
end

-- the countdown has begun: one line, the same for the leader and the others
function Purge.SayCountdown(p)
    ns.Print(("|cffff4040%s starts in %s (%s).|r"):format(Purge.Name(p), span(p.s - time()), Purge.Players(#Purge.Standings(p))))
end

-- "Kill Er wins with 12 killing blows."
function Purge.Winner(p)
    p = p or cur()
    if not p then return "Nobody got a killing blow." end
    local rows = Purge.Standings(p)
    if p.lms then -- the last one standing; with several when time ran out, the most killing blows of those
        local top = rows[1]
        if not top then return "Nobody took part." end
        local standing = {}
        for _, r in ipairs(rows) do if not r.out then standing[#standing + 1] = r end end
        if #standing == 0 then return ("Everyone went down. %s lasted longest."):format(top.name) end
        if #standing == 1 then return ("%s is the last one standing, with %d %s."):format(top.name, top.kb, blows(top.kb)) end
        local tied = {}
        for _, r in ipairs(standing) do if r.kb == top.kb then tied[#tied + 1] = r.name end end
        local head = ("Time's up with %d standing. "):format(#standing)
        if #tied > 4 then tied = { tied[1], tied[2], tied[3], (#tied - 3) .. " more" } end
        if #tied > 1 then return head .. ("%s tied for first with %d %s each."):format(table.concat(tied, ", "), top.kb, blows(top.kb)) end
        return head .. ("%s wins with %d %s."):format(top.name, top.kb, blows(top.kb))
    end
    if p.goal and p.won then -- a race to a goal: who got there first
        for _, r in ipairs(rows) do
            if U.Key(r.name) == U.Key(p.won) then
                return ("%s got there first with %d %s."):format(r.name, r.kb, blows(r.kb))
            end
        end
    end
    local top = rows[1]
    if not top or top.kb == 0 then return "Nobody got a killing blow." end
    -- a race to a goal that ran out of time: the most wins, but nobody got there
    local short = p.goal and not p.won and ("Nobody got to %d. "):format(p.goal) or ""
    local tied = {}
    for _, r in ipairs(rows) do if r.kb == top.kb then tied[#tied + 1] = r.name end end
    if #tied > 4 then tied = { tied[1], tied[2], tied[3], (#tied - 3) .. " more" } end -- (fits the popup)
    if #tied > 1 then
        return short .. ("%s tied for first with %d %s each."):format(table.concat(tied, ", "), top.kb, blows(top.kb))
    end
    return short .. ("%s wins with %d %s."):format(top.name, top.kb, blows(top.kb))
end

-- "The Purge is over. Kill Er wins with 12 killing blows." (also for the tests)
function Purge.Result(p)
    p = p or cur()
    return Purge.Name(p) .. " is over. " .. Purge.Winner(p)
end

-- the wrap-up post: the result, then the runners-up and how many took part
function Purge.WrapUp(p)
    local rows = Purge.Standings(p)
    local lines = { Purge.Result(p) }
    local top = rows[1]
    if not top then return lines end
    local runners = {}
    for _, r in ipairs(rows) do
        -- (Last One Standing goes by the standings' order: the last ones out, not the most blows)
        local next
        if p.lms then next = not level(r, top) else next = r.kb < top.kb and r.kb > 0 end
        if next and #runners < 2 then runners[#runners + 1] = ("%s (%d)"):format(r.name, r.kb) end
    end
    local total = 0
    for _, r in ipairs(rows) do total = total + r.kb end
    local took = ("%s, %d %s total."):format(Purge.Players(#rows), total, blows(total))
    lines[2] = #runners > 0 and (("Runner%s-up: %s. "):format(#runners > 1 and "s" or "", table.concat(runners, ", ")) .. took) or took
    return lines
end

-- who posts the wrap-up, in turn: the leader if still here, then everyone in it
-- who is still around, by name. Each waits POST_GAP for the one before.
function Purge.Posters(p)
    p = p or cur()
    local heard = R(p).heard
    local list, seen = {}, {}
    local function add(key) if key and not seen[key] then seen[key] = true; list[#list + 1] = key end end
    if not Purge.DriverGone(p) then add(U.Key(driver(p))) end
    local keys = {}
    for key, e in pairs(p.board) do
        if not e.no and heard[key] and GetTime() - heard[key] < SILENT then keys[#keys + 1] = key end
    end
    if p.me then keys[#keys + 1] = U.Key(me()) end
    table.sort(keys)
    for _, k in ipairs(keys) do add(k) end
    return list
end

-- Where the wrap-up goes: back where the Purge came from. Guild chat for a
-- guild one; for a party or raid one, the chat of that same group (a party that
-- grew into a raid: the raid). Nil and why when I can't reach it from here: then
-- the next in line posts it.
function Purge.PostChannel(p)
    p = p or cur()
    if family(p.sc) == "guild" then
        if not inGuild() then return nil, "not in the guild" end
        return "GUILD"
    end
    if inBattleground() then return nil, "in a battleground" end -- its chat is the battleground's
    if not inGroup() then return nil, "not in a group" end
    -- the same group still: somebody else who was in it is in mine
    local my = U.Key(me())
    for key, e in pairs(p.board) do
        if key ~= my and not e.no and (U.True(U.Call(_G.UnitInParty, e.name)) or U.True(U.Call(_G.UnitInRaid, e.name))) then
            return inRaid() and "RAID" or "PARTY"
        end
    end
    return nil, "not in the same group"
end

local function wrapUp(p)
    if p.posted then return end
    if p.test then -- made up: shown to me only
        for _, line in ipairs(Purge.WrapUp(p)) do ns.Print("(test, not posted) " .. line) end
        p.posted = true
        return
    end
    local channel = Purge.PostChannel(p)
    local said = false
    if channel == "GUILD" then
        if Data:Settings().guildPosts then
            for _, line in ipairs(Purge.WrapUp(p)) do ns.Announce.GuildSay(line) end
            said = true
        end
    elseif channel and Data:Settings().partyPosts ~= "off" then
        for _, line in ipairs(Purge.WrapUp(p)) do U.Call(_G.SendChatMessage, TAG .. line, channel) end
        said = true
    end
    if said then
        p.posted = true
        tell(p, "post") -- so nobody else posts it too
    end
end

local function results(p)
    p.done = true
    local r = R(p)
    local rows = Purge.Standings(p)
    if (p.me or p.was) and #rows > 0 and Purge.ShowResults then Purge.ShowResults(p, true) end
    -- my turn to post the wrap-up, if nobody before me has
    local my = U.Key(me())
    for i, key in ipairs(Purge.Posters(p)) do
        if key == my then r.postAt = GetTime() + (i - 1) * POST_GAP end
    end
    if r.postAt and r.postAt <= GetTime() then -- first in line: now
        r.postAt = nil
        wrapUp(p)
    end
    changed()
end

-------------------------------------------------------------------------------
-- Invitations: shown when allowed, now or (not inside an instance) on leaving it
-------------------------------------------------------------------------------
-- may an invitation come up now? (the setting: "on", "world" or "off")
function Purge.InviteAllowed()
    local mode = Data:Settings().purgeInvites or "on"
    if mode == "off" then return false end
    if mode == "world" and U.True(U.Call(_G.IsInInstance)) then return false end
    return true
end

-- the driver's part, for one I drive: step down when AFK, close it when not
-- started in time, and a word now and then to say I'm still here
local function drive(p, now)
    if U.True(U.Call(_G.UnitIsAFK, "player")) then
        -- gone AFK: somebody else may drive it
        stepDown(p)
        ns.Print(("You're AFK and no longer leading %s."):format(the(p)))
        changed()
    elseif not p.s and now >= since(p) + LAPSE then
        -- not started within a minute: it closes
        local n = #Purge.Standings(p)
        p.stop, p.endAt = true, now
        if n < MIN_PLAYERS then
            p.off = ("Not enough players signed up (%d of %d)."):format(n, MIN_PLAYERS)
            tell(p, "stop", "few")
        else
            p.off = ("You didn't start %s within 1 minute."):format(the(p))
            tell(p, "stop", "time")
        end
        ns.Print(Purge.Name(p) .. " was cancelled. " .. p.off)
        changed()
    elseif p.me and GetTime() - sentAt >= (p.s and BEAT or BEAT_SIGNUP) then
        sendMine(p, true) -- still here
    end
end

-- one Purge's turn of the ticker: answers, the end, the results and the wrap-up
local function tick(p, now)
    local r = R(p)
    if mine(p) and active(p, now) then drive(p, now) end
    local ph = phase(p, now)
    if r.answerAt and GetTime() >= r.answerAt then
        r.answerAt = nil
        if active(p) then
            tell(p, "start")
            if p.me then sendMine(p, true) end
        end
    end
    -- told in chat instead of a popup: popups off, inside an instance, or I'm in another event
    local live = ph == "proposed" or ((ph == "countdown" or ph == "running") and not KINDS[Purge.Kind(p)].closed)
    if live and not p.told and not p.me and not p.no and not mine(p)
        and not (ph == "proposed" and p.asked) and not (ph ~= "proposed" and p.seen) then
        local busy = busyWhy(p)
        local showing = Purge.CheckShowing and Purge.CheckShowing()
        if busy or not Purge.InviteAllowed() or (ph == "proposed" and showing and showing ~= p) then
            p.told = true
            local label
            if ns.Events then label = select(2, ns.Events.Busy(p)) end
            ns.Print(Purge.OnLine(p, now) .. (label and (". You're in " .. label .. ".")
                or (". Type " .. Purge.KindInfo(p).cmd .. (ph == "proposed" and " to see it." or " to join."))))
        end
    end
    if ph == "running" and p.me then
        sendMine(p)
        if p.goal and Purge.Count(p) >= p.goal then
            sendMine(p, true) -- (everyone sees the count that did it)
            reached(p, me(), now)
            ph = phase(p, now)
        end
        if p.lms and not p.outSaid and Purge.Out(p) then -- knocked out
            p.outSaid = true
            sendMine(p, true)
            ns.Print(("|cffff4040You're out of %s.|r %s standing."):format(Purge.Name(p), Purge.Players(Purge.Standing(p))))
        end
    end
    -- Last One Standing: one left, or none
    if ph == "running" and p.lms and #Purge.Standings(p) >= MIN_PLAYERS and Purge.Standing(p) <= 1 then
        lastOne(p, now)
        ph = phase(p, now)
    end
    if ph ~= "over" then return end
    if p.done then
        if r.postAt and GetTime() >= r.postAt then
            r.postAt = nil
            wrapUp(p)
        end
        return
    end
    if not r.resultsAt then
        r.resultsAt = GetTime() + RESULTS_WAIT
        if p.me then sendMine(p, true) end -- the final count
        changed()
    elseif GetTime() >= r.resultsAt then
        r.resultsAt = nil
        results(p)
    end
end

-- the ones that are gone: never ran (after a while), or over for an hour
local function prune(now)
    local t = all()
    for id, p in pairs(t) do
        local ph = phase(p, now)
        local gone = (ph == "off" and now - (p.endAt or (since(p) + LAPSE + GRACE)) > KEEP_OFF)
            or (ph == "over" and p.done and now >= p.e + SHOW_AFTER and not (rt[id] and rt[id].postAt))
        if gone then
            t[id], rt[id] = nil, nil
            if focus == id then focus = nil end
        end
    end
end

-- a ticker: invitations, the countdown, my count, answers, the end
function Purge:Pump()
    local now = time()
    local list = Purge.List()
    if #list == 0 then return end
    if Purge.TestTick then Purge.TestTick(now) end
    for _, p in ipairs(list) do tick(p, now) end
    prune(now)
    local my = Purge.Mine(now)
    if resendAt and GetTime() >= resendAt then
        resendAt, resentAt = nil, GetTime()
        if my then sendMine(my, true) end
    end
    -- up for sign-up: the sign-up check; on already: the invitation to join one (when I'm in none)
    if Purge.ShowCheck then Purge.ShowCheck(nil, now) end
    if not (ns.Events and ns.Events.Busy()) and Purge.InviteAllowed() then
        for _, p in ipairs(Purge.List()) do
            local ph = phase(p, now)
            if (ph == "countdown" or ph == "running") and not p.seen and not p.me and not p.no and not KINDS[Purge.Kind(p)].closed then
                p.seen = true
                Purge.Invite(p)
                break
            end
        end
    end
    if Purge.InviteTick then Purge.InviteTick(nil, now) end
    if Purge.ShowCountdown then Purge.ShowCountdown(my, now) end
    if Purge.OnCount(now) > 0 and GetTime() - drawnAt >= 1 then
        drawnAt = GetTime()
        changed() -- the time left
    end
end

local function ask(fam)
    if fam == "group" then
        if GetTime() - askedAt < ASK_EVERY then return end
        askedAt = GetTime()
    end
    send(Purge.Encode("ask"), fam)
end

-- at login: ask the guild and the group which Purges are on
function Purge:Hello()
    if inGuild() then ask("guild") end
    if inGroup() then ask("group") end
end

-- GROUP_ROSTER_UPDATE: in a new group, ask what is on there
function Purge:RosterChanged()
    if inGroup() then ask("group") end
end

-- what declining says
-- the tab it is on: "The Purge" or "Race Hunt"
local function tabOf(p) return "Events > " .. Purge.KindInfo(p).tab end
function Purge.SayDeclined(p) ns.Print(("You declined %s. You can still join later from %s."):format(the(p), tabOf(p))) end
function Purge.SayWithdrew(p) ns.Print(("You withdrew from %s. You can sign up again until it starts."):format(the(p))) end

-- where they stand, in chat: every one on, and the standings of mine
local function sayStatus(kind)
    local any = false
    for _, on in ipairs(Purge.ShownList(nil, kind)) do
        if active(on) then
            any = true
            ns.Print(("%s for %s (%s) - %s. You're %s."):format(whose(on):gsub("^your", "Your"), SCOPES[on.sc or "guild"], Purge.Terms(on), Purge.Status(on),
                on.me and "signed up" or (on.no and "declined" or "not signed up")))
            if on.me then
                local rows = Purge.Standings(on)
                for i, r in ipairs(rows) do
                    if i > 5 then break end
                    print(("  %d. %s - %d"):format(Purge.Place(rows, i), r.name, r.kb))
                end
            end
        end
    end
    if not any then ns.Print(none(kind)) end
end

-- /mfd purge ...
-- a race to hunt named in a command: "gnome", "gnomes", "nightelf", "night" -> { token, name }
function Purge.RaceNamed(word)
    word = (word or ""):lower():gsub("[%s'%-]", "")
    if word == "" then return nil end
    for _, r in ipairs(Purge.Races()) do
        local a, b = r[1]:lower(), r[2]:lower():gsub("[%s'%-]", "")
        if word == a or word == b or word == b .. "s" or word == b:gsub("f$", "ves") or (#word >= 3 and b:sub(1, #word) == word) then return r end
    end
    return nil
end

-- a guild named in a command: as the addon has met it ("gank" -> "Gank Squad"), else as typed
function Purge.GuildNamed(text)
    text = U.Trim(text or "")
    if text == "" then return nil end
    local key = U.Key(text)
    local starts
    for _, g in ipairs(Data:Guilds()) do
        if g.key == key then return g.name end
        if not starts and #key >= 3 and g.key:sub(1, #key) == key then starts = g.name end
    end
    return starts or (#text <= 48 and text or nil)
end

-- the one a command for this kind acts on: as cur(), but only of that kind
local function curOf(kind, now)
    local c = cur(now)
    if c and Purge.Kind(c) == kind then return c end
    local list = Purge.List()
    for _, p in ipairs(list) do if Purge.Kind(p) == kind and active(p, now) then return p end end
    for _, p in ipairs(list) do if Purge.Kind(p) == kind and shown(p, now) then return p end end
    return nil
end

-- the commands, the same for each kind ("/mfd purge help", "/mfd hunt help")
local function help(kind)
    local k = KINDS[kind]
    local c = k.cmd
    print(("  %s - open the %s tab, or the sign-up check"):format(c, k.tab))
    if kind == "hunt" then
        print(("  %s propose <race> [first <kills>] [party | raid | guild] [minutes] - hunt one race: the most"):format(c))
        print(("      killing blows on it in the time, or the first to that many (e.g. %s propose orc first 10)"):format(c))
        print(("  %s macro - an action bar macro for the key that targets that race"):format(c))
    elseif kind == "turf" then
        print(("  %s propose [here | <place>] [first <kills>] [party | raid | guild] [minutes] - fight over one place: the"):format(c))
        print(("      most killing blows there in the time, or the first to that many (e.g. %s propose tarren mill first 10)"):format(c))
    elseif kind == "war" then
        print(("  %s propose [<guild> | target] [first <kills>] [party | raid | guild] [minutes] - war on one enemy"):format(c))
        print(("      guild: the most killing blows on its members, or the first to that many (e.g. %s propose target first 5)"):format(c))
        print(("  %s macro - an action bar macro for the key that targets its members"):format(c))
    else
        print(("  %s propose [party | raid | guild] [minutes] - propose one for your group or, if solo, your guild"):format(c))
    end
    print(("  %s signup | decline - answer the sign-up check (withdraw: take back a sign-up)"):format(c))
    if k.closed then
        print(("  %s leave - leave it (nobody can join once it has started)"):format(c))
    else
        print(("  %s join | leave - join or leave once it has started"):format(c))
    end
    print(("  %s start | cancel | end - start it, cancel it, or end it early (leader only)"):format(c))
    print(("  %s takeover - take over if the leader leaves or goes AFK"):format(c))
    print(("  %s status - where they stand"):format(c))
end

-- /mfd purge ..., /mfd pest ... (kind "hunt": a race hunt), /mfd war ... (kind "war")
-- a guild's or place's name typed with who it is for, before or after it ("raid Gank
-- Squad", "Tarren Mill guild"): the scope and the name (known(name): a guild met or a
-- place fought in, kept whole even if a word of it is a scope)
local function scoped(named, sc, known)
    local name = table.concat(named, " ")
    if #named == 1 and SCOPES[name:lower()] then return name:lower(), "" end
    if #named > 1 and not known(name) then
        if SCOPES[named[#named]:lower()] then
            sc = table.remove(named):lower()
        elseif SCOPES[named[1]:lower()] then
            sc = table.remove(named, 1):lower()
        end
        name = table.concat(named, " ")
    end
    return sc, name
end

function Purge:Command(arg, kind)
    kind = KINDS[kind or ""] and kind or "purge"
    local hunting = kind == "hunt"
    local warring = kind == "war"
    local verb, rest = U.Trim(arg or ""):lower():match("^(%S*)%s*(.-)$")
    local p, why
    local c = curOf(kind)
    local ph = phase(c)
    -- the verbs that act on one: on one of this kind (not another kind's)
    local acts = { start = 1, go = 1, now = 1, signup = 1, join = 1, ["in"] = 1, decline = 1, no = 1, optout = 1, withdraw = 1,
        out = 1, leave = 1, lead = 1, takeover = 1, drive = 1, stop = 1, ["end"] = 1, cancel = 1 }
    if acts[verb] and not c and verb ~= "start" then
        ns.Print(none(kind))
        return
    end
    if verb == "propose" or (verb == "start" and not (ph == "proposed" and mine(c))) then
        -- "propose", "propose raid", "propose 30", "propose guild 90";
        -- a hunt: "propose gnome", "propose night elf first 10 raid 60";
        -- a war: "propose Gank Squad first 5", "propose target guild 60"
        local sc, minutes, hunt, firstTo
        local words, orig, named = {}, {}, {} -- (orig: as typed, for a guild's name; named: its words)
        for word in rest:gmatch("%S+") do words[#words + 1] = word end
        for word in U.Trim(arg or ""):match("^%S*%s*(.-)$"):gmatch("%S+") do orig[#orig + 1] = word end
        local takesName = warring or kind == "turf"
        local i = 1
        while i <= #words do
            local word = words[i]
            local goalNext = tonumber(words[i + 1]) or (words[i + 1] == "to" and tonumber(words[i + 2]))
            -- (a guild's or place's name may have "first" in it: there, only "first 5" is a goal)
            if (word == "first" or word == "firstto") and (goalNext or not takesName) then
                firstTo = true
                if tonumber(words[i + 1]) then hunt = hunt or {}; hunt.goal = tonumber(words[i + 1]); i = i + 1 end
                if words[i + 1] == "to" and tonumber(words[i + 2]) then hunt = hunt or {}; hunt.goal = tonumber(words[i + 2]); i = i + 2 end
            elseif tonumber(word) then minutes = word
            elseif takesName then named[#named + 1] = orig[i] or word
            elseif SCOPES[word] then sc = word
            elseif hunting then
                local two = words[i + 1] and Purge.RaceNamed(word .. words[i + 1]) -- (two words: "night elf")
                local r = two or Purge.RaceNamed(word)
                if two then i = i + 1 end
                if r then hunt = hunt or {}; hunt.rf, hunt.race = r[1], r[2] else sc = word end
            else sc = word end
            i = i + 1
        end
        if hunting then
            hunt = hunt or {}
            if not hunt.race then
                local r = Purge.PickedRace()
                if r then hunt.rf, hunt.race = r[1], r[2] end
            end
            if firstTo and not hunt.goal then hunt.goal = 10 end
            if not hunt.race then why = "Name a race: " .. KINDS.hunt.cmd .. " propose gnome." end
        elseif warring then
            -- the guild's name, then (if that is no guild met) the last word may say who it is for
            local function met(n) for _, g in ipairs(Data:Guilds()) do if g.key == U.Key(n) then return true end end end
            sc, name = scoped(named, sc, met)
            hunt = hunt or {}
            if name:lower() == "target" then -- my target's guild
                local info = ns.Track and ns.Track:IsEnemyPlayer("target") and ns.Track:Describe("target")
                hunt.guild = info and info.guild or nil
                if not hunt.guild then why = "Target a member of an enemy guild first." end
            elseif name == "" then -- the one the tab has picked (else my target's, or the one fought most)
                local t = Purge.PickedTarget("war")
                hunt.guild = t and t[1]
                if not hunt.guild then why = "Name a guild: " .. KINDS.war.cmd .. " propose <guild name>, or target one of its members." end
            else
                hunt.guild = Purge.GuildNamed(name)
                if not hunt.guild then why = "That name is too long for a guild." end
            end
            if firstTo and not hunt.goal then hunt.goal = 10 end
        elseif kind == "turf" then
            -- the place's name ("here": where I am), then the last word may say who it is for
            local places = Purge.Places(true) -- (every place fought in, and the zones)
            local function find(n)
                local key, starts = U.Key(n), nil
                if not key then return nil end
                for _, pl in ipairs(places) do
                    if U.Key(pl[1]) == key then return pl[1] end
                    if not starts and #key >= 3 and U.Key(pl[1]):sub(1, #key) == key then starts = pl[1] end
                end
                return starts
            end
            sc, name = scoped(named, sc, find)
            hunt = hunt or {}
            if name:lower() == "here" then
                local z = ns.Track.Zone()
                hunt.zone = U.SubZone(z)
            elseif name == "" then
                local t = Purge.PickedTarget("turf")
                hunt.zone = t and t[1]
            else
                hunt.zone = find(name) or (#name <= 64 and name or nil)
                -- (a name not fought in counts as typed: it must be the place's whole name)
                if not find(name) and hunt.zone then
                    ns.Print(("No place you've fought in is called \"%s\": only kills in a place of exactly that name will count."):format(name))
                end
            end
            if not hunt.zone or U.Key(hunt.zone) == "unknown" then hunt.zone, why = nil, "Name a place: " .. KINDS.turf.cmd .. " propose Tarren Mill, or here." end
            if firstTo and not hunt.goal then hunt.goal = 10 end
        end
        if not why then
            if kind == "lms" then hunt = { lms = true } end
            p, why = self:Propose(sc, minutes, (hunting or warring or kind == "lms" or kind == "turf") and hunt or nil)
            if p then Purge.SayProposed(p) end
        end
    elseif verb == "start" or verb == "go" or verb == "now" then
        p, why = self:Go(c)
    elseif verb == "signup" or verb == "join" or verb == "in" then
        p, why = self:OptIn(c)
        if p then Purge.SayIn(p) end
    elseif verb == "decline" or verb == "no" or verb == "optout" or verb == "withdraw" or (verb == "out" and ph == "proposed") then
        local was = c.me
        p, why = self:OptOut(c)
        if p then if was then Purge.SayWithdrew(p) else Purge.SayDeclined(p) end end
    elseif verb == "leave" or verb == "out" then
        local how
        p, why, how = self:Leave(c)
        if p then ns.Print((how == "declined" and "You declined %s." or "You left %s."):format(the(p))) end
    elseif verb == "lead" or verb == "takeover" or verb == "drive" then
        p, why = self:TakeOver(c)
        if p then ns.Print(("You're now leading %s."):format(the(p))) end
    elseif verb == "stop" or verb == "end" or verb == "cancel" then
        local how
        p, why, how = self:Stop(c)
        if p then ns.Print((how == "ended" and "You ended %s early." or "You cancelled %s."):format(the(p))) end
    elseif verb == "macro" and KINDS[kind].button then
        if ns.HuntTarget then ns.HuntTarget:MakeMacro() end
    elseif verb == "" then
        if c and ph == "proposed" and Purge.CheckDue(c, nil, true) then Purge.PullCheck(c)
        elseif c then ns.UI:ShowPurge(c.id)
        else Purge.SetKind(kind); ns.UI:ShowPurge(nil, kind) end
    elseif verb == "status" then
        sayStatus(kind)
    else
        sayStatus(kind)
        help(kind)
    end
    if why then ns.Print(why) end
end

-------------------------------------------------------------------------------
-- /mfd test purge: made-up Purges from made-up players, to try it all alone.
-- They come in as if from the guild and nothing about them is sent: not my
-- sign-up, my count, nor the wrap-up (that is printed to me). Gone at the
-- next login, or with /mfd test purge off.
-------------------------------------------------------------------------------
local FAKES = { "Dara (test)", "Wren (test)", "Holt (test)", "Ivy (test)", "Brask (test)", "Sel (test)",
    "Moss (test)", "Quill (test)", "Rook (test)", "Tamsin (test)", "Vale (test)", "Yarrow (test)" }
local sims = {} -- id -> { names = { ... }, made = GetTime(), nextKill = }
local simN = 0

local function inject(a, p, sender, extra)
    Purge:OnMessage("MFD", Purge.Encode(a, p, extra), "GUILD", sender)
end

-- a made-up one: by a made-up player, with two more signed up; on already when running
local function simulate(running, minutes, hunt)
    if Purge.OnCount() >= MAX_ON then return nil, "Too many Purges are on." end
    simN = simN + 1
    local now = time()
    local names = {}
    for i = 1, 3 do names[i] = FAKES[((simN - 1) * 3 + i - 1) % #FAKES + 1] end
    local m = { id = ("test-%d-%d"):format(now, simN), by = names[1], sc = "guild", len = minutes, at = now }
    if hunt then m.race, m.rf, m.guild, m.zone, m.goal, m.lms = hunt.race, hunt.rf, hunt.guild, hunt.zone, hunt.goal, hunt.lms end
    if running then m.at, m.s = now - 90, now - 60 end
    sims[m.id] = { names = names, made = GetTime(), nextKill = GetTime() + 8 }
    inject("start", m, names[1])
    local p = all()[m.id]
    if not p then sims[m.id] = nil return nil, "It couldn't be made." end
    p.test = true
    for i, name in ipairs(names) do inject("in", p, name, running and (i * 2 - 1) or 0) end
    return p
end

-- what the made-up players do: stay here, start one I signed up for (or after
-- a while anyway), and now and then get a killing blow
function Purge.TestTick(now)
    for id, sim in pairs(sims) do
        local p = all()[id]
        if not p then
            sims[id] = nil
        else
            local r = R(p)
            for _, name in ipairs(sim.names) do
                if p.board[U.Key(name)] then r.heard[U.Key(name)] = GetTime() end
            end
            local ph = phase(p, now)
            if ph == "proposed" and not mine(p) then
                if p.me and not sim.meAt then sim.meAt = GetTime() end
                if (sim.meAt and GetTime() - sim.meAt >= 5) or GetTime() - sim.made >= 40 then
                    local s = now + COUNTDOWN
                    inject("start", { id = p.id, by = p.by, sc = p.sc, len = p.len, at = p.at, s = s }, driver(p))
                end
            elseif ph == "running" and GetTime() >= sim.nextKill then
                sim.nextKill = GetTime() + 12 + math.random() * 12
                local name = sim.names[math.random(#sim.names)]
                local e = p.board[U.Key(name)]
                if e and not e.no then inject("in", p, name, e.kb + 1) end
            end
        end
    end
end

local function simsOn(running)
    local list = {}
    for id in pairs(sims) do
        local p = all()[id]
        if p and (running and phase(p) == "running" or (not running and active(p))) then list[#list + 1] = p end
    end
    return list
end

function Purge:Test(arg)
    local verb = U.Trim(arg or ""):lower()
    if verb == "" or verb == "one" then
        local p, why = simulate(false, 15)
        if p then ns.Print(("Test: %s proposed a Purge (made up, nothing is sent). Sign up, or wait and it starts."):format(p.by)) end
        if why then ns.Print(why) end
    elseif verb == "hunt" or verb == "pest" or verb == "war" or verb == "last" or verb == "turf" then
        local here = ns.Track.Zone()
        local spec = verb == "war" and { guild = "Gank Squad", goal = 5 } or (verb == "last" and { lms = true })
            or (verb == "turf" and { zone = U.SubZone(here) or "Tarren Mill", goal = 5 })
            or { race = "Gnome", rf = "Gnome", goal = 5 }
        local p, why = simulate(false, 15, spec)
        if p then ns.Print(("Test: %s proposed %s%s (made up, nothing is sent). Sign up, or wait and it starts."):format(p.by, Purge.Name(p), p.goal and ", first to 5" or "")) end
        if why then ns.Print(why) end
    elseif verb == "two" then
        local a, why = simulate(false, 15)
        local b = a and simulate(true, 30)
        if b then ns.Print(("Test: %s proposed a Purge and %s's is running alongside (made up, nothing is sent)."):format(a.by, b.by)) end
        if why then ns.Print(why) end
    elseif verb == "kills" then
        local list = simsOn(true)
        if #list == 0 then ns.Print("No test Purge is running. /mfd test purge two starts one.") return end
        for _, p in ipairs(list) do
            for _, name in ipairs(sims[p.id].names) do
                local e = p.board[U.Key(name)]
                if e and not e.no then inject("in", p, name, e.kb + math.random(1, 3)) end
            end
        end
        ns.Print("Test: killing blows for the made-up players.")
    elseif verb == "end" then
        local list = simsOn(false)
        if #list == 0 then ns.Print("No test Purge is on.") return end
        for _, p in ipairs(list) do inject("stop", p, driver(p)) end
        ns.Print("Test: the made-up leaders ended their Purges. The results come in a few seconds.")
    elseif verb == "off" or verb == "clear" then
        local t, n = all(), 0
        for id, p in pairs(t) do
            if p.test then
                t[id], rt[id], n = nil, nil, n + 1
                if focus == id then focus = nil end
            end
        end
        sims = {}
        if Purge.Uninvite then Purge.Uninvite() end
        changed()
        ns.Print(n > 0 and ("Test: %d made-up %s cleared."):format(n, n == 1 and "Purge" or "Purges") or "No test Purges to clear.")
    else
        print("  /mfd test purge - a made-up player proposes a Purge (nothing is sent)")
        print("  /mfd test purge two - one in sign-up and another running alongside")
        print("  /mfd test pest - a made-up Pest Control: Gnomes, first to 5")
        print("  /mfd test war - a made-up Guild War on <Gank Squad>, first to 5")
        print("  /mfd test last - a made-up Last One Standing")
        print("  /mfd test turf - a made-up Turf War where you are, first to 5")
        print("  /mfd test purge kills - killing blows for the made-up players")
        print("  /mfd test purge end - the made-up leaders end theirs: the results")
        print("  /mfd test purge off - clear the made-up Purges")
    end
end

-------------------------------------------------------------------------------
-- The Purge view (Events > The Purge)
-------------------------------------------------------------------------------
local W
local LENGTHS = { { 15, "15 min" }, { 30, "30 min" }, { 60, "1 hour" }, { 120, "2 hours" }, { 180, "3 hours" } }
local SIZES = { { "party", "Party" }, { "raid", "Raid" }, { "guild", "Guild" } }
local ROWS, ROW_H, LIST_TOP = 10, 22, 128
local DOWN = 16 -- (room at the top for the row of buttons, one per event on)
local pane
local pickSize, pickLength, form, lastWhy = nil, 60, false, nil
-- the player has picked or typed something on the form: it stays up, even when
-- somebody else's proposal comes in, until they propose, go back or look elsewhere
local touched = false
local function touch() form, touched = true, true end
local sel -- the id of the one the view shows (else the one I'm in, or the newest)
-- the view shows one kind (Purges "purge", race hunts "hunt", guild wars "war"),
-- and for a kind with a pick the form also picks who counts (picks[kind]: the
-- race's token, the guild's name) and how it is won: the most in the time
-- ("most"), or the first to pickGoal killing blows ("goal")
local viewKind, pickWin, pickGoal = "purge", "most", 10
local WINS = { { "most", "Most in the time" }, { "goal", "First to" } }
local GOAL_LIMIT = 180 -- minutes: a race to a goal from the tab ends after this if nobody gets there

-- the tab shows this kind: "purge" or "hunt" (UI.lua)
function Purge.SetKind(kind)
    kind = KINDS[kind or ""] and kind or "purge"
    if kind ~= viewKind then
        viewKind, form, lastWhy = kind, false, nil
        local p = sel and all()[sel]
        if p and Purge.Kind(p) ~= kind then sel = nil end
    end
end
function Purge.ViewKind() return viewKind end
-- the view goes to the form for a new one of this kind (Enemies > Guilds: Guild War)
function Purge.NewForm(kind)
    Purge.SetKind(kind)
    form, lastWhy = true, nil
end
local CHIPS, CHIP_W = 4, 120 -- one button per Purge on, at the top of the view

-- one option on the form: a button with a red line under it while picked
local function choice(parent, text, w)
    local b = W.button(parent, text, w, 24)
    b.under = W.fill(b, "ARTWORK", W.ACCENT)
    b.under:SetPoint("BOTTOMLEFT")
    b.under:SetPoint("BOTTOMRIGHT")
    b.under:SetHeight(2)
    return b
end
local function lit(b, on)
    if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
    if on then b.under:Show() else b.under:Hide() end
end

-- a row of options, one lit: { value, text } each
local function options(parent, list, x, y, w, pick)
    local bs = {}
    for i, o in ipairs(list) do
        local b = choice(parent, o[2], w)
        b.x = x + (i - 1) * (w + 6) -- (kept: the form moves its rows up and down)
        b:SetPoint("TOPLEFT", b.x, y)
        b:SetScript("OnClick", function() pick(o[1]) end)
        bs[o[1]] = b
    end
    return bs
end

local function light(bs, value)
    for v, b in pairs(bs) do lit(b, v == value) end
end

-- a red button
local function redButton(parent, text, w, h)
    local b = W.button(parent, text, w, h)
    b.bg:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], 0.85)
    b.label:SetTextColor(1, 1, 1)
    b.hover = function(on) b.bg:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], on and 1 or 0.85) end
    return b
end

-- a button red (the thing to do) or grey (the rest)
local function tint(b, red)
    local c = red and W.ACCENT or W.PANEL
    local a = red and 0.85 or 1
    b.bg:SetColorTexture(c[1], c[2], c[3], a)
    b.hover = function(on)
        if red then b.bg:SetColorTexture(c[1], c[2], c[3], on and 1 or a)
        elseif on then b.bg:SetColorTexture(0.20, 0.20, 0.23, 1)
        else b.bg:SetColorTexture(c[1], c[2], c[3], 1) end
    end
end

-- the time to start it: "Start within 42s." (the leader), "Waiting for Kill Er to start (42s)."
local function waitText(p, now, own)
    local left = math.max(0, since(p) + LAPSE - now)
    if own then return left > 0 and ("Start within " .. span(left) .. ".") or "Start now." end
    return left > 0 and ("Waiting for %s to start (%s)."):format(driver(p), span(left)) or ("Waiting for %s..."):format(driver(p))
end

-- the leader has left: what to say
local function goneText(p)
    local you = U.Key(driver(p)) == U.Key(me())
    return (you and "You're no longer leading." or (driver(p) .. " is no longer leading.")) .. " "
        .. (p.me and "You can take over." or (p.s and "Join to take over." or "Sign up to take over."))
end

-- what the form has picked: who for (the player's pick, else the group I am in, or the guild), and
-- minutes (a race to a goal has no length to pick: it runs until someone gets there, at most GOAL_LIMIT)
function Purge.Picked()
    return pickSize or Purge.DefaultScope(), (KINDS[viewKind].goal and pickWin == "goal") and GOAL_LIMIT or pickLength
end
-- who counts, as the form has picked for this kind: { key, text }, the first on offer unless one was picked
function Purge.PickedTarget(kind, list)
    list = list or Purge.Targets(kind)
    for _, t in ipairs(list) do if t[1] == picks[kind] then return t end end
    return list[1]
end
-- the race the hunt form has picked: { token, name }
function Purge.PickedRace() return Purge.PickedTarget("hunt") end
function Purge.PickWin(win, goal)
    if win == "most" or win == "goal" then pickWin = win end
    if tonumber(goal) then pickGoal = tonumber(goal) end
end
function Purge.Pick(kind, key) picks[kind] = key end
function Purge.PickRace(token) picks.hunt = token end

function Purge.SayProposed(p)
    ns.Print(("You proposed %s for %s (%s). You have 1 minute to start."):format(aName(p), SCOPES[p.sc], Purge.Terms(p)))
end

-- the form's Propose button (also for the tests)
function Purge:ProposePicked()
    local sc, minutes = Purge.Picked()
    local hunt
    local k = KINDS[viewKind]
    if k.pick then
        hunt = specOf(viewKind, Purge.PickedTarget(viewKind))
        if not hunt then
            lastWhy = k.none
            self:Refresh()
            return nil, lastWhy
        end
        hunt.goal = pickWin == "goal" and pickGoal or nil
    elseif viewKind == "lms" then
        hunt = { lms = true }
    end
    local p, why = self:Propose(sc, minutes, hunt)
    lastWhy = why
    if p then
        form, sel = false, p.id
        Purge.SayProposed(p)
    end
    self:Refresh()
    return p, why
end
Purge.StartPicked = Purge.ProposePicked

-- show this one in the view (UI:ShowPurge, the meter)
function Purge.Select(id)
    local p = id and all()[id]
    if p then sel, form = id, false; focus = id; viewKind = Purge.Kind(p) end
end

local function act(fn, said, target)
    return function()
        local p, why = fn(Purge, target)
        lastWhy = why
        if p and said then ns.Print(type(said) == "function" and said(p) or said) end
        Purge:Refresh()
    end
end

function Purge.Pane() return pane end -- (for the tests)

function Purge:Build(frame)
    W = ns.W
    pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane:Hide()

    -- step 1: proposing one
    local f = CreateFrame("Frame", nil, pane)
    f:SetAllPoints()
    pane.form = f
    f.intro = W.label(f, "GameFontHighlight")
    f.intro:SetPoint("TOPLEFT", 0, -28 - DOWN)
    f.intro:SetPoint("RIGHT", 0, 0)
    f.intro:SetWordWrap(true) -- (a long rule goes onto a second line)
    local function rowLabel(text)
        local l = W.label(f, "GameFontNormal", W.DIM)
        l:SetText(text)
        return l
    end
    -- the rows: placed by Refresh (a race hunt or a guild war has three more)
    f.labels = { group = rowLabel("Group"), target = rowLabel("Race"), win = rowLabel("Win"), goal = rowLabel("Killing blows"),
        length = rowLabel("Duration") }
    f.sizes = options(f, SIZES, 140, -70, 96, function(v) pickSize, lastWhy = v, nil; touch(); Purge:Refresh() end)
    W.tip(f.sizes.party, "Your party", "Everyone in your party who uses the addon, guildies or not.")
    W.tip(f.sizes.raid, "Your raid", "Everyone in your raid who uses the addon, guildies or not.")
    W.tip(f.sizes.guild, "Your guild", "Everyone online in your guild who uses the addon.")
    f.targets = {} -- one button per race to hunt, made as needed
    -- a guild or a place: typed, with the list narrowed as you type (or the v for all of it)
    f.combo = W.combo(f, 300, function() return Purge.Targets(viewKind, true) end, function(key, _, asTyped)
        -- (part of a name met: that guild, unless "Use" was picked to take it as typed)
        if viewKind == "war" and not asTyped then key = Purge.GuildNamed(key) or key end
        picks[viewKind], lastWhy = key, nil
        touch()
        Purge:Refresh()
    end, { free = true })
    f.combo:HookScript("OnTextChanged", function(_, user) if user then touch() end end) -- (typing in it)
    f.wins = options(f, WINS, 140, 0, 140, function(v) pickWin = v; touch(); Purge:Refresh() end)
    W.tip(f.wins.most, "Most in the time", "Whoever has the most killing blows on them when the time is up wins.")
    W.tip(f.wins.goal, "First to", "The first to that many killing blows on them wins, and it ends there (or after " .. length(GOAL_LIMIT) .. " if nobody gets there).")
    local goals = {}
    for _, n in ipairs(Purge.GOALS) do goals[#goals + 1] = { n, tostring(n) } end
    f.goals = options(f, goals, 140, 0, 60, function(v) pickGoal = v; touch(); Purge:Refresh() end)
    f.lengths = options(f, LENGTHS, 140, -104, 96, function(v) pickLength = v; touch(); Purge:Refresh() end)
    f.who = W.label(f, "GameFontDisable")
    f.who:SetWordWrap(true)
    f.start = redButton(f, "Propose", 180, 30)
    f.start:SetScript("OnClick", function() Purge:ProposePicked() end)
    f.cancel = W.button(f, "Back", 160, 30)
    f.cancel:SetPoint("LEFT", f.start, "RIGHT", 10, 0)
    f.cancel:SetScript("OnClick", function() form, lastWhy = false, nil; Purge:Refresh() end)
    f.why = W.label(f, "GameFontHighlight", { 1, 0.36, 0.36 })
    f.steps = W.label(f, "GameFontDisableSmall")
    f.steps:SetText("Once 2 or more players sign up, click Start to begin the " .. COUNTDOWN .. "-second countdown.\n"
        .. "You have 1 minute to start. If you go AFK, another player can take over. Only world PvP killing blows count.")

    -- a button for each one on (or just over), and one for a new one, under the tabs
    pane.chips = {}
    for i = 1, CHIPS + 1 do
        local new = i > CHIPS
        local b = W.button(pane, new and KINDS.purge.new or "", new and 86 or CHIP_W, 22)
        b:SetPoint("TOPLEFT", 0, -2 - DOWN)
        b.under = W.fill(b, "ARTWORK", W.ACCENT)
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        if new then
            b:SetScript("OnClick", function() form, lastWhy = true, nil; Purge:Refresh() end)
            pane.new = b
        else
            b:SetScript("OnClick", function()
                if b.p then sel, form, lastWhy = b.p.id, false, nil; focus = b.p.id end
                Purge:Refresh()
            end)
            pane.chips[i] = b
        end
    end

    -- steps 2 and 3: the one that is up for sign-up, on, or just over
    local r = CreateFrame("Frame", nil, pane)
    r:SetAllPoints()
    pane.run = r
    r.title = W.label(r, "GameFontNormalLarge")
    r.title:SetPoint("TOPLEFT", 0, -32 - DOWN)
    r.line = W.label(r, "GameFontDisable")
    r.line:SetPoint("TOPLEFT", 0, -58 - DOWN)
    r.main = redButton(r, "", 140, 28)
    r.main:SetPoint("TOPRIGHT", 0, -32 - DOWN)
    r.main:SetScript("OnClick", function()
        local p = pane.p
        local ph = phase(p)
        if ph == "over" then form, lastWhy = true, nil; Purge:Refresh() return end
        if ph == "proposed" then
            if p.me and not mine(p) then
                local q, why = Purge:OptOut(p)
                lastWhy = why
                if q then Purge.SayWithdrew(q) end
                Purge:Refresh()
            else
                Purge.PullCheck(p)
            end
        elseif p and p.me then
            act(Purge.Leave, function(q) return ("You left %s."):format(the(q)) end, p)()
        elseif p then
            act(Purge.OptIn, function(q) return ("You joined %s."):format(the(q)) end, p)()
        end
    end)
    r.second = W.button(r, "", 120, 28)
    r.second:SetPoint("RIGHT", r.main, "LEFT", -8, 0)
    r.second:SetScript("OnClick", function()
        local p = pane.p
        if phase(p) == "over" then Purge.ShowResults(p) return end
        if phase(p) == "proposed" then Purge.PullCheck(p) return end
        if mine(p) then
            local q, why, how = Purge:Stop(p)
            lastWhy = why
            if q then ns.Print((how == "ended" and "You ended %s early." or "You cancelled %s."):format(the(q))) end
            Purge:Refresh()
        elseif p and p.me and Purge.DriverGone(p) then
            act(Purge.TakeOver, function(q) return ("You're now leading %s."):format(the(q)) end, p)()
        end
    end)
    r.why = W.label(r, "GameFontHighlightSmall", { 1, 0.36, 0.36 })
    r.why:SetPoint("TOPRIGHT", 0, -66 - DOWN)
    r.why:SetJustifyH("RIGHT")
    local head = CreateFrame("Frame", nil, r)
    head:SetSize(W.WIDTH - 24, 20)
    head:SetPoint("TOPLEFT", 0, -LIST_TOP + 22)
    local rule = W.fill(head, "BORDER", W.LINE)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    for _, c in ipairs({ { "#", 4 }, { "Player", 36 } }) do
        local l = W.label(head, "GameFontNormalSmall", W.DIM)
        l:SetPoint("LEFT", c[2], 0)
        l:SetText(c[1])
    end
    r.col = W.label(head, "GameFontNormalSmall", W.DIM)
    r.col:SetPoint("LEFT", 240, 0)
    r.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, r)
        row:SetSize(W.WIDTH - 24, ROW_H)
        row:SetPoint("TOPLEFT", 0, -LIST_TOP - (i - 1) * ROW_H)
        if i % 2 == 0 then
            local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
            stripe:SetAllPoints()
        end
        row.mine = W.fill(row, "BORDER", W.ACCENT, 0.22)
        row.mine:SetAllPoints()
        row.rank = W.label(row, "GameFontHighlightSmall")
        row.rank:SetPoint("LEFT", 4, 0)
        row.name = W.label(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 36, 0)
        row.name:SetWidth(196)
        row.kb = W.label(row, "GameFontHighlightSmall")
        row.kb:SetPoint("LEFT", 240, 0)
        row.bar = W.fill(row, "ARTWORK", { 0.5, 0.5, 0.5 }, 0.6)
        row.bar:SetPoint("LEFT", 290, 0)
        row.bar:SetHeight(ROW_H - 8)
        r.rows[i] = row
    end
    r.empty = W.label(r, "GameFontDisable")
    r.empty:SetPoint("TOPLEFT", 36, -LIST_TOP - 6)
    return pane
end

local function classOf(e)
    if e.me then return U.Str(select(2, U.Call(_G.UnitClass, "player"))) end
    local board = Data.db.board and Data.db.board[U.Key(e.name) or ""]
    return board and board.class
end

-- "Dara Quill  25m": who proposed it, and where it stands
local function chipText(p, now)
    local ph = phase(p, now)
    local state = ph == "proposed" and "sign-up" or ph == "countdown" and "starting"
        or ph == "running" and span(p.e - now) or "over"
    local who = U.Key(p.by) == U.Key(me()) and "Yours" or p.by
    return (p.me and ("|cff6be67a" .. who .. "|r") or who) .. "  |cff8c8c94" .. state .. "|r"
end

function Purge:Refresh()
    if not pane or not pane:IsShown() then return end
    local now = time()
    local list = Purge.ShownList(now, viewKind)
    if not form then touched = false end -- (proposed, went back or picked another: let go)
    local p = sel and all()[sel]
    if not p or not shown(p, now) or Purge.Kind(p) ~= viewKind then p, sel = list[1], nil end
    if p and sel == nil then -- (the one shown comes first)
        for i, q in ipairs(list) do if q == p and i > 1 then table.remove(list, i); table.insert(list, 1, p) end end
    end
    pane.p = p
    -- the buttons under the tabs: one per Purge (mine first), and New Purge
    local x = 0
    for i, b in ipairs(pane.chips) do
        local q = list[i]
        b.p = q
        if q and #list > 0 then
            b.label:SetText(chipText(q, now))
            local on = q == p and not form
            if not on then b.label:SetAlpha(0.7) else b.label:SetAlpha(1) end
            if on then b.under:Show() else b.under:Hide() end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -2 - DOWN)
            x = x + CHIP_W + 4
            b:Show()
        else
            b:Hide()
        end
    end
    pane.new.label:SetText(KINDS[viewKind].new)
    -- as wide as its words (the label is pinned to the button's sides, so its whole width, not what fits)
    local nl = pane.new.label
    local words = nl.GetUnboundedStringWidth and nl:GetUnboundedStringWidth() or nl:GetStringWidth()
    pane.new:SetWidth(math.max(86, (U.Num(words) or 62) + 24))
    if #list > 0 then
        pane.new:ClearAllPoints()
        pane.new:SetPoint("TOPLEFT", x, -2 - DOWN)
        if form then pane.new.label:SetTextColor(1, 1, 1); pane.new.under:Show()
        else pane.new.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]); pane.new.under:Hide() end
        pane.new:Show()
    else
        pane.new:Hide()
    end
    if p and not form then
        pane.form:Hide()
        local r = pane.run
        r:Show()
        local ph = phase(p, now)
        local own = mine(p)
        local gone = Purge.DriverGone(p)
        local runBy = driver(p) ~= p.by and (", led by " .. (own and "you" or driver(p))) or ""
        r.title:SetText(("|cffff4040%s|r   |cffffffff%s, %s. Proposed by %s%s|r"):format(Purge.Name(p),
            (SCOPES[p.sc or "guild"]:gsub("^%l", string.upper)), Purge.Terms(p),
            U.Key(p.by) == U.Key(me()) and "you" or p.by, runBy))
        local rows = Purge.Standings(p)
        local declined = Purge.Declined(p)
        r.main:Show()
        r.second:Hide()
        tint(r.main, true)
        -- the driver has left: anyone in it may take over
        local canTake = gone and p.me and (ph == "proposed" or ph == "countdown" or ph == "running")
        local left = gone and goneText(p) or nil
        -- in another event: this one is only to look at
        local _, busy = nil, nil
        if not p.me and active(p, now) and ns.Events then _, busy = ns.Events.Busy(p) end
        if busy then left = "You're in " .. busy .. "." end
        if ph == "proposed" then
            r.line:SetText(("%d in, %d out.   %s"):format(#rows, #declined,
                left or ((p.no and "You declined. " or (p.me and not own and "You're signed up. " or "")) .. waitText(p, now, own))))
            r.col:SetText("")
            if p.me and not own then -- signed up: withdraw, or look at the check again
                r.main.label:SetText("Withdraw")
                tint(r.main, false)
                r.second.label:SetText("Show sign-up")
                r.second:Show()
            else
                r.main.label:SetText("Show sign-up")
            end
            if busy then r.main:Hide() end
        elseif ph == "countdown" or ph == "running" then
            local closed = KINDS[viewKind].closed and not p.me -- (sign-up is over: nobody else can join)
            local players = Purge.Players(#rows) .. (p.lms and (", " .. Purge.Standing(p) .. " standing") or "")
            if ph == "countdown" then
                r.line:SetText(("Starts in %s.   %s.   %s"):format(span(p.s - now), players, left or (p.me and "Get ready." or (closed and "Sign-up has closed." or "You can still join."))))
            else
                r.line:SetText(("%s, ends at %s.   %s.   %s"):format(Purge.Left(p, now), date("%H:%M", p.e), players,
                    left or (p.me and "" or (closed and "It has started: nobody else can join." or "Only killing blows after you join count."))))
            end
            r.col:SetText("Killing blows")
            r.main.label:SetText(p.me and "Leave" or "Join")
            tint(r.main, not p.me)
            if busy or closed then r.main:Hide() end
            if own then
                r.second.label:SetText(ph == "countdown" and "Cancel" or "End early")
                r.second:Show()
            elseif canTake then
                r.second.label:SetText("Take over")
                r.second:Show()
            end
        elseif not p.done then
            r.line:SetText("Tallying final scores...")
            r.col:SetText("Killing blows")
            r.main:Hide()
        else
            local ago = U.Ago(p.e, now)
            r.line:SetText(Purge.Result(p) .. (ago == "now" and "   Ended just now." or ("   Ended %s ago."):format(ago)))
            r.col:SetText("Killing blows")
            r.main.label:SetText(KINDS[viewKind].new)
            if p.me or p.was then
                r.second.label:SetText("Show results")
                r.second:Show()
            end
        end
        r.why:SetText(lastWhy or "")
        local signup = ph == "proposed"
        local list = {}
        for _, e in ipairs(rows) do list[#list + 1] = e end
        if signup then -- who has declined, after who is in
            for _, n in ipairs(declined) do list[#list + 1] = { name = n, no = true, me = U.Key(n) == U.Key(me()) } end
        end
        local top = 0
        for _, e in ipairs(rows) do top = math.max(top, e.kb) end
        for i, row in ipairs(r.rows) do
            local e = list[i]
            if e then
                local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classOf(e) or ""]
                row.rank:SetText(signup and "" or tostring(Purge.Place(list, i)))
                row.name:SetText(e.name)
                if e.no then row.name:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3])
                elseif c then row.name:SetTextColor(c.r, c.g, c.b) else row.name:SetTextColor(1, 1, 1) end
                if signup then
                    row.kb:SetText(e.no and "|cff8c8c94Out|r" or "|cff6be67aIn|r")
                    row.bar:Hide()
                else
                    row.kb:SetText(tostring(e.kb) .. (e.out and "  |cff8c8c94out|r" or ""))
                    if e.out then row.name:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
                    local col = c and { c.r, c.g, c.b } or { 0.55, 0.55, 0.6 }
                    row.bar:SetColorTexture(col[1] * 0.6, col[2] * 0.6, col[3] * 0.6, e.out and 0.3 or 0.95) -- (out: faded)
                    row.bar:SetWidth(math.max(1, 500 * (top > 0 and e.kb / top or 0)))
                    if top > 0 and e.kb > 0 then row.bar:Show() else row.bar:Hide() end
                end
                if e.me then row.mine:Show() else row.mine:Hide() end
                row:Show()
            else
                row:Hide()
            end
        end
        r.empty:SetText(#list == 0 and "No players yet." or "")
        return
    end
    if not p then form = touched end -- (back to the results only while there are some, unless the form is being filled in)
    pane.run:Hide()
    local f = pane.form
    f:Show()
    local sc = pickSize or Purge.DefaultScope()
    light(f.sizes, sc)
    light(f.lengths, pickLength)
    -- the rows, top down: a race hunt or a guild war has who counts, how it is won, and (first to) how many
    local k = KINDS[viewKind]
    local y = -70 - DOWN
    local function place(label, shownRow, buttons)
        if shownRow then
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", 0, y - 6)
            label:Show()
            for _, b in pairs(buttons) do
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", b.x or 140, y)
                b:Show()
            end
            y = y - 34
        else
            label:Hide()
            for _, b in pairs(buttons) do b:Hide() end
        end
    end
    local targets = Purge.Targets(viewKind)
    local target = Purge.PickedTarget(viewKind, targets)
    local shownTargets = {}
    local typed = k.pick and viewKind ~= "hunt" -- (a guild or a place: the box to type in)
    if typed then
        f.combo.x = 140
        f.combo.ghost:SetText(viewKind == "war" and "Type an enemy guild's name" or "Type a place: a subzone or zone")
        f.combo.Set(target and target[2] or "")
        shownTargets[1] = f.combo
    else
        f.combo:Hide()
    end
    if k.pick and not typed then -- one button per race on offer, as wide as fits
        local n = math.max(1, #targets)
        local w = math.min(96, math.floor((W.WIDTH - 24 - 140) / n) - 6)
        for i, t in ipairs(targets) do
            local b = f.targets[i]
            if not b then
                b = choice(f, "", 96)
                f.targets[i] = b
            end
            b:SetWidth(w)
            b.label:SetText(t[2])
            b.x = 140 + (i - 1) * (w + 6)
            b:SetScript("OnClick", function() picks[viewKind], lastWhy = t[1], nil; touch(); Purge:Refresh() end)
            lit(b, target ~= nil and t[1] == target[1])
            shownTargets[i] = b
        end
    end
    for i = typed and 1 or #shownTargets + 1, #f.targets do f.targets[i]:Hide() end
    f.labels.target:SetText(k.pick or "")
    light(f.wins, pickWin)
    light(f.goals, pickGoal)
    place(f.labels.group, true, f.sizes)
    place(f.labels.target, k.pick, shownTargets)
    place(f.labels.win, k.goal, f.wins)
    -- a race to a goal picks how many; the most in the time picks the time
    local toGoal = k.goal and pickWin == "goal"
    place(f.labels.goal, toGoal, f.goals)
    place(f.labels.length, not toGoal, f.lengths)
    f.who:ClearAllPoints()
    f.who:SetPoint("TOPLEFT", 140, y - 2)
    f.who:SetPoint("RIGHT", f, "RIGHT", 0, 0) -- (two lines, if it needs them)
    f.start:ClearAllPoints()
    f.start:SetPoint("TOPLEFT", 140, y - 36)
    f.why:ClearAllPoints()
    f.why:SetPoint("TOPLEFT", 140, y - 74)
    f.steps:ClearAllPoints()
    f.steps:SetPoint("BOTTOMLEFT", 0, 2) -- (at the foot of the pane, however many rows are above)
    local _, minutes = Purge.Picked()
    local hp = specOf(viewKind, target)
    if hp then hp.goal = toGoal and pickGoal or nil end
    if viewKind == "lms" then hp = { lms = true } end
    if k.pick then
        f.intro:SetText(hp and (Purge.Rules(hp) .. " " .. k.only) or k.none)
    else
        f.intro:SetText(Purge.Rules(hp))
    end
    local no = Purge.Why(sc, viewKind)
    if k.pick and not hp then no = no or k.nothing end
    f.start:SetAlpha(no and 0.5 or 1)
    if no then
        f.who:SetText("|cffff5c5c" .. no .. "|r")
    else
        f.who:SetText(("Everyone in %s with the addon gets a sign-up check. %s %s."):format(SCOPES[sc], Purge.Name(hp),
            hp and hp.goal and ("ends when someone gets there, or after " .. length(minutes)) or ("lasts " .. length(minutes))))
    end
    local last = Purge.LastOff(now)
    local why = lastWhy ~= no and lastWhy or nil -- (said once, above)
    f.why:SetText(why or (last and last.off or ""))
    if p then f.cancel:Show() else f.cancel:Hide() end
end

-------------------------------------------------------------------------------
-- On screen: the sign-up check, the invitation to join one on, and the countdown
-------------------------------------------------------------------------------
local invite, countdown

-- where each starts (each is dragged where it should be; the countdown with a shift-drag)
ns.Move.Spot("invitePos", { "CENTER", "CENTER", 0, 140 })
ns.Move.Spot("checkPos", { "TOP", "CENTER", 0, 240 })
ns.Move.Spot("countdownPos", { "TOP", "TOP", 0, -200 })
ns.Move.Spot("resultsPos", { "TOP", "CENTER", 0, 270 })

-- "Don't show again" on an invite or sign-up check: no more event popups
local function noMoreInvites()
    Data:Settings().purgeInvites = "off"
    ns.Print("No more event popups. You can still join from the Events tab; Settings > Event invites brings them back.")
    if ns.Settings then ns.Settings:Refresh() end
    if invite then invite:Hide() end
    Purge.ShowCheck() -- (the check goes, unless it is my own)
end

local function buildInvite()
    W = W or ns.W
    invite = CreateFrame("Frame", "MarkedForDeathPurgeInvite", UIParent)
    invite:SetSize(380, 138)
    ns.Move.Place(invite, "invitePos")
    ns.Move.Drag(invite, "invitePos")
    invite:SetFrameStrata("DIALOG")
    if UISpecialFrames then table.insert(UISpecialFrames, "MarkedForDeathPurgeInvite") end -- Escape closes it
    local bg = W.fill(invite, "BACKGROUND", { 0.06, 0.06, 0.07 }, 0.96)
    bg:SetAllPoints()
    W.outline(invite, { 1, 1, 1 }, 0.14)
    local edge = W.fill(invite, "BORDER", { 1, 0.25, 0.25 })
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("TOPRIGHT")
    edge:SetHeight(3)
    invite.title = W.label(invite, "GameFontNormalLarge")
    invite.title:SetPoint("TOP", 0, -14)
    invite.title:SetWidth(380 - 24) -- (a very wide guild's name is cut short, not run out)
    invite.title:SetJustifyH("CENTER")
    invite.text = W.label(invite, "GameFontHighlightSmall")
    invite.text:SetPoint("TOP", 0, -40)
    invite.text:SetWidth(380 - 24)
    invite.text:SetJustifyH("CENTER")
    invite.close = W.button(invite, "x", 20, 20)
    invite.close:SetPoint("TOPRIGHT", -6, -6)
    invite.close:SetScript("OnClick", function() invite:Hide() end)
    invite.join = redButton(invite, "Join", 110, 26)
    invite.join:SetPoint("TOPRIGHT", invite, "TOP", -3, -84)
    invite.join:SetScript("OnClick", function()
        local p, why = Purge:OptIn(invite.p)
        if p then Purge.SayIn(p) end
        if why then ns.Print(why) end
        invite:Hide()
    end)
    invite.later = W.button(invite, "Not now", 110, 26)
    invite.later:SetPoint("TOPLEFT", invite, "TOP", 3, -84)
    invite.later:SetScript("OnClick", function()
        ns.Print(("You can still join from %s."):format(tabOf(invite.p)))
        invite:Hide()
    end)
    invite.never = W.dontShow(invite, noMoreInvites)
    invite.never:SetPoint("BOTTOM", 0, 6)
end

-- what opting in says: in, to wait for the start, or joined one already on
function Purge.SayIn(p)
    if p.s then
        ns.Print(("You joined %s."):format(the(p)))
    else
        ns.Print(("You signed up. Waiting for %s to start."):format(driver(p)))
    end
end

-- show the invitation to this Purge: to opt in to one proposed, or to join one on
function Purge.Invite(p)
    local ph = phase(p)
    if ph ~= "countdown" and ph ~= "running" then return end -- (up for sign-up: the sign-up check)
    if not invite then buildInvite() end
    invite.p = p
    invite.title:SetText("|cffff4040" .. Purge.Name(p):upper() .. "|r")
    Purge.InviteTick(p)
    ns.Print(Purge.OnLine(p) .. ". Type " .. Purge.KindInfo(p).cmd .. " to join.")
    invite:Show()
    if Data:Settings().sound then U.Call(_G.PlaySound, 8959, "Master") end -- the raid warning
end

-- "Kill Er's Purge for your guild starts in 8s", "... is running (42m left)", "... is open for sign-up"
function Purge.OnLine(p, now)
    now = now or time()
    local ph = phase(p, now)
    local state = ph == "proposed" and "is open for sign-up"
        or ph == "countdown" and ("starts in " .. span(p.s - now))
        or ("is running (" .. Purge.Left(p, now) .. ")")
    return ("%s for %s %s"):format(whose(p):gsub("^your", "Your"), SCOPES[p.sc or "guild"], state)
end

-- the invitation's text, kept up to date while it is up
function Purge.InviteTick(p, now)
    if not invite or (now and not invite:IsShown()) then return end -- (from the pump: only while it is up)
    p = p or invite.p
    if not p then return end
    local ph = phase(p, now)
    if ph ~= "countdown" and ph ~= "running" then return end
    invite.text:SetText(Purge.OnLine(p, now) .. ".\n" .. Purge.Rules(p))
end

function Purge.Uninvite() if invite then invite:Hide() end end

-- the invitation goes once it no longer fits: over, answered, or I'm in an event
function Purge.KeepInvite()
    if not invite or not invite:IsShown() then return end
    local p = invite.p
    if not p or all()[p.id] ~= p or not active(p) or p.me or p.no or (ns.Events and ns.Events.Busy()) then invite:Hide() end
end

-- The countdown's sound for this second (n left; 0: it has begun): the voice
-- of the boss mod the player has, as for a pull timer (DBM's pull voice, or
-- BigWigs' countdown voice) for the last five, else the game's own countdown
-- ticks. Returns "dbm" | "file" | "kit" and what to play, or nil for none.
local VOICED = 5
function Purge.CountSound(n)
    if n > 0 then
        local dbm = _G.DBM
        if type(dbm) == "table" and type(dbm.GetCountSounds) == "function" and type(dbm.Options) == "table" then
            if n > VOICED then return nil end
            local voice = dbm.Options.PullVoice or dbm.Options.CountdownVoice
            for _, c in ipairs(U.Call(dbm.GetCountSounds, dbm) or {}) do
                if type(c) == "table" and c.value == voice and type(c.path) == "string" then
                    return n <= (tonumber(c.max) or 10) and "dbm" or nil, c.path .. n .. ".ogg"
                end
            end
        end
        local bw = _G.BigWigsAPI
        if type(bw) == "table" and type(bw.GetCountdownSound) == "function" and type(bw.HasCountdown) == "function" then
            if n > VOICED then return nil end
            local core, voice = _G.BigWigs, nil
            local plugin = type(core) == "table" and U.Call(core.GetPlugin, core, "Countdown", true)
            if type(plugin) == "table" and type(plugin.db) == "table" and type(plugin.db.profile) == "table" then
                voice = plugin.db.profile.voice
            end
            if not (voice and U.True(U.Call(bw.HasCountdown, bw, voice))) then voice = "English: Amy" end -- (its default)
            local path = U.True(U.Call(bw.HasCountdown, bw, voice)) and U.Call(bw.GetCountdownSound, bw, voice, n)
            if type(path) == "string" or type(path) == "number" then return "file", path end
        end
    end
    local kit = _G.SOUNDKIT or {}
    if n == 0 then return "kit", kit.UI_COUNTDOWN_FINISHED or kit.UI_BATTLEGROUND_COUNTDOWN_FINISHED or 25478 end
    return "kit", kit.UI_COUNTDOWN_TIMER or kit.UI_BATTLEGROUND_COUNTDOWN_TIMER or 25477
end

local function countSound(n)
    if not Data:Settings().sound then return end
    local how, what = Purge.CountSound(n)
    if how == "dbm" then
        U.Call(_G.DBM.PlaySoundFile, _G.DBM, what) -- (on DBM's sound channel, and quiet in its silent mode)
    elseif how == "file" then
        U.Call(_G.PlaySoundFile, what, "Master")
    elseif how == "kit" then
        U.Call(_G.PlaySound, what, "Master")
    end
end

-- the big countdown on screen, for those in it: the last seconds, then "has begun" for a moment
local shownAt
function Purge.ShowCountdown(p, now)
    now = now or time()
    local ph = p and phase(p, now)
    local due = p and p.me and p.s and (ph == "countdown" or (ph == "running" and now < p.s + 3))
    if not due then
        if countdown and countdown:IsShown() then countdown:Hide() end
        return
    end
    if not countdown then
        W = W or ns.W
        countdown = CreateFrame("Frame", "MarkedForDeathPurgeCountdown", UIParent)
        countdown:SetSize(500, 80)
        ns.Move.Place(countdown, "countdownPos")
        ns.Move.Drag(countdown, "countdownPos", { through = true }) -- (clicks go through it, but for a shift-drag)
        countdown:SetFrameStrata("HIGH")
        countdown.title = W.label(countdown, "GameFontNormal", { 1, 0.25, 0.25 })
        countdown.title:SetPoint("TOP", 0, 0)
        countdown.title:SetJustifyH("CENTER")
        countdown.big = W.label(countdown, "GameFontNormalHuge", { 1, 1, 1 })
        countdown.big:SetPoint("TOP", 0, -24)
        countdown.big:SetJustifyH("CENTER")
    end
    local left = p.s - now
    if left > 0 then
        countdown.title:SetText(Purge.Name(p):upper() .. " BEGINS IN")
        countdown.big:SetText(tostring(left))
    else
        countdown.title:SetText(Purge.Name(p):upper())
        countdown.big:SetText("HAS BEGUN")
    end
    if shownAt ~= left then
        local was = shownAt
        shownAt = left
        if left > 0 then countSound(left)
        elseif was and was > 0 then countSound(0) end -- (once, even if a second was skipped)
    end
    countdown:Show()
end

-------------------------------------------------------------------------------
-- The sign-up check: like a ready check, in the middle of the screen while one
-- is up for sign-up. Who is in and out, the minute running down, and the
-- buttons: Sign up / Decline, or (the driver) Start / Cancel.
-------------------------------------------------------------------------------
local CHECK_W, CHECK_COLS, CHECK_MAX = 380, 2, 12
local check
local quiet -- hiding it myself, not the player
local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"
local NOT_READY = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local WAITING = "Interface\\RaidFrame\\ReadyCheck-Waiting"

local function checkAct(fn, said)
    return function()
        local p, why = fn(Purge, check.p)
        if p and said then
            if type(said) == "function" then said(p) else ns.Print(said) end -- (a function says it itself)
        end
        if why then ns.Print(why) end
        Purge.ShowCheck()
    end
end

local function buildCheck()
    W = W or ns.W
    check = CreateFrame("Frame", "MarkedForDeathPurgeCheck", UIParent)
    check:SetSize(CHECK_W, 200)
    ns.Move.Place(check, "checkPos") -- (by its top: it grows down with the players)
    ns.Move.Drag(check, "checkPos")
    check:SetFrameStrata("DIALOG")
    local bg = W.fill(check, "BACKGROUND", { 0.06, 0.06, 0.07 }, 0.96)
    bg:SetAllPoints()
    W.outline(check, { 1, 1, 1 }, 0.14)
    local edge = W.fill(check, "BORDER", { 1, 0.25, 0.25 })
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("TOPRIGHT")
    edge:SetHeight(3)
    check.title = W.label(check, "GameFontNormalLarge")
    check.title:SetPoint("TOP", 0, -14)
    check.title:SetWidth(CHECK_W - 24) -- (a very wide guild's name is cut short, not run out)
    check.title:SetJustifyH("CENTER")
    check.title:SetText("|cffff4040THE PURGE|r")
    check.sub = W.label(check, "GameFontHighlightSmall")
    check.sub:SetPoint("TOP", 0, -38)
    check.sub:SetWidth(CHECK_W - 24)
    check.sub:SetJustifyH("CENTER")
    check.close = W.button(check, "x", 20, 20)
    check.close:SetPoint("TOPRIGHT", -6, -6)
    -- closed by the player (the x, or Escape): it stays closed until reopened
    local function closed()
        local p = check.p
        if not p or p.hid or phase(p) ~= "proposed" then return end
        p.hid, p.pull = true, nil
        ns.Print(("Sign-up hidden. Type %s to reopen it."):format(Purge.KindInfo(p).cmd))
    end
    check.close:SetScript("OnClick", function() closed(); check:Hide() end)
    check:HookScript("OnHide", function() -- (after Move.Drag's: both run)
        if quiet or (UIParent and UIParent.IsShown and not UIParent:IsShown()) then return end -- (or the whole UI hidden)
        closed()
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "MarkedForDeathPurgeCheck") end -- Escape closes it
    W.tip(check.close, "Close", "Reopen the sign-up check from its tab under Events.")
    -- the minute to start it, running down
    check.track = W.fill(check, "ARTWORK", { 1, 1, 1 }, 0.08)
    check.track:SetPoint("TOPLEFT", 16, -76)
    check.track:SetSize(CHECK_W - 32, 6)
    check.timer = W.fill(check, "OVERLAY", { 1, 0.25, 0.25 }, 0.9)
    check.timer:SetPoint("TOPLEFT", check.track, "TOPLEFT")
    check.timer:SetHeight(6)
    check.left = W.label(check, "GameFontDisableSmall")
    check.left:SetPoint("TOP", 0, -88)
    check.left:SetJustifyH("CENTER")
    check.rows = {}
    local colW = (CHECK_W - 32) / CHECK_COLS
    for i = 1, CHECK_MAX do
        local row = CreateFrame("Frame", nil, check)
        row:SetSize(colW, 18)
        row:SetPoint("TOPLEFT", 16 + ((i - 1) % CHECK_COLS) * colW, -112 - math.floor((i - 1) / CHECK_COLS) * 18)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", 0, 0)
        row.name = W.label(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 20, 0)
        row.name:SetWidth(colW - 24)
        check.rows[i] = row
    end
    check.more = W.label(check, "GameFontDisableSmall")
    check.count = W.label(check, "GameFontHighlightSmall")
    check.count:SetJustifyH("CENTER")
    check.yes = redButton(check, "Sign up", 110, 26)
    check.no = W.button(check, "Decline", 110, 26)
    check.take = W.button(check, "Take over", 100, 26)
    check.take:SetScript("OnClick", checkAct(Purge.TakeOver, function(p) ns.Print(("You're now leading %s."):format(the(p))) end))
    check.never = W.dontShow(check, noMoreInvites)
end

-- bring it back up (the Purge view's button)
function Purge.PullCheck(p)
    p = p or cur()
    if not p or not Purge.CheckDue(p, nil, true) then return end
    p.hid, p.pull = nil, true
    Purge.ShowCheck(p)
end

-- is the sign-up check for this one due on my screen? (pulled: if asked for)
function Purge.CheckDue(p, now, pulled)
    if not p or phase(p, now) ~= "proposed" then return false end
    if ns.Events and ns.Events.Busy(p) then return false end -- in another event: not for me now
    if pulled then return true end
    if p.hid then return false end
    if p.no and not p.pull then return false end -- declined: out of the way (the Purge tab brings it back)
    return mine(p) or p.me or p.pull or Purge.InviteAllowed()
end

-- which one the check shows: mine; else the one it shows already; else the newest due
function Purge.CheckTarget(now)
    local m = Purge.Mine(now)
    if m then return Purge.CheckDue(m, now) and m or nil end
    local p = check and check:IsShown() and check.p
    if p and all()[p.id] == p and Purge.CheckDue(p, now) then return p end
    for _, q in ipairs(Purge.List()) do
        if Purge.CheckDue(q, now) then return q end
    end
    return nil
end

-- the one on the check now, if it is up
function Purge.CheckShowing() return check and check:IsShown() and check.p or nil end

-- show (or hide) and fill in the sign-up check: for p if it is due, else for whichever is
function Purge.ShowCheck(p, now)
    now = now or time()
    if not (p and Purge.CheckDue(p, now)) then p = Purge.CheckTarget(now) end
    if not p then
        if check and check:IsShown() then
            quiet = true
            check:Hide()
            quiet = nil
        end
        return
    end
    if not check then buildCheck() end
    check.p = p
    if not p.me then focus = p.id end -- (what commands act on: the one on screen)
    local own = mine(p)
    if not p.asked then
        -- the first I hear of it
        p.asked = true
        ns.Print(("%s has proposed %s for %s (%s)."):format(p.by, aName(p), SCOPES[p.sc or "guild"], Purge.Terms(p)))
        if Data:Settings().sound then U.Call(_G.PlaySound, 8960, "Master") end -- the ready check
    end
    check.title:SetText("|cffff4040" .. Purge.Name(p):upper() .. "|r")
    check.sub:SetText(("%s proposed %s for %s (%s).\n%s"):format(
        U.Key(p.by) == U.Key(me()) and "You" or p.by, aName(p), SCOPES[p.sc or "guild"], length(p.len), Purge.Rules(p)))
    local left = math.max(0, since(p) + LAPSE - now)
    check.timer:SetWidth(math.max(1, (CHECK_W - 32) * left / LAPSE))
    local gone = Purge.DriverGone(p)
    if gone then
        check.left:SetText("|cffff5c5c" .. goneText(p) .. "|r")
    else
        check.left:SetText(waitText(p, now, own))
    end
    -- who: in, out, and me if I have not answered
    local list = {}
    for _, e in ipairs(Purge.Standings(p)) do list[#list + 1] = { name = e.name, icon = READY, me = e.me, e = e } end
    local declined = Purge.Declined(p)
    for _, n in ipairs(declined) do list[#list + 1] = { name = n, icon = NOT_READY, no = true, me = U.Key(n) == U.Key(me()) } end
    if not p.me and not p.no then table.insert(list, 1, { name = me(), icon = WAITING, me = true, wait = true }) end
    local shown = math.min(#list, CHECK_MAX)
    for i, row in ipairs(check.rows) do
        local e = list[i]
        if e then
            row.icon:SetTexture(e.icon)
            local c = not e.no and not e.wait and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classOf(e.e or e) or ""]
            row.name:SetText(e.me and (e.name .. " (you)") or e.name)
            if e.no or e.wait then row.name:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3])
            elseif c then row.name:SetTextColor(c.r, c.g, c.b) else row.name:SetTextColor(1, 1, 1) end
            row:Show()
        else
            row:Hide()
        end
    end
    local lines = math.max(1, math.ceil(shown / CHECK_COLS))
    local y = -112 - lines * 18 - 6
    check.more:ClearAllPoints()
    check.more:SetPoint("TOPLEFT", 16, y + 4)
    if #list > CHECK_MAX then
        check.more:SetText(("and %d more"):format(#list - CHECK_MAX))
        y = y - 14
    else
        check.more:SetText("")
    end
    local ins = #Purge.Standings(p)
    check.count:ClearAllPoints()
    check.count:SetPoint("TOP", 0, y - 4)
    check.count:SetText(("|cff6be67a%d in|r   |cff8c8c94%d out|r%s"):format(ins, #declined,
        own and ins < MIN_PLAYERS and ("   Needs " .. MIN_PLAYERS .. " players") or ""))
    -- the buttons
    check.yes:ClearAllPoints()
    check.no:ClearAllPoints()
    check.take:Hide()
    check.yes:SetAlpha(((own and ins < MIN_PLAYERS) or (not own and p.me)) and 0.5 or 1) -- (Start: not yet; Signed up: done)
    local by = y - 30
    if own then
        check.yes.label:SetText("Start")
        check.yes:SetScript("OnClick", checkAct(Purge.Go))
        check.no.label:SetText("Cancel")
        check.no:SetScript("OnClick", checkAct(Purge.Stop, function(q) ns.Print(("You cancelled %s."):format(the(q))) end))
    else
        check.yes.label:SetText(p.me and "Signed up" or "Sign up")
        check.yes:SetScript("OnClick", function() if not p.me then checkAct(Purge.OptIn, Purge.SayIn)() end end)
        -- signed up: a way back out until it starts
        check.no.label:SetText(p.me and "Withdraw" or (p.no and "Declined" or "Decline"))
        check.no:SetScript("OnClick", function()
            if p.me then checkAct(Purge.OptOut, Purge.SayWithdrew)()
            elseif not p.no then checkAct(Purge.OptOut, Purge.SayDeclined)() end
        end)
    end
    if gone and p.me and not own then
        check.yes:SetPoint("TOPRIGHT", check, "TOP", -56, by)
        check.no:SetPoint("LEFT", check.yes, "RIGHT", 6, 0)
        check.take:SetPoint("LEFT", check.no, "RIGHT", 6, 0)
        check.take:Show()
    else
        check.yes:SetPoint("TOPRIGHT", check, "TOP", -3, by)
        check.no:SetPoint("TOPLEFT", check, "TOP", 3, by)
    end
    -- someone else's: a way to stop these for good
    check.never:ClearAllPoints()
    if own then check.never:Hide() else check.never:SetPoint("TOP", check, "TOP", 0, by - 32); check.never:Show() end
    check:SetHeight(-(by - 26 - 14) + (own and 0 or 14))
    check:Show()
end


-------------------------------------------------------------------------------
-- The results: the final standings pop up for everyone who took part, with a
-- fanfare (or the announcer's "purge_over" line, if the chosen voice has one)
-------------------------------------------------------------------------------
local RES_W, RES_ROWS, RES_ROW_H = 400, 10, 20
local board

local function ordinal(n)
    local tens = n % 100
    if tens >= 11 and tens <= 13 then return n .. "th" end
    local last = n % 10
    return n .. (last == 1 and "st" or last == 2 and "nd" or last == 3 and "rd" or "th")
end
Purge.Ordinal = ordinal

local function buildResults()
    W = W or ns.W
    board = CreateFrame("Frame", "MarkedForDeathPurgeResults", UIParent)
    board:SetSize(RES_W, 300)
    ns.Move.Place(board, "resultsPos") -- (by its top: it grows down with the players)
    ns.Move.Drag(board, "resultsPos")
    board:SetFrameStrata("DIALOG")
    if UISpecialFrames then table.insert(UISpecialFrames, "MarkedForDeathPurgeResults") end -- Escape closes it
    local bg = W.fill(board, "BACKGROUND", { 0.06, 0.06, 0.07 }, 0.96)
    bg:SetAllPoints()
    W.outline(board, { 1, 1, 1 }, 0.14)
    local edge = W.fill(board, "BORDER", { 1, 0.25, 0.25 })
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("TOPRIGHT")
    edge:SetHeight(3)
    board.title = W.label(board, "GameFontNormalLarge")
    board.title:SetPoint("TOP", 0, -14)
    board.title:SetWidth(RES_W - 24) -- (a very wide guild's name is cut short, not run out)
    board.title:SetJustifyH("CENTER")
    board.title:SetText("|cffff4040THE PURGE IS OVER|r")
    board.winner = W.label(board, "GameFontHighlight", { 1, 0.82, 0.1 })
    board.winner:SetPoint("TOP", 0, -40)
    board.winner:SetWidth(RES_W - 24)
    board.winner:SetJustifyH("CENTER")
    board.mine = W.label(board, "GameFontDisableSmall")
    board.mine:SetPoint("TOP", 0, -60)
    board.mine:SetJustifyH("CENTER")
    board.rows = {}
    for i = 1, RES_ROWS do
        local row = CreateFrame("Frame", nil, board)
        row:SetSize(RES_W - 32, RES_ROW_H)
        row:SetPoint("TOPLEFT", 16, -84 - (i - 1) * RES_ROW_H)
        if i % 2 == 0 then
            local stripe = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
            stripe:SetAllPoints()
        end
        row.me = W.fill(row, "BORDER", W.ACCENT, 0.22)
        row.me:SetAllPoints()
        row.bar = W.fill(row, "ARTWORK", { 0.5, 0.5, 0.5 }, 0.6)
        row.bar:SetPoint("LEFT", 150, 0)
        row.bar:SetHeight(RES_ROW_H - 8)
        row.rank = W.label(row, "GameFontHighlightSmall")
        row.rank:SetPoint("LEFT", 4, 0)
        row.name = W.label(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 30, 0)
        row.name:SetWidth(116)
        row.kb = W.label(row, "GameFontHighlightSmall")
        row.kb:SetPoint("RIGHT", -4, 0)
        row.kb:SetJustifyH("RIGHT")
        board.rows[i] = row
    end
    board.foot = W.label(board, "GameFontDisableSmall")
    board.foot:SetJustifyH("CENTER")
    board.close = W.button(board, "Close", 110, 26)
    board.close:SetScript("OnClick", function() board:Hide() end)
end

-- the final standings on screen; wrap: the moment it ends (the sound plays)
function Purge.ShowResults(p, wrap, now)
    p = p or cur()
    if not p or phase(p, now) ~= "over" then return end
    if not board then buildResults() end
    local rows = Purge.Standings(p)
    board.title:SetText("|cffff4040" .. Purge.Name(p):upper() .. " IS OVER|r")
    board.winner:SetText(Purge.Winner(p))
    local mineAt
    for i, r in ipairs(rows) do if r.me then mineAt = i end end
    if mineAt then
        local place = Purge.Place(rows, mineAt)
        local tie = level(rows[mineAt - 1], rows[mineAt]) or level(rows[mineAt + 1], rows[mineAt])
        board.mine:SetText(("You %s %s of %d with %d %s."):format(tie and "tied for" or "finished", ordinal(place), #rows, rows[mineAt].kb, blows(rows[mineAt].kb)))
    else
        board.mine:SetText("Final standings")
    end
    -- the top ten; when I am further down, I take the last row with my own rank
    local list = {}
    for i = 1, math.min(#rows, RES_ROWS) do list[i] = i end
    if mineAt and mineAt > RES_ROWS then list[RES_ROWS] = mineAt end
    local top = 0
    for _, e in ipairs(rows) do top = math.max(top, e.kb) end
    local barW = RES_W - 32 - 150 - 40
    for i, row in ipairs(board.rows) do
        local at = list[i]
        local e = at and rows[at]
        if e then
            local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classOf(e) or ""]
            row.rank:SetText(tostring(Purge.Place(rows, at)))
            row.name:SetText(e.name)
            if c then row.name:SetTextColor(c.r, c.g, c.b) else row.name:SetTextColor(1, 1, 1) end
            row.kb:SetText(tostring(e.kb))
            local col = c and { c.r, c.g, c.b } or { 0.55, 0.55, 0.6 }
            row.bar:SetColorTexture(col[1] * 0.6, col[2] * 0.6, col[3] * 0.6, 0.95)
            row.bar:SetWidth(math.max(1, barW * (top > 0 and e.kb / top or 0)))
            if top > 0 and e.kb > 0 then row.bar:Show() else row.bar:Hide() end
            if e.me then row.me:Show() else row.me:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
    local total = 0
    for _, r in ipairs(rows) do total = total + r.kb end
    local y = -84 - math.max(1, #list) * RES_ROW_H - 10
    board.foot:ClearAllPoints()
    board.foot:SetPoint("TOP", 0, y)
    local ran = p.s and p.e and math.max(1, math.floor((p.e - p.s) / 60 + 0.5)) or p.len -- (ended early: how long it ran)
    board.foot:SetText(("%s, %d %s total. %s, %s."):format(Purge.Players(#rows), total, blows(total), Purge.Terms(p, ran), SCOPES[p.sc or "guild"]))
    board.close:ClearAllPoints()
    board.close:SetPoint("TOP", 0, y - 22)
    board:SetHeight(-(y - 22 - 26 - 14))
    board:Show()
    if wrap and Data:Settings().sound then
        local voiced = ns.Alert and ns.Alert.Voice and ns.Alert:Voice("purge_over")
        if not voiced and not U.True(U.Call(_G.PlaySound, WRAP_SOUND, "Master")) then U.Call(_G.PlaySound, 888, "Master") end
    end
end

function Purge.ResultsFrame() return board end -- (for the tests)
