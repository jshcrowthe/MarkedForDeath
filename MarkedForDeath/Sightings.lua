-- Marked for Death - Sightings.lua
-- Shared sightings: when I see a player I have marked, or one with a bounty or
-- kill on sight on them, my guild and group hear where. Whoever has that player
-- marked or wanted too gets a line in chat ("Grim Halloway seen by Xeph at
-- Tarren Mill, Hillsbrad Foothills"), and the Watching and Bounties views and
-- the list's tooltips say where the guild last saw them. Only in world PvP.
--
-- Over the wire (prefix "MFD"), on the guild channel and the group's:
--   V1;n=Name;z=Sub, Zone[;c=CLASS][;l=60][;g=Guild]
--   db.sightings[key] = { n = name, z = zone, by = who saw them, t = when, c = class, l = level }
local _, ns = ...
local U, Data = ns.U, ns.Data

local Sightings = {}
ns.Sightings = Sightings

local PREFIX = "MFD"
local SEND_GAP = 60     -- seconds between my words on the same player
local SAY_GAP = 300     -- seconds between chat lines on the same player
local NEAR = 10         -- seconds: in my own sight that recently, and the line is no news
local KEEP = 7 * 86400  -- sightings older than this are forgotten

local sentAt, saidAt = {}, {} -- key -> GetTime()

local function inGuild() return U.True(U.Call(_G.IsInGuild)) or U.Str(U.Call(_G.GetGuildInfo, "player")) ~= nil end
local function inRaid() return U.True(U.Call(_G.IsInRaid)) end
local function inGroup() return inRaid() or U.True(U.Call(_G.IsInGroup)) end
local function sub(z) return type(z) == "string" and (z:match("^([^,]+),") or z) or nil end

local function all()
    local db = Data.db
    if type(db.sightings) ~= "table" then db.sightings = {} end
    return db.sightings
end

function Sightings.Encode(s)
    local parts = { "V1;n=" .. s.n, "z=" .. (tostring(s.z or ""):gsub("[;=|]", "")) }
    if s.c then parts[#parts + 1] = "c=" .. s.c end
    if s.l then parts[#parts + 1] = "l=" .. s.l end
    if s.g then parts[#parts + 1] = "g=" .. (tostring(s.g):gsub("[;=|]", "")) end
    return table.concat(parts, ";")
end

function Sightings.Decode(text)
    if type(text) ~= "string" or text:sub(1, 3) ~= "V1;" then return nil end
    if text:find("|", 1, true) then return nil end -- (none of the game's |c colour or |T texture codes)
    local f = {}
    for k, v in text:gmatch(";(%a+)=([^;]*)") do f[k] = v end
    local n = f.n and U.Trim(f.n)
    if not n or n == "" or #n > 48 then return nil end
    local l = tonumber(f.l)
    return { n = n, z = U.Str(f.z and U.Trim(f.z)), c = f.c and f.c:match("^%u+$") or nil,
        l = l and l == math.floor(l) and l > 0 and l <= 200 and l or nil, g = U.Str(f.g and U.Trim(f.g)) }
end

-- is a player wanted for this told to the guild when seen? A bounty or kill on sight
-- by name: yes. A whole guild on kill on sight: no (its every member, too many),
-- nor my own watch list (mine alone), nor a call for help's attackers.
function Sightings.Told(want) return want ~= nil and (want.k == "b" or want.k == "k") end

-- I see a marked or wanted player (Track): tell the guild and group, now and then
function Sightings:Saw(key, rec, now)
    now = now or GetTime()
    if not key or not rec or not rec.name then return end
    if U.True(U.Call(_G.IsInInstance)) then return end -- (world PvP only)
    if sentAt[key] and now - sentAt[key] < SEND_GAP then return end
    sentAt[key] = now
    local text = Sightings.Encode({ n = rec.name, z = ns.Track.Zone(), c = U.Str(rec.class),
        l = U.Num(rec.level) and rec.level > 0 and rec.level or nil, g = U.Str(rec.guild) })
    if inGuild() then ns.Social.Queue("GUILD", nil, text) end
    if inGroup() then ns.Social.Queue(inRaid() and "RAID" or "PARTY", nil, text) end
end

-- why this player matters to me: "marked", "bounty", "kill on sight", "watch", or nil
local function why(key, guild)
    local e = Data:Get(key)
    if e and Data:IsMarked(key) then return "marked" end
    local w = ns.Bounty:Wanted(key, guild)
    if w then return ({ b = "bounty", k = "kill on sight", g = "guild kill on sight", w = "watched" })[w.k] end
    if ns.Help and ns.Help.Wanted(key) then return "help" end
    return nil
end
Sightings.Why = why

-- "Grim Halloway (bounty) seen by Xeph at Tarren Mill, Hillsbrad Foothills."
function Sightings.Line(s, reason)
    return ("|cffff4040%s|r%s seen by %s at %s."):format(s.n, reason and (" (" .. reason .. ")") or "", s.by, s.z or "an unknown place")
end

-- CHAT_MSG_ADDON
function Sightings:OnMessage(prefix, text, channel, sender)
    if U.Str(prefix) ~= PREFIX then return end
    channel = U.Str(channel)
    if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" then return end
    local s = Sightings.Decode(U.Str(text))
    sender = ns.Social.Short(sender)
    if not s or not sender or ns.Social.IsMe(U.Key(sender)) then return end
    local key = U.Key(s.n)
    local reason = why(key, s.g)
    if not reason then return end -- nobody I'm after
    s.by, s.t = sender, time()
    -- kept for the views when I'm after them by name (a whole guild's members are not listed anywhere)
    if reason ~= "guild kill on sight" then
        Sightings.Prune(s.t)
        all()[key] = { n = s.n, z = s.z, by = s.by, t = s.t, c = s.c, l = s.l }
    end
    -- in my own sight already: no news
    local rec = ns.Track.recent and ns.Track.recent[key]
    if rec and rec.t and GetTime() - rec.t < NEAR then return end
    local gt = GetTime()
    if saidAt[key] and gt - saidAt[key] < SAY_GAP then return end
    saidAt[key] = gt
    if Data:Settings().sightings ~= false then ns.Print(Sightings.Line(s, reason)) end
    if ns.UI then ns.UI:Refresh() end
end

-- forget sightings older than KEEP (now and then: at most once an hour)
local prunedAt = -math.huge
function Sightings.Prune(now)
    now = now or time()
    if now - prunedAt < 3600 then return end
    prunedAt = now
    for key, s in pairs(all()) do
        if type(s) ~= "table" or not s.t or now - s.t > KEEP then all()[key] = nil end
    end
end

-- where the guild last saw them: { n, z, by, t } (forgetting old ones), or nil
function Sightings.Last(name, now)
    local key = U.Key(name)
    local s = key and all()[key]
    if not s then return nil end
    if (now or time()) - s.t > KEEP then all()[key] = nil return nil end
    return s
end

-- when and where they were last seen, mine or the guild's, whichever is newer:
-- time, "Tarren Mill (Xeph)", and the place alone ("Tarren Mill"). mineT, mineZ: my own last sighting
function Sightings.Newest(name, mineT, mineZ, now)
    local s = Sightings.Last(name, now)
    if s and (not mineT or s.t > mineT) then return s.t, (sub(s.z) or "?") .. " (" .. s.by .. ")", sub(s.z) end
    return mineT, mineZ, sub(mineZ)
end
