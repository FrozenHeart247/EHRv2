-- What a character knows about diseases in general. Whether they have one is another question, see Diagnosis.
--
--   Knowledge.declare(schema)       adds the section "knowledge": { [disease id] = true }
--   Knowledge.step(p)               First Aid teaches, every disease at its own level
--   Knowledge.learn(p, id)          from a flyer or the radio -> true when it was new
--   Knowledge.has(p, id)

local DebugActions = require "EHR2/Core/DebugActions"
local Registry = require "EHR2/Domain/Conditions/Registry"

local Knowledge = {}

local function fresh()
    return {}
end

local function isValid(knowledge)
    for id, isKnown in pairs(knowledge) do
        if type(id) ~= "string" or isKnown ~= true then
            return false
        end
    end
    return true
end

local function view(knowledge)
    return knowledge
end

function Knowledge.declare(schema)
    schema:section("knowledge", { fresh = fresh, isValid = isValid, view = view })
end

function Knowledge.has(p, id)
    return p.state.knowledge[id] == true
end

function Knowledge.learn(p, id)
    if Knowledge.has(p, id) then
        return false
    end
    p.state.knowledge[id] = true
    return true
end

function Knowledge.step(p)
    for _, def in ipairs(Registry.all()) do
        if p.seen.firstAid >= def.learnedAt then
            Knowledge.learn(p, def.id)
        end
    end
end

local function debugValues()
    return { "-", "+" }
end

local function debugRun(p, value)
    for _, def in ipairs(Registry.all()) do
        p.state.knowledge[def.id] = value == "+" or nil
    end
end

DebugActions.add({ id = "knowledge", values = debugValues, run = debugRun })

return Knowledge
