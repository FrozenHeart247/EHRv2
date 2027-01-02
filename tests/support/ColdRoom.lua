-- Anna with a living body temperature in air of our choice: outdoors, or in a room that the game takes for a warmer one.
--
--   local game, world, facts, air = ColdRoom.start({ clothes = Heat.LIGHT, wetness = 0, gameAirC = 22, roomC = 0 })
--     also: core, speed; settings = { name = value }. Without roomC there is no addon with rooms
--   air.roomC = 5                                 changes the room
--   ColdRoom.fallIll(world, "pneumonia", 0.55)    at this place on the way of the disease

local Clinic = require "support/Clinic"
local Heat = require "support/Heat"

local ColdRoom = {}

function ColdRoom.start(options)
    local facts = { username = "anna", core = options.core or 36.9,
        nodes = Heat.nodes(options.clothes, options.wetness or 0) }
    local game, air = Clinic.newGame(facts), { roomC = options.roomC }
    -- Nobody catches a cold by chance here: the fever would change the measurement.
    game.settings.CommonColdExposureMultiplier = 0
    for name, value in pairs(options.settings or {}) do
        game.settings[name] = value
    end
    local world = Clinic.start("server", game)
    if air.roomC then
        local function sample()
            return { airC = air.roomC, indoors = true }
        end
        world:require("EHR2/Game/Air").provide("rooms", { sample = sample })
    end
    -- The mod looks at the air once in a game minute, so a room is noticed a little late and left a little late.
    world.gameAirC = options.gameAirC
    Clinic.play(world, 5)
    facts.core, game.speed = options.core or 36.9, options.speed or 1
    Clinic.patientOf(world).heat = nil
    Heat.start(facts)
    return game, world, facts, air
end

function ColdRoom.fallIll(world, id, at)
    local case = world.engine.catch(Clinic.patientOf(world), id)
    case.at = at
    return case
end

return ColdRoom
