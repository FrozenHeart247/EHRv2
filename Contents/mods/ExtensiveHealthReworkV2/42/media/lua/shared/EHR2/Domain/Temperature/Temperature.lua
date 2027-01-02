-- The two corrections to the body temperature. Everything else, from clothes to shivering, is the game's own work.
--
--   Temperature.fever(p, degrees, by)     a disease wants the body this much above normal
--   Temperature.step(p)                   the room is colder than the game believes, see Game/Air and HeatLoss
--
-- A fever never warms a freezing character: where a healthy one in the same clothes would get a chilled skin, the body
-- is left alone and cools down as it should. The own skin does not tell that, because the fever keeps it warm.
--
-- Two things in a cold room still go by the air of the game: the harm of a hard frost and how fast clothes dry.

local HeatLoss = require "EHR2/Domain/Temperature/HeatLoss"

local Temperature = {}

Temperature.NORMAL = 37

-- The game's measure of a chilled skin, the same limit as for catching a cold.
local CHILLED = 0.1
-- The loss of heat that brings a healthy body there. It is the same for all clothes, dry and wet.
local CHILLING = 5

local function gapOf(air)
    return air.gameAirC - air.airC
end

local function isFreezing(p)
    return p.seen.chill > CHILLED or HeatLoss.usual(p.seen.nodes, p.seen.air.airC) > CHILLING
end

function Temperature.fever(p, degrees, by)
    if p.settings.BodyTemperatureEnabled and degrees > 0 and not isFreezing(p) then
        p.stats:warm(Temperature.NORMAL + degrees, by)
    end
end

function Temperature.step(p)
    local seen = p.seen
    if p.settings.BodyTemperatureEnabled and gapOf(seen.air) > 0 and not seen.isProtected then
        p.stats:cool(HeatLoss.of(seen.nodes, seen.core, seen.air.gameAirC, seen.air.airC), { by = "room" })
    end
end

return Temperature
