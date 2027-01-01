-- Every sandbox setting changes something, and in the promised direction. A new one needs an entry in PROOFS: what a
-- higher value (or "on") does to a number, and how to get that number.

local World = require "support/World"
local Options = require "support/Options"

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

local LOWER, HIGHER = -1, 1

local PROOFS = {
    BloodLossMultiplier = { LOWER, mlOf(5000, wound) },
    BloodThresholdHealthy = { LOWER, healthAt(4200) },
    BloodThresholdMild = { LOWER, healthAt(3700) },
    BloodThresholdModerate = { LOWER, healthAt(3000) },
    BloodRegenEnabled = { HIGHER, mlOf(4000) },
    BloodRegenDelayHours = { LOWER, afterBleeding },
    BloodRegenRatePerHour = { HIGHER, mlOf(4000) },
    BloodRegenMinimumPercent = { LOWER, mlOf(1500) },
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
        for _, language in ipairs({ "EN", "RU" }) do
            local texts = host.read(LUA .. "shared/Translate/" .. language .. "/Sandbox.json")
            for _, key in ipairs({ option.page, option.translation, option.translation .. "_tooltip" }) do
                check.contains(texts, '"Sandbox_' .. key .. '":')
            end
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
