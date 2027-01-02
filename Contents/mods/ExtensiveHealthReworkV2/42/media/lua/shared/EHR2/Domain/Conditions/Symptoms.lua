-- Turns the numbers of a disease's stage into wishes. A stage may have:
--
--   cold = 65                 strength of the game's own cold: its moodle, and sneezes instead of coughs
--   sneeze = 3, cough = 1     about how many game hours lie between two of them
--   isCoughSevere = true      the cough sounds worse
--   fever = 38.5              degrees
--   sickness = 0.3            the game's "sick" moodle starts at 0.25, its last level at 0.9 costs health
--   fatigue = 0.5             tiredness grows up to this
--   endurance = 0.7           endurance stays below this
--   pain = { Torso_Upper = 20 }
--
-- Drugs soften fever, cough, fatigue and pain, see Medication.relief.

local Medication = require "EHR2/Domain/Medication/Medication"
local Temperature = require "EHR2/Domain/Temperature/Temperature"
local Tiredness = require "EHR2/Domain/Tiredness"

local Symptoms = {}

-- The names the client gets, in the order of the card.
Symptoms.NAMES = { "fever", "cough", "sneeze", "pain", "fatigue", "endurance", "sickness" }

local FATIGUE_PER_HOUR = 0.05

-- Less than this gives no moodle.
local FELT_SICKNESS = 0.25

-- A character who is getting over a disease feels it half as much.
local RECOVERING = 0.5

local function relieved(p, name, amount)
    return amount * (1 - Medication.relief(p, name))
end

local function nextSign(p)
    return 0.7 + 0.6 * p.random()
end

-- case.sign: what is left until the next one, in times of `hours`. So a worse stage or a syrup changes the rest of the
-- waiting too. A sleeper keeps quiet and starts soon after waking.
local function makeNoise(p, case, kind, hours, ease, minutes)
    case.sign = math.max(0, (case.sign or nextSign(p)) - minutes * ease / (hours * 60))
    if case.sign == 0 and not p.seen.isAsleep then
        case.sign = nextSign(p)
        p.body:sign(kind)
    end
end

local function noises(p, stage, case, ease, minutes)
    local relief = 1 - Medication.relief(p, "cough")
    if stage.cough then
        makeNoise(p, case, stage.isCoughSevere and "severeCough" or "cough", stage.cough, ease * relief, minutes)
    elseif stage.sneeze then
        makeNoise(p, case, "sneeze", stage.sneeze, ease * relief, minutes)
    else
        case.sign = nil
    end
end

local function easeOf(case)
    return case.isTurning and RECOVERING or 1
end

function Symptoms.apply(p, def, case, stage, minutes)
    local by, ease = { by = def.id }, easeOf(case)
    noises(p, stage, case, ease, minutes)
    if stage.cold then
        p.body:cold(stage.cold * ease)
    end
    if stage.fever then
        Temperature.fever(p, relieved(p, "fever", (stage.fever - Temperature.NORMAL) * ease), by)
    end
    if stage.sickness then
        p.stats:share("SICKNESS", stage.sickness * ease, by)
    end
    if stage.fatigue then
        Tiredness.add(p, relieved(p, "fatigue", stage.fatigue * ease), FATIGUE_PER_HOUR, by)
    end
    if stage.endurance then
        p.stats:atMost("ENDURANCE", 1 - (1 - stage.endurance) * ease, by)
    end
    for part, amount in pairs(stage.pain or {}) do
        p.body:pain(part, relieved(p, "pain", amount * ease), by)
    end
end

-- What the character can notice in this stage.
function Symptoms.names(stage, case)
    local names = {}
    for _, name in ipairs(Symptoms.NAMES) do
        if stage[name] and (name ~= "sickness" or stage.sickness * easeOf(case) >= FELT_SICKNESS) then
            names[#names + 1] = name
        end
    end
    return names
end

return Symptoms
