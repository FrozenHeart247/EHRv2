-- What the medical watch on the wrist tells its wearer.
--
--   MedicalWatch.declare(schema)     adds the section "watch", for the panel
--   MedicalWatch.step(p)
--
-- state.watch = {
--     charge       of the worn watch, 0 to 1; 0 without a battery, nil when none is worn
--     isEmpty      true when there is no battery in it
--     isNeeded     nobody knows how much blood they have without one, as the settings say
-- }

local Numbers = require "EHR2/Core/Numbers"

local MedicalWatch = {}

local function fresh()
    return { isNeeded = true }
end

local function isValid(watch)
    return (watch.charge == nil or Numbers.isWithin(watch.charge, 0, 1)) and type(watch.isNeeded) == "boolean"
end

local function view(watch)
    local charge = watch.charge
    return { percent = charge and math.ceil(charge * 100), isEmpty = watch.isEmpty, isNeeded = watch.isNeeded }
end

function MedicalWatch.declare(schema)
    schema:section("watch", { fresh = fresh, isValid = isValid, view = view })
end

function MedicalWatch.step(p)
    local worn = p.seen.watch
    p.state.watch = { charge = worn and (worn.charge or 0), isEmpty = worn and not worn.charge or nil,
        isNeeded = p.settings.MedicalWatchRequired }
end

return MedicalWatch
