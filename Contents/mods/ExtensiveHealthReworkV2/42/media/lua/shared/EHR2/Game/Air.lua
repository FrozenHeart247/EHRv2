-- The air around a player. By default it is the game's own air. An addon that simulates rooms plugs in a provider,
-- and EHR V2 then uses the room's air. EHR V2 does not know which addon that is and works without one.
--
--   Air.provide("indoor_climate", { sample = function(player) return sample or nil end })
--   Air.read(player) -> { airC, gameAirC, source, roomC, roomKey, indoors, leak }
--
-- A provider's sample needs airC (deg C, what the player feels). roomC, roomKey, indoors and leak are optional.
-- nil means "no simulated room here": the game's air is used. gameAirC is always the game's own reading, so the body
-- temperature code can tell how much of the difference the game does not see.

local Log = require "EHR2/Core/Log"

local Air = {}

-- Readings outside this range are a fault of the provider, not weather.
Air.MIN_C = -80
Air.MAX_C = 80
Air.GAME = "game"

local log = Log.new("EHR2", "Air")
local providerId, provider = nil, nil

-- Plugs in a provider. The first one stays: two mods that simulate rooms cannot both be right.
function Air.provide(id, source)
    if type(id) ~= "string" or type(source) ~= "table" or type(source.sample) ~= "function" then
        error("Air.provide needs an id and a table with a sample function")
    end
    if providerId and providerId ~= id then
        log:warn("air provider %s ignored, %s is already in use", id, providerId)
        return false
    end
    providerId, provider = id, source
    return true
end

-- The id of the provider in use, or "game".
function Air.source()
    return providerId or Air.GAME
end

local function gameAir(player)
    return getClimateManager():getAirTemperatureForCharacter(player, false)
end

local function isReading(value)
    return type(value) == "number" and value >= Air.MIN_C and value <= Air.MAX_C
end

-- The provider belongs to another mod, so its failure must not stop the health simulation.
local function providedSample(player)
    if not provider then
        return nil
    end
    -- The trace matters: for a function without a name the game replaces the message with "Method name is null".
    local ok, sample, trace = pcall(provider.sample, player)
    if not ok then
        log:once("failed", "air provider %s failed, using the game's air: %s\n%s", providerId, tostring(sample),
            tostring(trace))
        return nil
    end
    if sample == nil then
        return nil
    end
    if type(sample) ~= "table" or not isReading(sample.airC) then
        log:once("invalid", "air provider %s returned no valid airC, using the game's air", providerId)
        return nil
    end
    return sample
end

function Air.read(player)
    local gameAirC = gameAir(player)
    local sample = providedSample(player)
    if not sample then
        return { airC = gameAirC, gameAirC = gameAirC, source = Air.GAME }
    end
    return {
        airC = sample.airC,
        gameAirC = gameAirC,
        source = providerId,
        roomC = sample.roomC,
        roomKey = sample.roomKey,
        indoors = sample.indoors,
        leak = sample.leak,
    }
end

return Air
