-- Looks at the real mod's state from outside: who joined with which copy, and what its guard found in modData. For the
-- control runs the guard can be switched off.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Runtime = require "EHR2/Server/Runtime"
local Store = require "EHR2/Core/Store"
local Players = require "EHR2/Game/Players"

local State = { guard = true, landed = 0 }

local store = Runtime.store
local realGuard, realJoin = store.guard, store.join

local function describe(state)
    if type(state) ~= "table" then
        return tostring(state)
    end
    return string.format("{%s, %.3f h}", state.forged and "FORGED" or tostring(state.nonce), tonumber(state.hours) or -1)
end

-- What matters of a copy at this moment; the table itself goes on living.
local function snapshot(state)
    if type(state) ~= "table" then
        return nil
    end
    local pain = type(state.applied) == "table" and state.applied.pain or {}
    return { nonce = state.nonce, forged = state.forged, hours = state.hours, share = pain.LowerLeg_L }
end

function store:guard(key, modData)
    local living, found = self:get(key), modData[Store.KEY]
    if living and found ~= living then
        State.landed, State.found = State.landed + 1, describe(found)
        if not State.guard then
            return false
        end
    end
    return realGuard(self, key, modData)
end

function store:join(key, character, modData, copies)
    local memory, backup, saved = self:get(key), copies and copies[key], modData[Store.KEY]
    State.joined = {
        text = string.format("character %.3f h, memory %s, second copy %s, modData %s", character.hours, describe(memory),
            describe(backup), describe(saved)),
        memory = snapshot(memory), backup = snapshot(backup), saved = snapshot(saved),
    }
    local state, from = realJoin(self, key, character, modData, copies)
    State.source = from
    state.nonce = state.nonce or tostring(getTimestampMs())
    Out.note("JOIN %s -> %s", State.joined.text, from)
    return state, from
end

-- The living state, or nil.
function State.living(player)
    return store:get(Players.key(player))
end

function State.isIntact(player)
    return player:getModData()[Store.KEY] == State.living(player)
end

-- The server's second copy, or nil.
function State.copy(player)
    return ModData.getOrCreate(Runtime.COPIES)[Players.key(player)]
end

return State
