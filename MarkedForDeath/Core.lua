-- Marked for Death - Core.lua
-- Start up, game events, /mfd.
local ADDON, ns = ...
local U, Data, Track, Alert, UI, Verify = ns.U, ns.Data, ns.Track, ns.Alert, ns.UI, ns.Verify

_G.BINDING_HEADER_MARKEDFORDEATH = "Marked for Death"
_G["BINDING_NAME_CLICK MarkedForDeathTargetButton:LeftButton"] = "Target marked player / scan for one"
_G["BINDING_NAME_CLICK MarkedForDeathHuntButton:LeftButton"] = "Pest Control / Guild War: target them"
_G.BINDING_NAME_MARKEDFORDEATH_KOS = "Kill on Sight on / off"
_G.BINDING_NAME_MARKEDFORDEATH_SOS = "Call for help"

local frame = CreateFrame("Frame")
local handlers = {}

-- an event this client does not know throws on RegisterEvent
local function register(ev)
    if not pcall(frame.RegisterEvent, frame, ev) then ns.Debug("no such event:", ev) end
end

function handlers.ADDON_LOADED(name)
    if name ~= ADDON then return end
    frame:UnregisterEvent("ADDON_LOADED")
    Data:Init()
    ns.debug = Data:Settings().debug and true or false
end

function handlers.PLAYER_LOGIN()
    Alert:Init()
    ns.HuntTarget:Init()
    ns.Compact:Init()
    Data:Backfill(U.Num(U.Call(_G.UnitLevel, "player")))
    Data:Claim(U.Num(U.Call(_G.UnitLevel, "player")))
    frame:RegisterEvent("PLAYER_LOGOUT")
    for _, ev in ipairs({
        "PLAYER_ENTERING_WORLD", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
        "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_TARGET",
        "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_HOSTILE_DEATH", "PARTY_KILL", "CHAT_MSG_SYSTEM",
        "PLAYER_DEAD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PVP_MATCH_COMPLETE",
        "PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_SOFT_INTERACT_CHANGED",
        "CHAT_MSG_ADDON", "BN_CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE",
        "FRIENDLIST_UPDATE", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
    }) do register(ev) end
    C_Timer.NewTicker(0.3, function() Track:Tick() end)
    -- the leaderboard: say hello once the friends list and guild have loaded,
    -- then send my numbers again whenever they have changed
    ns.Social:Init()
    ns.Bounty:Init() -- players added by hand move to the watch list
    C_Timer.After(8, function()
        ns.Social:Hello()
        ns.Bounty:Hello() -- and what bounties and kill on sight are up
        ns.Purge:Hello() -- and whether The Purge is on
    end)
    C_Timer.NewTicker(30, function() ns.Social:Tick() end)
    C_Timer.NewTicker(0.25, function() ns.Social:Pump() end)
    C_Timer.NewTicker(0.5, function()
        ns.Announce:Pump()
        ns.Bounty:Pump()
        ns.Purge:Pump()
        ns.Help:Pump()
    end)
    ns.Announce:RosterChanged() -- after a /reload in a group
    -- the game's statistics are not there yet at login
    ns.Life:Read()
    C_Timer.After(10, function() ns.Life:Read() end)
end

function handlers.PLAYER_ENTERING_WORLD()
    Track:ClearPlates()
    ns.Match:Check()
end
function handlers.PVP_MATCH_COMPLETE() ns.Match:Recap() end
function handlers.NAME_PLATE_UNIT_ADDED(unit) Track:OnPlateAdded(unit) end
function handlers.NAME_PLATE_UNIT_REMOVED(unit) Track:OnPlateRemoved(unit) end
function handlers.PLAYER_TARGET_CHANGED()
    Track:Scan("target")
    Alert:TargetChanged()
end
function handlers.PLAYER_FOCUS_CHANGED() Track:Scan("focus") end
function handlers.UPDATE_MOUSEOVER_UNIT() Track:Scan("mouseover") end
function handlers.PLAYER_SOFT_ENEMY_CHANGED() Track:Scan("softenemy") end
function handlers.PLAYER_SOFT_INTERACT_CHANGED() Track:Scan("softinteract") end
function handlers.UNIT_TARGET(unit)
    unit = U.Str(unit)
    if unit and unit ~= "player" then Track:Scan(unit) end
end
function handlers.CHAT_MSG_COMBAT_HONOR_GAIN(text) Track:OnHonor(text) end
function handlers.CHAT_MSG_COMBAT_HOSTILE_DEATH(text) Track:OnHostileDeath(text) end
function handlers.PARTY_KILL(attacker, target) Track:OnPartyKill(attacker, target) end
function handlers.CHAT_MSG_SYSTEM(text) Track:OnSystemMessage(text) end
function handlers.CHAT_MSG_ADDON(...)
    ns.Social:OnMessage(...)
    ns.Announce:OnMessage(...)
    ns.Bounty:OnMessage(...)
    ns.Purge:OnMessage(...)
    ns.Help:OnMessage(...)
    ns.Sightings:OnMessage(...)
end
function handlers.GROUP_ROSTER_UPDATE()
    ns.Announce:RosterChanged()
    ns.Purge:RosterChanged()
end
handlers.PARTY_MEMBERS_CHANGED = handlers.GROUP_ROSTER_UPDATE -- older clients' names for it
handlers.RAID_ROSTER_UPDATE = handlers.GROUP_ROSTER_UPDATE
-- who counts as a friend or guild member on the leaderboard can only be told
-- once the game has loaded these: show the board again when they change
function handlers.FRIENDLIST_UPDATE() ns.Social:ListsChanged() end
handlers.PLAYER_GUILD_UPDATE = handlers.FRIENDLIST_UPDATE
handlers.GUILD_ROSTER_UPDATE = handlers.FRIENDLIST_UPDATE
function handlers.BN_CHAT_MSG_ADDON(...)
    ns.Social:OnBNMessage(...)
    ns.Bounty:OnBNMessage(...)
end
function handlers.PLAYER_LOGOUT() Data:Logout() end
function handlers.PLAYER_DEAD() Track:OnPlayerDead() end
function handlers.PLAYER_REGEN_DISABLED()
    Track:CombatStart()
    Alert:OnCombatStart()
    ns.HuntTarget:OnCombatStart()
end
function handlers.PLAYER_REGEN_ENABLED()
    ns.Move.Flush()
    -- a target button let go in combat: the drag ends now
    for _, b in ipairs({ _G.MarkedForDeathTargetButton, _G.MarkedForDeathHuntButton }) do
        if b then Alert.LetGo(b) end
    end
    Alert:Refresh()
    ns.HuntTarget:Refresh()
end

frame:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then h(...) end
end)
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")

-------------------------------------------------------------------------------
-- /mfd
-------------------------------------------------------------------------------
local TOGGLES = { kos = "Kill on Sight", sound = "Sound", flash = "Screen flash", chat = "Chat alerts", brag = "Kill announcements", debug = "Debug output" }

local function help()
    ns.Print("commands:")
    print("  /mfd - open the list")
    print("  /mfd add <name> - watch for a player: alerts you alone (no name: your target)")
    print("  /mfd kos - Kill on Sight on or off: in world PvP every enemy player you can attack counts as marked")
    print("  /mfd kosguild <guild> - put a whole enemy guild on kill on sight for your friends and guild (no name: your target's guild)")
    print("  /mfd guilds - the enemy guilds you have fought")
    print("  /mfd bounty <name> [reward] - put a bounty on a player for your friends and guild (no name: your target)")
    print("  /mfd kos <name> - put a player on kill on sight for your friends and guild")
    print("  /mfd bounties - the bounties and kill on sight that are up")
    print("  /mfd scan - what the addon can see around you right now")
    print("  /mfd sos - call your guild and group for help: where you are and who is on you (/mfd sos help: show the last call again, answer it)")
    print("  /mfd macro - make an action bar macro for the target / long range scan key")
    print("  /mfd compact - show or hide the small on-screen tracker")
    print("  /mfd meter - open or close the leaderboard bars under the tracker")
    print("  /mfd purge - open the Purge tab, or the sign-up check")
    print("  /mfd purge help - list the Purge commands")
    print("  /mfd pest - open the Pest Control tab: one race only (/mfd pest help: its commands)")
    print("  /mfd war - open the Guild War tab: one enemy guild only (/mfd war help: its commands)")
    print("  /mfd turf - open the Turf War tab: kills in one place only (/mfd turf help: its commands)")
    print("  /mfd last - open the Last Standing tab: die and you're out (/mfd last help: its commands)")
    print("  /mfd stats [world | bg] - your stats, in total or for one kind of PvP")
    print("  /mfd board - the leaderboard: you against friends and guild members who run the addon")
    print("  /mfd gamestats - which of the game's all-time kill and death statistics the addon found")
    print("  /mfd claim - count the kills and deaths recorded before characters were told apart for this character")
    print("  /mfd history [name] - every kill and death, over time")
    print("  /mfd remove <name> - take a player off the lists and stop watching them (the history keeps their kills and deaths)")
    print("  /mfd test - show the alert and the target button")
    print("  /mfd test posts - what the addon would post in guild and party chat (sent to nobody)")
    print("  /mfd test kill [2-6] | streak [3, 5, 7, 10] | first - a kill announcement: a multi kill, a kill streak, a first kill")
    print("  /mfd test purge [two | kills | end | off] - made-up Purges from made-up players, to try The Purge alone (nothing is sent)")
    print("  /mfd test pest - the same with a made-up Pest Control (gnomes, first to 5)")
    print("  /mfd test war - the same with a made-up Guild War")
    print("  /mfd test last - the same with a made-up Last One Standing")
    print("  /mfd test turf - the same with a made-up Turf War where you are")
    print("  /mfd settings - sound, screen flash, chat lines, kill announcements")
    print("  /mfd move reset - put every part of the addon on screen back where it starts (drag or shift-drag to move one)")
    print("  /mfd sound - turn every sound the addon makes on or off")
    print("  /mfd flash | chat - turn that part of the alert on or off")
    print("  /mfd brag - turn kill announcements on or off (world PvP kills, battleground streaks)")
    print("  /mfd debug - say what the addon sees (to check detection)")
end

local function targetName()
    if not U.True(U.Call(_G.UnitIsPlayer, "target")) then return nil end
    return U.Str(U.Call(_G.GetUnitName, "target", true))
end

SLASH_MARKEDFORDEATH1 = "/mfd"
SLASH_MARKEDFORDEATH2 = "/markedfordeath"
SlashCmdList.MARKEDFORDEATH = function(msg)
    local cmd, arg = U.Trim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "" then
        UI:Toggle()
    elseif cmd == "add" or cmd == "mark" then
        local name = arg ~= "" and arg or targetName()
        if not name then ns.Print("Who? /mfd add <name>, or target a player first.") return end
        Verify:Add(name)
    elseif cmd == "remove" or cmd == "unmark" then
        local name = arg ~= "" and arg or targetName()
        local unwatched = name and ns.Bounty:Unwatch(name)
        if name and (Data:Remove(name) or unwatched) then
            Alert:Forget(U.Key(name))
            ns.Print("Removed " .. name .. ".")
        else
            ns.Print("Nobody by that name on the list.")
        end
        UI:Refresh()
    elseif cmd == "bounties" or cmd == "wanted" then
        UI:ShowBounties()
    elseif cmd == "guilds" then
        UI:ShowGuilds()
    elseif cmd == "kosguild" or cmd == "guildkos" then
        local _, why = ns.Guilds.Put(arg)
        if why then ns.Print(why) end
        ns.Alert:Refresh()
    elseif cmd == "bounty" or (cmd == "kos" and arg ~= "") then
        -- "/mfd bounty Name 50g": the name is as many words as fit a player seen or known, the rest the reward
        local name, reward = arg, nil
        if cmd == "bounty" then
            local words = {}
            for w in arg:gmatch("%S+") do words[#words + 1] = w end
            name, reward = words[1], table.concat(words, " ", 2)
            for n = #words, 2, -1 do
                local try = table.concat(words, " ", 1, n)
                if Data:Get(try) or Track:Known(try) then name, reward = try, table.concat(words, " ", n + 1) break end
            end
        end
        if not name or name == "" then name = targetName() end
        local w, why = ns.Bounty:Place(name, cmd == "kos" and "k" or "b", reward)
        if not w then ns.Print(why) return end
        ns.Print(("%s on |cffff4040%s|r for %s: sent to your friends and guild. /mfd bounties to see them all."):format(
            w.k == "b" and ("Bounty" .. (w.r and (" (" .. w.r .. ")") or "")) or "Kill on sight", w.n, ns.Bounty.Left(w)))
    elseif cmd == "macro" then
        ns.Alert:MakeMacro()
    elseif cmd == "scan" then
        ns.Print("what I can see right now:")
        for _, l in ipairs(Track:Report()) do print("  " .. l) end
        for _, l in ipairs(ns.Announce.Report()) do print("  " .. l) end
    elseif cmd == "gamestats" then
        ns.Print("the game's own statistics (Achievements, Statistics tab):")
        for _, l in ipairs(ns.Life:Report()) do print("  " .. l) end
    elseif cmd == "claim" then
        Data:Claim(nil, true)
        -- this character's kills from before the addon are worked out again
        -- against what it now has (the gap only grows, so it is reset)
        local c = ns.Life:Mine()
        if c then c.wBefore = nil end
        ns.Life:Read()
        ns.Social.rev = (ns.Social.rev or 0) + 1
        ns.Print("the kills and deaths recorded before characters were told apart now count for this character's leaderboard numbers")
        if ns.Board then ns.Board:Refresh() end
    elseif cmd == "compact" then
        ns.Compact:Toggle()
        ns.Print("Compact tracker " .. (Data:Settings().compact and "on. Drag to move, right-click to hide." or "off."))
    elseif cmd == "meter" then
        ns.Compact:SetMeter(not Data:Settings().meter)
        ns.Settings:Refresh()
        ns.Print("Leaderboard bars " .. (Data:Settings().meter and "open. Right-click the leaderboard line to change views." or "closed."))
    elseif cmd == "purge" then
        ns.Purge:Command(arg)
    elseif cmd == "pest" or cmd == "hunt" then -- (hunt: its first name)
        ns.Purge:Command(arg, "hunt")
    elseif cmd == "sos" or cmd == "911" then
        ns.Help:Command(arg)
    elseif cmd == "war" or cmd == "guildwar" then
        ns.Purge:Command(arg, "war")
    elseif cmd == "turf" or cmd == "turfwar" then
        ns.Purge:Command(arg, "turf")
    elseif cmd == "last" or cmd == "lms" or cmd == "standing" then
        ns.Purge:Command(arg, "lms")
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        UI:ShowSettings()
    elseif cmd == "move" then
        ns.Move.Command(arg)
    elseif cmd == "board" or cmd == "leaderboard" then
        UI:ShowBoard()
    elseif cmd == "history" then
        UI:ShowHistory(arg)
    elseif cmd == "stats" then
        local scope = ({ w = "w", world = "w", wpvp = "w", b = "b", bg = "b", bgs = "b", battlegrounds = "b" })[arg:lower()] or "all"
        ns.Print(({ w = "world PvP stats:", b = "battleground stats:", all = "stats, world PvP and battlegrounds together:" })[scope])
        ns.Life:Read()
        for _, l in ipairs(Data:Stats(scope)) do print("  " .. l[1] .. ": " .. tostring(l[2])) end
    elseif cmd == "test" then
        local what, n = arg:lower():match("^(%a+)%s*(%d*)$")
        local purge = arg:lower():match("^purge%s*(.*)$")
        local hunt = arg:lower():match("^pest%s*(.*)$") or arg:lower():match("^hunt%s*(.*)$")
        local war = arg:lower():match("^war%s*(.*)$")
        local last = arg:lower():match("^last%s*(.*)$")
        local turf = arg:lower():match("^turf%s*(.*)$")
        if purge then ns.Purge:Test(purge)
        elseif hunt then ns.Purge:Test(hunt == "" and "hunt" or hunt)
        elseif war then ns.Purge:Test(war == "" and "war" or war)
        elseif last then ns.Purge:Test(last == "" and "last" or last)
        elseif turf then ns.Purge:Test(turf == "" and "turf" or turf)
        elseif what == "kill" then Alert:TestKill(tonumber(n))
        elseif what == "streak" then Alert:TestKill(1, tonumber(n) or 3)
        elseif what == "first" then Alert:TestKill(1, 1, true)
        elseif what == "posts" or what == "post" then ns.Announce:Test()
        else Alert:Test() end
    elseif TOGGLES[cmd] then
        local s = Data:Settings()
        s[cmd] = not s[cmd]
        if cmd == "debug" then ns.debug = s.debug end
        if cmd == "sound" then s.killSound = s.sound end -- every sound the addon makes
        ns.Settings:Refresh()
        ns.Compact:Refresh()
        ns.Print(TOGGLES[cmd] .. (s[cmd] and " on." or " off."))
    else
        help()
    end
end

function MarkedForDeath_OnAddonCompartmentClick() UI:Toggle() end
function MarkedForDeath_ToggleKoS() SlashCmdList.MARKEDFORDEATH("kos") end -- the key binding
function MarkedForDeath_CallForHelp() SlashCmdList.MARKEDFORDEATH("sos") end -- the key binding
