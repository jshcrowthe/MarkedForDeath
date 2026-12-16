-- Marked for Death - Match.lua
-- Battlegrounds. Kills come too fast there to announce each one, and the honor
-- message fires for every kill your side makes near you, so inside one:
--   * only killing blows count for streaks and multi kills, and only those
--     moments are shown, as a small toast (Alert:BgKill)
--   * honor kills without the blow are logged as assists, silently
--   * a marked player is announced once per match, quietly (Alert:Sighted)
--   * a death is pinned on a player only when it is clear who it was
--     (Track:OnPlayerDead)
--   * a recap is shown when the match ends or you leave.
-- This file keeps the tally for that recap.
local _, ns = ...
local U = ns.U

local Match = {}
ns.Match = Match

local cur -- the tally of the battleground I am in, nil outside one

function Match.InBattleground()
    local inside, kind = U.Call(_G.IsInInstance)
    kind = U.Str(kind)
    return U.True(inside) and (kind == "pvp" or kind == "arena")
end

local function tally()
    if not cur and Match.InBattleground() then -- also after a /reload mid match
        cur = { blows = 0, assists = 0, deaths = 0, best = 0, multi = 0, killed = {}, killedBy = {} }
        ns.Alert:NewMatch()
    end
    if cur and not cur.zone then cur.zone = U.Str(U.Call(_G.GetRealZoneText)) end
    return cur
end

-- PLAYER_ENTERING_WORLD: into a battleground, or out of one
function Match:Check()
    if Match.InBattleground() then
        tally()
    elseif cur then
        self:Recap()
        cur = nil
    end
end

-- I landed the killing blow. upgraded: this kill was already counted as an assist.
function Match:Blow(name, streak, multi, upgraded)
    local m = tally()
    if not m then return end
    m.blows = m.blows + 1
    if upgraded then m.assists = math.max(0, m.assists - 1) else m.killed[name] = (m.killed[name] or 0) + 1 end
    m.best, m.multi = math.max(m.best, streak), math.max(m.multi, multi)
end

-- my side killed them near me (an honor kill): not necessarily my doing
function Match:Assist(name)
    local m = tally()
    if not m then return end
    m.assists = m.assists + 1
    m.killed[name] = (m.killed[name] or 0) + 1
end

-- names: who it was pinned on, if anyone
function Match:Death(names)
    local m = tally()
    if not m then return end
    m.deaths = m.deaths + 1
    for _, name in ipairs(names or {}) do m.killedBy[name] = (m.killedBy[name] or 0) + 1 end
end

local function top(counts)
    local best, n = nil, 0
    for name, c in pairs(counts) do
        if c > n or (c == n and best and name < best) then best, n = name, c end
    end
    return best, n
end

local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- The recap of a tally: zone, line 1 (the numbers), line 2 (streak and names).
-- nil when nothing happened.
function Match.Describe(m)
    if not m or m.blows + m.assists + m.deaths == 0 then return nil end
    local l1 = ("%s   %s   %s"):format(count(m.blows, "killing blow", "killing blows"),
        count(m.assists, "assist", "assists"), count(m.deaths, "death", "deaths"))
    local parts = {}
    if m.best > 1 then parts[#parts + 1] = "best streak " .. m.best end
    if m.multi > 1 then parts[#parts + 1] = "best multi kill " .. m.multi end
    local prey, pn = top(m.killed)
    if prey then parts[#parts + 1] = ("most killed: %s (%d)"):format(prey, pn) end
    local nemesis, nn = top(m.killedBy)
    if nemesis then parts[#parts + 1] = ("killed you most: %s (%d)"):format(nemesis, nn) end
    return m.zone or "Battleground", l1, table.concat(parts, "   ")
end

-- once per match: when it ends (PVP_MATCH_COMPLETE, where the client has it) or on leaving
function Match:Recap()
    local m = cur
    if not m or m.done then return end
    m.done = true
    local zone, l1, l2 = Match.Describe(m)
    if not zone then return end
    ns.Print(("|cffffd11a%s|r  %s"):format(zone, l1))
    if l2 ~= "" then ns.Print(l2) end
    ns.Alert:Recap(zone, l1, l2)
end

function Match:Current() return cur end
