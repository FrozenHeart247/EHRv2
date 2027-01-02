-- The health modules in the order of their steps (docs/ARCHITECTURE.md, section 6).

if isClient() then
    return
end

local Blood = require "EHR2/Domain/Blood/Blood"
local Faint = require "EHR2/Domain/Blood/Faint"
local Engine = require "EHR2/Domain/Conditions/Engine"
local Exposure = require "EHR2/Domain/Conditions/Weather/Exposure"
local Healing = require "EHR2/Domain/Healing"
local Immunity = require "EHR2/Domain/Immunity/Immunity"
local Knowledge = require "EHR2/Domain/Knowledge/Knowledge"
local Medication = require "EHR2/Domain/Medication/Medication"
local MedicalWatch = require "EHR2/Domain/MedicalWatch"
local Temperature = require "EHR2/Domain/Temperature/Temperature"
local Watch = require "EHR2/Game/Watch"
local Runtime = require "EHR2/Server/Runtime"

for _, module in ipairs({ Blood, Faint, Knowledge, Exposure, Medication, Immunity, Engine, Healing,
    MedicalWatch }) do
    module.declare(Runtime.schema)
end

Runtime.onStep("blood", Blood.step)
Runtime.onStep("faint", Faint.step)
Runtime.onStep("knowledge", Knowledge.step)
Runtime.onStep("exposure", Exposure.step)
Runtime.onStep("medication", Medication.step)
Runtime.onStep("immunity", Immunity.step)
Runtime.onStep("conditions", Engine.step)
Runtime.onStep("temperature", Temperature.step)
Runtime.onStep("healing", Healing.step)
Runtime.onStep("watch", MedicalWatch.step)

local function wearDown(patient, minutes)
    local watch = Watch.worn(patient.player)
    if watch then
        Watch.drain(patient.player, watch, minutes / 60)
    end
end

Runtime.onStep("battery", wearDown)
