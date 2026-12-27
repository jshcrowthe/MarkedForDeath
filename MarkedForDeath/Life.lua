-- Marked for Death - Life.lua
-- All-time kills from before the addon was installed, read from the game's own
-- statistics (the Statistics tab of the achievements window): "Total Honorable
-- Kills", and the killing blows on players, which the game only counts for
-- battlegrounds and arenas. ("Total Killing Blows" is no use: it counts every
-- mob.) They are per character, so the last value read is kept for each
-- character (by its id, Data.Me) and the totals add them up. The leaderboard
-- takes the character logged in alone.
--
-- Nothing here is certain to exist on every client, so each step is optional:
-- the statistic ids are checked by name, looked up by name if they differ, and
-- GetPVPLifetimeStats is the fallback for honorable kills.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Life = {}
ns.Life = Life

-- id: where the statistic usually is; it is only taken when its name there
-- holds every word of `words`. Otherwise every statistic is looked through
-- for the exact name, then for the first name holding every word.
local WANT = {
    hk = { id = 588, name = "Total Honorable Kills", words = { "total", "honorable", "kill" } },
    bgkb = { id = 1490, name = "Battleground Killing Blows", words = { "battleground", "killing blow" } },
    arkb = { id = 1488, name = "Arena Killing Blows", words = { "arena", "killing blow" } },
    -- by where, for the leaderboard: honorable kills, and deaths to players
    whk = { id = 381, name = "World Honorable Kills", words = { "world", "honorable", "kill" } },
    bghk = { id = 382, name = "Battleground Honorable Kills", words = { "battleground", "honorable", "kill" } },
    arhk = { id = 383, name = "Arena Honorable Kills", words = { "arena", "honorable", "kill" } },
    pd = { id = 1501, name = "Total deaths from other players", words = { "death", "other players" } },
}
-- Deaths in battlegrounds have no total: the game counts them per battleground
-- ("Deaths in Warsong Gulch", ...), in the category Deaths > Battlegrounds.
-- Those are added up. The ids are where they are when the categories cannot
-- be listed; each is still checked by name.
local BG_DEATH_IDS = { 56, 57, 59, 64182 }
local BG_DEATH_NAME = "^deaths in "
local bgDeathIds, bgDeathTried
local RETRY = 60 -- seconds before a statistic that was not found is looked for again (they load late)
local found, tried, picked = {}, {}, {} -- field -> statistic id / when last looked for / the name it has

local function holds(name, words)
    local low = name:lower()
    for _, w in ipairs(words) do
        if not low:find(w, 1, true) then return false end
    end
    return true
end

local function find(want)
    local _, name = U.Call(_G.GetAchievementInfo, want.id)
    name = U.Str(name)
    if name and holds(name, want.words) then return want.id, name end
    local cats = U.Call(_G.GetStatisticsCategoryList)
    if type(cats) ~= "table" then return nil end
    local loose, looseName
    for _, cat in ipairs(cats) do
        for i = 1, U.Num(U.Call(_G.GetCategoryNumAchievements, cat)) or 0 do
            local id, n = U.Call(_G.GetAchievementInfo, cat, i)
            id, n = U.Num(id), U.Str(n)
            if id and n then
                if n:lower() == want.name:lower() then return id, n end
                if not loose and holds(n, want.words) then loose, looseName = id, n end
            end
        end
    end
    return loose, looseName
end

local function lookup(field)
    if found[field] then return found[field] end
    local now = GetTime()
    if tried[field] and now - tried[field] < RETRY then return nil end
    tried[field] = now
    found[field], picked[field] = find(WANT[field])
    return found[field]
end

local function findBgDeaths()
    local ids = {}
    local cats = U.Call(_G.GetStatisticsCategoryList)
    if type(cats) == "table" then
        for _, cat in ipairs(cats) do
            local title, parent = U.Call(_G.GetCategoryInfo, cat)
            local above = U.Num(parent) and U.Str((U.Call(_G.GetCategoryInfo, parent)))
            if U.Str(title) and title:lower():find("battleground", 1, true) and above and above:lower():find("death", 1, true) then
                for i = 1, U.Num(U.Call(_G.GetCategoryNumAchievements, cat)) or 0 do
                    local id, n = U.Call(_G.GetAchievementInfo, cat, i)
                    id, n = U.Num(id), U.Str(n)
                    if id and n and n:lower():find(BG_DEATH_NAME) then ids[#ids + 1] = id end
                end
            end
        end
    end
    if #ids == 0 then
        for _, id in ipairs(BG_DEATH_IDS) do
            local _, n = U.Call(_G.GetAchievementInfo, id)
            n = U.Str(n)
            if n and n:lower():find(BG_DEATH_NAME) then ids[#ids + 1] = id end
        end
    end
    return #ids > 0 and ids or nil
end

-- "1,234" -> 1234; "--" (not loaded yet, or never) -> nil
local function number(v)
    if U.Num(v) then return v end
    v = U.Str(v)
    local digits = v and v:gsub("%D", "")
    if not digits or digits == "" then return nil end
    return tonumber(digits)
end

-- Reads this character's numbers and stores them. Cheap; called at login, a
-- little later (the statistics load late) and when the Stats tab is shown.
function Life:Read()
    local name, realm = U.Str(U.Call(_G.UnitName, "player")), U.Str(U.Call(_G.GetRealmName))
    if not name then return end
    local got = {}
    for field in pairs(WANT) do
        local id = lookup(field)
        if id then got[field] = number(U.Call(_G.GetStatistic, id)) end
    end
    if not bgDeathIds and (not bgDeathTried or GetTime() - bgDeathTried >= RETRY) then
        bgDeathTried = GetTime()
        bgDeathIds = findBgDeaths()
    end
    if bgDeathIds then
        -- "--" for a battleground never died in. When every one says that the
        -- statistics may just not have loaded: the last value read is kept.
        local sum, any = 0, false
        for _, id in ipairs(bgDeathIds) do
            local v = number(U.Call(_G.GetStatistic, id))
            if v then sum, any = sum + v, true end
        end
        if any then got.bgd = sum end
    end
    if not got.hk then got.hk = U.Num(U.Call(_G.GetPVPLifetimeStats)) end
    if got.bgkb or got.arkb then got.kb = (got.bgkb or 0) + (got.arkb or 0) end
    local any = false
    for _ in pairs(got) do any = true end
    if not self.dumped then
        local missing = false
        for field in pairs(WANT) do
            if not found[field] then missing = true end
        end
        -- (nothing comes back while the statistics have not loaded: try again later)
        if (missing or not bgDeathIds) and #self:Dump() > 0 then self.dumped = true end
    end
    if not any then
        ns.Debug("no all-time kill statistics on this client (yet)")
        return
    end
    local st = Data.db.stats
    if type(st.chars) ~= "table" then st.chars = {} end
    -- Older versions kept characters by name and realm, which characters of
    -- one name share where the realm name is empty. That entry goes to the
    -- character that has the old history (Data:Claim), along with the old
    -- world kill gap, and is read again from the game here.
    local old = name .. "-" .. (realm or "")
    local key = Data.Me() or old
    local c = st.chars[key]
    if not c and key ~= old and Data.db.legacy == key then
        c = st.chars[old]
        st.chars[old] = nil
        if c then c.wBefore = c.wBefore or st.wBefore end
    end
    c = c or { name = name }
    c.name = name
    -- Any other character's old entry is its own (the old history's owner has
    -- had its entry moved by now): read again under its id, the old one would
    -- count it twice in the totals.
    local legacy = Data.db.legacy
    if key ~= old and legacy ~= key and legacy and st.chars[legacy] then st.chars[old] = nil end
    -- pkb: killing blows on players. (c.kb, from older versions, counted mobs.)
    c.hk, c.pkb, c.kb, c.t = got.hk or c.hk, got.kb or c.pkb, nil, time()
    for _, f in ipairs({ "whk", "bghk", "arhk", "pd", "bgd", "ard" }) do c[f] = got[f] or c[f] end
    st.chars[key] = c
    -- How far the game's count of world honorable kills (the leaderboard's
    -- Kills) is ahead of the honorable kills the addon recorded in the world.
    -- A kill announcement adds this to the addon's count instead of asking the
    -- game again, because the game's statistic is updated a moment after the
    -- kill. It only ever grows, so a kill the game has not counted yet does not
    -- push the next number back.
    local whk = self:Scoped("w", true)
    if whk then c.wBefore = math.max(c.wBefore or 0, whk - Data:Score("w", true).rh) end
    ns.Debug("all-time kills read:", got.hk, got.kb)
end

-- the characters to count: the one logged in (mine), or all of them
local function chars(mine)
    local all = Data.db.stats.chars
    if type(all) ~= "table" then return {} end
    if not mine then return all end
    local name, realm = U.Str(U.Call(_G.UnitName, "player")), U.Str(U.Call(_G.GetRealmName))
    local key = Data.Me() or (name and name .. "-" .. (realm or ""))
    return { key and all[key] } -- (none until it is first read)
end
Life.Chars = chars

-- this character's entry (or nil)
function Life:Mine() return chars(true)[1] end

-- honorable kills, killing blows on players in battlegrounds and arenas
-- (either may be nil), characters counted. mine: the character logged in only.
function Life:Totals(mine)
    local hk, kb, n = nil, nil, 0
    for _, c in pairs(chars(mine)) do
        n = n + 1
        if c.hk then hk = (hk or 0) + c.hk end
        if c.pkb then kb = (kb or 0) + c.pkb end
    end
    return hk, kb, n
end

-- killing blows on players in battlegrounds and arenas, all time (or nil)
function Life:Blows(mine)
    local _, kb = self:Totals(mine)
    return kb
end

-- The game's all-time counts in one kind of PvP ("w" world, "b" battlegrounds
-- and arenas), over every character read: honorable kills, deaths to players.
-- Either is nil when the game has no such count. World deaths are the deaths
-- to players that were not in a battleground or arena, so they need both.
-- mine: the character logged in only.
function Life:Scoped(scope, mine)
    local kills, deaths
    for _, c in pairs(chars(mine)) do
        local k, d
        local inside = (c.bgd or c.ard) and (c.bgd or 0) + (c.ard or 0) or nil
        if scope == "w" then
            k = c.whk
            d = c.pd and inside and math.max(0, c.pd - inside) or nil
        elseif scope == "b" then
            k = (c.bghk or c.arhk) and (c.bghk or 0) + (c.arhk or 0) or nil
            d = inside
        end
        if k then kills = (kills or 0) + k end
        if d then deaths = (deaths or 0) + d end
    end
    return kills, deaths
end

-- Every statistic of the game about kills or deaths, as the game names them:
-- { { id =, name =, value =, cat = category, parent = the category above } }.
-- Kept in db.gameStats (by /mfd gamestats, and once a session when a wanted
-- statistic was not found) so the names this client uses can be looked up.
function Life:Dump()
    local out = {}
    local function wanted(n)
        local low = n and n:lower()
        return low and (low:find("kill", 1, true) or low:find("death", 1, true) or low:find("died", 1, true))
    end
    local cats = U.Call(_G.GetStatisticsCategoryList)
    if type(cats) ~= "table" or #cats == 0 then
        -- no category list on this client: ask for every id in turn
        for id = 1, 3000 do
            local _, n = U.Call(_G.GetAchievementInfo, id)
            n = U.Str(n)
            if wanted(n) then
                local v = U.Call(_G.GetStatistic, id)
                local cat = U.Num(U.Call(_G.GetAchievementCategory, id))
                out[#out + 1] = { id = id, name = n, value = U.Num(v) or U.Str(v), cat = cat and U.Str((U.Call(_G.GetCategoryInfo, cat))) or nil }
            end
        end
        if #out > 0 then Data.db.gameStats = out end
        return out
    end
    for _, cat in ipairs(cats) do
        local title, parent = U.Call(_G.GetCategoryInfo, cat)
        local above = U.Num(parent) and parent > 0 and U.Str((U.Call(_G.GetCategoryInfo, parent))) or nil
        for i = 1, U.Num(U.Call(_G.GetCategoryNumAchievements, cat)) or 0 do
            local id, n = U.Call(_G.GetAchievementInfo, cat, i)
            id, n = U.Num(id), U.Str(n)
            if id and wanted(n) then
                local v = U.Call(_G.GetStatistic, id)
                out[#out + 1] = { id = id, name = n, value = U.Num(v) or U.Str(v), cat = U.Str(title), parent = above }
            end
        end
    end
    Data.db.gameStats = out
    return out
end

-- deaths to players, all time and anywhere, over every character read (or nil).
-- mine: the character logged in only.
function Life:PlayerDeaths(mine)
    local n
    for _, c in pairs(chars(mine)) do
        if c.pd then n = (n or 0) + c.pd end
    end
    return n
end

-- /mfd gamestats: which of the game's statistics were found, and what they say
function Life:Report()
    self:Read()
    self:Dump()
    local out = {}
    for _, field in ipairs({ "hk", "whk", "bghk", "arhk", "bgkb", "arkb", "pd" }) do
        local id = found[field]
        if not id and field:sub(1, 2) == "ar" then
            -- no arenas on this client: nothing to say
        elseif id then
            out[#out + 1] = ("%s: |cff6be67a%s|r  (\"%s\", statistic %d)"):format(WANT[field].name, tostring(number(U.Call(_G.GetStatistic, id)) or "not loaded"), picked[field] or "?", id)
        else
            out[#out + 1] = ("%s: |cffff5c5cnot found|r"):format(WANT[field].name)
        end
    end
    if bgDeathIds then
        local sum = 0
        for _, id in ipairs(bgDeathIds) do sum = sum + (number(U.Call(_G.GetStatistic, id)) or 0) end
        out[#out + 1] = ("Deaths in battlegrounds: |cff6be67a%d|r  (%d statistics added up)"):format(sum, #bgDeathIds)
    else
        out[#out + 1] = "Deaths in battlegrounds: |cffff5c5cnot found|r"
    end
    return out
end

-- The number of the latest kill in world PvP: the leaderboard's Kills (world
-- honorable kills, the game's all-time count) plus its Crimes (dishonorable
-- kills, which only the addon counts). Also returns each of the two.
function Life:KillNumber()
    local s, c = Data:Score("w", true), self:Mine()
    local honorable = math.max(s.rh + (c and c.wBefore or 0), (self:Scoped("w", true)) or 0)
    return honorable + s.dk, honorable, s.dk
end
