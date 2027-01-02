-- Every sandbox setting changes something, and in the promised direction. A new one needs an entry in PROOFS: what a
-- higher value (or "on") does to a number, and how to get that number.

local World = require "support/World"
local Options = require "support/Options"
local Patient = require "support/Patient"
local Clinic = require "support/Clinic"

local LUA = World.luaFolder("ExtensiveHealthReworkV2")

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local Blood = world:require("EHR2/Domain/Blood/Blood")
local BodyPlan = world:require("EHR2/Core/BodyPlan")
local Schema = world:require("EHR2/Core/Schema")
local StatPlan = world:require("EHR2/Core/StatPlan")

-- The blood after an hour of game time; `start` changes the character before it.
local function blood(settings, ml, start)
    local schema = Schema.new(1)
    Blood.declare(schema)
    local p = {
        state = schema:fresh({ hours = 0, name = "Anna Reed" }),
        seen = { hunger = 0, thirst = 0, stress = 0, fatigue = 0, pain = 0, minutesPerDay = 60, bleeding = {} },
        settings = settings, body = BodyPlan.new(), stats = StatPlan.new(), random = function() return 1 end,
    }
    p.state.blood.ml = ml
    if start then
        start(p)
    end
    Blood.step(p, 60)
    return p.state.blood
end

local function wound(p)
    p.seen.bleeding = { { part = "Head", kind = "cut", strength = 5 } }
end

-- Bleeds for an hour and then waits for ten.
local function afterBleeding(settings)
    return blood(settings, 4000, function(p)
        wound(p)
        Blood.step(p, 60)
        p.seen.bleeding = {}
        Blood.step(p, 600)
    end).ml
end

local function mlOf(start, before)
    return function(settings)
        return blood(settings, start, before).ml
    end
end

local HEALTH = { critical = 0, moderate = 1, mild = 2, healthy = 3 }

local function healthAt(ml)
    return function(settings)
        return HEALTH[blood(settings, ml).stage]
    end
end

local patients = Patient.within(world)
local Engine = world:require("EHR2/Domain/Conditions/Engine")
local Immunity = world:require("EHR2/Domain/Immunity/Immunity")

-- A character under these settings after some minutes, minute by minute, and then one number of theirs.
local function after(minutes, seen, prepare, number)
    return function(settings)
        local p = patients.new(seen, settings)
        prepare(p)
        patients.live(p, minutes)
        return number(p)
    end
end

local function nothing() end

local function one(value)
    return value and 1 or 0
end

local function bleedOut(p)
    p.state.blood.ml, p.settings.BloodRegenEnabled = 2000, false
    local i = 0
    p.luck = function()
        i = (i + 37) % 101
        return i / 101
    end
end

local function faints(p)
    return p.faints
end

-- 1 when the body heals although it is a bad time for it.
local function healsWith(seen)
    return after(1, seen, nothing, function(p) return one(not p.body.isHealingStopped) end)
end

local function catch(id, at)
    return function(p)
        local case = Engine.catch(p, id)
        if case then
            case.at = at
        end
    end
end

local function wayOf(id)
    return function(p)
        local case = p.state.conditions[id]
        return case and case.at or 0
    end
end

local function hoursInCold(p)
    return p.state.exposure.cold
end

-- How many of 101 throws of the dice bring a cold after three hours.
local function colds(settings)
    local count = 0
    for i = 0, 100 do
        local p = patients.new({ chill = 0.5 }, settings)
        p.luck = i / 101
        patients.live(p, 182)
        count = count + one(p.state.conditions.common_cold)
    end
    return count
end

local function immunityAfterDay(seen, score)
    return after(600, seen, function(p) p.state.immunity.score = score end, function(p) return p.state.immunity.score end)
end

local function paceAt(score)
    return after(0, nil, function(p) p.state.immunity.score = score end, Immunity.pace)
end

local LOWER, HIGHER = -1, 1

-- The chance of a medical watch where a red digital one has the chance 1.
local function watchesInLoot(settings)
    local other = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
    other.game.settings.MedicalWatchLootMultiplier = settings.MedicalWatchLootMultiplier
    local items = { "WristWatch_Left_DigitalRed", 1 }
    other.env.ProceduralDistributions = { list = { Shelf = { items = items } } }
    other:fire("OnPreDistributionMerge")
    return items[4] or 0
end

local function voicesOfCoughs(settings)
    local other, facts, patient = Clinic.startIll("single", "pneumonia", 0.2, nil, settings)
    patient.state.conditions.pneumonia.sign = 0
    Clinic.play(other, 4)
    return #facts.noises
end

local PROOFS = {
    BloodLossMultiplier = { LOWER, mlOf(5000, wound) },
    BloodThresholdHealthy = { LOWER, healthAt(4200) },
    BloodThresholdMild = { LOWER, healthAt(3700) },
    BloodThresholdModerate = { LOWER, healthAt(3000) },
    BloodRegenEnabled = { HIGHER, mlOf(4000) },
    BloodRegenDelayHours = { LOWER, afterBleeding },
    BloodRegenRatePerHour = { HIGHER, mlOf(4000) },
    BloodRegenMinimumPercent = { LOWER, mlOf(1500) },
    BlackoutEnabled = { HIGHER, after(600, nil, bleedOut, faints) },
    BlackoutChance = { LOWER, after(1200, nil, bleedOut, faints) },
    BlackoutCooldownHours = { LOWER, after(3000, nil, bleedOut, faints) },
    HealingRequiresFed = { LOWER, healsWith({ hunger = 0.5 }) },
    HealingRequiresHydrated = { LOWER, healsWith({ thirst = 0.5 }) },
    HealingRequiresRested = { LOWER, healsWith({ fatigue = 0.7 }) },
    HealingRequiresCalm = { LOWER, healsWith({ stress = 0.7 }) },
    HealingRequiresNoPain = { LOWER, healsWith({ pain = 30 }) },
    DiseaseEnabled = { HIGHER, after(60, nil, catch("pneumonia", 0.5), wayOf("pneumonia")) },
    DiseaseSpeed = { HIGHER, after(60, nil, catch("pneumonia", 0.5), wayOf("pneumonia")) },
    CommonColdEnabled = { HIGHER, colds },
    CommonColdExposureMultiplier = { HIGHER, after(60, { chill = 0.5 }, nothing, hoursInCold) },
    CommonColdChanceMultiplier = { HIGHER, colds },
    PneumoniaEnabled = { HIGHER, after(60, nil, catch("pneumonia", 0.5), wayOf("pneumonia")) },
    ImmunitySystemEnabled = { HIGHER, immunityAfterDay(nil, 50) },
    ImmunityGameplayEffects = { LOWER, paceAt(100) },
    ImmunityEffectStrength = { LOWER, paceAt(75) },
    ImmunityRecoveryRate = { HIGHER, immunityAfterDay(nil, 50) },
    ImmunityDeclineRate = { LOWER, immunityAfterDay({ hunger = 1, thirst = 1, fatigue = 1 }, 90) },
    MedicalWatchRequired = { HIGHER, after(1, nil, nothing, function(p) return one(patients.view(p).watch.isNeeded) end) },
    MedicalWatchLootMultiplier = { HIGHER, watchesInLoot },
    CoughSoundsEnabled = { HIGHER, voicesOfCoughs },
    BodyTemperatureEnabled = { HIGHER, after(1, nil, catch("pneumonia", 0.5), function(p) return p.stats.warmth or 37 end) },
}

local function with(name, value)
    local settings = Options.defaults()
    settings[name] = value
    return settings
end

for _, option in ipairs(Options.list()) do
    test("setting " .. option.name .. " works", function()
        local proof = PROOFS[option.name]
        check.isTrue(proof ~= nil, "a proof in tests/settings_spec.lua")
        local low, high = option.min, option.max
        if option.type == "boolean" then
            low, high = false, true
        end
        local direction, result = unpack(proof)
        local change = result(with(option.name, high)) - result(with(option.name, low))
        check.isTrue(change * direction > 0, "the promised direction, the change was " .. change)
    end)

    test("setting " .. option.name .. " is described", function()
        local texts = host.read(LUA .. "shared/Translate/EN/Sandbox.json")
        for _, key in ipairs({ option.page, option.translation, option.translation .. "_tooltip" }) do
            check.contains(texts, '"Sandbox_' .. key .. '":')
        end
        check.isTrue(option.default ~= nil, "a default")
    end)
end

test("the code reads only settings that exist", function()
    local options, missing = Options.defaults(), {}
    for _, path in ipairs(host.files(LUA, ".lua")) do
        for name in host.read(path):gmatch("[sS]ettings%.([%u]%w+)") do
            if options[name] == nil then
                missing[#missing + 1] = path:sub(#LUA + 1) .. ": " .. name
            end
        end
    end
    check.none(missing, "settings that are not in sandbox-options.txt")
end)

test("a setting that does not exist is an error", function()
    local Settings = world:require("EHR2/Game/Settings")
    check.equal(Settings.BloodLossMultiplier, 2, "a default")
    check.raises(function() return Settings.BloodLosMultiplier end, "no sandbox setting BloodLosMultiplier")
end)
