-- Marked for Death - Announce.lua
-- Telling others: kill posts in guild and party chat, and the hidden talk
-- between group members who run the addon.
--
-- Guild chat (setting guildPosts): a world PvP multi kill of 5 or more (a
-- penta kill and up), once: when the kills stop coming quickly enough to
-- chain (Track.MULTI_WINDOW after the last one), with the number it ended at.
-- Party / raid chat (setting partyPosts): a line for every world PvP kill
-- (never in battlegrounds or dungeons), to the raid when in one, else the
-- party. "auto" (the default): only while someone else in the group runs the
-- addon too; "on": always; "off": never. Only for my own
-- killing blow, so two of us in the same fight do not both post it: whoever
-- lands the blow says it. Each line waits PARTY_HOLD seconds (the "you have
-- slain" message can come after the honor one) and goes out once the blow is
-- known to be mine, PARTY_GAP apart; a line still unconfirmed when the kill's
-- messages stop (Track.KILL_DEDUPE) was somebody else's blow and is dropped.
-- Never more than one guild line per POST_GAP seconds.
--
-- Group talk: addon messages on the party / raid channel, prefix "MFD" (the
-- leaderboard's; Social ignores these). None in battlegrounds. Each carries
-- i=<a mark made up for this session>: the game sends my own messages back to
-- me, under a name that is not the one UnitName gives me (Forever: the sender
-- is "First Last", UnitName just "First"), so the mark is how I know them.
--   G1;q=1        hello: who here runs the addon? (on joining, and when the group changes)
--   G1            the answer: I do
--   G1;k=<name>   I just killed this enemy player. A groupmate who was in the
--                 fight counts it as their kill too (the honor message usually
--                 tells them; this covers the kills it does not, such as a
--                 low-level player, who gives no honor).
local _, ns = ...
local U, Data = ns.U, ns.Data

local Announce = {}
ns.Announce = Announce

local PREFIX = "MFD"
local TAG = "[Marked for Death] "
local PARTY_HOLD = 2  -- seconds a party line waits to know whose blow it was
local PARTY_GAP = 1   -- seconds between two party lines
local POST_GAP = 10   -- seconds between two guild lines
local GUILD_MULTI = 5 -- kills in quick succession worth telling the guild
local HELLO_GAP = 5   -- seconds between two hellos / two answers
local MULTI = { [3] = "TRIPLE KILL", [4] = "QUAD KILL", [5] = "PENTA KILL" }

local MARK = ("%06x"):format(math.random(0, 0xffffff))
Announce.MARK = MARK
local have = {}       -- key -> true: a groupmate who runs the addon (their full name and their first name)
local guildQueue = {} -- guild lines waiting to go, oldest first
local partyQueue = {} -- { text =, key = the victim, at = when it may go }, oldest first
local lastPost = {}   -- chat kind -> GetTime() of the last line
local helloAt, answeredAt, helloDue = nil, nil, false
local burst = nil     -- the kills chaining right now: { multi =, last = GetTime() }

local function short(name) return ns.Social.Short(name) end

-- A player's keys: the name as given, and its first word. The same player
-- can come as "First Last" (an addon message's sender) or "First" (UnitName),
-- so either one finds them.
local function keys(name)
    local key = U.Key(short(name))
    if not key then return {} end
    local first = key:match("^(%S+) ")
    return first and { key, first } or { key }
end

-- my groupmates (not me): for each, their keys by every name the game gives them
local function members()
    local raid = U.True(U.Call(_G.IsInRaid))
    local out = {}
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if U.True(U.Call(_G.UnitExists, unit)) and not U.True(U.Call(_G.UnitIsUnit, unit, "player")) then
            local ks = keys(U.Call(_G.GetUnitName, unit, true))
            for _, k in ipairs(keys(U.Call(_G.UnitName, unit))) do ks[#ks + 1] = k end
            if #ks > 0 then out[#out + 1] = ks end
        end
    end
    return out, raid
end

-- someone else in my group runs the addon
function Announce.OthersHaveAddon()
    for _, ks in ipairs((members())) do
        for _, k in ipairs(ks) do
            if have[k] then return true end
        end
    end
    return false
end

-- the chat my kills go to right now ("PARTY" or "RAID"), or nil: in a group,
-- and the setting allows it
function Announce.PartyOn()
    local how = U.True(U.Call(_G.IsInRaid)) and "RAID" or (U.True(U.Call(_G.IsInGroup)) and "PARTY") or nil
    local mode = Data:Settings().partyPosts
    if not how or mode == "off" then return nil end
    if mode == "on" or Announce.OthersHaveAddon() then return how end
    return nil
end

local function groupChannel()
    if U.True(U.Call(_G.IsInRaid)) then return "RAID" end
    if U.True(U.Call(_G.IsInGroup)) then return "PARTY" end
    return nil
end

-- text: "G1" and its fields; the mark is added
local function send(text)
    local how = groupChannel()
    if not how or ns.Match.InBattleground() then return end
    -- (in line with the rest, since the game limits them all together, but ahead of the
    -- leaderboard's: a groupmate waits for this to count the kill, for 15 seconds at most)
    ns.Social.Queue(how, nil, text .. ";i=" .. MARK, ns.Social.SOON)
end

-------------------------------------------------------------------------------
-- The lines
-------------------------------------------------------------------------------
-- my name as the others know it ("First Last" once the leaderboard has learnt it)
local function me() return ns.Social.MyName() or "I" end

-- the guild line for a multi kill that has ended at this many, or nil
function Announce.GuildLine(multi)
    if multi < GUILD_MULTI then return nil end
    if multi == 5 then return ("%s%s got a PENTA KILL"):format(TAG, me()) end
    return ("%s%s got a MASSACRE: %d kills"):format(TAG, me(), multi)
end

-- the party line for a kill: who, and the kill banner's headline (Brag)
-- e: the victim's entry after the kill
function Announce.PartyLine(e, streak, multi)
    local head = ns.Brag.Compose(e, { streak = streak, multi = multi, pick = function() return 1 end })
    local parts = {}
    if not head:find("^KILL #") then parts[#parts + 1] = head end
    if streak > 1 then parts[#parts + 1] = streak .. " in a row" end
    return TAG .. me() .. " killed " .. e.name .. (#parts > 0 and (": " .. table.concat(parts, ", ")) or "")
end

-- a line for guild chat from elsewhere (a claimed bounty), in turn with the rest
function Announce.GuildSay(text) guildQueue[#guildQueue + 1] = TAG .. text end

-- Track recorded a world PvP kill (not in an instance).
-- via: how it was seen (Track:Kill), e: the victim's entry, key: theirs.
function Announce:Kill(e, key, via, streak, multi)
    if via ~= "group" then send("G1;k=" .. e.name) end
    burst = { multi = multi, last = GetTime() }
    if Announce.PartyOn() and via ~= "group" then
        partyQueue[#partyQueue + 1] = { text = Announce.PartyLine(e, streak, multi), key = key, at = GetTime() + PARTY_HOLD }
    end
end

-- a ticker: the lines whose wait is over go out
function Announce:Pump()
    local now = GetTime()
    -- the kills have stopped chaining: a big enough one is told to the guild
    if burst and now - burst.last > ns.Track.MULTI_WINDOW then
        local line = Data:Settings().guildPosts and U.InGuild() and Announce.GuildLine(burst.multi)
        burst = nil
        if line then guildQueue[#guildQueue + 1] = line end
    end
    if helloDue and (not helloAt or now - helloAt >= HELLO_GAP) then
        helloDue, helloAt = false, now
        send("G1;q=1")
    end
    if guildQueue[1] and now - (lastPost.GUILD or -math.huge) >= POST_GAP then
        lastPost.GUILD = now
        U.Call(_G.SendChatMessage, table.remove(guildQueue, 1), "GUILD")
    end
    -- the party lines in order; mine to say only when the blow was mine
    -- the lines whose blow is known: the first goes out; the ones never confirmed go
    local i = 1
    while partyQueue[i] and now >= partyQueue[i].at do
        local p = partyQueue[i]
        if ns.Track.LastVia(p.key) == "blow" then
            if now - (lastPost.PARTY or -math.huge) < PARTY_GAP then break end
            table.remove(partyQueue, i)
            local how = Announce.PartyOn()
            if how then
                lastPost.PARTY = now
                U.Call(_G.SendChatMessage, p.text, how)
            end
        elseif now >= p.at + ns.Track.KILL_DEDUPE then
            table.remove(partyQueue, i)
        else
            i = i + 1
        end
    end
end

-------------------------------------------------------------------------------
-- Group talk
-------------------------------------------------------------------------------
-- GROUP_ROSTER_UPDATE: ask who runs the addon (once the changes settle)
function Announce:RosterChanged()
    local keep = {}
    for _, ks in ipairs((members())) do
        for _, k in ipairs(ks) do keep[k] = have[k] end
    end
    have = keep
    if groupChannel() then helloDue = true end
end

-- CHAT_MSG_ADDON
function Announce:OnMessage(prefix, text, channel, sender)
    if U.Str(prefix) ~= PREFIX then return end
    text, channel = U.Str(text), U.Str(channel)
    if not text or text:sub(1, 2) ~= "G1" then return end
    if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
    local f = {}
    for k, v in text:gmatch(";(%a+)=([^;]*)") do f[k] = v end
    if f.i == MARK then ns.Social.Learn(sender) return end -- my own, back to me: the name I go by
    local ks = keys(sender)
    if not ks[1] or ns.Social.IsMe(ks[1]) then return end
    if not have[ks[1]] then ns.Debug("group: " .. U.Str(sender) .. " runs the addon") end
    for _, k in ipairs(ks) do have[k] = true end
    if f.q == "1" then
        local now = GetTime()
        if not answeredAt or now - answeredAt >= HELLO_GAP then
            answeredAt = now
            send("G1")
        end
    end
    local victim = f.k and U.Trim(f.k)
    if victim and victim ~= "" and #victim <= 48 then ns.Track:SharedKill(victim, true) end
end

-- /mfd scan: who in my group runs the addon, and where my kills are posted
function Announce.Report()
    if not groupChannel() then return { "Group: not in a group." } end
    local yes, no = {}, {}
    local raid = U.True(U.Call(_G.IsInRaid))
    for i = 1, raid and 40 or 4 do
        local unit = (raid and "raid" or "party") .. i
        if U.True(U.Call(_G.UnitExists, unit)) and not U.True(U.Call(_G.UnitIsUnit, unit, "player")) then
            local name = short(U.Call(_G.GetUnitName, unit, true)) or "?"
            local found = false
            for _, k in ipairs(keys(name)) do found = found or have[k] end
            for _, k in ipairs(keys(U.Call(_G.UnitName, unit))) do found = found or have[k] end
            if found then yes[#yes + 1] = name else no[#no + 1] = name end
        end
    end
    local how = Announce.PartyOn()
    return {
        "Group: running the addon: " .. (#yes > 0 and table.concat(yes, ", ") or "nobody else") .. ".",
        "Not running it (or not heard from yet): " .. (#no > 0 and table.concat(no, ", ") or "nobody") .. ".",
        how and ("Your kills are posted to " .. how:lower() .. " chat.") or "Your kills are not posted to group chat (Settings: Post to group chat).",
    }
end

-- /mfd test posts: the lines, in my own chat window only
function Announce:Test()
    ns.Print("what would be posted (nothing is sent):")
    print("  party: " .. Announce.PartyLine({ name = "Test Target", kills = 1, deaths = 0 }, 1, 1))
    print("  party: " .. Announce.PartyLine({ name = "Test Target", kills = 4, deaths = 1 }, 5, 3))
    print("  guild: " .. Announce.GuildLine(5))
    print("  guild: " .. Announce.GuildLine(7))
    local s = Data:Settings()
    local party = ({ on = "always on", off = "off" })[s.partyPosts] or "on while someone else in the group runs the addon"
    print(("  Guild chat posts are %s, party / raid chat posts %s (Settings)."):format(s.guildPosts and "on" or "off", party))
end
