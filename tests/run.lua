-- Headless checks: luajit tests/run.lua   (from the repo root)
-- A small fake of the game API; every addon file is loaded as the game would.
local now, clock = 1000, 1700000000
local units, timers, printed, combat = {}, {}, {}, false

local function widget()
    local w = { scripts = {}, attrs = {}, shown = true }
    function w:SetScript(k, f) self.scripts[k] = f end
    function w:HookScript(k, f)
        local old = self.scripts[k]
        self.scripts[k] = old and function(...) old(...); f(...) end or f
    end
    function w:SetAttribute(k, v) self.attrs[k] = v end
    function w:Show() self.shown = true end
    function w:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function w:SetAlpha(a) self.alpha = a end
    function w:SetHeight(h) self.height = h end
    function w:GetHeight() return self.height or 0 end
    function w:IsShown() return self.shown end
    function w:CreateTexture() return widget() end
    function w:CreateFontString() return widget() end
    function w:SetText(t) self.text = t end
    function w:SetTexture(t) self._tex = t end
    function w:GetChecked() return self.checked end
    function w:GetFrameLevel() return 1 end
    function w:GetText() return self.text end
    function w:SetChecked(v) self.checked = v end
    return setmetatable(w, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end

local frames = {}
function CreateFrame(_, name) local w = widget(); if name then frames[name] = w; _G[name] = w end; return w end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = widget(), widget(), {}, {}
RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 1, b = 0 } }
C_Timer = { After = function(_, f) timers[#timers + 1] = f end, NewTicker = function() end }
local function runTimers() local t = timers; timers = {}; for _, f in ipairs(t) do f() end end
function GetTime() return now end
function time(t) if t then return os.time(t) end return clock + math.floor(now - 1000) end
date = os.date
function print(...) printed[#printed + 1] = table.concat({ ... }, " ") end
function InCombatLockdown() return combat end
function IsShiftKeyDown() return false end
function SecureHandlerWrapScript() end
function PlaySound() end
function GetRealZoneText() return "Stranglethorn Vale" end
function GetSubZoneText() return "Nesingwary's Expedition" end
COMBATLOG_HONORGAIN = "%s dies, honorable kill Rank: %s (Estimated Honor Points: %d)"
SELFKILLOTHER = "You have slain %s!"
UNKNOWNOBJECT = "Unknown"
local function u(unit) return units[unit] end
function UnitExists(unit) return u(unit) ~= nil end
function UnitIsPlayer(unit) return u(unit) and u(unit).player ~= false end
function UnitIsUnit(a, b) return u(a) ~= nil and u(a) == u(b) end
function UnitCanAttack(_, unit) return u(unit) and u(unit).enemy or false end
function UnitName(unit) return u(unit) and (u(unit).first or u(unit).name) end
function GetUnitName(unit) return u(unit) and u(unit).name end
function UnitClass(unit) return u(unit) and u(unit).class and "Rogue", u(unit) and u(unit).class end
function UnitRace(unit) return u(unit) and u(unit).race end
function UnitSex() return 2 end
function GetGuildInfo(unit) return u(unit) and u(unit).guild end
function UnitFactionGroup(unit) return u(unit) and u(unit).faction end
function UnitHealthMax(unit) return u(unit) and u(unit).hp end
function UnitLevel(unit) return u(unit) and u(unit).level end
function UnitGUID(unit) return u(unit) and u(unit).guid end
function UnitIsDeadOrGhost(unit) return u(unit) and u(unit).dead or false end
function UnitAffectingCombat() return combat end

local ns = {}
for _, f in ipairs({ "Util", "Data", "Move", "Brag", "Life", "Alert", "Track", "Match", "Social", "Announce", "Verify", "UI", "History", "Matchups", "Board", "Bounty", "Watch", "Guilds", "Events", "Purge", "HuntTarget", "Help", "Sightings", "Settings", "Compact", "Core" }) do
    assert(loadfile("MarkedForDeath/" .. f .. ".lua"))("MarkedForDeath", ns)
end
local U, Data, Track, Alert = ns.U, ns.Data, ns.Track, ns.Alert

local fails, count = 0, 0
local function check(what, got, want)
    count = count + 1
    if got ~= want then fails = fails + 1; io.write(("FAIL %s: got %s, want %s\n"):format(what, tostring(got), tostring(want))) end
end
local function said(part)
    for _, l in ipairs(printed) do if l:find(part, 1, true) then return true end end
    return false
end

local me = { name = "Me Myself", guid = "Player-1-AAAA", enemy = false }
units.player = me
Data:Init()
Data.db.legacy = me.guid -- (the entries the tests make by hand are mine, as after a login; see "per character")
Alert:Init()
local btn = frames.MarkedForDeathTargetButton

-- Util
local p, order = U.FormatToPattern(COMBATLOG_HONORGAIN)
check("honor name", U.MatchArg("Bob Smith dies, honorable kill Rank: Scout (Estimated Honor Points: 12)", p, order, 1), "Bob Smith")
p, order = U.FormatToPattern("%2$s wurde von %1$s get\195\182tet (100%%).")
check("reordered format", U.MatchArg("Bob wurde von Ann get\195\182tet (100%).", p, order, 1), "Ann")
local long = {}
for i = 1, 40 do long[i] = "Player Number" .. i end
local steps, kept = U.BuildCycle({}, long)
check("nobody near: presses sweep the whole list", #steps > 4, true)
check("every macro fits", (function() for _, m in ipairs(steps) do if #m > 255 then return false end end return true end)(), true)
check("the first press has the most important name", steps[1]:match("\n/targetexact ([^\n]+)"), "Player Number1")
check("the last name is covered too", kept["player number40"], true)
local covered = 0
for _ in pairs(kept) do covered = covered + 1 end
check("nobody left out", covered, 40)
check("no name twice", select(2, table.concat(steps, "\n"):gsub("Player Number7\n", "")), 1)
steps = U.BuildCycle({ "A A", "B B", "C C" }, { "R R" })
check("one press per player in sight", #steps, 3)
check("press 1", steps[1], "/cleartarget\n/targetexact A A\n/targetexact [noexists] B B\n/targetexact [noexists] C C\n/targetexact [noexists] R R\n/targetlasttarget [noexists]")
check("press 2 starts with the next", steps[2]:match("\n/targetexact ([^\n]+)"), "B B")
check("press 3 wraps round", steps[3]:match("\n/targetexact C C\n/targetexact %[noexists%] A A") ~= nil, true)
steps = U.BuildCycle({ "A A", "B B" }, { "R R" }, true)
check("combat adds a press for late arrivals", #steps == 3 and steps[3]:match("\n/targetexact ([^\n]+)"), "R R")
check("ago", U.Ago(clock - 7200, clock), "2h")

-- a gank: Gank Er has me targeted, I die
local ganker = { name = "Gank Er", class = "ROGUE", level = 60, race = "Orc", guild = "Bad Guys", faction = "Horde", hp = 4200, enemy = true, guid = "Player-1-BBBB" }
units.nameplate1 = ganker
units.nameplate1target = me
Track:OnPlateAdded("nameplate1")
check("unknown enemy does not alert", said("is nearby"), false)
combat = true
Track:OnPlayerDead()
runTimers()
combat = false
local e = Data:Get("gank er")
check("death recorded", e and e.deaths, 1)
check("death how", e.log[1].via, "target")
check("class kept", e.class, "ROGUE")
check("marked", Data:IsMarked("Gank Er"), true)
check("zone", e.deathZone, "Nesingwary's Expedition, Stranglethorn Vale")
check("no alert for the killer I am looking at", said("is nearby"), false)

check("race captured", e.race, "Orc")
check("guild captured", e.guild, "Bad Guys")
check("health captured", e.hp, 4200)
check("described", Data.Describe(e), "Level 60 Orc Rogue")
check("seen players are verified", e.verifiedBy, "seen")

-- a bystander who never targeted me is not blamed
units.nameplate2 = { name = "By Stander", enemy = true }
Track:OnPlateAdded("nameplate2")
check("bystander not recorded", Data:Get("By Stander"), nil)

-- they leave, then come back: alert + button
units.nameplate1, units.nameplate1target = nil, nil
Track:OnPlateRemoved("nameplate1")
now = now + 60
Track:Tick()
check("button hidden when nobody is near", btn.shown, false)
units.nameplate1 = ganker
Track:OnPlateAdded("nameplate1")
check("alert on return", said("Gank Er|r is nearby"), true)
check("banner shown", frames.MarkedForDeathBanner.shown, true)
check("button shown", btn.shown, true)
check("button macro", btn.attrs.macrotext, "/cleartarget\n/targetexact Gank Er\n/targetlasttarget [noexists]")
check("button label", btn.text.text, "Gank Er")
printed = {}
now = now + 1
Track:Tick()
check("no repeat alert while in sight", said("is nearby"), false)

-- a fight with no marked player around shows nothing
units.nameplate1 = nil
Track:OnPlateRemoved("nameplate1")
now = now + 20
Track:Tick()
check("hidden out of combat", btn.shown, false)
Alert:OnCombatStart()
combat = true
Track:Tick()
check("in combat with nobody near: invisible", btn.lit, false)
units.nameplate1 = ganker
now = now + 60
Track:OnPlateAdded("nameplate1")
check("marked player mid fight: visible", btn.lit, true)
combat = false
Track:Tick()

-- in combat the secure button is left alone
combat = true
local before = btn.attrs.macrotext
Data:Mark("Some One")
now = now + 1
Track:Tick()
check("macro untouched in combat", btn.attrs.macrotext, before)
combat = false
Track:Tick()
check("macro rebuilt after combat", btn.attrs.macrotext, "/cleartarget\n/targetexact Gank Er\n/targetexact [noexists] Some One\n/targetlasttarget [noexists]")
-- a second marked player arrives: two presses, the newcomer first
units.nameplate8 = { name = "Some One", enemy = true }
now = now + 1
Track:OnPlateAdded("nameplate8")
now = now + 1
Track:Tick() -- both still in sight: the order holds
check("a group: one press each", btn.attrs.steps, 2)
check("press 1 is the latest arrival", btn.attrs["macro-1"]:match("\n/targetexact ([^\n]+)"), "Some One")
check("press 2 is the other", btn.attrs["macro-2"]:match("\n/targetexact ([^\n]+)"), "Gank Er")
check("label says so", btn.text.text, "Some One  +1 (click to cycle)")
units.nameplate8 = nil
Track:OnPlateRemoved("nameplate8")
now = now + 10
Track:Tick()
check("back to one", btn.attrs.steps, 1)

-- muting from the list: no alert, not in the macro, history kept
Data:SetAlert("Gank Er", false)
check("muted", Data:IsMarked("Gank Er"), false)
Alert:Forget("gank er")
printed = {}
now = now + 100
Track:Tick()
check("muted player does not alert", said("is nearby"), false)
check("muted player not in macro", btn.attrs.macrotext:find("Gank Er", 1, true), nil)
check("muted player still listed", #Data:List("marked"), 2)
Data:SetAlert("Some One", false)
check("hand added, unticked, no history: gone", Data:Get("Some One"), nil)
Data:SetAlert("Gank Er", nil)
check("back to the rule", Data:IsMarked("Gank Er"), true)

-- kills: honor message, then the slain message for the same kill counts once
printed = {}
Track:OnHonor("Gank Er dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
Track:OnHostileDeath("You have slain Gank Er!")
check("kill recorded once", Data:Get("Gank Er").kills, 1)
Track:OnHostileDeath("You have slain Stranglethorn Tiger!")
check("creature kill ignored", Data:Get("Stranglethorn Tiger"), nil)
now = now + 30
Track:OnPartyKill("Player-1-AAAA", "Player-1-BBBB")
check("killing blow by GUID", Data:Get("Gank Er").kills, 2)
Track:OnPartyKill("Player-1-CCCC", "Player-1-BBBB")
Track:OnPartyKill("Player-1-AAAA", "Creature-0-1-2-3")
check("others' kills and creatures ignored", Data:Get("Gank Er").kills, 2)

-- death recap, when the client has one, overrides the targeting guess
now = now + 30
units.nameplate1target = me
units.nameplate2 = { name = "By Stander", enemy = true }
Track:Tick()
C_DeathRecap = { GetRecapEvents = function() return { { sourceName = "By Stander" }, { sourceName = "A Wolf" } } end }
Track:OnPlayerDead()
runTimers()
check("recap names the killer", Data:Get("By Stander") and Data:Get("By Stander").deaths, 1)
check("recap clears the wrong guess", Data:Get("Gank Er").deaths, 1)
C_DeathRecap = nil

-- secret values never reach string code
issecretvalue = function(v) return v == "SECRET" end
units.nameplate3 = { name = "SECRET", enemy = true }
check("secret name ignored", Track:Scan("nameplate3"), nil)
Track:OnHonor("SECRET")
do -- honor that is not for a kill is nobody's business
    local keepDebug, noted = ns.Debug, 0
    ns.Debug = function() noted = noted + 1 end
    Track:OnHonor("You have been awarded 6 Honor.")
    check("honor without a name is not a kill and not a puzzle", noted, 0)
    Track:OnHonor("Something else entirely")
    check("a message really not understood is still noted", noted, 1)
    ns.Debug = keepDebug
end
issecretvalue = nil

-- lifetime stats: per death, not per killer; survive removing players
local st = {}
for _, l in ipairs(Data:Stats()) do st[l[1]] = l[2] end
check("stat kills", st["Honorable kills"], 2)
check("stat deaths", st["Deaths"], 2)
check("stat ratio", st["Kills per death"], "1.00")
check("stat revenge", st["Revenge kills"], 2)
check("stat hunting ground", st["Best hunting ground"], "Stranglethorn Vale (2 kills)")
check("stat nemesis", st["Nemesis"], "By Stander (killed you 1, you killed them 0)")
Data:Remove("Gank Er")
local _, deaths, kills = Data:Totals()
check("totals survive removal", deaths + kills, 4)

-- no recap and nobody targeting me: my target as I died is blamed, even if it changes before the timer runs
do
    local keepDied, prompted = ns.Help.Died, 0
    ns.Help.Died = function() prompted = prompted + 1 end
    now = now + 30
    units.nameplate1target, units.nameplate2 = nil, nil
    units.nameplate4 = { name = "Tar Getted", enemy = true }
    Track:Tick()
    Track:CombatStart()
    units.target = units.nameplate4
    Track:OnPlayerDead()
    units.target = nil -- (released, or tabbed to someone else)
    runTimers()
    check("my target at the death is blamed", Data:Get("Tar Getted") and Data:Get("Tar Getted").deaths, 1)
    check("and asked to call for help", prompted, 1)
    -- nobody to blame, but enemies about: not counted, still asked to call for help
    now = now + 30
    Track:Tick()
    printed = {}
    Track:OnPlayerDead()
    runTimers()
    check("unblamed: nobody counted", Data:Get("Tar Getted").deaths, 1)
    check("unblamed: told so", said("could not tell who did it"), true)
    check("unblamed: still asked to call for help", prompted, 2)
    -- and no enemies about at all: not asked
    local keep1, keep3 = units.nameplate1, units.nameplate3
    units.nameplate1, units.nameplate3, units.nameplate4 = nil, nil, nil
    now = now + 60
    Track:OnPlayerDead()
    runTimers()
    check("alone: not asked", prompted, 2)
    units.nameplate1, units.nameplate3 = keep1, keep3
    Track.inCombat = false
    Data:Remove("Tar Getted")
    ns.Help.Died = keepDied
end

-- adding by name: my own watch list, not a kill or a death (enemies have no /who)
printed = {}
ns.Verify:Add("jane doe")
check("an added name is watched", ns.Bounty:Wanted("jane doe") and ns.Bounty:Wanted("jane doe").k, "w")
check("not put on Killed me / My kills", Data:Get("jane doe"), nil)
check("told it has not been seen", said("Not seen yet"), true)
check("shared with nobody", ns.Bounty.Encode and #(function() local n = {} for _, w in pairs(Data.db.wanted) do if w.k == "w" and w.via ~= "me" then n[#n + 1] = w end end return n end)(), 0)
units.nameplate4 = { name = "Jane Doe", class = "ROGUE", level = 44, race = "Troll", guild = "Voodoo", enemy = true }
now = now + 10
Track:OnPlateAdded("nameplate4")
check("in sight: alerts", said("Jane Doe|r is nearby! On your watch list (just you)"), true)
units.nameplate4 = nil
-- in sight when added: taken as the game spells it
units.target = { name = "Near By", class = "ROGUE", level = 30, race = "Human", enemy = true }
ns.Verify:Add("near by")
check("target's spelling", ns.Bounty:On("near by")[1].n, "Near By")
check("target details", said("Watching for Near By: Level 30 Human Rogue (just you)."), true)
units.target = nil

-- suggestions while typing: enemies seen this session, not ones already alerting
units.nameplate5 = { name = "Zed Alpha", class = "ROGUE", level = 20, enemy = true }
units.nameplate6 = { name = "Zara Beta", enemy = true }
now = now + 5
Track:OnPlateAdded("nameplate5")
now = now + 5
Track:OnPlateAdded("nameplate6")
local sg = ns.Verify:Suggest("", "", 6)
check("latest enemy first", sg[1].name, "Zara Beta")
check("alerting players are not offered", (function() for _, x in ipairs(sg) do if x.name == "Jane Doe" then return true end end return false end)(), false)
sg = ns.Verify:Suggest("ze", "")
check("first name prefix", #sg == 1 and sg[1].name, "Zed Alpha")
sg = ns.Verify:Suggest("bet", "")
check("one box also matches the last name", #sg == 1 and sg[1].name, "Zara Beta")
sg = ns.Verify:Suggest("z", "al")
check("first and last", #sg == 1 and sg[1].name, "Zed Alpha")
check("no match", #ns.Verify:Suggest("qq", ""), 0)
units.nameplate5, units.nameplate6 = nil, nil
now = now + 500
Track:Tick() -- long out of sight, still known this session
printed = {}
ns.Verify:Add("zed alpha")
check("a suggestion seen a while ago keeps the game's spelling", ns.Bounty:On("zed alpha")[1].n .. " " .. tostring(said("Level 20 Rogue")), "Zed Alpha true")

-- history: everything is kept, filters, columns over time, deleting an entry
local H = ns.History
local hist = Data.db.history
local before = #hist
check("history has every event", before >= 4, true)
check("newest first", Data:History()[1].t >= Data:History()[before].t, true)
check("search by player", #Data:History({ text = "gank" }) > 0 and Data:History({ text = "gank" })[1].n, "Gank Er")
check("search by zone", #Data:History({ text = "stranglethorn" }), before)
check("kills only", (function() for _, ev in ipairs(Data:History({ kind = "k" })) do if ev.k ~= "k" then return false end end return true end)(), true)
-- a known set: 2 kills today, 1 death 3 days ago, 1 kill 40 days ago
local T = 1700000000
Data.db.history = {
    { t = T - 40 * 86400, k = "k", n = "Old Timer", z = "Ashenvale" },
    { t = T - 3 * 86400, k = "d", n = "Mean One", z = "Hillsbrad" },
    { t = T - 3 * 86400, k = "d", n = "Mean Two", z = "Hillsbrad" }, -- the same death, two killers
    { t = T - 600, k = "k", n = "Mean One", z = "Hillsbrad" },
    { t = T - 300, k = "k", n = "Mean Two", z = "Hillsbrad" },
}
H.Set("7d", "all")
local l, cols = H.Compute(T)
check("7 days: columns", #cols, 7)
check("7 days: list", #l, 4)
check("today's kills", cols[7].kills, 2)
check("a shared death counts once", cols[4].deaths + cols[3].deaths + cols[5].deaths, 1)
H.Set("7d", "d")
check("deaths only list", #H.Compute(T), 2)
H.Set("30d", "all", "mean one")
l, cols = H.Compute(T)
check("search narrows the list", #l, 2)
check("and the chart", cols[30].kills, 1)
H.Set("all", "all")
l, cols = H.Compute(T)
check("all time reaches the first event", #l, 5)
check("all time stays within 30 columns", #cols <= 30, true)
local total = 0
for _, c in ipairs(cols) do total = total + c.kills end
check("all time counts every kill", total, 3)
H.Set("7d", "all", "", { from = cols[#cols].from, to = cols[#cols].to })
check("a clicked column narrows the list", #H.Compute(T), 2)
-- the totals line: what the totals are for, and the most in one column
do
    H.Set("7d", "all")
    local _, c7 = H.Compute(T)
    local sum = H.Summary(c7, "7d", 0)
    check("totals: for the range", sum.period .. " " .. sum.kills .. "/" .. sum.deaths, "Past 7 days 2/1")
    check("totals: the most in a day", sum.unit .. " " .. sum.most.kills .. "/" .. sum.most.deaths, "a day 2/1")
    sum = H.Summary(c7, "7d", 0, { from = c7[7].from, to = c7[7].to })
    check("totals: a clicked column's own", sum.kills .. "/" .. sum.deaths, "2/0")
    check("totals: named by its day", sum.period, date("%a %b %d", c7[7].from))
    check("totals: the scale is still the whole chart's", sum.most.deaths, 1)
    check("totals: earlier, by its dates", H.Summary(c7, "7d", 1).period, date("%b %d, %Y", c7[1].from) .. " - " .. date("%b %d, %Y", c7[7].to - 1))
    check("totals: a year", H.Summary(c7, "1y", 0).period, "Past year")
    check("totals: all time", H.Summary(c7, "all", 0).period, "All time")
    H.Set("12w", "all")
    local _, c12 = H.Compute(T)
    check("totals: weekly columns", H.Summary(c12, "12w", 0).unit, "a week")
    check("totals: none", H.Summary({}, "30d", 0).kills, 0)
end
-- weeks: Monday to Sunday, 12 at a time, back to the first kill
Data.db.history = {
    { t = T - 200 * 86400, k = "k", n = "First Ever", z = "Duskwood" },
    { t = T - 100 * 86400, k = "k", n = "Long Ago", z = "Ashenvale" },
    { t = T - 100 * 86400 + 60, k = "d", n = "Long Ago", z = "Ashenvale" },
    { t = T - 600, k = "k", n = "Mean One", z = "Hillsbrad" },
}
H.Set("12w", "all")
l, cols = H.Compute(T)
check("weeks: 12 columns of a week", #cols .. " " .. (cols[1].to - cols[1].from) / 86400, "12 7")
check("weeks: each starts on a Monday, at midnight (also across a clock change)", (function()
    for _, c in ipairs(cols) do
        local d = date("*t", c.from)
        if d.wday ~= 2 or d.hour ~= 0 or d.min ~= 0 then return date("%c", c.from) end
    end
    return true
end)(), true)
check("weeks: each ends where the next starts", (function()
    for i = 2, #cols do if cols[i].from ~= cols[i - 1].to then return i end end
    return true
end)(), true)
check("weeks: the last is this week", cols[12].from <= T and T < cols[12].to, true)
check("weeks: this one has my kill", cols[12].kills .. " " .. #l, "1 1")
H.Set("12w", "all", "", nil, 1)
l, cols = H.Compute(T)
check("weeks: earlier, the 12 before", cols[12].to == H.Span("12w", T, nil, 0), true)
check("weeks: and only what happened then", #l .. " " .. (function() local k, d = 0, 0 for _, c in ipairs(cols) do k, d = k + c.kills, d + c.deaths end return k .. "/" .. d end)(), "2 1/1")
H.Set("12w", "all", "", nil, 2)
l, cols = H.Compute(T)
check("weeks: and further back", #l, 1)
-- all time over a few months: whole weeks
H.Set("all", "all")
l, cols = H.Compute(T)
check("all time: whole weeks, from a Monday midnight", (function()
    for _, c in ipairs(cols) do
        local d = date("*t", c.from)
        if d.wday ~= 2 or d.hour ~= 0 then return date("%c", c.from) end
    end
    return true
end)(), true)
check("all time: from the first kill", cols[1].from <= T - 200 * 86400 and #cols <= 30, true)
H.Set("30d", "all")
Data.db.history = hist
-- an older save without a history gets one from the players' logs
local saved = Data.db.history
Data.db.history = nil
Data:Init()
check("history rebuilt from logs", #Data.db.history > 0, true)
Data.db.history = saved
-- deleting an entry undoes it everywhere
local bs = Data:Get("By Stander")
local d0, k0 = Data.db.stats.deaths, Data.db.stats.kills
local ev = Data:History({ text = "by stander", kind = "d" })[1]
check("delete", Data:DeleteEvent(ev), true)
check("history shorter", #Data.db.history, before - 1)
check("player's count undone", bs.deaths, 0)
check("last death cleared", bs.lastDeath, nil)
check("lifetime deaths undone", Data.db.stats.deaths, d0 - 1)
check("kills untouched", Data.db.stats.kills, k0)
check("deleting twice does nothing", Data:DeleteEvent(ev), false)
-- kill announcements: the words, and world only
local B = ns.Brag
local function first() return 1 end
local function brag(e, streak, multi, isFirst) return B.Compose(e, { streak = streak, multi = multi, total = 10, first = isFirst, pick = first }) end
local h, line, score, big, voice = brag({ name = "Vic Tim", kills = 1, deaths = 0 }, 1, 1, true)
check("first kill", h .. "|" .. line .. "|" .. score, "FIRST BLOOD|Vic Tim has been introduced to the graveyard.|You 1 - 0 Vic Tim  \194\183  lifetime kill #10")
check("first kill is not a fanfare", big, false)
check("the first kill of a player has a voice line", voice, "first_blood")
check("whenever in the session it comes", select(5, brag({ name = "V", kills = 1, deaths = 0 }, 1, 1)), "first_blood")
check("a later kill of them has none", select(5, brag({ name = "V", kills = 4, deaths = 0 }, 1, 1, true)), nil)
h, line, _, big, voice = brag({ name = "Vic Tim", kills = 1, deaths = 3 }, 1)
check("revenge", h .. "|" .. line .. "|" .. tostring(big) .. "|" .. voice, "REVENGE|Vic Tim had that coming.|true|revenge")
check("score settled", (brag({ name = "V", kills = 3, deaths = 3 }, 1)), "SCORE SETTLED")
check("tables turned", (brag({ name = "V", kills = 4, deaths = 3 }, 1)), "TABLES TURNED")
check("hat trick", (brag({ name = "V", kills = 3, deaths = 0 }, 1)), "HAT TRICK")
h, _, _, _, voice = brag({ name = "V", kills = 4, deaths = 0 }, 5)
check("streak", h .. "|" .. voice, "RAMPAGE|rampage")
check("plain", (brag({ name = "V", kills = 4, deaths = 0 }, 2)), "KILL #4")
h, _, _, big, voice = brag({ name = "V", kills = 1, deaths = 2 }, 2, 2)
check("a double kill beats revenge", h .. "|" .. voice .. "|" .. tostring(big), "DOUBLE KILL|double_kill|true")
check("triple", (brag({ name = "V", kills = 1, deaths = 0 }, 3, 3)), "TRIPLE KILL")
check("six in a row quickly", (brag({ name = "V", kills = 1, deaths = 0 }, 6, 6)), "MASSACRE")
h, line, score = brag({ name = "V", kills = 12, deaths = 0 }, 2)
check("farmed lines and streak in the score", line .. "|" .. score, "V is basically a daily quest now.|You 12 - 0 V  \194\183  2 kills in a row  \194\183  lifetime kill #10")
for k = 1, 30 do for _, d in ipairs({ 0, 1, 5 }) do B.Compose({ name = "V", kills = k, deaths = d }, { streak = k }) end end -- every pool, random pick
local banner = frames.MarkedForDeathBanner
printed = {}
now = now + 30
Track.streak = 0
Track:Kill("World Kill", "honor")
check("world kill is announced", said("FIRST BLOOD"), true)
check("banner headline", banner.title.text, "FIRST BLOOD")
-- a dungeon is neither world nor battleground: just noted
function IsInInstance() return true, "party" end
printed = {}
Track:Kill("Dungeon Kill", "honor")
check("dungeon kill is only noted", said("You killed") and not said("FIRST BLOOD"), true)
IsInInstance = nil
-- multi kills: quick succession; the announcer's file is tried, the chime is the fallback
local played, chimes = {}, 0
function PlaySoundFile(path) played[#played + 1] = path; return path:find("double_kill.mp3", 1, true) ~= nil end
PlaySound = function() chimes = chimes + 1 end
Track.multiAt = nil
now = now + 30
Track:Kill("Multi One", "honor")
now = now + 5
Track:Kill("Multi Two", "honor")
check("two kills in 5 seconds", banner.title.text, "DOUBLE KILL")
check("its voice file is tried as ogg, then mp3, in the chosen announcer's folder", played[#played], "Interface\\AddOns\\MarkedForDeath\\Sounds\\jkerman\\double_kill.mp3")
local c0 = chimes
now = now + 5
Track:Kill("Multi Three", "honor")
check("three", banner.title.text, "TRIPLE KILL")
check("no file for it: the game's fanfare instead", chimes, c0 + 1)
now = now + 60
Track:Kill("Much Later", "honor")
check("too slow: not a multi kill", banner.title.text ~= "QUAD KILL", true)
-- /mfd test: each kind of announcement can be called up
for cmd, want in pairs({ ["test kill 4"] = "QUAD KILL", ["test kill 6"] = "MASSACRE", ["test streak 7"] = "UNSTOPPABLE", ["test streak"] = "KILLING SPREE", ["test first"] = "FIRST BLOOD" }) do
    SlashCmdList.MARKEDFORDEATH(cmd)
    check("/mfd " .. cmd, banner.title.text, want)
end
-- a line with several takes: one of those that are there, never one that is not
local takes = {}
PlaySoundFile = function(path)
    local take = path:match("triple_kill(_?%d?)%.mp3$")
    if take == "" or take == "_3" then takes[take] = (takes[take] or 0) + 1; return true end
    return false
end
c0 = chimes
for _ = 1, 60 do Alert:Kill({ name = "Takes", class = "MAGE", kills = 9, deaths = 0 }, { streak = 1, multi = 3 }) end
check("several takes of a line: each of them gets played", (takes[""] or 0) > 5 and (takes["_3"] or 0) > 5, true)
check("and it is never the fallback", chimes, c0)
PlaySoundFile = function() return false end
c0 = chimes
ns.Alert:BgKill({ name = "New Name", class = "MAGE", kills = 1, deaths = 0 }, { streak = 1, multi = 1 })
check("battlegrounds: a first kill of someone is not a moment", chimes, c0)
PlaySoundFile = nil
IsInInstance = nil

-- all-time kills from the game's statistics, for kills made before the addon
local L = ns.Life
check("no statistics on this client: nothing shown", (L:Totals()), nil)
local gameStats = { [588] = "1,250", [1487] = "4,421", [1490] = "--" }
function GetAchievementInfo(id)
    return id, ({ [588] = "Total Honorable Kills", [1487] = "Total Killing Blows", [1490] = "Battleground Killing Blows", [1488] = "Arena Killing Blows" })[id]
end
function GetStatistic(id) return gameStats[id] end
function GetRealmName() return "Realm" end
L:Read()
local hk, kb, nchars = L:Totals()
check("honorable kills read", hk, 1250)
check("not loaded yet stays unknown", kb, nil)
gameStats[1490], gameStats[1488] = "300", "10" -- mobs (1487) are never counted
units.player = { name = "Alt Char", guid = "Player-1-ALT" }
gameStats[588] = 50
L:Read()
hk, kb, nchars = L:Totals()
check("characters add up", hk .. "/" .. kb .. "/" .. nchars, "1300/310/2")
units.player = me
local stl = {}
for _, l in ipairs(Data:Stats()) do stl[l[1]] = l[2] end
check("the stats lead with the game's all-time honorable kills", stl["Honorable kills"], 1300)
check("what the addon recorded is the detail", stl["Recorded by the addon"]:match("^%d+ kills?, %d+ deaths? since %d+%-%d+%-%d+  %(game totals over 2 characters%)$") ~= nil, true)
-- the same tab for one kind of PvP
local sbg, swp = {}, {}
for _, l in ipairs(Data:Stats("b")) do sbg[l[1]] = l[2] end
for _, l in ipairs(Data:Stats("w")) do swp[l[1]] = l[2] end
check("battlegrounds: killing blows from the game", sbg["Killing blows"], 310)
check("world PvP: the kills the addon has when the game has no world count", swp["Honorable kills"], Data:Score("w").k)
check("total killing blows are the two together", stl["Killing blows"], swp["Killing blows"] + sbg["Killing blows"])
check("every view has the same lines", #Data:Stats("b"), #Data:Stats())
gameStats[1501] = "400"
local had = GetAchievementInfo
function GetAchievementInfo(id) if id == 1501 then return id, "Total deaths from other players" end return had(id) end
now = now + 61
units.player = { name = "Alt Char", guid = "Player-1-ALT" }
L:Read()
units.player = me
stl = {}
for _, l in ipairs(Data:Stats()) do stl[l[1]] = l[2] end
check("deaths are the game's count of deaths to players", stl["Deaths"], 400)
check("kills per death: world kills and battleground blows, per death", stl["Kills per death"], ("%.2f"):format((Data:Score("w").k + Data:Score("b").k) / 400))
for _, c in pairs(Data.db.stats.chars) do c.pd = nil end
gameStats[1501] = nil
GetAchievementInfo = had
-- honorable kills by where: the leaderboard's kills count those from before the addon
local names = { [381] = "World Honorable Kills", [382] = "Battleground Honorable Kills", [383] = "Arena Honorable Kills" }
function GetAchievementInfo(id) return id, names[id] end
gameStats = { [381] = "2,000", [382] = "9,000", [383] = "100" }
check("no count by place yet", L:Scoped("w"), nil)
L:Read()
check("a statistic that was missing is not looked for again at once", L:Scoped("w"), nil)
now = now + 61
L:Read()
check("world honorable kills", L:Scoped("w"), 2000)
check("battlegrounds and arenas together", L:Scoped("b"), 9100)
local allw = Data:Score("w")
check("board kills are the game's all-time count", allw.k, 2000)
check("the addon's own count is kept beside it", allw.rk < 2000 and allw.rk >= 0, true)
check("battleground kills are the game's killing blows there, not honorable kills", Data:Score("b").k, 310)
-- the kill number: the leaderboard's world Kills (crimes count as kills), saying which kind a kill was
do
    local h, st = Data.db.history, Data.db.stats
    local n0, wb0, ml = #h, st.wBefore, Data.myLevel
    local function score() return Data:Score("w").k end
    L:Read()
    local total, honorable, crimes = L:KillNumber()
    check("the same as the leaderboard's kills", total, score())
    check("no crimes yet: honorable is the leaderboard's kills", honorable, Data:Score("w").k - Data:Score("w").dk)
    check("world kills only, not battlegrounds too", honorable, 2000)
    h[#h + 1] = { t = time() + 6000, k = "k", n = "Fresh Kill", w = "w", v = "blow", l = 50, ml = 50 }
    Data.rev = Data.rev + 1
    local t2, h2, c2 = L:KillNumber()
    check("a kill before the game's count catches up is one more", t2, total + 1)
    check("and honorable", h2, honorable + 1)
    gameStats[381] = "2,001"
    L:Read()
    check("once the game has counted it, the same number", (L:KillNumber()), t2)
    check("and the leaderboard agrees", score(), t2)
    h[#h + 1] = { t = time() + 6001, k = "k", n = "Low Bie", w = "w", v = "blow", l = 12, ml = 50 }
    Data.rev = Data.rev + 1
    L:Read()
    local t3, h3, c3 = L:KillNumber()
    check("a crime adds one to the total", t3, t2 + 1)
    check("a crime is not an honorable kill", h3, h2)
    check("and is counted as a crime", c3, c2 + 1)
    check("still the leaderboard's kills", t3, score())
    check("a crime counts on the leaderboard though the game's count is higher (it leaves crimes out)", score(), t2 + 1)
    check("and in its crimes", Data:Score("w").dk, c3)
    local tiles = {}
    for _, l in ipairs(Data:Stats("w")) do tiles[l[1]] = l[2] end
    check("the Stats tab's honorable kills leave the crime out", tiles["Honorable kills"], 2001)
    check("and its crimes have it", tiles["Crimes"], Data:Score("w").dk)
    local _, _, line = B.Compose({ name = "Low", kills = 1, deaths = 0 }, { total = t3, honorable = h3, crimes = c3, crime = true, pick = first })
    check("the banner says it was a crime", line:match("lifetime kill #" .. t3 .. " %(crime #" .. c3 .. "%)$") ~= nil, true)
    _, _, line = B.Compose({ name = "Peer", kills = 1, deaths = 0 }, { total = t3, honorable = h3, crimes = c3, crime = false, pick = first })
    check("the banner says it was honorable", line:match("lifetime kill #" .. t3 .. " %(honorable #" .. h3 .. "%)$") ~= nil, true)
    Data.myLevel = 50
    Data:RecordKill("Grey Lowbie", { level = 12, class = "MAGE" }, "Duskwood", "blow")
    check("a recorded gray kill is a crime", Data.Dishonorable(Data.lastEvent), true)
    Data:DeleteEvent(Data.lastEvent); Data:Remove("Grey Lowbie")
    Data.myLevel = ml
    while #h > n0 do table.remove(h) end
    Data.rev = Data.rev + 1
    gameStats[381], st.wBefore = "2,000", wb0
    L:Read()
end
-- deaths to players seed the board too: world = all of them less battlegrounds and arenas
check("no death count yet: the addon's own deaths", select(2, L:Scoped("w")), nil)
-- only the total of deaths to players is known (no count for battlegrounds)
local names2 = { [1501] = "Total deaths from other players" }
local keepInfo = GetAchievementInfo
function GetAchievementInfo(id) if names2[id] then return id, names2[id] end return keepInfo(id) end
gameStats[1501] = "70"
now = now + 61
L:Read()
check("total deaths to players read", L:PlayerDeaths(), 70)
local _, recBg = (function() local d, seenT = 0, {} for _, ev in ipairs(Data.db.history) do if ev.k == "d" and ev.w == "b" and not seenT[ev.t] then seenT[ev.t] = true; d = d + 1 end end return nil, d end)()
check("world deaths: the total less recorded battleground deaths", Data:Score("w").d, 70 - recBg)
check("battleground deaths stay the recorded ones", Data:Score("b").d, recBg)
check("world kills per death is then all time", Data:Score("w").rk, Data:Score("w").k)
check("battleground kills per death goes by recorded kills", Data:Score("b").rk < Data:Score("b").k, true)
for _, c in pairs(Data.db.stats.chars) do c.pd = nil end
gameStats[1501] = nil
local recW = Data:Score("w")
check("kills per death then goes by recorded kills", recW.rk < recW.k, true)
function GetStatisticsCategoryList() return { 1 } end
function GetCategoryNumAchievements() return 4 end
function GetCategoryInfo(cat) if cat == 1 then return "Battlegrounds", 2 end return "Deaths", -1 end
local byIndex = { { 1501, "Total deaths from other players" }, { 9002, "Deaths in Arathi Basin" }, { 9003, "Deaths in Warsong Gulch" }, { 9004, "Deaths from Vanndar Stormpike" } }
local base = GetAchievementInfo
function GetAchievementInfo(a, i) if i then return byIndex[i][1], byIndex[i][2] end return base(a) end
gameStats[1501], gameStats[9002], gameStats[9003], gameStats[9004] = "1,500", "1,100", "50", "999"
now = now + 61
L:Read()
check("battleground deaths: each battleground's count added up, bosses left out", select(2, L:Scoped("b")), 1150)
check("world deaths are the rest", select(2, L:Scoped("w")), 350)
check("board deaths are the game's count", Data:Score("w").d, 350)
check("with both counted, kills per death is all time", Data:Score("w").rk, 2000)
check("battleground deaths on the board", Data:Score("b").d, 1150)
printed = {}
SlashCmdList.MARKEDFORDEATH("gamestats")
check("gamestats says what was found", said("Total deaths from other players: |cff6be67a1500|r"), true)
check("and the battleground deaths", said("Deaths in battlegrounds: |cff6be67a1150|r  (2 statistics added up)"), true)
check("the game's kill and death statistics are kept for looking up", #Data.db.gameStats, 4)
gameStats[9002], gameStats[9003] = "--", "--"
L:Read()
check("statistics not loaded: the last count is kept", select(2, L:Scoped("b")), 1150)
GetStatisticsCategoryList, GetCategoryNumAchievements, GetCategoryInfo = nil, nil, nil
names[381] = "World Killing Blows" -- another statistic under that id is not taken for it
for _, c in pairs(Data.db.stats.chars) do c.whk, c.bghk, c.arhk, c.pd, c.bgd = nil, nil, nil, nil, nil end
GetStatistic, GetAchievementInfo = nil, nil
check("without the game's count, the addon's own", Data:Score("w").k, Data:Score("w").rk)

-- battlegrounds: killing blows only, moments as toasts, quiet alerts, a recap
local M = ns.Match
local toast = frames.MarkedForDeathToast
units.nameplate1, units.nameplate1target = nil, nil -- the ganker from earlier leaves
Track:OnPlateRemoved("nameplate1")
function IsInInstance() return true, "pvp" end
M:Check()
check("a match is being tallied", M:Current() ~= nil, true)
Track.streak, Track.multi, Track.multiAt = 0, 0, nil
banner.title.text, toast.shown, printed = "", false, {}
now = now + 30
Track:Kill("Bg One", "honor")
check("honor kill in a BG: an assist", M:Current().assists, 1)
check("no banner, no toast, no chat", banner.title.text .. tostring(toast.shown) .. #printed, "false0")
check("no streak from assists", Track.streak, 0)
check("still logged", Data:Get("Bg One").kills, 1)
now = now + 1
Track:OnHostileDeath("You have slain Bg One!") -- the same kill, now known to be mine
check("upgraded to a killing blow", M:Current().blows .. "/" .. M:Current().assists, "1/0")
check("history says so", Data:History({ text = "bg one" })[1].v, "blow")
check("counted once", Data:Get("Bg One").kills, 1)
check("a single blow is not a moment", toast.shown, false)
units.nameplate9 = { name = "Bg Two", enemy = true }
Track:OnPlateAdded("nameplate9")
now = now + 4
Track:OnHostileDeath("You have slain Bg Two!")
check("two blows quickly: a toast", toast.shown and toast.text.text:find("DOUBLE KILL", 1, true) ~= nil, true)
check("not the banner", banner.title.text, "")
units.nameplate9 = nil
-- a marked player: once per match, as a toast
Data:Mark("Bg Villain")
units.nameplate9 = { name = "Bg Villain", enemy = true }
toast.text.text, printed = "", {}
now = now + 40
Track:OnPlateAdded("nameplate9")
check("marked player in a BG: toast", toast.text.text:find("MARKED", 1, true) ~= nil, true)
check("no banner or chat line", banner.title.text .. tostring(said("is nearby")), "false")
check("the button still appears", btn.lit, true)
units.nameplate9 = nil
Track:OnPlateRemoved("nameplate9")
now = now + 120
Track:Tick()
units.nameplate9 = { name = "Bg Villain", enemy = true }
toast.text.text = ""
Track:OnPlateAdded("nameplate9")
check("not announced again this match", toast.text.text, "")
-- deaths: two enemies on me, nobody blamed; one enemy, blamed
units.nameplate9target = me
units.nameplate10 = { name = "Bg Other", enemy = true }
units.nameplate10target = me
Track:OnPlateAdded("nameplate10")
local hn = #Data.db.history
Track:OnPlayerDead()
runTimers()
check("crowd death: nobody blamed", Data:Get("Bg Other"), nil)
check("but it is in the history", #Data.db.history == hn + 1 and Data.db.history[hn + 1].n, "(unknown)")
check("match deaths", M:Current().deaths, 1)
units.nameplate10, units.nameplate10target = nil, nil
Track:OnPlateRemoved("nameplate10")
now = now + 30
Track:Tick()
printed = {}
Track:OnPlayerDead()
runTimers()
check("one enemy on me: blamed", Data:Get("Bg Villain").deaths, 1)
check("quietly", said("killed you"), false)
units.nameplate9, units.nameplate9target = nil, nil
Track:OnPlateRemoved("nameplate9")
-- the recap, once, on leaving
local zone, l1, l2 = M.Describe(M:Current())
check("recap numbers", l1, "2 killing blows   0 assists   2 deaths")
check("recap names", l2, "best streak 2   best multi kill 2   most killed: Bg One (1)   killed you most: Bg Villain (1)")
IsInInstance = nil
printed = {}
M:Check()
check("recap shown on leaving", banner.title.text .. "|" .. tostring(said("2 killing blows")), "MATCH RECAP|true")
check("match over", M:Current(), nil)
check("nothing happened: no recap", M.Describe({ blows = 0, assists = 0, deaths = 0 }), nil)
-- the target button: a drag that never started must not stop (protected in combat)
local stops = 0
btn.StopMovingOrSizing = function() stops = stops + 1 end
btn.scripts.OnDragStop(btn)
check("drag stop without a drag does nothing", stops, 0)

-- matchups: by class, race and level difference; world by default
local keepM = Data.db.history
Data.db.history = {
    { t = 1, k = "k", n = "A", c = "MAGE", rc = "Gnome", l = 40, ml = 45, w = "w" },
    { t = 2, k = "k", n = "B", c = "MAGE", rc = "Human", l = 47, ml = 45, w = "w" },
    { t = 3, k = "d", n = "C", c = "ROGUE", rc = "Orc", l = 52, ml = 45, w = "w" },
    { t = 4, k = "d", n = "C", c = "ROGUE", rc = "Orc", l = 52, ml = 45, w = "w" },
    { t = 5, k = "k", n = "C", c = "ROGUE", rc = "Orc", l = 52, ml = 45, w = "w" },
    { t = 6, k = "d", n = "D", c = "MAGE", rc = "Gnome", l = 45, ml = 45, w = "w" },
    { t = 7, k = "k", n = "E", c = "PRIEST", l = 60, ml = 60, w = "b" },
    { t = 8, k = "d", n = "(unknown)", ml = 45, w = "w" },
    { t = 9, k = "k", n = "F", ml = 45 }, -- an old entry: no class, no level, no place
}
local mu = Data:Matchups("w")
check("world entries only, unknown deaths left out", mu.total, 7)
check("best class", mu.best.key .. " " .. mu.best.k .. "-" .. mu.best.d, "MAGE 2-1")
check("worst class", mu.worst.key .. " " .. mu.worst.k .. "-" .. mu.worst.d, "ROGUE 1-2")
check("against higher levels", mu.level.above.k .. "-" .. mu.level.above.d, "2-2")
check("against lower levels", mu.level.below.k .. "-" .. mu.level.below.d, "1-0")
check("level brackets, highest first", mu.levels[1].label .. "|" .. mu.levels[2].label, "5 or more levels above you|1 to 4 levels above you")
check("unknown level has its own row", mu.levels[#mu.levels].label, "Level unknown")
check("races, most met first", mu.races[1].key .. " " .. mu.races[1].k .. "-" .. mu.races[1].d, "Orc 1-2")
check("battlegrounds apart", Data:Matchups("b").classes[1].key, "PRIEST")
do -- a death to several players at once is shared between them, not counted once each
    local h = Data.db.history
    h[#h + 1] = { t = 20, k = "d", n = "Lock One", c = "WARLOCK", rc = "Gnome", l = 45, ml = 45, w = "w" }
    h[#h + 1] = { t = 20, k = "d", n = "Lock Two", c = "WARLOCK", rc = "Human", l = 47, ml = 45, w = "w" }
    h[#h + 1] = { t = 30, k = "d", n = "Lock One", c = "WARLOCK", rc = "Gnome", l = 45, ml = 45, w = "w" }
    h[#h + 1] = { t = 30, k = "d", n = "F", c = "HUNTER", rc = "Dwarf", l = 45, ml = 45, w = "w" }
    h[#h + 1] = { t = 30, k = "d", n = "G", c = "HUNTER", rc = "Dwarf", l = 45, ml = 45, w = "w" }
    local by = {}
    local m2 = Data:Matchups("w")
    for _, c in ipairs(m2.classes) do by[c.key] = c end
    check("two warlocks, one death: one warlock death", ns.Matchups.Num(by.WARLOCK.d - 1 / 3), "1")
    check("a death to three: a third each", ns.Matchups.Num(by.WARLOCK.d) .. " " .. ns.Matchups.Num(by.HUNTER.d), "1.3 0.7")
    local sum = 0
    for _, c in ipairs(m2.classes) do sum = sum + c.d end
    check("the deaths by class add up to the times I died", ns.Matchups.Num(sum), "5")
    check("whole numbers stay whole, halves show", ns.Matchups.Num(9) .. " " .. ns.Matchups.Num(1.5) .. " " .. ns.Matchups.Num(0), "9 1.5 0")
    for _ = 1, 5 do h[#h] = nil end
end
check("everything", Data:Matchups("all").total, 8)
check("nothing yet", Data:Matchups("i").total, 0)
-- old entries get my level and "world" once
Data.db.v = 1
Data.db.history = { { t = 1, k = "k", n = "Gank Er" } }
Data:Backfill(47)
check("backfill", Data.db.history[1].ml .. Data.db.history[1].w .. Data.db.v, "47w2")
Data.db.history = keepM
-- new entries carry them
units.player.level = 45
now = now + 30
Track:Kill("Stamp Ed", "honor")
local sev = Data.db.history[#Data.db.history]
check("new entries note my level and the place", tostring(sev.ml) .. sev.w, "45w")

-- tooltips of the movable frames open towards the middle of the screen
local function tp(x, y) local p, to, gap = U.TipPoints(x, y, 500, 400); return p .. ">" .. to .. " " .. gap end
check("bottom right corner: above, right edges together", tp(950, 40), "BOTTOMRIGHT>TOPRIGHT 4")
check("bottom left", tp(50, 40), "BOTTOMLEFT>TOPLEFT 4")
check("top right: below", tp(950, 760), "TOPRIGHT>BOTTOMRIGHT -4")
check("top left", tp(50, 760), "TOPLEFT>BOTTOMLEFT -4")
frames.MarkedForDeathTargetBadge.scripts.OnEnter(frames.MarkedForDeathTargetBadge) -- no position known: still fine

-- scanning: nameplates are polled by number, with or without their "added" event
for k in pairs(units) do if k:find("^nameplate") then units[k] = nil end end
Track:ClearPlates()
Data:Mark("Sneaky Pete")
units.nameplate17 = { name = "Sneaky Pete", enemy = true }
units.nameplate18 = { name = "Some Stranger", enemy = true }
units.nameplate19 = { name = "A Wolf", player = false }
printed = {}
now = now + 40
Track:Tick()
check("found without the event", said("Sneaky Pete|r is nearby"), true)
check("enemy players in sight", Track.inSight, 2)
function GetCVar(n) return n == "nameplateShowEnemies" and "1" or "45" end
local rep1 = table.concat(Track:Report(), "\n")
check("report counts", rep1:find("Nameplates in sight: 3 (2 players, 2 enemy players, 2 with a name I can read)", 1, true) ~= nil, true)
check("report names the marked", rep1:find("Sneaky Pete |cffff4040(marked)|r", 1, true) ~= nil, true)
check("report: works", rep1:find("Scanning works", 1, true) ~= nil, true)
issecretvalue = function(v) return v == "Some Stranger" end
check("report: hidden names are called out", table.concat(Track:Report(), "\n"):find("hiding enemy names", 1, true) ~= nil, true)
issecretvalue = nil
function GetCVar(n) return "0" end
check("report: nameplates off", table.concat(Track:Report(), "\n"):find("Enemy nameplates are off", 1, true) ~= nil, true)
GetCVar = nil
-- a group member's target is checked too
units.nameplate17, units.nameplate18, units.nameplate19 = nil, nil, nil
Data:Mark("Far Away")
units.party2target = { name = "Far Away", enemy = true }
function IsInGroup() return true end
printed = {}
now = now + 40
Track:Tick(); Track:Tick()
check("seen through a party member's target", said("Far Away|r is nearby"), true)
units.party2target, IsInGroup = nil, nil
check("compact: three lines, no scanner line", select("#", ns.Compact.Lines(time())), 3)

-- the size of the fight: a 1v3, with and without a friend
for k in pairs(units) do if k:find("^nameplate") then units[k] = nil end end
now = now + 60
Track:Tick()
for i, nm in ipairs({ "Trio One", "Trio Two", "Trio Three" }) do
    units["nameplate" .. i] = { name = nm, enemy = true }
    units["nameplate" .. i .. "target"] = me
end
units.nameplate4 = { name = "Just Watching", enemy = true } -- in sight, not in the fight
Track:Tick()
local al, fo = Track:Odds(now)
check("three on me", al .. "v" .. fo, "1v3")
printed = {}
Track:Kill("Trio One", "honor")
local oev = Data.db.history[#Data.db.history]
check("the kill notes the fight", Data.Odds(oev), "1v3")
check("and says so", said("outnumbered 1v3"), true)
units.party1 = { name = "My Friend" }
function UnitIsVisible(unit) return units[unit] ~= nil end
check("a group member close by counts", table.concat({ Track:Odds(now) }, "v", 1, 2), "2v3")
-- battle buddies: anyone on my side seen attacking the player I kill, in my group or not
function UnitClass() return "Mage", "MAGE" end
local trioTwo = { name = "Trio Two", enemy = true }
local keepCombat = UnitAffectingCombat
local fighting = {}
function UnitAffectingCombat(unit) if unit == "player" then return combat end return fighting[unit] or false end
units.party1target = trioTwo                     -- my group member is on them
fighting.party1 = true
units.nameplate5 = { name = "A Stranger" }       -- so is a passer-by, not in my group
units.nameplate5target = trioTwo
fighting.nameplate5 = true
units.nameplate6 = { name = "On Looker" }        -- looking at them, not fighting
units.nameplate6target = trioTwo
units.focus = { name = "Else Where" }            -- fighting somebody else
units.focustarget = { name = "Other Enemy", enemy = true }
fighting.focus = true
function IsInGroup() return true end
Track.odd = false
Track:Tick()
check("the stranger makes it a bigger side", table.concat({ Track:Odds(now, { "trio two" }) }, "v", 1, 2), "3v3")
printed = {}
Track:Kill("Trio Two", "honor")
local bev = Data.db.history[#Data.db.history]
check("the kill notes who attacked them: group or not", table.concat(bev.b, ", "), "A Stranger, My Friend")
check("and says so", said("with A Stranger, My Friend"), true)
check("a stranger is a buddy too", Data:Buddies("w")[1].name, "A Stranger")
units.nameplate5, units.nameplate5target, units.nameplate6, units.nameplate6target = nil, nil, nil, nil
units.focus, units.focustarget, units.party1target, IsInGroup = nil, nil, nil, nil
UnitAffectingCombat = keepCombat
check("a quarter minute on they are no longer in the fight", #select(3, Track:Odds(now + 16, { "trio two" })), 0)
check("buddies ranked", Data:Buddies("w")[2].name .. " " .. Data:Buddies("w")[2].kills .. " " .. Data:Buddies("w")[2].class, "My Friend 1 MAGE")
check("none in battlegrounds", #Data:Buddies("b"), 0)
local bst = {}
for _, l in ipairs(Data:Stats()) do bst[l[1]] = l[2] end
check("in the stats", bst["Battle buddies"], "A Stranger (1), My Friend (1)")
Data:DeleteEvent(bev)
UnitClass = nil
units.party1, UnitIsVisible = nil, nil
units.nameplate1 = nil
C_DeathRecap = { GetRecapEvents = function() return { { sourceName = "Trio Two" }, { sourceName = "Trio Three" } } end }
now = now + 5
printed = {}
Track:OnPlayerDead()
runTimers()
C_DeathRecap = nil
oev = Data.db.history[#Data.db.history]
check("the death notes it too (the one I killed still counts)", oev.k .. Data.Odds(oev), "d1v3")
check("death message says so", said("a 1v3"), true)
local om = Data:Matchups("w").odds
check("matchups by odds: outnumbered 1 - 1 (a shared death once)", om[1].label .. " " .. om[1].k .. "-" .. om[1].d, "Outnumbered 1-1")
for k in pairs(units) do if k:find("^nameplate") then units[k] = nil end end
now = now + 60
Track:Tick()
check("a later, quiet moment is a 1v1", table.concat({ Track:Odds(now) }, "v", 1, 2), "1v1")

-- groups: players who killed me together, players I killed in one fight
local keepG, keepP = Data.db.history, Data.db.players
Data.db.players = {}
Data.db.history = {}
local function note(t, kind, ...)
    for n, name in ipairs({ ... }) do
        local pe = Data.db.players[name:lower()] or { name = name, deaths = 0, kills = 0, log = {}, added = 1, verified = 1 }
        Data.db.players[name:lower()] = pe
        local at = kind == "k" and t + n or t -- kills in a fight are seconds apart
        if kind == "d" then pe.deaths, pe.lastDeath = pe.deaths + 1, at else pe.kills, pe.lastKill = pe.kills + 1, at end
        Data.db.history[#Data.db.history + 1] = { t = at, k = kind, n = name, z = "Zone" .. t }
    end
    Data.rev = Data.rev + 1
end
note(100, "d", "Ann", "Bob")
note(200, "d", "Bob", "Ann")          -- the same pair again
note(300, "d", "Ann", "Bob", "Cat")   -- Ann and Bob in a second group
note(400, "d", "Dan")                 -- alone
note(500, "d", "Ann")                 -- Ann alone as well
note(600, "k", "Dan", "Cat")          -- two kills in one fight
note(700, "k", "Dan")                 -- and one on his own, later
local G = Data:Groups()
check("two groups killed me", #G.d, 2)
check("latest first", table.concat(G.d[1].names, ","), "Ann,Bob,Cat")
check("the pair: twice together, whatever the order", G.d[2].count .. " " .. G.d[2].last .. " " .. G.d[2].zone, "2 200 Zone200")
check("one group I killed", #G.k == 1 and table.concat(G.k[1].names, ","), "Cat,Dan")
check("a death knows who it was with", table.concat(G.with[Data.db.history[5]], ","), "Bob,Cat")
check("a solo death is with nobody", G.with[Data.db.history[9]], nil)
check("a player's groups", #Data:GroupsOf("ann", "d") .. "/" .. #Data:GroupsOf("Dan", "d") .. "/" .. #Data:GroupsOf("Dan", "k"), "2/0/1")
local function shape(l)
    local t = {}
    for _, it in ipairs(l) do t[#t + 1] = it.gang and ("[" .. it.name .. "]") or (it.member and ("." .. it.entry.name) or it.name) end
    return table.concat(t, " ")
end
Data.db.players.eve = { name = "Eve", deaths = 0, kills = 0, log = {}, added = 50, alert = true, verified = 1 } -- by hand
local wg = ns.UI.WithGroups(Data:List("marked"), "marked")
check("who killed me: groups and those who did it alone, by time (Bob and Cat only in groups)",
    shape(wg), "Ann Dan [Ann, Bob, Cat] [Ann, Bob] Eve")
check("my kills: the same", shape(ns.UI.WithGroups(Data:List("kills"), "kills")), "Dan [Cat, Dan]")
ns.UI.Open(G.d[1], true)
check("an opened group shows its players under it", shape(ns.UI.Expand(wg)), "Ann Dan [Ann, Bob, Cat] .Ann .Bob .Cat [Ann, Bob] Eve")
ns.UI.ClickSort("deaths", false)
check("columns sort groups and individuals alike, members stay under their group",
    shape(ns.UI.Expand(ns.UI.SortList(ns.UI.WithGroups(Data:List("marked"), "marked"), "marked"))),
    "Ann [Ann, Bob] Dan [Ann, Bob, Cat] .Ann .Bob .Cat Eve")
ns.UI.Open(G.d[1], nil)
Data.db.players.eve = nil
ns.UI.ClickSort("deaths", false); ns.UI.ClickSort("deaths", false)
-- drilling into a group, and back
ns.UI:ShowHistory(nil, G.d[1])
H.Set("all", "all", "", nil)
ns.History:Search("", G.d[1])
local gl = H.Compute(time())
check("group history: just its deaths", #gl .. " " .. gl[1].n, "3 Cat")
ns.History:ShowAll()
check("back to everything", select(4, H.Get()), nil)
-- the history list folds a group death / a fight with several kills into one row
H.Set("all", "all", "", nil)
local function hshape(rows)
    local t = {}
    for _, r in ipairs(rows) do t[#t + 1] = r.inst and ("[" .. r.inst.kind .. #r.evs .. "]") or ((r.inside and "." or "") .. r.ev.n) end
    return table.concat(t, " ")
end
local hl = H.Compute(time())
check("history rows: groups folded", hshape(H.Rows(hl)), "Dan [k2] Ann Dan [d3] [d2] [d2]")
H.Open(Data:Groups().inst[hl[2]], true)
check("an opened fight shows its kills", hshape(H.Rows(hl)), "Dan [k2] .Dan .Cat Ann Dan [d3] [d2] [d2]")
H.Open(Data:Groups().inst[hl[2]], nil)
H.Set("all", "all", "bob", nil)
local br = H.Rows(H.Compute(time()))
check("one player's history shows their groups whole", hshape(br), "[d3] [d2] [d2]")
check("with that player leading", br[1].evs[1].n .. " " .. br[1].main, "Bob 1")
H.Open(br[1].inst, true)
check("and opens to everyone in it", hshape(H.Rows(H.Compute(time()))), "[d3] .Bob .Ann .Cat [d2] [d2]")
H.Open(br[1].inst, nil)
H.Set("all", "all", "", nil)
ns.UI:Refresh()
frames.MarkedForDeathFrame:Hide()
Data.db.history, Data.db.players = keepG, keepP
Data.rev = Data.rev + 1

-- kills in one combat are one group however far apart; else within 30 seconds
do
    local keepH = Data.db.history
    Data.db.history = {
        { t = 1000, k = "k", n = "Uno", cb = 990 }, { t = 1200, k = "k", n = "Dos", cb = 990 },  -- one long combat
        { t = 1225, k = "k", n = "Tres", cb = 1220 },                                           -- new combat, 25s later
        { t = 1300, k = "k", n = "Solo" },                                                      -- much later
        { t = 1500, k = "k", n = "Old A" }, { t = 1520, k = "k", n = "Old B" },                 -- no combat noted
    }
    Data.rev = Data.rev + 1
    local gk = Data:Groups()
    check("kill groups", #gk.k, 2)
    check("same combat, then the time rule", table.concat(gk.k[2].names, ","), "Dos,Tres,Uno")
    check("killed alone", gk.solo.k.solo, true)
    Data.db.history = keepH
    Data.rev = Data.rev + 1
end
combat = true
Track:CombatStart()
units.nameplate30 = { name = "Combat Kill", enemy = true }
Track:Tick()
Track:Kill("Combat Kill", "blow")
check("a kill notes its combat", Data.db.history[#Data.db.history].cb, Track.combatId)
combat = false
units.nameplate30 = nil

-- the tag on my target when they are on the list
local badge = frames.MarkedForDeathTargetBadge
Data:Mark("Tag Ged")
Data:RecordDeath("Tag Ged", nil, "Zone", "target")
units.target = { name = "Tag Ged", enemy = true }
Alert:TargetChanged()
check("target on the list: tag shown", badge.shown, true)
check("tag text", badge.text.text, "|cffff4040MARKED|r   killed you 1x")
Data:SetAlert("Tag Ged", false)
Alert:TargetChanged()
check("muted but known: a plain tag", badge.text.text, "|cffaaaaaaOn your list|r   killed you 1x")
units.target = { name = "No Body Known", enemy = true }
Alert:TargetChanged()
check("stranger: no tag", badge.shown, false)
units.target = { name = "A Wolf", player = false }
Alert:TargetChanged()
check("creature: no tag", badge.shown, false)
units.target = nil
Alert:TargetChanged()
check("no target: no tag", badge.shown, false)

-- focusing one player and getting back to everything
H.Set("30d", "all")
ns.UI:ShowHistory("Gank Er")
local r1, s1 = H.Get()
check("focus: that player, all time", r1 .. "|" .. s1, "all|Gank Er")
local hp = frames.MarkedForDeathSearch
H:Refresh()
H:ShowAll()
r1, s1 = H.Get()
check("show all: search gone, the old range back", r1 .. "|" .. s1, "30d|")
check("search box emptied", hp.text, "")

-- the compact tracker: session and today from the history
local Cp = ns.Compact
local keepH, keepS = Data.db.history, Data.db.sessionStart
local T2 = time()
local day0 = os.time({ year = os.date("*t", T2).year, month = os.date("*t", T2).month, day = os.date("*t", T2).day, hour = 0 })
Data.db.history = {
    { t = day0 - 5000, k = "k", n = "Yester Day" },
    { t = day0 + 10, k = "k", n = "Early Bird" },
    { t = day0 + 20, k = "d", n = "Mean One" }, { t = day0 + 20, k = "d", n = "Mean Two" },
    { t = T2 - 90, k = "k", n = "Just Now" },
}
Data.db.sessionStart = T2 - 600
local ck, cd = Data:Since(day0)
check("today: kills and deaths, a shared death once", ck .. "/" .. cd, (T2 - 600 > day0 + 20) and "2/1" or "2/1")
Track.streak = 3
local c1, c2, c3 = Cp.Lines(T2)
check("session line has the streak", c1:find("streak 3", 1, true) ~= nil, true)
check("today line", c2:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), "Today   2 K   1 D")
check("latest event", c3:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), "Killed Just Now   1m ago")
Data.db.history, Data.db.sessionStart = keepH, keepS
-- a session survives a reload, not a long break
Data:Logout()
local s0 = Data.db.sessionStart
Data:Init()
check("reload keeps the session", Data.db.sessionStart, s0)
Data.db.lastLogout = time() - 3600
Data:Init()
check("an hour away starts a new one", Data.db.sessionStart, time())
SlashCmdList.MARKEDFORDEATH("compact")
check("compact shows", frames.MarkedForDeathCompact.shown and Data:Settings().compact, true)
frames.MarkedForDeathCompact.scripts.OnClick(frames.MarkedForDeathCompact, "RightButton")
check("right-click hides it", frames.MarkedForDeathCompact.shown or Data:Settings().compact, false)

-- the window and the slash command run
frames.MarkedForDeathFrame:Hide() -- opened above by ShowHistory
SlashCmdList.MARKEDFORDEATH("")
check("window opens", frames.MarkedForDeathFrame.shown, true)
ns.UI:ShowHistory("")
ns.Matchups:Refresh()
for _, c in ipairs({ "history", "history gank", "stats", "test", "test kill", "test kill 3", "test streak 7", "test first", "brag", "brag", "add Foo Bar", "remove Foo Bar", "sound", "sound", "help" }) do SlashCmdList.MARKEDFORDEATH(c) end
-- column sorting: one way, the other way, unsorted; shift adds tie breakers
local UIm = ns.UI
local function show(srt) local t = {} for _, x in ipairs(srt) do t[#t + 1] = x.key .. (x.desc and "-" or "+") end return table.concat(t, " ") end
UIm.ClickSort("zz", false); UIm.ClickSort("zz", false); UIm.ClickSort("zz", false) -- back to unsorted
check("numbers start high", show(UIm.ClickSort("deaths", false)), "deaths-")
check("second click reverses", show(UIm.ClickSort("deaths", false)), "deaths+")
check("third click clears", show(UIm.ClickSort("deaths", false)), "")
check("text starts A to Z", show(UIm.ClickSort("name", false)), "name+")
check("shift adds a column", show(UIm.ClickSort("level", true)), "name+ level-")
check("shift steps only that column", show(UIm.ClickSort("level", true)), "name+ level+")
check("shift third click drops only that column", show(UIm.ClickSort("level", true)), "name+")
check("plain click replaces everything", show(UIm.ClickSort("kills", false)), "kills-")
UIm.ClickSort("kills", false); UIm.ClickSort("kills", false)
local A = { name = "A", race = "Orc", level = 10, deaths = 1, kills = 0 }
local B = { name = "B", race = "Elf", level = 60, deaths = 1, kills = 0 }
local C = { name = "C", race = "Orc", level = 60, deaths = 5, kills = 0 }
local function names(l) local t = {} for _, x in ipairs(l) do t[#t + 1] = x.name end return table.concat(t) end
check("unsorted keeps the order", names(UIm.SortList({ B, A, C })), "BAC")
UIm.ClickSort("race", false); UIm.ClickSort("level", true)
check("race A-Z, then level high first", names(UIm.SortList({ A, B, C })), "BCA")
UIm.ClickSort("deaths", false)
check("ties keep the list order", names(UIm.SortList({ B, A, C })), "CBA")
UIm.ClickSort("deaths", false); UIm.ClickSort("deaths", false)

-- one search box for every list; on the player lists it matches names, groups by any member
local rowsF = { { name = "Ann One" }, { name = "Bob Two" }, { gang = {}, name = "Cid Three, Ann Four" } }
check("list search: by name, groups by a member", #UIm.Filtered(rowsF, "ANN"), 2)
check("list search: nothing typed, everything", #UIm.Filtered(rowsF, "  "), 3)
check("list search: no match", #UIm.Filtered(rowsF, "zed"), 0)

-- the add box: one field; focus lists recent enemies; Tab fills in; a click or Enter adds
local ab = frames.MarkedForDeathAddBox
ns.UI:ShowWatch() -- the box adds on the Watching view
units.nameplate7 = { name = "Rex Omega", class = "ROGUE", enemy = true }
Track:OnPlateAdded("nameplate7")
ab.text = "Some Body"
ab.scripts.OnTextChanged(ab, true)
ab.scripts.OnEnterPressed(ab)
check("a typed name is watched", ns.Bounty:Wanted("some body") ~= nil, true)
check("box cleared", ab.text, "")
ab.scripts.OnEditFocusGained(ab)
ab.text = "re"
ab.scripts.OnTextChanged(ab, true)
ab.scripts.OnTabPressed(ab)
check("tab fills in the suggestion", ab.text, "Rex Omega")
ab.scripts.OnEnterPressed(ab)
check("suggested player watched, as the game spells them", ns.Bounty:On("rex omega")[1].n, "Rex Omega")
units.nameplate8 = { name = "Zara Beta", enemy = true }
Track:OnPlateAdded("nameplate8")
local full = ns.Verify:Suggest("zara b", "")
check("a full name with a space still matches", #full == 1 and full[1].name, "Zara Beta")
units.nameplate8 = nil
-- suggestions expire: half an hour out of sight and a name is no longer offered
Track:OnPlateRemoved("nameplate8")
now = now + 60
Track:Tick()
check("still offered a minute later", #ns.Verify:Suggest("zara b", ""), 1)
now = now + 1800
Track:Tick()
check("gone after half an hour out of sight", #ns.Verify:Suggest("zara b", ""), 0)
units.nameplate8 = { name = "Zara Beta", enemy = true }
Track:Tick()
check("back when seen again", #ns.Verify:Suggest("zara b", ""), 1)
units.nameplate8 = nil

-- leaderboard: my numbers, apart for world PvP and battlegrounds
local Social = ns.Social
local function tally(scope)
    local k, kb, died, d = 0, 0, {}, 0
    for _, ev in ipairs(Data.db.history) do
        if (ev.w or "w") == scope then
            if ev.k == "k" then if scope == "w" or ev.v == "blow" then k = k + 1 end; if ev.v == "blow" then kb = kb + 1 end
            elseif not died[ev.t] then died[ev.t] = true; d = d + 1 end
        end
    end
    return k, d, kb
end
for _, c in pairs(Data.db.stats.chars) do c.pkb = nil end -- (the game's own counts were checked above)
Data.db.history[#Data.db.history + 1] = { t = time() + 4000, k = "k", n = "Bg Blow", w = "b", v = "blow" }
Data.db.history[#Data.db.history + 1] = { t = time() + 4001, k = "k", n = "Bg Assist", w = "b", v = "honor" }
local wk, wd, wkb = tally("w")
local bk, bd = tally("b")
local sw, sb = Data:Score("w"), Data:Score("b")
check("score: world kills", sw.k, wk)
check("score: world deaths, a shared death once", sw.d, wd)
check("score: world killing blows", sw.kb, wkb)
check("score: in battlegrounds only killing blows are kills", sb.k, bk)
check("score: so kills and killing blows are one number there", sb.kb, sb.k)
check("score: battleground deaths are apart", sb.d, bd)
check("score: there is something in both", wk > 0 and bk > 0, true)
check("score: a streak is at least one kill and at most all", sw.bs >= 1 and sw.bs <= sw.k, true)
check("score: different players killed", sw.u >= 1 and sw.u <= sw.k, true)
Data.db.history[#Data.db.history + 1] = { t = time() + 5000, k = "k", n = "Fresh Kill", w = "b", v = "blow" }
check("score follows the history", Data:Score("b").k, bk + 1)
check("score: the new blow counted", Data:Score("b").kb, sb.kb + 1)
table.remove(Data.db.history)
Data.db.history[#Data.db.history + 1] = { t = time() + 5001, k = "k", n = "Fresh Kill", w = "w", v = "blow" }
check("score: a world blow is counted by the addon", Data:Score("w").kb, sw.kb + 1)
table.remove(Data.db.history)

-- dishonorable kills: of players too low to give honor (gray)
check("gray at 60", Data.GrayLevel(60), 51)
check("gray at 50", Data.GrayLevel(50), 39)
check("gray at 30", Data.GrayLevel(30), 22)
check("gray at 5: nobody", Data.GrayLevel(5), 0)
check("a level 39 killed at 50 is dishonorable", Data.Dishonorable({ k = "k", l = 39, ml = 50 }), true)
check("a level 40 is not", Data.Dishonorable({ k = "k", l = 40, ml = 50 }), false)
check("a death never is", Data.Dishonorable({ k = "d", l = 10, ml = 50 }), false)
check("unknown levels are not counted", Data.Dishonorable({ k = "k", ml = 50 }), false)
local dkBefore = Data:Score("w").dk
Data.db.history[#Data.db.history + 1] = { t = time() + 5002, k = "k", n = "Low Bie", w = "w", v = "blow", l = 12, ml = 50 }
check("counted in my numbers", Data:Score("w").dk, dkBefore + 1)
local dst = {}
for _, l in ipairs(Data:Stats("w")) do dst[l[1]] = l[2] end
check("and on the stats", dst["Crimes"], dkBefore + 1)
table.remove(Data.db.history)

-- the message
local msg = Social.Encode({ name = "Ann Other", class = "ROGUE", level = 60, w = { k = 5, d = 2, kb = 3, bs = 4, o = 1, u = 5, rk = 4, dk = 2 }, b = { k = 40, d = 30, kb = 9, bs = 6, o = 0, u = 33, rk = 40, dk = 0 } }, true)
check("message", msg, "S1;n=Ann Other;c=ROGUE;l=60;w=5,2,3,4,1,5,4,2;b=40,30,9,6,0,33,40,0;q=1")
check("message fits an addon message", #msg <= 255, true)
local back = Social.Decode(msg)
check("decoded name", back.name, "Ann Other")
check("decoded world kills", back.w.k, 5)
check("decoded battleground killing blows", back.b.kb, 9)
check("decoded ask", back.ask, true)
check("decoded dishonorable kills", back.w.dk, 2)
check("junk is refused", Social.Decode("hello"), nil)
check("a short score is refused", Social.Decode("S1;n=X;w=1,2,3;b=1,2,3,4,5,6,7,8"), nil)
check("a negative number is refused", Social.Decode("S1;n=X;w=-1,2,3,4,5,6,7,8;b=1,2,3,4,5,6,7,8"), nil)
check("a huge number is refused", Social.Decode("S1;n=X;w=99999999,2,3,4,5,6,7,8;b=1,2,3,4,5,6,7,8"), nil)
check("text for a number is refused", Social.Decode("S1;n=X;w=a,2,3,4,5,6,7,8;b=1,2,3,4,5,6,7,8"), nil)
check("a newer version's extra numbers are passed over", Social.Decode("S1;n=X;w=1,2,3,4,5,6,7,8,9;b=1,2,3,4,5,6,7,8,9") ~= nil, true)
check("game codes in a name are refused", Social.Decode("S1;n=|cffff0000X|r;w=1,2,3,4,5,6,7,8;b=1,2,3,4,5,6,7,8"), nil)
check("a bad class is dropped, the rest kept", Social.Decode("S1;n=X;c=<b>;w=1,2,3,4,5,6,7,8;b=1,2,3,4,5,6,7,8").class, nil)

-- (out of the way first: what the checks above queued, the sightings of marked players)
for _ = 1, 50 do Social.Refill(); Social:Pump() end
-- sending: the guild, and friends who are on
local sent = {}
C_ChatInfo = {
    RegisterAddonMessagePrefix = function(p) sent.prefix = p end,
    SendAddonMessage = function(p, text, how, to) sent[#sent + 1] = { p = p, text = text, how = how, to = to } end,
}
local friendList = { { name = "Pal One", connected = true }, { name = "Pal Off", connected = false } }
C_FriendList = { GetNumFriends = function() return #friendList end, GetFriendInfoByIndex = function(i) return friendList[i] end }
function IsInGuild() return true end
function GetRealmName() return "Test Realm" end
me.guild, me.class, me.level = "Good Guys", "ROGUE", 60
Social:Init()
check("prefix registered", sent.prefix, "MFD")
local function pump() for _ = 1, 20 do Social.Refill(); Social:Pump() end end
Social:Broadcast(true)
check("one message per tick", (function() Social:Pump() return #sent end)(), 1)
pump()
check("guild and the friend who is on", #sent, 2)
check("to the guild", sent[1].how, "GUILD")
-- the game's limit: a burst, then about one a second; refused for speed: tried again
do
    local was, kept = #sent, now
    Social.Refill()
    for i = 1, 12 do Social.Queue("GUILD", nil, "T" .. i) end
    for _ = 1, 12 do Social:Pump() end
    check("send: no more than a burst at once", #sent - was, 8)
    now = now + 2
    for _ = 1, 12 do Social:Pump() end
    check("send: then about one a second", #sent - was, 10)
    -- refused for speed: back to the front, after a moment
    local send = C_ChatInfo.SendAddonMessage
    C_ChatInfo.SendAddonMessage = function() return 3 end
    now = now + 2
    Social:Pump()
    C_ChatInfo.SendAddonMessage = send
    Social:Pump()
    check("send: refused for speed, it waits", #sent - was, 10)
    now = now + 1.5
    Social:Pump()
    check("send: and is sent after", sent[#sent].text, "T11")
    -- the urgent first: a call for help, then an event's, then the rest
    Social.Refill()
    for _ = 1, 12 do Social:Pump() end
    Social.Queue("GUILD", nil, "plain")
    Social.Queue("GUILD", nil, "event", 1)
    Social.Queue("GUILD", nil, "help", true)
    Social.Queue("GUILD", nil, "event2", 1)
    was = #sent
    for _ = 1, 4 do Social:Pump() end
    check("send: the urgent first, in order within", sent[was + 1].text .. " " .. sent[was + 2].text .. " " .. sent[was + 3].text .. " " .. sent[was + 4].text, "help event event2 plain")
    now = kept
    Social.Refill()
end
check("whispered to the friend", sent[2].how .. " " .. sent[2].to, "WHISPER Pal One")
check("hello asks for theirs", sent[1].text:match(";q=1$") ~= nil, true)
check("my name is in it", sent[1].text:match("n=Me Myself;") ~= nil, true)
sent = {}
Social:Tick()
pump()
check("nothing new: nothing sent", #sent, 0)
Data.db.history[#Data.db.history + 1] = { t = time() + 6000, k = "k", n = "Board Kill", w = "w", v = "blow" }
Social:Tick()
pump()
check("a kill is passed on", #sent, 2)
check("without asking again", sent[1].text:match("q=1"), nil)
combat = true
Data.db.history[#Data.db.history + 1] = { t = time() + 6001, k = "k", n = "Board Kill", w = "w" }
sent = {}
Social:Tick()
pump()
check("not while in combat", #sent, 0)
combat = false

-- receiving
local function score(k, d) return ("%d,%d,1,2,0,%d,%d,3"):format(k, d, k, k) end
local function stat(name, wkills, bkills, ask) return "S1;n=" .. name .. ";c=MAGE;l=58;w=" .. score(wkills, 1) .. ";b=" .. score(bkills, 2) .. (ask and ";q=1" or "") end
sent = {}
Social:OnMessage("MFD", stat("Guild Mate", 900, 3, true), "GUILD", "Guild Mate-TestRealm")
pump()
local gm = Data.db.board["guild mate"]
check("guild member kept, realm dropped", gm and gm.name, "Guild Mate")
check("their world kills", gm.w.k, 900)
check("their battleground kills, apart", gm.b.k, 3)
check("came through my guild", gm.g, "Good Guys")
check("asked: answered on the guild channel", #sent == 1 and sent[1].how, "GUILD")
check("the answer does not ask back", sent[1].text:match("q=1"), nil)
Social:OnMessage("MFD", stat("Guild Two", 1, 700, true), "GUILD", "Guild Two-TestRealm")
pump()
check("a second hello soon after is not answered again", #sent, 1)
Social:OnMessage("MFD", stat("Me Myself", 5, 5), "GUILD", "Me Myself-TestRealm")
check("my own guild message is not kept", Data.db.board["me myself"], nil)
-- the game names me differently as a sender: still one row, under that name
local mineText = Social.Encode(Social:Mine())
check("my messages carry this session's mark", mineText:match(";i=%x%x%x%x%x%x") ~= nil, true)
Data.db.board["me myself the great"] = { name = "Me Myself The Great", w = Data:Score("w"), b = Data:Score("b"), t = time(), g = "Good Guys" }
Social:OnMessage("MFD", mineText, "GUILD", "Me Myself The Great-TestRealm")
check("my own message under another name is not kept", Data.db.board["me myself the great"], nil)
check("I go by the name the game sends me under", Social:Mine().name, "Me Myself The Great")
local mes = 0
for _, r in ipairs(Social:Board("all", "w")) do if r.name:match("^Me Myself") then mes = mes + 1 end end
check("one row for me", mes, 1)
Social:OnMessage("MFD", stat("Me Myself", 5, 5), "GUILD", "Me Myself-TestRealm")
check("my short name is still me", Data.db.board["me myself"], nil)
Data.db.myNames = {}
Social:OnMessage("MFD", stat("Some Stranger", 99999, 5), "WHISPER", "Some Stranger-TestRealm")
check("a whisper from a stranger is not kept", Data.db.board["some stranger"], nil)
Social:OnMessage("OTHER", stat("Pal One", 1, 1), "WHISPER", "Pal One-TestRealm")
check("another addon's message is not kept", Data.db.board["pal one"], nil)
sent = {}
Social:OnMessage("MFD", stat("Guild Mate", 50, 60, true), "WHISPER", "Pal One-TestRealm")
pump()
local pal = Data.db.board["pal one"]
check("a friend is kept under the name the game gives, not the one claimed", pal and pal.name, "Pal One")
check("the guild member's numbers were not overwritten", Data.db.board["guild mate"].w.k, 900)
check("friend asked: whispered back", #sent == 1 and sent[1].how .. " " .. sent[1].to, "WHISPER Pal One")
Social:OnMessage("MFD", "S1;n=Pal One;w=1", "WHISPER", "Pal One-TestRealm")
check("a broken message changes nothing", Data.db.board["pal one"].w.k, 50)

-- relays: the guild's numbers are passed along, so the board fills in for members never on together
local t0 = time()
local function relayMsg(name, kills, when) return "R1;n=" .. name .. ";c=MAGE;l=60;w=" .. score(kills, 1) .. ";b=" .. score(1, 1) .. ";t=" .. when end
Social:OnMessage("MFD", relayMsg("Off Line", 77, t0 - 3600), "GUILD", "Guild Mate-TestRealm")
local off = Data.db.board["off line"]
check("a guild member I never met arrives by relay", off and off.w.k, 77)
check("with the time the numbers were theirs", off.t, t0 - 3600)
check("and counts as my guild", off.g, "Good Guys")
Social:OnMessage("MFD", relayMsg("Off Line", 5, t0 - 7200), "GUILD", "Guild Two-TestRealm")
check("an older relay does not replace newer numbers", Data.db.board["off line"].w.k, 77)
Social:OnMessage("MFD", relayMsg("Off Line", 80, t0 - 60), "GUILD", "Guild Two-TestRealm")
check("a newer one does", Data.db.board["off line"].w.k, 80)
Social:OnMessage("MFD", relayMsg("Guild Mate", 1, t0 - 60), "GUILD", "Guild Two-TestRealm")
check("what a member sent themselves is not replaced by an older relay", Data.db.board["guild mate"].w.k, 900)
Social:OnMessage("MFD", relayMsg("Me Myself", 99999, t0), "GUILD", "Guild Two-TestRealm")
check("nobody relays me to myself", Data.db.board["me myself"], nil)
Social:OnMessage("MFD", relayMsg("From Tomorrow", 9, t0 + 86400), "GUILD", "Guild Two-TestRealm")
check("a relay dated in the future is refused", Data.db.board["from tomorrow"], nil)
Social:OnMessage("MFD", relayMsg("Whisper Relay", 9, t0), "WHISPER", "Pal One-TestRealm")
check("relays only count on the guild channel", Data.db.board["whisper relay"], nil)
-- just after login the game does not know my guild's name yet: what arrives then is still my guild's
me.guild = nil
Social:OnMessage("MFD", relayMsg("Early Bird", 12, t0 - 500), "GUILD", "Guild Mate-TestRealm")
Social:OnMessage("MFD", stat("Early Two", 3, 1), "GUILD", "Early Two-TestRealm")
me.guild = "Good Guys"
local function onBoard(name) for _, r in ipairs(Social:Board("g", "w")) do if r.name == name then return true end end return false end
check("a relay that came before the guild's name was known is on the guild board", onBoard("Early Bird"), true)
check("so are a member's own numbers", onBoard("Early Two"), true)
check("and both are filed under the guild", Data.db.board["early bird"].g .. " " .. Data.db.board["early two"].g, "Good Guys Good Guys")
-- one saved without a guild by an earlier version is mended by the next relay, new numbers or not
Data.db.board["early bird"].g = nil
Social:OnMessage("MFD", relayMsg("Early Bird", 12, t0 - 500), "GUILD", "Guild Mate-TestRealm")
check("a relay of the same numbers still files a guildless row under the guild", Data.db.board["early bird"].g, "Good Guys")
Data.db.board["early bird"], Data.db.board["early two"] = nil, nil
-- I log in: after those who are on have had their turn, I pass along what they did not
now = now + 120
pump()
now = now + 120
sent = {}
Social:Hello()
pump()
check("my hello: my numbers first, nothing passed along yet", (function() for _, m in ipairs(sent) do if m.text:find("^R1;") then return false end end return #sent > 0 end)(), true)
now = now + 5
Social:OnMessage("MFD", relayMsg("Guild Two", 3, Data.db.board["guild two"].t), "GUILD", "Guild Mate-TestRealm") -- one of them covers Guild Two, as new as mine
now = now + 15
sent = {}
pump()
local mine = {}
for _, m in ipairs(sent) do mine[#mine + 1] = m.text:match("^R1;n=([^;]+)") end
table.sort(mine)
check("then what I hold that nobody passed along", table.concat(mine, ", "), "Guild Mate, Off Line")
-- with no guild name yet at login, it waits until there is one
now = now + 120
me.guild = nil
sent = {}
Social:Hello()
now = now + 30
pump()
check("no guild name yet: nothing passed along", (function() for _, m in ipairs(sent) do if m.text:find("^R1;") then return false end end return true end)(), true)
me.guild = "Good Guys"
pump()
now = now + 30
sent = {}
pump()
check("once it has a name, it goes out", sent[1] and sent[1].text:find("^R1;") ~= nil, true)
-- a hello from a guild member: after a wait, I pass along what I hold
now = now + 120
pump() -- (a pass planned by the hellos above goes out here)
now = now + 120
sent = {}
Social:OnMessage("MFD", stat("New Comer", 1, 1, true), "GUILD", "New Comer-TestRealm")
pump()
check("first only my own numbers", #sent, 1)
Social:OnMessage("MFD", relayMsg("Off Line", 80, t0 - 60), "GUILD", "Guild Two-TestRealm") -- somebody else got there first
now = now + 11
sent = {}
pump()
local relayedNames = {}
for _, m in ipairs(sent) do relayedNames[#relayedNames + 1] = m.text:match("^R1;n=([^;]+)") end
table.sort(relayedNames)
check("then the guild members I hold, on the guild channel", sent[1] and sent[1].how, "GUILD")
check("not the newcomer, not one somebody else already passed along", table.concat(relayedNames, ", "), "Guild Mate, Guild Two")
check("a relay says when the numbers were theirs", sent[1].text:match(";t=%d+") ~= nil, true)
Social:OnMessage("MFD", sent[1].text, "GUILD", "Me Myself The Great-TestRealm")
check("my own relay coming back changes nothing", Data.db.board["guild mate"].w.k, 900)
Data.db.myNames = {}
sent = {}
Social:OnMessage("MFD", stat("New Comer", 1, 1, true), "GUILD", "New Comer-TestRealm")
now = now + 11
pump()
check("not again within a minute", #sent, 0)
now = now + 20
pump()
check("a hello within the half minute is answered once it is over", #sent == 1 and sent[1].how .. " " .. sent[1].text:sub(1, 3), "GUILD S1;")
now = now + 60
pump()
check("and only once", #sent, 1)
Data.db.board["off line"], Data.db.board["new comer"] = nil, nil

-- the board
local function order(rows) local o = {} for _, r in ipairs(rows) do o[#o + 1] = r.name end return table.concat(o, ", ") end
check("world PvP: most kills first, me among them", order(Social:Board("all", "w")), "Guild Mate, Pal One, Me Myself, Guild Two")
check("battlegrounds is another board", order(Social:Board("all", "b")):match("^Guild Two, Pal One") ~= nil, true)
check("guild only", order(Social:Board("g", "w")), "Guild Mate, Me Myself, Guild Two")
check("friends only", order(Social:Board("f", "w")), "Pal One, Me Myself")
check("by name", order(Social:Board("all", "w", "name")), "Guild Mate, Guild Two, Me Myself, Pal One")
check("turned round", order(Social:Board("all", "w", "k", true)), "Guild Two, Me Myself, Pal One, Guild Mate")
check("me is flagged", Social:Board("f", "w")[2].me, true)
me.guild = "Other Guild"
check("after changing guild the old guild's players are gone", order(Social:Board("g", "w")), "Me Myself")
me.guild = "Good Guys"
table.remove(friendList, 1)
check("a removed friend is gone", order(Social:Board("f", "w")), "Me Myself")
friendList[#friendList + 1] = { name = "Pal One", connected = true }
do
-- one name however the game writes it (on WoW Forever the realm reads as a surname:
-- "Phrazes-Fox" from the friends list, "Phrazes Fox" in chat)
check("same: hyphen and space", Social.Same("Phrazes-Fox"), Social.Same("Phrazes Fox"))
check("same: my realm left off", Social.Same("Guild Mate-TestRealm"), "guild mate")
check("same: another realm kept", Social.Same("Pal One-Elsewhere"), "pal one elsewhere")
friendList[#friendList] = { name = "Pal-One", connected = true }
check("a friend the friends list writes with a hyphen is still a friend", order(Social:Board("f", "w")), "Pal One, Me Myself")
sent = {}
Social:OnMessage("MFD", stat("Pal One", 51, 60), "WHISPER", "Pal One")
check("and their whispers are kept", Data.db.board["pal one"].w.k, 51)
Data.db.board["pal one"].w.k = 50
friendList[#friendList] = { name = "Pal One", connected = true }
-- the friends list or guild loading: the board is shown again, but only when who is on it changed
local rev0 = Social.rev
Social:ListsChanged()
local rev1 = Social.rev
Social:ListsChanged()
check("the lists changing redraws the board", rev1 > rev0, true)
check("the same lists again: nothing redrawn", Social.rev, rev1)
me.guild = "Other Guild"
Social:ListsChanged()
check("a new guild redraws", Social.rev > rev1, true)
me.guild = "Good Guys"
Social:ListsChanged()
end

-- everything together: world kills and battleground killing blows added up
local both = Social.Combined({ k = 5, d = 2, kb = 3, bs = 4, o = 1, u = 5, rk = 4 }, { k = 40, d = 30, kb = 40, bs = 6, o = 0, u = 33, rk = 40 })
check("combined kills", both.k, 45)
check("combined deaths", both.d, 32)
check("combined best streak is the better one", both.bs, 6)
check("combined kills for kills per death", both.rk, 44)
local allBoard = Social:Board("all", "all")
check("the combined board ranks by the sum", allBoard[1].all.k >= allBoard[2].all.k, true)
check("every row has the combined numbers", allBoard[#allBoard].all.k, allBoard[#allBoard].w.k + allBoard[#allBoard].b.k)

-- Battle.net friends
local bnSent = {}
function BNGetNumFriends() return 1 end
C_BattleNet = { GetFriendAccountInfo = function() return { gameAccountInfo = { isOnline = true, clientProgram = "WoW", gameAccountID = 77, characterName = "Bnet Buddy" } } end }
function BNSendGameData(id, p, text) bnSent[#bnSent + 1] = { id = id, text = text } end
Social:OnBNMessage("MFD", stat("Whoever", 7, 8, true), "WHISPER", 77)
pump()
check("battle.net friend kept under their character", Data.db.board["bnet buddy"] and Data.db.board["bnet buddy"].w.k, 7)
check("answered over battle.net", #bnSent == 1 and bnSent[1].id, 77)
Social:OnBNMessage("MFD", stat("Whoever", 7, 8), "WHISPER", 12345)
check("an unknown game account is not kept", Data.db.board["whoever"], nil)
check("battle.net friends are friends", order(Social:Board("f", "w")):match("Bnet Buddy") ~= nil, true)

-- the tab
SlashCmdList.MARKEDFORDEATH("board")
ns.Board:Refresh()
ns.Board.Sort("kd"); ns.Board:Refresh(); ns.Board.Sort("kd"); ns.Board:Refresh(); ns.Board:Scroll(-1)
-- searching narrows the list and keeps everyone's place
local full = ns.Board:List()
ns.Board:Search("PAL")
local hits, total = ns.Board:List()
check("search by name, any case", #hits == 1 and hits[1].name, "Pal One")
check("the count of players is still the whole board", total, #full)
local place
for i, r in ipairs(full) do if r.name == "Pal One" then place = i end end
check("a found player keeps their rank", hits[1].rank, place)
ns.Board:Search("mage")
check("search by class", #ns.Board:List() >= 2, true)
ns.Board:Search("zzzz")
check("no match", #ns.Board:List(), 0)
local sb = frames.MarkedForDeathSearch
sb.text = "guild"
sb.scripts.OnTextChanged(sb, true)
check("typing in the box searches", #ns.Board:List() >= 1 and ns.Board:List()[1].name:match("^Guild") ~= nil, true)
sb.scripts.OnEscapePressed(sb)
check("escape clears the search", #ns.Board:List(), #full)
-- into chat: a post of the top players, and one player's line by shift-click
local chat, typed = {}, nil
function SendChatMessage(text, kind, _, target) chat[#chat + 1] = { text = text, kind = kind, target = target } end
local chatBox = { GetAttribute = function(_, k) return ({ chatType = "GUILD" })[k] end, Insert = function(_, t) typed = t end }
DEFAULT_CHAT_FRAME = { editBox = chatBox }
ns.Board.Sort("k")
local post = ns.Board.Lines()
check("post heading", post[1], "Marked for Death - World PvP leaderboard (friends and guild), by kills:")
check("post: the leader first, with their crimes", post[2]:match("^#1 Guild Mate %- 900 kills, 1 death, K/D 900.00, 3 crimes$") ~= nil, true)
check("post: at most five players", #post <= 6, true)
check("post: every line fits a chat message", (function() for _, l in ipairs(post) do if #l > 255 then return false end end return true end)(), true)
local delays = {}
local keepAfter = C_Timer.After
C_Timer.After = function(d, f) delays[#delays + 1] = d; keepAfter(d, f) end
ns.Board:Post()
check("post: only the heading goes out at once", #chat, 1)
ns.Board:Post()
check("post: a second click while it is going out sends nothing", #chat, 1)
check("post: each later line a moment after the last", (function() for i = 2, #delays do if delays[i] <= delays[i - 1] then return false end end return #delays == #post - 1 and delays[1] > 0 end)(), true)
runTimers()
check("post: the lines arrive in order", (function() for i, l in ipairs(post) do if chat[i].text ~= l then return false end end return true end)(), true)
check("posted where the chat box talks", #chat == #post and chat[1].kind, "GUILD")
check("said so", said("Leaderboard posted to guild chat."), true)
ns.Board.Sort("bs")
check("ranked by another column: that number is in the line", ns.Board.Lines()[2]:match(", %d+ crimes?, best streak %d+$") ~= nil, true)
ns.Board.Sort("dk")
check("ranked by crimes: said once", select(2, ns.Board.Lines()[2]:gsub("crime", "")), 1)
ns.Board.Sort("k")
chatBox.GetAttribute = function(_, k) return ({ chatType = "WHISPER", tellTarget = "Pal One" })[k] end
chat = {}
ns.Board:Post()
runTimers()
check("a whisper goes to who the chat box is whispering", chat[1].kind .. " " .. chat[1].target, "WHISPER Pal One")
chatBox.GetAttribute = function(_, k) return ({ chatType = "SAY" })[k] end
chat = {}
ns.Board:Post()
check("say: every line with the click itself", #chat, #post)
runTimers()
C_Timer.After = keepAfter
chatBox.GetAttribute = function(_, k) return ({ chatType = "BN_WHISPER" })[k] end
chat, printed = {}, {}
ns.Board:Post()
check("nowhere to post: nothing sent, and told why", #chat == 0 and said("Pick where to talk"), true)
function ChatEdit_GetActiveWindow() return chatBox end
ns.Board.Link(ns.Board.Line(ns.Board:List()[1]))
check("a player's line goes into the chat box", typed, "Marked for Death, World PvP: #1 Guild Mate - 900 kills, 1 death, K/D 900.00, 3 crimes")
ChatEdit_GetActiveWindow, SendChatMessage, DEFAULT_CHAT_FRAME = nil, nil, nil
local cells = ns.Board.Cells({ name = "X", w = { k = 600, rk = 6, d = 4, kb = 1, bs = 2, o = 0, u = 3 } }, 2, "w")
check("cells: kills are the all-time count", cells.k, "600")
check("cells: kills per death", cells.kd, "1.50")
check("cells: level unknown", cells.level, "?")
check("cells: no deaths", ns.Board.Cells({ name = "X", w = { k = 6, d = 0, kb = 1, bs = 2, o = 0, u = 3 } }, 1, "w").kd, "flawless")
Data.db.history[#Data.db.history] = nil
Data.db.history[#Data.db.history] = nil

-- settings: the pane's boxes, and which sound each one silences
SlashCmdList.MARKEDFORDEATH("settings")
check("settings opens the window", frames.MarkedForDeathFrame.shown, true)
local St, set = ns.Settings, Data:Settings()
local heard, spoke = 0, 0
PlaySound = function() heard = heard + 1 end
PlaySoundFile = function() spoke = spoke + 1; return true end
local function sounds(fn) heard, spoke = 0, 0; fn(); return heard + spoke end
local victim = { name = "Quiet One", class = "MAGE", kills = 1, deaths = 0 }
St.Set("sound", true); St.Set("killSound", true)
check("alert sound on", sounds(function() Alert:Fire("Quiet One", "MAGE", "") end), 1)
check("kill sound on", sounds(function() Alert:Kill(victim, { streak = 1, multi = 2 }) end), 1)
St.Set("killSound", false)
check("kill sound off: a kill is silent", sounds(function() Alert:Kill(victim, { streak = 1, multi = 2 }) end), 0)
check("kill sound off: a battleground kill is silent", sounds(function() Alert:BgKill(victim, { streak = 1, multi = 2 }) end), 0)
check("kill sound off: the alert still sounds", sounds(function() Alert:Fire("Quiet One", "MAGE", "") end), 1)
St.Set("sound", false)
check("alert sound off: the alert is silent", sounds(function() Alert:Fire("Quiet One", "MAGE", "") end), 0)
St.Set("killSound", true)
check("alert sound off: a kill still sounds", sounds(function() Alert:Kill(victim, { streak = 1, multi = 2 }) end), 1)
SlashCmdList.MARKEDFORDEATH("sound") -- /mfd sound: everything, both ways
check("/mfd sound turns both on", tostring(set.sound) .. tostring(set.killSound), "truetrue")
SlashCmdList.MARKEDFORDEATH("sound")
check("/mfd sound turns both off", tostring(set.sound) .. tostring(set.killSound), "falsefalse")
check("then nothing makes a sound", sounds(function() Alert:Fire("Quiet One", "MAGE", ""); Alert:Kill(victim, { streak = 1, multi = 2 }) end), 0)
St.Set("compact", true)
check("the tracker box shows the tracker", frames.MarkedForDeathCompact.shown and set.compact, true)
St.Set("compact", false)
check("and hides it", frames.MarkedForDeathCompact.shown or set.compact, false)
-- the announcer: a button each, the files come from the chosen one's folder
St.Set("killSound", true)
local paths = {}
PlaySoundFile = function(path) paths[#paths + 1] = path; return true end
local function spoken(fn) -- the file asked for first, whichever take of the line it was
    paths = {}; fn()
    return ((paths[1] or "none"):gsub("^Interface\\AddOns\\MarkedForDeath\\", ""):gsub("_%d%.ogg$", ".ogg"))
end
check("the first announcer is the default", St.Voice(), "jkerman")
St.SetVoice("warlord")
check("another announcer: its folder", spoken(function() Alert:Kill(victim, { streak = 1, multi = 2 }) end), "Sounds\\warlord\\double_kill.ogg")
check("and its button is the lit one", St.Voice(), "warlord")
St.SetVoice("no such voice")
check("an announcer that does not exist is not chosen", St.Voice(), "warlord")
-- a voice installed as an addon of its own: offered only when it is filled in properly
do
check("with none installed there are just the three", #Alert.Packs(), 3)
MarkedForDeath_Voices = {
    { name = "Mine", folder = "Interface/AddOns/MarkedForDeath_Mine", files = { "double_kill.mp3", "double_kill_2.mp3", "rampage.ogg", "notes.txt", "headshot.mp3" } },
    { name = "", folder = "Interface\\AddOns\\X\\", files = { "double_kill.mp3" } },            -- no name
    { name = "Elsewhere", folder = "C:\\Sounds\\", files = { "double_kill.mp3" } },              -- not in an addon
    { name = "Empty", folder = "Interface\\AddOns\\X\\", files = { "headshot.mp3" } },           -- nothing the addon plays
    { name = "No Files", folder = "Interface\\AddOns\\X\\" },                                    -- no list
    { name = "Arena", folder = "Interface\\AddOns\\X\\", files = { "double_kill.mp3" } },        -- a name already taken
    "nonsense",
    { name = "Second", folder = "Interface\\AddOns\\Y\\", files = { "revenge.mp3" } },
    { name = "Third", folder = "Interface\\AddOns\\Z\\", files = { "revenge.mp3" } },
}
local names = {}
for _, p in ipairs(Alert.Packs()) do names[#names + 1] = p[2] end
check("the proper ones are offered after the three, the broken ones are not", table.concat(names, ", "), "Arena, Sauerbraten, Warlord, Mine, Second, Third")
for i = 1, 9 do MarkedForDeath_Voices[#MarkedForDeath_Voices + 1] = { name = "More " .. i, folder = "Interface\\AddOns\\M\\", files = { "revenge.mp3" } } end
check("several can be installed; no more are offered than fit the settings", #Alert.Packs(), 10)
St.SetVoice("custom:Mine")
check("an installed voice can be chosen", St.Voice(), "custom:Mine")
local take = spoken(function() Alert:Kill(victim, { streak = 1, multi = 2 }) end)
check("its files come from its own addon, by the names it gave", take == "Interface\\AddOns\\MarkedForDeath_Mine\\double_kill.mp3" or take == "Interface\\AddOns\\MarkedForDeath_Mine\\double_kill_2.mp3", true)
check("a line it has no file for is not asked for", spoken(function() Alert:Kill(victim, { streak = 1, multi = 3 }) end), "none")
MarkedForDeath_Voices = nil
check("the voice is taken out again: the default speaks", St.Voice(), "jkerman")
end
set.voicePack = "gone in a later version"
check("a saved announcer that is no longer there: the default speaks", spoken(function() Alert:Kill(victim, { streak = 1, multi = 2 }) end), "Sounds\\jkerman\\double_kill.ogg")
set.voicePack = nil
Data:Init()
check("the default announcer is saved for a new player", set.voicePack, "jkerman")
St.Set("killSound", false)
PlaySoundFile = function() spoke = spoke + 1; return true end
-- every line an announcer is given a file for is one the addon asks for
local wanted = {}
for _, key in ipairs(ns.Brag.VOICES) do wanted[key] = true end
for _, p in ipairs(Alert.PACKS) do
    do
        local dir = io.popen('ls "MarkedForDeath/Sounds/' .. p[1] .. '" 2>/dev/null')
        local files, odd = 0, {}
        for f in dir:lines() do
            files = files + 1
            local key = f:match("^(.-)_?%d?%.mp3$") or f:match("^(.-)_?%d?%.ogg$")
            if not wanted[key] then odd[#odd + 1] = f end
        end
        dir:close()
        check("the " .. p[1] .. " announcer has files, all of them lines the addon plays", files > 0 and table.concat(odd, ","), "")
    end
end
-- someone who had sound off before kill sounds were their own setting keeps both off
set.killSound = nil
Data:Init()
check("old sound off carries over to kill sounds", Data:Settings().killSound, false)
Data:Settings().sound, Data:Settings().killSound = nil, nil
Data:Init()
check("both on by default", tostring(Data:Settings().sound) .. tostring(Data:Settings().killSound), "truetrue")
PlaySound, PlaySoundFile = function() end, nil

-- Kill on Sight: in world PvP every enemy player I can attack counts as marked
do
    local set = Data:Settings()
    local keep = { units.nameplate1, units.nameplate2, units.nameplate3, units.nameplate4, units.target }
    for i = 1, 40 do units["nameplate" .. i] = nil end
    units.target = nil
    set.sound, set.chat = true, true
    local rang = 0
    PlaySound = function() rang = rang + 1 end
    local function title() return frames.MarkedForDeathBanner.title.text end
    now = now + 100
    units.nameplate1 = { name = "Total Stranger", class = "MAGE", className = "Mage", level = 41, race = "Troll", guild = "Red Team", enemy = true }
    printed = {}
    Track:Tick()
    check("kos off: a stranger does not alert", said("is nearby"), false)
    SlashCmdList.MARKEDFORDEATH("kos")
    check("/mfd kos turns it on", set.kos, true)
    check("and says so", said("Kill on Sight on"), true)
    printed = {}
    Track:Tick()
    check("kos on: the stranger alerts, with what the game shows of them", said("Total Stranger|r is nearby! Level 41 Troll"), true)
    check("their guild too", said("<Red Team>"), true)
    check("under its own title", title(), "KILL ON SIGHT")
    check("with the alert sound", rang, 1)
    check("nothing is added to the list", Data:Get("total stranger"), nil)
    check("the button names them", btn.text.text, "Total Stranger")
    check("and targets them, then the nearest enemy player",
        btn.attrs.macrotext:find("/targetexact Total Stranger\n", 1, true) ~= nil and btn.attrs.macrotext:find("\n/targetenemyplayer [noexists]\n/targetlasttarget [noexists]", 1, true) ~= nil, true)
    printed = {}
    units.nameplate2 = { name = "Second One", class = "ROGUE", enemy = true }
    Track:Tick()
    check("a second enemy right behind alerts", said("Second One|r is nearby"), true)
    check("without a second sound", rang, 1)
    check("no repeat while they stay", (function() printed = {}; Track:Tick(); return said("is nearby") end)(), false)
    units.nameplate3 = { name = "Dead One", class = "ROGUE", enemy = true, dead = true }
    units.nameplate4 = { name = "Safe One", class = "ROGUE", enemy = false }
    UnitIsEnemy = function(_, unit) return units[unit] and units[unit].name == "Safe One" end
    printed = {}
    Track:Tick()
    check("not the dead, nor those I cannot attack", said("is nearby"), false)
    UnitIsEnemy = nil
    units.nameplate3, units.nameplate4 = nil, nil
    function IsInInstance() return true, "pvp" end
    now = now + 100
    printed = {}
    Track:Tick()
    check("not in a battleground", said("is nearby"), false)
    IsInInstance = nil
    for i = 1, 4 do units["nameplate" .. i] = nil end
    now = now + 100
    Track:Tick()
    check("nobody in sight: the key still finds the nearest enemy player", btn.attrs["macro-" .. btn.attrs.steps]:find("/targetenemyplayer", 1, true) ~= nil, true)
    MarkedForDeath_ToggleKoS()
    check("the key binding turns it off", set.kos, false)
    ns.Compact:Show(true)
    local sw = frames.MarkedForDeathCompactKoS
    check("the tracker's switch says off", sw.label.text:find("off", 1, true) ~= nil, true)
    sw.scripts.OnClick(sw)
    check("a click on it turns Kill on Sight on", set.kos and sw.label.text:find("ON", 1, true) ~= nil, true)
    SlashCmdList.MARKEDFORDEATH("kos")
    check("/mfd kos moves the switch back", not set.kos and sw.label.text:find("off", 1, true) ~= nil, true)
    -- the leaderboard line under it: where I stand; a click opens the bars
    local lb, was, scWas = frames.MarkedForDeathCompactMeter, set.meter, set.meterScope
    local cf = frames.MarkedForDeathCompact
    set.meter = false
    ns.Compact:Refresh()
    check("the leaderboard line is there by default", cf.meter:IsShown() and lb.label.text:find("Leaderboard", 1, true) ~= nil, true)
    check("with no bars", cf.meter.bars[1]:IsShown(), false)
    check("and a plus to open them", lb.v:IsShown(), true)
    local closedH = cf:GetHeight()
    lb.scripts.OnClick(lb, "LeftButton")
    check("a click opens the bars", set.meter == true and cf.meter.bars[1]:IsShown(), true)
    check("the plus turns into a minus", lb.v:IsShown(), false)
    check("the tracker grows to hold them", cf:GetHeight() > closedH, true)
    lb.scripts.OnClick(lb, "LeftButton")
    check("another closes them", set.meter == false and not cf.meter.bars[1]:IsShown() and cf:GetHeight() == closedH, true)
    set.meterScope = "w"
    lb.scripts.OnClick(lb, "RightButton")
    check("a right-click shows the next view", set.meterScope == "b" and lb.label.text:find("BG killing blows", 1, true) ~= nil, true)
    SlashCmdList.MARKEDFORDEATH("meter")
    check("/mfd meter opens the bars too", set.meter == true and cf.meter.bars[1]:IsShown(), true)
    set.meter, set.meterScope = was, scWas
    ns.Compact:Show(false)
    Track:Tick()
    check("off: the macros are as before", (btn.attrs.macrotext or ""):find("targetenemyplayer", 1, true), nil)
    check("the builder: nobody at all is one press for the nearest", U.BuildCycle({}, {}, false, nil, true)[1], "/cleartarget\n/targetenemyplayer\n/targetlasttarget [noexists]")
    check("the builder: without it nothing", #U.BuildCycle({}, {}), 0)
    units.nameplate1, units.nameplate2, units.nameplate3, units.nameplate4, units.target = keep[1], keep[2], keep[3], keep[4], keep[5]
    PlaySound = function() end
end

-- chat posts and group talk (Announce)
do
    local An = ns.Announce
    local set = Data:Settings()
    check("guild on, party auto by default", tostring(set.guildPosts) .. " " .. tostring(set.partyPosts), "true auto")
    local lines = {}
    SendChatMessage = function(text, kind) lines[#lines + 1] = kind .. ": " .. text end
    local function pumpFor(sec) for _ = 1, sec * 2 do now = now + 0.5; An:Pump(); Social:Pump() end end
    check("party: a first kill", An.PartyLine({ name = "Vic Tim", kills = 1, deaths = 0 }, 1, 1), "[Marked for Death] Me Myself killed Vic Tim: FIRST BLOOD")
    check("party: a double kill in a streak", An.PartyLine({ name = "Vic Tim", kills = 4, deaths = 0 }, 3, 2), "[Marked for Death] Me Myself killed Vic Tim: DOUBLE KILL, 3 in a row")
    check("party: a plain kill", An.PartyLine({ name = "Vic Tim", kills = 4, deaths = 0 }, 1, 1), "[Marked for Death] Me Myself killed Vic Tim")
    check("guild: a penta kill", An.GuildLine(5), "[Marked for Death] Me Myself got a PENTA KILL")
    check("guild: more", An.GuildLine(7), "[Marked for Death] Me Myself got a MASSACRE: 7 kills")
    check("guild: nothing smaller", An.GuildLine(4), nil)

    -- a party of two: Pal Buddy, who does not run the addon (yet)
    local pal = { name = "Pal Buddy", guid = "Player-1-PAL1", enemy = false }
    units.party1 = pal
    function IsInGroup() return true end
    for i = 1, 40 do units["nameplate" .. i] = nil end
    for k = #sent, 1, -1 do sent[k] = nil end
    An:RosterChanged()
    pumpFor(1)
    local hello
    for _, m in ipairs(sent) do if m.how == "PARTY" then hello = m end end
    check("a hello to the party", hello and (hello.how .. " " .. hello.text), "PARTY G1;q=1;i=" .. An.MARK)
    -- the game sends my own messages back, under my "First Last" name
    KEEP_MINE = Data.db.myNames[me.guid] -- (a global: the file is at the most locals Lua allows)
    Data.db.myNames["Me Myself"] = "Me Myself Junior"
    An:OnMessage("MFD", "G1;q=1;i=" .. An.MARK, "PARTY", "Me Myself Junior-Test Realm")
    check("my own group message teaches the name I go by (a character in no guild learns it too)", Data.db.myNames[me.guid], "Me Myself Junior")
    An:OnMessage("MFD", "G1;i=" .. An.MARK, "PARTY", "Me Myself Junior")
    check("my own messages do not count as a groupmate with the addon", An.OthersHaveAddon(), false)
    An:OnMessage("MFD", "G1;i=000000", "PARTY", "Me Myself Junior")
    check("nor my name without the mark", An.OthersHaveAddon(), false)
    Data.db.myNames["Me Myself"], Data.db.myNames[me.guid], KEEP_MINE = nil, KEEP_MINE, nil
    check("Pal does not have the addon", An.OthersHaveAddon(), false)

    Track.streak, Track.multi, Track.multiAt = 0, 0, nil
    local function enemy(i, name) units["nameplate" .. i] = { name = name, class = "MAGE", enemy = true, guid = "Player-1-E" .. i }; Track:Tick() end
    local function slay(list, honorOnly)
        for i, n in ipairs(list) do
            enemy(i, n)
            if honorOnly then Track:OnHonor(n .. " dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
            else Track:OnHonor(n .. " dies, honorable kill Rank: Scout (Estimated Honor Points: 12)"); Track:OnHostileDeath("You have slain " .. n .. "!") end
            now = now + 1
        end
    end
    local function partyLines() local n = {} for _, l in ipairs(lines) do if l:find("^PARTY") then n[#n + 1] = l end end return n end
    slay({ "Foe One", "Foe Two" })
    pump()
    check("each kill told to the group", sent[#sent].text, "G1;k=Foe Two;i=" .. An.MARK)
    pumpFor(5)
    check("auto, nobody else has the addon: nothing in party chat", #partyLines(), 0)

    -- Pal gets the addon: now every kill of mine goes to party chat
    An:OnMessage("MFD", "G1", "PARTY", "Pal Buddy")
    check("Pal runs the addon", An.OthersHaveAddon(), true)
    for k = #sent, 1, -1 do sent[k] = nil end
    An:OnMessage("MFD", "G1;q=1", "PARTY", "Pal Buddy")
    pump()
    check("a hello is answered", sent[1] and sent[1].text, "G1;i=" .. An.MARK)
    lines = {}
    now = now + 60
    Track.streak, Track.multi, Track.multiAt = 0, 0, nil
    slay({ "Foe Three", "Foe Four", "Foe Five" })
    pumpFor(6)
    check("a line per kill, in order", table.concat(partyLines(), "\n"), table.concat({
        "PARTY: [Marked for Death] Me Myself killed Foe Three: FIRST BLOOD",
        "PARTY: [Marked for Death] Me Myself killed Foe Four: DOUBLE KILL, 2 in a row",
        "PARTY: [Marked for Death] Me Myself killed Foe Five: TRIPLE KILL, 3 in a row" }, "\n"))
    -- someone else's blow: not mine to post
    lines = {}
    now = now + 60
    slay({ "Foe Six", "Foe Seven" }, true)
    pumpFor(5)
    check("honor kills (not my blows) are not posted", #partyLines(), 0)
    -- the "you have slain" comes late: the line waits for it, and the one after
    -- (a groupmate's blow) does not hold it up
    lines = {}
    now = now + 60
    enemy(1, "Late Blow"); enemy(2, "Not Mine")
    Track:OnHonor("Late Blow dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    Track:OnHonor("Not Mine dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    pumpFor(3)
    check("a late blow: not posted before it is known", #partyLines(), 0)
    Track:OnHostileDeath("You have slain Late Blow!")
    pumpFor(1)
    check("then posted", #partyLines(), 1)
    pumpFor(10)
    check("the other one never was", #partyLines(), 1)
    -- Never
    set.partyPosts = "off"
    lines = {}
    now = now + 60
    slay({ "Foe Eight" })
    pumpFor(5)
    check("never: nothing", #partyLines(), 0)
    -- Always, also with nobody else running the addon
    set.partyPosts = "on"
    An:RosterChanged() -- (a new group: who has the addon is asked again)
    units.party1 = { name = "New Pal", guid = "Player-1-PAL2", enemy = false }
    An:RosterChanged()
    check("New Pal has not said so", An.OthersHaveAddon(), false)
    lines = {}
    now = now + 60
    slay({ "Foe Nine" })
    pumpFor(5)
    check("always: posted", #partyLines(), 1)
    -- names: the sender is "First Last"; the game may give the member as either
    set.partyPosts = "auto"
    units.party1 = { name = "Long Name", first = "Long", guid = "Player-1-L" }
    An:RosterChanged()
    An:OnMessage("MFD", "G1", "PARTY", "Long Name-Test Realm")
    check("found by the full name", An.OthersHaveAddon(), true)
    printed = {}
    SlashCmdList.MARKEDFORDEATH("scan")
    check("/mfd scan names who runs the addon", said("running the addon: Long Name."), true)
    check("and where kills go", said("Your kills are posted to party chat."), true)
    units.party1 = { name = "Short", guid = "Player-1-S" } -- only the first name, from every API
    An:RosterChanged()
    An:OnMessage("MFD", "G1", "PARTY", "Short Lastname")
    check("found by the first name", An.OthersHaveAddon(), true)
    units.party1 = { name = "Other One", guid = "Player-1-O" }
    An:RosterChanged()
    check("someone who left is forgotten", An.OthersHaveAddon(), false)
    -- no group talk in a battleground
    for k = #sent, 1, -1 do sent[k] = nil end
    function IsInInstance() return true, "pvp" end
    An:RosterChanged()
    pumpFor(6)
    check("no hello in a battleground", #sent, 0)
    IsInInstance = nil
    -- a raid where Raid Pal runs the addon: to raid chat
    set.partyPosts = "auto"
    units.party1 = nil
    units.raid1, units.raid2 = me, { name = "Raid Pal", guid = "Player-1-RAID", enemy = false }
    function IsInRaid() return true end
    An:RosterChanged()
    An:OnMessage("MFD", "G1", "RAID", "Raid Pal")
    lines = {}
    now = now + 60
    Track.streak, Track.multi, Track.multiAt = 0, 0, nil
    slay({ "Raid Foe" })
    pumpFor(5)
    check("a raid with the addon twice: to raid chat", lines[1], "RAID: [Marked for Death] Me Myself killed Raid Foe: FIRST BLOOD")
    -- not in a battleground
    function IsInInstance() return true, "pvp" end
    lines = {}
    now = now + 60
    slay({ "Bg Foe" })
    pumpFor(5)
    check("not in a battleground", #lines, 0)
    IsInInstance, IsInRaid, units.raid1, units.raid2 = nil, nil, nil, nil
    units.party1 = pal
    An:RosterChanged()
    An:OnMessage("MFD", "G1", "PARTY", "Pal Buddy")

    -- Pal's kill of someone I was fighting: mine too (no honor for a low level)
    for k = #sent, 1, -1 do sent[k] = nil end
    enemy(5, "Low Level")
    An:OnMessage("MFD", "G1;k=Low Level", "PARTY", "Pal Buddy")
    check("a groupmate's kill near me counts", Data:Get("Low Level") and Data:Get("Low Level").kills, 1)
    check("counted, not as my blow", Track.LastVia("low level"), "group")
    check("and not told back to the group", #sent, 0)
    An:OnMessage("MFD", "G1;k=Far Off", "PARTY", "Pal Buddy")
    check("someone I never saw does not count", Data:Get("Far Off"), nil)
    An:OnMessage("MFD", "G1;k=Low Level", "GUILD", "Guild Mate")
    check("only from the group channel", Data:Get("Low Level").kills, 1)
    -- the game's own PARTY_KILL with Pal as the killer
    now = now + 60
    enemy(6, "Gray One")
    Track:OnPartyKill("Player-1-PAL1", "Player-1-E6")
    check("PARTY_KILL by a groupmate on a player I was near counts", Data:Get("Gray One") and Data:Get("Gray One").kills, 1)
    now = now + 60
    Track:OnPartyKill("Player-1-STRANGER", "Player-1-E6")
    check("not by someone outside the group", Data:Get("Gray One").kills, 1)

    -- guild: one line, the number the multi kill ended at
    lines = {}
    now = now + 60
    Track.streak, Track.multi, Track.multiAt = 0, 0, nil
    local function guildLines() local n = {} for _, l in ipairs(lines) do if l:find("^GUILD") then n[#n + 1] = l end end return n end
    for i = 1, 7 do
        enemy(1 + i % 3, "Run Kill" .. i)
        Track:OnHostileDeath("You have slain Run Kill" .. i .. "!")
        now = now + 2
        An:Pump()
    end
    check("nothing to the guild while the kills chain", #guildLines(), 0)
    pumpFor(15)
    check("once they stop: the number it ended at", table.concat(guildLines(), "\n"), "GUILD: [Marked for Death] Me Myself got a MASSACRE: 7 kills")
    -- four is not enough
    lines = {}
    now = now + 60
    Track.multi, Track.multiAt = 0, nil
    for i = 1, 4 do
        enemy(1 + i % 3, "Four Kill" .. i)
        Track:OnHostileDeath("You have slain Four Kill" .. i .. "!")
        now = now + 2
    end
    pumpFor(15)
    check("a quad kill is not posted to the guild", #guildLines(), 0)
    set.guildPosts = false
    lines = {}
    now = now + 60
    Track.multi, Track.multiAt = 0, nil
    for i = 1, 5 do
        enemy(1 + i % 3, "Off Kill" .. i)
        Track:OnHostileDeath("You have slain Off Kill" .. i .. "!")
        now = now + 2
    end
    pumpFor(15)
    check("guild posts off: nothing", #guildLines(), 0)
    set.guildPosts = true
    printed = {}
    SlashCmdList.MARKEDFORDEATH("test posts")
    check("/mfd test posts shows the lines", said("guild: [Marked for Death]"), true)

    for i = 1, 40 do units["nameplate" .. i] = nil end
    units.party1, IsInGroup, SendChatMessage = nil, nil, nil
    An:RosterChanged()
    Track.streak, Track.multi, Track.multiAt = 0, 0, nil
end

-- bounties and kill on sight, shared with friends and guild members
;(function() -- (a function: the main chunk is out of local variables)
    local Bo, Social = ns.Bounty, ns.Social
    local DAY = 86400
    local myName = Social.MyName()
    local function msgs(head)
        local out = {}
        for _, m in ipairs(sent) do if m.text:sub(1, #head) == head then out[#out + 1] = m end end
        return out
    end
    local function wantedFrom(by, target, kind, extra)
        local t = time()
        return ("W1;n=%s;k=%s;by=%s;t=%d;e=%d;u=%d%s;i=other"):format(target, kind or "b", by, t, t + 7 * DAY, t, extra or "")
    end
    Data.db.wanted = {}
    sent = {}
    pump()
    sent = {}

    -- putting one up: mine, sent to the guild and to the friend who is on
    local w = Bo:Place("Bad Guy", "b", "50g; more|")
    check("a bounty is put up", w and w.k, "b")
    check("by me", w.by, myName)
    check("the reward is cleaned", w.r, "50g more")
    check("it lasts the setting's days", w.e - w.t, 7 * DAY)
    pump()
    local out = msgs("W1;")
    check("sent twice", #out, 2)
    check("to the guild", out[1].how, "GUILD")
    check("and whispered to the friend", out[2].how .. " " .. tostring(out[2].to), "WHISPER Pal One")
    check("the message carries my mark", out[1].text:find("i=" .. Social.MARK, 1, true) ~= nil, true)
    local back = Bo.Decode(out[1].text)
    check("it reads back", back and back.n .. "|" .. back.k .. "|" .. back.by .. "|" .. tostring(back.r), "Bad Guy|b|" .. myName .. "|50g more")
    check("my own echo is ignored", (function() Bo:OnMessage("MFD", out[1].text, "GUILD", "Me Myself Junior") return Bo:Count() end)(), 1)
    check("not on myself", select(2, Bo:Place(myName, "b")) ~= nil, true)
    check("a player's name is needed", (Bo:Place("  ", "b")), nil)
    check("one per player: a second replaces the first", (function() Bo:Place("Bad Guy", "b", "60g", 3) return Bo:Count() end)(), 1)
    check("with the new reward and days", Bo:On("bad guy")[1].r .. " " .. (Bo:On("bad guy")[1].e - time()), "60g " .. 3 * DAY)
    check("the setting's days can be changed", (function() Data:Settings().wantedDays = 14; local x = Bo:Place("Long Guy", "k"); Data:Settings().wantedDays = 7; return x.e - x.t end)(), 14 * DAY)
    check("kill on sight has no reward", Bo:Place("Long Guy", "k", "10g").r, nil)

    -- from a guild member
    printed = {}
    Bo:OnMessage("MFD", wantedFrom("Dara Quill", "Gorrak Vex", "b", ";r=100g"), "GUILD", "Dara Quill")
    local g = Bo:On("gorrak vex")[1]
    check("a guild member's bounty is kept", g and g.via, "g")
    check("and is news", said("Dara Quill put a bounty on"), true)
    check("they are wanted", Bo:Wanted("gorrak vex") == g, true)
    check("and in the long range scan", (function() for _, n in ipairs(Data:SweepNames()) do if n == "Gorrak Vex" then return true end end return false end)(), true)
    -- somebody else cannot put one up in their name
    Bo:OnMessage("MFD", wantedFrom("Dara Quill", "Framed Guy"), "GUILD", "Liar Lou")
    check("not from someone else", #Bo:On("framed guy"), 0)
    -- passed along (y=1) on the guild channel: fine; in a whisper: not
    Bo:OnMessage("MFD", wantedFrom("Oslo Brandt", "Twin Fang", "k", ";y=1"), "GUILD", "Hal Sorrel")
    check("passed along in the guild", #Bo:On("twin fang"), 1)
    Bo:OnMessage("MFD", wantedFrom("Oslo Brandt", "Whisper Fang", "k", ";y=1"), "WHISPER", "Pal One")
    check("not passed along in a whisper", #Bo:On("whisper fang"), 0)
    -- friends: on my list or not
    Bo:OnMessage("MFD", wantedFrom("Stranger Sam", "Lorn Ashby"), "WHISPER", "Stranger Sam")
    check("not from someone off my friends list", #Bo:On("lorn ashby"), 0)
    Bo:OnMessage("MFD", wantedFrom("Pal One", "Lorn Ashby"), "WHISPER", "Pal One")
    check("from a friend", Bo:On("lorn ashby")[1] and Bo:On("lorn ashby")[1].via, "f")
    check("a malformed one is refused", Bo.Decode("W1;n=X;k=z;by=Y;t=1;e=2;u=1"), nil)
    check("one that lasts too long is refused", Bo.Decode("W1;n=X;k=b;by=Y;t=1;e=" .. (1 + 60 * DAY) .. ";u=1"), nil)
    local far = time() + 3 * DAY
    check("one from the far future is refused", Bo.Decode(("W1;n=X;k=b;by=Y;t=%d;e=%d;u=%d"):format(time(), time() + DAY, far)), nil)
    local long = Bo.Encode({ n = ("N"):rep(48), k = "b", by = ("B"):rep(48), t = time(), e = time() + DAY, u = time(),
        r = ("R"):rep(40), cb = ("C"):rep(48), ct = time() })
    check("one too long for the game gives up some of its reward", #long <= 255 and Bo.Decode(long) ~= nil and #(Bo.Decode(long).r or "") < 40, true)

    -- seen: alerted as wanted
    printed = {}
    local foe = { name = "Gorrak Vex", class = "WARRIOR", level = 60, enemy = true, guid = "Player-1-GORR" }
    units.nameplate9 = foe
    Track:OnPlateAdded("nameplate9")
    check("a wanted player in sight alerts", said("Gorrak Vex|r is nearby! Bounty by Dara Quill: 100g"), true)
    check("on the target button", (function() Alert:Refresh(); return (btn.text.text or ""):find("Gorrak Vex", 1, true) ~= nil end)(), true)
    check("the target badge says so", Alert.WantedBadge(g), "|cffffd11aBOUNTY|r   100g from Dara Quill")
    Data:Settings().wanted = false
    check("alerts off: not wanted", Bo:Wanted("gorrak vex"), nil)
    Data:Settings().wanted = true
    function IsInInstance() return true, "pvp" end
    printed = {}
    Alert:Forget("gorrak vex")
    now = now + 120
    Track:OnPlateAdded("nameplate9")
    check("not in a battleground", said("is nearby"), false)
    IsInInstance = nil

    -- killed alone: claimed, the guild hears, the owner is told
    pump(); pump()
    sent, printed = {}, {}
    local chat = {}
    SendChatMessage = function(text, kind) chat[#chat + 1] = kind .. ": " .. text end
    function IsInGuild() return true end
    now = now + 120
    Track:OnPlateAdded("nameplate9")
    Track:OnHostileDeath("You have slain Gorrak Vex!")
    check("not claimed at once", Bo:On("gorrak vex")[1] ~= nil, true)
    now = now + 3
    Bo:Pump()
    check("claimed once the blow is known to be mine", #Bo:On("gorrak vex"), 0)
    check("by me", g.cb, myName)
    check("I am told", said("You claimed Dara Quill's bounty on Gorrak Vex (reward: 100g)"), true)
    pump()
    local claimMsg = msgs("W1;")[1]
    check("the claim goes to the guild", claimMsg and claimMsg.how, "GUILD")
    check("with my name as the claimer", claimMsg.text:find("cb=" .. myName, 1, true) ~= nil, true)
    for _ = 1, 30 do now = now + 1; ns.Announce:Pump() end
    check("and to guild chat", chat[1], "GUILD: [Marked for Death] " .. myName .. " claimed Dara Quill's bounty on Gorrak Vex (reward: 100g)")
    check("still on the tab, as claimed", Bo.Cells(g).state, "Claimed by you")
    -- kill on sight is not claimed by a kill
    local fang = { name = "Twin Fang", class = "ROGUE", level = 60, enemy = true, guid = "Player-1-FANG" }
    units.nameplate10 = fang
    Track:OnPlateAdded("nameplate10")
    Track:OnHostileDeath("You have slain Twin Fang!")
    now = now + 3
    Bo:Pump()
    check("kill on sight stays up after a kill", #Bo:On("twin fang"), 1)
    -- in a group the claim waits for the "you have slain", even when it comes late
    Bo:OnMessage("MFD", wantedFrom("Dara Quill", "Slow Blow", "b"), "GUILD", "Dara Quill")
    Bo:OnMessage("MFD", wantedFrom("Dara Quill", "Their Blow", "b"), "GUILD", "Dara Quill")
    units.nameplate11 = { name = "Slow Blow", class = "MAGE", level = 60, enemy = true, guid = "Player-1-SLOW" }
    units.nameplate12 = { name = "Their Blow", class = "MAGE", level = 60, enemy = true, guid = "Player-1-THEIR" }
    Track:OnPlateAdded("nameplate11"); Track:OnPlateAdded("nameplate12")
    function IsInGroup() return true end
    Track:OnHonor("Their Blow dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    Track:OnHonor("Slow Blow dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    now = now + 3
    Bo:Pump()
    check("group: not claimed before the blow is known", #Bo:On("slow blow"), 1)
    Track:OnHostileDeath("You have slain Slow Blow!")
    now = now + 0.5
    Bo:Pump()
    check("group: claimed once it is mine", #Bo:On("slow blow"), 0)
    now = now + 10
    Bo:Pump()
    check("group: a groupmate's blow is not claimed", #Bo:On("their blow"), 1)
    IsInGroup = nil
    units.nameplate11, units.nameplate12 = nil, nil
    for id, x in pairs(Data.db.wanted) do if x.n == "Slow Blow" or x.n == "Their Blow" then Data.db.wanted[id] = nil end end

    -- my bounty, claimed by a guild member
    pump(); pump()
    printed, sent = {}, {}
    local mine = Bo:On("bad guy")[1]
    local claimText = Bo.Encode({ n = mine.n, k = "b", by = mine.by, t = mine.t, e = mine.e, u = mine.u + 5, r = mine.r, cb = "Juno Hale", ct = time() }):gsub("i=%x+", "i=other")
    Bo:OnMessage("MFD", claimText, "GUILD", "Juno Hale")
    check("my bounty claimed", mine.cb, "Juno Hale")
    check("I am told who to pay", said("Juno Hale claimed your bounty on Bad Guy (reward: 60g)"), true)
    pump()
    check("and I pass the claim on to the guild and my friends", (function()
        local n = 0
        for _, m in ipairs(msgs("W1;")) do if m.text:find("cb=Juno Hale", 1, true) then n = n + 1 end end
        return n
    end)(), 2)
    -- a later claim does not take it from the first
    local later = Bo.Encode({ n = mine.n, k = "b", by = mine.by, t = mine.t, e = mine.e, u = mine.u, r = mine.r, cb = "Late Larry", ct = time() + 50 }):gsub("i=%x+", "i=other")
    Bo:OnMessage("MFD", later, "GUILD", "Late Larry")
    check("the first claim stands", mine.cb, "Juno Hale")

    -- taking one down
    sent = {}
    local long = Bo:On("long guy")[1]
    check("only my own", Bo:Remove(Bo:On("twin fang")[1].id), false)
    check("mine comes down", Bo:Remove(long.id), true)
    check("no longer wanted", #Bo:On("long guy"), 0)
    pump()
    check("and everyone is told", msgs("W1;")[1].text:find("x=1", 1, true) ~= nil, true)
    -- an older copy does not bring it back
    Bo:OnMessage("MFD", Bo.Encode({ n = long.n, k = "k", by = long.by, t = long.t, e = long.e, u = long.u - 1, x = nil }):gsub("i=%x+", "i=other") .. "", "GUILD", "Me Myself Junior")
    check("an older copy does not bring it back", #Bo:On("long guy"), 0)

    -- a guild member says hello: the guild's entries go out, not a friend's
    sent = {}
    Bo:OnMessage("MFD", "W1;a=q;i=other", "GUILD", "New Guy")
    now = now + 11
    Bo:Pump()
    pump()
    local relays, friendsOnes = 0, 0
    for _, m in ipairs(msgs("W1;")) do
        if m.text:find("Lorn Ashby", 1, true) then friendsOnes = friendsOnes + 1 end
        if m.text:find(";y=1", 1, true) then relays = relays + 1 end
    end
    check("the guild's entries are passed along", relays >= 2, true)
    check("a friend's are not", friendsOnes, 0)
    -- a friend says hello: my own entries, whispered
    sent = {}
    Bo:OnMessage("MFD", "W1;a=q;i=other", "WHISPER", "Pal One")
    pump()
    local toPal, notMine = 0, 0
    for _, m in ipairs(msgs("W1;")) do
        if m.to == "Pal One" then toPal = toPal + 1 end
        if not m.text:find("by=" .. myName, 1, true) then notMine = notMine + 1 end
    end
    check("my own, to that friend", toPal >= 1, true)
    check("only my own", notMine, 0)

    -- the tab
    local cells = Bo.Cells(Bo:On("lorn ashby")[1])
    check("a friend's row", cells.k .. "|" .. cells.by .. "|" .. cells.left .. "|" .. cells.state, "Bounty|Pal One  (friend)|6 days|Open")
    check("the tab lists open ones first", Bo:List()[1].cb, nil)
    check("kill on sight only", (function() for _, x in ipairs(Bo:List("k")) do if x.k ~= "k" then return false end end return true end)(), true)
    check("the tab counts open ones", Bo:Count(), #Bo:List() - 2)
    ns.UI:ShowBounties()
    check("the tab opens", frames.MarkedForDeathFrame ~= nil, true)
    printed = {}
    SlashCmdList.MARKEDFORDEATH("bounty Zed 20g")
    check("/mfd bounty puts one up", Bo:On("zed")[1] and Bo:On("zed")[1].r, "20g")
    SlashCmdList.MARKEDFORDEATH("bounty Twin Fang 5g each")
    check("a name of several words, when it is a player seen", (function() for _, x in ipairs(Bo:On("twin fang")) do if Bo.Mine(x) then return x.r end end end)(), "5g each")
    SlashCmdList.MARKEDFORDEATH("kos Twin Fang")
    check("/mfd kos <name> puts one up", (function() for _, x in ipairs(Bo:On("twin fang")) do if Bo.Mine(x) then return x.k end end end)(), "k")
    check("/mfd kos alone still toggles the mode", (function() local was = Data:Settings().kos; SlashCmdList.MARKEDFORDEATH("kos"); local now_ = Data:Settings().kos; SlashCmdList.MARKEDFORDEATH("kos"); return was ~= now_ end)(), true)

    -- the watch list: mine only, never sent, never runs out
    pump(); pump()
    sent = {}
    local watch = Bo:Place("Peek Er", "w", "ignored", 3)
    pump()
    check("a watch is sent to nobody", #msgs("W1;"), 0)
    check("has no reward", watch.r, nil)
    check("and no end", Bo.Cells(watch).left .. "|" .. Bo.Cells(watch).k .. "|" .. Bo.Cells(watch).by, "no end|Watch|You (just you)")
    check("not on the Bounties view", (function() for _, x in ipairs(Bo:List()) do if x.k == "w" then return false end end return true end)(), true)
    check("on the Watching view", (function() for _, x in ipairs(Bo:List("w")) do if x == watch then return true end end return false end)(), true)
    check("counted apart", Bo:Count("w") >= 1 and Bo:Count() == #(function() local o = {} for _, x in ipairs(Bo:List()) do if Bo.Open(x) then o[#o + 1] = x end end return o end)(), true)
    local wc = ns.Watch.Cells(watch)
    check("Watching: not seen yet", wc.seen .. "|" .. wc.lv, "not yet|?")
    units.nameplate11 = { name = "Peek Er", class = "MAGE", level = 41, race = "Gnome", enemy = true, guid = "Player-1-PEEK" }
    local keepClass = UnitClass
    UnitClass = function(unit) local x = units[unit]; return x and "Mage", x and x.class end
    Track:OnPlateAdded("nameplate11")
    UnitClass = keepClass
    wc = ns.Watch.Cells(watch)
    check("Watching: what the game showed", wc.lv .. "|" .. wc.what .. "|" .. wc.seen .. "|" .. wc.where, "41|Gnome Mage|just now|Nesingwary's Expedition, Stranglethorn Vale")
    units.nameplate11 = nil
    ns.UI:ShowBounties()
    frames.MarkedForDeathAddBox.text = "Not Shared"
    frames.MarkedForDeathAddBox.scripts.OnEnterPressed(frames.MarkedForDeathAddBox)
    check("Enter on Bounties does not put anything up", Bo:Wanted("not shared"), nil)
    frames.MarkedForDeathAddBox.text = ""
    Data:Settings().wanted = false
    check("alerts with bounty alerts off", Bo:Wanted("peek er") == watch, true)
    Data:Settings().wanted = true
    check("not passed on when a guild member says hello", (function()
        sent = {}
        Bo:OnMessage("MFD", "W1;a=q;i=other", "GUILD", "Other New")
        now = now + 70; Bo:Pump(); pump()
        for _, m in ipairs(msgs("W1;")) do if m.text:find("Peek Er", 1, true) then return false end end
        return true
    end)(), true)
    -- on Killed me and watched at once
    Data:CountDeath("Somewhere")
    local both = Data:RecordKill("Peek Er", { class = "MAGE" }, "Duskwood", "blow")
    check("on My kills and watched at once", both ~= nil and Bo:Wanted("peek er") == watch, true)
    SlashCmdList.MARKEDFORDEATH("remove Peek Er")
    check("/mfd remove takes the watch down too", Bo:Wanted("peek er"), nil)
    -- at login, players added by hand before (no kill, no death, alert on) move to the watch list
    Data.db.players["old mark"] = { name = "Old Mark", kills = 0, deaths = 0, alert = true, log = {} }
    Data.db.players["real foe"] = { name = "Real Foe", kills = 0, deaths = 2, alert = true, log = {} }
    Bo:Init()
    check("a hand-added player moves to the watch list", Data:Get("old mark") == nil and Bo:Wanted("old mark") and Bo:Wanted("old mark").k, "w")
    check("someone who killed me stays on Killed me", Data:Get("real foe") ~= nil, true)
    Data.db.players["real foe"] = nil

    -- running out, and forgotten a day later
    now = now + 15 * DAY
    check("run out: not wanted", #Bo:On("lorn ashby"), 0)
    now = now + 2 * DAY
    Bo:Prune()
    check("a watch never runs out", Bo:Wanted("old mark") ~= nil, true)
    for id, x in pairs(Data.db.wanted) do if x.k == "w" then Data.db.wanted[id] = nil end end
    check("forgotten", next(Data.db.wanted), nil)

    for i = 9, 10 do units["nameplate" .. i] = nil end
    SendChatMessage = nil
    Data.db.wanted = {}
end)()

-- kill on sight on a whole enemy guild, and the Guilds view
;(function()
    local Bo, Gu, DAY = ns.Bounty, ns.Guilds, 86400
    local badge = frames.MarkedForDeathTargetBadge
    local function guildMsg(by, guild, t, extra)
        return ("W1;n=%s;k=g;by=%s;t=%d;e=%d;u=%d%s;i=other"):format(guild, by, t, t + 7 * DAY, t, extra or "")
    end
    local function stored(guild)
        for _, x in pairs(Data.db.wanted) do if x.k == "g" and x.n == guild then return x end end
    end
    Data.db.wanted = {}
    me.guild, me.faction = "Good Guys", "Alliance"
    function IsInGuild() return true end
    pump(); pump()
    sent, printed = {}, {}

    -- putting one up: the guild of the faction I fight
    local w = Gu.Put("Bad Guys")
    check("a guild goes on kill on sight", w and w.k .. "|" .. w.n, "g|Bad Guys")
    check("as the enemy faction's guild", w.fa, "Horde")
    pump()
    check("its faction goes out with it", sent[1] and sent[1].text:find(";fa=Horde;", 1, true) ~= nil, true)
    check("and reads back", Bo.Decode(sent[1].text).fa, "Horde")
    check("a faction that is not one is dropped", Bo.Decode(guildMsg("X Y", "Z", time(), ";fa=Pirates")).fa, nil)
    check("not on my own guild", select(2, Gu.Put("good guys")), "Not on your own guild.")

    -- nothing typed: my target's guild, an enemy's only
    units.target = { name = "Guild Mate", guild = "Good Guys", faction = "Alliance", enemy = false }
    check("a friendly target is refused, not called guildless", select(2, Gu.Put("")), "Target an enemy player, or type the guild's name.")
    units.target = { name = "Lone Wolf", faction = "Horde", enemy = true }
    check("an enemy in no guild", select(2, Gu.Put("")), "Lone Wolf is not in a guild.")
    units.target = { name = "Red Shirt", guild = "Red Team", faction = "Horde", enemy = true }
    check("an enemy's guild", Gu.Put("") and stored("Red Team") ~= nil, true)

    -- who it makes wanted: members of that guild, of that faction
    check("a member is wanted", Bo:Wanted("anyone", "Bad Guys", "Horde") == w, true)
    check("any case", Bo:Wanted("anyone", "bad guys", "Horde") == w, true)
    check("the other faction's guild of that name is not", Bo:Wanted("anyone", "Bad Guys", "Alliance"), nil)
    check("faction unknown: still wanted", Bo:Wanted("anyone", "Bad Guys") == w, true)
    check("no guild: not wanted", Bo:Wanted("anyone", false, "Horde"), nil)

    -- the target badge: only on an enemy
    units.target = { name = "Bad Apple", guild = "Bad Guys", faction = "Horde", enemy = true }
    Alert:TargetChanged()
    check("an enemy member's badge", badge.shown and badge.text.text, "|cffff4040KILL ON SIGHT|r   guild <Bad Guys> by you")
    units.target = { name = "Same Name", guild = "Bad Guys", faction = "Horde", enemy = false }
    Alert:TargetChanged()
    check("a friendly player in a guild of that name: no badge", badge.shown, false)
    units.target = nil
    Alert:TargetChanged()

    -- from others: kill on sight on my own guild is not taken in
    Bo:OnMessage("MFD", guildMsg("Dara Quill", "Good Guys", time()), "GUILD", "Dara Quill")
    Bo:OnMessage("MFD", guildMsg("Pal One", "good guys", time()), "WHISPER", "Pal One")
    check("my own guild, from the guild or a friend: dropped", stored("Good Guys") == nil and stored("good guys") == nil, true)
    check("my own guild is never wanted", Bo:OnGuild("Good Guys"), nil)
    -- an older version's entry carries no faction: either faction's guild of that name
    Bo:OnMessage("MFD", guildMsg("Dara Quill", "Old Crew", time()), "GUILD", "Dara Quill")
    check("an entry without a faction counts for both", Bo:OnGuild("Old Crew", "Horde") ~= nil and Bo:OnGuild("Old Crew", "Alliance") ~= nil, true)

    -- someone else's newer one on my guild's target: mine still comes first, to take down
    now = now + 60
    Bo:OnMessage("MFD", guildMsg("Juno Hale", "Bad Guys", time(), ";fa=Horde"), "GUILD", "Juno Hale")
    check("theirs is kept beside mine", (function() local n = 0 for _, x in pairs(Data.db.wanted) do if x.n == "Bad Guys" then n = n + 1 end end return n end)(), 2)
    local cells = Gu.Cells({ name = "Bad Guys", faction = "Horde", count = 1, killedMe = 1, iKilled = 0, last = time(), members = {} })
    check("the Guilds row shows mine", cells.entry == w and cells.kos:sub(1, 6), "By you")
    check("with its Take down", cells.action, "Take down")
    check("a guild with nothing up: the button puts one up", Gu.Cells({ name = "Calm Folk", count = 1, killedMe = 0, iKilled = 1, last = time(), members = {} }).action, "Kill on sight")

    -- in sight: a member alerts; once they leave the guild, they do not
    printed = {}
    units.nameplate12 = { name = "Grunt Member", class = "WARRIOR", level = 60, guild = "Bad Guys", faction = "Horde", enemy = true, guid = "Player-1-GRUN" }
    Track:OnPlateAdded("nameplate12")
    check("a member in sight alerts", said("Grunt Member|r is nearby!"), true)
    Data:RecordKill("Grunt Member", { guild = "Bad Guys", faction = "Horde" }, "Duskwood", "blow")
    units.nameplate12.guild = nil
    now = now + 120
    Alert:Forget("grunt member")
    printed = {}
    Track:OnPlateAdded("nameplate12")
    check("left the guild: no longer wanted", said("Grunt Member|r is nearby!"), false)
    check("their entry no longer has the guild", Data:Get("grunt member").guild, false)
    local function filed()
        for _, g in ipairs(Data:Guilds()) do if g.key == "bad guys" then return g.iKilled end end
        return 0
    end
    local before = filed()
    Data:RecordKill("Grunt Member", nil, "Duskwood", "blow")
    check("a kill after they left is not filed under the guild", filed(), before)

    -- the view and the commands
    ns.UI:ShowGuilds()
    check("the Guilds view opens", frames.MarkedForDeathFrame.shown, true)
    SlashCmdList.MARKEDFORDEATH("kosguild Blue Crew")
    check("/mfd kosguild <guild> puts one up", stored("Blue Crew") ~= nil, true)
    check("taken down by its owner", Bo:Remove(w.id) and Bo:OnGuild("Bad Guys", "Horde") ~= w, true)

    -- never on my own faction: players or guilds, put up by me or arriving from others
    units.target = { name = "Ally Annie", guild = "Shiny Shields", faction = "Alliance", enemy = false }
    check("not a player of my faction", select(2, Bo:Place("Ally Annie", "k")), "Kill on sight can't be set for members of your own faction.")
    check("nor a bounty on them", select(2, Bo:Place("Ally Annie", "b", "5g")), "Bounties can't be set for members of your own faction.")
    printed = {}
    SlashCmdList.MARKEDFORDEATH("bounty")
    check("/mfd bounty on a friendly target is refused", said("Bounties can't be set for members of your own faction.") and #Bo:On("ally annie"), 0)
    check("a friend is of my faction", select(2, Bo:Place("Pal One", "k")), "Kill on sight can't be set for members of your own faction.")
    check("not on my watch list either", select(2, Bo:Place("Ally Annie", "w")), "Watching can't be set for members of your own faction.")
    printed = {}
    SlashCmdList.MARKEDFORDEATH("add Ally Annie")
    check("/mfd add on one of my faction is refused", said("Watching can't be set for members of your own faction.") and #Bo:On("ally annie"), 0)
    check("not a guild of my faction", select(2, Gu.Put("Shiny Shields")), "Kill on sight can't be set for guilds from your own faction.")
    check("an enemy recorded as Horde is fine", Bo:Place("Gank Er", "k") ~= nil, true)
    check("someone not known is fine", Bo:Place("Never Seen", "k") ~= nil, true)
    Data.db.players["twin horde"] = { name = "Twin Horde", guild = "Twin Name", faction = "Horde", kills = 1, deaths = 0, log = {} }
    units.mouseover = { name = "Twin Ally", guild = "Twin Name", faction = "Alliance", enemy = false }
    check("a guild name on both sides: the enemy's can go up", Gu.Put("Twin Name") ~= nil, true)
    units.mouseover = nil
    Data.db.players["twin horde"] = nil
    -- from others
    Bo:OnMessage("MFD", ("W1;n=Ally Annie;k=k;by=Dara Quill;t=%d;e=%d;u=%d;i=other"):format(time(), time() + DAY, time()), "GUILD", "Dara Quill")
    check("their kill on sight on a player of my faction: dropped", (function() for _, x in ipairs(Bo:On("ally annie")) do if x.k == "k" then return false end end return true end)(), true)
    Bo:OnMessage("MFD", guildMsg("Dara Quill", "Some Allies", time(), ";fa=Alliance"), "GUILD", "Dara Quill")
    check("their kill on sight on a guild of my faction: dropped", stored("Some Allies"), nil)
    -- kept from before this rule: no badge for their kill on sight on a friendly target, though my old watch still shows
    Data.db.wanted["me myself>ally annie"] = { id = "me myself>ally annie", n = "Ally Annie", k = "w", by = "Me Myself", t = time(), e = time() + 3650 * DAY, u = time(), via = "me" }
    Data.db.wanted["old>ally annie"] = { id = "old>ally annie", n = "Ally Annie", k = "k", by = "Old Timer", t = time(), e = time() + DAY, u = time(), via = "g" }
    Alert:TargetChanged()
    check("a friendly target shows my watch, not their kill on sight", badge.shown and badge.text.text, "|cffff4040MARKED|r   on your watch list")
    units.target = nil
    Alert:TargetChanged()

    -- the same from the Horde side
    me.faction = "Horde"
    units.target = { name = "Horde Hal", guild = "Blood Pact", faction = "Horde", enemy = false }
    check("Horde: not a Horde player", select(2, Bo:Place("Horde Hal", "k")), "Kill on sight can't be set for members of your own faction.")
    check("Horde: no bounty on one either", select(2, Bo:Place("Horde Hal", "b")), "Bounties can't be set for members of your own faction.")
    check("Horde: not a Horde guild", select(2, Gu.Put("Blood Pact")), "Kill on sight can't be set for guilds from your own faction.")
    units.target = { name = "Ali Enemy", guild = "Light Brigade", faction = "Alliance", enemy = true }
    check("Horde: an Alliance player is fine", Bo:Place("Ali Enemy", "k") ~= nil, true)
    local ag = Gu.Put("")
    check("Horde: an Alliance guild is fine, kept as Alliance", ag and ag.fa, "Alliance")
    check("Horde: it matches Alliance members only", Bo:OnGuild("Light Brigade", "Alliance") == ag and Bo:OnGuild("Light Brigade", "Horde") == nil, true)
    Bo:OnMessage("MFD", guildMsg("Dara Quill", "Horde Pals", time(), ";fa=Horde"), "GUILD", "Dara Quill")
    check("Horde: their kill on sight on a Horde guild is dropped", stored("Horde Pals"), nil)
    units.target = nil
    me.faction = "Alliance"

    units.nameplate12 = nil
    me.guild, me.faction = nil, nil
    IsInGuild = nil
    Data.db.wanted = {}
end)()

-- the leaderboard meter under the compact tracker, and The Purge
;(function()
    local C, P, S = ns.Compact, ns.Purge, ns.Settings
    local set = Data:Settings()
    check("the meter is off by default", set.meter, false)
    function IsInGuild() return true end
    me.guild, me.class = "Good Guys", "ROGUE"
    Data.db.board = {
        ["top dog"] = { name = "Top Dog", class = "MAGE", w = { k = 400, d = 1, kb = 1, bs = 1, o = 0, u = 1, rk = 400, dk = 0 }, b = { k = 9, d = 0, kb = 9, bs = 0, o = 0, u = 0, rk = 9, dk = 0 }, t = time(), g = "Good Guys" },
    }
    for i = 1, 6 do
        Data.db.board["filler " .. i] = { name = "Filler " .. i, w = { k = 300 + i, d = 1, kb = 0, bs = 0, o = 0, u = 0, rk = 300 + i, dk = 0 }, b = { k = 0, d = 0, kb = 0, bs = 0, o = 0, u = 0, rk = 0, dk = 0 }, t = time(), g = "Good Guys" }
    end
    local m = C.Meter(time())
    check("meter: world kills by default", m.title:find("World kills", 1, true) ~= nil, true)
    check("meter: the line says where I stand", m.title:match("#(%d+)|r of (%d+)") ~= nil and m.mine.rank > 5 and m.title:find(("#%d|r of %d"):format(m.mine.rank, m.total), 1, true) ~= nil, true)
    check("meter: five bars", #m.rows, 5)
    check("meter: the best first, a full bar", m.rows[1].name .. " " .. m.rows[1].frac, "Top Dog 1")
    check("meter: a shorter bar for fewer kills", m.rows[2].frac < 1 and m.rows[2].frac > 0.7, true)
    check("meter: I am in the last place, with my own rank", m.rows[5].me and m.rows[5].rank > 5, true)
    check("meter: the class colour comes along", m.rows[1].class, "MAGE")
    set.compact = false
    S.Set("meter", true)
    check("turning the meter on brings the tracker up", set.compact and set.meter, true)
    local frame = frames.MarkedForDeathCompact
    check("the tracker is shown", frame and frame:IsShown(), true)
    SlashCmdList.MARKEDFORDEATH("meter")
    check("/mfd meter turns it off again", set.meter, false)
    check("the tracker stays", set.compact, true)
    set.meterScope = "b"
    check("meter: battleground killing blows", C.Meter(time()).rows[1].name, "Top Dog")
    set.meterScope = "w"

    -- The Purge: messages
    local function prop(id, by, at, len, sc, s) -- a start message: proposed (at: when), or (with s) final
        local t = ("P1;a=start;id=%s;by=%s;sc=%s;len=%d;at=%d"):format(id, by, sc or "guild", len or 60, at)
        if s then t = t .. (";s=%d;e=%d"):format(s, s + (len or 60) * 60) end
        return t
    end
    check("purge: a proposal decodes", P.Decode(prop("1-X", "X", 500, 60)).at, 500)
    check("purge: a final one decodes", P.Decode(prop("1-X", "X", 500, 60, "guild", 600)).e, 4200)
    check("purge: a number past belief is refused", P.Decode("P1;a=in;id=x;kb=inf"), nil)
    check("purge: game codes in a name are refused", P.Decode("P1;a=start;id=x;by=|cffff0000Red|r;sc=guild;len=60;at=1"), nil)
    do -- made up by someone outside it: a driver who isn't in it, a start far off
        local t = time()
        P:OnMessage("MFD", prop("f1", "Fair Boss", t - 30, 60, "guild", t - 20) .. ";dr=Fair Boss;dt=" .. (t - 20), "GUILD", "Fair Boss")
        local f1 = P.Get("f1")
        P:OnMessage("MFD", prop("f1", "Fair Boss", t - 30, 60, "guild", t - 20) .. ";dr=Stranger;dt=" .. t, "GUILD", "Stranger")
        check("purge: one not in it can't make himself its driver", f1 and f1.dr, "Fair Boss")
        P:OnMessage("MFD", prop("f2", "Far Off", t, 60, "guild", t + 86400), "GUILD", "Far Off")
        check("purge: one starting a day from now is made up", P.Get("f2"), nil)
        Data.db.purges.f1, Data.db.purges.f2 = nil, nil
    end
    check("purge: an end that does not match its length is refused", P.Decode("P1;a=start;id=1;by=X;sc=guild;len=60;su=5;s=10;e=20"), nil)
    check("purge: too long is refused", P.Decode(prop("1-X", "X", 500, 9999)), nil)
    check("purge: too short is refused", P.Decode(prop("1-X", "X", 500, 1)), nil)
    check("purge: an unknown size is refused", P.Decode(prop("1-X", "X", 500, 60, "world")), nil)
    check("purge: a count decodes", P.Decode("P1;a=in;id=1-X;kb=7").kb, 7)
    check("purge: opting out decodes", P.Decode("P1;a=no;id=1-X").a, "no")
    check("purge: a negative count is refused", P.Decode("P1;a=in;id=1-X;kb=-1"), nil)
    check("purge: junk is refused", P.Decode("P1;a=nuke;id=1"), nil)
    check("purge: not ours", P.Decode("S1;n=X"), nil)

    -- step 1: somebody else proposes one
    for _ = 1, 20 do pump() end -- what earlier checks left in the outbox
    sent, printed = {}, {}
    local t0 = time()
    local id = t0 .. "-Guild Boss"
    local proposal = prop(id, "Guild Boss", t0 + 120, 60)
    P:OnMessage("MFD", proposal, "WHISPER", "Guild Boss")
    check("purge: only from the guild channel", P.Current(), nil)
    P:OnMessage("MFD", proposal, "GUILD", "Guild Boss-TestRealm")
    check("purge: proposed", P.Phase(), "proposed")
    check("purge: not running yet", P.Running(), nil)
    P:Pump()
    local popup
    local chk = frames.MarkedForDeathPurgeCheck
    check("purge: the sign-up check comes up", chk and chk:IsShown(), true)
    check("purge: no invitation popup for one up for sign-up", frames.MarkedForDeathPurgeInvite, nil)
    check("purge: it says for whom, how long, by whom", chk.sub.text:find("Guild Boss proposed a Purge for your guild (1 hour).", 1, true) ~= nil, true)
    check("purge: and the time left for them to start it", chk.left.text:find("Waiting for Guild Boss to start (", 1, true) ~= nil, true)
    check("purge: me first, not answered yet", chk.rows[1].name.text .. " " .. chk.rows[1].icon._tex, "Me Myself (you) Interface\\RaidFrame\\ReadyCheck-Waiting")
    check("purge: Opt in / Opt out", chk.yes.label.text .. "/" .. chk.no.label.text, "Sign up/Decline")
    check("purge: and a chat line", said("Guild Boss has proposed a Purge for your guild"), true)
    check("purge: another can be proposed alongside it", P.Why("guild"), nil)
    P:OnMessage("MFD", prop("x", "Rival", t0 + 60, 30), "GUILD", "Rival")
    check("purge: someone else's is heard too", P.Get("x") ~= nil and P.OnCount(), 2)
    check("purge: the check stays on the first", P.Current().id .. " " .. P.CheckShowing().id, id .. " " .. id)
    check("purge: the second is told in chat", said("Rival's Purge for your guild is open for sign-up. Type /mfd purge to see it."), false)
    P:Pump()
    check("purge: the second is told in chat", said("Rival's Purge for your guild is open for sign-up. Type /mfd purge to see it."), true)
    Data.db.purges.x = nil -- (the rest is about the first)

    -- step 2: opting in and out
    chk.yes.scripts.OnClick()
    check("purge: Opt in", P.Current().me, true)
    check("purge: the check stays, to see who else is in", chk:IsShown() and chk.yes.label.text, "Signed up")
    check("purge: with my tick", chk.rows[1].icon._tex, "Interface\\RaidFrame\\ReadyCheck-Ready")
    pump()
    check("purge: the others hear I am in", sent[#sent] and sent[#sent].how .. " " .. sent[#sent].text, "GUILD P1;a=in;id=" .. id .. ";kb=0")
    SlashCmdList.MARKEDFORDEATH("purge out")
    check("purge: changed my mind: out", P.Current().no and not P.Current().me, true)
    pump()
    check("purge: they hear that too", sent[#sent].text, "P1;a=no;id=" .. id)
    SlashCmdList.MARKEDFORDEATH("purge in")
    check("purge: and in again", P.Current().me, true)
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=0", "GUILD", "Guild Boss-TestRealm")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=0", "GUILD", "Guild Two-TestRealm")
    P:OnMessage("MFD", "P1;a=no;id=" .. id, "GUILD", "Opt Outer-TestRealm")
    P:OnMessage("MFD", "P1;a=in;id=other;kb=0", "GUILD", "Cheater-TestRealm")
    check("purge: three in", #P.Standings(), 3)
    check("purge: one out", table.concat(P.Declined(), ","), "Opt Outer")
    check("purge: an answer for another Purge is not kept", P.Current().board.cheater, nil)
    check("purge: only its proposer starts it", select(2, P:Go()), "Only Guild Boss can start the Purge.")
    local h = Data.db.history
    h[#h + 1] = { t = time(), k = "k", n = "Too Early", w = "w", v = "blow" }
    check("purge: kills during sign-up do not count", P.Count(), 0)
    check("purge: the meter shows sign-up", C.Meter(time()).title:find("waiting to start (", 1, true) ~= nil, true)

    -- step 3: the players are final, a countdown, then it runs
    now = now + 30
    local s0 = time() + 10
    P:OnMessage("MFD", prop(id, "Guild Boss", t0 + 120, 60, "guild", s0), "GUILD", "Guild Two-TestRealm")
    check("purge: only its proposer makes it final", P.Phase(), "proposed")
    P:OnMessage("MFD", prop(id, "Guild Boss", t0 + 120, 60, "guild", s0), "GUILD", "Guild Boss-TestRealm")
    check("purge: final: the countdown", P.Phase(), "countdown")
    check("purge: I am told", said("The Purge starts in 10s"), true)
    P:Pump()
    local cd = frames.MarkedForDeathPurgeCountdown
    check("purge: the countdown on screen", cd and cd:IsShown() and cd.big.text, "10")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=0", "GUILD", "Late Larry-TestRealm")
    check("purge: someone can still join in the countdown", P.Current().board["late larry"] ~= nil, true)
    P:OnMessage("MFD", "P1;a=out;id=" .. id, "GUILD", "Late Larry-TestRealm")
    check("purge: and leave again", P.Current().board["late larry"], nil)
    check("purge: the meter counts down", C.Meter(time()).title:find("starts in", 1, true) ~= nil, true)
    -- its sounds: the game's countdown ticks, then the sound it ends with
    local kits, oldPlaySound = {}, PlaySound
    PlaySound = function(id) kits[#kits + 1] = id end
    for _ = 1, 10 do now = now + 1; P:Pump() end
    PlaySound = oldPlaySound
    check("purge: a tick each second, then the end", table.concat(kits, ","), "25477,25477,25477,25477,25477,25477,25477,25477,25477,25478")
    check("purge: it has begun", P.Phase() .. " " .. cd.big.text, "running HAS BEGUN")
    -- with a boss mod installed: its countdown voice for the last five
    do
        check("count: no boss mod: the game's tick", table.concat({ P.CountSound(3) }, " "), "kit 25477")
        SOUNDKIT = { UI_COUNTDOWN_TIMER = 111, UI_COUNTDOWN_FINISHED = 222 }
        check("count: the game's player countdown sounds when it has them", P.CountSound(3) and select(2, P.CountSound(3)) .. "/" .. select(2, P.CountSound(0)), "111/222")
        DBM = { Options = { PullVoice = "Kolt" } }
        function DBM:GetCountSounds() return { { value = "Corsica", path = "C\\", max = 10 }, { value = "Kolt", path = "K\\", max = 10 } } end
        check("count: DBM: its pull voice", table.concat({ P.CountSound(3) }, " "), "dbm K\\3.ogg")
        check("count: DBM: quiet before the last five", P.CountSound(8), nil)
        check("count: DBM: the end is the game's", select(2, P.CountSound(0)), 222)
        DBM = nil
        BigWigsAPI = { HasCountdown = function(_, v) return v == "English: Amy" or v == "Mine" end,
            GetCountdownSound = function(_, v, n) return v .. "/" .. n end }
        check("count: BigWigs without its core loaded: its default voice", table.concat({ P.CountSound(2) }, " "), "file English: Amy/2")
        BigWigs = { GetPlugin = function(_, name) return name == "Countdown" and { db = { profile = { voice = "Mine" } } } or nil end }
        check("count: BigWigs: the voice picked in it", select(2, P.CountSound(2)), "Mine/2")
        BigWigsAPI, BigWigs, SOUNDKIT = nil, nil, nil
    end
    now = now + 5
    P:Pump()
    check("purge: then the countdown goes", cd:IsShown(), false)
    h[#h + 1] = { t = time(), k = "k", n = "Purge One", w = "w", v = "blow" }
    h[#h + 1] = { t = time(), k = "k", n = "Purge Two", w = "w", v = "blow" }
    h[#h + 1] = { t = time(), k = "k", n = "Assist Only", w = "w" }
    h[#h + 1] = { t = time(), k = "k", n = "In A BG", w = "b", v = "blow" }
    check("purge: two killing blows count (not before, not the assist, not the battleground)", P.Count(), 2)
    pump()
    sent = {}
    now = now + 6
    P:Pump()
    pump()
    check("purge: my count goes out", sent[1] and sent[1].text, "P1;a=in;id=" .. id .. ";kb=2")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=5", "GUILD", "Guild Boss-TestRealm")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=1", "GUILD", "Guild Two-TestRealm")
    local st = P.Standings()
    check("purge: standings, most killing blows first", #st .. " " .. st[1].name .. " " .. st[2].name .. " " .. st[3].name, "3 Guild Boss Me Myself Guild Two")
    local mm = C.Meter(time())
    check("purge: the meter ranks killing blows", mm.rows[1].name .. " " .. mm.rows[1].value .. " / " .. mm.rows[2].value, "Guild Boss 5 / 2")
    check("purge: the meter ranks 1, 2, 3", mm.rows[1].rank .. mm.rows[2].rank .. mm.rows[3].rank, "123")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=2", "GUILD", "Guild Two-TestRealm")
    mm = C.Meter(time())
    check("purge: the meter: a tie shares a place", mm.rows[2].rank .. mm.rows[3].rank, "22")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=1", "GUILD", "Guild Two-TestRealm")
    P:OnMessage("MFD", "P1;a=stop;id=" .. id, "GUILD", "Guild Two-TestRealm")
    check("purge: only its proposer ends it early", P.Running() ~= nil, true)

    -- someone logs in and asks; one answer is enough
    pump()
    sent = {}
    P:OnMessage("MFD", "P1;a=ask", "GUILD", "Late Comer-TestRealm")
    P:OnMessage("MFD", prop(id, "Guild Boss", t0 + 120, 60, "guild", s0), "GUILD", "Guild Boss-TestRealm")
    now = now + 10
    P:Pump()
    pump()
    local function count(pat) local n = 0 for _, m in ipairs(sent) do if m.text:match(pat) then n = n + 1 end end return n end
    check("purge: no second answer", count("^P1;a=start"), 0)
    check("purge: but my count again, for the one who asked", count("^P1;a=in"), 1)
    sent = {}
    P:OnMessage("MFD", "P1;a=ask", "GUILD", "Late Comer-TestRealm")
    now = now + 10
    P:Pump()
    pump()
    check("purge: otherwise answered with it as it stands", sent[1] and sent[1].text, prop(id, "Guild Boss", t0 + 120, 60, "guild", s0))
    check("purge: my count not again within the minute", count("^P1;a=in"), 1)

    -- the end: the last counts, then the results
    printed = {}
    now = now + 3600
    P:Pump()
    check("purge: over", P.Phase(), "over")
    check("purge: no results before the last counts are in", P.Tallying() ~= nil and P.Status(P.Current()), "tallying")
    P:OnMessage("MFD", "P1;a=in;id=" .. id .. ";kb=6", "GUILD", "Guild Boss-TestRealm")
    now = now + 11
    P:Pump()
    local fin = frames.MarkedForDeathPurgeResults
    check("purge: the winner", fin and fin:IsShown() and fin.winner.text, "Guild Boss wins with 6 killing blows.")
    check("purge: no standings dumped in chat (the popup has them)", said("The Purge is over"), false)
    fin:Hide()
    check("purge: the meter keeps the results", C.Meter(time()).title:find("final", 1, true) ~= nil, true)
    now = now + 3600
    check("purge: an hour later the meter is the leaderboard again", C.Meter(time()).title:find("Leaderboard", 1, true) ~= nil, true)

    -- the wrap-up: the leader has gone, so those still in it post it, in turn by name
    local function wrapScene(id2)
        Data.db.purges = {}
        local s2 = time() - 540
        P:OnMessage("MFD", prop(id2, "Gone Lead", s2 - 30, 10, "guild", s2), "GUILD", "Gone Lead-TestRealm")
        P:OptIn()
        P:OnMessage("MFD", "P1;a=in;id=" .. id2 .. ";kb=2", "GUILD", "Zed Pal-TestRealm")
        P:OnMessage("MFD", "P1;a=in;id=" .. id2 .. ";kb=1", "GUILD", "Abe Pal-TestRealm")
        P:OnMessage("MFD", "P1;a=drop;id=" .. id2, "GUILD", "Gone Lead-TestRealm")
        now = now + 61
        P:Pump()
        now = now + 11
    end
    local posted, sounds = {}, {}
    local realSay, realSound = ns.Announce.GuildSay, PlaySound
    ns.Announce.GuildSay = function(text) posted[#posted + 1] = text end
    PlaySound = function(id) sounds[#sounds + 1] = id; return true end
    set.sound = true
    wrapScene("wr1")
    pump()
    sent = {}
    P:Pump()
    local res = frames.MarkedForDeathPurgeResults
    check("wrap: the final standings pop up", res and res:IsShown(), true)
    check("wrap: who won", res.winner.text, "Zed Pal wins with 2 killing blows.")
    check("wrap: where I placed", res.mine.text, "You finished 3rd of 3 with 0 killing blows.")
    check("wrap: ranked", res.rows[1].name.text .. "/" .. res.rows[2].name.text .. "/" .. res.rows[3].name.text, "Zed Pal/Abe Pal/Me Myself")
    check("wrap: the wrap-up sound", sounds[#sounds], 50111)
    check("wrap: the order to post it: the leader is gone, so by name", table.concat(P.Posters(), ","), "abe pal,me myself,zed pal")
    check("wrap: not my turn yet", #posted, 0)
    P:OnMessage("MFD", "P1;a=post;id=wr1", "GUILD", "Abe Pal-TestRealm")
    now = now + 6
    P:Pump()
    check("wrap: Abe Pal posted it, so I do not", #posted, 0)
    res.close.scripts.OnClick()
    check("wrap: Close", res:IsShown(), false)
    wrapScene("wr2")
    P:Pump()
    check("wrap: still waiting my turn", #posted, 0)
    now = now + 6
    P:Pump()
    check("wrap: nobody before me posted: I do", table.concat(posted, " | "),
        "The Purge is over. Zed Pal wins with 2 killing blows. | Runner-up: Abe Pal (1). 3 players, 3 killing blows total.")
    pump()
    check("wrap: and tell the others it is posted", sent[#sent] and sent[#sent].text, "P1;a=post;id=wr2")
    now = now + 10
    P:Pump()
    check("wrap: only once", #posted, 2)
    check("wrap: a guild one goes to guild chat", P.PostChannel(), "GUILD")
    local realGuild, realGuildInfo = IsInGuild, GetGuildInfo
    IsInGuild, GetGuildInfo = function() return false end, function() return nil end
    check("wrap: out of the guild: not mine to post", select(2, P.PostChannel()), "not in the guild")
    IsInGuild, GetGuildInfo = realGuild, realGuildInfo
    check("wrap: ties share a place", (function()
        local rows = { { kb = 7 }, { kb = 5 }, { kb = 5 }, { kb = 3 } }
        return P.Place(rows, 1) .. P.Place(rows, 2) .. P.Place(rows, 3) .. P.Place(rows, 4)
    end)(), "1224")
    check("wrap: one player, not one players", P.Players(1) .. "/" .. P.Players(3), "1 player/3 players")
    check("wrap: ordinals", P.Ordinal(1) .. P.Ordinal(2) .. P.Ordinal(3) .. P.Ordinal(11) .. P.Ordinal(22), "1st2nd3rd11th22nd")
    res:Hide()
    ns.Announce.GuildSay, PlaySound = realSay, realSound

    -- my own: not enough players, then enough, sign-up closing by itself
    pump()
    sent, printed = {}, {}
    check("purge: too long", select(2, P:Propose("guild", 9999)), "Pick a length from 5 minutes to 12 hours.")
    local mine = P:Propose("guild", 30)
    check("purge: mine, proposed, and I am in", mine and P.Phase() .. " " .. tostring(mine.me), "proposed true")
    pump()
    check("purge: the guild hears the proposal, then that I am in", sent[1].text:match("^P1;a=start") ~= nil and sent[1].text:match(";s=") == nil and sent[2].text:match("^P1;a=in") ~= nil, true)
    check("purge: my own: the check, to start it", chk:IsShown() and chk.yes.label.text .. "/" .. chk.no.label.text, "Start/Cancel")
    check("purge: and it says I need one more", chk.count.text:find("Needs 2 players", 1, true) ~= nil, true)
    check("purge: Start dimmed until there are two", chk.yes.alpha or chk.yes._alpha, 0.5)
    SlashCmdList.MARKEDFORDEATH("purge start")
    check("purge: alone it does not start", P.Phase(), "proposed")
    check("purge: and says why", said("Waiting for 1 more player."), true)
    check("purge: and says it once", (function() local n = 0 for _, l in ipairs(printed) do if l:find("1 more player", 1, true) then n = n + 1 end end return n end)(), 1)
    check("purge: no second Purge on top", (function() pump(); for _, m in ipairs(sent) do if m.text:match("^P1;a=stop") then return false end end return true end)(), true)

    local two = P.Current()
    P:OnMessage("MFD", "P1;a=in;id=" .. two.id .. ";kb=0", "GUILD", "Guild Two-TestRealm")
    check("purge: two in", #P.Standings(), 2)
    check("purge: no chat line for each sign-up (the check shows it)", said("Guild Two signed up"), false)
    check("purge: Start lit", chk.yes.alpha or chk.yes._alpha, 1)
    now = now + 30
    P:Pump()
    check("purge: half a minute on, still open for me to start", P.Phase(), "proposed")
    pump()
    sent = {}
    SlashCmdList.MARKEDFORDEATH("purge go")
    check("purge: started: the countdown", P.Phase(), "countdown")
    pump()
    check("purge: the guild hears it is final", sent[1] and sent[1].text:match(";s=%d+;e=%d+$") ~= nil, true)
    SlashCmdList.MARKEDFORDEATH("purge stop")
    check("purge: I can call it off in the countdown", P.Phase(), "off")

    local three = P:Propose("guild", 30)
    P:OnMessage("MFD", "P1;a=in;id=" .. three.id .. ";kb=0", "GUILD", "Guild Two-TestRealm")
    P:Go()
    now = now + 11
    check("purge: a tie", (function()
        P:OnMessage("MFD", "P1;a=in;id=" .. three.id .. ";kb=1", "GUILD", "Guild Two-TestRealm")
        h[#h + 1] = { t = time(), k = "k", n = "Tie One", w = "w", v = "blow" }
        return P.Result()
    end)(), "The Purge is over. Guild Two, Me Myself tied for first with 1 killing blow each.")
    SlashCmdList.MARKEDFORDEATH("purge stop")
    check("purge: I end mine early", P.Phase(), "over")
    check("purge: and the guild hears it", (function() pump(); for _, m in ipairs(sent) do if m.text:match("^P1;a=stop") then return true end end return false end)(), true)
    now = now + 11
    P:Pump()

    -- a proposal whose proposer never starts it lapses
    Data.db.purges = {}
    P:OnMessage("MFD", prop("gone", "Gone Guy", time(), 30), "GUILD", "Gone Guy-TestRealm")
    check("lapse: proposed", P.Phase(), "proposed")
    now = now + 70
    check("lapse: a little past the minute, the proposer's word is waited for", P.Phase(), "proposed")
    P:OnMessage("MFD", "P1;a=stop;id=gone;r=time", "GUILD", "Gone Guy-TestRealm")
    check("lapse: not started in time: off", P.Phase(), "off")
    check("lapse: and why", P.Current().off, "Gone Guy didn't start the Purge within 1 minute.")
    Data.db.purges = {}
    P:OnMessage("MFD", prop("gone2", "Gone Guy", time(), 30), "GUILD", "Gone Guy-TestRealm")
    now = now + 76
    check("lapse: logged off (nothing heard): off all the same", P.Phase() .. " " .. tostring(P.Shown()), "off nil")
    Data.db.purges = {}
    P:OnMessage("MFD", prop("gone3", "Gone Guy", time(), 30), "GUILD", "Gone Guy-TestRealm")
    P:OnMessage("MFD", "P1;a=drop;id=gone3", "GUILD", "Gone Guy-TestRealm")
    check("lapse: the proposer went away: still on, for someone to take over", P.Phase() .. " " .. tostring(P.DriverGone()), "proposed true")
    -- mine: closed after a minute without a start; stepping down when I go AFK
    Data.db.purges = {}
    pump()
    sent, printed = {}, {}
    local slow = P:Propose("guild", 30)
    now = now + 59
    P:Pump()
    check("mine: still open at 59 seconds", P.Phase(), "proposed")
    now = now + 1
    P:Pump()
    check("mine: closed at a minute, alone", P.Phase() .. " " .. tostring(slow.off), "off Not enough players signed up (1 of 2).")
    check("mine: and told", said("The Purge was cancelled. Not enough players signed up (1 of 2)."), true)
    pump()
    check("mine: the others hear why", sent[#sent].text, "P1;a=stop;id=" .. slow.id .. ";r=few")
    check("few: decodes", P.Decode("P1;a=stop;id=x;r=few").r, "few")
    local slow2 = P:Propose("guild", 30)
    P:OnMessage("MFD", "P1;a=in;id=" .. slow2.id .. ";kb=0", "GUILD", "Guild Two-TestRealm")
    now = now + 60
    P:Pump()
    check("mine: two in, not started: closed at a minute", tostring(slow2.off), "You didn't start the Purge within 1 minute.")
    pump()
    check("mine: the others hear that", sent[#sent].text, "P1;a=stop;id=" .. slow2.id .. ";r=time")
    local afk = false
    UnitIsAFK = function() return afk end
    local away = P:Propose("guild", 30)
    pump()
    sent = {}
    now = now + 10
    P:Pump()
    pump()
    check("mine: during sign-up I say I am here every 10s", sent[1] and sent[1].text, "P1;a=in;id=" .. away.id .. ";kb=0")
    P:Pump()
    check("mine: open while I am here", P.Phase(), "proposed")
    afk = true
    P:Pump()
    check("mine: AFK, I stop driving it, and it stays on", P.Phase() .. " " .. tostring(away.gone), "proposed true")
    pump()
    check("mine: the others hear I stepped down", sent[#sent].text, "P1;a=drop;id=" .. away.id)
    UnitIsAFK = nil

    -- taking over: the proposer has left; someone in it drives it
    Data.db.purges = {}
    pump()
    sent, printed = {}, {}
    P:OnMessage("MFD", prop("to", "Gone Guy", time(), 60), "GUILD", "Gone Guy-TestRealm")
    P:OnMessage("MFD", "P1;a=in;id=to;kb=0", "GUILD", "Gone Guy-TestRealm")
    check("takeover: not while the driver is here", select(2, P:TakeOver()), "Sign up to take over.")
    P:OptIn()
    check("takeover: nor when they are", select(2, P:TakeOver()), "Gone Guy is still leading the Purge.")
    now = now + 40
    P:OnMessage("MFD", "P1;a=out;id=to", "GUILD", "Gone Guy-TestRealm") -- the proposer leaves
    check("takeover: the driver left", P.DriverGone(), true)
    SlashCmdList.MARKEDFORDEATH("purge takeover")
    local to = P.Current()
    check("takeover: I drive it now", P.Driver(to) .. " " .. tostring(to.gone), "Me Myself nil")
    pump()
    check("takeover: the others hear it", sent[#sent].text, "P1;a=lead;id=to;dt=" .. time())
    now = now + 50
    P:Pump()
    check("takeover: a fresh minute to start it", P.Phase(), "proposed")
    P:OnMessage("MFD", "P1;a=in;id=to;kb=0", "GUILD", "Guild Two-TestRealm")
    check("takeover: I can start it", P:Go() ~= nil and P.Phase(), "countdown")
    -- the driver goes silent while it runs: taken over by someone else
    now = now + 11
    P:Pump()
    Data.db.purges = {}
    local s1 = time() - 60
    P:OnMessage("MFD", prop("run", "Quiet Guy", s1 - 30, 60, "guild", s1), "GUILD", "Quiet Guy-TestRealm")
    check("join: heard while it runs", P.Phase(), "running")
    check("join: no sign-up check for one on", chk:IsShown(), false)
    P:Pump()
    popup = frames.MarkedForDeathPurgeInvite
    check("join: an invitation to join one on", popup:IsShown() and popup.join.label.text .. "/" .. popup.later.label.text, "Join/Not now")
    check("join: says it is on", popup.text.text:find("Quiet Guy's Purge for your guild is running (", 1, true) ~= nil, true)
    h[#h + 1] = { t = time(), k = "k", n = "Before I Joined", w = "w", v = "blow" }
    now = now + 1
    popup.join.scripts.OnClick()
    check("join: joined", P.Current().me, true)
    check("join: told my kills count from now", said("You joined the Purge."), true)
    h[#h + 1] = { t = time(), k = "k", n = "After I Joined", w = "w", v = "blow" }
    check("join: only kills from joining count", P.Count(), 1)
    P:OnMessage("MFD", "P1;a=in;id=run;kb=3", "GUILD", "Pal A-TestRealm")
    P:OnMessage("MFD", "P1;a=in;id=run;kb=2", "GUILD", "Pal B-TestRealm")
    check("join: the driver is here", P.DriverGone(), false)
    now = now + 80
    check("join: silent for over a minute: gone", P.DriverGone(), true)
    P:OnMessage("MFD", "P1;a=lead;id=run;dt=" .. time(), "GUILD", "Pal B-TestRealm")
    P:OnMessage("MFD", "P1;a=lead;id=run;dt=" .. time(), "GUILD", "Pal A-TestRealm")
    check("join: two take over at once: the first by name drives", P.Driver(), "Pal A")
    P:OnMessage("MFD", "P1;a=lead;id=run;dt=" .. time(), "GUILD", "Pal C-TestRealm")
    check("join: only those in it can take over", P.Driver(), "Pal A")
    P:OnMessage("MFD", "P1;a=stop;id=run", "GUILD", "Quiet Guy-TestRealm")
    check("join: the old driver cannot end it", P.Phase(), "running")
    P:OnMessage("MFD", "P1;a=stop;id=run", "GUILD", "Pal A-TestRealm")
    check("join: the new one can", P.Phase(), "over")
    now = now + 11
    P:Pump()

    -- invitations: the setting
    local function propose(id2)
        Data.db.purges = {}
        P:OnMessage("MFD", prop(id2, "Guild Boss", time(), 30), "GUILD", "Guild Boss-TestRealm")
        P:Pump()
    end
    popup:Hide()
    set.purgeInvites = "off"
    propose("i1")
    check("invites off: none comes up", chk:IsShown(), false)
    check("invites off: but I can still opt in", P:OptIn() ~= nil, true)
    set.purgeInvites = "world"
    local inside = true
    IsInInstance = function() return inside end
    propose("i2")
    check("invites not inside: none in a dungeon", chk:IsShown(), false)
    inside = false
    P:Pump()
    check("invites not inside: it comes up on leaving", chk:IsShown(), true)
    chk.no.scripts.OnClick()
    check("invites: Decline on it: out, and the check goes away", P.Current().no and not chk:IsShown(), true)
    check("invites: and that I can change my mind", said("You can still join later from Events > The Purge."), true)
    check("invites: with my cross", table.concat(P.Declined(), ","), "Me Myself")
    -- popups off: one line in chat instead
    printed = {}
    set.purgeInvites = "off"
    propose("i3")
    check("invites off: a line in chat instead", said("Guild Boss's Purge for your guild is open for sign-up. Type /mfd purge to see it."), true)
    P:Pump()
    check("invites off: only once", (function() local n = 0 for _, l in ipairs(printed) do if l:find("open for sign-up", 1, true) then n = n + 1 end end return n end)(), 1)
    SlashCmdList.MARKEDFORDEATH("purge")
    check("invites off: /mfd purge brings up the check", chk:IsShown(), true)
    chk:Hide() -- Escape
    check("Escape closes the check, and it stays closed", P.Current().hid and said("Sign-up hidden."), true)
    IsInInstance = nil
    set.purgeInvites = "on"
    check("settings: the invitations setting is a choice", ns.Settings.Get("purgeInvites"), true)
    -- Don't show again, on someone else's sign-up check: no more event popups
    propose("i4")
    check("invites: Don't show again on the check", chk:IsShown() and chk.never:IsShown() and chk.never.label.text, "Don't show again")
    printed = {}
    chk.never.scripts.OnClick()
    check("invites: it turns the popups off, and the check goes", set.purgeInvites .. " " .. tostring(chk:IsShown()), "off false")
    check("invites: quietly (not \"Sign-up hidden\")", said("Sign-up hidden."), false)
    check("invites: and says how to bring them back", said("Settings > Event invites brings them back."), true)
    set.purgeInvites = "on"

    -- a party Purge: on the group's channel, not the guild's
    Data.db.purges = {}
    pump()
    sent, printed = {}, {}
    check("party: not in a group", select(2, P:Propose("party", 30)), "You're not in a party.")
    check("raid: not in a raid", select(2, P:Propose("raid", 30)), "You're not in a raid.")
    check("by default, the guild when not in a group", P.DefaultScope(), "guild")
    local grouped, raided = true, false
    IsInGroup = function() return grouped end
    IsInRaid = function() return raided end
    local mates = { ["Party Pal"] = true }
    UnitInParty = function(n) return mates[n] or false end
    check("by default, my party when I am in one", P.DefaultScope(), "party")
    SlashCmdList.MARKEDFORDEATH("purge propose 20")
    local party = P.Current()
    check("party: proposed for my party, 20 minutes", party.sc .. " " .. party.len, "party 20")
    pump()
    check("party: sent to the party", sent[1] and sent[1].how .. " " .. tostring(sent[1].text:match(";sc=party") ~= nil), "PARTY true")
    P:OnMessage("MFD", "P1;a=in;id=" .. party.id .. ";kb=0", "GUILD", "Guild Two-TestRealm")
    check("party: an answer on the guild channel is not taken", party.board["guild two"], nil)
    P:OnMessage("MFD", "P1;a=in;id=" .. party.id .. ";kb=0", "PARTY", "Party Pal-TestRealm")
    check("party: a party member's is", party.board["party pal"] ~= nil, true)
    P:Go()
    now = now + 11
    raided = true -- the party became a raid
    P:OnMessage("MFD", "P1;a=in;id=" .. party.id .. ";kb=4", "RAID", "Party Pal-TestRealm")
    check("party: once a raid, its channel still counts", party.board["party pal"].kb, 4)
    pump()
    sent = {}
    h[#h + 1] = { t = time(), k = "k", n = "Party Kill", w = "w", v = "blow" }
    now = now + 6
    P:Pump()
    pump()
    check("party: my count goes on the raid channel now", sent[1] and sent[1].how, "RAID")
    pump()
    sent = {}
    P:OnMessage("MFD", "P1;a=ask", "GUILD", "Guild Two-TestRealm")
    now = now + 10
    P:Pump()
    pump()
    check("party: a guild ask is not answered", #sent, 0)
    P:OnMessage("MFD", "P1;a=ask", "RAID", "New Pal-TestRealm")
    now = now + 10
    P:Pump()
    pump()
    check("party: a group ask is, on the group's channel", (function() for _, m in ipairs(sent) do if m.text:match("^P1;a=start") then return m.how end end end)(), "RAID")
    local said_ = {}
    SendChatMessage = function(text, kind) said_[#said_ + 1] = kind .. ": " .. text end
    now = now + 1200
    P:Pump()
    now = now + 11
    P:Pump()
    check("party: the wrap-up goes to the raid the party became", said_[1], "RAID: [Marked for Death] The Purge is over. Party Pal wins with 4 killing blows.")
    check("party: where it goes", P.PostChannel(), "RAID")
    mates = {}
    check("party: in another group now: not there", select(2, P.PostChannel()), "not in the same group")
    mates = { ["Party Pal"] = true }
    local realBg = ns.Match.InBattleground
    ns.Match.InBattleground = function() return true end
    check("party: in a battleground: not its chat", select(2, P.PostChannel()), "in a battleground")
    ns.Match.InBattleground = realBg
    raided = false
    check("party: a raid down to a party: the party", P.PostChannel(), "PARTY")
    grouped = false
    check("party: no group: nowhere", select(2, P.PostChannel()), "not in a group")
    grouped, raided = true, true
    SendChatMessage = nil
    UnitInParty = nil
    Data.db.purges = {}
    local ps = prop("p2", "Party Pal", time() + 120, 10, "party")
    P:OnMessage("MFD", ps, "GUILD", "Party Pal-TestRealm")
    check("party: its proposal on the guild channel is ignored", P.Current(), nil)
    P:OnMessage("MFD", ps, "PARTY", "Party Pal-TestRealm")
    check("party: on the party channel it is heard", P.Phase() .. " " .. P.Current().sc, "proposed party")
    check("party: in a raid I cannot propose a party one", (function() Data.db.purges = {}; return select(2, P:Propose("party", 30)) end)(), "You're in a raid. Pick Raid instead.")
    IsInGroup, IsInRaid = nil, nil
    popup:Hide()

    -- the Purge view: the form, sign-up, the one that is on
    Data.db.purges = {}
    pump()
    sent, printed = {}, {}
    SlashCmdList.MARKEDFORDEATH("purge")
    local pane = P.Pane()
    check("view: /mfd purge opens it", pane and pane:IsShown(), true)
    check("view: the form, with nothing on", pane.form:IsShown() and not pane.run:IsShown(), true)
    check("view: for the guild when not in a group", P.Picked(), "guild")
    pane.form.sizes.party.scripts.OnClick()
    check("view: picking a party I am not in says so", pane.form.who.text, "|cffff5c5cYou're not in a party.|r")
    check("view: Propose dimmed", pane.form.start.alpha, 0.5)
    pane.form.start.scripts.OnClick()
    check("view: and does not propose", P.Current(), nil)
    check("view: the reason not said twice", pane.form.why.text, "")
    pane.form.sizes.guild.scripts.OnClick()
    -- somebody else proposes one while the form is being filled in: it stays up
    P:OnMessage("MFD", prop(time() .. "-Rival", "Rival", time(), 30), "GUILD", "Rival")
    P:Refresh()
    check("view: a proposal coming in leaves the form being filled in", pane.form:IsShown() and not pane.run:IsShown(), true)
    Data.db.purges = {}
    frames.MarkedForDeathPurgeCheck:Hide()
    P:Refresh()
    pane.form.lengths[30].scripts.OnClick()
    check("view: who is asked, and that I start it", pane.form.who.text, "Everyone in your guild with the addon gets a sign-up check. The Purge lasts 30 min.")
    pane.form.start.scripts.OnClick()
    local proposed = P.Current()
    check("view: Propose proposes it: 30 minutes", proposed and proposed.len, 30)
    check("view: now sign-up", pane.run:IsShown() and not pane.form:IsShown(), true)
    check("view: mine: the check comes up, Start and Call it off", chk:IsShown() and chk.yes.label.text .. " / " .. chk.no.label.text, "Start / Cancel")
    check("view: the tab only brings it back", pane.run.main.label.text .. " " .. tostring(pane.run.second:IsShown()), "Show sign-up false")
    P:OnMessage("MFD", "P1;a=in;id=" .. proposed.id .. ";kb=0", "GUILD", "Guild Two-TestRealm")
    P:OnMessage("MFD", "P1;a=no;id=" .. proposed.id, "GUILD", "Opt Outer-TestRealm")
    check("view: who is in and out", pane.run.line.text:find("2 in, 1 out", 1, true) ~= nil, true)
    check("view: the tab lists them", pane.run.rows[3]:IsShown() and pane.run.rows[3].name.text .. " " .. pane.run.rows[3].kb.text, "Opt Outer |cff8c8c94Out|r")
    check("view: and when to start", pane.run.line.text:find("Start within 1m.", 1, true) ~= nil, true)
    check("view: the check too", chk.count.text:find("2 in", 1, true) ~= nil and chk.rows[1].name.text .. "/" .. chk.rows[2].name.text .. "/" .. chk.rows[3].name.text, "Guild Two/Me Myself (you)/Opt Outer")
    chk.close.scripts.OnClick()
    check("view: closing the check", chk:IsShown(), false)
    P:Pump()
    check("view: it stays closed", chk:IsShown(), false)
    pane.run.main.scripts.OnClick()
    check("view: Show the sign-up brings it back", chk:IsShown(), true)
    chk.yes.scripts.OnClick()
    check("view: Start: the countdown", P.Phase(), "countdown")
    check("view: the check gives way to it", chk:IsShown(), false)
    now = now + 11
    P:Refresh()
    check("view: running, mine: Leave and End it early", pane.run.main.label.text .. " / " .. pane.run.second.label.text, "Leave / End early")
    pane.run.second.scripts.OnClick()
    check("view: ending it says so", said("You ended the Purge early."), true)
    P:Pump()
    check("view: tallying", pane.run.line.text .. " " .. tostring(pane.run.main:IsShown()), "Tallying final scores... false")
    now = now + 11
    P:Pump()
    check("view: ended early, the results", pane.run.main:IsShown() and pane.run.main.label.text, "New Purge")
    check("view: ended just now", pane.run.line.text:find("Ended just now.", 1, true) ~= nil, true)
    check("view: and Show results, for those in it", pane.run.second:IsShown() and pane.run.second.label.text, "Show results")
    frames.MarkedForDeathPurgeResults:Hide()
    pane.run.second.scripts.OnClick()
    check("view: Show results brings the standings back", frames.MarkedForDeathPurgeResults:IsShown(), true)
    check("view: ended early: the footer says how long it ran", frames.MarkedForDeathPurgeResults.foot.text:find("1 min, your guild.", 1, true) ~= nil, true)
    frames.MarkedForDeathPurgeResults:Hide()
    pane.run.main.scripts.OnClick()
    check("view: back to the form for a new one", pane.form:IsShown() and pane.form.cancel:IsShown(), true)
    pane.form.cancel.scripts.OnClick()
    check("view: and back to the results", pane.run:IsShown(), true)
    -- somebody else's, from their side: Opt in / Opt out
    Data.db.purges = {}
    P:OnMessage("MFD", prop("v2", "Guild Boss", time() + 120, 60), "GUILD", "Guild Boss-TestRealm")
    P:Refresh()
    P:Pump()
    check("view: theirs: Opt in and Opt out", chk.yes.label.text .. " / " .. chk.no.label.text, "Sign up / Decline")
    chk.no.scripts.OnClick()
    check("view: Decline: the check goes", P.Current().no and chk:IsShown(), false)
    pane.run.main.scripts.OnClick()
    check("view: Show sign-up brings it back, declined", chk:IsShown() and chk.no.label.text, "Declined")
    chk.yes.scripts.OnClick()
    check("view: Opt in", P.Current().me and chk.yes.label.text, "Signed up")
    check("view: no Take over while they are here", chk.take:IsShown(), false)
    P:OnMessage("MFD", "P1;a=drop;id=v2", "GUILD", "Guild Boss-TestRealm")
    P:Refresh()
    check("view: the driver left: Take over", chk.take:IsShown(), true)
    check("view: and says so", chk.left.text:find("Guild Boss is no longer leading. You can take over.", 1, true) ~= nil, true)
    check("view: the tab says so too", pane.run.line.text:find("Guild Boss is no longer leading. You can take over.", 1, true) ~= nil, true)
    chk.take.scripts.OnClick()
    check("view: taken over: Start is mine", chk.yes.label.text .. " / " .. P.Driver(), "Start / Me Myself")
    check("view: the check says I start it now", chk.left.text:find("Start within", 1, true) ~= nil, true)
    check("view: the title says who drives it", pane.run.title.text:find("Proposed by Guild Boss, led by you", 1, true) ~= nil, true)
    -- one on that I am not in: Join
    Data.db.purges = {}
    P:OnMessage("MFD", prop("v3", "Guild Boss", time() - 120, 60, "guild", time() - 60), "GUILD", "Guild Boss-TestRealm")
    P:Refresh()
    check("view: one on I am not in: Join", pane.run.main.label.text, "Join")
    pane.run.main.scripts.OnClick()
    check("view: Join joins", P.Current().me and pane.run.main.label.text, "Leave")
    printed = {}
    SlashCmdList.MARKEDFORDEATH("purge status")
    check("status: where it stands", said("Guild Boss's Purge for your guild (") and said(") - ") and said("You're signed up."), true)
    check("status: without the command list", said("/mfd purge propose"), false)
    h[#h + 1] = { t = time(), k = "k", n = "Kept", w = "w", v = "blow" }
    check("leave: one killing blow", P.Count(), 1)
    SlashCmdList.MARKEDFORDEATH("purge out")
    check("leave: out, after the start, is Leave", P.Current().me == nil and said("You left the Purge."), true)
    now = now + 1
    SlashCmdList.MARKEDFORDEATH("purge join")
    check("leave: back in, the killing blow from before still counts", P.Count(), 1)
    popup:Hide()

    -- several at once: a short one and a long one in the same guild; I am in at most one
    Data.db.purges = {}
    popup:Hide()
    pump()
    sent, printed = {}, {}
    local st2 = time() + 5
    P:OnMessage("MFD", prop("long", "Guild Boss", time() - 5, 120, "guild", st2), "GUILD", "Guild Boss-TestRealm")
    P:OnMessage("MFD", prop("short", "Quick Draw", time(), 15), "GUILD", "Quick Draw-TestRealm")
    check("multi: both kept", P.OnCount(), 2)
    P:Pump()
    check("multi: the check for the one up for sign-up", chk:IsShown() and P.CheckShowing().id, "short")
    chk.yes.scripts.OnClick()
    check("multi: signed up for the short one", P.Mine().id, "short")
    check("multi: no second event at once", select(2, P:OptIn(P.Get("long"))), "You're in Quick Draw's Purge. Leave it first.")
    check("multi: nor proposing one", P.Why("guild"), "You're in Quick Draw's Purge. Leave it first.")
    now = now + 6
    P:Pump()
    check("multi: the invitation to the long one went when I signed up for the short one", popup:IsShown(), false)
    check("multi: no stray chat line", said("function:"), false)
    P:OnMessage("MFD", prop("third", "Late Starter", time() - 60, 30, "guild", time() - 30), "GUILD", "Late Starter-TestRealm")
    P:Pump()
    check("multi: one I can't join now is told in chat", said("Late Starter's Purge for your guild is running") and said("You're in Quick Draw's Purge."), true)
    check("multi: without a popup", popup:IsShown(), false)
    Data.db.purges.third = nil
    SlashCmdList.MARKEDFORDEATH("purge decline")
    check("multi: out of the short one", P.Mine(), nil)
    check("multi: the long one is mine to join now", P:OptIn(P.Get("long")) ~= nil and P.Mine().id, "long")
    P:OnMessage("MFD", "P1;a=in;id=short;kb=0", "GUILD", "Pal A-TestRealm")
    P:OnMessage("MFD", "P1;a=in;id=long;kb=0", "GUILD", "Pal A-TestRealm")
    check("multi: in one means out of the other", (P.Get("short").board["pal a"] == nil) and (P.Get("long").board["pal a"] ~= nil), true)
    -- an ask: each one on gets its answer
    pump()
    sent = {}
    P:OnMessage("MFD", "P1;a=ask", "GUILD", "Late Comer-TestRealm")
    now = now + 10
    P:Pump()
    pump()
    local answered = {}
    for _, m in ipairs(sent) do local i = m.text:match("^P1;a=start;id=([^;]+)") if i then answered[#answered + 1] = i end end
    table.sort(answered)
    check("multi: an ask is answered for each", table.concat(answered, ","), "long,short")
    -- the view: one button each, and New Purge
    SlashCmdList.MARKEDFORDEATH("purge")
    P:Refresh()
    local chips = pane.chips
    check("multi: a button for each, mine first", chips[1]:IsShown() and chips[2]:IsShown() and not chips[3]:IsShown() and chips[1].p.id .. "/" .. chips[2].p.id, "long/short")
    check("multi: and New Purge", pane.new:IsShown(), true)
    check("multi: the view shows mine", pane.p.id, "long")
    chips[2].scripts.OnClick()
    check("multi: a click shows the other", pane.p.id, "short")
    check("multi: in the other one: no Show sign-up", pane.run.main:IsShown(), false)
    check("multi: and it says why", pane.run.line.text:find("You're in Guild Boss's Purge.", 1, true) ~= nil, true)
    pane.new.scripts.OnClick()
    check("multi: New Purge: the form, and why not now", pane.form:IsShown() and pane.form.who.text:find("Leave it first", 1, true) ~= nil, true)
    printed = {}
    SlashCmdList.MARKEDFORDEATH("purge status")
    check("multi: status lists both", said("Guild Boss's Purge for your guild") and said("Quick Draw's Purge for your guild"), true)
    popup:Hide()

    -- signed up: a way back out (Withdraw) until it starts
    do
        Data.db.purges = {}
        popup:Hide()
        pump()
        sent, printed = {}, {}
        P:OnMessage("MFD", prop("wd", "Guild Boss", time(), 30), "GUILD", "Guild Boss-TestRealm")
        local wp = P.Get("wd")
        P:Pump()
        check("withdraw: before signing up the check says Decline", chk:IsShown() and chk.no.label.text, "Decline")
        chk.yes.scripts.OnClick()
        check("withdraw: signed up, the check offers Withdraw", wp.me and chk.no.label.text, "Withdraw")
        chk.no.scripts.OnClick()
        check("withdraw: Withdraw takes me out", wp.me == nil and wp.no == true, true)
        check("withdraw: and says so", said("You withdrew from the Purge."), true)
        check("withdraw: the check goes", chk:IsShown(), false)
        pump()
        local told = false
        for _, m in ipairs(sent) do if m.text == "P1;a=no;id=wd" then told = true end end
        check("withdraw: the others are told", told, true)
        -- the tab: sign up again from the check it brings back, then Withdraw there
        P.Select("wd")
        P:Refresh()
        check("withdraw: withdrawn: the tab offers the check", pane.run.main.label.text, "Show sign-up")
        pane.run.main.scripts.OnClick()
        check("withdraw: which comes back", chk:IsShown() and chk.yes.label.text, "Sign up")
        chk.yes.scripts.OnClick()
        P:Refresh()
        check("withdraw: signed up again: the tab offers Withdraw", wp.me and pane.run.main.label.text, "Withdraw")
        check("withdraw: and Show sign-up beside it", pane.run.second:IsShown() and pane.run.second.label.text, "Show sign-up")
        pane.run.main.scripts.OnClick()
        check("withdraw: the tab's Withdraw takes me out", wp.me, nil)
        SlashCmdList.MARKEDFORDEATH("purge signup")
        printed = {}
        SlashCmdList.MARKEDFORDEATH("purge withdraw")
        check("withdraw: /mfd purge withdraw", wp.me == nil and said("You withdrew from the Purge."), true)
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
    end

    -- race hunts: a Purge on one race, the most in the time or the first to a goal
    do
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        pump()
        local factionWas = me.faction
        me.faction = "Horde"
        check("hunt: each race, many of them", P.ShortName({ race = "Gnome" }) .. " / " .. P.ShortName({ race = "Night Elf", rf = "NightElf" }), "Gnomes / Night Elves")
        check("hunt: called Pest Control: its name", P.Name({ race = "Gnome" }), "Pest Control: Gnomes")
        check("hunt: one without a name of its own", P.Name({ race = "Vulpera" }), "Pest Control: Vulpera")
        check("hunt: a Purge is still The Purge", P.Name({}), "The Purge")
        check("hunt: the rules say who", P.Rules({ race = "Dwarf", goal = 10 }), "The first to 10 killing blows on dwarves wins.")
        -- the races on offer: the other side's, then any other race met
        Data.db.players["sky one"] = { name = "Sky One", race = "High Order Skyborne", faction = "Alliance", kills = 1, deaths = 0, log = {} }
        local names = {}
        for _, r in ipairs(P.Races()) do names[#names + 1] = r[2] end
        check("hunt: the other side's races, then others met", table.concat(names, ","), "Human,Dwarf,Night Elf,Gnome,High Order Skyborne")
        check("hunt: and its name", P.ShortName({ race = "High Order Skyborne" }), "High Order Skyborne")
        -- the same race, recorded with and without its token: once, by its token
        Data.db.players["sky two"] = { name = "Sky Two", race = "High Order Skyborne", raceFile = "Skyborne", faction = "Alliance", kills = 1, deaths = 0, log = {} }
        Data.db.players["sky three"] = { name = "Sky Three", race = "High Order Skyborne", faction = "Alliance", kills = 0, deaths = 1, log = {} }
        local sky = {}
        for _, r in ipairs(P.Races()) do if r[2] == "High Order Skyborne" then sky[#sky + 1] = r[1] end end
        check("hunt: a race met with and without its token is on offer once", table.concat(sky, ","), "Skyborne")
        -- the same token under a shorter name: still once
        Data.db.players["sky four"] = { name = "Sky Four", race = "Skyborne", raceFile = "Skyborne", faction = "Alliance", kills = 1, deaths = 0, log = {} }
        local tokens = 0
        for _, r in ipairs(P.Races()) do if r[1] == "Skyborne" then tokens = tokens + 1 end end
        check("hunt: one token under two names is on offer once", tokens, 1)
        Data.db.players["sky one"], Data.db.players["sky two"], Data.db.players["sky three"], Data.db.players["sky four"] = nil, nil, nil, nil
        -- over the wire
        local hm = P.Decode("P1;a=start;id=h1;by=Hunt Boss;sc=guild;len=15;at=" .. time() .. ";race=Gnome;rf=Gnome;goal=5")
        check("hunt: decodes its race and goal", hm.race .. " " .. hm.rf .. " " .. hm.goal, "Gnome Gnome 5")
        check("hunt: and encodes them", P.Encode("start", { id = "x", by = "Me", sc = "guild", len = 15, at = 1, race = "Gnome", rf = "Gnome", goal = 5 }):find(";race=Gnome;rf=Gnome;goal=5", 1, true) ~= nil, true)
        -- proposing one: /mfd hunt propose
        printed, sent = {}, {}
        SlashCmdList.MARKEDFORDEATH("hunt propose night elf first 5 guild 30")
        local hp = P.Mine()
        check("hunt: proposed from the command", hp and (hp.race .. "/" .. tostring(hp.rf) .. "/" .. hp.goal .. "/" .. hp.len), "Night Elf/NightElf/5/30")
        check("hunt: it says so by name", said("You proposed Pest Control: Night Elves for your guild"), true)
        check("hunt: on its own tab", P.OnCount(nil, "hunt") .. " " .. P.OnCount(nil, "purge") .. " " .. #P.ShownList(nil, "purge"), "1 0 0")
        check("hunt: the one-event limit covers it", P.Why("guild"), "You're in your Pest Control: Night Elves. Leave it first.")
        SlashCmdList.MARKEDFORDEATH("hunt cancel")
        Data.db.purges = {}
        -- someone else's, first to 5 gnomes
        P:OnMessage("MFD", "P1;a=start;id=h1;by=Hunt Boss;sc=guild;len=15;at=" .. time() .. ";race=Gnome;rf=Gnome;goal=5", "GUILD", "Hunt Boss-TestRealm")
        local g = P.Get("h1")
        P:Pump()
        check("hunt: the check names it", chk:IsShown() and chk.title.text:find("PEST CONTROL: GNOMES", 1, true) ~= nil, true)
        check("hunt: and says how it is won", chk.sub.text:find("The first to 5 killing blows on gnomes wins.", 1, true) ~= nil, true)
        chk.yes.scripts.OnClick()
        P:OnMessage("MFD", "P1;a=in;id=h1;kb=0", "GUILD", "Hunt Boss-TestRealm")
        P:OnMessage("MFD", "P1;a=start;id=h1;by=Hunt Boss;sc=guild;len=15;at=" .. g.at .. ";race=Gnome;rf=Gnome;goal=5;s=" .. (time() + 10) .. ";e=" .. (time() + 10 + 900), "GUILD", "Hunt Boss-TestRealm")
        now = now + 11
        P:Pump()
        check("hunt: it runs", P.Phase(g), "running")
        -- only gnomes count
        local h = Data.db.history
        h[#h + 1] = { t = time(), k = "k", n = "Gnome One", rf = "Gnome", rc = "Gnome", w = "w", v = "blow" }
        h[#h + 1] = { t = time(), k = "k", n = "Human One", rf = "Human", rc = "Human", w = "w", v = "blow" }
        h[#h + 1] = { t = time(), k = "k", n = "Gnome Two", rc = "Gnome", w = "w", v = "blow" } -- (from before the token was kept)
        check("hunt: only killing blows on that race count", P.Count(g), 2)
        -- someone gets there: it is over, for everyone
        printed = {}
        P:OnMessage("MFD", "P1;a=in;id=h1;kb=5", "GUILD", "Hunt Boss-TestRealm")
        check("hunt: the first to the goal ends it", P.Phase(g), "over")
        check("hunt: and wins it", P.Result(g), "Pest Control: Gnomes is over. Hunt Boss got there first with 5 killing blows.")
        check("hunt: I am told", said("Hunt Boss got 5 killing blows on gnomes first. Pest Control: Gnomes is over."), true)
        -- or I get there myself
        Data.db.purges = {}
        P:OnMessage("MFD", "P1;a=start;id=h2;by=Hunt Boss;sc=guild;len=15;at=" .. (time() - 30) .. ";race=Gnome;rf=Gnome;goal=2;s=" .. (time() - 20) .. ";e=" .. (time() - 20 + 900), "GUILD", "Hunt Boss-TestRealm")
        local g2 = P.Get("h2")
        P:OptIn(g2)
        g2.jt = time() - 20
        h[#h + 1] = { t = time(), k = "k", n = "Gnome Three", rf = "Gnome", w = "w", v = "blow" }
        h[#h + 1] = { t = time(), k = "k", n = "Gnome Four", rf = "Gnome", w = "w", v = "blow" }
        now = now + 1
        P:Pump()
        check("hunt: my own goal ends it", P.Phase(g2) == "over" and g2.won, "Me Myself")
        -- out of time before anyone got there: the most wins, and it says nobody got there
        check("hunt: nobody got to the goal", P.Winner({ goal = 10, board = { ["a b"] = { name = "A B", kb = 7 } } }), "Nobody got to 10. A B wins with 7 killing blows.")
        -- the tab: Race Hunt, with its form
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("hunt")
        P:Refresh()
        check("hunt: /mfd hunt opens its tab, the form", P.ViewKind() .. " " .. tostring(pane.form:IsShown()), "hunt true")
        check("hunt: a button per race", pane.form.targets[1]:IsShown() and pane.form.targets[1].label.text, "Human")
        pane.form.targets[4].scripts.OnClick()
        pane.form.wins.goal.scripts.OnClick()
        check("hunt: first to: how many", pane.form.goals[10]:IsShown(), true)
        check("hunt: the form says what it is", pane.form.who.text:find("Gnomes ends when someone gets there", 1, true) ~= nil, true)
        pane.form.start.scripts.OnClick()
        local mine = P.Mine()
        check("hunt: proposed from the form", mine and mine.race .. " " .. mine.goal, "Gnome 10")
        check("hunt: the view shows it", pane.run.title.text:find("Gnomes", 1, true) ~= nil and pane.new.label.text, "New Pest Control")
        SlashCmdList.MARKEDFORDEATH("hunt cancel")
        P.SetKind("purge")
        P.PickWin("most")
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        if P.ResultsFrame() then P.ResultsFrame():Hide() end
        me.faction = factionWas
    end

    -- the Purge and race hunts read alike, each in its own words; and the race
    -- hunt's target button
    do
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        pump()
        local factionWas = me.faction
        me.faction = "Horde"
        -- never my own side's races, even one met without a faction on record
        Data.db.players["orc met"] = { name = "Orc Met", race = "Orc", raceFile = "Orc", kills = 1, deaths = 0, log = {} }
        Data.db.players["horde sky"] = { name = "Horde Sky", race = "High Order Skyborne", faction = "Horde", kills = 1, deaths = 0, log = {} }
        local names = {}
        for _, r in ipairs(P.Races()) do names[#names + 1] = r[2] end
        check("kinds: only the other side's races", table.concat(names, ","), "Human,Dwarf,Night Elf,Gnome")
        Data.db.players["orc met"], Data.db.players["horde sky"] = nil, nil
        me.faction = nil
        check("kinds: no faction known, no races to hunt", #P.Races(), 0)
        me.faction = "Horde"
        -- each kind in its own words
        check("kinds: no hunt on", (function() printed = {}; SlashCmdList.MARKEDFORDEATH("pest leave"); return said("No Pest Control is on.") end)(), true)
        check("kinds: no Purge on", (function() printed = {}; SlashCmdList.MARKEDFORDEATH("purge leave"); return said("No Purge is on.") end)(), true)
        check("kinds: the terms", P.Terms({ len = 60, goal = 10 }) .. " / " .. P.Terms({ len = 90 }), "1 hour, first to 10 / 90 min")
        -- a command for one kind leaves the other kind's alone
        SlashCmdList.MARKEDFORDEATH("purge propose guild 30")
        local pp = P.Mine()
        printed = {}
        SlashCmdList.MARKEDFORDEATH("pest cancel")
        check("kinds: /mfd pest cancel does not touch my Purge", P.Phase(pp) == "proposed" and said("No Pest Control is on."), true)
        printed = {}
        SlashCmdList.MARKEDFORDEATH("hunt cancel")
        check("kinds: /mfd hunt is still Pest Control", said("No Pest Control is on."), true)
        check("kinds: a hunt while in a Purge", P.Why("guild", "hunt"), "You're in your Purge. Leave it first.")
        SlashCmdList.MARKEDFORDEATH("purge cancel")
        Data.db.purges = {}
        -- someone's hunt I'm told of in chat points to /mfd hunt
        printed = {}
        P:OnMessage("MFD", "P1;a=start;id=k1;by=Hunt Boss;sc=guild;len=60;at=" .. time() .. ";race=Gnome;rf=Gnome;goal=10", "GUILD", "Hunt Boss-TestRealm")
        P:Pump()
        check("kinds: the proposal says its terms", said("Hunt Boss has proposed Pest Control: Gnomes for your guild (1 hour, first to 10)."), true)
        chk.close.scripts.OnClick()
        check("kinds: closing the check points to its own command", said("Type /mfd pest to reopen it."), true)
        -- the goal reached, heard only from the leader: the same line as when the count comes
        chk.yes.scripts.OnClick()
        local k1 = P.Get("k1")
        P:OnMessage("MFD", "P1;a=in;id=k1;kb=0", "GUILD", "Hunt Boss-TestRealm")
        P:OnMessage("MFD", "P1;a=start;id=k1;by=Hunt Boss;sc=guild;len=60;at=" .. k1.at .. ";race=Gnome;rf=Gnome;goal=10;s=" .. (time() + 10) .. ";e=" .. (time() + 10 + 3600), "GUILD", "Hunt Boss-TestRealm")
        now = now + 11
        P:Pump()

        -- the target button: up while I'm in a running hunt, gnomes only
        local HT = ns.HuntTarget
        HT:Init()
        local hb = HT.Button()
        check("target: up during the hunt", hb.shown and hb.alpha, 1)
        Track.recent["gnome near"] = { name = "Gnome Near", race = "Gnome", raceFile = "Gnome", class = "ROGUE", t = GetTime() }
        Track.recent["gnome far"] = { name = "Gnome Far", race = "Gnome", raceFile = "Gnome", t = GetTime() - 100 }
        Track.recent["gnome corpse"] = { name = "Gnome Corpse", race = "Gnome", raceFile = "Gnome", t = GetTime(), dead = true }
        Track.recent["human near"] = { name = "Human Near", race = "Human", raceFile = "Human", t = GetTime() }
        Data.db.players["gnome known"] = { name = "Gnome Known", race = "Gnome", raceFile = "Gnome", kills = 2, deaths = 0, lastKill = time() - 999, log = {} }
        HT:Refresh()
        local all = table.concat(hb.steps or {}, "\n")
        check("target: press 1 goes to the gnome in sight", hb.attrs["macro-1"]:match("\n/targetexact ([^\n]+)"), "Gnome Near")
        check("target: the others of that race follow", all:find("Gnome Far", 1, true) ~= nil and all:find("Gnome Known", 1, true) ~= nil, true)
        check("target: never another race", all:find("Human Near", 1, true), nil)
        check("target: never just the nearest enemy", all:find("/targetenemyplayer", 1, true), nil)
        check("target: a corpse is not in sight", hb.text.text, "|cffff4040GNOMES|r  Gnome Near")
        check("target: a key for it", _G["BINDING_NAME_CLICK MarkedForDeathHuntButton:LeftButton"], "Pest Control / Guild War: target them")
        Track.recent["gnome near"].t = GetTime() - 60
        HT:Refresh()
        check("target: none in sight: it scans", hb.text.text, "|cffff4040GNOMES|r  No gnomes in sight: click to scan")
        -- the leader says someone got there
        printed = {}
        P:OnMessage("MFD", "P1;a=stop;id=k1;r=goal", "GUILD", "Hunt Boss-TestRealm")
        check("kinds: the goal reached, said one way", said("Someone got 10 killing blows on gnomes first. Pest Control: Gnomes is over."), true)
        HT:Refresh()
        check("target: gone once it is over", hb.shown, false)
        for _, k in ipairs({ "gnome near", "gnome far", "gnome corpse", "human near" }) do Track.recent[k] = nil end
        Data.db.players["gnome known"] = nil

        -- the form: only the row for how it is won
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("hunt")
        P:Refresh()
        local f = pane.form
        f.wins.most.scripts.OnClick()
        check("form: most in the time: its duration, no count", f.lengths[60]:IsShown() and not f.goals[10]:IsShown(), true)
        f.wins.goal.scripts.OnClick()
        check("form: first to: its count, no duration", f.goals[10]:IsShown() and not f.lengths[60]:IsShown() and not f.labels.length:IsShown(), true)
        check("form: first to says when it ends", f.who.text:find("ends when someone gets there, or after 3 hours", 1, true) ~= nil, true)
        f.start.scripts.OnClick()
        check("form: first to runs at most 3 hours", P.Mine() and P.Mine().len, 180)
        SlashCmdList.MARKEDFORDEATH("hunt cancel")
        P.SetKind("purge")
        P.PickWin("most")
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        if P.ResultsFrame() then P.ResultsFrame():Hide() end
        me.faction = factionWas
    end

    -- Guild War: a Purge on one enemy guild's members
    do
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        pump()
        local factionWas = me.faction
        me.faction = "Horde"
        local w = { guild = "Gank Squad", goal = 5 }
        check("war: its name", P.Name(w) .. " / " .. P.ShortName(w), "Guild War: <Gank Squad> / <Gank Squad>")
        check("war: its rules", P.Rules(w), "The first to 5 killing blows on members of <Gank Squad> wins.")
        check("war: its kind", P.Kind(w), "war")
        -- over the wire
        local wm = P.Decode("P1;a=start;id=w1;by=War Boss;sc=guild;len=60;at=" .. time() .. ";gw=Gank Squad;goal=5")
        check("war: decodes its guild and goal", wm.guild .. " " .. wm.goal, "Gank Squad 5")
        check("war: and encodes them", P.Encode("start", { id = "x", by = "Me", sc = "guild", len = 15, at = 1, guild = "Gank Squad", goal = 5 }):find(";gw=Gank Squad;goal=5", 1, true) ~= nil, true)
        -- older copies of the addon read P1 only: a Guild War, Turf War or Last One Standing starts as P2,
        -- so they don't take it for a Purge; The Purge and Pest Control stay P1 for them
        local function v(p) return P.Encode("start", p):sub(1, 3) end
        local base = { id = "x", by = "Me", sc = "guild", len = 15, at = 1 }
        local function with(k, val) local t = {} for a, b in pairs(base) do t[a] = b end t[k] = val return t end
        check("versions: new kinds start as P2", v(with("guild", "G")) .. v(with("zone", "Z")) .. v(with("lms", true)), "P2;P2;P2;")
        check("versions: the old kinds stay P1", v(base) .. v(with("race", "Gnome")), "P1;P1;")
        check("versions: and P2 is read", P.Decode(P.Encode("start", with("guild", "Gank Squad"))).guild, "Gank Squad")
        check("versions: a guild with a ; in it can't split the message", P.Decode(P.Encode("start", with("guild", "Gank;Squad"))).guild, "GankSquad")
        check("war: a goal alone is no war", P.Decode("P1;a=start;id=w1;by=War Boss;sc=guild;len=60;at=1;goal=5").goal, nil)
        -- the guilds on offer: those met in fights, not my side's
        local h = Data.db.history
        local hn = #h
        Data.db.players["ganker one"] = { name = "Ganker One", guild = "Gank Squad", faction = "Alliance", kills = 0, deaths = 2, log = {} }
        Data.db.players["horde pal"] = { name = "Horde Pal", guild = "Friendly Guild", faction = "Horde", kills = 0, deaths = 1, log = {} }
        h[#h + 1] = { t = time() - 100, k = "d", n = "Ganker One", g = "Gank Squad", w = "w" }
        h[#h + 1] = { t = time() - 90, k = "d", n = "Ganker One", g = "Gank Squad", w = "w" }
        h[#h + 1] = { t = time() - 80, k = "d", n = "Horde Pal", g = "Friendly Guild", w = "w" }
        local gs = {}
        for _, g in ipairs(P.EnemyGuilds()) do gs[#gs + 1] = g[1] end
        check("war: the enemy guilds fought", table.concat(gs, ","), "Gank Squad")
        check("war: a guild named by part of its name", P.GuildNamed("gank"), "Gank Squad")
        check("war: one never met, as typed", P.GuildNamed("Other Lot"), "Other Lot")
        -- proposing one: /mfd war propose
        printed = {}
        SlashCmdList.MARKEDFORDEATH("war propose gank first 3 guild 30")
        local wp = P.Mine()
        check("war: proposed from the command", wp and (wp.guild .. "/" .. wp.goal .. "/" .. wp.len .. "/" .. wp.sc), "Gank Squad/3/30/guild")
        check("war: it says so by name", said("You proposed Guild War: <Gank Squad> for your guild"), true)
        check("war: on its own tab", P.OnCount(nil, "war") .. " " .. P.OnCount(nil, "hunt") .. " " .. P.OnCount(nil, "purge"), "1 0 0")
        check("war: the one-event limit covers it", P.Why("guild", "hunt"), "You're in your Guild War: <Gank Squad>. Leave it first.")
        printed = {}
        SlashCmdList.MARKEDFORDEATH("pest cancel")
        check("war: /mfd pest leaves it alone", P.Phase(wp) == "proposed" and said("No Pest Control is on."), true)
        SlashCmdList.MARKEDFORDEATH("war cancel")
        check("war: /mfd war cancel ends it", P.Phase(wp), "off")
        Data.db.purges = {}
        -- who it is for before the name, and a name with "first" in it
        SlashCmdList.MARKEDFORDEATH("war propose guild Gank Squad 30")
        wp = P.Mine()
        check("war: who it is for, before the name", wp and (wp.guild .. "/" .. wp.sc), "Gank Squad/guild")
        SlashCmdList.MARKEDFORDEATH("war cancel")
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("war propose First Strike first 5")
        wp = P.Mine()
        check("war: \"first\" in a name is part of it; \"first 5\" is the goal", wp and (wp.guild .. "/" .. tostring(wp.goal)), "First Strike/5")
        SlashCmdList.MARKEDFORDEATH("war cancel")
        Data.db.purges = {}
        printed = {}
        SlashCmdList.MARKEDFORDEATH("war propose target")
        check("war: no enemy target, no war", said("Target a member of an enemy guild first."), true)
        -- only its members count
        P:OnMessage("MFD", "P1;a=start;id=w2;by=War Boss;sc=guild;len=60;at=" .. (time() - 30) .. ";gw=Gank Squad;s=" .. (time() - 20) .. ";e=" .. (time() - 20 + 3600), "GUILD", "War Boss-TestRealm")
        local w2 = P.Get("w2")
        P:OptIn(w2)
        w2.jt = time() - 20
        h[#h + 1] = { t = time(), k = "k", n = "Ganker One", g = "Gank Squad", w = "w", v = "blow" }
        h[#h + 1] = { t = time() - 5, k = "k", n = "Ganker Two", g = "gank squad", w = "w", v = "blow" }
        h[#h + 1] = { t = time(), k = "k", n = "Some One", g = "Other Lot", w = "w", v = "blow" }
        h[#h + 1] = { t = time(), k = "k", n = "No Guild", g = false, w = "w", v = "blow" }
        check("war: only killing blows on its members count", P.Count(w2), 2)
        -- its target button: members of that guild only
        local HT = ns.HuntTarget
        HT:Init()
        P:Pump()
        local hb = HT.Button()
        Track.recent["ganker near"] = { name = "Ganker Near", guild = "Gank Squad", t = GetTime() }
        Track.recent["other near"] = { name = "Other Near", guild = "Other Lot", t = GetTime() }
        HT:Refresh()
        local all = table.concat(hb.steps or {}, "\n")
        check("war: the target button is up", hb.shown and hb.alpha, 1)
        check("war: it targets its members", hb.attrs["macro-1"]:match("\n/targetexact ([^\n]+)"), "Ganker Near")
        check("war: and members on record", all:find("Ganker One", 1, true) ~= nil, true)
        check("war: never anyone else", all:find("Other Near", 1, true), nil)
        check("war: the button names the guild", hb.text.text, "|cffff4040<GANK SQUAD>|r  Ganker Near")
        Track.recent["ganker near"], Track.recent["other near"] = nil, nil
        SlashCmdList.MARKEDFORDEATH("war leave")
        Data.db.purges = {}
        HT:Refresh()
        -- the tab: the guilds fought, picked from Enemies > Guilds
        ns.Purge.Pick("war", "Faraway Guild")
        ns.Purge.NewForm("war")
        ns.UI:ShowPurge(nil, "war")
        P:Refresh()
        local f = pane.form
        local box = f.combo
        check("war: the form, with the guild picked first in its box", P.ViewKind() .. " " .. tostring(f:IsShown()) .. " " .. box.text, "war true Faraway Guild")
        check("war: no buttons for guilds", f.targets[1] == nil or not f.targets[1]:IsShown(), true)
        box.scripts.OnEditFocusGained(box)
        local listed = {}
        for _, it in ipairs(box.list.items) do listed[#listed + 1] = it[2] end
        check("war: the box lists the guilds fought", box.list:IsShown() and table.concat(listed, ","):find("Faraway Guild,", 1, true) == 1
            and table.concat(listed, ","):find("Gank Squad", 1, true) ~= nil, true)
        box:SetText("squ")
        box.scripts.OnTextChanged(box, true)
        check("war: typing narrows the list, and what is typed comes last", #box.list.items .. " " .. box.list.items[1][2] .. " / " .. box.list.items[2][2], '2 Gank Squad / Use "squ"')
        box.scripts.OnArrowPressed(box, "DOWN")
        box.scripts.OnArrowPressed(box, "DOWN")
        check("war: the arrows stay on the list", box.list.at, 2)
        box.scripts.OnArrowPressed(box, "UP")
        check("war: its row is called Guild", f.labels.target.text, "Guild")
        check("war: it can be won by a count", f.wins.goal:IsShown(), true)
        box.scripts.OnEnterPressed(box)
        check("war: Enter picks it, and the list closes", box.text .. " " .. tostring(box.list:IsShown()), "Gank Squad false")
        f.wins.most.scripts.OnClick()
        check("war: the form says what counts", f.intro.text, "Whoever gets the most killing blows on members of <Gank Squad> wins. Only killing blows on its members count.")
        f.start.scripts.OnClick()
        check("war: proposed from the form", P.Mine() and P.Mine().guild, "Gank Squad")
        -- a guild not met: typed in whole, it is picked as typed
        SlashCmdList.MARKEDFORDEATH("war cancel")
        ns.Purge.NewForm("war")
        P:Refresh()
        box.scripts.OnEditFocusGained(box)
        box:SetText("Never Met Them")
        box.scripts.OnTextChanged(box, true)
        check("war: nothing on the list says Enter takes what is typed", #box.list.items .. " " .. box.list.none.text, '0 Enter: "Never Met Them"')
        box.scripts.OnEnterPressed(box)
        check("war: and Enter takes it", P.PickedTarget("war")[1], "Never Met Them")
        box.scripts.OnEditFocusGained(box)
        box.scripts.OnEscapePressed(box)
        check("war: Escape puts back the pick", box.text, "Never Met Them")
        -- typed in part of a guild met, but meaning another: the last row takes it as typed
        box.scripts.OnEditFocusGained(box)
        box:SetText("Gank")
        box.scripts.OnTextChanged(box, true)
        local last = box.list.items[#box.list.items]
        check("war: some go with it, and the last row takes what is typed", #box.list.items .. " " .. last[2], '2 Use "Gank"')
        box.scripts.OnArrowPressed(box, "DOWN")
        box.scripts.OnEnterPressed(box)
        check("war: picked as typed", P.PickedTarget("war")[1], "Gank")
        box:SetText("gank squad")
        box.scripts.OnTextChanged(box, true)
        check("war: no such row when it is on the list already", #box.list.items, 1)
        ns.Purge.Pick("war", "Gank Squad")
        check("filter: word starts first, then inside", (function()
            local out = {}
            for _, it in ipairs(ns.UI.Filter({ { 1, "Tarren Mill" }, { 2, "Southshore" }, { 3, "The Shore" } }, "shore")) do out[#out + 1] = it[2] end
            return table.concat(out, ",")
        end)(), "The Shore,Southshore")
        check("war: the New button says Guild War", pane.new.label.text, "New Guild War")
        SlashCmdList.MARKEDFORDEATH("war cancel")
        ns.Purge.Pick("war", nil)
        -- no guild met: the form says how to get one
        while #h > hn do table.remove(h) end
        Data.db.players["ganker one"], Data.db.players["horde pal"] = nil, nil
        Data.db.purges = {}
        P:Refresh()
        check("war: none met yet", f.intro.text:find("type one's name in the box", 1, true) ~= nil and f.who.text:find("No enemy guild picked yet.", 1, true) ~= nil, true)
        P.SetKind("purge")
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        me.faction = factionWas
    end

    -- Turf War: only killing blows in one place count
    do
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        pump()
        local t = { zone = "Tarren Mill", goal = 10 }
        check("turf: its name", P.Name(t) .. " / " .. P.ShortName(t) .. " / " .. P.Kind(t), "Turf War: Tarren Mill / Tarren Mill / turf")
        check("turf: its rules", P.Rules(t) .. " " .. P.Rules({ zone = "Tarren Mill" }), "The first to 10 killing blows in Tarren Mill wins. Whoever gets the most killing blows in Tarren Mill wins.")
        check("turf: over the wire", P.Decode("P1;a=start;id=t1;by=Boss;sc=guild;len=60;at=1;tz=Tarren Mill;goal=10").zone, "Tarren Mill")
        check("turf: and back", P.Encode("start", { id = "x", by = "Me", sc = "guild", len = 15, at = 1, zone = "Tarren Mill" }):find(";tz=Tarren Mill", 1, true) ~= nil, true)
        -- a kill there: by its sub zone, or a whole zone
        check("turf: a kill in that place", P.InPlace(t, "Tarren Mill, Hillsbrad Foothills"), true)
        check("turf: or elsewhere", P.InPlace(t, "Southshore, Hillsbrad Foothills"), false)
        check("turf: a whole zone", P.InPlace({ zone = "Hillsbrad Foothills" }, "Southshore, Hillsbrad Foothills"), true)
        -- the places on offer: where I am, then where I have fought most
        local kept = Data.db.history
        Data.db.history = {
            { t = time() - 300, k = "k", n = "A", w = "w", z = "Tarren Mill, Hillsbrad Foothills" },
            { t = time() - 200, k = "d", n = "B", w = "w", z = "Tarren Mill, Hillsbrad Foothills" },
            { t = time() - 100, k = "k", n = "C", w = "w", z = "Southshore, Hillsbrad Foothills" },
            { t = time() - 50, k = "k", n = "D", w = "b", z = "Warsong Gulch" },
        }
        local names = {}
        for _, pl in ipairs(P.Places()) do names[#names + 1] = pl[1] end
        check("turf: here, then where I fought most (world only)", table.concat(names, ","), "Nesingwary's Expedition,Tarren Mill,Southshore")
        -- proposed from the command
        printed = {}
        SlashCmdList.MARKEDFORDEATH("turf propose tarren first 5 raid")
        check("turf: a place I fought in, by part of its name; the group stays apart", said("You're not in a raid."), true)
        SlashCmdList.MARKEDFORDEATH("turf propose tarren first 5 guild 30")
        local tp = P.Mine()
        check("turf: proposed from the command", tp and (tp.zone .. "/" .. tp.goal .. "/" .. tp.len), "Tarren Mill/5/30")
        SlashCmdList.MARKEDFORDEATH("turf cancel")
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("turf propose here")
        check("turf: here", P.Mine() and P.Mine().zone, "Nesingwary's Expedition")
        SlashCmdList.MARKEDFORDEATH("turf cancel")
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("turf propose hillsbrad")
        check("turf: a whole zone, by part of its name", P.Mine() and P.Mine().zone, "Hillsbrad Foothills")
        SlashCmdList.MARKEDFORDEATH("turf cancel")
        Data.db.purges = {}
        printed = {}
        SlashCmdList.MARKEDFORDEATH("turf propose nowhere i've been")
        check("turf: a place never fought in: as typed, and said so", (P.Mine() and P.Mine().zone or "") .. " " .. tostring(said("only kills in a place of exactly that name will count")), "nowhere i've been true")
        SlashCmdList.MARKEDFORDEATH("turf cancel")
        Data.db.purges = {}
        -- only killing blows there count
        P:OnMessage("MFD", "P1;a=start;id=t2;by=Turf Boss;sc=guild;len=60;at=" .. (time() - 30) .. ";tz=Tarren Mill;s=" .. (time() - 20) .. ";e=" .. (time() - 20 + 3600), "GUILD", "Turf Boss-TestRealm")
        local tg = P.Get("t2")
        P:OptIn(tg)
        tg.jt = time() - 20
        local h = Data.db.history
        h[#h + 1] = { t = time(), k = "k", n = "E", w = "w", v = "blow", z = "Tarren Mill, Hillsbrad Foothills" }
        h[#h + 1] = { t = time(), k = "k", n = "F", w = "w", v = "blow", z = "Southshore, Hillsbrad Foothills" }
        check("turf: only killing blows there count", P.Count(tg), 1)
        SlashCmdList.MARKEDFORDEATH("turf leave")
        -- the tab
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("turf")
        P:Refresh()
        local f = pane.form
        local tb = f.combo
        tb.scripts.OnEditFocusGained(tb)
        check("turf: its tab, the places", P.ViewKind() .. " " .. f.labels.target.text .. " " .. tb.list.items[1][2] .. " / " .. tb.list.items[2][2] .. " / " .. tb.list.items[3][2], "turf Place Nesingwary's Expedition (here) / Stranglethorn Vale / Tarren Mill")
        local zones = {}
        for _, it in ipairs(tb.list.items) do zones[it[1]] = true end
        check("turf: the zones too", zones["Stranglethorn Vale"] and zones["Hillsbrad Foothills"] or false, true)
        tb.list.rows[3].scripts.OnClick()
        f.wins.most.scripts.OnClick()
        check("turf: the form says what counts", f.intro.text, "Whoever gets the most killing blows in Tarren Mill wins. Only killing blows there count.")
        f.start.scripts.OnClick()
        check("turf: proposed from the form", P.Mine() and P.Mine().zone, "Tarren Mill")
        SlashCmdList.MARKEDFORDEATH("turf cancel")
        Data.db.history = kept
        P.Pick("turf", nil)
        P.SetKind("purge")
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
    end

    -- Last One Standing: die to an enemy player and you're out; the last one standing wins
    do
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        pump()
        local l = { lms = true }
        check("last: its name", P.Name(l) .. " / " .. P.ShortName(l) .. " / " .. P.Kind(l), "Last One Standing / Last Standing / lms")
        check("last: over the wire", P.Decode("P1;a=start;id=l1;by=Boss;sc=guild;len=60;at=1;lms=1").lms, true)
        check("last: and back", P.Encode("start", { id = "x", by = "Me", sc = "guild", len = 15, at = 1, lms = true }):find(";lms=1", 1, true) ~= nil, true)
        check("last: when someone went out", P.Decode("P1;a=in;id=l1;kb=2;x=12345").x, 12345)
        -- proposed from the command
        printed = {}
        SlashCmdList.MARKEDFORDEATH("last propose guild 30")
        local lp = P.Mine()
        check("last: proposed from the command", lp and lp.lms and P.Kind(lp) .. " " .. lp.len, "lms 30")
        check("last: says so", said("You proposed Last One Standing for your guild (30 min)."), true)
        SlashCmdList.MARKEDFORDEATH("last cancel")
        Data.db.purges = {}
        -- someone else's, running, with me and two more in it
        local s0 = time() - 20
        P:OnMessage("MFD", "P1;a=start;id=l2;by=Last Boss;sc=guild;len=60;at=" .. (s0 - 30) .. ";lms=1", "GUILD", "Last Boss-TestRealm")
        local lg = P.Get("l2")
        P:OptIn(lg)
        P:OnMessage("MFD", "P1;a=in;id=l2;kb=0", "GUILD", "Last Boss-TestRealm")
        P:OnMessage("MFD", "P1;a=in;id=l2;kb=0", "GUILD", "Wren-TestRealm")
        P:OnMessage("MFD", "P1;a=start;id=l2;by=Last Boss;sc=guild;len=60;at=" .. (s0 - 30) .. ";lms=1;s=" .. s0 .. ";e=" .. (s0 + 3600), "GUILD", "Last Boss-TestRealm")
        P:Pump()
        check("last: it runs", P.Phase(lg), "running")
        check("last: three standing", P.Standing(lg), 3)
        -- nobody joins once it has started
        local _, why = P:OptIn({ id = "l9", by = "X", lms = true, at = s0 - 30, s = s0, e = s0 + 3600, board = {} })
        check("last: closed once started", why, "Last One Standing can't be joined once it has started.")
        -- I get a kill, then I die: out, and the kill after does not count
        local kept = Data.db.history
        Data.db.history = {}
        local h = Data.db.history
        h[#h + 1] = { t = time() - 10, k = "k", n = "Foe A", w = "w", v = "blow" }
        h[#h + 1] = { t = time() - 5, k = "d", n = "Foe B", w = "w" }
        h[#h + 1] = { t = time() - 2, k = "k", n = "Foe C", w = "w", v = "blow" }
        printed, sent = {}, {}
        P:Pump()
        pump()
        check("last: I'm out", P.Out(lg), time() - 5)
        check("last: my kills before count, not after", P.Count(lg), 1)
        check("last: I'm told", said("You're out of Last One Standing.|r 2 players standing."), true)
        local mine
        for _, m in ipairs(sent) do if m.text:find("a=in;id=l2", 1, true) then mine = m.text end end
        check("last: the others hear when", mine and mine:find(";x=" .. (time() - 5), 1, true) ~= nil, true)
        local rows = P.Standings(lg)
        check("last: those standing first", rows[1].out == nil and rows[2].out == nil and rows[3].me, true)
        check("last: still running with two standing", P.Phase(lg), "running")
        -- Wren goes out: Last Boss is the last one standing
        printed = {}
        P:OnMessage("MFD", "P1;a=in;id=l2;kb=0;x=" .. (time() - 1), "GUILD", "Wren-TestRealm")
        check("last: told who went out", said("Wren is out.|r 1 player standing."), true)
        P:Pump()
        check("last: one left, it's over", P.Phase(lg), "over")
        check("last: and the last one wins", said("Last Boss is the last one standing. Last One Standing is over."), true)
        check("last: the result", P.Winner(lg), "Last Boss is the last one standing, with 0 killing blows.")
        check("last: then Wren (out last), then me", P.Standings(lg)[2].name .. " " .. tostring(P.Standings(lg)[3].me), "Wren true")
        check("last: the runners-up are the last ones out, blows or not", (P.WrapUp(lg)[2] or ""):match("^Runners%-up: Wren %(%d+%), [^%(]+%(%d+%)%.") ~= nil, true)
        Data.db.history = kept
        -- time ran out with several standing: the most killing blows of those
        check("last: time's up", P.Winner({ lms = true, board = { a = { name = "A", kb = 3 }, b = { name = "B", kb = 5 }, c = { name = "C", kb = 9, x = 1 } } }),
            "Time's up with 2 standing. B wins with 5 killing blows.")
        -- the tab
        Data.db.purges = {}
        SlashCmdList.MARKEDFORDEATH("last")
        P:Refresh()
        local f = pane.form
        check("last: its tab, the form", P.ViewKind() .. " " .. tostring(f:IsShown()), "lms true")
        check("last: no pick, no goal", f.labels.target:IsShown() or f.labels.win:IsShown(), false)
        check("last: the form says the rules", f.intro.text:find("Die to an enemy player and you're out.", 1, true) ~= nil, true)
        f.start.scripts.OnClick()
        check("last: proposed from the form", P.Mine() and P.Mine().lms, true)
        SlashCmdList.MARKEDFORDEATH("last cancel")
        P.SetKind("purge")
        Data.db.purges = {}
        popup:Hide()
        chk:Hide()
        if P.ResultsFrame() then P.ResultsFrame():Hide() end
    end

    -- /mfd test purge: made-up Purges from made-up players, and nothing is sent
    do
        Data.db.purges = {}
        pump()
        sent, printed = {}, {}
        SlashCmdList.MARKEDFORDEATH("test purge")
        local tp = P.List()[1]
        check("test: a made-up one up for sign-up", tp and tp.test and P.Phase(tp), "proposed")
        check("test: its made-up leader and two more are in", #P.Standings(tp), 3)
        P:Pump()
        check("test: the sign-up check comes up", chk:IsShown() and P.CheckShowing() == tp, true)
        chk.yes.scripts.OnClick()
        check("test: signed up", P.Mine() == tp, true)
        P:Pump()
        now = now + 6
        P:Pump()
        check("test: its leader starts it soon after", P.Phase(tp), "countdown")
        now = now + 11
        P:Pump()
        check("test: then it runs", P.Phase(tp), "running")
        now = now + 200
        P:Pump()
        check("test: the made-up leader is still here", P.DriverGone(tp), false)
        SlashCmdList.MARKEDFORDEATH("test purge kills")
        local kb = 0
        for _, r in ipairs(P.Standings(tp)) do kb = kb + r.kb end
        check("test: killing blows for the made-up players", kb > 0, true)
        SlashCmdList.MARKEDFORDEATH("test purge two")
        check("test: two more alongside", P.OnCount(), 3)
        P:Pump()
        check("test: in one already: no popup for the others", popup:IsShown(), false)
        check("test: told in chat instead", said("You're in Dara (test)'s Purge."), true)
        SlashCmdList.MARKEDFORDEATH("test purge end")
        for _ = 1, 8 do now = now + 5; P:Pump() end
        check("test: ended, the results", tp.done, true)
        check("test: the wrap-up is shown to me, not posted", said("(test, not posted) The Purge is over."), true)
        pump()
        local out = false
        for _, m in ipairs(sent) do if m.text:find("test-", 1, true) or m.text:find("(test)", 1, true) then out = true end end
        check("test: nothing about them was sent", out, false)
        SlashCmdList.MARKEDFORDEATH("test purge off")
        check("test: off clears them", #P.List(), 0)
        check("test: and says so", said("made-up Purges cleared"), true)
        if P.ResultsFrame() then P.ResultsFrame():Hide() end
        popup:Hide()
    end

    -- call for help: after a death, or /mfd sos; the guild hears it, and helps
    do
        local Hp = ns.Help
        local h = Data.db.history
        local hn = #h
        pump()
        sent, printed = {}, {}
        -- killed by Grim, in a 1v3
        h[#h + 1] = { t = time(), k = "d", n = "Grim Halloway", c = "WARRIOR", l = 60, w = "w", z = "Nesingwary's Expedition, Stranglethorn Vale" }
        Data.foes = 3
        Hp:Died()
        local pr = Hp.PromptFrame()
        check("help: after a death, the prompt", pr:IsShown() and pr.title.text, "|cffff4040CALL FOR HELP?|r")
        check("help: it says who", pr.text.text:find("Killed by Grim Halloway (60 Warrior) + 2.", 1, true) ~= nil, true)
        -- released to the graveyard before clicking: the call still goes to where I died
        local subWas = GetSubZoneText
        GetSubZoneText = function() return "The Graveyard" end
        pr.yes.scripts.OnClick()
        GetSubZoneText = subWas
        pump()
        local call
        for _, m in ipairs(sent) do if m.text:sub(1, 3) == "H1;" then call = m end end
        check("help: the call goes to the guild", call and call.how, "GUILD")
        check("help: with where and who", call and call.text:find("z=Nesingwary's Expedition, Stranglethorn Vale;k=3;n=Grim Halloway;c=WARRIOR;l=60", 1, true) ~= nil, true)
        check("help: I am told", said("You called for help at Nesingwary's Expedition, Stranglethorn Vale on Grim Halloway (60 Warrior) + 2."), true)
        check("help: the prompt goes", pr:IsShown(), false)
        printed = {}
        SlashCmdList.MARKEDFORDEATH("sos")
        check("help: not twice in a row", said("You called for help a moment ago."), true)
        -- someone comes
        local id = call.text:match("id=([^;]+)")
        printed = {}
        Hp:OnMessage("MFD", "H1;a=omw;id=" .. id, "GUILD", "Wren Ashby-TestRealm")
        Hp:OnMessage("MFD", "H1;a=omw;id=" .. id, "GUILD", "Wren Ashby-TestRealm")
        Hp:OnMessage("MFD", "H1;a=omw;id=" .. id, "GUILD", "Kip Farrow-TestRealm")
        check("help: who is coming, once each", said("Wren Ashby is on the way (1 coming).") and said("Kip Farrow is on the way (2 coming)."), true)
        -- camping: the same player three times in five minutes
        h[#h + 1] = { t = time() - 100, k = "d", n = "Grim Halloway", w = "w" }
        h[#h + 1] = { t = time() - 50, k = "d", n = "Grim Halloway", w = "w" }
        check("help: camping", select(2, Hp.Camper()), 3)
        Hp:Died()
        check("help: the prompt says so", pr.title.text, "|cffff4040YOU'RE BEING CAMPED|r")
        pr:Hide()
        while #h > hn do table.remove(h) end
        -- over the wire
        local c = Hp.Decode("H1;a=sos;id=1-Dara;z=Southshore, Hillsbrad Foothills;k=3;m=1424;x=452;y=601;n=Grim Halloway,Otho Brack;c=WARRIOR,HUNTER;l=60,")
        check("help: decodes", c and (c.z .. " " .. c.k .. " " .. c.names[2].name .. " " .. c.names[2].class .. " " .. tostring(c.names[2].level)), "Southshore, Hillsbrad Foothills 3 Otho Brack HUNTER nil")
        c.by = "Dara"
        check("help: in words", Hp.Line(c), "Dara needs help at Southshore, Hillsbrad Foothills (45, 60): Grim Halloway (60 Warrior) + 2.")
        check("help: a call with nothing in it is not one", Hp.Decode("H1;a=sos"), nil)
        -- a call from far away: a line in chat; from my zone: a popup
        printed = {}
        Hp:OnMessage("MFD", "H1;a=sos;id=2-Dara;z=Southshore, Hillsbrad Foothills;k=1;n=Grim Halloway;c=WARRIOR;l=60", "GUILD", "Dara Quill-TestRealm")
        check("help: far away: a line in chat", said("Dara Quill needs help at Southshore, Hillsbrad Foothills: Grim Halloway (60 Warrior).") and Hp.PopupFrame() == nil, true)
        now = now + 21 -- (one call a while from each player)
        Hp:OnMessage("MFD", "H1;a=sos;id=3-Dara;z=Grom'gol Base Camp, Stranglethorn Vale;k=2;n=Grim Halloway;c=WARRIOR;l=60", "GUILD", "Dara Quill-TestRealm")
        local pp = Hp.PopupFrame()
        check("help: in my zone: a popup", pp and pp:IsShown() and pp.title.text, "|cffff4040DARA QUILL NEEDS HELP|r")
        Hp:OnMessage("MFD", "H1;a=sos;id=3-Dara;z=Grom'gol Base Camp, Stranglethorn Vale;k=2;n=Grim Halloway", "PARTY", "Dara Quill-TestRealm")
        check("help: heard twice, shown once", #(function() local t = {} for _, l in ipairs(printed) do if l:find("needs help at Grom'gol", 1, true) then t[#t + 1] = l end end return t end)(), 1)
        -- on my way: the caller is told, and Grim counts as marked for me
        sent = {}
        pp.yes.scripts.OnClick()
        pump()
        check("help: on my way, to the caller", sent[1] and sent[1].text, "H1;a=omw;id=3-Dara")
        check("help: their attacker is wanted", Hp.Wanted("grim halloway") and Hp.Wanted("grim halloway").by, "Dara Quill")
        check("help: and on the target button's scan", table.concat(Data:SweepNames(), ","):find("Grim Halloway", 1, true) ~= nil, true)
        check("help: the alert says why", ns.Bounty.Describe(Hp.Wanted("grim halloway")):find("Help called by Dara Quill at Grom'gol Base Camp", 1, true) ~= nil, true)
        now = now + 601
        check("help: for ten minutes", Hp.Wanted("grim halloway"), nil)
        -- the setting: no popups
        set.helpCalls = false
        pp:Hide()
        now = now + 21 -- (one call a while from each player)
        Hp:OnMessage("MFD", "H1;a=sos;id=4-Dara;z=Grom'gol Base Camp, Stranglethorn Vale;k=1", "GUILD", "Dara Quill-TestRealm")
        check("help: popups off", pp:IsShown(), false)
        -- one call a while from each player; nothing with the game's | codes in it
        printed = {}
        Hp:OnMessage("MFD", "H1;a=sos;id=4b-Dara;z=Grom'gol Base Camp, Stranglethorn Vale;k=1", "GUILD", "Dara Quill-TestRealm")
        check("help: a second call from the same player at once: not heard", #printed, 0)
        check("help: | codes refused", Hp.Decode("H1;a=sos;id=x;z=|TInterface\\Icons\\X:999|t;k=1"), nil)
        check("help: the count kept sensible", Hp.Decode("H1;a=sos;id=y;z=Here;k=99999").k, 40)
        set.helpCalls = true
        check("help: a key for it", _G.BINDING_NAME_MARKEDFORDEATH_SOS, "Call for help")
        -- don't show again: the popup (calls for help off), the prompt (its own setting)
        now = now + 21 -- (one call a while from each player)
        Hp:OnMessage("MFD", "H1;a=sos;id=5-Dara;z=Grom'gol Base Camp, Stranglethorn Vale;k=1", "GUILD", "Dara Quill-TestRealm")
        check("help: the popup has Don't show again", pp:IsShown() and pp.never.label.text, "Don't show again")
        printed = {}
        pp.never.scripts.OnClick()
        check("help: it turns the popups off", tostring(set.helpCalls) .. " " .. tostring(pp:IsShown()), "false false")
        check("help: and says how to bring them back", said("Settings > Calls for help brings the popup back."), true)
        set.helpCalls = true
        h[#h + 1] = { t = time(), k = "d", n = "Grim Halloway", w = "w" }
        Hp:Died()
        check("help: the prompt too", pr:IsShown() and pr.never:IsShown(), true)
        pr.never.scripts.OnClick()
        check("help: it turns the prompt off", tostring(set.helpPrompt) .. " " .. tostring(pr:IsShown()), "false false")
        Hp:Died()
        check("help: and it stays away", pr:IsShown(), false)
        set.helpPrompt = true
        while #h > hn do table.remove(h) end
    end

    -- every part on screen can be moved: dragged, or shift-dragged
    do
        local M = ns.Move
        local keys = {}
        for _, sp in ipairs(M.Spots()) do keys[#keys + 1] = sp.key end
        local all = table.concat(keys, ",")
        for _, k in ipairs({ "windowPos", "compactPos", "bannerPos", "toastPos", "buttonPos", "huntButtonPos", "badgePos",
            "helpPromptPos", "helpPopupPos", "invitePos", "checkPos", "countdownPos", "resultsPos" }) do
            check("move: it starts somewhere: " .. k, all:find(k, 1, true) ~= nil, true)
        end
        -- dropped somewhere: kept, and put there when built; reset: back where it starts
        -- (on spots of the tests' own, so the real parts keep their frames)
        M.Spot("testPos", { "TOP", "TOP", 0, -200 })
        M.Spot("testSecurePos", { "CENTER", "CENTER", 0, 0 }, { secure = true })
        local f = widget()
        function f:GetPoint() return "TOPLEFT", UIParent, "TOPLEFT", 120, -80 end
        local placed
        function f:SetPoint(...) placed = { ... } end
        M.Save(f, "testPos")
        check("move: where it was left is kept", table.concat(set.testPos, " "), "TOPLEFT TOPLEFT 120 -80")
        M.Place(f, "testPos")
        check("move: and it goes there", placed[1] .. " " .. placed[3] .. " " .. placed[4] .. " " .. placed[5], "TOPLEFT TOPLEFT 120 -80")
        M.Reset("testPos")
        check("move: reset: back where it starts", tostring(set.testPos) .. " " .. placed[1] .. " " .. placed[3] .. " " .. placed[5], "nil TOP TOP -200")
        -- a secure one in combat: after it
        combat = true
        set.testSecurePos = { "CENTER", "CENTER", 5, 5 }
        placed = nil
        M.Place(f, "testSecurePos")
        check("move: a secure part waits for the end of combat", placed, nil)
        combat = false
        M.Flush()
        check("move: and moves after it", placed and placed[4], 5)
        set.testSecurePos = nil
        -- the banner, the countdown: clicks go through them, but for a shift-drag
        local banner = frames.MarkedForDeathBanner
        banner:Show()
        local shift = false
        IsShiftKeyDown = function() return shift end
        M.Tick()
        check("move: the banner lets clicks through", banner.mfdMouse, false)
        shift = true
        M.Tick()
        check("move: with shift held it takes the mouse, to be dragged", banner.mfdMouse, true)
        local moved
        banner.StartMoving = function() moved = true end
        banner.scripts.OnDragStart(banner)
        check("move: and moves", moved and banner.moving, true)
        local age = banner.age or 0
        banner.scripts.OnUpdate(banner, 1)
        check("move: held while dragged", banner.age or 0, age)
        banner.GetPoint = function() return "TOP", UIParent, "TOP", 0, -300 end
        banner.scripts.OnDragStop(banner)
        check("move: and stays where it was left", set.bannerPos and set.bannerPos[4], -300)
        -- kept by its top left corner, where the game can say (so a part that grows still grows down)
        local g = widget()
        function g:GetLeft() return 300 end
        function g:GetTop() return 700 end
        M.Save(g, "checkPos")
        check("move: kept by its top left corner", table.concat(set.checkPos, " "), "TOPLEFT BOTTOMLEFT 300 700")
        set.checkPos = nil
        -- hidden mid-drag (Escape, or gone by itself): the drag ends, and where it got to is kept
        banner:Show()
        banner.scripts.OnDragStart(banner)
        local stopped
        banner.StopMovingOrSizing = function() stopped = true end
        banner.GetPoint = function() return "TOP", UIParent, "TOP", 0, -320 end
        banner.scripts.OnHide(banner)
        check("move: hidden mid-drag: let go", tostring(stopped) .. " " .. tostring(banner.moving) .. " " .. set.bannerPos[4], "true false -320")
        shift = false
        M.Tick()
        check("move: shift let go: clicks go through again", banner.mfdMouse, false)
        IsShiftKeyDown = function() return false end
        banner:Hide()
        set.invitePos = { "CENTER", "CENTER", 1, 1 }
        SlashCmdList.MARKEDFORDEATH("move reset")
        check("move: /mfd move reset puts them all back", tostring(set.invitePos) .. " " .. tostring(set.bannerPos), "nil nil")
    end

    -- shared sightings: a marked player I see is told to the guild; one they see, to me
    do
        local Sg = ns.Sightings
        pump()
        sent, printed = {}, {}
        Data.db.players["grim halloway"] = { name = "Grim Halloway", deaths = 2, kills = 0, log = {}, verified = 1 }
        Sg:Saw("grim halloway", { name = "Grim Halloway", class = "WARRIOR", level = 60, guild = "Gank Squad" }, 1000)
        Sg:Saw("grim halloway", { name = "Grim Halloway", class = "WARRIOR", level = 60 }, 1030)
        pump()
        local v = {}
        for _, m in ipairs(sent) do if m.text:sub(1, 3) == "V1;" then v[#v + 1] = m end end
        check("sightings: told to the guild, once a minute", #v, 1)
        check("sightings: what and where", v[1] and v[1].text, "V1;n=Grim Halloway;z=Nesingwary's Expedition, Stranglethorn Vale;c=WARRIOR;l=60;g=Gank Squad")
        -- one a guild member sees: news if I'm after them
        local before = time()
        Sg:OnMessage("MFD", "V1;n=Grim Halloway;z=Tarren Mill, Hillsbrad Foothills;c=WARRIOR;l=60", "GUILD", "Xeph-TestRealm")
        check("sightings: a line in chat", said("Grim Halloway|r (marked) seen by Xeph at Tarren Mill, Hillsbrad Foothills."), true)
        check("sightings: kept", Sg.Last("Grim Halloway") and Sg.Last("Grim Halloway").by, "Xeph")
        printed = {}
        Sg:OnMessage("MFD", "V1;n=Grim Halloway;z=Southshore, Hillsbrad Foothills", "GUILD", "Wren-TestRealm")
        check("sightings: not again for a while", #printed, 0)
        check("sightings: but kept", Sg.Last("Grim Halloway").z, "Southshore, Hillsbrad Foothills")
        Sg:OnMessage("MFD", "V1;n=Nobody Special;z=Southshore, Hillsbrad Foothills", "GUILD", "Wren-TestRealm")
        check("sightings: nobody I'm after: nothing", Sg.Last("Nobody Special"), nil)
        check("sightings: junk refused", Sg.Decode("V1;z=Somewhere"), nil)
        check("sightings: no | codes", Sg.Decode("V1;n=Grim Halloway;z=|cff00ff00Free gold|r"), nil)
        check("sightings: told for a bounty or kill on sight by name", tostring(Sg.Told({ k = "b" })) .. " " .. tostring(Sg.Told({ k = "k" })), "true true")
        check("sightings: not for a guild's members, my own watch list or a call's attackers",
            tostring(Sg.Told({ k = "g" })) .. " " .. tostring(Sg.Told({ k = "w" })) .. " " .. tostring(Sg.Told({ k = "h" })) .. " " .. tostring(Sg.Told(nil)), "false false false false")
        -- old ones are forgotten
        Data.db.sightings["old one"] = { n = "Old One", z = "Duskwood", by = "Xeph", t = time() - 8 * 86400 }
        Sg.Prune(time() + 7200)
        check("sightings: a week old: forgotten", Data.db.sightings["old one"], nil)
        check("sightings: newer kept", Data.db.sightings["grim halloway"] ~= nil, true)
        -- the views say where the guild last saw them
        local w = ns.Bounty:Place("Grim Halloway", "w")
        local cells = ns.Watch.Cells(w)
        check("sightings: the watch list", cells.where .. " / " .. cells.seen, "Southshore (Wren) / just now")
        ns.Bounty:Remove(w.id)
        Data.db.players["grim halloway"], Data.db.sightings = nil, nil
        check("sightings: the setting is on by default", set.sightings, true)
    end

    Data.db.purges, Data.db.board = {}, {}
    set.meter = false
    me.guild = nil
    IsInGuild = nil
end)()

-- per character: the saved data is the account's, the leaderboard numbers are one character's
do
    local keepH, keepLegacy, keepChars, keepNames = Data.db.history, Data.db.legacy, Data.db.stats.chars, Data.db.myNames
    local keepRealm, keepStat, keepInfo = GetRealmName, GetStatistic, GetAchievementInfo
    -- on this client characters can share a name, and the realm name is empty
    local main = { name = "Xeph", guid = "Player-91-MAIN", level = 58 }
    local alt = { name = "Xeph", guid = "Player-91-ALT", level = 1 }
    function GetRealmName() return "" end
    Data.db.history = {
        { t = time() - 300, k = "k", n = "Old Kill", w = "w", v = "blow", ml = 56 },
        { t = time() - 200, k = "d", n = "Old Killer", w = "w", ml = 58 },
    }
    Data.db.legacy, Data.me = nil, nil
    units.player = alt
    check("per character: a character below the old entries' level does not take them", Data:Claim(1), false)
    check("per character: so they are not its", Data:IsMine(Data.db.history[1]), false)
    units.player = main
    check("per character: one at least as high does", Data:Claim(58), true)
    check("per character: its now", Data:IsMine(Data.db.history[1]), true)
    check("per character: they stay with it", Data.db.legacy, main.guid)
    Data.me = nil
    units.player = alt
    check("per character: another character, later: not its", Data:Claim(60), false)
    Data.me = nil
    -- new entries say whose they are
    Data.where, Data.myLevel = "w", 1
    Data:RecordKill("Alt Victim", { class = "MAGE", level = 1 }, "Elwynn Forest", "blow")
    check("per character: a new entry says whose", Data.db.history[#Data.db.history].ch, alt.guid)
    check("per character: the alt's leaderboard kills are its own", Data:Score("w", true).k, 1)
    check("per character: and no deaths", Data:Score("w", true).d, 0)
    check("per character: the Stats tab still counts the account", Data:Score("w").k, 2)
    check("per character: what the alt sends", Social:Mine().w.k, 1)
    do
        local _, today, last = ns.Compact.Lines(time())
        check("per character: the tracker's today is the alt's", table.concat({ today:match("(%d+)|r K.-(%d+)|r D") }, "/"), "1/0")
        check("per character: and its latest", last:match("Alt Victim") ~= nil, true)
        Data.db.history[#Data.db.history + 1] = { t = time(), k = "d", n = "Main Killer", w = "w", ch = main.guid }
        check("per character: another character's latest is not shown", select(3, ns.Compact.Lines(time())):match("Alt Victim") ~= nil, true)
        table.remove(Data.db.history)
    end
    units.player = main
    check("per character: the main's", Data:Score("w", true).k .. "/" .. Data:Score("w", true).d, "1/1")
    -- the game's numbers: one entry per character, where the name and realm are the same
    local stats = { [381] = "40" }
    function GetAchievementInfo(id) return id, ({ [381] = "World Honorable Kills" })[id] end
    function GetStatistic(id) return stats[id] end
    Data.db.stats.chars = { ["Xeph-"] = { name = "Xeph", whk = 30, wBefore = 7 } } -- as an older version kept it
    now = now + 61
    L:Read()
    check("per character: the old entry goes to the character with the old history", Data.db.stats.chars["Xeph-"], nil)
    check("per character: under its id", Data.db.stats.chars[main.guid].whk, 40)
    check("per character: with its world kill gap", Data.db.stats.chars[main.guid].wBefore >= 7, true)
    units.player, stats[381] = alt, "3"
    now = now + 61
    L:Read()
    check("per character: the alt of the same name gets its own", Data.db.stats.chars[alt.guid].whk, 3)
    check("per character: the alt's leaderboard kills", Data:Score("w", true).k, 3)
    units.player = main
    check("per character: the main's leaderboard kills", Data:Score("w", true).k, 40)
    check("per character: the Stats tab adds them up", L:Scoped("w"), 43)
    -- the name I go by on the board
    Data.db.myNames = { Xeph = "Xeph Shadowsbane" } -- as an older version kept it
    check("per character: the old name is the main's", Social.MyName(), "Xeph Shadowsbane")
    units.player = alt
    check("per character: not the alt's", Social.MyName(), "Xeph")
    Data.db.myNames[alt.guid] = "Xeph Lockson"
    check("per character: the alt's own", Social.MyName(), "Xeph Lockson")
    -- /mfd claim: the old entries go to the character logged in
    check("per character: claimed by hand", Data:Claim(nil, true), true)
    check("per character: now the alt's", Data:IsMine(Data.db.history[1]), true)
    units.player, Data.me = me, nil
    Data.db.history, Data.db.legacy, Data.db.stats.chars, Data.db.myNames = keepH, keepLegacy, keepChars, keepNames
    GetRealmName, GetStatistic, GetAchievementInfo = keepRealm, keepStat, keepInfo
    Data.rev = Data.rev + 1
end

-- counts: one kill once, the game's numbers kept apart from crimes, a recap only for its own death
do
    local h0 = #Data.db.history
    -- a groupmate's word of my kill can come long after my own honor message
    now = now + 600
    units.nameplate9 = { name = "Late Echo", guid = "Player-1-LATE", enemy = true, level = 60 }
    Track:Tick()
    Track:OnHonor("Late Echo dies, honorable kill Rank: Scout (Estimated Honor Points: 12)")
    now = now + 6
    Track:Tick()
    Track:SharedKill("Late Echo", true)
    check("counts: a groupmate's late word of my kill is the same kill", Data:Get("Late Echo").kills, 1)
    now = now + 61
    Track:Tick()
    Track:SharedKill("Late Echo", true)
    check("counts: a minute on, it is another kill", Data:Get("Late Echo").kills, 2)
    now = now + 30
    Track:Tick()
    Track:SharedKill("Late Echo") -- a groupmate's killing blow (PARTY_KILL): up again and killed again
    check("counts: a groupmate killing them again half a minute on is another kill", Data:Get("Late Echo").kills, 3)
    units.nameplate9 = nil
    Track:OnPlateRemoved("nameplate9")

    -- the leaderboard's numbers are worked out once while nothing changes, crimes and all
    Data.db.history[#Data.db.history + 1] = { t = time(), k = "k", n = "Gray One", w = "w", v = "blow", l = 10, ml = 60, ch = Data.Me() }
    Data.rev = Data.rev + 1
    local keepScoped, keepMatch, passes = L.Scoped, Data.Matchups, 0
    L.Scoped = function() return 5000 end
    Data.Matchups = function(...) passes = passes + 1; return keepMatch(...) end
    Data:Score("w", true); Data:Score("w", true); Data:Score("w", true)
    check("counts: worked out once, with a crime on record", passes, 1)
    check("counts: the crime is on top of the game's count", Data:Score("w", true).k, 5000 + Data:Score("w", true).dk)
    L.Scoped, Data.Matchups = keepScoped, keepMatch

    -- the Total tab's honorable kills: the addon's lifetime count less its crimes, when the game has none
    local keepTotals = L.Totals
    L.Totals = function() return nil, nil, 1 end
    local crimes = 0
    for _, ev in ipairs(Data.db.history) do if Data.Dishonorable(ev) then crimes = crimes + 1 end end
    local tiles = {}
    for _, l in ipairs(Data:Stats()) do tiles[l[1]] = l[2] end
    check("counts: Total honorable kills leave crimes out", tiles["Honorable kills"], Data.db.stats.kills - crimes)
    L.Totals = keepTotals

    -- a death recap is only this death's
    local keepPrint = ns.Print
    ns.Print = function() end
    units.nameplate9 = { name = "Recap Guy", guid = "Player-1-RCAP", enemy = true, level = 60 }
    Track:Tick()
    C_DeathRecap = { GetRecapEvents = function() return { { sourceName = "Recap Guy" } } end }
    now = now + 60
    Track:OnSystemMessage("You died. |Hdeath:7|h[Death Recap]|h")
    Track:OnPlayerDead()
    runTimers()
    check("counts: the recap that came with my death names my killer", Data:Get("Recap Guy").deaths, 1)
    now = now + 60
    Track:Tick()
    Track:OnPlayerDead() -- no recap of its own this time (a fall, a mob)
    runTimers()
    check("counts: the last death's recap does not blame them again", Data:Get("Recap Guy").deaths, 1)
    C_DeathRecap, units.nameplate9 = nil, nil
    Track:OnPlateRemoved("nameplate9")
    ns.Print = keepPrint

    -- /mfd claim works out this character's kills from before the addon again
    local c = L:Mine()
    if c then
        c.wBefore = 99999
        SlashCmdList.MARKEDFORDEATH("claim")
        check("counts: a claim starts the gap over", (c.wBefore or 0) < 99999, true)
    end
    check("counts: (this character has an entry to test with)", c ~= nil, true)
    Data:Remove("Late Echo"); Data:Remove("Recap Guy"); Data:Remove("Gray One")
    while #Data.db.history > h0 do table.remove(Data.db.history) end
    Data.rev = Data.rev + 1
end

-- per character: events, bounties and the game's numbers on another character of the account
;(function() -- (a function: the file has close to the most locals Lua allows in one)
    local P, Bo = ns.Purge, ns.Bounty
    local keepH, keepLegacy, keepChars, keepPurges, keepWanted = Data.db.history, Data.db.legacy, Data.db.stats.chars, Data.db.purges, Data.db.wanted
    local keepInGuild, keepPrint = IsInGuild, ns.Print
    ns.Print = function() end
    local main = { name = "Xeph", guid = "Player-91-MAIN", level = 60, guild = "Good Guys" }
    local alt = { name = "Wren", guid = "Player-91-WREN", level = 60, guild = "Other Lot" }
    Data.me, Data.db.legacy = nil, main.guid
    units.player = main
    local t0 = time()
    Data.db.history = {
        { t = t0 - 50, k = "k", n = "Main Victim", w = "w", v = "blow", ch = main.guid, rc = "Gnome" },
        { t = t0 - 40, k = "k", n = "Alt Victim", w = "w", v = "blow", ch = alt.guid, rc = "Gnome" },
        { t = t0 - 30, k = "d", n = "Alt Killer", w = "w", ch = alt.guid },
    }
    Data.rev = Data.rev + 1
    -- an event I'm in, on the main
    Data.db.purges = { ev1 = { id = "ev1", by = "Somebody", sc = "guild", len = 60, at = t0 - 120, s = t0 - 100, e = t0 + 3000,
        me = true, jt = t0 - 100, seen = true, lms = true, board = {} } }
    P.List()
    local p = Data.db.purges.ev1
    check("per character events: the one from before is the first character's", p.ch, main.guid)
    check("per character events: its killing blows only", P.Count(p), 1)
    check("per character events: another character's death does not knock it out", P.Out(p), nil)
    -- the alt logs in: it is not in it
    units.player, Data.me = alt, nil
    P.List()
    check("per character events: the alt is not in it", p.me, nil)
    check("per character events: nor busy with it", P.Mine(), nil)
    check("per character events: it sends no count", P.Count(p), 0)
    -- and back on the main, in it again
    units.player, Data.me = main, nil
    P.List()
    check("per character events: back on the main, in it", p.me, true)
    check("per character events: as it joined", p.jt, t0 - 100)
    check("per character events: nothing kept for the alt", p.mine, nil)
    -- one from before, with the alt the first to log in: still the old history's owner's
    Data.db.purges.ev2 = { id = "ev2", by = "Somebody", sc = "guild", len = 60, at = t0 - 120, s = t0 - 100, e = t0 + 3000,
        me = true, jt = t0 - 90, seen = true, board = {} }
    units.player, Data.me = alt, nil
    P.List()
    check("per character events: an old one is not the alt's because it logged in first", Data.db.purges.ev2.me, nil)
    units.player, Data.me = main, nil
    P.List()
    check("per character events: it is the main's", Data.db.purges.ev2.jt, t0 - 90)
    Data.db.purges.ev2 = nil

    -- bounties: mine on the character that put them up; to its own guild only
    function IsInGuild() return true end
    Data.db.wanted = {}
    local w = Bo:Place("Gank Target", "b", "50g", 7)
    check("per character bounties: put up by this character", w and w.ch, main.guid)
    check("per character bounties: in this guild", w and w.gk, "good guys")
    check("per character bounties: mine", Bo.Mine(w), true)
    units.player, Data.me = alt, nil
    check("per character bounties: not the alt's", Bo.Mine(w), false)
    for _ = 1, 50 do ns.Social.Refill(); ns.Social:Pump() end
    local sentBefore = #sent
    Bo:PlanRelay(); Bo:Relay()
    for _ = 1, 50 do ns.Social.Refill(); ns.Social:Pump() end
    local passed = false
    for i = sentBefore + 1, #sent do if sent[i].text:find("n=Gank Target", 1, true) then passed = true end end
    check("per character bounties: the alt does not pass the main's guild's entries to its own", passed, false)
    -- in the same guild it does, as anyone's: flagged as passed along, or nobody would take it
    alt.guild = "Good Guys"
    now = now + 61 -- (a relay goes at most once a minute)
    sentBefore = #sent
    Bo:PlanRelay(); Bo:Relay()
    for _ = 1, 50 do ns.Social.Refill(); ns.Social:Pump() end
    local flagged
    for i = sentBefore + 1, #sent do if sent[i].text:find("n=Gank Target", 1, true) then flagged = sent[i].text:find(";y=1", 1, true) ~= nil end end
    check("per character bounties: the alt passes the main's on as passed along", flagged, true)
    alt.guild = "Other Lot"
    -- one the alt put up before characters were told apart is the alt's (by is its name)
    local old = { id = "wren>old target", n = "Old Target", k = "b", by = "Wren", t = t0, e = t0 + 86400, u = t0, via = "me" }
    check("per character bounties: an old one of the alt's is the alt's", Bo.Mine(old), true)
    units.player, Data.me = main, nil
    check("per character bounties: and not the main's", Bo.Mine(old), false)
    units.player, Data.me = alt, nil

    -- the game's numbers: an alt's entry from before characters were told apart goes once it is read again
    units.player, Data.me = alt, nil
    Data.db.stats.chars = { [main.guid] = { name = "Xeph", whk = 40 }, ["Wren-"] = { name = "Wren", whk = 9 } }
    local keepRealm, keepStat, keepInfo = GetRealmName, GetStatistic, GetAchievementInfo
    function GetRealmName() return "" end
    function GetAchievementInfo(id) return id, ({ [381] = "World Honorable Kills" })[id] end
    function GetStatistic(id) return ({ [381] = "9" })[id] end
    now = now + 61
    L:Read()
    check("per character stats: the alt's old entry is gone", Data.db.stats.chars["Wren-"], nil)
    check("per character stats: so it counts once", L:Scoped("w"), 49)
    GetRealmName, GetStatistic, GetAchievementInfo = keepRealm, keepStat, keepInfo

    units.player, Data.me = me, nil
    Data.db.history, Data.db.legacy, Data.db.stats.chars, Data.db.purges, Data.db.wanted = keepH, keepLegacy, keepChars, keepPurges, keepWanted
    IsInGuild, ns.Print = keepInGuild, keepPrint
    Data.rev = Data.rev + 1
end)()

-- the send queue: news of a fight goes before the leaderboard's numbers, and only my newest numbers wait
;(function()
    local So = ns.Social
    function IsInGuild() return true end
    for _ = 1, 50 do So.Refill(); So:Pump() end
    local from = #sent + 1
    So:Broadcast()
    So:Broadcast() -- the numbers changed again before the first went out
    So.Queue("PARTY", nil, "G1;k=Some Foe;i=x", So.SOON)
    So.Refill(); So:Pump()
    check("queue: a groupmate's kill goes first", sent[from] and sent[from].text, "G1;k=Some Foe;i=x")
    for _ = 1, 50 do So.Refill(); So:Pump() end
    local guild = 0
    for i = from, #sent do if sent[i].how == "GUILD" and sent[i].text:sub(1, 3) == "S1;" then guild = guild + 1 end end
    check("queue: my numbers go to the guild once, the newest", guild, 1)
    from = #sent + 1
    So:Broadcast(true) -- the hello: it asks for theirs
    So:Broadcast()
    for _ = 1, 50 do So.Refill(); So:Pump() end
    local asked = false
    for i = from, #sent do if sent[i].how == "GUILD" and sent[i].text:find(";q=1", 1, true) then asked = true end end
    check("queue: newer numbers do not take the hello's place", asked, true)
    IsInGuild = nil
end)()

frames.MarkedForDeathBanner.scripts.OnUpdate(frames.MarkedForDeathBanner, 0.5)

io.write(("%d checks, %d failed\n"):format(count, fails))
os.exit(fails == 0 and 0 or 1)
