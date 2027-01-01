-- Reads everything a step needs from the character, once per step. The result is a plain table:
--
--   isProtected                              god mode: nothing may harm the character
--   isAsleep
--   minutesPerDay                            how many real minutes a game day takes
--   hunger, thirst, stress, fatigue (0..1), pain (0..100)
--   bleeding = { { part, kind, strength }, ... }   open wounds that lose blood right now, see Domain/Blood/Wounds

local BodyParts = require "EHR2/Domain/BodyParts"

local Sensors = {}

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

function Sensors.read(player)
    local stats = player:getStats()
    return {
        isProtected = player:isGodMod(),
        isAsleep = player:isAsleep(),
        minutesPerDay = getGameTime():getMinutesPerDay(),
        hunger = stats:get(CharacterStat.HUNGER),
        thirst = stats:get(CharacterStat.THIRST),
        stress = stats:get(CharacterStat.STRESS),
        fatigue = stats:get(CharacterStat.FATIGUE),
        pain = stats:get(CharacterStat.PAIN),
        bleeding = readBleeding(player:getBodyDamage()),
    }
end

return Sensors
