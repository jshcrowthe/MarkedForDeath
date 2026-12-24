-- Draws the addon's windows with made-up data, without the game:
--   luajit tools/render/demo.lua <out dir> [addon dir]      (from the repo root)
-- Writes one SVG per view. tools/render.sh runs this and also makes PNGs.
-- The addon dir can be another copy of the addon (an older version, say), to
-- compare the two.
-- The players and numbers are invented; nothing here is anybody's real data.
local OUT = arg[1] or "dist/renders"
local ADDON = arg[2] or "MarkedForDeath"
local SCALE = 2
local wow = dofile("tools/render/wow.lua")

-------------------------------------------------------------------------------
-- The game, as far as the addon asks
-------------------------------------------------------------------------------
local DAY = 86400
local NOW = os.time({ year = 2026, month = 6, day = 14, hour = 21, min = 30 })
local clock = NOW
function time(t) if t then return os.time(t) end return clock end
function GetTime() return clock - NOW + 5000 end

local ME = { name = "Vex Marrow", class = "ROGUE", level = 60, guild = "Night Shift", faction = "Alliance" } -- (the enemies are Horde)
function UnitName(unit) if unit == "player" then return ME.name end end
GetUnitName = UnitName
function UnitClass(unit) if unit == "player" then return "Rogue", ME.class end end
function UnitLevel(unit) if unit == "player" then return ME.level end end
function GetGuildInfo(unit) if unit == "player" then return ME.guild end end
function UnitFactionGroup(unit) if unit == "player" then return ME.faction, ME.faction end end
function GetRealmName() return "Demo" end
function UnitExists(unit) return unit == "player" end
function UnitIsPlayer(unit) return unit == "player" end
function UnitIsUnit(a, b) return a == b end
function GetRealZoneText() return "Stranglethorn Vale" end
function GetSubZoneText() return "" end

-- the Statistics tab: all-time numbers from before the addon
local STATS = {
    [588] = { "Total Honorable Kills", 4812 }, [381] = { "World Honorable Kills", 1937 },
    [382] = { "Battleground Honorable Kills", 2875 }, [1491] = { "Battleground Killing Blows", 611 },
    [1501] = { "Total deaths from other players", 1420 },
    [56] = { "Deaths in Warsong Gulch", 388 }, [59] = { "Deaths in Arathi Basin", 301 }, [57] = { "Deaths in Alterac Valley", 214 },
}
local CATEGORIES = { -- id -> name, parent, the statistics in it
    [1] = { "Battlegrounds", 2, { 56, 59, 57 } },
    [2] = { "Deaths", -1, {} },
    [3] = { "Player vs. Player", -1, { 588, 381, 382, 1491, 1501 } },
}
function GetAchievementInfo(a, i)
    if i then
        local id = CATEGORIES[a] and CATEGORIES[a][3][i]
        return id, id and STATS[id][1]
    end
    return a, STATS[a] and STATS[a][1]
end
function GetStatistic(id) return STATS[id] and tostring(STATS[id][2]) or "--" end
function GetStatisticsCategoryList() return { 1, 2, 3 } end
function GetCategoryNumAchievements(cat) return CATEGORIES[cat] and #CATEGORIES[cat][3] or 0 end
function GetCategoryInfo(cat) local c = CATEGORIES[cat]; if c then return c[1], c[2] end end

local FRIENDS = { "Dara Quill", "Oslo Brandt", "Mira Voss" }
C_FriendList = {
    GetNumFriends = function() return #FRIENDS end,
    GetFriendInfoByIndex = function(i) return { name = FRIENDS[i], connected = true } end,
}

-------------------------------------------------------------------------------
-- The addon
-------------------------------------------------------------------------------
local ns = {}
for line in io.lines(ADDON .. "/MarkedForDeath.toc") do
    local file = line:match("^(%S+%.lua)%s*$")
    if file then assert(loadfile(ADDON .. "/" .. file))("MarkedForDeath", ns) end
end
local Data = ns.Data
MarkedForDeathDB = nil
Data:Init()
if ns.Social then ns.Social:Init() end
ns.Alert:Init()
if ns.Life then ns.Life:Read() end

-------------------------------------------------------------------------------
-- A month of made-up PvP
-------------------------------------------------------------------------------
local seed = 20260614
local function rnd(n) -- the same numbers every run, so the pictures only change when the addon does
    seed = (seed * 1103515245 + 12345) % 2147483648
    return math.floor(seed / 65536) % n + 1
end

local ENEMIES = {
    { "Grim Halloway", "WARRIOR", "Orc", 60 }, { "Sable Finch", "ROGUE", "Undead", 60 }, { "Tovin Drake", "MAGE", "Troll", 59 },
    { "Hexa Morrow", "WARLOCK", "Undead", 60 }, { "Bram Stonejaw", "SHAMAN", "Tauren", 58 }, { "Ilsa Kray", "HUNTER", "Troll", 60 },
    { "Nok Varr", "WARRIOR", "Tauren", 57 }, { "Pell Ashdown", "PRIEST", "Undead", 60 }, { "Rusk Tallow", "DRUID", "Tauren", 56 },
    { "Yara Venn", "MAGE", "Undead", 60 }, { "Dred Colm", "ROGUE", "Orc", 54 }, { "Otho Brack", "HUNTER", "Orc", 60 },
    { "Sim Hollis", "WARLOCK", "Orc", 48 }, { "Cass Wren", "SHAMAN", "Troll", 60 }, { "Lune Harrow", "PRIEST", "Troll", 44 },
    { "Fenn Oake", "DRUID", "Tauren", 60 },
}
local ZONES = {
    w = { "Nesingwary's Expedition, Stranglethorn Vale", "Tarren Mill, Hillsbrad Foothills", "Gadgetzan, Tanaris", "Blackrock Mountain, Burning Steppes", "Light's Hope, Eastern Plaguelands" },
    b = { "Warsong Gulch", "Arathi Basin", "Alterac Valley" },
}
local BUDDIES = { { n = "Dara Quill", c = "PRIEST" }, { n = "Oslo Brandt", c = "WARRIOR" }, { n = "Kip Farrow", c = "MAGE" }, { n = "Juno Hale", c = "HUNTER" } }

-- their guilds (the Guilds view); the rest are in none
local GUILDS = {
    ["Grim Halloway"] = "Bloodfang Raiders", ["Hexa Morrow"] = "Bloodfang Raiders", ["Dred Colm"] = "Bloodfang Raiders",
    ["Otho Brack"] = "Bloodfang Raiders", ["Sable Finch"] = "Ashen Covenant", ["Yara Venn"] = "Ashen Covenant",
    ["Pell Ashdown"] = "Ashen Covenant", ["Tovin Drake"] = "Thunder Totem", ["Bram Stonejaw"] = "Thunder Totem",
    ["Rusk Tallow"] = "Thunder Totem", ["Ilsa Kray"] = "Gutter Kings", ["Sim Hollis"] = "Gutter Kings",
}
local function info(e)
    return { name = e[1], class = e[2], race = e[3], level = e[4], guild = GUILDS[e[1]] or false, faction = "Horde", verified = "seen" }
end
local function stamp(where, allies, foes)
    Data.myLevel, Data.where, Data.allies, Data.foes = ME.level, where, allies, foes
end

-- sixteen weeks of fights, fewer before the last month: enough for History's
-- 12 weeks to have an Earlier
clock = NOW - 112 * DAY
Data.db.stats.since = clock
local fight = 0
while clock < NOW - 600 do
    clock = clock + rnd(9) * 3600 * (clock < NOW - 30 * DAY and 3 or 1) + rnd(3000)
    if clock >= NOW - 600 then break end
    local where = rnd(10) <= 6 and "w" or "b"
    local zone = ZONES[where][rnd(#ZONES[where])]
    local roll = rnd(10)
    if roll <= 6 then
        -- a fight won: one kill, or a few in the same combat
        local n = rnd(10) <= 7 and 1 or (rnd(2) + 1)
        fight = fight + 1
        local friends = {}
        if where == "w" and rnd(10) <= 4 then
            for i = 1, rnd(2) do friends[i] = BUDDIES[rnd(#BUDDIES)] end
        end
        local start = rnd(#ENEMIES)
        for i = 1, n do
            local e = ENEMIES[(start + i * 3) % #ENEMIES + 1]
            stamp(where, 1 + #friends, math.max(n, rnd(3)))
            Data.fight, Data.buddies = clock - fight, friends
            Data:RecordKill(e[1], info(e), zone, (where == "b" and rnd(10) <= 7) and "honor" or "blow")
            clock = clock + rnd(12)
        end
    else
        -- a death: to one player, or to a few together
        local n = rnd(10) <= 6 and 1 or (rnd(2) + 1)
        stamp(where, 1, math.max(n, rnd(2)))
        Data.fight, Data.buddies = nil, nil
        Data:CountDeath(zone)
        local start = rnd(#ENEMIES)
        for i = 1, n do
            local e = ENEMIES[(start + i * 5) % #ENEMIES + 1]
            Data:RecordDeath(e[1], info(e), zone, "target")
        end
    end
end
clock = NOW
Data.db.sessionStart = NOW - 2 * 3600
-- the game's made-up counts already hold the made-up kills: no offset from the read before them
for _, c in pairs(Data.db.stats.chars or {}) do c.wBefore = nil end
if ns.Life then ns.Life:Read() end

-- friends and guild members on the leaderboard
local function numbers(k, d, kb, bs, o, u, dk) return { k = k, d = d, kb = kb, bs = bs, o = o, u = u, rk = k, dk = dk } end
for _, p in ipairs({
    { "Dara Quill", "PRIEST", 60, numbers(2411, 1204, 512, 14, 31, 388, 2), numbers(402, 610, 402, 9, 0, 240, 0), true, true },
    { "Oslo Brandt", "WARRIOR", 60, numbers(1630, 702, 644, 22, 48, 301, 0), numbers(977, 540, 977, 17, 0, 512, 0), true, true },
    { "Mira Voss", "MAGE", 60, numbers(988, 911, 420, 11, 12, 266, 37), numbers(1288, 801, 1288, 21, 0, 690, 0), false, true },
    { "Kip Farrow", "MAGE", 58, numbers(1204, 655, 388, 12, 19, 244, 5), numbers(260, 198, 260, 8, 0, 170, 0), true, false },
    { "Juno Hale", "HUNTER", 60, numbers(3120, 1410, 901, 31, 66, 520, 11), numbers(733, 402, 733, 15, 0, 400, 0), true, false },
    { "Tam Corrin", "DRUID", 54, numbers(301, 388, 96, 6, 4, 120, 0), numbers(88, 140, 88, 5, 0, 70, 0), true, false },
    { "Bex Lowry", "WARLOCK", 60, numbers(1877, 990, 760, 18, 27, 410, 64), numbers(1502, 1190, 1502, 19, 0, 820, 0), true, false },
    { "Hal Sorrel", "PALADIN", 60, numbers(642, 301, 188, 9, 8, 177, 0), numbers(301, 322, 301, 7, 0, 210, 0), true, false },
    { "Nix Abrell", "SHAMAN", 57, numbers(455, 512, 140, 7, 6, 160, 3), numbers(120, 166, 120, 6, 0, 96, 0), true, false },
}) do
    Data.db.board = Data.db.board or {}
    Data.db.board[p[1]:lower()] = { name = p[1], class = p[2], level = p[3], w = p[4], b = p[5], t = NOW - rnd(40) * 600,
        g = p[6] and ME.guild or nil, f = p[7] or nil }
end

-- bounties and kill on sight, from me, guild members and a friend
do
    local DAY = 86400
    local function up(target, kind, by, via, ago, days, reward, cb, cbAgo)
        local t = NOW - ago
        local w = { n = target, k = kind, by = by, via = via, t = t, e = t + days * DAY, u = cb and (NOW - cbAgo) or t, r = reward,
            cb = cb, ct = cb and (NOW - cbAgo) or nil }
        w.id = by:lower() .. ">" .. target:lower()
        Data.db.wanted = Data.db.wanted or {}
        Data.db.wanted[w.id] = w
    end
    up("Sable Finch", "b", ME.name, "me", 3 * 3600, 7, "50g")
    up("Gorrak Vex", "b", "Dara Quill", "g", DAY, 7, "100g and a pint")
    up("Twin Fang", "k", "Oslo Brandt", "g", 4 * DAY, 7)
    up("Lorn Ashby", "b", "Kip Farrow", "f", 2 * DAY, 14)
    up("Grim Talon", "k", ME.name, "me", 6 * DAY, 30)
    up("Sim Hollis", "b", "Mira Voss", "g", 2 * DAY, 7, "25g", "Juno Hale", 2 * 3600)
    -- where the guild last saw two of them (shared sightings)
    Data.db.sightings = {
        ["gorrak vex"] = { n = "Gorrak Vex", z = "Tarren Mill, Hillsbrad Foothills", by = "Oslo Brandt", t = NOW - 5 * 60 },
        ["twin fang"] = { n = "Twin Fang", z = "The Crossroads, The Barrens", by = "Dara Quill", t = NOW - 2 * 3600 },
    }
    -- kill on sight on whole guilds (Enemies > Guilds)
    local function guild(name, by, via, ago, days)
        up(name, "g", by, via, ago, days)
        local w = Data.db.wanted[by:lower() .. ">" .. name:lower()]
        Data.db.wanted[w.id], w.id, w.fa = nil, by:lower() .. ">guild:" .. name:lower(), "Horde"
        Data.db.wanted[w.id] = w
    end
    guild("Bloodfang Raiders", ME.name, "me", DAY, 7)
    guild("Ashen Covenant", "Oslo Brandt", "g", 3 * DAY, 14)
    local function watch(target, ago, c, lv, rc, seenAgo, zone)
        up(target, "w", ME.name, "me", ago, 36500)
        local w = Data.db.wanted[ME.name:lower() .. ">" .. target:lower()]
        w.c, w.lv, w.rc, w.ls, w.lz = c, lv, rc, seenAgo and (NOW - seenAgo), zone
    end
    watch("Ash Wren", 12 * DAY, "PRIEST", 60, "Undead", 3 * 3600, "Southshore, Hillsbrad Foothills")
    watch("Korg Ironhide", 5 * DAY, "WARRIOR", 58, "Orc", DAY + 7200, "Crossroads, The Barrens")
    watch("Sly Venn", 2 * DAY, "ROGUE", 60, "Troll", 25 * 60, "Booty Bay, Stranglethorn Vale")
    watch("Mistspell", 3600)
end

-------------------------------------------------------------------------------
-- The pictures
-------------------------------------------------------------------------------
os.execute('mkdir -p "' .. OUT .. '"')
local function save(name, frame, pad)
    local f = assert(io.open(OUT .. "/" .. name .. ".svg", "w"))
    f:write(wow.svg(frame, SCALE, pad))
    f:close()
    if os.getenv("OVERFLOW") then
        for _, o in ipairs(wow.overflows(frame)) do io.stderr:write(("%s: %s: %s\n"):format(name, o[1], o[2])) end
    end
    io.write(name, "\n")
end

-- one view: click what leads to it, then draw. A view an older copy of the
-- addon does not have yet is left out.
local window
local function view(name, ...)
    for _, label in ipairs({ ... }) do
        if not wow.find(label) then return end
        wow.click(label)
    end
    save(name, window)
end

ns.UI:Toggle()
window = MarkedForDeathFrame
-- open the first group on the list, to show what is inside one
for _, r in ipairs(wow.all) do
    if r.gang and r:IsVisible() then r:GetScript("OnClick")(r, "LeftButton") break end
end
view("killed-me")
view("my-kills", "My kills")
view("watching", "Watching")
view("guilds", "Guilds")
view("history", "History")
view("history-weeks", "12 weeks")
view("history-earlier", "< Earlier")
wow.click("Later >")
wow.click("30 days")
view("matchups", "Matchups")
view("leaderboard", "Friends & Guild", "Leaderboard")
view("leaderboard-battlegrounds", "BGs")
view("bounties", "Bounties")
-- The Purge: the form to start one, then one that is on
local function only(p) Data.db.purges = p and { [p.id] = p } or {} end
-- one that is on (25 minutes left), or (signup) one up for sign-up, which I have not answered
local function demoPurge(joined, signup)
    local p = { id = "purge", by = "Dara Quill", sc = "guild", len = 60, at = NOW - 40 * 60, s = NOW - 35 * 60, e = NOW + 25 * 60,
        me = joined or nil, seen = true, asked = true, board = {} }
    for _, e in ipairs({ { "Dara Quill", 7 }, { "Oslo Brandt", 4 }, { "Mira Voss", 2 }, { "Juno Hale", 1 } }) do
        p.board[e[1]:lower()] = { name = e[1], kb = e[2], t = NOW }
    end
    if signup then
        p.at, p.s, p.e = NOW - 18, nil, nil
        for _, e in pairs(p.board) do e.kb = 0 end
        p.board["kip farrow"] = { name = "Kip Farrow", no = true, t = NOW }
    end
    return p
end
if ns.Purge and ns.Purge.Build then
    view("purge", "Events", "The Purge")
    only(demoPurge(true))
    -- and a second one at the same time: a short one others in the guild are signing up for
    Data.db.purges.short = { id = "short", by = "Wren Ashby", sc = "guild", len = 15, at = NOW - 20, board = {
        ["wren ashby"] = { name = "Wren Ashby", kb = 0, t = NOW }, ["kip farrow"] = { name = "Kip Farrow", kb = 0, t = NOW } } }
    ns.UI:Refresh()
    save("purge-running", window)
    only(demoPurge(true, true)) -- sign-up: who is in and out
    ns.UI:Refresh()
    save("purge-signup", window)
    only(nil)
    -- Pest Control (race hunts): the form (first to 10 orcs), then one on
    local pest = wow.find("Pest Control") and "Pest Control" or (wow.find("Race Hunt") and "Race Hunt") -- (its first name)
    if pest then
        ns.Purge.PickRace("Orc")
        ns.Purge.PickWin("goal", 10)
        view("hunt", pest)
        local g = demoPurge(true)
        g.id, g.race, g.rf, g.goal = "hunt", "Orc", "Orc", 10
        only(g)
        ns.UI:Refresh()
        save("hunt-running", window)
        -- its target button (in it, two orcs in sight)
        if ns.HuntTarget and MarkedForDeathHuntButton == nil then ns.HuntTarget:Init() end
        if MarkedForDeathHuntButton then
            g.me = true
            only(g)
            local was = {}
            for k, v in pairs(ns.Track.recent) do was[k] = v end
            ns.Track.recent["grim halloway"] = { name = "Grim Halloway", class = "WARRIOR", race = "Orc", raceFile = "Orc", t = GetTime() - 1 }
            ns.Track.recent["otho brack"] = { name = "Otho Brack", class = "HUNTER", race = "Orc", raceFile = "Orc", t = GetTime() - 3 }
            ns.HuntTarget:Refresh()
            save("hunt-target", MarkedForDeathHuntButton, 28)
            MarkedForDeathHuntButton:Hide()
            for k in pairs(ns.Track.recent) do ns.Track.recent[k] = was[k] end
        end
        only(nil)
        ns.Purge.PickWin("most")
        ns.Purge.PickRace(nil)
    end
    -- Guild War: the form (the guilds fought), then one on
    if wow.find("Guild War") then
        view("war", "Guild War")
        -- the guild box, typed in: the guilds fought, narrowed to what is typed
        local box = ns.Purge.Pane() and ns.Purge.Pane().form.combo
        if box then
            box._scripts.OnEditFocusGained(box)
            box:SetText("r")
            box._scripts.OnTextChanged(box, true)
            save("war-pick", window)
            box._scripts.OnEscapePressed(box)
        end
        local g = demoPurge(true)
        g.id, g.guild = "war", "Bloodfang Raiders"
        only(g)
        ns.Purge.Select(g.id) -- (its chip clicked: the form was typed in)
        ns.UI:Refresh()
        save("war-running", window)
        only(nil)
    end
    -- Turf War: the form (where I am, then where I fought most), then one on
    if wow.find("Turf War") then
        view("turf", "Turf War")
        local box = ns.Purge.Pane() and ns.Purge.Pane().form.combo
        if box then
            box._scripts.OnEditFocusGained(box)
            save("turf-pick", window)
            box._scripts.OnEscapePressed(box)
        end
        local g = demoPurge(true)
        g.id, g.zone, g.goal = "turf", "Tarren Mill", 10
        only(g)
        ns.UI:Refresh()
        save("turf-running", window)
        only(nil)
    end
    -- Last One Standing: the form, then one on with two players out
    if wow.find("Last Standing") then
        view("last", "Last Standing")
        local g = demoPurge(true)
        g.id, g.lms = "last", true
        g.board["dara quill"].x = NOW - 4 * 60
        g.board["juno hale"].x = NOW - 11 * 60
        only(g)
        ns.UI:Refresh()
        save("last-running", window)
        only(nil)
    end
    if pest then
        wow.click("The Purge") -- (back, for what follows)
    end
end
view("stats", "Stats")
view("stats-world", "World PvP")
view("settings", "Settings")

ns.Compact:Show(true)
if MarkedForDeathCompact then save("compact", MarkedForDeathCompact) end
-- the leaderboard meter under it, and the same during The Purge
if ns.Compact.SetMeter then
    ns.Compact:SetMeter(true)
    save("compact-meter", MarkedForDeathCompact)
    if ns.Purge then
        only(demoPurge(true))
        ns.Compact:Refresh()
        save("compact-purge", MarkedForDeathCompact)
        only(nil)
    end
    ns.Compact:SetMeter(false)
end

-- the popups: what comes up in the middle of the screen. Each fades in, so it
-- is given a moment before it is drawn. (An older copy of the addon may not
-- have one of these: then it is left out.)
local function popup(name, frame, show)
    if not frame or not pcall(show) or not frame:IsShown() then return end
    local tick = frame:GetScript("OnUpdate")
    if tick then tick(frame, 1) end
    save(name, frame, 28)
    frame:Hide()
end
local prey, hunter = Data.db.players["sim hollis"], Data.db.players["sable finch"]
popup("kill-announcement", MarkedForDeathBanner, function()
    ns.Alert:Kill(prey, { streak = 5, multi = 2 })
end)
popup("alert", MarkedForDeathBanner, function()
    ns.Alert:Fire(hunter.name, hunter.class, ("Killed you %d times  -  last 2d in Blackrock Mountain  -  you killed them %dx"):format(hunter.deaths, hunter.kills))
end)
popup("bounty-alert", MarkedForDeathBanner, function()
    local w = Data.db.wanted["dara quill>gorrak vex"]
    ns.Alert:Fire(w.n, "WARRIOR", ns.Bounty.Describe(w), false, false, "BOUNTY")
end)
popup("battleground-kill", MarkedForDeathToast, function()
    ns.Alert:BgKill(prey, { streak = 5, multi = 3 })
end)
-- the sign-up check: as one asked sees it, and as whoever proposed it does
if ns.Purge and ns.Purge.ShowCheck then
    local p = demoPurge(false, true)
    only(p)
    ns.Purge.ShowCheck(p, NOW)
    if MarkedForDeathPurgeCheck then save("purge-check", MarkedForDeathPurgeCheck, 28) end
    -- a Pest Control one's
    p = demoPurge(false, true)
    p.race, p.rf, p.goal = "Orc", "Orc", 10
    only(p)
    ns.Purge.ShowCheck(p, NOW)
    if MarkedForDeathPurgeCheck then save("hunt-check", MarkedForDeathPurgeCheck, 28) end
    -- signed up: Withdraw instead of Decline
    p = demoPurge(true, true)
    only(p)
    ns.Purge.ShowCheck(p, NOW)
    if MarkedForDeathPurgeCheck then save("purge-check-signed", MarkedForDeathPurgeCheck, 28) end
    p = demoPurge(true, true)
    p.by = ns.Social.MyName()
    p.board[p.by:lower()] = { name = p.by, kb = 0, t = NOW }
    p.board["dara quill"] = nil
    only(p)
    ns.Purge.ShowCheck(p, NOW)
    if MarkedForDeathPurgeCheck then save("purge-check-driver", MarkedForDeathPurgeCheck, 28) end
    MarkedForDeathPurgeCheck:Hide()
    only(nil)
end
-- the invitation to join one that is on
if ns.Purge and ns.Purge.Invite then ns.Purge.Invite(demoPurge(false)); ns.Purge.Uninvite() end -- (made on first use)
popup("purge-invite", MarkedForDeathPurgeInvite, function()
    if not ns.Purge or not ns.Purge.Invite then return end
    ns.Purge.Invite(demoPurge(false))
end)
if ns.Purge and ns.Purge.ShowCountdown then
    local p = demoPurge(true)
    p.s, p.e = NOW + 7, NOW + 7 + 3600
    ns.Purge.ShowCountdown(p, NOW)
    if MarkedForDeathPurgeCountdown then save("purge-countdown", MarkedForDeathPurgeCountdown, 28) end
end
-- the final standings, the moment it ends
if ns.Purge and ns.Purge.ShowResults then
    local p = demoPurge(true)
    p.s, p.e, p.done, p.was = NOW - 3600 - 20, NOW - 20, true, true
    p.board["kip farrow"] = { name = "Kip Farrow", kb = 3, t = NOW }
    p.board["wren ashby"] = { name = "Wren Ashby", kb = 1, t = NOW }
    only(p)
    local h = Data.db.history
    for i = 1, 5 do h[#h + 1] = { t = NOW - 600 + i * 60, k = "k", n = "Demo Kill " .. i, w = "w", v = "blow" } end -- (mine: 5)
    ns.Purge.ShowResults(p, false, NOW)
    for _ = 1, 5 do table.remove(h) end
    if MarkedForDeathPurgeResults then save("purge-results", MarkedForDeathPurgeResults, 28); MarkedForDeathPurgeResults:Hide() end
    only(nil)
end
-- call for help: the prompt after a death, and the call as a guild member nearby sees it
if ns.Help then
    local h = Data.db.history
    h[#h + 1] = { t = time(), k = "d", n = "Grim Halloway", c = "WARRIOR", l = 60, w = "w" }
    Data.foes = 3
    ns.Help:Died()
    table.remove(h)
    local f = ns.Help.PromptFrame()
    if f and f:IsShown() then save("help-prompt", f, 28); f:Hide() end
    ns.Help:OnMessage("MFD", "H1;a=sos;id=demo-Dara;z=" .. ns.Track.Zone() .. ";k=3;x=452;y=601;n=Grim Halloway;c=WARRIOR;l=60", "GUILD", "Dara Quill")
    f = ns.Help.PopupFrame()
    if f and f:IsShown() then save("help-call", f, 28); f:Hide() end
end
