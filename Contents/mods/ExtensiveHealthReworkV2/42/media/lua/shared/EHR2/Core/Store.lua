-- The health states of the players (docs/ARCHITECTURE.md, section 5). The living state is a table in memory. modData
-- only carries it to disk together with the character, and clients can overwrite modData, so guard() puts the living
-- table back. On a server a save can fall between an overwrite and guard(), so the same table also lies in a second
-- place that clients cannot write.
--
--   store:join(key, character, modData, copies)   a character appeared -> state or nil, where it came from
--   store:guard(key, modData)                     every tick; true when the state had to be put back
--   store:stamp(key, character)                   every beat
--   store:get(key)
--   store:forget(key, copies)                     the character died
--   store:prune(copies, seconds)                  at the start: removes copies of players who do not come back
--
-- character = { hours = hours lived, name = "Forename Surname" }, both kept by the game outside modData. They tell which
-- copy belongs to this character. copies: the server's second place, nil in single player. seconds is real time.

local Schema = require "EHR2/Core/Schema"

local Store = {}
Store.__index = Store

Store.KEY = "EHR2"
-- A copy belongs to the character when their hours differ by no more than this. A younger character is a new one.
Store.NEAR = 0.1

-- How long a copy of an absent player is kept. After that the state in modData still counts.
Store.KEEP_SECONDS = 90 * 24 * 3600

-- Where a state came from.
Store.NEW = "new"
Store.MEMORY = "memory"
Store.COPY = "second copy"
Store.SAVED = "modData"

function Store.new(schema, log)
    return setmetatable({ schema = schema, log = log, living = {} }, Store)
end

function Store:get(key)
    return self.living[key]
end

local function isOf(character, state)
    return type(state) == "table" and type(state.hours) == "number" and state.name == character.name
end

local function findMatching(character, candidates)
    for _, candidate in ipairs(candidates) do
        if math.abs(candidate.state.hours - character.hours) <= Store.NEAR then
            return candidate
        end
    end
    return nil
end

-- After a crash, or when the mod was off for a while: the latest state from before this moment.
local function findLatest(character, candidates)
    local latest = nil
    for _, candidate in ipairs(candidates) do
        local hours = candidate.state.hours
        if candidate.from ~= Store.MEMORY and hours >= 0 and hours <= character.hours
            and (not latest or hours > latest.state.hours) then
            latest = candidate
        end
    end
    return latest
end

-- The states that can be this character's, the most trusted first.
function Store:candidates(key, character, modData, copies)
    local list = {}
    local function add(from, state)
        if isOf(character, state) then
            list[#list + 1] = { from = from, state = state }
        end
    end
    add(Store.MEMORY, self.living[key])
    add(Store.COPY, copies and copies[key])
    add(Store.SAVED, modData[Store.KEY])
    return list
end

function Store:choose(key, character, modData, copies)
    if character.hours < Store.NEAR then
        return nil
    end
    local candidates = self:candidates(key, character, modData, copies)
    local found = findMatching(character, candidates)
    if found then
        return found
    end
    found = findLatest(character, candidates)
    if found then
        self.log:warn("%s: no state for %.2f hours lived, using the %s of %.2f hours", key, character.hours,
            found.from, found.state.hours)
    end
    return found
end

function Store:join(key, character, modData, copies)
    local found = self:choose(key, character, modData, copies)
    local state, from = nil, Store.NEW
    if found then
        local isLoaded, detail = self.schema:load(found.state)
        if isLoaded then
            state, from = found.state, found.from
            if #detail > 0 then
                self.log:warn("%s: damaged parts of the state start clean: %s", key, table.concat(detail, ", "))
            end
        elseif detail == Schema.NEWER then
            self.living[key] = nil
            self.log:error("%s: the health state was saved by a newer version of the mod (%s). It is left as it is, "
                .. "and the mod does nothing for this player until it is updated", key, tostring(found.state.v))
            return nil, Schema.NEWER
        else
            self.log:error("%s: the saved health state cannot be read, starting clean", key)
        end
    end
    state = state or self.schema:fresh(character)
    self.living[key] = state
    modData[Store.KEY] = state
    if copies then
        -- The same table, not a copy of it: the game writes it out whenever it saves the world.
        copies[key] = state
    end
    return state, from
end

function Store:guard(key, modData)
    local state = self.living[key]
    if not state or modData[Store.KEY] == state then
        return false
    end
    modData[Store.KEY] = state
    return true
end

-- An admin can rename a living character.
function Store:stamp(key, character)
    local state = self.living[key]
    if state then
        state.hours, state.name = character.hours, character.name
    end
end

function Store:forget(key, copies)
    self.living[key] = nil
    if copies then
        copies[key] = nil
    end
end

-- state.seenAt is set by the owner when a player comes and goes.
function Store:prune(copies, seconds)
    local old = {}
    for key, state in pairs(copies) do
        if type(state) ~= "table" or seconds - (tonumber(state.seenAt) or seconds) > Store.KEEP_SECONDS then
            old[#old + 1] = key
        end
    end
    for _, key in ipairs(old) do
        copies[key] = nil
    end
    return #old
end

return Store
