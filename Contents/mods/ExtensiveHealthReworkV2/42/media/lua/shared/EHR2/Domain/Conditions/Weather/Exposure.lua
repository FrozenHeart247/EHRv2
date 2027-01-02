-- How a character catches a cold. The game measures how badly the skin is chilled, from the clothes, the wetness, the
-- wind and the air: p.seen.chill, 0 when nothing is wrong. We count the game hours spent chilled and try the luck once
-- an hour.
--
--   Exposure.declare(schema)      adds the section "exposure": { cold = hours, minutes = until the next try }
--   Exposure.step(p, minutes)
--
-- The game's own cold works the same way, but by real time and without any luck, so Game/VanillaPolicy switches it off.

local Numbers = require "EHR2/Core/Numbers"
local DebugActions = require "EHR2/Core/DebugActions"
local Engine = require "EHR2/Domain/Conditions/Engine"
local Immunity = require "EHR2/Domain/Immunity/Immunity"

local Exposure = {}

-- Below this the game does not count a character as chilled.
Exposure.CHILLED = 0.1
-- At this chill an hour counts as an hour; twice as chilled, twice the hours, and no more than three.
local USUAL, FASTEST = 0.5, 3
-- Hours that do no harm, and the most that are remembered.
local HARMLESS, LONGEST = 2, 12
-- The chance at each try, by hours.
local CHANCES = { { HARMLESS, 0.10 }, { 8, 0.35 } }

local function fresh()
    return { cold = 0, minutes = 60 }
end

local function isValid(exposure)
    return Numbers.isWithin(exposure.cold, 0, LONGEST) and Numbers.isWithin(exposure.minutes, 0, 60)
end

function Exposure.declare(schema)
    schema:section("exposure", { fresh = fresh, isValid = isValid })
end

local function gather(p, hours)
    local exposure, chill = p.state.exposure, p.seen.chill
    if chill <= Exposure.CHILLED or p.settings.CommonColdExposureMultiplier == 0 then
        exposure.cold = math.max(0, exposure.cold - hours)
        return
    end
    -- seen.coldFactor: what the character's traits change in the game's own cold.
    local gain = math.min(FASTEST, chill / USUAL) * p.seen.coldFactor * p.settings.CommonColdExposureMultiplier
    exposure.cold = math.min(LONGEST, exposure.cold + hours * gain)
end

local function try(p)
    if p.state.exposure.cold < HARMLESS or p.settings.CommonColdExposureMultiplier == 0 then
        return
    end
    local chance = Numbers.at(CHANCES, p.state.exposure.cold) * p.settings.CommonColdChanceMultiplier
    if p.random() < chance * Immunity.risk(p) and Engine.catch(p, "common_cold") then
        p.state.exposure.cold = 0
    end
end

function Exposure.step(p, minutes)
    if p.seen.isProtected then
        return
    end
    gather(p, minutes / 60)
    local exposure = p.state.exposure
    exposure.minutes = exposure.minutes - minutes
    if exposure.minutes <= 0 then
        exposure.minutes = 60
        try(p)
    end
end

local function debugValues()
    return { "0", "2", "8" }
end

local function debugRun(p, value)
    p.state.exposure.cold = tonumber(value)
end

DebugActions.add({ id = "exposure.cold", values = debugValues, run = debugRun })

return Exposure
