-- The immunity: one number from 0 to 100 that follows how well the character lives.
--
--   Immunity.declare(schema)        adds the section "immunity": { score }
--   Immunity.step(p, minutes)
--   Immunity.score(p)               what the diseases count with: 50 when the system or its effects are off
--   Immunity.risk(p)                multiplies the chance to catch an infection, 0.65 to 1.5
--   Immunity.sickliness(p)          the part of the trait in it: 1, or more for a sickly character
--   Immunity.pace(p)                multiplies the speed of a deadly disease and the time to get over a light one, 0.75
--                                   to 1.25

local DebugActions = require "EHR2/Core/DebugActions"
local Numbers = require "EHR2/Core/Numbers"
local Blood = require "EHR2/Domain/Blood/Blood"
local Medication = require "EHR2/Domain/Medication/Medication"
local Registry = require "EHR2/Domain/Conditions/Registry"

local Immunity = {}

local NEUTRAL, FRESH = 50, 70

-- Points of the target when everything is perfect; they add up to 100.
local WEIGHTS = { hunger = 22, thirst = 18, fatigue = 22, stress = 10, blood = 13, health = 15 }

-- Blood below this share gives no points.
local BLOODLESS = 0.4

-- Points an hour.
local RECOVERY, DECLINE = 1.5, 3

local RISKS = { { 0, 1.5 }, { NEUTRAL, 1 }, { 100, 0.65 } }
local PACES = { { 0, 1.25 }, { NEUTRAL, 1 }, { 100, 0.75 } }

-- The trait "sickly".
local SICKLY_POINTS, SICKLY_RISK = 25, 1.75

local function fresh()
    return { score = FRESH }
end

local function isValid(immunity)
    return Numbers.isWithin(immunity.score, 0, 100)
end

local function view(immunity)
    return { score = math.floor(immunity.score + 0.5) }
end

function Immunity.declare(schema)
    schema:section("immunity", { fresh = fresh, isValid = isValid, view = view })
end

local function pressureOf(conditions)
    local pressure = 0
    for id in pairs(conditions) do
        local def = Registry.get(id)
        pressure = pressure + (def and def.pressure or 0)
    end
    return pressure
end

function Immunity.target(p)
    local seen, points = p.seen, 0
    for _, name in ipairs({ "hunger", "thirst", "fatigue", "stress" }) do
        points = points + WEIGHTS[name] * (1 - Numbers.clamp(seen[name], 0, 1))
    end
    local blood = p.state.blood.ml / Blood.FULL
    points = points + WEIGHTS.blood * Numbers.clamp((blood - BLOODLESS) / (1 - BLOODLESS), 0, 1)
    points = points + WEIGHTS.health * Numbers.clamp(seen.health / 100, 0, 1)
    points = points - pressureOf(p.state.conditions) - (seen.isSickly and SICKLY_POINTS or 0)
    return Numbers.clamp(points, 0, Medication.immunityCeiling(p))
end

function Immunity.step(p, minutes)
    if not p.settings.ImmunitySystemEnabled then
        return
    end
    local immunity, target = p.state.immunity, Immunity.target(p)
    local hours = minutes / 60
    if target > immunity.score then
        immunity.score = math.min(target, immunity.score + RECOVERY * p.settings.ImmunityRecoveryRate * hours)
    else
        immunity.score = math.max(target, immunity.score - DECLINE * p.settings.ImmunityDeclineRate * hours)
    end
end

function Immunity.score(p)
    local settings = p.settings
    if not settings.ImmunitySystemEnabled or not settings.ImmunityGameplayEffects then
        return NEUTRAL
    end
    return Numbers.clamp(NEUTRAL + (p.state.immunity.score - NEUTRAL) * settings.ImmunityEffectStrength, 0, 100)
end

function Immunity.sickliness(p)
    return p.seen.isSickly and SICKLY_RISK or 1
end

function Immunity.risk(p)
    return Numbers.at(RISKS, Immunity.score(p)) * Immunity.sickliness(p)
end

function Immunity.pace(p)
    return Numbers.at(PACES, Immunity.score(p))
end

local function debugValues()
    return { "0", "35", "50", "70", "100" }
end

local function debugRun(p, value)
    p.state.immunity.score = tonumber(value)
end

DebugActions.add({ id = "immunity", values = debugValues, run = debugRun })

return Immunity
