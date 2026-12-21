-- Marked for Death - HuntTarget.lua
-- The target button of Pest Control and Guild War: while I'm in one (a race
-- hunt, or a war on a guild), a button (and a key: Key Bindings > AddOns, or
-- /mfd pest macro) that targets players of that race, or members of that
-- guild, only, and never anyone else.
--
-- It is the alert's target button (Alert.TargetButton) with other names in
-- it. Addons cannot target for you, and a macro cannot ask a player's race, so
-- each press is a macro of /targetexact lines, built out of combat from the
-- players of that race the addon knows: those in sight now (one press each,
-- latest first), then the others seen lately or on record. With none in sight
-- the presses sweep through those, a macro's worth at a time: /targetexact
-- reaches further than nameplates. Unlike Kill on Sight it never falls back to
-- the nearest enemy, who may be of another race.
local _, ns = ...
local U, Data = ns.U, ns.Data

local HuntTarget = {}
ns.HuntTarget = HuntTarget

local NEAR = 8        -- seconds since last seen that still count as in sight
local MAX_REST = 40   -- names beyond those in sight (a few presses of sweeping)
local MACRO = "MfD Pest"
local btn

local function inCombat() return U.True(U.Call(_G.InCombatLockdown)) end

-- the race hunt or guild war I'm in, while it counts down or runs (the button
-- is up); also, with signedUp, one I'm signed up for that has not started yet
function HuntTarget.Hunt(now, signedUp)
    local P = ns.Purge
    local p = P and P.Mine(now)
    if not (p and P.KindInfo(p).button) then return nil end
    local ph = P.Phase(p, now)
    if ph == "countdown" or ph == "running" or (signedUp and ph == "proposed") then return p end
    return nil
end

-- every player on record this hunt is after, the latest met first: a walk of the
-- whole record, so kept until the record changes, the hunt does, or a few seconds pass
local KEEP = 5
local known, knownFor, knownRev, knownAt, knownN
local function onRecord(p)
    local now, players, n = GetTime(), Data.db and Data.db.players or {}, 0
    for _ in pairs(players) do n = n + 1 end -- (one added any way at all: looked at again)
    if known and knownFor == p and knownRev == Data.rev and knownN == n and now - knownAt < KEEP then return known end
    local P = ns.Purge
    known, knownFor, knownRev, knownAt, knownN = {}, p, Data.rev, now, n
    for _, e in pairs(players) do
        if e.name and P.IsPreyPlayer(p, e.race, e.raceFile, e.guild) then known[#known + 1] = e end
    end
    local function last(e) return math.max(e.lastSeen or 0, e.lastKill or 0, e.lastDeath or 0) end
    table.sort(known, function(a, b)
        local la, lb = last(a), last(b)
        if la ~= lb then return la > lb end
        return a.name < b.name
    end)
    return known
end

-- the names to target, for this hunt: { in sight, latest first }, { the rest:
-- seen lately (latest first), then the ones of that race on record } and the
-- record of whoever is first in sight
function HuntTarget.Names(p, now)
    now = now or GetTime()
    local P, Track = ns.Purge, ns.Track
    local near, rest, have = {}, {}, {}
    local seen = {}
    for key, rec in pairs(Track.recent) do
        if rec.name and rec.t and P.IsPreyPlayer(p, rec.race, rec.raceFile, rec.guild) then seen[#seen + 1] = rec end
    end
    table.sort(seen, function(a, b)
        if a.t ~= b.t then return a.t > b.t end
        return a.name < b.name
    end)
    local dead = {}
    for _, rec in ipairs(seen) do
        have[U.Key(rec.name)] = true
        if now - rec.t <= NEAR and not rec.dead then near[#near + 1] = rec
        elseif rec.dead and now - rec.t <= NEAR then dead[#dead + 1] = rec.name -- (last: they may be up again by then)
        else rest[#rest + 1] = rec.name end
    end
    for _, e in ipairs(onRecord(p)) do
        if not have[U.Key(e.name)] then rest[#rest + 1] = e.name end
    end
    for _, n in ipairs(dead) do rest[#rest + 1] = n end
    while #rest > MAX_REST do table.remove(rest) end
    local names = {}
    for i, rec in ipairs(near) do names[i] = rec.name end
    return names, rest, near[1]
end

local function build()
    btn = ns.Alert.TargetButton("MarkedForDeathHuntButton", "huntButtonPos", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_7")
    btn:SetScript("OnEnter", function(self)
        local p = HuntTarget.Hunt()
        if not p or self:GetAlpha() == 0 then return end
        U.TipFor(self)
        GameTooltip:AddLine(ns.Purge.Name(p))
        GameTooltip:AddLine(("Click to target %s only. Click again for the next one."):format(ns.Purge.Prey(p)), 1, 1, 1, true)
        GameTooltip:AddLine(("With none in sight it scans further out for the %s you have met."):format(ns.Purge.Prey(p)), 0.7, 0.7, 0.7, true)
        GameTooltip:AddLine(("Shift-drag to move. A key can be bound in Key Bindings, or %s macro."):format(ns.Purge.KindInfo(p).cmd), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
end

-- Brings the button up to date: its macros and whether it is shown only out of
-- combat, its text and alpha at any time. combatStart: about to be locked
function HuntTarget:Refresh(combatStart)
    if not btn then return end
    local now = GetTime()
    local p = HuntTarget.Hunt()
    local soon = combatStart and HuntTarget.Hunt(nil, true) -- (signed up: it may start mid fight)
    local names, rest, top = {}, {}, nil
    if p or soon then names, rest, top = HuntTarget.Names(p or soon, now) end
    if not inCombat() or combatStart then
        local sig = (p or soon) and table.concat({ (p or soon).id, table.concat(names, ","), table.concat(rest, ",") }, "\n") or ""
        if sig ~= btn.sig then
            local steps, kept = {}, {}
            if p or soon then steps, kept = U.BuildCycle(names, rest, true, nil, false) end
            ns.Alert.SetCycle(btn, steps)
            btn.sig, btn.covered = sig, kept
        end
        if p or soon then btn:Show() else btn:Hide() end
    end
    if p then
        local tag = "|cffff4040" .. ns.Purge.ShortName(p):upper() .. "|r  " -- (not to be taken for the alert's button)
        if top then
            local label = tag .. top.name
            if #names > 1 then label = label .. "  +" .. (#names - 1) end
            if inCombat() and not btn.covered[U.Key(top.name)] then label = label .. " (target by hand)" end
            btn.text:SetText(label)
            local c = top.class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[top.class]
            if c then btn.text:SetTextColor(c.r, c.g, c.b) else btn.text:SetTextColor(1, 0.85, 0.85) end
        else
            btn.text:SetText(tag .. (#rest > 0 and "No %s in sight: click to scan" or "No %s met yet"):format(ns.Purge.Prey(p)))
            btn.text:SetTextColor(0.75, 0.75, 0.78)
        end
    end
    btn:SetAlpha(p and 1 or 0) -- (in combat it cannot be hidden: invisible)
end

-- PLAYER_REGEN_DISABLED: combat is about to lock the button
function HuntTarget:OnCombatStart()
    if not btn then return end
    if btn.moving then ns.Alert.LetGo(btn) end
    self:Refresh(true)
end

-- /mfd pest macro, /mfd war macro
function HuntTarget:MakeMacro()
    ns.Alert.ButtonMacro(MACRO, "MarkedForDeathHuntButton", "Ability_Hunter_SniperShot",
        "During Pest Control or a Guild War, each press targets the next one of them nearby, or with none in sight scans further out.")
end

function HuntTarget.Button() return btn end -- (for the tests)

function HuntTarget:Init()
    build()
    self:Refresh()
end
