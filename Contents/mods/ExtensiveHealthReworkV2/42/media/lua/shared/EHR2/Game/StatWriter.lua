-- The only place that changes the character's stats, by the wishes in StatPlan.
--
--   StatWriter.hold(patient)     every beat; patient = { player, stats }

local StatWriter = {}

function StatWriter.hold(patient)
    for name, ceiling in pairs(patient.stats.ceilings) do
        local stats, stat = patient.player:getStats(), CharacterStat[name]
        if stats:get(stat) > ceiling then
            stats:set(stat, ceiling)
        end
    end
end

return StatWriter
