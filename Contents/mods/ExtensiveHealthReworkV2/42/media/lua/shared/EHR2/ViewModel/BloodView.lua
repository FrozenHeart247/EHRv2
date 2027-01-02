-- The blood of a character. How much it is only a medical watch tells, everybody else just feels it.
--
--   BloodView.build(blood, watch)  -> {
--       tone, feeling = text            always
--       missing = text                  why there are no numbers, and then nothing of the following:
--       percent, ml, full               numbers
--       loss = text                     nil when nothing bleeds
--       charge, chargeTone              of the watch in percent, nil without one
--   }

local Blood = require "EHR2/Domain/Blood/Blood"

local BloodView = {}

local TONES = { healthy = "good", mild = "fair", moderate = "warning", critical = "worst" }

-- Below this the battery of the watch is worth a look.
local LOW_CHARGE = 10

local function missingOf(watch)
    if not watch.isNeeded or (watch.percent or 0) > 0 then
        return nil
    end
    return { watch.isEmpty and "IGUI_EHR2_Blood_NoBattery" or watch.percent and "IGUI_EHR2_Blood_NoPower"
        or "IGUI_EHR2_Blood_NoWatch" }
end

function BloodView.build(blood, watch)
    local view = { tone = TONES[blood.stage], feeling = { "IGUI_EHR2_Blood_Feeling_" .. blood.stage },
        missing = missingOf(watch), charge = watch.percent }
    if watch.percent then
        view.chargeTone = watch.percent <= LOW_CHARGE and "warning" or "plain"
    end
    if not view.missing then
        view.percent, view.ml, view.full = math.floor(blood.ml / Blood.FULL * 100 + 0.5), blood.ml, Blood.FULL
        view.loss = blood.loss > 0 and { "IGUI_EHR2_Blood_Loss", blood.loss } or nil
    end
    return view
end

return BloodView
