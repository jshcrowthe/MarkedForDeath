-- Marked for Death - Settings.lua
-- The Settings pane of the window (the Settings button in its title bar, or
-- /mfd settings): what the addon may play, flash, print and show, and which
-- announcer speaks the kill sounds.
local _, ns = ...
local Data, W = ns.Data, ns.W

local Settings = {}
ns.Settings = Settings

-- { title, { { setting, name, what it does }, ... } }
local SECTIONS = {
    { "Sound", {
        { "sound", "Alert sound", "The warning sound when a marked player is nearby." },
        { "killSound", "Kill sounds", "The announcer voice, fanfare or chime when you kill a player." },
        { "voicePack", "Announcer voice", voices = true }, -- one of Alert.Packs()
    } },
    { "Alert", {
        { "flash", "Screen flash", "The red pulse across the screen when a marked player is nearby." },
        { "chat", "Chat line", "Says in chat who is nearby and what they did to you." },
        { "kos", "Kill on Sight", "In world PvP, every enemy player you can attack counts as marked." },
        { "wanted", "Bounties", "Alerts for the bounties and kill on sight your friends and guild put up." },
        { "sightings", "Guild sightings", "A chat line when someone in your guild or group sees a player you're after, and where." },
        { "helpPrompt", "Call for help prompt", "After a world PvP death, a prompt to call your guild and group for help." },
        { "helpCalls", "Calls for help", "A popup when someone in your guild or group calls for help in your zone. Off: a line in chat." },
        { "purgeInvites", "Event invites", choices = {
            { "on", "Always", "Event invites from your party, raid or guild, as a popup." },
            { "world", "World only", "No popups in dungeons, raids, BGs or arenas. Shows after you leave." },
            { "off", "Never", "No popups. You can still join from the Events tab." },
        } },
    } },
    { "Kills", {
        { "brag", "Kill announcements", "The banner for a world PvP kill and the small one for a battleground streak." },
        { "guildPosts", "Post to guild chat", "Penta kills or more, once the chain ends, and the wrap-ups of guild events." },
        { "partyPosts", "Post to group chat", choices = {
            { "auto", "Auto", "Kills, when another group member has the addon. Wrap-ups too." },
            { "on", "Always", "Each of your kills in any party or raid, and event wrap-ups." },
            { "off", "Never", "Nothing in party or raid chat, not even event wrap-ups." },
        } },
    } },
    { "Tracker", {
        { "compact", "Compact tracker", "The small on-screen tracker: kills and deaths this session and today." },
        { "meter", "Leaderboard bars", "Open the tracker's leaderboard line into bars, like a damage meter. Event standings too." },
    } },
}
local ROW_H = 17
local VOICES_PER_ROW = 5
local pane
local boxes = {}
local voices = {} -- pack -> its button
local choices = {} -- setting -> { value -> its button }

function Settings.Get(key) return Data:Settings()[key] and true or false end

function Settings.Set(key, on)
    on = on and true or false
    if key == "compact" then
        ns.Compact:Show(on) -- shows or hides it, and remembers
    elseif key == "meter" then
        ns.Compact:SetMeter(on) -- and the tracker, to hold it
    else
        Data:Settings()[key] = on
        if key == "kos" then ns.Compact:Refresh() end -- its switch
    end
    Settings:Refresh()
end

local function checkbox(parent, item, y)
    local key, name, what = item[1], item[2], item[3]
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, y)
    row.glow = W.fill(row, "BACKGROUND", { 1, 1, 1 }, 0.04)
    row.glow:SetAllPoints()
    row.glow:Hide()
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", 11, 0)
    local bg = W.fill(box, "BACKGROUND", W.PANEL)
    bg:SetAllPoints()
    W.outline(box, { 1, 1, 1 }, 0.25)
    row.mark = W.fill(box, "ARTWORK", W.ACCENT)
    row.mark:SetPoint("TOPLEFT", 3, -3)
    row.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    local l = W.label(row, "GameFontHighlight")
    l:SetPoint("LEFT", 36, 0)
    l:SetText(name)
    local d = W.label(row, "GameFontDisableSmall")
    d:SetPoint("LEFT", 220, 0)
    d:SetPoint("RIGHT", -8, 0)
    d:SetText(what)
    row:SetScript("OnEnter", function(self) self.glow:Show() end)
    row:SetScript("OnLeave", function(self) self.glow:Hide() end)
    row:SetScript("OnClick", function() Settings.Set(key, not Settings.Get(key)) end)
    boxes[key] = row
    return row
end

-- Which announcer speaks the kill sounds: one of Alert.Packs().
function Settings.Voice() return ns.Alert.Pack() end

function Settings.SetVoice(pack)
    for _, p in ipairs(ns.Alert.Packs()) do
        if p[1] == pack then Data:Settings().voicePack = pack end
    end
    Settings:Refresh()
end

-- a row of buttons, one per announcer: the chosen one is lit and underlined
local function voiceRow(parent, item, y)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, y)
    local l = W.label(row, "GameFontHighlight")
    l:SetPoint("LEFT", 36, 0)
    l:SetText(item[2])
    -- (the three that come with the addon, and any voice installed beside it)
    local packs = ns.Alert.Packs()
    local lines = math.ceil(#packs / VOICES_PER_ROW)
    row:SetHeight(lines * ROW_H)
    l:ClearAllPoints()
    l:SetPoint("TOPLEFT", 36, -(ROW_H - 12) / 2)
    for i, p in ipairs(packs) do
        local b = W.button(row, p[2], 104, 22)
        b:SetPoint("TOPLEFT", 220 + ((i - 1) % VOICES_PER_ROW) * 108, -math.floor((i - 1) / VOICES_PER_ROW) * ROW_H - 2)
        b.under = W.fill(b, "ARTWORK", W.ACCENT)
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        W.tip(b, p[2], p[3] .. " Click to choose it and hear a line.")
        b:SetScript("OnClick", function()
            Settings.SetVoice(p[1])
            if Settings.Get("killSound") then ns.Alert:Voice("double_kill") end
        end)
        voices[p[1]] = b
    end
    return lines
end

-- a setting with a few values: a button each, the chosen one lit and underlined
local function choiceRow(parent, item, y)
    local key = item[1]
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(W.WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 0, y)
    local l = W.label(row, "GameFontHighlight")
    l:SetPoint("LEFT", 36, 0)
    l:SetText(item[2])
    choices[key] = {}
    for i, c in ipairs(item.choices) do
        local b = W.button(row, c[2], 70, 20)
        b:SetPoint("LEFT", 220 + (i - 1) * 74, 0)
        b.under = W.fill(b, "ARTWORK", W.ACCENT)
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        W.tip(b, item[2] .. ": " .. c[2], c[3])
        b:SetScript("OnClick", function()
            Data:Settings()[key] = c[1]
            Settings:Refresh()
        end)
        choices[key][c[1]] = b
    end
    local d = W.label(row, "GameFontDisableSmall")
    d:SetPoint("LEFT", 220 + #item.choices * 74 + 6, 0)
    d:SetPoint("RIGHT", -8, 0)
    row.what = d
    row.item = item
    choices[key].row = row
end

function Settings:Build(parent)
    pane = CreateFrame("Frame", nil, parent)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    local y = -4
    for _, s in ipairs(SECTIONS) do
        local title = W.label(pane, "GameFontNormalSmall", W.DIM)
        title:SetPoint("TOPLEFT", 0, y)
        title:SetText(s[1])
        local rule = W.fill(pane, "BORDER", W.LINE)
        rule:SetPoint("TOPLEFT", 0, y - 14)
        rule:SetPoint("TOPRIGHT", 0, y - 14)
        rule:SetHeight(1)
        y = y - 18
        for _, item in ipairs(s[2]) do
            if item.voices then
                y = y - voiceRow(pane, item, y) * ROW_H -- a second row when voices are installed
            elseif item.choices then
                choiceRow(pane, item, y)
                y = y - ROW_H
            else
                checkbox(pane, item, y)
                y = y - ROW_H
            end
        end
        y = y - 4
    end

    -- try it: what the alert and a kill look and sound like with these settings
    -- (in the window's footer)
    local alert = W.button(pane, "Test alert", 110, 24)
    alert:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 12, 9)
    alert:SetScript("OnClick", function() ns.Alert:Test() end)
    local kill = W.button(pane, "Test kill", 110, 24)
    kill:SetPoint("LEFT", alert, "RIGHT", 8, 0)
    kill:SetScript("OnClick", function() ns.Alert:TestKill() end)
    local hint = W.label(pane, "GameFontDisableSmall")
    hint:SetPoint("LEFT", kill, "RIGHT", 12, 0)
    hint:SetText("Shows each with the settings above.")
    -- every part on screen back where it starts (the window's footer, at the right)
    local move = W.button(pane, "Reset positions", 120, 24)
    move:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -12, 9)
    move:SetScript("OnClick", function() ns.Move.ResetAll() end)
    W.tip(move, "Reset positions", "Puts every part of the addon on screen back where it starts. To move one: drag the window, the tracker or a popup; shift-drag the target buttons, the tag on your target, the alert banner, the battleground streak or the countdown. Or /mfd move reset.")
    pane:Hide()
    return pane
end

function Settings:Refresh()
    if not pane then return end
    for key, row in pairs(boxes) do
        if Settings.Get(key) then row.mark:Show() else row.mark:Hide() end
    end
    for key, bs in pairs(choices) do
        local value = Data:Settings()[key]
        for _, c in ipairs(bs.row.item.choices) do
            local b, on = bs[c[1]], c[1] == value
            if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
            if on then b.under:Show() else b.under:Hide() end
            if on then bs.row.what:SetText(c[3]) end
        end
    end
    local chosen = Settings.Voice()
    for pack, b in pairs(voices) do
        local on = pack == chosen
        if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(W.DIM[1], W.DIM[2], W.DIM[3]) end
        if on then b.under:Show() else b.under:Hide() end
    end
end
