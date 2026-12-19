-- Marked for Death - Brag.lua
-- The words for a world PvP kill announcement: a headline, a line about the
-- victim, the score, and which announcer voice line goes with it. Pure text;
-- Alert shows and plays it.
local _, ns = ...

local Brag = {}
ns.Brag = Brag

-- headline by how many times I have killed this player
local COUNT = {
    [1] = "FIRST BLOOD", [2] = "DOUBLE TAP", [3] = "HAT TRICK", [5] = "HIGH FIVE", [10] = "DOUBLE DIGITS",
    [25] = "FREQUENT FLYER", [50] = "HALF A HUNDRED", [100] = "CENTURION",
}
-- headline by kills in a row without dying
local STREAK = { [3] = "KILLING SPREE", [5] = "RAMPAGE", [7] = "UNSTOPPABLE", [10] = "LEGENDARY" }

-- one is picked at random; %s is the victim. { fewest kills it applies from, lines }
local LINES = {
    { 1, {
        "%s has been introduced to the graveyard.",
        "%s did not see that coming.",
        "%s, welcome to the list.",
        "%s will remember this one.",
    } },
    { 2, {
        "%s is back at the spirit healer. Again.",
        "%s keeps coming back for more.",
        "Somebody tell %s it is not working.",
        "%s knows the way back from the graveyard by now.",
    } },
    { 5, {
        "%s should really consider another zone.",
        "%s is on first-name terms with the spirit healer.",
        "%s has now donated a full hand of kills.",
        "At this point %s is just being generous.",
    } },
    { 10, {
        "%s is basically a daily quest now.",
        "%s has a favourite spot in the graveyard.",
        "%s: farmed.",
        "Someone check on %s.",
    } },
}
local REVENGE = {
    "%s had that coming.",
    "%s started it.",
    "Debt repaid, %s.",
    "%s is not so tough after all.",
}

-- headline by kills in quick succession (Track's multi kill window)
local MULTI = { [2] = "DOUBLE KILL", [3] = "TRIPLE KILL", [4] = "QUAD KILL", [5] = "PENTA KILL" }
local MULTI_MAX = "MASSACRE" -- six or more

-- The announcer's voice line for a headline: a file Sounds/<key>.ogg or .mp3 in
-- the addon folder (see Alert). Headlines not listed here have none.
local VOICE = {
    ["FIRST BLOOD"] = "first_blood",
    ["DOUBLE KILL"] = "double_kill", ["TRIPLE KILL"] = "triple_kill", ["QUAD KILL"] = "quad_kill",
    ["PENTA KILL"] = "penta_kill", ["MASSACRE"] = "massacre",
    ["KILLING SPREE"] = "killing_spree", ["RAMPAGE"] = "rampage", ["UNSTOPPABLE"] = "unstoppable",
    ["LEGENDARY"] = "legendary",
    ["REVENGE"] = "revenge", ["SCORE SETTLED"] = "score_settled", ["TABLES TURNED"] = "tables_turned",
}
Brag.VOICES = {}
for _, key in pairs(VOICE) do Brag.VOICES[#Brag.VOICES + 1] = key end
Brag.VOICES[#Brag.VOICES + 1] = "purge_over" -- the end of The Purge (Purge.lua)
table.sort(Brag.VOICES)

-- e: the victim's entry AFTER the kill was recorded. ctx:
--   streak  kills in a row without dying        multi  kills in quick succession
--   total   lifetime kills: honorable kills plus crimes
--   crime   this kill was a crime (of a player too low to give honor)
--   honorable, crimes   how many of each, for which one this kill added to
--   pick    pick(n) -> 1..n (math.random by default)
--   allies, foes  the size of the fight (my side with me, theirs)
-- Returns headline, line, score, big (worth a fanfare), and the voice line's
-- key or nil. The hottest thing wins the headline: a multi kill, then a kill
-- streak milestone, then settling a score, then the count against this player.
function Brag.Compose(e, ctx)
    ctx = ctx or {}
    local pick = ctx.pick or math.random
    local streak, multi = ctx.streak or 1, ctx.multi or 1
    local kills, deaths = e.kills, e.deaths
    local headline, big, pool

    if multi >= 2 then
        headline, big = MULTI[multi] or MULTI_MAX, true
    elseif STREAK[streak] then
        headline, big = STREAK[streak], true
    elseif deaths > 0 and kills == 1 then
        headline, big, pool = "REVENGE", true, REVENGE
    elseif deaths > 0 and kills == deaths then
        headline, big, pool = "SCORE SETTLED", true, REVENGE
    elseif deaths > 0 and kills == deaths + 1 then
        headline, big = "TABLES TURNED", true
    elseif COUNT[kills] then
        headline, big = COUNT[kills], kills >= 3
    else
        headline = "KILL #" .. kills
    end

    if not pool then
        for _, tier in ipairs(LINES) do
            if kills >= tier[1] then pool = tier[2] end
        end
    end
    local line = pool[pick(#pool)]:format(e.name)

    local parts = { ("You %d - %d %s"):format(kills, deaths, e.name) }
    if ctx.foes and ctx.allies and ctx.foes > ctx.allies then
        parts[#parts + 1] = "outnumbered " .. ctx.allies .. "v" .. ctx.foes
    end
    if ctx.buddies and #ctx.buddies > 0 then
        local names = {}
        for i, m in ipairs(ctx.buddies) do
            if i > 3 then names[#names + 1] = "+" .. (#ctx.buddies - 3) break end
            names[#names + 1] = m.n
        end
        parts[#parts + 1] = "with " .. table.concat(names, ", ")
    end
    if streak > 1 then parts[#parts + 1] = streak .. " kills in a row" end
    if ctx.total then
        local which = ""
        if ctx.crime and ctx.crimes then
            which = " (crime #" .. ctx.crimes .. ")"
        elseif not ctx.crime and ctx.honorable then
            which = " (honorable #" .. ctx.honorable .. ")"
        end
        parts[#parts + 1] = "lifetime kill #" .. ctx.total .. which
    end
    local voice = VOICE[headline]
    return headline, line, table.concat(parts, "  \194\183  "), big or false, voice -- a middle dot between
end
