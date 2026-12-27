-- Marked for Death - Track.lua
-- Watches the enemy players around you and works out who killed whom.
--
-- WoW: Forever gives addons no combat log, so:
--   My kills    the honor message ("X dies, honorable kill"), the "You have
--               slain X!" message, and PARTY_KILL when it names a player
--               (mine, or a groupmate's on a player I was just near), and a
--               groupmate's addon saying they killed someone I was near
--               (Announce). Those last two catch the kills that give no honor.
--   My deaths   the death recap when the client has one and it names a player
--               seen nearby; otherwise the enemy players who had me targeted in
--               the last seconds before I died; failing that, the enemy player
--               I was fighting (my own target).
-- Enemy players are only seen through unit tokens: nameplates, target, focus
-- and mouseover. Enemy nameplates must be on for this to work well.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Track = {}
ns.Track = Track

local SEEN_TTL = 120      -- seconds an enemy player is remembered after last seen
local TARGET_WINDOW = 8   -- "had me targeted this recently" counts as killing me
local KILL_DEDUPE = 5     -- one kill is reported by several messages
local MULTI_WINDOW = 12   -- seconds between kills that still make a double / triple kill
Track.MULTI_WINDOW = MULTI_WINDOW
local FIGHT_WINDOW = 15   -- an enemy who was in the fight this recently still counts as part of it
local SHARED_DEDUPE = 60  -- a groupmate's word of a kill comes through the send queue, so it can be this late

local seen = {}           -- key -> { name, class, level, race, ... t, targetedMe }
local guids = {}          -- player GUID -> key
local helpers = {}        -- enemy key -> { friendly key -> { n = name, c = class, t = last seen attacking them } }
local recent = {}         -- key -> the same records, kept for the session (name suggestions)
local RECENT_MAX = 300
local RECENT_TTL = 1800   -- seconds out of sight after which a player is no longer offered in the add box
local plates = {}         -- nameplate unit tokens on screen
local lastKill = {}       -- key -> GetTime() of the last recorded kill
Track.seen, Track.recent = seen, recent

function Track.Zone()
    local zone = U.Str(U.Call(_G.GetRealZoneText)) or U.Str(U.Call(_G.GetZoneText))
    local sub = U.Str(U.Call(_G.GetSubZoneText))
    if zone and sub and sub ~= zone then return sub .. ", " .. zone end
    return zone or sub or "Unknown"
end

local function unitName(unit)
    local n = U.Str(U.Call(_G.UnitName, unit))
    if not n or n == _G.UNKNOWNOBJECT then return nil end
    -- the full display name (Forever characters have a last name)
    return U.Str(U.Call(_G.GetUnitName, unit, true)) or n
end

-- Everything the game shows about a player unit (any player, friend or foe)
function Track:Describe(unit)
    if not U.True(U.Call(_G.UnitIsPlayer, unit)) then return nil end
    local name = unitName(unit)
    if not name then return nil end
    local info = { name = name, verified = "seen" }
    local className, class = U.Call(_G.UnitClass, unit)
    info.className, info.class = U.Str(className), U.Str(class)
    info.level = U.Num(U.Call(_G.UnitLevel, unit))
    local race, raceFile = U.Call(_G.UnitRace, unit)
    info.race, info.raceFile = U.Str(race), U.Str(raceFile) -- (raceFile: the same in every language, "NightElf")
    info.sex = U.Num(U.Call(_G.UnitSex, unit))
    -- false: in no guild (not nil, so it clears the guild of one who has left theirs)
    info.guild = U.Str(U.Call(_G.GetGuildInfo, unit)) or false
    info.faction = U.Str(U.Call(_G.UnitFactionGroup, unit))
    local hp = U.Num(U.Call(_G.UnitHealthMax, unit))
    if hp and hp > 100 then info.hp = hp end -- 100 is a percentage, not their health
    return info
end

function Track:IsEnemyPlayer(unit)
    if not U.True(U.Call(_G.UnitExists, unit)) or not U.True(U.Call(_G.UnitIsPlayer, unit)) then return false end
    if U.True(U.Call(_G.UnitIsUnit, unit, "player")) then return false end
    return U.True(U.Call(_G.UnitCanAttack, "player", unit)) or U.True(U.Call(_G.UnitIsEnemy, "player", unit))
end

-- Looks at one unit for a friendly player who is attacking an enemy player:
-- in combat, with a living enemy player as their target. The game does not
-- show addons who dealt damage, so this is how the others in a fight are known:
-- anyone on my side, in my group or not. Players outside the group are only
-- seen when they are my target, focus or mouseover, someone's target, or have
-- a nameplate (friendly nameplates on).
function Track:Helper(unit, now)
    if not U.True(U.Call(_G.UnitExists, unit)) or not U.True(U.Call(_G.UnitIsPlayer, unit)) then return end
    if U.True(U.Call(_G.UnitIsUnit, unit, "player")) or self:IsEnemyPlayer(unit) then return end
    if not U.True(U.Call(_G.UnitAffectingCombat, unit)) then return end
    local target = unit .. "target"
    if not self:IsEnemyPlayer(target) or U.True(U.Call(_G.UnitIsDeadOrGhost, target)) then return end
    local name, enemy = unitName(unit), U.Key(unitName(target))
    local key = U.Key(name)
    if not key or not enemy then return end
    local _, class = U.Call(_G.UnitClass, unit)
    helpers[enemy] = helpers[enemy] or {}
    helpers[enemy][key] = { n = name, c = U.Str(class), t = now or GetTime() }
end

-- Looks at one unit. Returns its key when it is an enemy player.
function Track:Scan(unit, now)
    if not self:IsEnemyPlayer(unit) then return nil end
    local name = unitName(unit)
    local key = U.Key(name)
    if not key then return nil end
    now = now or GetTime()

    local rec = seen[key]
    if not rec then
        rec = recent[key] or {}
        seen[key], recent[key] = rec, rec
        ns.Debug("saw enemy player", name)
    end
    rec.name, rec.t = name, now
    -- their details: on first sight, then every few seconds (level ups, guild)
    if not rec.detailsAt or now - rec.detailsAt > 5 then
        rec.detailsAt = now
        for k, v in pairs(self:Describe(unit) or {}) do rec[k] = v end
    end
    local guid = U.Str(U.Call(_G.UnitGUID, unit))
    if guid then guids[guid] = key end
    -- in the fight: they have me targeted, or I have them targeted while fighting
    if U.True(U.Call(_G.UnitIsUnit, unit .. "target", "player")) then
        rec.targetedMe, rec.fought = now, now
    elseif self.combatAt and now - self.combatAt < 2 and U.True(U.Call(_G.UnitIsUnit, unit, "target"))
        and not U.True(U.Call(_G.UnitIsDeadOrGhost, unit)) then
        rec.fought = now
    end

    local e = Data:Get(key)
    local alive = not U.True(U.Call(_G.UnitIsDeadOrGhost, unit))
    rec.dead = not alive or nil -- (the race hunt's button passes over a corpse)
    if e then
        local unverified = not e.verified
        Data:Seen(key, rec, Track.Zone())
        if unverified and e.verified then ns.Verify:OnFirstSight(e) end
    end
    -- (or on someone who called for help, whom I'm on my way to)
    local want = alive and (ns.Bounty:Wanted(key, rec.guild, rec.faction) or (ns.Help and ns.Help.Wanted(key)))
    local bg = ns.Match.InBattleground()
    if want and bg and want.k ~= "w" then want = nil end -- friends' and guild's: world PvP only
    if want and want.k == "w" then ns.Bounty.Seen(want, rec, Track.Zone()) end
    -- a marked player, or one with a bounty or kill on sight by name, in world PvP: the guild and group
    -- hear where. (Not a whole guild's members: too many. Not my own watch list: that one is mine alone.)
    if alive and not bg and ns.Sightings and ((e and Data:IsMarked(key)) or ns.Sightings.Told(want)) then ns.Sightings:Saw(key, rec, now) end
    if alive and e and Data:IsMarked(key) then
        ns.Alert:Sighted(key, rec, now)
    elseif want and bg then
        ns.Alert:Sighted(key, rec, now) -- my watch, in a battleground: the quiet toast, as for the list
    elseif want then
        ns.Alert:Sighted(key, rec, now, false, want) -- a friend or guild member wants them dead
    elseif alive and self.KoS() and U.True(U.Call(_G.UnitCanAttack, "player", unit)) then
        ns.Alert:Sighted(key, rec, now, true) -- not on the list (or muted there): marked all the same
    end
    return key
end

-- an enemy player seen recently, by name (any case)
function Track:Known(name)
    local key = U.Key(name)
    return key ~= nil and recent[key] ~= nil
end

-- Kill on Sight (a setting, /mfd kos): in world PvP every enemy player I can
-- attack is treated as marked while in sight. Nothing is added to the list.
function Track.KoS()
    return Data:Settings().kos and not ns.Match.InBattleground() and true or false
end

-- Every unit token an enemy player can turn up under. Nameplates are the real
-- scan of the surroundings: every enemy within nameplate range and line of
-- sight has one. They are polled by number as well as followed by event, so a
-- plate whose "added" event was missed or unreadable is still looked at.
local PLATES, OTHERS, GROUP = {}, {
    "target", "focus", "mouseover", "softenemy", "softinteract", "targettarget", "focustarget", "mouseovertarget", "pettarget",
    "arena1", "arena2", "arena3", "arena4", "arena5",
}, {}
local POLLED = {} -- (the plates polled by number: one followed by event among them is not looked at twice)
for i = 1, 40 do PLATES[i] = "nameplate" .. i; POLLED[PLATES[i]] = true end
for i = 1, 4 do GROUP[#GROUP + 1] = "party" .. i .. "target" end
for i = 1, 40 do GROUP[#GROUP + 1] = "raid" .. i .. "target" end

function Track:Tick()
    local now = GetTime()
    local inSight = {}
    for _, unit in ipairs(PLATES) do
        local key = self:Scan(unit, now)
        if key then inSight[key] = true else self:Helper(unit, now) end
    end
    for unit in pairs(plates) do
        if not POLLED[unit] then
            local key = self:Scan(unit, now)
            if key then inSight[key] = true else self:Helper(unit, now) end
        end
    end
    for _, unit in ipairs(OTHERS) do
        if not self:Scan(unit, now) then self:Helper(unit, now) end
    end
    -- who my group is fighting (every other tick: up to 44 units)
    self.odd = not self.odd
    if self.odd and U.True(U.Call(_G.IsInGroup)) then
        for _, unit in ipairs(GROUP) do
            self:Scan(unit, now)
            self:Helper(unit:gsub("target$", ""), now)
        end
    end
    for enemy, by in pairs(helpers) do
        local any = false
        for key, h in pairs(by) do
            if now - h.t > 60 then by[key] = nil else any = true end
        end
        if not any then helpers[enemy] = nil end
    end
    local n = 0
    for _ in pairs(inSight) do n = n + 1 end
    self.inSight = n -- (/mfd scan and the tests read it)
    if U.True(U.Call(_G.UnitAffectingCombat, "player")) then
        self.combatAt = now
        if not self.inCombat then self:CombatStart() end
    elseif self.inCombat and now - (self.combatAt or 0) > 1 then
        self.inCombat = false
    end
    local count = 0
    for key, rec in pairs(seen) do
        if now - rec.t > SEEN_TTL then
            seen[key] = nil
            rec.targetedMe = nil
        end
    end
    -- the add box offers the enemies seen lately, not everyone since login
    for key, rec in pairs(recent) do
        if not seen[key] and now - (rec.t or 0) > RECENT_TTL then recent[key] = nil else count = count + 1 end
    end
    if count > RECENT_MAX then -- a long battleground session: forget the oldest half
        local old = {}
        for key, rec in pairs(recent) do old[#old + 1] = { key, rec.t } end
        table.sort(old, function(a, b) return a[2] < b[2] end)
        for i = 1, math.floor(#old / 2) do
            if not seen[old[i][1]] then recent[old[i][1]] = nil end
        end
    end
    ns.Alert:Refresh()
    if ns.HuntTarget then ns.HuntTarget:Refresh() end
end

-- /mfd scan: what the addon can see right now, to check that scanning works.
-- Returns the lines to print.
function Track:Report()
    local lines = {}
    local show, dist = U.Str(U.Call(_G.GetCVar, "nameplateShowEnemies")), U.Str(U.Call(_G.GetCVar, "nameplateMaxDistance"))
    local total, players, enemies, named, list = 0, 0, 0, 0, {}
    for _, unit in ipairs(PLATES) do
        if U.True(U.Call(_G.UnitExists, unit)) then
            total = total + 1
            if U.True(U.Call(_G.UnitIsPlayer, unit)) then players = players + 1 end
            if self:IsEnemyPlayer(unit) then
                enemies = enemies + 1
                local name = unitName(unit)
                if name then
                    named = named + 1
                    if #list < 8 then list[#list + 1] = name .. (Data:IsMarked(name) and " |cffff4040(marked)|r" or "") end
                end
            end
        end
    end
    lines[#lines + 1] = ("Enemy nameplates: %s, range %s yards."):format(show == "1" and "on" or (show == "0" and "|cffff4040OFF|r" or "?"), dist or "?")
    lines[#lines + 1] = ("Nameplates in sight: %d (%d players, %d enemy players, %d with a name I can read)."):format(total, players, enemies, named)
    if #list > 0 then lines[#lines + 1] = "Enemy players: " .. table.concat(list, ", ") end
    if show == "0" then
        lines[#lines + 1] = "Enemy nameplates are off, so only your target and mouseover are checked. Turn them on (default key: V)."
    elseif enemies > named then
        lines[#lines + 1] = "|cffff4040The game is hiding enemy names on nameplates here|r: those players can only be recognised when targeted or moused over."
    elseif enemies > 0 then
        lines[#lines + 1] = "Scanning works: every enemy player with a nameplate is checked against your list."
    else
        lines[#lines + 1] = "No enemy player has a nameplate right now. An enemy is scanned once they are within nameplate range and in line of sight."
    end
    return lines
end

function Track:OnPlateAdded(unit)
    unit = U.Str(unit)
    if not unit then return end
    plates[unit] = true
    self:Scan(unit)
end

function Track:OnPlateRemoved(unit)
    unit = U.Str(unit)
    if unit then plates[unit] = nil end
end

function Track:ClearPlates()
    for unit in pairs(plates) do plates[unit] = nil end
end

-------------------------------------------------------------------------------
-- My kills
-------------------------------------------------------------------------------
-- The size of the fight right now: my side (me and the group members close by)
-- and theirs (enemy players who were in it in the last FIGHT_WINDOW seconds:
-- had me targeted, were my target in combat, or were just killed by me).
-- also: keys that count whatever their record says (the one killed, the killers).
-- Third: my battle buddies, { n = name, c = class }: the friendly players, in
-- my group or not, seen attacking one of the `also` players (the one killed)
-- in the last FIGHT_WINDOW seconds. Those outside the group count on my side
-- of the fight too.
function Track:Odds(now, also)
    local foes, counted = 0, {}
    for key, rec in pairs(recent) do
        if rec.fought and now - rec.fought <= FIGHT_WINDOW then counted[key] = true end
    end
    for _, key in ipairs(also or {}) do counted[key] = true end
    for _ in pairs(counted) do foes = foes + 1 end
    local allies, buddies, mine = 1, {}, {}
    local raid = U.True(U.Call(_G.IsInRaid))
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if U.True(U.Call(_G.UnitExists, unit)) and not U.True(U.Call(_G.UnitIsUnit, unit, "player"))
            and U.True(U.Call(_G.UnitIsVisible, unit)) and not U.True(U.Call(_G.UnitIsDeadOrGhost, unit)) then
            allies = allies + 1
            mine[U.Key(unitName(unit)) or unit] = true
        end
    end
    local got = {}
    for _, enemy in ipairs(also or {}) do
        for key, h in pairs(helpers[enemy] or {}) do
            if now - h.t <= FIGHT_WINDOW and not got[key] then
                got[key] = true
                buddies[#buddies + 1] = { n = h.n, c = h.c }
                if not mine[key] then allies = allies + 1 end
            end
        end
    end
    table.sort(buddies, function(a, b) return a.n < b.n end)
    return allies, math.max(1, foes), buddies
end

-- Every stretch of combat has an id (the time it began): kills made without
-- leaving combat between them are one fight, however long it lasts.
function Track:CombatStart()
    self.inCombat, self.combatAt, self.combatId = true, GetTime(), time()
end

-- what the history notes with every entry: my level, where this is, the fight's size
local function stamp(self, now, also)
    Data.myLevel = U.Num(U.Call(_G.UnitLevel, "player"))
    Data.where = ns.Match.InBattleground() and "b" or (U.True(U.Call(_G.IsInInstance)) and "i" or "w")
    Data.allies, Data.foes, Data.buddies = self:Odds(now, also)
    -- a kill's message can come a moment after combat has ended
    Data.fight = (self.combatAt and now - self.combatAt < 5) and self.combatId or nil
end

-- kills in a row and in quick succession (each within MULTI_WINDOW of the last)
local function count(self, now)
    self.streak = (self.streak or 0) + 1
    self.multi = (self.multiAt and now - self.multiAt <= MULTI_WINDOW) and self.multi + 1 or 1
    self.multiAt = now
end

-- In a battleground only my own killing blows count, and only the moments are shown
local function bgBlow(self, e, now, upgraded)
    count(self, now)
    ns.Match:Blow(e.name, self.streak, self.multi, upgraded)
    if Data:Settings().brag then ns.Alert:BgKill(e, { streak = self.streak, multi = self.multi }) end
end

-- via: "honor" (the honor message: my side killed them near me) or "blow" (my
-- own killing blow). One kill can be reported both ways, in either order.
function Track:Kill(name, via)
    local key = U.Key(name)
    if not key then return end
    local now = GetTime()
    local bg = ns.Match.InBattleground()
    local last = lastKill[key]
    if last and now - last.t < KILL_DEDUPE then
        -- the same kill again: worth knowing only if it now turns out to be my blow
        if via == "blow" and last.via ~= "blow" then
            last.via = "blow"
            local e = Data:MarkBlow(key)
            if e and bg then bgBlow(self, e, now, true) end
            ns.UI:Refresh()
        end
        return
    end
    lastKill[key] = { t = now, via = via }
    local rec = seen[key]
    if rec then rec.fought = now end
    stamp(self, now, { key })
    local e = Data:RecordKill(rec and rec.name or name, rec, Track.Zone(), via)
    ns.Alert:Forget(key) -- they will be back: alert again when they are
    if bg then
        if via == "blow" then bgBlow(self, e, now) else ns.Match:Assist(e.name) end
    else
        count(self, now)
        local first = not self.killed
        self.killed = true
        -- out in the world it is announced; in a dungeon just noted
        local instance = U.True(U.Call(_G.IsInInstance))
        if not instance then
            ns.Announce:Kill(e, key, via, self.streak, self.multi)
            ns.Bounty:Kill(key)
        end
        if Data:Settings().brag and not instance then
            ns.Alert:Kill(e, { streak = self.streak, multi = self.multi, first = first, allies = Data.allies, foes = Data.foes, buddies = Data.buddies })
        else
            ns.Print(("You killed |cff40ff40%s|r (%d total, they have killed you %d)."):format(e.name, e.kills, e.deaths))
        end
    end
    ns.UI:Refresh()
end

-- how long a kill's messages keep arriving: a "you have slain" this late still
-- makes it my blow (Announce and Bounty wait this long to know)
Track.KILL_DEDUPE = KILL_DEDUPE

-- how the latest kill of this player (key) was seen, while it is fresh
function Track.LastVia(key)
    local last = key and lastKill[key]
    return last and GetTime() - last.t < 30 and last.via or nil
end

-- A groupmate killed this enemy player (their addon said so, or PARTY_KILL):
-- my kill too if I was near them just now. Battlegrounds have their own rules.
-- late: their addon said so. That message waits in their send queue, so it can
-- come well after my own honor message for the same kill: one I already have
-- from the last minute is that kill. (PARTY_KILL comes at once, and a player
-- who is up again soon after, by a soulstone or a res, can die again.)
function Track:SharedKill(name, late)
    local key = U.Key(name)
    local rec = key and seen[key]
    if not rec or GetTime() - rec.t > FIGHT_WINDOW or ns.Match.InBattleground() then return end
    local last = late and lastKill[key]
    if last and GetTime() - last.t < SHARED_DEDUPE then return end
    self:Kill(rec.name, "group")
end

local honorPats, slainPat, awardPat

local function buildPatterns()
    honorPats = {}
    for _, g in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK", "COMBATLOG_HONORGAIN_EXHAUSTION1" }) do
        local p, order = U.FormatToPattern(U.Str(_G[g]))
        if p then honorPats[#honorPats + 1] = { p, order } end
    end
    honorPats[#honorPats + 1] = { "^(.-) dies, honorable kill", { 1 } }
    awardPat = (U.FormatToPattern(U.Str(_G.COMBATLOG_HONORAWARD)))
    local p, order = U.FormatToPattern(U.Str(_G.SELFKILLOTHER))
    slainPat = p and { p, order } or { "^You have slain (.-)!$", { 1 } }
end

-- CHAT_MSG_COMBAT_HONOR_GAIN: only players give honor kills
function Track:OnHonor(text)
    text = U.Str(text)
    if not text then return end
    if not honorPats then buildPatterns() end
    for _, p in ipairs(honorPats) do
        local name = U.MatchArg(text, p[1], p[2], 1)
        if name and name ~= "" then
            self:Kill(name, "honor")
            return
        end
    end
    -- honor with no name in it is not a kill: an objective, a quest, a bonus
    if awardPat and text:find(awardPat) then return end
    if text:find("^You have been awarded [%d,%.]+ [Hh]onor") then return end
    ns.Debug("honor message not understood:", text)
end

-- CHAT_MSG_COMBAT_HOSTILE_DEATH "You have slain X!": also sent for creatures, so
-- X must be an enemy player seen nearby (or one already on the list)
function Track:OnHostileDeath(text)
    text = U.Str(text)
    if not text then return end
    if not honorPats then buildPatterns() end
    local name = U.MatchArg(text, slainPat[1], slainPat[2], 1)
    local key = U.Key(name)
    if key and (seen[key] or Data:Get(key)) then self:Kill(name, "blow") end
end

local function groupmate(guid)
    local raid = U.True(U.Call(_G.IsInRaid))
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if U.Str(U.Call(_G.UnitGUID, unit)) == guid then return true end
    end
    return false
end

-- PARTY_KILL attackerGUID, targetGUID
function Track:OnPartyKill(attacker, target)
    attacker, target = U.Str(attacker), U.Str(target)
    if not attacker or not target or not target:find("^Player%-") then return end
    if attacker ~= U.Str(U.Call(_G.UnitGUID, "player")) then
        -- a groupmate's killing blow: mine too if I was in on it
        local key = guids[target]
        if key and seen[key] and groupmate(attacker) then self:SharedKill(seen[key].name) end
        return
    end
    local key = guids[target]
    local name = key and seen[key] and seen[key].name
    if not name then
        name = U.Str((select(6, U.Call(_G.GetPlayerInfoByGUID, target))))
    end
    if name then self:Kill(name, "blow") end
end

-------------------------------------------------------------------------------
-- My deaths
-------------------------------------------------------------------------------
-- CHAT_MSG_SYSTEM: the "You died. [Death Recap]" link carries the recap's id
function Track:OnSystemMessage(text)
    text = U.Str(text)
    local id = text and text:match("|Hdeath:(%d+)")
    if id then self.recapID, self.recapAt, self.recapIDs = tonumber(id), GetTime(), true end
end

-- names of whoever dealt the last hits, from the death recap, if there is one
function Track:RecapSources()
    local out = {}
    local DR = _G.C_DeathRecap
    if not (DR and DR.GetRecapEvents) then return out end
    -- only a recap that came with this death: an older one names other players
    local fresh = self.recapID and self.deadAt and self.recapAt and self.recapAt >= self.deadAt - 2
    local events = fresh and U.Call(DR.GetRecapEvents, self.recapID)
    self.recapID = nil
    -- (a client that never links one: its latest recap, which is this death's)
    if (type(events) ~= "table" or U.IsSecret(events)) and not self.recapIDs then events = U.Call(DR.GetRecapEvents) end
    if type(events) ~= "table" or U.IsSecret(events) then return out end
    for _, ev in ipairs(events) do
        local src = type(ev) == "table" and U.Str(ev.sourceName)
        if src then out[#out + 1] = src end
    end
    ns.Debug("death recap sources:", #out)
    return out
end

function Track:OnPlayerDead()
    local now = GetTime()
    if self.deadAt and now - self.deadAt < 3 then return end
    self.deadAt = now
    self.streak, self.multi, self.multiAt = 0, 0, nil
    self:Tick() -- one last look at who has me targeted
    local zone = Track.Zone()
    local bg = ns.Match.InBattleground()
    stamp(self, now) -- the fight as it stood when I died; the killers are added below
    local allies, fought = Data.allies, Data.foes

    local via, order = {}, {}
    local function add(key, how)
        if not via[key] then order[#order + 1] = key end
        via[key] = how
    end
    for key, rec in pairs(seen) do
        if rec.targetedMe and now - rec.targetedMe <= TARGET_WINDOW then add(key, "target") end
    end

    -- my target as I died (by the time the recap is in, it may have changed)
    local targetKey = self:IsEnemyPlayer("target") and U.Key(unitName("target"))

    -- the recap can arrive a moment after the death
    C_Timer.After(0.5, function()
        local recap = {}
        for _, src in ipairs(self:RecapSources()) do
            local key = U.Key(src)
            if key and seen[key] and not recap[key] then recap[key] = true; recap[#recap + 1] = key end
        end
        if #recap > 0 then
            -- the recap knows who actually hit me: it replaces the guess
            via, order = {}, {}
            for _, key in ipairs(recap) do add(key, "recap") end
        elseif #order == 0 and self.combatAt and now - self.combatAt <= 10 and targetKey and seen[targetKey] then
            add(targetKey, "mytarget")
        end

        Data.allies, Data.foes = allies, math.max(fought, #order)
        -- A battleground fight: with several enemies on me (or none seen) and no
        -- recap, blaming everyone would fill the list. The death counts, nobody is blamed.
        if bg and #recap == 0 and #order ~= 1 then
            Data:RecordUnknownDeath(zone, #order > 1 and "crowd" or "unseen")
            ns.Match:Death()
            ns.UI:Refresh()
            return
        end
        if #order == 0 then
            -- not counted (it may have been a mob), but enemies were about: still a
            -- reason to call for help
            for _, rec in pairs(seen) do
                if now - rec.t <= 15 then
                    ns.Print("You died near enemy players, but I could not tell who did it. /mfd add <name> marks one by hand.")
                    if ns.Help then ns.Help:Died() end
                    break
                end
            end
            return
        end
        table.sort(order)
        Data:CountDeath(zone)
        local names = {}
        for _, key in ipairs(order) do
            local rec = seen[key]
            local e = Data:RecordDeath(rec.name, rec, zone, via[key])
            ns.Alert:Suppress(key, rec, GetTime())
            names[#names + 1] = e.name
            if not bg then ns.Print(("|cffff4040%s|r killed you (%d %s%s).%s"):format(e.name, e.deaths, e.deaths == 1 and "time" or "times",
                Data.foes > 1 and (", a " .. Data.allies .. "v" .. Data.foes) or "",
                Data:IsMarked(key) and " Marked for death." or "")) end
            ns.Debug("attributed by", via[key])
        end
        if bg then ns.Match:Death(names) elseif ns.Help then ns.Help:Died() end -- (world PvP: call for help?)
        ns.UI:Refresh()
    end)
end
