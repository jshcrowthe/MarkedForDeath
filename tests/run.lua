-- Headless checks: luajit tests/run.lua   (from the repo root)
-- A small fake of the game API; every addon file is loaded as the game would.
local now, clock = 1000, 1700000000
local units, timers, printed, combat = {}, {}, {}, false

local function widget()
    local w = { scripts = {}, attrs = {}, shown = true }
    function w:SetScript(k, f) self.scripts[k] = f end
    function w:SetAttribute(k, v) self.attrs[k] = v end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown end
    function w:CreateTexture() return widget() end
    function w:CreateFontString() return widget() end
    function w:SetText(t) self.text = t end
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
function UnitName(unit) return u(unit) and u(unit).name end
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
for _, f in ipairs({ "Util", "Data", "Brag", "Life", "Alert", "Track", "Match", "Verify", "UI", "History", "Matchups", "Compact", "Core" }) do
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
issecretvalue = nil

-- lifetime stats: per death, not per killer; survive removing players
local st = {}
for _, l in ipairs(Data:Stats()) do st[l[1]] = l[2] end
check("stat kills", st["Kills"], 2)
check("stat deaths", st["Deaths"], 2)
check("stat ratio", st["Kills per death"], "1.00")
check("stat revenge", st["Revenge kills"], 2)
check("stat hunting ground", st["Best hunting ground"], "Stranglethorn Vale (2 kills)")
check("stat nemesis", st["Nemesis"], "By Stander (killed you 1, you killed them 0)")
Data:Remove("Gank Er")
local _, deaths, kills = Data:Totals()
check("totals survive removal", deaths + kills, 4)

-- adding by name: unverified until that player is seen (enemies have no /who)
printed = {}
ns.Verify:Add("jane doe")
check("added names alert", Data:IsMarked("jane doe"), true)
check("unverified until seen", Data:Get("jane doe").verified, nil)
check("told it is unverified", said("Not verified yet"), true)
units.nameplate4 = { name = "Jane Doe", class = "ROGUE", level = 44, race = "Troll", guild = "Voodoo", enemy = true }
now = now + 10
Track:OnPlateAdded("nameplate4")
local j = Data:Get("jane doe")
check("first sight verifies", j.verifiedBy, "seen")
check("first sight fixes the spelling", j.name, "Jane Doe")
check("first sight details", Data.Describe(j) .. " " .. j.guild, "Level 44 Troll Rogue Voodoo")
check("first sight is said", said("Verified |cff40ff40Jane Doe"), true)
check("and alerts", said("Jane Doe|r is nearby"), true)
units.nameplate4 = nil
-- in sight when added: verified at once
units.target = { name = "Near By", class = "ROGUE", level = 30, race = "Human", enemy = true }
ns.Verify:Add("near by")
check("target verifies at once", Data:Get("Near By").verifiedBy, "seen")
check("target details", Data.Describe(Data:Get("Near By")), "Level 30 Human Rogue")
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
ns.Verify:Add("zed alpha")
check("picked suggestion is verified with details", Data.Describe(Data:Get("Zed Alpha")), "Level 20 Rogue")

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
check("first kill", h .. "|" .. line .. "|" .. score, "FIRST BLOOD|Vic Tim has been introduced to the graveyard.|You 1 - 0 Vic Tim   lifetime kill #10")
check("first kill is not a fanfare", big, false)
check("first kill of the session has a voice line", voice, "first_blood")
check("a later first kill on someone has none", select(5, brag({ name = "V", kills = 1, deaths = 0 }, 1, 1)), nil)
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
check("farmed lines and streak in the score", line .. "|" .. score, "V is basically a daily quest now.|You 12 - 0 V   2 kills in a row   lifetime kill #10")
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
check("its voice file is tried as ogg, then mp3", played[#played], "Interface\\AddOns\\MarkedForDeath\\Sounds\\double_kill.mp3")
local c0 = chimes
now = now + 5
Track:Kill("Multi Three", "honor")
check("three", banner.title.text, "TRIPLE KILL")
check("no file for it: the game's fanfare instead", chimes, c0 + 1)
now = now + 60
Track:Kill("Much Later", "honor")
check("too slow: not a multi kill", banner.title.text ~= "QUAD KILL", true)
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
check("kill number continues from the game's count", L:KillNumber(), 1250)
Data.db.stats.kills = Data.db.stats.kills + 1 -- a kill, before the game's statistic catches up
check("the next kill is one more", L:KillNumber(), 1251)
Data.db.stats.kills = Data.db.stats.kills - 1
gameStats[1490], gameStats[1488] = "300", "10" -- mobs (1487) are never counted
units.player = { name = "Alt Char", guid = "Player-1-ALT" }
gameStats[588] = 50
L:Read()
hk, kb, nchars = L:Totals()
check("characters add up", hk .. "/" .. kb .. "/" .. nchars, "1300/310/2")
units.player = me
local stl = {}
for _, l in ipairs(Data:Stats()) do stl[l[1]] = l[2] end
check("shown in the stats", stl["All-time honorable kills"], "1300 (2 characters)")
GetStatistic, GetAchievementInfo = nil, nil
Data.db.stats.before = nil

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
check("compact says what is in sight", select(4, ns.Compact.Lines(time())):find("no enemy players in sight", 1, true) ~= nil, true)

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
-- battle buddies: the group members there at a kill
function UnitClass() return "Mage", "MAGE" end
printed = {}
Track:Kill("Trio Two", "honor")
local bev = Data.db.history[#Data.db.history]
check("the kill notes who was with me", bev.b and bev.b[1], "My Friend")
check("and says so", said("with My Friend"), true)
check("buddies ranked", Data:Buddies("w")[1].name .. " " .. Data:Buddies("w")[1].kills .. " " .. Data:Buddies("w")[1].class, "My Friend 1 MAGE")
check("none in battlegrounds", #Data:Buddies("b"), 0)
local bst = {}
for _, l in ipairs(Data:Stats()) do bst[l[1]] = l[2] end
check("in the stats", bst["Battle buddies"], "My Friend (1)")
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
local hp = frames.MarkedForDeathHistorySearch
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
for _, c in ipairs({ "history", "history gank", "stats", "test", "test kill", "test kill 3", "brag", "brag", "add Foo Bar", "remove Foo Bar", "sound", "sound", "help" }) do SlashCmdList.MARKEDFORDEATH(c) end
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

-- the add box: one field; focus lists recent enemies; Tab fills in; a click or Enter adds
local ab = frames.MarkedForDeathAddBox
units.nameplate7 = { name = "Rex Omega", class = "ROGUE", enemy = true }
Track:OnPlateAdded("nameplate7")
ab.text = "Some Body"
ab.scripts.OnTextChanged(ab, true)
ab.scripts.OnEnterPressed(ab)
check("a typed name is added", Data:Get("Some Body") ~= nil, true)
check("box cleared", ab.text, "")
ab.scripts.OnEditFocusGained(ab)
ab.text = "re"
ab.scripts.OnTextChanged(ab, true)
ab.scripts.OnTabPressed(ab)
check("tab fills in the suggestion", ab.text, "Rex Omega")
ab.scripts.OnEnterPressed(ab)
check("suggested player added, verified", Data:Get("Rex Omega").verifiedBy, "seen")
units.nameplate8 = { name = "Zara Beta", enemy = true }
Track:OnPlateAdded("nameplate8")
local full = ns.Verify:Suggest("zara b", "")
check("a full name with a space still matches", #full == 1 and full[1].name, "Zara Beta")
units.nameplate8 = nil

frames.MarkedForDeathBanner.scripts.OnUpdate(frames.MarkedForDeathBanner, 0.5)

io.write(("%d checks, %d failed\n"):format(count, fails))
os.exit(fails == 0 and 0 or 1)
