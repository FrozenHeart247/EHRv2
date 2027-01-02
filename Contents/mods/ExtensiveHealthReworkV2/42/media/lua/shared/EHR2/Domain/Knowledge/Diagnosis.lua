-- A character looks at their symptoms and decides what it is. They can be wrong, but only between diseases that look
-- alike. First Aid and knowledge make a mistake rarer, a severe disease is easier to tell.
--
--   Diagnosis.chanceOfMistake(level, isKnown, stagesLeft)
--   Diagnosis.certainty(chance)          "sure", "likely" or "unsure"
--   Diagnosis.examine(p, def, case, stagesLeft)   -> case.exam, or the old one when nothing has changed since
--   Diagnosis.isValid(exam)
--
-- case.exam = { diagnosis = disease id, certainty, level, stagesLeft, known }
--
-- The word must not give the truth away. Who knows a cold but not pneumonia is wrong more rarely about a cold, yet cannot
-- know which of the two it is, so the word follows from the largest chance of a mistake among the similar diseases.
--
-- Without the old answer one could ask again until the truth is the most frequent one.

local Numbers = require "EHR2/Core/Numbers"
local Registry = require "EHR2/Domain/Conditions/Registry"
local Knowledge = require "EHR2/Domain/Knowledge/Knowledge"

local Diagnosis = {}

local AT_ZERO, PER_LEVEL = 0.60, 0.075
-- Who knows the disease is wrong this much more rarely.
local KNOWN = 0.35
-- By stages left after this one: the last, the one before it, the others.
local CLARITY = { [0] = 1 / 2.5, [1] = 1 / 1.5 }

local SURE, LIKELY = 0.03, 0.20
local CERTAINTIES = { sure = true, likely = true, unsure = true }

function Diagnosis.chanceOfMistake(level, isKnown, stagesLeft)
    return math.max(0, AT_ZERO - PER_LEVEL * level) * (isKnown and KNOWN or 1) * (CLARITY[stagesLeft] or 1)
end

function Diagnosis.certainty(chance)
    return chance <= SURE and "sure" or chance <= LIKELY and "likely" or "unsure"
end

function Diagnosis.isValid(exam)
    return exam == nil or type(exam) == "table" and type(exam.diagnosis) == "string"
        and CERTAINTIES[exam.certainty] == true and Numbers.isWithin(exam.level, 0, math.huge)
        and Numbers.isWithin(exam.stagesLeft, 0, math.huge)
end

local function guess(p, def, chance)
    local others = Registry.lookalikes(def.id)
    if #others == 0 or p.random() >= chance then
        return def.id
    end
    return others[math.min(#others, math.floor(p.random() * #others) + 1)]
end

-- How many of the diseases between which a mistake is possible the character knows, and whether that is all of them.
local function knownAround(p, def)
    local known, others = Knowledge.has(p, def.id) and 1 or 0, Registry.lookalikes(def.id)
    for _, id in ipairs(others) do
        known = known + (Knowledge.has(p, id) and 1 or 0)
    end
    return known, known == #others + 1
end

function Diagnosis.examine(p, def, case, stagesLeft)
    local level, old = p.seen.firstAid, case.exam
    local known, isAllKnown = knownAround(p, def)
    if old and old.level == level and old.stagesLeft == stagesLeft and old.known == known then
        return old
    end
    -- Nothing looks like it: there is nothing to confuse it with.
    local isClear = #Registry.lookalikes(def.id) == 0
    local chance = Diagnosis.chanceOfMistake(level, Knowledge.has(p, def.id), stagesLeft)
    case.exam = {
        diagnosis = guess(p, def, chance),
        certainty = Diagnosis.certainty(isClear and 0 or Diagnosis.chanceOfMistake(level, isAllKnown, stagesLeft)),
        level = level, stagesLeft = stagesLeft, known = known,
    }
    return case.exam
end

return Diagnosis
