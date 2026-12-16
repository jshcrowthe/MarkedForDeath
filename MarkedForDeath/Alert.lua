-- Marked for Death - Alert.lua
-- What happens when a marked player shows up: a banner, a sound, a screen flash
-- and the target button.
--
-- The target button: addons cannot target for you, only a secure button you
-- click (or press a key for) can, and addon code cannot change it in combat.
-- So it carries a set of macros built out of combat (U.BuildCycle), one per
-- marked player in sight, and a secure snippet that moves to the next macro on
-- every press: with a group nearby each press targets the next of them. Each
-- macro falls through to the other players on the list, so in combat it still
-- reaches the players most likely to show up.
--
-- The button is only visible while a marked player is in sight. It cannot be
-- shown or hidden in combat either, so during a fight it is there but fully
-- transparent, and is faded in the moment a marked player turns up.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Alert = {}
ns.Alert = Alert

local NEAR_WINDOW = 5     -- seconds since last seen that still count as "nearby"
local BANNER_HOLD = 5     -- seconds the banner stays before fading
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

local near = {}           -- key -> { t = GetTime() last seen, since = first seen, name =, class = }
local banner, flash, btn, toast
local matchSeen = {}      -- marked players already announced in this battleground
local showToast, playVoice -- defined further down
local testUntil = 0

local function inCombat() return U.True(U.Call(_G.InCombatLockdown)) end

local function classColor(class)
    local c = class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 0.85, 0.85
end

-------------------------------------------------------------------------------
-- Banner + flash
-------------------------------------------------------------------------------
local function buildBanner()
    banner = CreateFrame("Frame", "MarkedForDeathBanner", UIParent)
    banner:SetSize(560, 110) -- room for a two line sub text
    banner:SetPoint("TOP", UIParent, "TOP", 0, -150)
    banner:SetFrameStrata("HIGH")
    banner:Hide()

    local bg = banner:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.02, 0.02, 0.82)
    for _, point in ipairs({ "TOP", "BOTTOM" }) do
        local edge = banner:CreateTexture(nil, "BORDER")
        edge:SetPoint(point .. "LEFT")
        edge:SetPoint(point .. "RIGHT")
        edge:SetHeight(2)
        edge:SetColorTexture(0.80, 0.12, 0.12, 1)
    end

    local icon = banner:CreateTexture(nil, "ARTWORK")
    icon:SetSize(52, 52)
    icon:SetPoint("LEFT", 18, 0)
    icon:SetTexture(SKULL)

    banner.title = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    banner.title:SetPoint("TOP", 26, -10)

    banner.name = banner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    banner.name:SetPoint("TOP", banner.title, "BOTTOM", 0, -6)

    banner.sub = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    banner.sub:SetPoint("TOP", banner.name, "BOTTOM", 0, -6)
    banner.sub:SetWidth(530) -- long lines wrap inside the banner
    banner.name:SetWidth(440)
    banner.name:SetWordWrap(false)

    flash = CreateFrame("Frame", nil, UIParent)
    flash:SetAllPoints(UIParent)
    flash:SetFrameStrata("BACKGROUND")
    flash:Hide()
    local tex = flash:CreateTexture(nil, "BACKGROUND")
    tex:SetAllPoints()
    tex:SetTexture("Interface\\FullScreenTextures\\LowHealth")
    tex:SetBlendMode("ADD")

    -- the small one, for battlegrounds: a line of text, gone in a moment
    toast = CreateFrame("Frame", "MarkedForDeathToast", UIParent)
    toast:SetSize(460, 30)
    toast:SetPoint("TOP", UIParent, "TOP", 0, -150)
    toast:SetFrameStrata("HIGH")
    toast:Hide()
    local tbg = toast:CreateTexture(nil, "BACKGROUND")
    tbg:SetAllPoints()
    tbg:SetColorTexture(0.06, 0.02, 0.02, 0.75)
    toast.edge = toast:CreateTexture(nil, "BORDER")
    toast.edge:SetPoint("TOPLEFT")
    toast.edge:SetPoint("BOTTOMLEFT")
    toast.edge:SetWidth(3)
    toast.text = toast:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    toast.text:SetPoint("CENTER")
    toast:SetScript("OnUpdate", function(self, dt)
        self.age = self.age + dt
        if self.age > 3 then self:Hide() return end
        self:SetAlpha(self.age < 0.15 and self.age / 0.15 or (self.age > 2.4 and (3 - self.age) / 0.6 or 1))
    end)

    banner:SetScript("OnUpdate", function(self, dt)
        self.age = self.age + dt
        local age = self.age
        if age > BANNER_HOLD + 1 then
            self:Hide()
            flash:Hide()
            return
        end
        self:SetAlpha(age < 0.2 and age / 0.2 or (age > BANNER_HOLD and BANNER_HOLD + 1 - age or 1))
        -- two red pulses
        if self.flashing and age < 1.6 then
            flash:SetAlpha(math.abs(math.sin(age * math.pi / 0.8)) * 0.8)
        elseif flash:IsShown() then
            flash:Hide()
        end
    end)
end

-- title: { text, r, g, b }. flashing: the red screen pulse (alerts only).
local function showBanner(title, name, class, sub, flashing)
    if not banner then return end
    banner.title:SetText(title[1])
    banner.title:SetTextColor(title[2], title[3], title[4])
    banner.name:SetText(name)
    banner.name:SetTextColor(classColor(class))
    banner.sub:SetText(sub)
    -- as tall as its text needs
    banner:SetHeight(76 + math.max(14, U.Num(banner.sub:GetStringHeight()) or 28))
    banner.age = 0
    banner.flashing = flashing and Data:Settings().flash
    flash:Hide()
    banner:SetAlpha(0)
    banner:Show()
    if banner.flashing then
        flash:SetAlpha(0)
        flash:Show()
    end
end

-------------------------------------------------------------------------------
-- Target button
-------------------------------------------------------------------------------
local function savePos()
    local point, _, rel, x, y = btn:GetPoint(1)
    if U.Str(point) and U.Num(x) and U.Num(y) then
        Data:Settings().buttonPos = { point, rel, x, y }
    end
end

local function buildButton()
    btn = CreateFrame("Button", "MarkedForDeathTargetButton", UIParent, "SecureActionButtonTemplate")
    btn:SetSize(250, 36)
    local pos = Data:Settings().buttonPos
    if type(pos) == "table" and pos[1] then
        btn:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        btn:SetPoint("TOP", UIParent, "TOP", 0, -250)
    end
    btn:SetFrameStrata("HIGH")
    btn:SetClampedToScreen(true)
    -- the game clicks on key down or key up depending on a setting: take both
    -- (targeting twice is harmless)
    btn:RegisterForClicks("AnyUp", "AnyDown")
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("macrotext", "")
    btn:SetAttribute("steps", 0)
    btn:SetAttribute("step", 0)
    btn.covered = {}
    -- Runs before every click, in combat too: picks the next macro. A press is a
    -- down click and an up click (the game acts on one of them, by a setting):
    -- step on the down click and let its up click reuse the same macro.
    local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    local ok = pcall(SecureHandlerWrapScript, btn, "OnClick", header, [[
        local n = self:GetAttribute("steps") or 0
        if n < 1 then return end
        if down then
            self:SetAttribute("pressed", 1)
        elseif self:GetAttribute("pressed") == 1 then
            self:SetAttribute("pressed", 0)
            return
        end
        local i = (self:GetAttribute("step") or 0) % n + 1
        self:SetAttribute("step", i)
        self:SetAttribute("macrotext", self:GetAttribute("macro-" .. i))
    ]])
    if not ok then ns.Debug("no secure click wrapper: the button will not cycle") end

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.03, 0.03, 0.92)
    local left = btn:CreateTexture(nil, "BORDER")
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(3)
    left:SetColorTexture(0.80, 0.12, 0.12, 1)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.3, 0.3, 0.25)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("LEFT", 9, 0)
    icon:SetTexture(SKULL)

    btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    btn.text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    btn.text:SetPoint("RIGHT", -6, 0)
    btn.text:SetJustifyH("LEFT")
    btn.text:SetWordWrap(false)

    btn:SetMovable(true)
    btn:RegisterForDrag("LeftButton")
    -- Moving a secure button is not allowed in combat, and OnDragStop runs after
    -- any drag, also one that never started moving it: only stop what was started.
    btn:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() and not inCombat() then
            self.moving = true
            self:StartMoving()
        end
    end)
    btn:SetScript("OnDragStop", function(self)
        if not self.moving or inCombat() then return end
        self.moving = false
        self:StopMovingOrSizing()
        savePos()
    end)
    btn:SetScript("OnEnter", function(self)
        if not self.lit then return end
        U.TipFor(self)
        GameTooltip:AddLine("Marked for Death")
        GameTooltip:AddLine("Click to target the marked player nearby. Click again for the next one.", 1, 1, 1)
        GameTooltip:AddLine("Shift-drag to move. A key can be bound in Key Bindings.", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("With nobody in sight that key scans further out for the players on your list.", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:Hide()
end

-- the marked players in sight right now, latest arrival last
local function nearby(now)
    local list = {}
    for key, st in pairs(near) do
        if now - st.t <= NEAR_WINDOW then
            list[#list + 1] = st
        elseif now - st.t > Data:Settings().realert then
            near[key] = nil -- gone long enough: the next sighting alerts again
        end
    end
    -- by arrival, not by last seen: the order must not shuffle while they stay
    table.sort(list, function(a, b)
        if a.since ~= b.since then return a.since < b.since end
        return a.name < b.name
    end)
    return list
end

-- Brings the button up to date. Its text and alpha may change at any time; its
-- macro and whether it is shown only out of combat.
-- combatStart: combat is about to lock the button, see OnCombatStart
function Alert:Refresh(combatStart)
    if not btn then return end
    local force = combatStart and true or false
    local now = GetTime()
    local list = nearby(now)
    local top = list[#list]
    local combat = inCombat()

    if not combat then
        -- the list is only sorted again when it or the players in sight changed
        local sig = { Data.rev }
        for _, st in ipairs(list) do sig[#sig + 1] = st.name end
        sig = table.concat(sig, "\n")
        if force then sig = sig .. "\ncombat" end
        if sig ~= btn.sig then
            -- in sight: latest first. The rest of the list: latest killers first.
            local nearNames, rest, isNear = {}, {}, {}
            for i = #list, 1, -1 do
                nearNames[#nearNames + 1] = list[i].name
                isNear[U.Key(list[i].name)] = true
            end
            for _, n in ipairs(Data:SweepNames()) do
                if not isNear[U.Key(n)] then rest[#rest + 1] = n end
            end
            local steps, kept = U.BuildCycle(nearNames, rest, force)
            for i, macro in ipairs(steps) do btn:SetAttribute("macro-" .. i, macro) end
            btn:SetAttribute("steps", #steps)
            btn:SetAttribute("step", 0) -- the next press starts with the latest arrival
            btn:SetAttribute("macrotext", steps[1] or "")
            btn.sig, btn.steps, btn.covered = sig, steps, kept
        end
        if top or now < testUntil then btn:Show() else btn:Hide() end
    end

    if top then
        local label = top.name
        if #list > 1 then label = label .. "  +" .. (#list - 1) .. " (click to cycle)" end
        -- seen for the first time mid fight and not among the players the macro
        -- was built for before combat: the click cannot reach them
        if combat and not btn.covered[U.Key(top.name)] then label = label .. " (target by hand)" end
        btn.text:SetText(label)
        btn.text:SetTextColor(classColor(top.class))
        btn.lit = true
    else
        -- nobody in sight: invisible (in combat, where it cannot be hidden)
        btn.text:SetText(now < testUntil and "Test Target" or "")
        btn.text:SetTextColor(1, 0.85, 0.85)
        btn.lit = now < testUntil
    end
    btn:SetAlpha(btn.lit and 1 or 0)
end

-- Combat is about to lock the button (it can still be changed in this event):
-- put it in place, transparent, so it can be faded in if a marked player turns
-- up mid fight. Nothing is visible unless that happens. The macros get their
-- extra press for players who arrive during the fight.
function Alert:OnCombatStart()
    if not btn then return end
    if btn.moving then -- a fight began mid drag: let go while that is still allowed
        btn.moving = false
        btn:StopMovingOrSizing()
        savePos()
    end
    local marked = Data:Totals()
    if marked > 0 then
        self:Refresh(true)
        U.Call(btn.Show, btn)
    end
end

-------------------------------------------------------------------------------
-- Sightings
-------------------------------------------------------------------------------
local function describe(e)
    if not e then return "" end
    local parts = {}
    if e.deaths > 0 then
        parts[#parts + 1] = "Killed you " .. e.deaths .. (e.deaths == 1 and " time" or " times")
        parts[#parts + 1] = "last " .. U.Ago(e.lastDeath) .. (e.deathZone and (" in " .. e.deathZone) or "")
    else
        parts[#parts + 1] = "On your list"
    end
    if e.kills > 0 then parts[#parts + 1] = "you killed them " .. e.kills .. "x" end
    return table.concat(parts, "  -  ")
end

function Alert:Fire(name, class, sub)
    local s = Data:Settings()
    showBanner({ "MARKED FOR DEATH", 1, 0.15, 0.15 }, name, class, sub, true)
    if s.sound then U.Call(_G.PlaySound, 8959, "Master") end -- raid warning
    if s.chat then ns.Print("|cffff4040" .. name .. "|r is nearby! " .. sub) end
end

-- Track saw a marked, living player. rec = { name =, class = }
function Alert:Sighted(key, rec, now)
    local st = near[key]
    local fresh = not st or (now - st.t) > Data:Settings().realert
    near[key] = { t = now, since = (not fresh and st.since) or now, name = rec.name, class = rec.class }
    if fresh then
        if ns.Match.InBattleground() then
            -- they are in and out of sight all match: say it once, quietly
            if not matchSeen[key] then
                matchSeen[key] = true
                local e = Data:Get(key)
                showToast("MARKED", rec.name .. ((e and e.deaths > 0) and ("   killed you " .. e.deaths .. "x") or ""), { 1, 0.25, 0.25 })
                if Data:Settings().sound then U.Call(_G.PlaySound, 3081, "Master") end -- the whisper sound
            end
        else
            self:Fire(rec.name, rec.class, describe(Data:Get(key)))
        end
        self:Refresh()
    end
end

function Alert:Forget(key) near[key] = nil end

-- They just killed me: no "is nearby!" for someone I am looking at already
function Alert:Suppress(key, rec, now)
    near[key] = { t = now, since = now, name = rec.name, class = rec.class }
end

-- Voice lines ("Double kill!") are sound files in the addon's Sounds folder,
-- <key>.ogg or <key>.mp3 (keys: Brag.VOICES). A line whose file is not there
-- falls back to the game's own fanfare / chime, so the folder may be empty.
local SOUNDS = "Interface\\AddOns\\MarkedForDeath\\Sounds\\"
function playVoice(key)
    if not key then return false end
    for _, ext in ipairs({ ".ogg", ".mp3" }) do
        if U.True(U.Call(_G.PlaySoundFile, SOUNDS .. key .. ext, "Master")) then return true end
    end
    return false
end

-- color: { r, g, b } of the title and the edge
function showToast(title, text, color)
    if not toast then return end
    toast.edge:SetColorTexture(color[1], color[2], color[3], 1)
    toast.text:SetText(("|cff%02x%02x%02x%s|r   %s"):format(color[1] * 255, color[2] * 255, color[3] * 255, title, text))
    toast:SetWidth(math.max(300, (U.Num(toast.text:GetStringWidth()) or 420) + 40)) -- as wide as its text
    toast.age = 0
    toast:SetAlpha(0)
    toast:Show()
end

-- A killing blow in a battleground: shown only when it is a moment (a multi
-- kill, a streak milestone, a score settled), and then only as a toast.
function Alert:BgKill(e, ctx)
    local headline, _, _, _, voice = ns.Brag.Compose(e, ctx)
    if not voice then return end
    showToast(headline, ("%s   %d - %d"):format(e.name, e.kills, e.deaths), { 1, 0.82, 0.1 })
    if Data:Settings().sound and not playVoice(voice) then U.Call(_G.PlaySound, 878, "Master") end
end

-- the end of a battleground (Match)
function Alert:Recap(zone, l1, l2)
    showBanner({ "MATCH RECAP", 1, 0.82, 0.1 }, zone, nil, l1 .. "\n" .. l2, false)
end

function Alert:NewMatch() matchSeen = {} end

-- A world PvP kill: the headline, the victim, a line about them and the score
-- (words from Brag). e = their entry after the kill.
-- ctx: { streak =, multi =, first = } from Track.
function Alert:Kill(e, ctx)
    local s = Data:Settings()
    ctx = ctx or {}
    ctx.total = ns.Life:KillNumber()
    local headline, line, score, big, voice = ns.Brag.Compose(e, ctx)
    showBanner({ headline, 1, 0.82, 0.1 }, e.name, e.class, line .. "\n" .. score, false)
    -- the announcer if there is a line for this; else a fanfare for the big ones, a chime otherwise
    if s.sound and not playVoice(voice) then U.Call(_G.PlaySound, big and 888 or 878, "Master") end
    ns.Print(("|cffffd11a%s|r  %s  |cffaaaaaa%s|r"):format(headline, line, score))
end

-------------------------------------------------------------------------------
-- Target badge: a small tag while my target is someone on the list
-------------------------------------------------------------------------------
local badge

local function buildBadge()
    badge = CreateFrame("Button", "MarkedForDeathTargetBadge", UIParent)
    badge:SetSize(200, 24)
    local pos = Data:Settings().badgePos
    local tf = _G.TargetFrame
    if type(pos) == "table" and pos[1] then
        badge:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    elseif type(tf) == "table" and U.True(U.Call(tf.IsShown, tf)) then
        badge:SetPoint("BOTTOMLEFT", tf, "TOPLEFT", 20, 2) -- on top of the standard target frame
    else
        badge:SetPoint("CENTER", UIParent, "CENTER", 0, -170) -- other unit frames: drag it where it fits
    end
    badge:SetFrameStrata("MEDIUM")
    badge:SetClampedToScreen(true)
    local bg = badge:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.02, 0.02, 0.8)
    badge.edge = badge:CreateTexture(nil, "BORDER")
    badge.edge:SetPoint("TOPLEFT")
    badge.edge:SetPoint("BOTTOMLEFT")
    badge.edge:SetWidth(3)
    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", 8, 0)
    icon:SetTexture(SKULL)
    badge.text = badge:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badge.text:SetPoint("LEFT", icon, "RIGHT", 6, 0)

    badge:SetMovable(true)
    badge:RegisterForDrag("LeftButton")
    badge:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() then self.moving = true; self:StartMoving() end
    end)
    badge:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = false
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint(1)
        if U.Str(point) and U.Num(x) and U.Num(y) then Data:Settings().badgePos = { point, rel, x, y } end
    end)
    badge:SetScript("OnClick", function(self)
        if self.name then ns.UI:ShowHistory(self.name) end
    end)
    badge:SetScript("OnEnter", function(self)
        U.TipFor(self)
        GameTooltip:AddLine("Your target is on your Marked for Death list")
        GameTooltip:AddLine("Click for your history with them. Shift-drag to move.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    badge:Hide()
end

-- The tag's text for a list entry: marked or not, and the score
function Alert.BadgeText(e, marked)
    local parts = { marked and "|cffff4040MARKED|r" or "|cffaaaaaaOn your list|r" }
    if e.deaths > 0 then parts[#parts + 1] = "killed you " .. e.deaths .. "x" end
    if e.kills > 0 then parts[#parts + 1] = "you killed " .. e.kills .. "x" end
    return table.concat(parts, "   ")
end

local function showBadge(text, marked, name)
    badge.name = name
    badge.text:SetText(text)
    if marked then badge.edge:SetColorTexture(0.80, 0.12, 0.12, 1) else badge.edge:SetColorTexture(0.5, 0.5, 0.5, 1) end
    badge:SetWidth((U.Num(badge.text:GetStringWidth()) or 170) + 40) -- as wide as its text
    badge:Show()
end

-- PLAYER_TARGET_CHANGED, and whenever the list changes
function Alert:TargetChanged()
    if not badge then return end
    if GetTime() < testUntil then return end
    local info = ns.Track:Describe("target")
    local e = info and Data:Get(info.name)
    if not e then badge:Hide() return end
    local marked = Data:IsMarked(e.name)
    showBadge(Alert.BadgeText(e, marked), marked, e.name)
end

-- /mfd macro: a real macro that presses the target button, to put on an action
-- bar instead of (or as well as) the key binding. Pressing it with nobody in
-- sight is the long range scan, see U.BuildCycle.
local MACRO = "MfD Scan"
function Alert:MakeMacro()
    if inCombat() then ns.Print("Not in combat: try again after the fight.") return end
    -- a down click and an up click, like a key press (the button steps on the first)
    local body = "/click MarkedForDeathTargetButton LeftButton 1\n/click MarkedForDeathTargetButton LeftButton 0"
    local index = U.Num(U.Call(_G.GetMacroIndexByName, MACRO))
    if index and index > 0 then
        U.Call(_G.EditMacro, index, MACRO, nil, body)
    else
        index = U.Num(U.Call(_G.CreateMacro, MACRO, "INV_Misc_Bone_HumanSkull_01", body, false))
    end
    if index and index > 0 then
        ns.Print("Macro \"" .. MACRO .. "\" is in your general macros (/macro): drag it to an action bar. Each press targets the next "
            .. "marked player nearby, or with none in sight scans further out for the players on your list.")
    else
        ns.Print("Could not make the macro (no free macro slot?). The key binding does the same: Key Bindings > AddOns > Marked for Death.")
    end
end

-- /mfd test kill [n]: a kill announcement, as the n-th kill in quick succession
function Alert:TestKill(multi)
    self:Kill({ name = "Test Target", class = "ROGUE", kills = 3, deaths = 1 }, { streak = multi or 1, multi = multi or 1 })
end

-- /mfd test
function Alert:Test()
    testUntil = GetTime() + 8
    self:Fire("Test Target", "ROGUE", "Killed you 3 times  -  last 2h in Stranglethorn Vale")
    -- the target badge too, so it can be dragged into place
    showBadge(Alert.BadgeText({ deaths = 3, kills = 1 }, true), true, nil)
    C_Timer.After(8.1, function() Alert:TargetChanged() end)
    self:Refresh()
    if inCombat() then ns.Print("In combat: the target button can only appear after the fight.") end
end

function Alert:Init()
    buildBanner()
    buildButton()
    buildBadge()
    self:Refresh()
end
