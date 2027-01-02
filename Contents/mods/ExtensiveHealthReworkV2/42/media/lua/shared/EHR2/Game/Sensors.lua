-- Reads everything a step needs from the character, once per step. The result is a plain table:
--
--   isProtected                              god mode: nothing may harm the character
--   isAsleep, isInVehicle
--   minutesPerDay                            how many real minutes a game day takes
--   hunger, thirst, stress, fatigue, panic (0..1), pain, health (0..100)
--   firstAid                                 the level of the skill
--   isSickly                                 has our trait
--   isNeverTired                             the server plays without sleep: the game keeps the tiredness at 0
--   bleeding = { { part, kind, strength }, ... }   open wounds that lose blood right now, see Domain/Blood/Wounds
--   chill                                    the game's measure of how badly the skin is chilled, 0 when it is not
--   coldFactor                               what the character's traits change in catching a cold
--   air                                      see Game/Air
--   core                                     body temperature
--   watch                                    the medical watch on the wrist: { charge = 0 to 1, or nil without a battery };
--                                            nil when none is worn
--   nodes = { { surface, insulation, wetness, draft, skin, distance, response }, ... }   the parts of the body, see
--                                            Domain/Temperature/HeatLoss. Empty in the warmth. draft: how many degrees
--                                            the wind takes here

local Air = require "EHR2/Game/Air"
local Env = require "EHR2/Game/Env"
local Watch = require "EHR2/Game/Watch"
local BodyParts = require "EHR2/Domain/BodyParts"

local Sensors = {}

-- The game's own factors, see BodyDamage.UpdateWetness.
local COLD_FACTORS = { PRONE_TO_ILLNESS = 1.7, RESILIENT = 0.45, OUTDOORSMAN = 0.25 }

-- The worst feature first.
local function kindOf(part)
    if part:isDeepWounded() then
        return "deep"
    elseif part:haveBullet() then
        return "bullet"
    elseif part:haveGlass() then
        return "glass"
    elseif part:isCut() then
        return "cut"
    elseif part:bitten() then
        return "bite"
    elseif part:scratched() then
        return "scratch"
    end
    return "other"
end

local function readBleeding(bodyDamage)
    local bleeding = {}
    -- One call for a healthy body. A bandage or stitches stop the bleeding in the game itself.
    if bodyDamage:getNumPartsBleeding() == 0 then
        return bleeding
    end
    for _, name in ipairs(BodyParts) do
        local part = bodyDamage:getBodyPart(BodyPartType[name])
        if part:bleeding() then
            bleeding[#bleeding + 1] = { part = name, kind = kindOf(part), strength = part:getBleedingTime() }
        end
    end
    return bleeding
end

-- The same for every player, so it is looked up once.
local sickly = nil

local function isSickly(player)
    sickly = sickly or CharacterTrait.get(ResourceLocation.of("ExtensiveHealth:sickly"))
    return player:hasTrait(sickly)
end

-- See IsoGameCharacter.calculateStats. Both settings are off unless the owner of the server turns them on.
local function isNeverTired()
    if Env.role() ~= "server" then
        return false
    end
    local options = getServerOptions()
    return not (options:getBoolean("SleepAllowed") and options:getBoolean("SleepNeeded"))
end

local function readColdFactor(player)
    local factor = 1
    for trait, change in pairs(COLD_FACTORS) do
        if player:hasTrait(CharacterTrait[trait]) then
            factor = factor * change
        end
    end
    return factor
end

-- In this air nobody gets chilled, not even naked and wet.
local WARM = 25

local function readNodes(thermoregulator, air)
    local nodes = {}
    if air.airC >= air.gameAirC and air.airC >= WARM then
        return nodes
    end
    local wind = math.max(0, thermoregulator:getTemperatureAir() - thermoregulator:getTemperatureAirAndWind())
    for i = 0, thermoregulator:getNodeSize() - 1 do
        local node = thermoregulator:getNode(i)
        nodes[#nodes + 1] = { surface = node:getSkinSurface(), insulation = node:getInsulation(),
            wetness = node:getBodyWetness(), draft = wind / (1 + node:getWindresist()), skin = node:getSkinCelcius(), distance = node:getDistToCore(),
            response = node:getPrimaryDelta() }
    end
    return nodes
end

local function readWatch(player)
    local item = Watch.worn(player)
    return item and { charge = Watch.chargeOf(item) }
end

function Sensors.read(player)
    local stats, body, air = player:getStats(), player:getBodyDamage(), Air.read(player)
    local thermoregulator = body:getThermoregulator()
    local chill = thermoregulator:getCatchAColdDelta()
    return {
        isProtected = player:isGodMod(),
        isAsleep = player:isAsleep(),
        isInVehicle = player:getVehicle() ~= nil,
        minutesPerDay = getGameTime():getMinutesPerDay(),
        hunger = stats:get(CharacterStat.HUNGER),
        thirst = stats:get(CharacterStat.THIRST),
        stress = stats:get(CharacterStat.STRESS),
        fatigue = stats:get(CharacterStat.FATIGUE),
        panic = stats:get(CharacterStat.PANIC) / 100,
        pain = stats:get(CharacterStat.PAIN),
        health = body:getOverallBodyHealth(),
        firstAid = player:getPerkLevel(Perks.Doctor),
        isSickly = isSickly(player),
        isNeverTired = isNeverTired(),
        bleeding = readBleeding(body),
        chill = chill,
        coldFactor = chill > 0 and readColdFactor(player) or 1,
        air = air,
        core = thermoregulator:getCoreTemperature(),
        watch = readWatch(player),
        nodes = readNodes(thermoregulator, air),
    }
end

return Sensors
