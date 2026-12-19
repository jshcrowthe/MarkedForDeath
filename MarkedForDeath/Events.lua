-- Marked for Death - Events.lua
-- World PvP events (the Events tab). A player takes part in at most one event
-- at a time, of any kind: each kind registers here, and checks before letting
-- the player into one.
local _, ns = ...

local Events = { kinds = {} }
ns.Events = Events

-- kind = { name = "The Purge", Mine = function() return event, "Dara Quill's Purge" end }
-- (Mine: the event of this kind the player is in now, and a few words on it; nil when none)
function Events.Register(kind) Events.kinds[#Events.kinds + 1] = kind end

-- the event I'm in now, other than `except`, and a few words on it; nil when none
function Events.Busy(except)
    for _, kind in ipairs(Events.kinds) do
        local e, label = kind.Mine()
        if e and e ~= except then return e, label end
    end
    return nil
end
