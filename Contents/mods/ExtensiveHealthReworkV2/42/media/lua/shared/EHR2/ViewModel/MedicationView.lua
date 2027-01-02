-- The courses of medicine and what too much of them does.
--
--   MedicationView.build(meds)  -> { { item, state = text, tone, doses = text or nil, isLate }, ... }
--   MedicationView.effects(loads)  -> { { text, tone }, ... }      the strongest first

local Drugs = require "EHR2/Domain/Medication/Drugs"
local Medication = require "EHR2/Domain/Medication/Medication"
local Tables = require "EHR2/Core/Tables"

local MedicationView = {}

local KINDS = { "liver", "stomach", "drowsiness" }

local function timeOf(minutes)
    local hours = math.floor(minutes / 60)
    if hours == 0 then
        return { "IGUI_EHR2_Time_Minutes", minutes }
    end
    return minutes % 60 == 0 and { "IGUI_EHR2_Time_Hours", hours } or { "IGUI_EHR2_Time_Both", hours, minutes % 60 }
end

-- Of a homemade drug the character knows only when they took it.
local function stateOf(course)
    if course.ago then
        return course.ago == 0 and { "IGUI_EHR2_Dose_JustNow" } or { "IGUI_EHR2_Dose_Ago", timeOf(course.ago) }, "plain"
    elseif course.nextIn > 0 then
        return { "IGUI_EHR2_Dose_In", timeOf(course.nextIn) }, "plain"
    elseif course.nextIn == 0 then
        return { "IGUI_EHR2_Dose_Now" }, "fair"
    end
    return { "IGUI_EHR2_Dose_Late", timeOf(-course.nextIn) }, "warning"
end

-- Only a cure grows stronger from dose to dose.
local function dosesOf(course)
    if course.ago then
        return nil
    elseif not course.isWorking then
        return { "IGUI_EHR2_Dose_Over" }
    elseif Tables.isEmpty(Drugs.get(course.item).cures) then
        return { "IGUI_EHR2_Dose_Works" }
    end
    return { "IGUI_EHR2_Dose_Strength", course.streak, Medication.FULL_STREAK }
end

function MedicationView.build(meds)
    local list = {}
    for i, course in ipairs(meds) do
        local state, tone = stateOf(course)
        list[i] = { item = course.item, state = state, tone = tone, doses = dosesOf(course), isLate = tone == "warning" }
    end
    return list
end

function MedicationView.effects(loads)
    local list = {}
    for level = 2, 1, -1 do
        for _, kind in ipairs(KINDS) do
            if loads[kind] == level then
                list[#list + 1] = { text = { "IGUI_EHR2_Effect_" .. kind .. "_" .. level },
                    tone = level == 2 and "worst" or "warning" }
            end
        end
    end
    return list
end

return MedicationView
