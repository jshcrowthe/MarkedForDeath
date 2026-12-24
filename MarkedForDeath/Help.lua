-- Marked for Death - Help.lua
-- Call for help: when an enemy player kills me in world PvP, a small prompt
-- offers to tell my guild and group who did it and where (and says so when the
-- same player keeps killing me: camping). /mfd sos, or its key, calls at any
-- time. Guild and group members who run the addon get the call: a popup when
-- they are in the same zone, a line in chat otherwise. "On my way" tells the
-- caller, puts a waypoint on the map where the game allows, and makes the
-- attackers count as marked for a while (the alert and the target button
-- find them, titled HELP).
--
-- Over the wire (prefix "MFD"), on the guild channel and the group's:
--   H1;a=sos;id=..;z=Sub, Zone[;m=map;x=permille;y=permille];k=enemies[;n=Name,Name;c=CLASS,CLASS;l=60,58]
--   H1;a=omw;id=..   I'm on my way (to the caller of that id)
local _, ns = ...
local U, Data = ns.U, ns.Data

local Help = {}
ns.Help = Help

local PREFIX = "MFD"
local THREAT = 30         -- seconds since an enemy player had me targeted: still on me
local DEATH_WINDOW = 120  -- seconds after a death its killers are still the ones to call help on
local CAMP_DEATHS, CAMP_WINDOW = 3, 300 -- this many deaths to one player in this long: camping
local PROMPT_FOR = 60     -- seconds the prompt stays up
local CALL_GAP = 20       -- seconds between two calls of mine
local HUNT_FOR = 600      -- seconds the attackers stay marked for those on their way
local POPUP_FOR = 90      -- seconds a call's popup stays up
local HEARD_GAP = 20      -- seconds before another call from the same player is heard
local MAX_NAMES = 3
local TAG = "|cffff4040HELP|r "

Help.calls = {}  -- id -> { id, by, z, m, x, y, k, names = { { name, class, level } }, t = time(), coming = { key = name } }
local mine       -- my last call
local calledAt = -math.huge
local hunting = {} -- key -> { name, by, z, t, until }: attackers I'm on my way to
local heardFrom = {} -- sender key -> time() of their last call heard
local prompt, popup

local function me() return ns.Social.MyName() or "Me" end
local function inGuild() return U.True(U.Call(_G.IsInGuild)) or U.Str(U.Call(_G.GetGuildInfo, "player")) ~= nil end
local function inRaid() return U.True(U.Call(_G.IsInRaid)) end
local function inGroup() return inRaid() or U.True(U.Call(_G.IsInGroup)) end
local function inBattleground() return ns.Match and ns.Match.InBattleground() end
local function mainZone(z) return type(z) == "string" and (z:match(", ([^,]+)$") or z) or nil end
local function sub(z) return type(z) == "string" and (z:match("^([^,]+),") or z) or nil end

-------------------------------------------------------------------------------
-- Where I am, and who is on me
-------------------------------------------------------------------------------
-- the map and my place on it, when the game tells: map id, x, y (0 to 1)
function Help.Position()
    local maps = _G.C_Map
    if type(maps) ~= "table" then return nil end
    local m = U.Num(U.Call(maps.GetBestMapForUnit, "player"))
    local pos = m and U.Call(maps.GetPlayerMapPosition, m, "player")
    if type(pos) ~= "table" then return m end
    local x, y = U.Call(pos.GetXY, pos)
    x, y = U.Num(x), U.Num(y)
    if not (x and y) or (x == 0 and y == 0) then return m end
    return m, x, y
end

-- the enemy players to call help on: who killed me just now, else who has had
-- me targeted lately, else my enemy target. { { name, class, level } }, and
-- how many enemies there are in all
function Help.Threats(now)
    now = now or time()
    local out, have = {}, {}
    local function add(name, class, level)
        local key = U.Key(name)
        if not key or have[key] then return end
        have[key] = true
        out[#out + 1] = { name = name, class = class, level = level }
    end
    local h = Data.db and Data.db.history or {}
    local died = false
    for i = #h, 1, -1 do
        local ev = h[i]
        if now - ev.t > DEATH_WINDOW then break end
        if ev.k == "d" and ev.n ~= "(unknown)" and (ev.w or "w") == "w" then add(ev.n, ev.c, ev.l); died = true end
    end
    local gt = GetTime()
    local list = {}
    for _, rec in pairs(ns.Track.recent or {}) do
        if rec.name and rec.targetedMe and gt - rec.targetedMe <= THREAT then list[#list + 1] = rec end
    end
    table.sort(list, function(a, b) return a.targetedMe > b.targetedMe end)
    for _, rec in ipairs(list) do add(rec.name, rec.class, rec.level) end
    if #out == 0 and ns.Track:IsEnemyPlayer("target") then
        local info = ns.Track:Describe("target")
        if info then add(info.name, info.class, info.level) end
    end
    -- (the size of the fight is known for the one I just died in)
    local foes = math.max(#out, died and U.Num(Data.foes) or 0)
    return out, foes
end

-- the same player killed me this many times lately: camping. Returns their name and count, or nil
function Help.Camper(now)
    now = now or time()
    local count, names = {}, {}
    local h = Data.db and Data.db.history or {}
    for i = #h, 1, -1 do
        local ev = h[i]
        if now - ev.t > CAMP_WINDOW then break end
        local key = ev.k == "d" and (ev.w or "w") == "w" and ev.n ~= "(unknown)" and U.Key(ev.n)
        if key then
            count[key] = (count[key] or 0) + 1
            names[key] = names[key] or ev.n
        end
    end
    local best, n = nil, 0
    for key, c in pairs(count) do
        if c > n or (c == n and best and key < best) then best, n = key, c end
    end
    if best and n >= CAMP_DEATHS then return names[best], n end
    return nil
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
local function clean(s) return (tostring(s or ""):gsub("[;=,|]", "")) end

function Help.Encode(c)
    if c.a == "omw" then return "H1;a=omw;id=" .. c.id end
    -- (the zone keeps its comma: "Southshore, Hillsbrad Foothills")
    local parts = { "H1;a=sos;id=" .. c.id, "z=" .. (tostring(c.z or ""):gsub("[;=|]", "")), "k=" .. (c.k or #c.names) }
    if c.m then parts[#parts + 1] = "m=" .. c.m end
    if c.x and c.y then
        parts[#parts + 1] = ("x=%d;y=%d"):format(math.floor(c.x * 1000 + 0.5), math.floor(c.y * 1000 + 0.5))
    end
    if #c.names > 0 then
        local n, cl, l = {}, {}, {}
        for i, e in ipairs(c.names) do
            if i > MAX_NAMES then break end
            n[i], cl[i], l[i] = clean(e.name), clean(e.class), tostring(U.Num(e.level) or "")
        end
        parts[#parts + 1] = "n=" .. table.concat(n, ",")
        parts[#parts + 1] = "c=" .. table.concat(cl, ",")
        parts[#parts + 1] = "l=" .. table.concat(l, ",")
    end
    return table.concat(parts, ";")
end

local function split(s)
    local out = {}
    if not s then return out end
    for part in (s .. ","):gmatch("([^,]*),") do out[#out + 1] = part end
    return out
end
local function int(v)
    v = tonumber(v)
    return v and v == math.floor(v) and v or nil
end

function Help.Decode(text)
    if type(text) ~= "string" or text:sub(1, 3) ~= "H1;" then return nil end
    local f = {}
    for k, v in text:gmatch(";(%a+)=([^;]*)") do f[k] = v end
    if not f.id or f.id == "" or #f.id > 64 then return nil end
    if f.a == "omw" then return { a = "omw", id = f.id } end
    if f.a ~= "sos" then return nil end
    -- (nothing of the game's |c colour or |T texture codes from another player's text)
    if text:find("|", 1, true) then return nil end
    local c = { a = "sos", id = f.id, z = U.Str(f.z and U.Trim(f.z)), k = math.max(0, math.min(int(f.k) or 0, 40)), names = {} }
    c.m = int(f.m)
    local x, y = int(f.x), int(f.y)
    if x and y and x >= 0 and x <= 1000 and y >= 0 and y <= 1000 then c.x, c.y = x / 1000, y / 1000 end
    local n, cl, l = split(f.n), split(f.c), split(f.l)
    for i, name in ipairs(n) do
        if i > MAX_NAMES then break end
        name = U.Trim(name)
        if name ~= "" and #name <= 48 then
            c.names[#c.names + 1] = { name = name, class = U.Str(cl[i]) and cl[i]:match("^%u+$") or nil, level = int(l[i]) }
        end
    end
    c.k = math.max(c.k, #c.names)
    return c
end

-- to the guild and to my group (not a battleground's)
local function send(text)
    local any = false
    if inGuild() then ns.Social.Queue("GUILD", nil, text, true); any = true end
    if inGroup() and not inBattleground() then ns.Social.Queue(inRaid() and "RAID" or "PARTY", nil, text, true); any = true end
    return any
end

-------------------------------------------------------------------------------
-- Words
-------------------------------------------------------------------------------
-- "Grim Halloway (60 Warrior)"
local function who(e)
    local bits = {}
    if e.level then bits[#bits + 1] = tostring(e.level) end
    if e.class then bits[#bits + 1] = e.class:sub(1, 1) .. e.class:sub(2):lower() end
    return e.name .. (#bits > 0 and (" (" .. table.concat(bits, " ") .. ")") or "")
end

-- "Grim Halloway (60 Warrior) + 2", or nil when nobody is known
function Help.Attackers(c)
    if #c.names == 0 then return nil end
    local more = math.max(0, (c.k or #c.names) - 1)
    return who(c.names[1]) .. (more > 0 and (" + " .. more) or "")
end

-- "Southshore, Hillsbrad Foothills (45, 60)"
function Help.Where(c)
    local z = c.z or "an unknown place"
    if c.x and c.y then z = z .. (" (%d, %d)"):format(math.floor(c.x * 100 + 0.5), math.floor(c.y * 100 + 0.5)) end
    return z
end

-- "Dara needs help at Southshore, Hillsbrad Foothills (45, 60): Grim Halloway (60 Warrior) + 2."
function Help.Line(c)
    local a = Help.Attackers(c)
    return ("%s needs help at %s%s"):format(c.by, Help.Where(c), a and (": " .. a .. ".") or ".")
end

-------------------------------------------------------------------------------
-- Calling
-------------------------------------------------------------------------------
-- Calls for help now. Returns the call, or nil and why not. at: where (the prompt
-- keeps where I died: a ghost on the way back calls to there, not the graveyard)
function Help:Call(now, at)
    now = now or time()
    if inBattleground() then return nil, "Not in a battleground: your team is already there." end
    if U.True(U.Call(_G.IsInInstance)) then return nil, "Calls for help are for the open world." end
    if GetTime() - calledAt < CALL_GAP then return nil, "You called for help a moment ago." end
    local names, foes = Help.Threats(now)
    local m, x, y = Help.Position()
    local z = ns.Track.Zone()
    if at then m, x, y, z = at.m, at.x, at.y, at.z end
    local c = { id = ("%d-%s"):format(now, me()), by = me(), z = z, m = m, x = x, y = y, k = foes,
        names = names, t = now, coming = {} }
    -- (an addon message holds 255 characters: fewer names if they don't fit)
    local text = Help.Encode(c)
    while #text > 255 and #c.names > 0 do
        table.remove(c.names)
        text = Help.Encode(c)
    end
    if not send(text) then return nil, "You're not in a guild or group to call." end
    calledAt, mine = GetTime(), c
    if prompt then prompt:Hide() end
    local a = Help.Attackers(c)
    ns.Print(TAG .. ("You called for help at %s%s."):format(Help.Where(c), a and (" on " .. a) or ""))
    return c
end

-- the call I made last, while it is fresh (for the prompt's count)
function Help.Mine(now)
    if mine and (now or time()) - mine.t < HUNT_FOR then return mine end
    return nil
end

-------------------------------------------------------------------------------
-- The prompt after a death: call for help?
-------------------------------------------------------------------------------
local W
local function redButton(parent, text, w, h)
    local b = W.button(parent, text, w, h)
    b.bg:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], 0.85)
    b.label:SetTextColor(1, 1, 1)
    b.hover = function(on) b.bg:SetColorTexture(W.ACCENT[1], W.ACCENT[2], W.ACCENT[3], on and 1 or 0.85) end
    return b
end

ns.Move.Spot("helpPromptPos", { "TOP", "TOP", 0, -270 }) -- (under the alert banner)
ns.Move.Spot("helpPopupPos", { "TOP", "TOP", 0, -110 })

-- a popup: drag it to move it (it stays there); "Don't show again" at its foot
local function panel(name, w, h, posKey, never)
    W = W or ns.W
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h + 14)
    ns.Move.Place(f, posKey)
    ns.Move.Drag(f, posKey)
    f:SetFrameStrata("DIALOG")
    if UISpecialFrames then table.insert(UISpecialFrames, name) end -- Escape closes it
    local bg = W.fill(f, "BACKGROUND", { 0.06, 0.06, 0.07 }, 0.96)
    bg:SetAllPoints()
    W.outline(f, { 1, 1, 1 }, 0.14)
    local edge = W.fill(f, "BORDER", { 1, 0.25, 0.25 })
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("TOPRIGHT")
    edge:SetHeight(3)
    f.title = W.label(f, "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -12)
    f.title:SetJustifyH("CENTER")
    f.text = W.label(f, "GameFontHighlightSmall")
    f.text:SetPoint("TOP", 0, -36)
    f.text:SetJustifyH("CENTER")
    f.text:SetWidth(w - 24)
    f.yes = redButton(f, "", 130, 26)
    f.yes:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -3, 24)
    f.no = W.button(f, "", 110, 26)
    f.no:SetPoint("BOTTOMLEFT", f, "BOTTOM", 3, 24)
    f.no:SetScript("OnClick", function() f:Hide() end)
    f.never = W.dontShow(f, function() never(); f:Hide() end)
    f.never:SetPoint("BOTTOM", 0, 6)
    return f
end

-- after a world PvP death to players (Track): offer to call for help
function Help:Died(now)
    now = now or time()
    if inBattleground() or U.True(U.Call(_G.IsInInstance)) then return end
    if not (inGuild() or inGroup()) then return end
    local names, foes = Help.Threats(now)
    local camper, n = Help.Camper(now)
    if Data:Settings().helpPrompt == false then -- (turned off: a line in chat when camped, no more)
        if camper then ns.Print(TAG .. ("%s has killed you %d times in %d minutes. /mfd sos calls for help."):format(camper, n, CAMP_WINDOW / 60)) end
        return
    end
    if not prompt then
        prompt = panel("MarkedForDeathHelpPrompt", 360, 110, "helpPromptPos", function()
            Data:Settings().helpPrompt = false
            ns.Print(TAG .. "No more prompts to call for help after a death. /mfd sos still calls; Settings > Call for help prompt brings them back.")
            if ns.Settings then ns.Settings:Refresh() end
        end)
        prompt.yes.label:SetText("Call for help")
        prompt.yes:SetScript("OnClick", function()
            local _, why = Help:Call(nil, prompt.at)
            if why then ns.Print(TAG .. why) end
            prompt:Hide()
        end)
        prompt.no.label:SetText("Not now")
    end
    local c = { names = names, k = foes }
    local a = Help.Attackers(c)
    local m, x, y = Help.Position()
    prompt.at = { m = m, x = x, y = y, z = ns.Track.Zone() } -- (where I died: the call goes there)
    if camper then
        prompt.title:SetText("|cffff4040YOU'RE BEING CAMPED|r")
        prompt.text:SetText(("%s has killed you %d times in %d minutes.\nCall your guild and group for help?"):format(camper, n, CAMP_WINDOW / 60))
    else
        prompt.title:SetText("|cffff4040CALL FOR HELP?|r")
        prompt.text:SetText((a and ("Killed by " .. a .. ".\n") or "") .. "Tell your guild and group where you are and who did it.")
    end
    prompt.until_ = GetTime() + PROMPT_FOR
    prompt:Show()
    if camper then ns.Print(TAG .. ("%s has killed you %d times in %d minutes. /mfd sos calls for help."):format(camper, n, CAMP_WINDOW / 60)) end
end

function Help.PromptFrame() return prompt end -- (for the tests)

-------------------------------------------------------------------------------
-- Being called
-------------------------------------------------------------------------------
-- the attackers of the calls I answered count as marked for a while: a
-- Bounty-like entry for the alert ({ k = "h" }), or nil
function Help.Wanted(key, now)
    local h = key and hunting[key]
    if not h then return nil end
    if (now or time()) > h["until"] then hunting[key] = nil return nil end
    return h
end

-- their names, for the target button's scan
function Help.Names(now)
    local out = {}
    now = now or time()
    for key, h in pairs(hunting) do
        if now <= h["until"] then out[#out + 1] = h.n else hunting[key] = nil end
    end
    table.sort(out)
    return out
end

function Help.Describe(h)
    return ("Help called by %s at %s  -  %s ago"):format(h.by, sub(h.z) or "?", U.Ago(h.t))
end

-- answer a call: on my way
function Help:Answer(c, now)
    now = now or time()
    if not c then return nil end
    send(Help.Encode({ a = "omw", id = c.id }))
    for _, e in ipairs(c.names) do
        local key = U.Key(e.name)
        if key then hunting[key] = { k = "h", n = e.name, by = c.by, z = c.z, t = c.t, ["until"] = now + HUNT_FOR } end
    end
    -- a waypoint, where the game lets an addon set one
    local maps = _G.C_Map
    if c.m and c.x and c.y then
        local tomtom = _G.TomTom
        if type(tomtom) == "table" and type(tomtom.AddWaypoint) == "function" then
            U.Call(tomtom.AddWaypoint, tomtom, c.m, c.x, c.y, { title = c.by .. " needs help", from = "Marked for Death" })
        elseif type(maps) == "table" and type(maps.SetUserWaypoint) == "function" and _G.UiMapPoint then
            local can = type(maps.CanSetUserWaypointOnMap) ~= "function" or U.True(U.Call(maps.CanSetUserWaypointOnMap, c.m))
            local point = can and U.Call(_G.UiMapPoint.CreateFromCoordinates, c.m, c.x, c.y)
            if point then
                U.Call(maps.SetUserWaypoint, point)
                local st = _G.C_SuperTrack -- (and followed, where the game has that)
                if type(st) == "table" and type(st.SetSuperTrackedUserWaypoint) == "function" then U.Call(st.SetSuperTrackedUserWaypoint, true) end
            end
        end
    end
    ns.Print(TAG .. ("On your way to %s at %s.%s"):format(c.by, Help.Where(c),
        #c.names > 0 and " Their attackers count as marked for 10 minutes." or ""))
    if ns.Alert then ns.Alert:Refresh() end
    return c
end

local function showPopup(c)
    if not popup then
        popup = panel("MarkedForDeathHelpPopup", 380, 112, "helpPopupPos", function()
            Data:Settings().helpCalls = false
            ns.Print(TAG .. "Calls for help won't pop up anymore: a line in chat instead. Settings > Calls for help brings the popup back.")
            if ns.Settings then ns.Settings:Refresh() end
        end)
        popup.yes.label:SetText("On my way")
        popup.yes:SetScript("OnClick", function()
            Help:Answer(popup.c)
            popup:Hide()
        end)
        popup.no.label:SetText("Can't")
    end
    popup.c = c
    popup.title:SetText("|cffff4040" .. c.by:upper() .. " NEEDS HELP|r")
    local a = Help.Attackers(c)
    popup.text:SetText(("At %s.%s"):format(Help.Where(c), a and ("\nOn them: " .. a .. ".") or ""))
    popup.until_ = GetTime() + POPUP_FOR
    popup:Show()
    if Data:Settings().sound then U.Call(_G.PlaySound, 8959, "Master") end -- the raid warning
end

function Help.PopupFrame() return popup end -- (for the tests)

-- may a call pop up? (the setting, and not inside an instance or a battleground)
local function popupsAllowed()
    if Data:Settings().helpCalls == false then return false end
    return not U.True(U.Call(_G.IsInInstance)) and not inBattleground()
end

-- CHAT_MSG_ADDON
function Help:OnMessage(prefix, text, channel, sender)
    if U.Str(prefix) ~= PREFIX then return end
    channel = U.Str(channel)
    if channel ~= "GUILD" and channel ~= "PARTY" and channel ~= "RAID" then return end
    local c = Help.Decode(U.Str(text))
    sender = ns.Social.Short(sender)
    if not c or not sender or ns.Social.IsMe(U.Key(sender)) then return end
    if c.a == "omw" then
        if mine and mine.id == c.id and not mine.coming[U.Key(sender)] then
            mine.coming[U.Key(sender)] = sender
            local n = 0
            for _ in pairs(mine.coming) do n = n + 1 end
            ns.Print(TAG .. ("%s is on the way (%d coming)."):format(sender, n))
            if Data:Settings().sound then U.Call(_G.PlaySound, 3081, "Master") end -- the whisper sound
        end
        return
    end
    if Help.calls[c.id] then return end -- (heard on the guild and the group both)
    local now = time()
    local from = U.Key(sender)
    if heardFrom[from] and now - heardFrom[from] < HEARD_GAP then return end -- (one call a while from each)
    heardFrom[from] = now
    for id, old in pairs(Help.calls) do if now - old.t > HUNT_FOR then Help.calls[id] = nil end end
    c.by, c.t = sender, now
    Help.calls[c.id] = c
    local here = mainZone(ns.Track.Zone())
    local near = here and c.z and mainZone(c.z) == here
    ns.Print(TAG .. Help.Line(c) .. " /mfd sos answer: on your way.")
    Help.last = c
    if near and popupsAllowed() then showPopup(c) end
end

-- the ticker: prompts and popups go after a while
function Help:Pump()
    local gt = GetTime()
    if prompt and prompt:IsShown() and gt > (prompt.until_ or 0) then prompt:Hide() end
    if popup and popup:IsShown() and gt > (popup.until_ or 0) then popup:Hide() end
end

-- /mfd sos: call for help; /mfd sos answer: on my way to the last call
function Help:Command(arg)
    arg = U.Trim(arg or ""):lower()
    if arg == "answer" or arg == "go" or arg == "omw" then
        local c = Help.last
        if not c or time() - c.t > HUNT_FOR then ns.Print(TAG .. "Nobody has called for help lately.") return end
        Help:Answer(c)
    elseif arg == "show" or arg == "last" then
        local c = Help.last
        if not c or time() - c.t > HUNT_FOR then ns.Print(TAG .. "Nobody has called for help lately.") return end
        showPopup(c)
    elseif arg == "help" then
        print("  /mfd sos - call your guild and group for help: where you are and who is on you")
        print("  /mfd sos show - the last call for help again; /mfd sos answer - on my way to it")
    else
        local _, why = self:Call()
        if why then ns.Print(TAG .. why) end
    end
end
