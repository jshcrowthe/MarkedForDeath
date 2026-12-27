-- Marked for Death - UI.lua
-- The list window (/mfd): "Killed me", "My kills" and lifetime "Stats". The
-- Alert box on a row decides whether that player sets off the alert.
-- Flat, dark, one red accent; no Blizzard frame templates.
local _, ns = ...
local U, Data = ns.U, ns.Data

local UI = {}
ns.UI = UI

local ROWS, ROW_H, WIDTH = 13, 24, 860
local TOP = 130                -- y of the first row below the frame's top
local SUB = 220                -- the second row: a group's views switch here, the view's own buttons start after it
-- The tabs: groups of views. A group with more than one view (or one marked
-- always, like Events, which will have more) switches between them in the
-- second row, and the window comes back to the one last shown in each group.
local GROUPS = {
    { "players", "Enemies", { { "marked", "Killed me" }, { "kills", "My kills" }, { "watch", "Watching" }, { "guilds", "Guilds" } } },
    { "past", "History", { { "history", "History" }, { "matchups", "Matchups" } } },
    { "social", "Friends & Guild", { { "board", "Leaderboard" }, { "bounty", "Bounties" } } },
    { "events", "Events", { { "purge", "The Purge" }, { "hunt", "Pest Control" }, { "war", "Guild War" }, { "turf", "Turf War" }, { "lms", "Last Standing" } }, always = true }, -- world PvP events
    { "stats", "Stats", { { "stats", "Stats" } } },
}
local groupOf, lastView = {}, {}
for _, g in ipairs(GROUPS) do
    lastView[g[1]] = g[3][1][1]
    for _, v in ipairs(g[3]) do groupOf[v[1]] = g[1] end
end
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local CLASS_ICONS = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"

-- colors
local BG = { 0.06, 0.06, 0.07, 1 }
local PANEL = { 0.11, 0.11, 0.13, 1 }
local LINE = { 1, 1, 1, 0.08 }
local ACCENT = { 0.80, 0.12, 0.12 }
local DIM = { 0.55, 0.55, 0.58 }
local RED, GREEN = { 1, 0.36, 0.36 }, { 0.42, 0.90, 0.48 }

-- sort = the entry field a click on the header sorts by
local COLS = {
    { key = "name", title = "Name", x = 36, w = 190, sort = "name" },
    { key = "level", title = "Lvl", x = 232, w = 28, sort = "level" },
    { key = "race", title = "Race", x = 264, w = 136, sort = "race" },
    { key = "deaths", title = "Killed me", x = 406, w = 66, sort = "deaths" },
    { key = "kills", title = "I killed", x = 476, w = 56, sort = "kills" },
    { key = "last", title = "Last", x = 536, w = 72, sort = "last" },
    { key = "zone", title = "Where", x = 612, w = 176, sort = "zone" },
}
local ALERT_X = 794

local frame, rows, tabs, heads = nil, {}, {}, {}
local views = {} -- view -> its button in the second row
local kind, offset, list = "marked", 0, {}
local filter = "" -- the search on the two lists of players
-- `list` is who killed me (or whom I killed): individuals and groups side by
-- side. A group row is { gang = <Data:Groups() group>, ... } with the fields
-- the columns sort by; under an opened group come its members,
-- { member = true, entry = <player> }.
local opened = {} -- "d|key" / "k|key" -> true while that group's members are shown
local function openKey(g) return g.kind .. "|" .. g.key end
-- Column sorting: { { key =, desc = }, ... }, most important first. Empty: the
-- list's own order (latest first). A click on a header sorts by that column
-- alone and steps it through: first direction, the other direction, unsorted.
-- A shift-click does the same step but keeps the other columns, adding this one
-- as the next tie breaker.
local sorts = {}
local TEXT_COLS = { name = true, race = true, zone = true } -- these start A to Z, numbers start high

function UI.ClickSort(key, keep)
    local at
    for i, s in ipairs(sorts) do
        if s.key == key then at = i end
    end
    local was = at and sorts[at]
    local firstDesc = not TEXT_COLS[key]
    local nxt -- nil = unsorted
    if not was then
        nxt = { key = key, desc = firstDesc }
    elseif was.desc == firstDesc then
        nxt = { key = key, desc = not firstDesc }
    end
    if keep then
        if at and nxt then sorts[at] = nxt
        elseif at then table.remove(sorts, at)
        else sorts[#sorts + 1] = nxt end
    else
        sorts = { nxt }
    end
    return sorts
end

-------------------------------------------------------------------------------
-- Widgets
-------------------------------------------------------------------------------
local function fill(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    return t
end

-- a 1 pixel outline
local function outline(f, c, a)
    local sides = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = fill(f, "BORDER", c, a)
        t:SetPoint(p[1])
        t:SetPoint(p[2])
        if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
        sides[i] = t
    end
    return sides
end

local function label(parent, font, c)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if c then fs:SetTextColor(c[1], c[2], c[3]) end
    return fs
end

local function tip(owner, title, body)
    owner:SetScript("OnEnter", function(self)
        if self.hover then self.hover(true) end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(title)
        if body then GameTooltip:AddLine(body, 0.8, 0.8, 0.8, true) end
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function(self)
        if self.hover then self.hover(false) end
        GameTooltip:Hide()
    end)
end

-- a flat button; b.hover(on) restyles it, also used by tip()
local function button(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = fill(b, "BACKGROUND", PANEL)
    b.bg:SetAllPoints()
    b.edge = outline(b, LINE)
    -- the text stays inside the button: too long, the game cuts it short ("...")
    -- and the tooltip has it whole
    b.label = label(b, "GameFontHighlightSmall")
    b.label:SetPoint("LEFT", 4, 0)
    b.label:SetPoint("RIGHT", -4, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetText(text)
    b.hover = function(on)
        if on then b.bg:SetColorTexture(0.20, 0.20, 0.23, 1) else b.bg:SetColorTexture(PANEL[1], PANEL[2], PANEL[3], 1) end
    end
    b:SetScript("OnEnter", function()
        b.hover(true)
        if b.label.IsTruncated and b.label:IsTruncated() then
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:AddLine(b.label:GetText())
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() b.hover(false); GameTooltip:Hide() end)
    return b
end

-- the items of a list ({ { key, text } }) that go with what is typed: those
-- starting with it (or a word in them starting with it) first, then any with it
-- inside. Nothing typed: all of them, as they are.
function UI.Filter(list, typed)
    typed = type(typed) == "string" and typed:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    if typed == "" then return list end
    local first, rest = {}, {}
    for _, it in ipairs(list) do
        local t = tostring(it[2] or it[1]):lower()
        local at = t:find(typed, 1, true)
        if at == 1 or (at and t:sub(at - 1, at - 1):match("[%s%p]")) then first[#first + 1] = it
        elseif at then rest[#rest + 1] = it end
    end
    for _, it in ipairs(rest) do first[#first + 1] = it end
    return first
end

-- A box to type in with a list under it, narrowed as you type: pick with a click,
-- the arrow keys and Enter, or Enter on what is typed (free: anything typed may be
-- picked, not just what is on the list). The v on the right opens the whole list.
--   source(): { { key, text } }   pick(key, text, asTyped)   o.free, o.ghost (the grey text when empty)
local COMBO_ROWS, COMBO_ROW_H = 8, 20
local function combo(parent, w, source, pick, o)
    o = o or {}
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(w, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(48)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(8, 26, 0, 0)
    local bg = fill(box, "BACKGROUND", PANEL)
    bg:SetAllPoints()
    outline(box, LINE)
    box.under = fill(box, "ARTWORK", ACCENT)
    box.under:SetPoint("BOTTOMLEFT")
    box.under:SetPoint("BOTTOMRIGHT")
    box.under:SetHeight(2)
    box.ghost = label(box, "GameFontDisableSmall")
    box.ghost:SetPoint("LEFT", 8, 0)
    box.ghost:SetText(o.ghost or "Type to search")
    box.picked = "" -- what it shows when not being typed in: the pick

    local list = CreateFrame("Frame", nil, box)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
    list:SetWidth(w)
    list:SetFrameStrata("FULLSCREEN_DIALOG") -- over the window it is in
    list:EnableMouse(true)
    local lbg = fill(list, "BACKGROUND", { 0.09, 0.09, 0.1 }, 1)
    lbg:SetAllPoints()
    outline(list, LINE)
    list:Hide()
    box.list = list
    list.rows = {}
    list.off, list.at = 0, 1
    for i = 1, COMBO_ROWS do
        local r = CreateFrame("Button", nil, list)
        r:SetHeight(COMBO_ROW_H)
        r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * COMBO_ROW_H)
        r:SetPoint("RIGHT", -1, 0)
        r.glow = fill(r, "BACKGROUND", { 1, 1, 1 }, 0.10)
        r.glow:SetAllPoints()
        r.glow:Hide()
        r.label = label(r, "GameFontHighlightSmall")
        r.label:SetPoint("LEFT", 8, 0)
        r.label:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnEnter", function() list.at = list.off + i; box.Draw() end)
        r:SetScript("OnClick", function() box.Choose(list.off + i) end)
        list.rows[i] = r
    end
    list.more = label(list, "GameFontDisableSmall")
    list.more:SetPoint("BOTTOMLEFT", 8, 4)
    list.none = label(list, "GameFontDisableSmall")
    list.none:SetPoint("TOPLEFT", 8, -5)
    list.none:SetPoint("RIGHT", -8, 0)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        local most = math.max(0, #(list.items or {}) - COMBO_ROWS)
        list.off = math.max(0, math.min(most, list.off - delta))
        box.Draw()
    end)

    function box.Draw()
        local items = list.items or {}
        for i, r in ipairs(list.rows) do
            local it = items[list.off + i]
            if it then
                r.label:SetText(it[2])
                if list.off + i == list.at then r.glow:Show() else r.glow:Hide() end
                r:Show()
            else
                r:Hide()
            end
        end
        local typed = U.Trim(box:GetText() or "") or ""
        if #items == 0 then
            list.none:SetText(o.free and typed ~= "" and ('Enter: "' .. typed .. '"') or (o.none or "Nothing to pick yet."))
            list.none:Show()
        else
            list.none:Hide()
        end
        local more = #items - list.off - COMBO_ROWS
        if more > 0 then list.more:SetText(("%d more: keep typing, or scroll"):format(more)); list.more:Show() else list.more:Hide() end
        list:SetHeight(math.max(1, math.min(#items, COMBO_ROWS)) * COMBO_ROW_H + 2 + (#items == 0 and 6 or 0) + (more > 0 and 16 or 0))
    end
    -- the list, for what is typed (all of it: nothing typed, or the v)
    function box.Open(all)
        local typed = not all and U.Trim(box:GetText() or "") or ""
        list.items = UI.Filter(source() or {}, typed)
        -- (free: what is typed may be taken as it is even when some on the list go with it)
        if o.free and typed ~= "" and #list.items > 0 then
            local same = false
            for _, it in ipairs(list.items) do
                if tostring(it[2] or it[1]):lower() == typed:lower() then same = true break end
            end
            -- (UI.Filter made a new list for what is typed: adding to it is safe)
            if not same then list.items[#list.items + 1] = { typed, ('Use "%s"'):format(typed), typed } end
        end
        list.off, list.at = 0, 1
        box.Draw()
        list:Show()
    end
    function box.Close() list:Hide() end
    -- pick the i-th on the list, or what is typed when nothing is (free)
    function box.Choose(i)
        local it = list.items and list.items[i or list.at]
        local typed = U.Trim(box:GetText() or "")
        list:Hide()
        box:ClearFocus()
        if it then
            pick(it[1], it[3] or it[2], it[3] ~= nil)
        elseif o.free and typed and typed ~= "" and typed ~= box.picked then
            pick(typed, typed)
        end
        box.ShowPick()
    end
    -- what it shows when not typed in
    function box.Set(text)
        box.picked = text or ""
        if not (box.HasFocus and box:HasFocus()) then box.ShowPick() end
    end
    function box.ShowPick()
        box:SetText(box.picked)
        if box.picked == "" then box.ghost:Show() else box.ghost:Hide() end
    end

    box:SetScript("OnEditFocusGained", function(self)
        self:SetText("") -- (type over it; Escape or clicking away puts it back)
        self.ghost:Show()
        self.Open(true)
    end)
    box:SetScript("OnEditFocusLost", function(self)
        -- (a click on the list takes the focus first: let its click land)
        local function later()
            C_Timer.After(0.2, function()
                if self.HasFocus and self:HasFocus() then return end
                if list:IsShown() and list.IsMouseOver and list:IsMouseOver() then return later() end
                list:Hide(); self.ShowPick()
            end)
        end
        later()
    end)
    box:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        if t == "" then self.ghost:Show() else self.ghost:Hide() end
        if user then self.Open(false) end
    end)
    box:SetScript("OnEnterPressed", function(self) self.Choose() end)
    box:SetScript("OnTabPressed", function(self) self.Choose() end)
    box:SetScript("OnEscapePressed", function(self) list:Hide(); self:ClearFocus(); self.ShowPick() end)
    -- the window closed (or another tab) while typing: let go of the keyboard
    box:SetScript("OnHide", function(self) list:Hide(); self:ClearFocus() end)
    if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
    box:SetScript("OnArrowPressed", function(_, key)
        local n = #(list.items or {})
        if n == 0 then return end
        if key == "DOWN" then list.at = math.min(n, list.at + 1) elseif key == "UP" then list.at = math.max(1, list.at - 1) else return end
        if list.at > list.off + COMBO_ROWS then list.off = list.at - COMBO_ROWS end
        if list.at <= list.off then list.off = list.at - 1 end
        box.Draw()
    end)

    -- the v: the whole list
    local v = CreateFrame("Button", nil, box)
    v:SetSize(22, 22)
    v:SetPoint("RIGHT", -1, 0)
    v.label = label(v, "GameFontHighlightSmall", DIM)
    v.label:SetPoint("CENTER", 0, 0)
    v.label:SetText("v")
    v:SetScript("OnClick", function()
        if list:IsShown() then list:Hide(); box:ClearFocus(); box.ShowPick() return end
        box:SetFocus() -- (which opens it)
        if not list:IsShown() then box.Open(true) end
    end)
    box.toggle = v
    return box
end

-- "Don't show again": a small grey link at the foot of a popup
local function dontShow(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(120, 14)
    b.label = label(b, "GameFontDisableSmall")
    b.label:SetPoint("CENTER", 0, 0)
    b.label:SetJustifyH("CENTER")
    b.label:SetText("Don't show again")
    b.hover = function(on)
        if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end
    end
    b:SetScript("OnEnter", function() b.hover(true) end)
    b:SetScript("OnLeave", function() b.hover(false) end)
    b:SetScript("OnClick", onClick)
    return b
end

-- shared with History.lua
ns.W = {
    combo = combo, dontShow = dontShow,
    fill = fill, outline = outline, label = label, button = button, tip = tip, WIDTH = WIDTH, SUB = SUB,
    BG = BG, PANEL = PANEL, LINE = LINE, ACCENT = ACCENT, DIM = DIM, RED = RED, GREEN = GREEN,
    SKULL = SKULL, CLASS_ICONS = CLASS_ICONS,
}

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------
local function rowTooltip(self)
    self.glow:Show()
    if self.gang then
        local g = self.gang
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(#g.names .. (g.kind == "d" and " players who killed you together" or " players you killed in one fight"))
        for _, n in ipairs(g.names) do
            local m = Data:Get(n)
            local c = m and m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
            local what = m and Data.Describe(m) or ""
            GameTooltip:AddDoubleLine(n, what, c and c.r or 1, c and c.g or 1, c and c.b or 1, 0.7, 0.7, 0.7)
        end
        GameTooltip:AddLine(("%d %s, last %s ago"):format(g.count, g.count == 1 and "time" or "times", U.Ago(g.last)),
            g.kind == "d" and 1 or 0.42, g.kind == "d" and 0.36 or 0.9, g.kind == "d" and 0.36 or 0.48)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine((opened[openKey(g)] and "Click to close" or "Click to see each player") .. ". Right-click for this group's history.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
        return
    end
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
    if c then GameTooltip:AddLine(e.name, c.r, c.g, c.b) else GameTooltip:AddLine(e.name) end
    local what = Data.Describe(e)
    if what ~= "" then GameTooltip:AddLine(what, 1, 1, 1) end
    if e.guild then GameTooltip:AddLine("<" .. e.guild .. ">", 0.6, 0.9, 0.6) end
    if e.faction then GameTooltip:AddLine(e.faction, 0.8, 0.8, 0.8) end
    if e.hp then GameTooltip:AddLine("Health " .. e.hp, 0.8, 0.8, 0.8) end
    if e.verified then
        local how = e.verifiedBy == "seen" and "seen in game" or "named by the game"
        GameTooltip:AddLine("Verified: " .. how .. " (" .. U.Ago(e.verified) .. ")", 0.4, 1, 0.4)
    else
        GameTooltip:AddLine("Not verified: added by hand and not seen yet. Check the spelling.", 1, 0.6, 0.2, true)
    end
    if e.lastSeen then
        GameTooltip:AddLine("Last seen " .. U.Ago(e.lastSeen) .. (e.seenZone and (" in " .. e.seenZone) or ""), 0.8, 0.8, 0.8)
    end
    local s = ns.Sightings.Last(e.name)
    if s and (not e.lastSeen or s.t > e.lastSeen) then
        GameTooltip:AddLine(("Seen by %s %s ago in %s"):format(s.by, U.Ago(s.t), s.z or "?"), 0.8, 0.8, 0.8)
    end
    -- the groups they were part of
    for _, kind in ipairs({ "d", "k" }) do
        local groups = Data:GroupsOf(e.name, kind)
        if #groups > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(kind == "d" and "Killed you as part of a group:" or "Killed by you along with:", 1, 0.82, 0.1)
            for n = 1, math.min(#groups, 5) do
                local g, others = groups[n], {}
                for _, name in ipairs(g.names) do
                    if U.Key(name) ~= U.Key(e.name) then others[#others + 1] = name end
                end
                GameTooltip:AddLine(("with %s  (%dx, last %s ago)"):format(table.concat(others, ", "), g.count, U.Ago(g.last)), 0.85, 0.85, 0.85, true)
            end
            if #groups > 5 then GameTooltip:AddLine("and " .. (#groups - 5) .. " more groups", 0.6, 0.6, 0.6) end
        end
    end
    if #e.log > 0 then GameTooltip:AddLine(" ") end
    for i = #e.log, math.max(1, #e.log - 7), -1 do
        local l = e.log[i]
        local what2 = l.k == "d" and "|cffff5c5ckilled you|r" or "|cff6be67ayou killed them|r"
        GameTooltip:AddLine(("%s: %s%s"):format(U.Ago(l.t), what2, l.z and (" - " .. l.z) or ""), 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click for the full history with this player", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function buildRow(i)
    local row = CreateFrame("Button", nil, frame)
    row:SetSize(WIDTH - 24, ROW_H)
    row:SetPoint("TOPLEFT", 8, -TOP - (i - 1) * ROW_H)
    if i % 2 == 0 then
        local stripe = fill(row, "BACKGROUND", { 1, 1, 1 }, 0.03)
        stripe:SetAllPoints()
    end
    row.glow = fill(row, "BORDER", ACCENT, 0.18)
    row.glow:SetAllPoints()
    row.glow:Hide()

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 10, 0)

    row.f = {}
    for _, col in ipairs(COLS) do
        local fs = label(row, "GameFontHighlightSmall")
        fs:SetPoint("LEFT", row, "LEFT", col.x, 0)
        fs:SetWidth(col.w)
        row.f[col.key] = fs
    end
    row.f.deaths:SetTextColor(RED[1], RED[2], RED[3])
    row.f.kills:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    row.f.level:SetTextColor(DIM[1], DIM[2], DIM[3])
    row.f.race:SetTextColor(DIM[1], DIM[2], DIM[3])
    row.f.last:SetTextColor(DIM[1], DIM[2], DIM[3])
    row.f.zone:SetTextColor(DIM[1], DIM[2], DIM[3])
    row:SetScript("OnEnter", rowTooltip)
    U.Call(row.RegisterForClicks, row, "LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, mouse)
        if self.gang then
            if mouse == "RightButton" then
                UI:ShowHistory(nil, self.gang)
            else
                UI.Open(self.gang, not opened[openKey(self.gang)])
                UI:Refresh()
            end
        elseif self.entry then
            UI:ShowHistory(self.entry.name)
        end
    end)
    row:SetScript("OnLeave", function(self) self.glow:Hide(); GameTooltip:Hide() end)

    -- Alert box: a filled square when this player alerts
    local chk = CreateFrame("Button", nil, row)
    chk:SetSize(16, 16)
    chk:SetPoint("LEFT", ALERT_X, 0)
    local cbg = fill(chk, "BACKGROUND", PANEL)
    cbg:SetAllPoints()
    outline(chk, { 1, 1, 1 }, 0.25)
    chk.mark = fill(chk, "ARTWORK", ACCENT)
    chk.mark:SetPoint("TOPLEFT", 3, -3)
    chk.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    chk:SetScript("OnClick", function()
        local e = row.entry
        if not e then return end
        local on = not Data:IsMarked(e.name)
        Data:SetAlert(e.name, on)
        if not on then ns.Alert:Forget(U.Key(e.name)) end
        ns.Alert:Refresh()
        UI:Refresh()
    end)
    tip(chk, "Alert when this player is nearby", "On by default for anyone who has killed you.")
    row.chk = chk

    local del = CreateFrame("Button", nil, row)
    del:SetSize(18, 18)
    del:SetPoint("RIGHT", -6, 0)
    del.label = label(del, "GameFontNormal", DIM)
    del.label:SetPoint("CENTER", 0, 1)
    del.label:SetText("x")
    del.hover = function(on)
        if on then del.label:SetTextColor(1, 0.3, 0.3) else del.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end
    end
    del:SetScript("OnClick", function()
        local e = row.entry
        if e and Data:Remove(e.name) then
            ns.Print("Removed " .. e.name .. ".")
            ns.Alert:Forget(U.Key(e.name))
            ns.Alert:Refresh()
            UI:Refresh()
        end
    end)
    tip(del, "Remove", "Removes this player from the list. The history and lifetime stats are kept.")
    row.del = del
    return row
end

-------------------------------------------------------------------------------
-- Stats tab: tiles for the numbers, lines for the names
-------------------------------------------------------------------------------
local STAT_SCOPES = { { "w", "World PvP" }, { "b", "Battlegrounds" }, { "all", "Total" } }
local statScope = "all"
local TILES = {
    { "Honorable kills", GREEN }, { "Killing blows" }, { "Crimes", { 1, 0.6, 0.2 } }, { "Deaths", RED }, { "Kills per death" },
    { "Best streak" }, { "Won outnumbered" }, { "Different players killed" }, { "Different players who killed you" }, { "Revenge kills" },
}
local TILE_COLS = 5
local TILE_TITLES = { ["Different players killed"] = "Players killed", ["Different players who killed you"] = "Killed by" }
local LINES = { "Recorded by the addon", "Nemesis", "Favorite prey", "Best hunting ground", "Deadliest zone", "Battle buddies" }
local LINE_NOTES = {
    ["Battle buddies"] = "players who attacked your kills",
}
-- what a tile's number is, for each of the three views
local TILE_TIPS = {
    ["Honorable kills"] = {
        w = "World Honorable Kills, all time: the game's own count (Achievements, Statistics tab).",
        b = "Battleground Honorable Kills, all time: the game's own count. Most are somebody else's kills, so kills per death here goes by killing blows.",
        all = "Total Honorable Kills, all time: the game's own count (Achievements, Statistics tab).",
    },
    ["Killing blows"] = {
        w = "Kills where the last hit was yours, since the addon was installed (the game's own count for the world includes mobs).",
        b = "Battleground Killing Blows, all time: the game's own count.",
        all = "World PvP killing blows recorded by the addon plus the game's battleground killing blows.",
    },
    ["Deaths"] = {
        w = "Deaths to other players outside battlegrounds, all time: the game's total less its battleground deaths.",
        b = "Deaths in battlegrounds, all time: the game's count for each battleground, added up.",
        all = "Total deaths from other players, all time: the game's own count.",
    },
    ["Kills per death"] = {
        w = "World kills, crimes included, per world death.",
        b = "Battleground killing blows per battleground death.",
        all = "World kills (crimes included) and battleground killing blows, per death, over all your characters (the leaderboard has the one you are on).",
    },
    ["Best streak"] = { all = "Most kills in a row without dying (killing blows, in battlegrounds). Recorded by the addon." },
    ["Won outnumbered"] = { all = "Fights won against more enemy players than you had on your side. Recorded by the addon." },
    ["Different players killed"] = { all = "Recorded by the addon." },
    ["Different players who killed you"] = { all = "Different players who have killed you. Recorded by the addon." },
    ["Crimes"] = { all = "Dishonorable kills: of players so far below your level that they gave no honor (gray to you). Recorded by the addon when the killing blow was yours, or a groupmate's in a fight you were in: the game sends no honor message for these." },
    ["Revenge kills"] = { all = "Kills of players who had killed you. Recorded by the addon." },
}

local function buildStats()
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", 12, -80)
    pane:SetPoint("BOTTOMRIGHT", -12, 44)
    pane.values = {}
    local gap = 10
    local tw = (WIDTH - 24 - gap * (TILE_COLS - 1)) / TILE_COLS
    for i, t in ipairs(TILES) do
        local tile = CreateFrame("Frame", nil, pane)
        tile:SetSize(tw, 74)
        tile:SetPoint("TOPLEFT", ((i - 1) % TILE_COLS) * (tw + gap), -24 - math.floor((i - 1) / TILE_COLS) * 84)
        local bg = fill(tile, "BACKGROUND", PANEL)
        bg:SetAllPoints()
        outline(tile, LINE)
        local value = label(tile, i <= TILE_COLS and "GameFontNormalHuge" or "GameFontNormalLarge", t[2] or { 1, 1, 1 })
        value:SetPoint("TOPLEFT", 12, -12)
        value:SetPoint("RIGHT", -8, 0)
        local name = label(tile, "GameFontHighlightSmall", DIM)
        name:SetPoint("BOTTOMLEFT", 12, 10)
        name:SetPoint("RIGHT", -8, 0)
        name:SetText(TILE_TITLES[t[1]] or t[1])
        pane.values[t[1]] = value
        tile:EnableMouse(true)
        tile:SetScript("OnEnter", function(self)
            local tips = TILE_TIPS[t[1]] or {}
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(TILE_TITLES[t[1]] or t[1])
            GameTooltip:AddLine(tips[statScope] or tips.all or "", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    for i, name in ipairs(LINES) do
        local y = -200 - (i - 1) * 23
        local sep = fill(pane, "BORDER", LINE)
        sep:SetPoint("TOPLEFT", 0, y + 8)
        sep:SetPoint("TOPRIGHT", 0, y + 8)
        sep:SetHeight(1)
        -- each text is centred between this line's rule and the next
        local mid = y + 8 - 23 / 2
        local l = label(pane, "GameFontHighlight", DIM)
        l:SetPoint("LEFT", pane, "TOPLEFT", 12, mid)
        l:SetText(name)
        local v = label(pane, "GameFontHighlight")
        v:SetPoint("LEFT", pane, "TOPLEFT", 220, mid)
        v:SetWidth(LINE_NOTES[name] and 330 or WIDTH - 24 - 224)
        if LINE_NOTES[name] then
            local note = label(pane, "GameFontDisableSmall")
            note:SetPoint("LEFT", pane, "TOPLEFT", 560, mid)
            note:SetWidth(WIDTH - 24 - 564)
            note:SetText(LINE_NOTES[name])
        end
        pane.values[name] = v
    end
    return pane
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------
ns.Move.Spot("windowPos", { "CENTER", "CENTER", 0, 0 })
local function build()
    frame = CreateFrame("Frame", "MarkedForDeathFrame", UIParent)
    frame:SetSize(WIDTH, TOP + ROWS * ROW_H + 50)
    ns.Move.Place(frame, "windowPos")
    frame:SetFrameStrata("DIALOG")
    ns.Move.Drag(frame, "windowPos")
    frame:Hide()
    table.insert(UISpecialFrames, "MarkedForDeathFrame") -- Escape closes it

    local bg = fill(frame, "BACKGROUND", BG)
    bg:SetAllPoints()
    outline(frame, { 0, 0, 0 }, 1)

    -- title bar
    local bar = fill(frame, "BORDER", PANEL)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(34)
    local accent = fill(frame, "ARTWORK", ACCENT)
    accent:SetPoint("TOPLEFT", bar, "BOTTOMLEFT")
    accent:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT")
    accent:SetHeight(2)
    local skull = frame:CreateTexture(nil, "ARTWORK")
    skull:SetSize(20, 20)
    skull:SetPoint("TOPLEFT", 12, -8)
    skull:SetTexture(SKULL)
    local title = label(frame, "GameFontNormalLarge", { 1, 1, 1 })
    title:SetPoint("LEFT", skull, "RIGHT", 8, 0)
    title:SetText("Marked for Death")
    frame.summary = label(frame, "GameFontHighlightSmall", DIM)
    frame.summary:SetPoint("LEFT", title, "RIGHT", 16, -1)
    frame.summary:SetPoint("RIGHT", frame, "RIGHT", -192, 0)

    local close = button(frame, "x", 22, 22)
    close:SetPoint("TOPRIGHT", -7, -7)
    close:SetScript("OnClick", function() frame:Hide() end)
    local mini = button(frame, "Compact", 70, 22)
    mini:SetPoint("RIGHT", close, "LEFT", -6, 0)
    mini:SetScript("OnClick", function() ns.Compact:Toggle() end)
    tip(mini, "Compact tracker", "Shows or hides the small on-screen tracker: kills and deaths this session and today.")
    local gear = button(frame, "Settings", 70, 22)
    gear:SetPoint("RIGHT", mini, "LEFT", -6, 0)
    gear:SetScript("OnClick", function() UI:ShowSettings() end)
    tip(gear, "Settings", "Sound, screen flash, chat lines and kill announcements.")

    -- tabs, one per group: the active one is lit and underlined
    local function show(view)
        kind, offset, sorts = view, 0, {}
        UI:Refresh()
    end
    for i, g in ipairs(GROUPS) do
        local b = button(frame, g[2], 124, 24)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 128, -44) -- (clear of the search box at the right)
        b.title = g[2]
        b.under = fill(b, "ARTWORK", ACCENT)
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        b:SetScript("OnClick", function() show(lastView[g[1]]) end)
        tabs[g[1]] = b
        -- its views, in the second row (only when there are two, or always)
        if #g[3] > 1 or g.always then
            for j, v in ipairs(g[3]) do
                local vb = button(frame, v[2], 100, 22)
                vb:SetPoint("TOPLEFT", 12 + (j - 1) * 104, -72)
                vb.title = v[2]
                vb.under = fill(vb, "ARTWORK", ACCENT)
                vb.under:SetPoint("BOTTOMLEFT")
                vb.under:SetPoint("BOTTOMRIGHT")
                vb.under:SetHeight(2)
                vb:SetScript("OnClick", function() show(v[1]) end)
                vb.group = g[1]
                views[v[1]] = vb
            end
        end
    end
    -- between the switch and the view's own buttons (on the views that have some)
    frame.divider = fill(frame, "BORDER", LINE)
    frame.divider:SetPoint("TOPLEFT", 12 + SUB - 10, -72)
    frame.divider:SetSize(1, 22)
    frame.nodivider = { players = true, events = true } -- (the events have their buttons lower down)

    -- One search box for every tab with a list, always in the same place: at
    -- the right of the tab row. What it searches depends on the tab.
    local find = CreateFrame("EditBox", "MarkedForDeathSearch", frame)
    find:SetSize(180, 24)
    find:SetPoint("TOPRIGHT", -12, -44)
    find:SetAutoFocus(false)
    find:SetMaxLetters(48)
    find:SetFontObject("GameFontHighlightSmall")
    find:SetTextInsets(8, 24, 0, 0)
    local fbg = fill(find, "BACKGROUND", PANEL)
    fbg:SetAllPoints()
    outline(find, LINE)
    find.ghost = label(find, "GameFontDisableSmall")
    find.ghost:SetPoint("LEFT", 8, 0)
    find:SetScript("OnTextChanged", function(self, user)
        local t = self:GetText() or ""
        if t == "" then self.ghost:Show(); self.wipe:Hide() else self.ghost:Hide(); self.wipe:Show() end
        if user then UI.Search(t) end
    end)
    find:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    find:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        UI.Search("")
        UI:SyncSearch()
    end)
    -- an x inside the box, there whenever something is typed
    local wipe = CreateFrame("Button", nil, find)
    wipe:SetSize(18, 18)
    wipe:SetPoint("RIGHT", -3, 0)
    wipe.label = label(wipe, "GameFontNormal", DIM)
    wipe.label:SetPoint("CENTER", 0, 1)
    wipe.label:SetText("x")
    wipe.hover = function(on)
        if on then wipe.label:SetTextColor(1, 0.3, 0.3) else wipe.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end
    end
    wipe:SetScript("OnClick", function()
        find:ClearFocus()
        UI.Search("")
        UI:SyncSearch()
    end)
    tip(wipe, "Clear the search")
    wipe:Hide()
    find.wipe = wipe
    frame.find = find

    -- column headers: click to sort, click again to reverse
    local head = CreateFrame("Frame", nil, frame)
    head:SetSize(WIDTH - 24, 20)
    head:SetPoint("TOPLEFT", 8, -TOP + 22)
    local rule = fill(head, "BORDER", LINE)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    for _, col in ipairs(COLS) do
        local h = CreateFrame("Button", nil, head)
        h:SetSize(col.w, 20)
        h:SetPoint("LEFT", head, "LEFT", col.x, 0)
        h.label = label(h, "GameFontNormalSmall", DIM)
        h.label:SetPoint("LEFT")
        h.label:SetWidth(0) -- as wide as its text, so the arrow sits right after it
        h.arrow = h:CreateTexture(nil, "OVERLAY")
        h.arrow:SetSize(14, 14)
        h.arrow:SetPoint("LEFT", h.label, "RIGHT", 0, -1)
        h.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
        h.arrow:Hide()
        h.order = label(h, "GameFontDisableSmall")
        h.order:SetPoint("LEFT", h.arrow, "RIGHT", -3, 0)
        h.col = col
        h:SetScript("OnClick", function()
            UI.ClickSort(col.sort, IsShiftKeyDown())
            offset = 0
            UI:Refresh()
        end)
        h:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Click to sort, again to reverse, again to clear")
            GameTooltip:AddLine("Shift-click to also sort by this column", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        heads[#heads + 1] = h
    end
    local ah = label(head, "GameFontNormalSmall", DIM)
    ah:SetPoint("LEFT", head, "LEFT", ALERT_X - 6, 0)
    ah:SetText("Alert")
    frame.head = head

    for i = 1, ROWS do rows[i] = buildRow(i) end

    frame.empty = label(frame, "GameFontDisableLarge")
    frame.empty:SetPoint("CENTER", 0, 10)
    frame.empty:SetJustifyH("CENTER")

    -- scrollbar: shows where you are; the mouse wheel scrolls
    local track = CreateFrame("Frame", nil, frame)
    track:SetPoint("TOPRIGHT", -6, -TOP)
    track:SetSize(4, ROWS * ROW_H)
    local tbg = fill(track, "BACKGROUND", { 1, 1, 1 }, 0.05)
    tbg:SetAllPoints()
    frame.thumb = fill(track, "ARTWORK", { 1, 1, 1 }, 0.30)
    frame.thumb:SetWidth(4)
    frame.track = track

    frame.stats = buildStats()
    frame.history = ns.History:Build(frame)
    frame.matchups = ns.Matchups:Build(frame)
    frame.board = ns.Board:Build(frame)
    frame.bounty = ns.Bounty:Build(frame)
    frame.watch = ns.Watch:Build(frame)
    frame.guilds = ns.Guilds:Build(frame)
    frame.purge = ns.Purge:Build(frame)
    frame.settings = ns.Settings:Build(frame)

    -- footer: a player's name, on the Watching view (with the Watch button:
    -- Enter does the same) and on Bounties (Bounty.lua puts its buttons beside
    -- it). While typing, the enemy players seen this session are offered above
    -- the box: click one, or Tab to take the first.
    local foot = fill(frame, "BORDER", LINE)
    foot:SetPoint("BOTTOMLEFT", 1, 42)
    foot:SetPoint("BOTTOMRIGHT", -1, 42)
    foot:SetHeight(1)

    local box = CreateFrame("EditBox", "MarkedForDeathAddBox", frame)
    box:SetSize(200, 24)
    box:SetPoint("BOTTOMLEFT", 12, 9)
    box:SetAutoFocus(false)
    box:SetMaxLetters(48)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetTextInsets(8, 8, 0, 0)
    local bbg = fill(box, "BACKGROUND", PANEL)
    bbg:SetAllPoints()
    box.edge = outline(box, LINE)
    box.ghost = label(box, "GameFontDisableSmall")
    box.ghost:SetPoint("LEFT", 8, 0)
    box.ghost:SetText("Player name")
    local add = button(frame, "Watch", 80, 24)
    add:SetPoint("LEFT", box, "RIGHT", 6, 0)
    tip(add, "Watch", "Alerts you when this player is in sight, like someone who killed you. Only you: nothing is sent to friends or guild, and it does not run out. It is not a kill or a death: Killed me and My kills only hold real ones.")

    -- suggestions
    local SUGGEST = 6
    local pop = CreateFrame("Frame", nil, frame)
    pop:SetSize(360, SUGGEST * 22 + 26)
    pop:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 4)
    pop:SetFrameLevel((frame:GetFrameLevel() or 1) + 30)
    pop:EnableMouse(true)
    local pbg = fill(pop, "BACKGROUND", { 0.09, 0.09, 0.11 }, 1)
    pbg:SetAllPoints()
    outline(pop, ACCENT, 0.7)
    pop.title = label(pop, "GameFontDisableSmall")
    pop.title:SetPoint("TOPLEFT", 8, -6)
    pop.rows = {}
    pop:Hide()

    local function text() return U.Trim(box:GetText() or "") end
    local function addName(name)
        box:SetText("")
        box:ClearFocus()
        pop:Hide()
        ns.Verify:Add(name)
    end
    -- a suggestion picked: into the box, to choose what to do with them
    local function pick(name)
        box:SetText(name)
        box.ghost:Hide()
        pop:Hide()
    end
    local function suggest()
        local typed = text()
        local found = ns.Verify:Suggest(typed, "", SUGGEST)
        pop.found = found
        if #found == 0 then pop:Hide() return end
        pop.title:SetText(typed == "" and "Enemy players seen recently - click to pick" or "Matching players - click to pick, Tab to fill in")
        pop:SetHeight(#found * 22 + 26)
        local now = GetTime()
        for n = 1, SUGGEST do
            local r, sg = pop.rows[n], found[n]
            if sg then
                local c = sg.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[sg.class]
                r.player = sg
                r.name:SetText(sg.name)
                if c then r.name:SetTextColor(c.r, c.g, c.b) else r.name:SetTextColor(1, 1, 1) end
                local bits = {}
                if sg.level then bits[#bits + 1] = "Lvl " .. sg.level end
                if sg.race then bits[#bits + 1] = sg.race end
                if sg.t then
                    local ago = now - sg.t
                    bits[#bits + 1] = ago < 60 and "just now" or (math.floor(ago / 60) .. "m ago")
                else
                    bits[#bits + 1] = "on your list"
                end
                r.info:SetText(table.concat(bits, "  "))
                r:Show()
            else
                r:Hide()
            end
        end
        pop:Show()
    end
    for n = 1, SUGGEST do
        local r = CreateFrame("Button", nil, pop)
        r:SetSize(356, 22)
        r:SetPoint("TOPLEFT", 2, -22 - (n - 1) * 22)
        r.glow = fill(r, "BORDER", ACCENT, 0.25)
        r.glow:SetAllPoints()
        r.glow:Hide()
        r.name = label(r, "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 8, 0)
        r.name:SetWidth(170)
        r.info = label(r, "GameFontHighlightSmall", DIM)
        r.info:SetPoint("LEFT", 182, 0)
        r.info:SetWidth(170)
        r:SetScript("OnEnter", function(self) self.glow:Show() end)
        r:SetScript("OnLeave", function(self) self.glow:Hide() end)
        r:SetScript("OnClick", function(self)
            if self.player then pick(self.player.name) end
        end)
        pop.rows[n] = r
    end

    local function submit()
        local name = text()
        if name == "" then -- nothing typed: the player I have targeted
            local t = ns.Track:Describe("target")
            name = t and t.name or ""
        end
        if name == "" then return end
        addName(name)
    end
    box:SetScript("OnEnterPressed", function(self)
        if kind == "watch" then submit() else self:ClearFocus() end -- on Bounties: pick a button
    end)
    -- Tab: the first suggestion's name goes into the box
    box:SetScript("OnTabPressed", function(self)
        local top = pop:IsShown() and pop.found and pop.found[1]
        if top then
            self:SetText(top.name)
            self.ghost:Hide()
            suggest()
        end
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); pop:Hide() end)
    box:SetScript("OnEditFocusGained", function(self)
        for _, t in ipairs(self.edge) do t:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1) end
        self.ghost:Hide()
        suggest()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        for _, t in ipairs(self.edge) do t:SetColorTexture(LINE[1], LINE[2], LINE[3], LINE[4]) end
        if text() == "" then self.ghost:Show() end
        -- after the click that took the focus has landed (it may be on a suggestion)
        C_Timer.After(0.2, function()
            if not self:HasFocus() then pop:Hide() end
        end)
    end)
    box:SetScript("OnTextChanged", function(self, user)
        if (self:GetText() or "") ~= "" then self.ghost:Hide() end
        if user then suggest() end
    end)
    add:SetScript("OnClick", submit)
    frame:HookScript("OnHide", function() pop:Hide() end) -- (after Move.Drag's: both run)

    local hint = label(frame, "GameFontDisableSmall")
    hint:SetPoint("LEFT", add, "RIGHT", 12, 0)
    hint:SetPoint("RIGHT", frame, "RIGHT", -12, 0) -- cut off at the edge, never past it
    hint:SetText("Click the box to pick from enemies seen recently.")

    hint:Hide() -- (no room beside the bounty buttons)
    frame.adding = { box, add } -- only on the Bounties view
    UI.NameBox = box

    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        if kind == "history" then ns.History:Scroll(delta) return end
        if kind == "board" then ns.Board:Scroll(delta) return end
        if kind == "bounty" then ns.Bounty:Scroll(delta) return end
        if kind == "watch" then ns.Watch:Scroll(delta) return end
        if kind == "guilds" then ns.Guilds:Scroll(delta) return end
        offset = math.max(0, math.min(offset - delta * 3, math.max(0, #list - ROWS)))
        UI:Refresh()
    end)
end

-------------------------------------------------------------------------------
-- Refresh
-------------------------------------------------------------------------------
-- what a column sorts by
local function sortValue(e, key)
    if key == "last" then return (kind == "kills" and e.lastKill or e.lastDeath) or 0 end
    if key == "zone" then return ((kind == "kills" and e.killZone or e.deathZone) or ""):lower() end
    if key == "name" or key == "race" then return (e[key] or ""):lower() end
    return e[key] or 0
end

local function sortList()
    if #sorts == 0 then return end
    local rank = {} -- ties keep the list's own order (table.sort is not stable)
    for i, e in ipairs(list) do rank[e] = i end
    table.sort(list, function(a, b)
        for _, s in ipairs(sorts) do
            local va, vb = sortValue(a, s.key), sortValue(b, s.key)
            if va ~= vb then
                if s.desc then return va > vb end
                return va < vb
            end
        end
        return rank[a] < rank[b]
    end)
end
UI.SortList = function(l, k) list, kind = l, k or kind; sortList(); return list end -- tests

local function classIcon(tex, class)
    local c = class and _G.CLASS_ICON_TCOORDS and _G.CLASS_ICON_TCOORDS[class]
    if c then
        tex:SetTexture(CLASS_ICONS)
        tex:SetTexCoord(c[1], c[2], c[3], c[4])
        tex:SetAlpha(1)
    else
        tex:SetTexture(SKULL)
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetAlpha(0.35)
    end
end

-- Who killed me (or whom I killed), flat: one row per group (players who
-- killed me together / whom I killed in one fight) and one per individual.
-- A player has a row of their own when they did it alone at least once, or
-- are on the list without being in any group; someone who only ever turns up
-- in groups is found inside those. Latest first. A group row carries the
-- fields the columns sort by, so sorting treats it like any other row.
function UI.WithGroups(players, tab)
    local d = tab ~= "kills"
    local G, k = Data:Groups(), d and "d" or "k"
    local out = {}
    -- groups first: at the same time a group sits above an individual
    for _, g in ipairs(G[k]) do
        out[#out + 1] = {
            gang = g, name = table.concat(g.names, ", "), deaths = d and g.count or 0, kills = d and 0 or g.count,
            lastDeath = d and g.last or nil, lastKill = (not d) and g.last or nil,
            deathZone = d and g.zone or nil, killZone = (not d) and g.zone or nil,
        }
    end
    for _, e in ipairs(players) do
        local key = U.Key(e.name)
        if G.solo[k][key] or not G.grouped[k][key] then out[#out + 1] = e end
    end
    local field, rank = d and "lastDeath" or "lastKill", {}
    for i, it in ipairs(out) do rank[it] = i end
    table.sort(out, function(a, b)
        local ta, tb = a[field] or a.added or 0, b[field] or b.added or 0
        if ta ~= tb then return ta > tb end
        return rank[a] < rank[b]
    end)
    return out
end

-- The members of every opened group, put under it (after sorting, so they stay there)
function UI.Expand(rows)
    local out = {}
    for _, it in ipairs(rows) do
        out[#out + 1] = it
        if it.gang and opened[openKey(it.gang)] then
            for _, n in ipairs(it.gang.names) do
                -- someone removed from the list since: their name, no numbers
                out[#out + 1] = { member = true, entry = Data:Get(n) or { name = n, deaths = 0, kills = 0, log = {}, verified = true, gone = true } }
            end
        end
    end
    return out
end
function UI.Open(g, on) opened[openKey(g)] = on or nil end

-- Opens the History tab narrowed to one player, to one group, or to everything
function UI:ShowHistory(name, group)
    if not frame then build() end
    frame:Show()
    kind = "history"
    ns.History:Search(name or "", group)
    self:Refresh()
end

-- What the search box holds on each tab that has one
local SEARCH_HINT = { marked = "Search player", kills = "Search player", history = "Search player or zone", board = "Search player or class" }

local function searchText()
    if kind == "history" then return (select(2, ns.History.Get())) end
    if kind == "board" then return ns.Board.SearchText() end
    return filter
end

-- typed into the search box: narrows the tab that is showing
function UI.Search(text)
    text = U.Trim(text or "")
    if kind == "history" then ns.History:Type(text) return end
    if kind == "board" then ns.Board:Search(text) return end
    filter, offset = text, 0
    UI:Refresh()
end

-- the box shows the search of the tab that is showing (not while being typed in)
function UI:SyncSearch()
    local box = frame and frame.find
    if not box then return end
    if not SEARCH_HINT[kind] then box:Hide() return end
    box:Show()
    box.ghost:SetText(SEARCH_HINT[kind])
    if U.True(U.Call(box.HasFocus, box)) then return end
    local want = searchText() or ""
    if (box:GetText() or "") ~= want then box:SetText(want) end
    if want == "" then box.ghost:Show(); box.wipe:Hide() else box.ghost:Hide(); box.wipe:Show() end
end

-- The rows of a player list that match a search: a player by name, a group
-- when any of its players does.
function UI.Filtered(rows, text)
    text = U.Trim(text or ""):lower()
    if text == "" then return rows end
    local out = {}
    for _, it in ipairs(rows) do
        if it.name and it.name:lower():find(text, 1, true) then out[#out + 1] = it end
    end
    return out
end

function UI:ShowSettings()
    if not frame then build() end
    frame:Show()
    kind = "settings"
    self:Refresh()
end

UI.SUB, UI.GROUPS = SUB, GROUPS

function UI:ShowWatch()
    if not frame then build() end
    frame:Show()
    kind = "watch"
    self:Refresh()
end

function UI:ShowGuilds()
    if not frame then build() end
    frame:Show()
    kind = "guilds"
    self:Refresh()
end

function UI:ShowBounties()
    if not frame then build() end
    frame:Show()
    kind = "bounty"
    self:Refresh()
end

-- the Purge tab (or, for a race hunt or kind "hunt", the Race Hunt tab), showing this one
function UI:ShowPurge(id, which)
    if not frame then build() end
    frame:Show()
    if id then ns.Purge.Select(id) end
    kind = ns.Purge.KINDS[which or ""] and which or ns.Purge.Kind(id and ns.Purge.Get(id)) -- each kind is on its own tab
    self:Refresh()
end

function UI:ShowBoard()
    if not frame then build() end
    frame:Show()
    kind = "board"
    self:Refresh()
end

function UI:Refresh()
    ns.Compact:Refresh()
    ns.Alert:TargetChanged() -- the list changed: so may the tag on my target
    if not frame or not frame:IsShown() then return end
    local listing = kind == "marked" or kind == "kills"
    list = listing and UI.Filtered(UI.WithGroups(Data:List(kind), kind), filter) or {}
    self:SyncSearch()
    -- the name box: for a watch (with its button) and for a bounty
    local box, add = frame.adding[1], frame.adding[2]
    if kind == "watch" or kind == "bounty" then box:Show() else box:Hide() end
    if kind == "watch" then add:Show() else add:Hide() end
    sortList()
    list = UI.Expand(list)
    offset = math.max(0, math.min(offset, math.max(0, #list - ROWS)))

    local marked, deaths, kills = Data:Totals()
    frame.summary:SetText(("%d alerting   |cffff5c5c%d %s|r   |cff6be67a%d %s|r"):format(marked,
        deaths, deaths == 1 and "death" or "deaths", kills, kills == 1 and "kill" or "kills"))

    local counts = { marked = #Data:List("marked"), kills = #Data:List("kills"), history = #Data.db.history, bounty = ns.Bounty:Count(), watch = ns.Bounty:Count("w"), guilds = #Data:Guilds(),
    }
    for k in pairs(ns.Purge.KINDS) do
        local n = ns.Purge.OnCount(nil, k)
        counts[k] = n > 0 and n or nil
    end
    local group = groupOf[kind]
    if group then lastView[group] = kind end
    for k, b in pairs(tabs) do
        local on = k == group
        if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end
        if on then b.under:Show() else b.under:Hide() end
    end
    local switching = false
    for v, b in pairs(views) do
        local on = v == kind
        b.label:SetText(counts[v] and (b.title .. "  " .. counts[v]) or b.title)
        if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(DIM[1], DIM[2], DIM[3]) end
        if on then b.under:Show() else b.under:Hide() end
        if b.group == group then b:Show(); switching = true else b:Hide() end
    end
    if switching and not frame.nodivider[group] then frame.divider:Show() else frame.divider:Hide() end

    for _, h in ipairs(heads) do
        local title = h.col.title
        if h.col.key == "last" then title = kind == "kills" and "Last kill" or "Last death" end
        if h.col.key == "zone" then title = kind == "kills" and "Killed at" or "Died at" end
        local at, on
        for n, srt in ipairs(sorts) do
            if srt.key == h.col.sort then at, on = n, srt end
        end
        h.label:SetText(title)
        if on then
            h.label:SetTextColor(1, 1, 1)
            -- the arrow points down for high to low / Z to A, flipped for the reverse
            if on.desc then h.arrow:SetTexCoord(0, 1, 0, 1) else h.arrow:SetTexCoord(0, 1, 1, 0) end
            h.arrow:Show()
            h.order:SetText(#sorts > 1 and at or "")
        else
            h.label:SetTextColor(DIM[1], DIM[2], DIM[3])
            h.arrow:Hide()
            h.order:SetText("")
        end
    end

    frame.stats:Hide()
    frame.history:Hide()
    frame.matchups:Hide()
    frame.board:Hide()
    frame.bounty:Hide()
    frame.watch:Hide()
    frame.guilds:Hide()
    frame.purge:Hide()
    frame.settings:Hide()
    if listing then frame.head:Show() else frame.head:Hide() end
    if kind == "stats" then
        ns.Life:Read()
        frame.stats:Show()
        if not frame.stats.scopes then
            -- (the sub menu's buttons come from History.lua, loaded after this file)
            frame.stats.scopes = ns.W.choice(frame.stats, STAT_SCOPES, 0, 110, function(key)
                statScope = key
                UI:Refresh()
            end)
        end
        ns.W.setActive(frame.stats.scopes, statScope)
        for _, l in ipairs(Data:Stats(statScope)) do
            local fs = frame.stats.values[l[1]]
            if fs then fs:SetText(tostring(l[2])) end
        end
    elseif kind == "matchups" then
        frame.matchups:Show()
        ns.Matchups:Refresh()
    elseif kind == "history" then
        frame.history:Show()
        ns.History:Refresh()
    elseif kind == "settings" then
        frame.settings:Show()
        ns.Settings:Refresh()
    elseif kind == "board" then
        ns.Life:Read()
        frame.board:Show()
        ns.Board:Refresh()
    elseif kind == "bounty" then
        frame.bounty:Show()
        ns.Bounty:Refresh()
    elseif kind == "watch" then
        frame.watch:Show()
        ns.Watch:Refresh()
    elseif kind == "guilds" then
        frame.guilds:Show()
        ns.Guilds:Refresh()
    elseif ns.Purge.KINDS[kind] then -- (one view for every kind of event: it shows the one picked)
        ns.Purge.SetKind(kind)
        frame.purge:Show()
        ns.Purge:Refresh()
    end

    if listing and #list == 0 then
        frame.empty:SetText(filter ~= "" and "Nobody matches that search." or kind == "kills" and "No kills yet.\nGo and fix that." or "Nobody has killed you yet.\nTo be alerted about someone else, add them on Watching.")
        frame.empty:Show()
    else
        frame.empty:Hide()
    end

    -- scrollbar thumb
    if listing and #list > ROWS then
        local h = ROWS * ROW_H
        local th = math.max(18, h * ROWS / #list)
        frame.thumb:ClearAllPoints()
        frame.thumb:SetPoint("TOP", frame.track, "TOP", 0, -(h - th) * offset / (#list - ROWS))
        frame.thumb:SetHeight(th)
        frame.track:Show()
    else
        frame.track:Hide()
    end

    local now = time()
    for i, row in ipairs(rows) do
        local e = list[offset + i]
        local inside = e and e.member or false
        if inside then e = e.entry end
        local g = e and e.gang or nil
        row.gang = g
        if g then
            -- a group: who, how often together, when and where last
            row.entry = nil
            row.icon:SetTexture(SKULL)
            row.icon:SetTexCoord(0, 1, 0, 1)
            row.icon:SetAlpha(1)
            local names = {}
            for _, n in ipairs(g.names) do
                local m = Data:Get(n)
                local c = m and m.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
                names[#names + 1] = c and ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, n) or n
            end
            row.f.name:SetWidth(COLS[3].x + COLS[3].w - COLS[1].x) -- across name, level and race
            row.f.name:SetText((opened[openKey(g)] and "|cffffd11a-  Group of " or "|cffffd11a+  Group of ") .. #g.names .. "|r   " .. table.concat(names, ", "))
            row.f.name:SetTextColor(1, 1, 1)
            row.f.level:SetText("")
            row.f.race:SetText("")
            row.f.deaths:SetText(g.kind == "d" and g.count or "")
            row.f.kills:SetText(g.kind == "k" and g.count or "")
            row.f.last:SetText(U.Ago(g.last, now) .. (U.Ago(g.last, now) == "now" and "" or " ago"))
            row.f.zone:SetText(g.zone or "")
            row.chk:Hide()
            row.del:Hide()
            row:Show()
        else
            row.entry = e
            row.f.name:SetWidth(COLS[1].w)
            row.chk:Show()
            row.del:Show()
        end
        if g then
            -- drawn above
        elseif e then
            local c = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
            classIcon(row.icon, e.class)
            local groups = #Data:GroupsOf(e.name, kind == "kills" and "k" or "d")
            row.f.name:SetText((inside and "        " or "") .. (e.verified and e.name or (e.name .. " |cffff9933(unverified)|r"))
                .. (groups > 0 and ("  |cff8c8c94+" .. groups .. (groups == 1 and " group" or " groups") .. "|r") or ""))
            if c then row.f.name:SetTextColor(c.r, c.g, c.b) else row.f.name:SetTextColor(1, 1, 1) end
            row.f.level:SetText(e.level and tostring(e.level) or "?")
            row.f.race:SetText(e.race or "")
            row.f.deaths:SetText(e.deaths > 0 and e.deaths or "|cff555558-|r")
            row.f.kills:SetText(e.kills > 0 and e.kills or "|cff555558-|r")
            local last = kind == "kills" and e.lastKill or e.lastDeath
            row.f.last:SetText(last and (U.Ago(last, now) .. (U.Ago(last, now) == "now" and "" or " ago")) or "")
            row.f.zone:SetText((kind == "kills" and e.killZone or e.deathZone) or "")
            if Data:IsMarked(e.name) then row.chk.mark:Show() else row.chk.mark:Hide() end
            if e.gone then row.chk:Hide(); row.del:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
end

function UI:Toggle()
    if not frame then build() end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        self:Refresh()
    end
end
