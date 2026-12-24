-- Marked for Death - Move.lua
-- Every part of the addon on screen can be moved, and is put back where it was
-- left: the window, the tracker and the popups with a drag; the target buttons
-- and the tag on your target with a shift-drag (a click targets); and the parts
-- that let clicks through to the game (the alert banner, the battleground streak,
-- the countdown) with a shift-drag too: they take the mouse only while shift is
-- held. /mfd move reset puts everything back where it starts.
local _, ns = ...
local U, Data = ns.U, ns.Data

local Move = {}
ns.Move = Move

-- each part: key (its place in the settings) and where it starts ({ point,
-- relative point, x, y } on the screen, or a function giving one)
local SPOTS = {}
local byKey = {}
local frames = {} -- key -> the part, once built
local pending = {} -- key -> true: a secure part moved in combat, placed after it

function Move.Spot(key, default, o)
    local s = { key = key, default = default, secure = o and o.secure }
    if not byKey[key] then SPOTS[#SPOTS + 1] = s end
    byKey[key] = s
    return s
end

local function inCombat() return U.True(U.Call(_G.InCombatLockdown)) end

local function defaultOf(s)
    local d = s and s.default
    if type(d) == "function" then d = d() end
    return d
end

-- put it where it was left, else where it starts
local function put(f, key)
    local s = byKey[key]
    local pos = Data:Settings()[key]
    if not (type(pos) == "table" and pos[1]) then pos = defaultOf(s) end
    if not pos then return end
    if s and s.secure and inCombat() then pending[key] = true return end
    f:ClearAllPoints()
    if pos.to then
        f:SetPoint(pos[1], pos.to, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    else
        f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
    end
end

-- a part, once built: put where it was left
function Move.Place(f, key)
    frames[key] = f
    put(f, key)
end

-- keep where the part was dropped: by its top left corner (after a drag the game
-- anchors it by whichever corner is nearest, and a part that grows with its
-- players, like the sign-up check, should still grow down)
function Move.Save(f, key)
    local left, top = U.Num(U.Call(f.GetLeft, f)), U.Num(U.Call(f.GetTop, f))
    if left and top then
        local fs, us = U.Num(U.Call(f.GetEffectiveScale, f)), U.Num(U.Call(UIParent.GetEffectiveScale, UIParent))
        local k = (fs and us and us > 0) and fs / us or 1 -- (in the screen's units)
        Data:Settings()[key] = { "TOPLEFT", "BOTTOMLEFT", left * k, top * k }
        return
    end
    local point, _, rel, x, y = f:GetPoint(1)
    if U.Str(point) and U.Num(x) and U.Num(y) then Data:Settings()[key] = { point, rel, x, y } end
end

-- end a drag: let go, and keep where it was left
local function letGo(f, key)
    if not f.moving then return end
    f.moving = false
    f:StopMovingOrSizing()
    Move.Save(f, key)
end

-- a window or popup: drag it anywhere on it. o.shift: only with shift held (a
-- part that is clicked). o.through: clicks go through it to the game, but for a
-- shift-drag (it takes the mouse only while shift is held). (Not the target
-- buttons: secure, they have their own, in Alert.lua.)
local through = {}
local watch -- (MODIFIER_STATE_CHANGED: shift held or let go)
function Move.Drag(f, key, o)
    o = o or {}
    local shift = o.shift or o.through
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    if o.through then
        through[#through + 1] = f
        Move.Mouse(f, false)
        f:HookScript("OnShow", function(self) Move.Mouse(self, U.True(U.Call(_G.IsShiftKeyDown))) end)
        if watch then watch:RegisterEvent("MODIFIER_STATE_CHANGED") end
    else
        f:EnableMouse(true)
    end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if shift and not U.True(U.Call(_G.IsShiftKeyDown)) then return end
        self.moving = true
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self) letGo(self, key) end)
    -- hidden mid-drag (Escape, or it goes by itself): the drag ends there
    f:HookScript("OnHide", function(self) letGo(self, key) end)
end

-- after combat: the secure parts moved in it
function Move.Flush()
    for key in pairs(pending) do
        pending[key] = nil
        if frames[key] then put(frames[key], key) end
    end
end

-- back where it starts
function Move.Reset(key)
    Data:Settings()[key] = nil
    if frames[key] then put(frames[key], key) end
end
function Move.ResetAll()
    for _, s in ipairs(SPOTS) do Move.Reset(s.key) end
    ns.Print("Every part of Marked for Death is back where it starts.")
end

-- the parts clicks go through: the mouse only while shift is held (or one is
-- being dragged): as shift goes down or up, and as one shows
function Move.Mouse(f, on)
    if f.mfdMouse == on then return end
    f.mfdMouse = on
    f:EnableMouse(on)
end
function Move.Tick()
    local shift = U.True(U.Call(_G.IsShiftKeyDown))
    for _, f in ipairs(through) do Move.Mouse(f, shift or f.moving or false) end
end
watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function() Move.Tick() end)

function Move.Spots() return SPOTS end -- (for the tests)

-- /mfd move reset
function Move.Command(arg)
    if arg == "reset" then Move.ResetAll() return end
    ns.Print("Drag the window, the tracker or a popup to move it. Shift-drag the target buttons, the tag on your target, "
        .. "the alert banner, the battleground streak and the countdown. /mfd move reset puts everything back where it starts.")
end

