-- What drugs cost the body. Every dose carries loads, and the loads of all doses of all drugs add up, so nobody has to
-- list which two drugs do not go together: two antibiotics, a dose too early or two tablets for a fever all break the
-- same rule. One usual dose is 1 and goes unnoticed, any two drugs with the same load do not.
--
--   Loads.apply(p, loads, minutes)       loads = { liver = 2, stomach = 1 } -> what the character feels: { liver = 1 },
--                                        the number of the row below
--   Loads.levelOf(kind, load)            -> the row and its number, or nil

local Tiredness = require "EHR2/Domain/Tiredness"

local Loads = {}

-- From `from` on the character feels it, the last fitting row counts.
Loads.KINDS = {
    liver = {
        { from = 1.5, sickness = 0.3 },
        { from = 2.5, sickness = 0.55, damage = 3 },
    },
    stomach = {
        { from = 1.5, sickness = 0.3, pain = 12 },
        { from = 2.5, sickness = 0.55, pain = 25, hunger = 0.08 },
    },
    drowsiness = {
        { from = 1.5, fatigue = 0.62, rate = 0.15 },
        { from = 2.5, fatigue = 0.82, rate = 0.3 },
    },
}

function Loads.levelOf(kind, load)
    local found, number = nil, nil
    for i, level in ipairs(Loads.KINDS[kind]) do
        if load >= level.from then
            found, number = level, i
        end
    end
    return found, number
end

function Loads.apply(p, loads, minutes)
    local felt = {}
    for kind, load in pairs(loads) do
        local level, number = Loads.levelOf(kind, load)
        if level then
            local by = { by = kind }
            felt[kind] = number
            p.stats:share("SICKNESS", level.sickness or 0, by)
            p.body:pain("Torso_Lower", level.pain or 0, by)
            p.body:damage((level.damage or 0) * minutes / 60, by)
            if level.hunger then
                p.stats:raise("HUNGER", 1, level.hunger, by)
            end
            if level.fatigue then
                Tiredness.add(p, level.fatigue, level.rate, by)
            end
        end
    end
    return felt
end

return Loads
