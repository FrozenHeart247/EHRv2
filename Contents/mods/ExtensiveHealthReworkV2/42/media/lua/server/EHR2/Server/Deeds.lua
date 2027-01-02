-- What happens when a character takes medicine or looks at themselves.

if isClient() then
    return
end

local Engine = require "EHR2/Domain/Conditions/Engine"
local Registry = require "EHR2/Domain/Conditions/Registry"
local Medication = require "EHR2/Domain/Medication/Medication"
local Diagnosis = require "EHR2/Domain/Knowledge/Diagnosis"
local Signs = require "EHR2/Game/Signs"
local Runtime = require "EHR2/Server/Runtime"

local LINES = { sure = "IGUI_EHR2_Say_Sure", likely = "IGUI_EHR2_Say_Likely", unsure = "IGUI_EHR2_Say_Unsure" }

local function take(patient, args)
    Medication.take(patient, args.item, args.portion)
end

-- A deadly disease matters more than a light one, and one that grows more than one that passes.
local function weightOf(def, case)
    return (def.kind == "deadly" and 4 or 0) + (case.isTurning and 0 or 2) + case.at
end

-- Every disease that can be felt gets a name, the character says the one that matters most.
local function examine(patient)
    local most, said = -1, nil
    for _, def in ipairs(Registry.all()) do
        local case = patient.state.conditions[def.id]
        if case and not Engine.isHidden(def, case) then
            local exam = Diagnosis.examine(patient, def, case, #def.stages - Engine.stageAt(def, case.at))
            if weightOf(def, case) > most then
                most, said = weightOf(def, case), exam
            end
        end
    end
    if said then
        Signs.say(patient.player, LINES[said.certainty], "IGUI_EHR2_Condition_" .. said.diagnosis)
    else
        Signs.say(patient.player, "IGUI_EHR2_Say_Nothing")
    end
end

Runtime.onDeed("take", take)
Runtime.onDeed("examine", examine)
