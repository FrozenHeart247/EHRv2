-- The immunity: one number from 0 to 100 that follows how well the character lives.
--
--   Immunity.declare(schema)        adds the section "immunity"
--   Immunity.step(p, minutes)
--   Immunity.score(p)               what the diseases count with: 50 when the system or its effects are off
--   Immunity.risk(p)                multiplies the chance to catch an infection, 0.65 to 1.5
--   Immunity.sickliness(p)          the part of the trait in it: 1, or more for a sickly character
--   Immunity.pace(p)                multiplies the speed of a deadly disease and the time to get over a light one, 0.75
--                                   to 1.25
--
-- state.immunity = {
--     score       0 to 100
--     isOff       the system is switched off in the settings
--     why         what the last step saw, for the panel: { target, ceiling, risk, sickly, shares = { hunger = 0.8 } },
--                 a share is how much of its points a part of the character's life gives
-- }

local DebugActions = require "EHR2/Core/DebugActions"
local Numbers = require "EHR2/Core/Numbers"
local Blood = require "EHR2/Domain/Blood/Blood"
local Medication = require "EHR2/Domain/Medication/Medication"
local Registry = require "EHR2/Domain/Conditions/Registry"

local Immunity = {}

local NEUTRAL, FRESH = 50, 70

-- Points of the target when everything is perfect; they add up to 100.
local WEIGHTS = { hunger = 22, thirst = 18, fatigue = 22, stress = 10, blood = 13, health = 15 }
local PARTS = { "hunger", "thirst", "fatigue", "stress", "blood", "health" }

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
    return Numbers.isWithin(immunity.score, 0, 100) and (immunity.why == nil or type(immunity.why) == "table")
end

local function round(value, step)
    return math.floor(value / step + 0.5) * step
end

local function pressureOf(conditions)
    local pressure = 0
    for id in pairs(conditions) do
        local def = Registry.get(id)
        pressure = pressure + (def and def.pressure or 0)
    end
    return pressure
end

-- The number would tell one disease from another before anybody has examined it, and a disease that nobody feels yet stays
-- a secret: only the falling immunity gives it away.
local function isPressed(conditions)
    for id, case in pairs(conditions) do
        local def = Registry.get(id)
        if def and case.told and (def.pressure or 0) > 0 then
            return true
        end
    end
    return false
end

local function view(immunity, state)
    local why = immunity.why
    if immunity.isOff or not why then
        return { score = round(immunity.score, 1), isOff = immunity.isOff }
    end
    local shares = {}
    for name, share in pairs(why.shares) do
        -- In steps of 5 percent, or every step would cost a message.
        shares[name] = round(share * 100, 5)
    end
    return {
        score = round(immunity.score, 1), target = round(why.target, 1), ceiling = why.ceiling,
        risk = round((why.risk - 1) * 100, 1), shares = shares,
        sickly = why.sickly, isIll = isPressed(state.conditions),
    }
end

function Immunity.declare(schema)
    schema:section("immunity", { fresh = fresh, isValid = isValid, view = view })
end

-- How well each part of the character's life goes, 0 to 1.
local function sharesOf(p)
    local seen, shares = p.seen, {}
    for _, name in ipairs({ "hunger", "thirst", "fatigue", "stress" }) do
        shares[name] = 1 - Numbers.clamp(seen[name], 0, 1)
    end
    local blood = p.state.blood.ml / Blood.FULL
    shares.blood = Numbers.clamp((blood - BLOODLESS) / (1 - BLOODLESS), 0, 1)
    shares.health = Numbers.clamp(seen.health / 100, 0, 1)
    return shares
end

-- -> the target, the shares behind it
function Immunity.target(p)
    local shares, points = sharesOf(p), 0
    for _, name in ipairs(PARTS) do
        points = points + WEIGHTS[name] * shares[name]
    end
    points = points - pressureOf(p.state.conditions) - (p.seen.isSickly and SICKLY_POINTS or 0)
    return Numbers.clamp(points, 0, Medication.immunityCeiling(p)), shares
end

function Immunity.step(p, minutes)
    local immunity = p.state.immunity
    immunity.isOff = not p.settings.ImmunitySystemEnabled or nil
    if immunity.isOff then
        immunity.why = nil
        return
    end
    local target, shares = Immunity.target(p)
    local hours = minutes / 60
    if target > immunity.score then
        immunity.score = math.min(target, immunity.score + RECOVERY * p.settings.ImmunityRecoveryRate * hours)
    else
        immunity.score = math.max(target, immunity.score - DECLINE * p.settings.ImmunityDeclineRate * hours)
    end
    immunity.why = { target = target, shares = shares, ceiling = Medication.immunityCeiling(p), risk = Immunity.risk(p),
        sickly = p.seen.isSickly and SICKLY_POINTS or 0 }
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
