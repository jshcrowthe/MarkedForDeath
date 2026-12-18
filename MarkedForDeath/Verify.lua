-- Marked for Death - Verify.lua
-- Adding a player by name, and checking the name is a real player.
--
-- Enemy players cannot be looked up (/who does not show them), so a name is
-- verified only when the game itself shows that player as a unit: right away if
-- they are in sight when added or were seen earlier this session, otherwise the
-- first time Track sees them. Until then the entry is "unverified": it works,
-- but a misspelt name would never match anyone.
--
-- To avoid typing (and misspelling) names at all, Suggest offers the enemy
-- players seen in the last half hour - the ones you were just fighting.
-- (Track forgets them after that, so the list does not grow all session.)
local _, ns = ...
local U, Data, Track = ns.U, ns.Data, ns.Track

local Verify = {}
ns.Verify = Verify

local function described(e)
    local what = Data.Describe(e)
    return what ~= "" and (": " .. what) or ""
end

-- Track saw a player whose entry had never been verified
function Verify:OnFirstSight(e)
    ns.Print(("Verified |cff40ff40%s|r%s."):format(e.name, described(e)))
end

local function starts(s, prefix) return prefix == "" or s:sub(1, #prefix) == prefix end

-- Players to offer while a name is typed, best first: the enemy players seen
-- this session (latest first), then players on the list that do not alert;
-- not those I already watch or have put something up on.
-- first / last are what is typed so far in the two name boxes; both empty
-- gives the latest enemies seen. Each result: { name, class, level, race, t }
-- (t = GetTime() last seen, nil for players only known from the list).
function Verify:Suggest(first, last, max)
    first, last = U.Trim(first or ""):lower(), U.Trim(last or ""):lower()
    local out, have = {}, {}
    local function offer(key, rec, t)
        if have[key] or Data:IsMarked(key) then return end
        for _, w in ipairs(ns.Bounty:On(key)) do
            if ns.Bounty.Mine(w) then return end -- already up, by me
        end
        local f, l = key:match("^(%S+)%s*(.*)$")
        if not f then return end
        local ok
        if last ~= "" then
            ok = starts(f, first) and starts(l, last)
        else
            ok = starts(f, first) or starts(l, first) or starts(key, first)
        end
        if not ok then return end
        have[key] = true
        out[#out + 1] = { name = rec.name, class = rec.class, level = rec.level, race = rec.race, t = t }
    end
    for key, rec in pairs(Track.recent) do offer(key, rec, rec.t) end
    for key, e in pairs(Data.db.players) do offer(key, e, nil) end
    table.sort(out, function(a, b)
        if (a.t or -1) ~= (b.t or -1) then return (a.t or -1) > (b.t or -1) end
        return a.name < b.name
    end)
    for i = #out, (max or 6) + 1, -1 do out[i] = nil end
    return out
end

-- Puts a player on my own watch list (Bounty: alerts me only, shared with
-- nobody). Not a kill or a death, so not on the Killed me / My kills lists. A
-- name the game has shown lately is taken as it spells it.
function Verify:Add(name)
    local key = U.Key(name)
    if not key then return end
    local info = Track.recent[key] -- seen lately: the game named them
    for _, unit in ipairs({ "target", "mouseover", "focus" }) do
        if info then break end
        local d = Track:Describe(unit)
        if d and U.Key(d.name) == key then info = d end
    end
    local w, why = ns.Bounty:Place(info and info.name or name, "w")
    if not w then ns.Print(why) return end
    local e = Data:Get(w.n)
    if info or (e and e.verified) then
        ns.Print(("Watching for %s%s (just you)."):format(w.n, info and described(info) or ""))
    else
        ns.Print(("Watching for %s (just you). |cffff9933Not seen yet|r: check the spelling."):format(w.n))
    end
    ns.Alert:Refresh()
    ns.UI:Refresh()
end
