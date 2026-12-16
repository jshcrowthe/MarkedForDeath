-- Marked for Death - Life.lua
-- All-time kills from before the addon was installed, read from the game's own
-- statistics (the Statistics tab of the achievements window): "Total Honorable
-- Kills", and the killing blows on players, which the game only counts for
-- battlegrounds and arenas. ("Total Killing Blows" is no use: it counts every
-- mob.) They are per character, so the last value read is kept for each
-- character and the totals add them up.
--
-- Nothing here is certain to exist on every client, so each step is optional:
-- the statistic ids are checked by name, looked up by name if they differ, and
-- GetPVPLifetimeStats is the fallback for honorable kills.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Life = {}
ns.Life = Life

local WANT = {
    hk = { id = 588, name = "Total Honorable Kills" },
    bgkb = { id = 1490, name = "Battleground Killing Blows", must = "battleground" },
    arkb = { id = 1488, name = "Arena Killing Blows", must = "arena" },
}
local found = {} -- field -> statistic id, false when this client has none

local function find(want)
    local _, name = U.Call(_G.GetAchievementInfo, want.id)
    name = U.Str(name)
    if name and name:lower():find("kill", 1, true) and (not want.must or name:lower():find(want.must, 1, true)) then return want.id end
    local cats = U.Call(_G.GetStatisticsCategoryList)
    if type(cats) ~= "table" then return false end
    for _, cat in ipairs(cats) do
        for i = 1, U.Num(U.Call(_G.GetCategoryNumAchievements, cat)) or 0 do
            local id, n = U.Call(_G.GetAchievementInfo, cat, i)
            if U.Str(n) == want.name and U.Num(id) then return id end
        end
    end
    return false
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
    for field, want in pairs(WANT) do
        if found[field] == nil then found[field] = find(want) end
        if found[field] then got[field] = number(U.Call(_G.GetStatistic, found[field])) end
    end
    if not got.hk then got.hk = U.Num(U.Call(_G.GetPVPLifetimeStats)) end
    if got.bgkb or got.arkb then got.kb = (got.bgkb or 0) + (got.arkb or 0) end
    if not got.hk and not got.kb then
        ns.Debug("no all-time kill statistics on this client (yet)")
        return
    end
    local st = Data.db.stats
    if type(st.chars) ~= "table" then st.chars = {} end
    local key = name .. "-" .. (realm or "")
    local c = st.chars[key] or { name = name }
    -- pkb: killing blows on players. (c.kb, from older versions, counted mobs.)
    c.hk, c.pkb, c.kb, c.t = got.hk or c.hk, got.kb or c.pkb, nil, time()
    st.chars[key] = c
    -- How far the game's count is ahead of the kills recorded by the addon. A
    -- kill announcement adds this to its own count instead of asking the game
    -- again, because the game's statistic is updated a moment after the kill.
    local hk = self:Totals()
    if hk then st.before = math.max(0, hk - st.kills) end
    ns.Debug("all-time kills read:", got.hk, got.kb)
end

-- honorable kills, killing blows on players in battlegrounds and arenas
-- (either may be nil), characters counted
function Life:Totals()
    local chars = Data.db.stats.chars
    if type(chars) ~= "table" then return nil, nil, 0 end
    local hk, kb, n = nil, nil, 0
    for _, c in pairs(chars) do
        n = n + 1
        if c.hk then hk = (hk or 0) + c.hk end
        if c.pkb then kb = (kb or 0) + c.pkb end
    end
    return hk, kb, n
end

-- the number of the latest kill, all time: recorded kills plus those from before
function Life:KillNumber()
    local st = Data.db.stats
    return st.kills + (st.before or 0)
end
