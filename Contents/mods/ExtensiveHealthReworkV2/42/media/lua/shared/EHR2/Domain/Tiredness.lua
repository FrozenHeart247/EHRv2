-- The tiredness that a disease or a drug brings. Most servers play without sleep, and there the game keeps the tiredness
-- at 0. The same weakness shows in the endurance then, so that nothing goes without consequences.
--
--   Tiredness.add(p, 0.62, 0.15, { by = "drowsiness" })      grows by 0.15 a game hour up to 0.62

local Tiredness = {}

-- Endurance lost at a full tiredness: two drowsy drugs bring the first level of the game's moodle.
local WEAKNESS = 0.6

function Tiredness.add(p, upTo, perHour, by)
    if p.seen.isNeverTired then
        p.stats:atMost("ENDURANCE", 1 - WEAKNESS * upTo, by)
    else
        p.stats:raise("FATIGUE", upTo, perHour, by)
    end
end

return Tiredness
