-- What the health modules want from the character's stats. They only ask, Game/StatWriter writes. Like BodyPlan it is
-- made anew in every step.
--
--   stats:atMost("ENDURANCE", 0.45, { by = "blood" })     on the game's own scale of the stat
--
-- When several modules limit the same stat, the strictest limit counts.

local StatPlan = {}
StatPlan.__index = StatPlan

function StatPlan.new()
    return setmetatable({ ceilings = {} }, StatPlan)
end

function StatPlan:clear()
    self.ceilings = {}
end

function StatPlan:atMost(stat, value)
    self.ceilings[stat] = math.min(value, self.ceilings[stat] or value)
end

return StatPlan
