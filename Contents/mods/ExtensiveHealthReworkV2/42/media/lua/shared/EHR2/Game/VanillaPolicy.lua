-- The only place that switches off or drives the game's own health mechanics.
--
--   VanillaPolicy.declare(schema)      adds the section "cold": { isOurs = the game's cold in this character is ours }
--   VanillaPolicy.hold(patient)        every beat
--   VanillaPolicy.release(patient)     the player is gone: everything back as the game had it
--
-- The cold: the game keeps its moodle, but the strength comes from our disease, and the sneezes from Game/Signs. It would
-- otherwise start, grow and fade by rules of its own. The game saves the cold, so we save whose it is: diseases can be switched off
-- while the server is down.
--
-- Healing: the game adds a little health all the time. When a condition of the settings is not met, we set these
-- additions to 0 and give them back later. The game does not save them.

local Settings = require "EHR2/Game/Settings"

local VanillaPolicy = {}

local ADDITIONS = { "StandardHealthAddition", "ReducedHealthAddition", "SeverlyReducedHealthAddition",
    "SleepingHealthAddition", "HealthFromFood" }

local function fresh()
    return {}
end

local function isValid(cold)
    return cold.isOurs == nil or cold.isOurs == true
end

function VanillaPolicy.declare(schema)
    schema:section("cold", { fresh = fresh, isValid = isValid })
end

-- With our cold switched off the game's own one comes back.
local function ownsCold()
    return Settings.DiseaseEnabled and Settings.CommonColdEnabled
end

local function holdCold(patient, body)
    local strength, cold = patient.body.coldStrength, patient.state.cold
    if strength > 0 then
        body:setHasACold(true)
        body:setColdStrength(strength)
        -- We choose the moment of a sneeze ourselves. The game's timer counts frames, and -1 stops it.
        body:setTimeToSneezeOrCough(-1)
        cold.isOurs = true
    elseif (cold.isOurs or ownsCold()) and body:isHasACold() then
        body:setHasACold(false)
        body:setColdStrength(0)
        cold.isOurs = nil
    end
    if strength > 0 or ownsCold() then
        body:setCatchACold(0)
    end
end

local function stopHealing(patient, body)
    patient.additions = {}
    for _, name in ipairs(ADDITIONS) do
        patient.additions[name] = body["get" .. name](body)
        body["set" .. name](body, 0)
    end
end

local function resumeHealing(patient, body)
    for name, value in pairs(patient.additions) do
        body["set" .. name](body, value)
    end
    patient.additions = nil
end

function VanillaPolicy.hold(patient)
    local body = patient.player:getBodyDamage()
    holdCold(patient, body)
    if patient.body.isHealingStopped and not patient.additions then
        stopHealing(patient, body)
    elseif not patient.body.isHealingStopped and patient.additions then
        resumeHealing(patient, body)
    end
end

function VanillaPolicy.release(patient)
    if patient.additions then
        resumeHealing(patient, patient.player:getBodyDamage())
    end
end

return VanillaPolicy
