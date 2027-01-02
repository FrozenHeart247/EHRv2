-- A character for tests of Domain alone: the real modules in the order of Server/Systems, without the game.
--
--   local patients = Patient.within(world)
--   local p = patients.new({ firstAid = 3 }, { DiseaseSpeed = 2 })    changes of p.seen and of the settings
--   p.luck = 0.5                    what the dice show, a number from 0 to 1 or a function
--   patients.live(p, 300)           five game hours, minute by minute, longer times by five minutes; stops at death
--   patients.take(p, "ExtensiveHealth.CoughSyrup", 3, 240)            three doses, one every 240 minutes
--   patients.view(p)                what the client gets
--   p.said, p.signs, p.faints       what came out of it
--   p.killedBy, p.minutes

local Options = require "support/Options"

local Patient = {}

-- tests/health_spec.lua compares this list with Server/Systems.
Patient.ORDER = { "Blood/Blood", "Blood/Faint", "Knowledge/Knowledge", "Conditions/Weather/Exposure",
    "Medication/Medication", "Immunity/Immunity", "Conditions/Engine", "Temperature/Temperature", "Healing", "MedicalWatch" }

local function healthy()
    return {
        isProtected = false, isAsleep = false, isInVehicle = false, minutesPerDay = 60, hunger = 0, thirst = 0, stress = 0,
        fatigue = 0, panic = 0, pain = 0, health = 100, firstAid = 0, isSickly = false, bleeding = {}, chill = 0,
        coldFactor = 1, air = { airC = 20, gameAirC = 20 }, core = 37, nodes = {},
    }
end

local function change(target, changes)
    for name, value in pairs(changes or {}) do
        target[name] = value
    end
    return target
end

local function addAll(target, list)
    for _, value in ipairs(list) do
        target[#target + 1] = value
    end
end

function Patient.within(world)
    local patients, modules = {}, {}
    local BodyPlan = world:require("EHR2/Core/BodyPlan")
    local StatPlan = world:require("EHR2/Core/StatPlan")
    local schema = world:require("EHR2/Core/Schema").new(1)
    for i, name in ipairs(Patient.ORDER) do
        modules[i] = world:require("EHR2/Domain/" .. name)
        if modules[i].declare then
            modules[i].declare(schema)
        end
    end
    local sync = world:require("EHR2/Core/Sync").new(schema)

    function patients.new(seen, settings)
        local p = {
            state = schema:fresh({ hours = 0, name = "Anna Reed" }), seen = change(healthy(), seen),
            settings = change(Options.defaults(), settings), body = BodyPlan.new(), stats = StatPlan.new(),
            luck = 0.5, said = {}, signs = {}, faints = 0, minutes = 0,
        }
        p.random = function()
            return type(p.luck) == "function" and p.luck() or p.luck
        end
        return p
    end

    function patients.view(p)
        return sync:message("anna", p.state, true).sections
    end

    function patients.step(p, minutes)
        p.body:clear()
        p.stats:clear()
        for _, module in ipairs(modules) do
            module.step(p, minutes)
        end
        p.minutes, p.killedBy = p.minutes + minutes, p.body.killedBy
        addAll(p.said, p.body.lines)
        addAll(p.signs, p.body.signs)
        p.faints = p.faints + (p.body.isFainting and 1 or 0)
    end

    function patients.live(p, minutes)
        local step = minutes > 300 and 5 or 1
        while minutes > 0 and not p.killedBy do
            patients.step(p, math.min(step, minutes))
            minutes = minutes - step
        end
    end

    function patients.take(p, item, count, minutes)
        for _ = 1, count do
            modules[5].take(p, item, 1)
            patients.live(p, minutes)
        end
    end

    return patients
end

return Patient
