-- The state guard under test (docs/ARCHITECTURE.md, section 5). The living state is a table in memory, modData only
-- carries it to disk, and look() puts it back whenever something replaced it. On a server a save can still fall between
-- the attack and look(), so a second copy lives in the global ModData, which clients cannot write.

local Out = require "EhrProbe/Out"

local State = { KEY = "EhrProbeState", BACKUP = "EhrProbeBackup", guard = true, live = {}, landed = 0 }

-- Hours lived. The game keeps them in the player's row outside modData, so they tell which copy belongs to the character
-- that was loaded. Below this much a character is new and always starts clean.
local NEAR = 0.1

local objects = {}

function State.describe(value)
    if type(value) ~= "table" then
        return tostring(value)
    end
    return string.format("{%s, %.3f h}", value.forged and "FORGED" or tostring(value.nonce), tonumber(value.hours) or -1)
end

local function fits(copy, hours)
    return type(copy) == "table" and math.abs((tonumber(copy.hours) or -1) - hours) <= NEAR
end

-- Server memory first, then the server's own copy, modData last: a client can write it.
local function choose(hours, memory, backup, saved)
    if hours >= NEAR then
        for _, candidate in ipairs({ { "memory", memory }, { "backup", backup }, { "saved", saved } }) do
            if fits(candidate[2], hours) then
                return candidate[1], candidate[2]
            end
        end
    end
    return "new", { nonce = tostring(getTimestampMs()), hours = hours }
end

-- First sight of this player object: modData still holds what was loaded from disk.
local function join(player, name, modData)
    local hours, copies = player:getHoursSurvived(), isServer() and ModData.getOrCreate(State.BACKUP) or {}
    local memory, backup, saved = State.live[name], copies[name], modData[State.KEY]
    local text = string.format("character %.3f h, memory %s, backup %s, modData %s", hours, State.describe(memory),
        State.describe(backup), State.describe(saved))
    State.source, State.live[name] = choose(hours, memory, backup, saved)
    State.joined = { text = text, memory = memory, backup = backup, saved = saved }
    Out.note("JOIN %s -> %s", text, State.source)
    modData[State.KEY] = State.live[name]
    -- The same table, not a copy: the game writes it out whenever it saves the world.
    copies[name] = State.live[name]
end

function State.look(player)
    local name, modData = player:getUsername(), player:getModData()
    if objects[name] ~= player then
        objects[name] = player
        join(player, name, modData)
    elseif modData[State.KEY] ~= State.live[name] then
        State.landed, State.found = State.landed + 1, State.describe(modData[State.KEY])
        if State.guard then
            modData[State.KEY] = State.live[name]
        end
    end
    return State.live[name]
end

function State.isIntact(player)
    return player:getModData()[State.KEY] == State.live[player:getUsername()]
end

return State
