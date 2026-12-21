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
local kosLoud = 0         -- GetTime() of the last Kill on Sight sound and flash
local KOS_QUIET = 3       -- seconds: a group riding in is one sound, not five

local function inCombat() return U.True(U.Call(_G.InCombatLockdown)) end

local function classColor(class)
    local c = class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 0.85, 0.85
end

-------------------------------------------------------------------------------
-- Banner + flash
-------------------------------------------------------------------------------
-- where each part starts (each can be moved: Move.lua)
ns.Move.Spot("bannerPos", { "TOP", "TOP", 0, -150 })
ns.Move.Spot("toastPos", { "TOP", "TOP", 0, -150 })
ns.Move.Spot("buttonPos", { "TOP", "TOP", 0, -250 }, { secure = true })
ns.Move.Spot("huntButtonPos", { "TOP", "TOP", 0, -292 }, { secure = true })
-- the tag on your target: on top of the standard target frame (other unit frames: drag it where it fits)
ns.Move.Spot("badgePos", function()
    local tf = _G.TargetFrame
    if type(tf) == "table" and U.True(U.Call(tf.IsShown, tf)) then return { "BOTTOMLEFT", "TOPLEFT", 20, 2, to = tf } end
    return { "CENTER", "CENTER", 0, -170 }
end)

local function buildBanner()
    banner = CreateFrame("Frame", "MarkedForDeathBanner", UIParent)
    banner:SetSize(560, 110) -- room for a two line sub text
    ns.Move.Place(banner, "bannerPos")
    ns.Move.Drag(banner, "bannerPos", { through = true }) -- (clicks go through it, but for a shift-drag)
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
    ns.Move.Place(toast, "toastPos")
    ns.Move.Drag(toast, "toastPos", { through = true })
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
        if self.moving then return end -- (held while dragged)
        self.age = self.age + dt
        if self.age > 3 then self:Hide() return end
        self:SetAlpha(self.age < 0.15 and self.age / 0.15 or (self.age > 2.4 and (3 - self.age) / 0.6 or 1))
    end)

    banner:SetScript("OnUpdate", function(self, dt)
        if self.moving then flash:Hide() return end -- (held while dragged)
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
-- A target button: a secure button that steps through macros, one per press
-- (in combat too), styled like the alert's: dark, a red edge, an icon and a
-- line of text. Shift-drag moves it; its place is kept in Settings[posKey].
-- Shared by the alert's button and the race hunt's (ns.HuntTarget).
function Alert.TargetButton(name, posKey, y, icon)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(250, 36)
    ns.Move.Place(b, posKey)
    b:SetFrameStrata("HIGH")
    b:SetClampedToScreen(true)
    -- the game clicks on key down or key up depending on a setting: take both
    -- (targeting twice is harmless)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:SetAttribute("steps", 0)
    b:SetAttribute("step", 0)
    b.covered = {}
    -- Runs before every click, in combat too: picks the next macro. A press is a
    -- down click and an up click (the game acts on one of them, by a setting):
    -- step on the down click and let its up click reuse the same macro.
    local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    local ok = pcall(SecureHandlerWrapScript, b, "OnClick", header, [[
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

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.03, 0.03, 0.92)
    local left = b:CreateTexture(nil, "BORDER")
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(3)
    left:SetColorTexture(0.80, 0.12, 0.12, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.3, 0.3, 0.25)

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(26, 26)
    b.icon:SetPoint("LEFT", 9, 0)
    b.icon:SetTexture(icon or SKULL)

    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.text:SetPoint("RIGHT", -6, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)

    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    -- Moving a secure button is not allowed in combat, and OnDragStop runs after
    -- any drag, also one that never started moving it: only stop what was started.
    b:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() and not inCombat() then
            self.moving = true
            self:StartMoving()
        end
    end)
    b:SetScript("OnDragStop", function(self) Alert.LetGo(self) end)
    b.posKey = posKey
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    return b
end

-- stop a drag that was started, and keep where it was left (not in combat)
function Alert.LetGo(b)
    if not b.moving or inCombat() then return end
    b.moving = false
    b:StopMovingOrSizing()
    ns.Move.Save(b, b.posKey)
end

-- load a target button's macros, one per press (out of combat only); the next
-- press starts with the first
function Alert.SetCycle(b, steps)
    for i, macro in ipairs(steps) do b:SetAttribute("macro-" .. i, macro) end
    b:SetAttribute("steps", #steps)
    b:SetAttribute("step", 0)
    b:SetAttribute("macrotext", steps[1] or "")
    b.steps = steps
end

-- an action bar macro that presses a target button (name: the button's frame)
function Alert.ButtonMacro(macro, name, icon, said)
    if inCombat() then ns.Print("Not in combat: try again after the fight.") return end
    -- a down click and an up click, like a key press (the button steps on the first)
    local body = ("/click %s LeftButton 1\n/click %s LeftButton 0"):format(name, name)
    local index = U.Num(U.Call(_G.GetMacroIndexByName, macro))
    if index and index > 0 then
        U.Call(_G.EditMacro, index, macro, nil, body)
    else
        index = U.Num(U.Call(_G.CreateMacro, macro, icon, body, false))
    end
    if index and index > 0 then
        ns.Print("Macro \"" .. macro .. "\" is in your general macros (/macro): drag it to an action bar. " .. said)
    else
        ns.Print("Could not make the macro (no free macro slot?). The key binding does the same: Key Bindings > AddOns > Marked for Death.")
    end
end

local function buildButton()
    btn = Alert.TargetButton("MarkedForDeathTargetButton", "buttonPos", -250)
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
        local kos = ns.Track.KoS()
        local sig = { Data.rev, kos and "kos" or "" }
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
            local steps, kept = U.BuildCycle(nearNames, rest, force, nil, kos)
            Alert.SetCycle(btn, steps) -- the next press starts with the latest arrival
            btn.sig, btn.covered = sig, kept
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
    if btn.moving then Alert.LetGo(btn) end -- a fight began mid drag: let go while that is still allowed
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

-- kos: seen under Kill on Sight, not as someone on the list. quiet: no sound or flash.
-- title: the banner's heading, when it is none of those (a bounty)
function Alert:Fire(name, class, sub, kos, quiet, title)
    local s = Data:Settings()
    showBanner({ title or (kos and "KILL ON SIGHT" or "MARKED FOR DEATH"), 1, 0.15, 0.15 }, name, class, sub, not quiet)
    if s.sound and not quiet then U.Call(_G.PlaySound, 8959, "Master") end -- raid warning
    if s.chat then ns.Print("|cffff4040" .. name .. "|r is nearby! " .. sub) end
end

-- what is known of a player seen under Kill on Sight: my history with them,
-- or for a stranger what the game shows
local function stranger(key, rec)
    if Data:Get(key) then return describe(Data:Get(key)) end
    local parts = {}
    if rec.level and rec.level > 0 then parts[#parts + 1] = "Level " .. rec.level end
    if rec.race then parts[#parts + 1] = rec.race end
    if rec.className then parts[#parts + 1] = rec.className end
    local text = table.concat(parts, " ")
    if rec.guild then text = text .. (text ~= "" and "  -  " or "") .. "<" .. rec.guild .. ">" end
    return text ~= "" and text or "Enemy player"
end

-- Track saw a marked, living player. rec = { name =, class = }
-- kos: marked by Kill on Sight only (always world PvP)
-- want: wanted by a friend or guild member (a Bounty entry; world PvP)
function Alert:Sighted(key, rec, now, kos, want)
    local st = near[key]
    local fresh = not st or (now - st.t) > Data:Settings().realert
    near[key] = { t = now, since = (not fresh and st.since) or now, name = rec.name, class = rec.class }
    if fresh then
        if want then
            self:Fire(rec.name, rec.class, ns.Bounty.Describe(want), false, false, ({ b = "BOUNTY", k = "KILL ON SIGHT", g = "KILL ON SIGHT", h = "HELP" })[want.k])
        elseif kos then
            local quiet = now - kosLoud < KOS_QUIET
            if not quiet then kosLoud = now end
            self:Fire(rec.name, rec.class, stranger(key, rec), true, quiet)
        elseif ns.Match.InBattleground() then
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

-- Voice lines ("Double kill!") are sound files, <key>.ogg or <key>.mp3 (keys:
-- Brag.VOICES), in the folder of the announcer chosen in the settings. A line
-- can have several takes: <key>_2, <key>_3, <key>_4 beside it, and one of
-- those that are there is played, picked at random. A line with no file at
-- all falls back to the game's own fanfare / chime: no voice has every line.
--
-- Three voices come with the addon, a folder each in Sounds. Others come as
-- addons of their own, which add themselves to a global list:
--   MarkedForDeath_Voices = MarkedForDeath_Voices or {}
--   table.insert(MarkedForDeath_Voices, {
--       name = "My voice",                                     -- on its button
--       folder = "Interface\\AddOns\\MarkedForDeath_MyVoice\\",  -- where its files are
--       files = { "double_kill.mp3", "double_kill_2.mp3" },    -- the files it has
--   })
-- Any number of addons can each add one, or one addon several.
-- One that is not filled in properly is left out (and /mfd debug says why).
local SOUNDS = "Interface\\AddOns\\MarkedForDeath\\Sounds\\"
local TAKES = 4
local CUSTOM_MAX = 7 -- with the three: two rows of buttons in the settings
-- { setting, name on its button, what it is }; the first is the default.
-- Credits and licences: Sounds/CREDITS.txt
Alert.PACKS = {
    { "jkerman", "Arena", "A deep arena shooter announcer, the fullest set of lines. By jkerman (CC BY 4.0)." },
    { "sauerbraten", "Sauerbraten", "First blood and double to quintuple kill, in the style of Cube 2: Sauerbraten. By Salatiel, after blindabuser (CC BY-SA 4.0)." },
    { "warlord", "Warlord", "A commanding war announcer. By VoiceBosch (CC BY-SA 4.0)." },
}

-- A voice from another addon, checked: { id, name, tip, folder =, lines = { key
-- = { file, ... } } }, or nil and what is wrong with it.
local noted = setmetatable({}, { __mode = "k" }) -- said once, not at every look
function Alert.CustomPack(v)
    if type(v) ~= "table" then return nil, "not a table" end
    local name = type(v.name) == "string" and U.Trim(v.name) or ""
    if name == "" or #name > 16 then return nil, "name must be 1 to 16 letters" end
    local folder = type(v.folder) == "string" and v.folder:gsub("/", "\\") or ""
    if not folder:lower():find("^interface\\addons\\[^\\]+") then return nil, "folder must start with Interface\\AddOns\\<its addon>" end
    if folder:sub(-1) ~= "\\" then folder = folder .. "\\" end
    if type(v.files) ~= "table" then return nil, "files must be a list of file names" end
    local known, lines, any = {}, {}, false
    for _, key in ipairs(ns.Brag.VOICES) do known[key] = true end
    for _, f in ipairs(v.files) do
        local base = type(f) == "string" and (f:match("^([%w_]+)%.ogg$") or f:match("^([%w_]+)%.mp3$"))
        local key = base and (known[base] and base or base:match("^(.-)_[234]$"))
        if key and known[key] then
            lines[key] = lines[key] or {}
            table.insert(lines[key], f)
            any = true
        elseif not noted[v] then
            ns.Debug("voice", name .. ":", tostring(f), "is not a line the addon plays")
        end
    end
    if not any then return nil, "none of its files is a line the addon plays" end
    return { "custom:" .. name, name, "A voice you installed yourself.", folder = folder, lines = lines }
end

-- every announcer there is to choose from: the three, then those installed
function Alert.Packs()
    local out, taken, custom = {}, {}, 0
    for _, p in ipairs(Alert.PACKS) do out[#out + 1] = p; taken[p[2]:lower()] = true end
    local list = _G.MarkedForDeath_Voices
    if type(list) == "table" then
        for _, v in ipairs(list) do
            local p, why = Alert.CustomPack(v)
            if p and taken[p[2]:lower()] then p, why = nil, "there is a voice of that name already" end
            if p and custom >= CUSTOM_MAX then p, why = nil, "only " .. CUSTOM_MAX .. " installed voices are shown" end
            if p then
                out[#out + 1] = p
                taken[p[2]:lower()] = true
                custom = custom + 1
            elseif type(v) == "table" and not noted[v] then
                ns.Debug("voice left out:", type(v.name) == "string" and v.name or "(no name)", "-", why)
            end
            if type(v) == "table" then noted[v] = true end
        end
    end
    return out
end

-- the chosen announcer (its row of Alert.Packs), or the default when the
-- setting names none of them: one taken out of the game since, say
function Alert.PackInfo()
    local chosen, packs = Data:Settings().voicePack, Alert.Packs()
    for _, p in ipairs(packs) do
        if p[1] == chosen then return p end
    end
    return packs[1]
end
function Alert.Pack() return Alert.PackInfo()[1] end

function playVoice(key)
    if not key then return false end
    local pack = Alert.PackInfo()
    if pack.lines then -- an installed voice says which files it has
        local files = pack.lines[key]
        if not files then return false end
        return U.True(U.Call(_G.PlaySoundFile, pack.folder .. files[math.random(#files)], "Master"))
    end
    local dir = SOUNDS .. pack[1] .. "\\"
    local left = {}
    for i = 1, TAKES do left[i] = i end
    while #left > 0 do
        local n = table.remove(left, math.random(#left))
        local name = n == 1 and key or (key .. "_" .. n)
        for _, ext in ipairs({ ".ogg", ".mp3" }) do
            if U.True(U.Call(_G.PlaySoundFile, dir .. name .. ext, "Master")) then return true end
        end
    end
    return false
end

-- a line of the chosen announcer, to hear what it sounds like (Settings)
function Alert:Voice(key) return playVoice(key) end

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
    if not voice or voice == "first_blood" then return end -- only the moments: not every new name
    showToast(headline, ("%s   %d - %d"):format(e.name, e.kills, e.deaths), { 1, 0.82, 0.1 })
    if Data:Settings().killSound and not playVoice(voice) then U.Call(_G.PlaySound, 878, "Master") end
end

-- the end of a battleground (Match)
function Alert:Recap(zone, l1, l2)
    showBanner({ "MATCH RECAP", 1, 0.82, 0.1 }, zone, nil, l1 .. "\n" .. l2, false)
end

function Alert:NewMatch() matchSeen = {} end

-- a small toast from elsewhere (a bounty claimed)
function Alert.Toast(title, text, color) showToast(title, text, color) end

-- A world PvP kill: the headline, the victim, a line about them and the score
-- (words from Brag). e = their entry after the kill.
-- ctx: { streak =, multi =, first = } from Track.
function Alert:Kill(e, ctx)
    local s = Data:Settings()
    ctx = ctx or {}
    ctx.total, ctx.honorable, ctx.crimes = ns.Life:KillNumber()
    ctx.crime = Data.lastEvent and Data.lastEvent.k == "k" and Data.Dishonorable(Data.lastEvent) or false
    local headline, line, score, big, voice = ns.Brag.Compose(e, ctx)
    showBanner({ headline, 1, 0.82, 0.1 }, e.name, e.class, line .. "\n" .. score, false)
    -- the announcer if there is a line for this; else a fanfare for the big ones, a chime otherwise
    if s.killSound and not playVoice(voice) then U.Call(_G.PlaySound, big and 888 or 878, "Master") end
    ns.Print(("|cffffd11a%s|r  %s  |cffaaaaaa%s|r"):format(headline, line, score))
end

-------------------------------------------------------------------------------
-- Target badge: a small tag while my target is someone on the list
-------------------------------------------------------------------------------
local badge

local function buildBadge()
    badge = CreateFrame("Button", "MarkedForDeathTargetBadge", UIParent)
    badge:SetSize(200, 24)
    ns.Move.Place(badge, "badgePos")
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
        ns.Move.Save(self, "badgePos")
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

-- The tag's text for a player a friend or guild member wants dead
function Alert.WantedBadge(w)
    if w.k == "w" then return "|cffff4040MARKED|r   on your watch list" end
    if w.k == "g" then
        return ("|cffff4040KILL ON SIGHT|r   guild <%s> by %s"):format(w.n, ns.Bounty.Mine(w) and "you" or w.by)
    end
    local head = w.k == "b" and "|cffffd11aBOUNTY|r" or "|cffff4040KILL ON SIGHT|r"
    local by = ns.Bounty.Mine(w) and "you" or w.by
    return head .. "   " .. (w.r and (w.r .. " from " .. by) or ("by " .. by))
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
    -- their guild counts only on an enemy: a friendly player can share an enemy guild's name
    local enemy = info and ns.Track:IsEnemyPlayer("target")
    local want = info and ns.Bounty:Wanted(U.Key(info.name), enemy and info.guild or nil, info.faction)
    -- not an enemy: a bounty or kill on sight does not apply (my own watch still does)
    if want and want.k ~= "w" and not enemy then
        want = nil
        for _, x in ipairs(ns.Bounty:On(U.Key(info.name))) do
            if x.k == "w" then want = x break end
        end
    end
    if want and not (e and Data:IsMarked(e.name)) then
        showBadge(Alert.WantedBadge(want), true, info.name)
        return
    end
    if not e then badge:Hide() return end
    local marked = Data:IsMarked(e.name)
    showBadge(Alert.BadgeText(e, marked), marked, e.name)
end

-- /mfd macro: a real macro that presses the target button, to put on an action
-- bar instead of (or as well as) the key binding. Pressing it with nobody in
-- sight is the long range scan, see U.BuildCycle.
local MACRO = "MfD Scan"
function Alert:MakeMacro()
    Alert.ButtonMacro(MACRO, "MarkedForDeathTargetButton", "INV_Misc_Bone_HumanSkull_01",
        "Each press targets the next marked player nearby, or with none in sight scans further out for the players on your list.")
end

-- /mfd test kill [n]: a kill announcement, as the n-th kill in quick succession
-- /mfd test streak [n]: as the n-th kill in a row    /mfd test first: a first kill of someone
function Alert:TestKill(multi, streak, first)
    self:Kill({ name = "Test Target", class = "ROGUE", kills = first and 1 or 3, deaths = first and 0 or 1 },
        { streak = streak or multi or 1, multi = multi or 1 })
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
