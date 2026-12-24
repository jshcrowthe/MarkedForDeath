-- Marked for Death - Util.lua
-- Helpers with no game state. Lua 5.1.
local _, ns = ...

local U = {}
ns.U = U

-------------------------------------------------------------------------------
-- Secret values: WoW: Forever hides some values from addons ("secrets"). Any
-- comparison or string operation on one throws, so everything read from the game
-- goes through these before it is used.
-------------------------------------------------------------------------------
function U.IsSecret(v)
    local f = _G.issecretvalue
    if not f then return false end
    local ok, res = pcall(f, v)
    if not ok then return true end
    return res and true or false
end

-- v if it is a plain, non empty string, else nil
function U.Str(v)
    if U.IsSecret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

-- v if it is a plain number, else nil
function U.Num(v)
    if U.IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end

-- true only for a plain truthy value (old clients return 1 / nil for booleans)
function U.True(v)
    if U.IsSecret(v) then return false end
    return (v and v ~= 0) and true or false
end

local function results(ok, ...)
    if ok then return ... end
end

-- fn(...) or nothing when fn is missing or throws
function U.Call(fn, ...)
    if type(fn) ~= "function" then return end
    return results(pcall(fn, ...))
end

-------------------------------------------------------------------------------
-- Names
-------------------------------------------------------------------------------
-- "Sub zone, Zone" -> "Sub zone" / "Zone" (a zone alone is both); nil for no zone
function U.SubZone(z) return type(z) == "string" and (z:match("^([^,]+),") or z) or nil end
function U.MainZone(z) return type(z) == "string" and (z:match(", ([^,]+)$") or z) or nil end

-- Where my messages can go. Just after login IsInGuild can still say no while
-- the guild's name is known, so either counts.
function U.InGuild() return U.True(U.Call(_G.IsInGuild)) or U.Str(U.Call(_G.GetGuildInfo, "player")) ~= nil end
function U.InRaid() return U.True(U.Call(_G.IsInRaid)) end
function U.InGroup() return U.InRaid() or U.True(U.Call(_G.IsInGroup)) end

function U.Trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- the key a player is stored under
function U.Key(name)
    if type(name) ~= "string" then return nil end
    name = U.Trim(name)
    if name == "" then return nil end
    return name:lower()
end

-------------------------------------------------------------------------------
-- Game format strings ("%s dies, honorable kill Rank: %s") as Lua patterns
-------------------------------------------------------------------------------
-- Returns the pattern and, per capture, the number of the argument it holds
-- (localized formats can reorder them: "%2$s ... %1$s").
function U.FormatToPattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local out, order, i = {}, {}, 1
    while i <= #fmt do
        local a, b, idx, kind = fmt:find("^%%(%d*)%$?([sd])", i)
        if a then
            order[#order + 1] = tonumber(idx) or (#order + 1)
            out[#out + 1] = (kind == "d") and "(%d+)" or "(.-)"
            i = b + 1
        elseif fmt:sub(i, i + 1) == "%%" then
            out[#out + 1] = "%%"
            i = i + 2
        else
            out[#out + 1] = (fmt:sub(i, i):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
            i = i + 1
        end
    end
    return "^" .. table.concat(out) .. "$", order
end

-- the text that filled argument number `arg` of the format, or nil
function U.MatchArg(text, pattern, order, arg)
    local caps = { text:match(pattern) }
    if #caps == 0 then return nil end
    for i, n in ipairs(order) do
        if n == arg then return caps[i] end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------
-- "5m", "3h", "2d" since a time() stamp
function U.Ago(stamp, now)
    if type(stamp) ~= "number" or stamp <= 0 then return "-" end
    local d = (now or time()) - stamp
    if d < 60 then return "now" end
    if d < 3600 then return math.floor(d / 60) .. "m" end
    if d < 86400 then return math.floor(d / 3600) .. "h" end
    return math.floor(d / 86400) .. "d"
end

-- One macro that targets the FIRST of the named players who is in range:
--   /cleartarget
--   /targetexact A
--   /targetexact [noexists] B      (only tried while nobody is targeted yet)
--   /targetlasttarget [noexists]   (nobody there: back to who I had)
-- Names that do not fit the macro length limit are dropped from the end.
-- Returns the text, or nil when not even one name fits.
local HEAD, TAIL = "/cleartarget", "/targetlasttarget [noexists]"
-- Kill on Sight: none of the names there, then the nearest enemy player
local NEAREST = "/targetenemyplayer [noexists]"
-- also returns how many of the names went in
local function chain(names, limit, kept, nearest)
    local TAIL = nearest and (NEAREST .. "\n" .. TAIL) or TAIL
    local lines, len = { HEAD }, #HEAD + 1 + #TAIL
    for i, name in ipairs(names) do
        local line = (i == 1 and "/targetexact " or "/targetexact [noexists] ") .. name
        if len + 1 + #line > limit then break end
        lines[#lines + 1] = line
        len = len + 1 + #line
        kept[U.Key(name)] = true
    end
    if #lines == 1 then return nil, 0 end
    local n = #lines - 1
    lines[#lines + 1] = TAIL
    return table.concat(lines, "\n"), n
end

-- The target button's macros, one per press, stepped through in order:
--   near  the marked players in sight. Press i goes to near[i]; if they have
--         left, to the next one in sight, then to anyone in `rest`.
--   rest  the other players to watch for, most important first.
--   sweep true adds presses for ALL of `rest`, a macro's worth of names at a
--         time. This is the long range scan: /targetexact reaches further than
--         nameplates and needs no line of sight, so pressing the key as you
--         travel finds a marked player the nameplate scan cannot see yet.
--         Always on when nobody is near; in combat it is also how a marked
--         player who turns up mid fight gets reached.
--   nearest  true (Kill on Sight) ends every press with the nearest enemy
--         player, whoever that is: a press always finds someone if anyone is
--         there, also an enemy who turned up mid fight.
-- Returns the list of macro texts and the set of names (keys) they cover.
function U.BuildCycle(near, rest, sweep, limit, nearest)
    limit = limit or 255
    local steps, kept = {}, {}
    for i = 1, #near do
        local names = {}
        for k = 0, #near - 1 do names[#names + 1] = near[(i - 1 + k) % #near + 1] end
        for _, n in ipairs(rest) do names[#names + 1] = n end
        steps[#steps + 1] = chain(names, limit, kept, nearest)
    end
    if sweep or #near == 0 then
        local at = 1
        while at <= #rest do
            local names = {}
            for k = at, #rest do names[#names + 1] = rest[k] end
            local text, n = chain(names, limit, kept, nearest)
            if not text then break end -- a name too long for any macro
            steps[#steps + 1] = text
            at = at + n
        end
    end
    if nearest and #steps == 0 then steps[1] = table.concat({ HEAD, "/targetenemyplayer", TAIL }, "\n") end
    return steps, kept
end

-------------------------------------------------------------------------------
-- Tooltips
-------------------------------------------------------------------------------
-- Which corners to join so a tooltip for a frame centred at (x, y) on a screen
-- centred at (cx, cy) opens towards the middle of the screen: the tooltip's
-- point, the owner's point, and the gap between them.
function U.TipPoints(x, y, cx, cy)
    local v = y < cy and "BOTTOM" or "TOP"       -- low on the screen: tooltip above
    local h = x > cx and "RIGHT" or "LEFT"       -- on the right: right edges line up
    return v .. h, (v == "BOTTOM" and "TOP" or "BOTTOM") .. h, v == "BOTTOM" and 4 or -4
end

-- Starts the game tooltip for a frame that can sit anywhere on screen (the
-- movable ones), on the side where there is room for it.
function U.TipFor(owner)
    local x, y = U.Call(owner.GetCenter, owner)
    local cx, cy = U.Call(_G.UIParent.GetCenter, _G.UIParent)
    local s, us = U.Call(owner.GetEffectiveScale, owner), U.Call(_G.UIParent.GetEffectiveScale, _G.UIParent)
    if not (U.Num(x) and U.Num(y) and U.Num(cx) and U.Num(cy) and U.Num(s) and U.Num(us)) then
        GameTooltip:SetOwner(owner, "ANCHOR_TOP")
        return
    end
    local point, to, gap = U.TipPoints(x * s, y * s, cx * us, cy * us)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint(point, owner, to, 0, gap)
end

-------------------------------------------------------------------------------
-- Chat
-------------------------------------------------------------------------------
local PREFIX = "|cffe03030Marked for Death|r: "

function ns.Print(msg)
    print(PREFIX .. tostring(msg))
end

-- /mfd debug: says what the addon sees, to check detection in game
function ns.Debug(...)
    if not ns.debug then return end
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[#parts + 1] = U.IsSecret(v) and "<secret>" or tostring(v)
    end
    print("|cff888888MfD|r " .. table.concat(parts, " "))
end
