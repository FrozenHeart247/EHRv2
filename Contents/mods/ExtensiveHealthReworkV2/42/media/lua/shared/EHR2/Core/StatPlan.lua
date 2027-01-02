-- What the health modules want from the character's stats. They only ask, Game/StatWriter writes. Like BodyPlan it is
-- made anew in every step.
--
--   stats:atMost("ENDURANCE", 0.45, { by = "blood" })       on the game's own scale of the stat
--   stats:raise("FATIGUE", 0.5, 0.04, { by = "cold" })      grows by 0.04 a game hour until it reaches 0.5
--   stats:share("SICKNESS", 0.3, { by = "pneumonia" })      our share on top of what the game and other mods put there
--   stats:warm(38.5, { by = "pneumonia" })                  the body temperature rises to this many degrees
--   stats:cool(7.5, { by = "room" })                        heat lost to a cold room, see Core/HeatBalance
--
-- When several modules want the same, the strongest wish counts.

local StatPlan = {}
StatPlan.__index = StatPlan

function StatPlan.new()
    local plan = setmetatable({}, StatPlan)
    plan:clear()
    return plan
end

function StatPlan:clear()
    self.ceilings, self.rises, self.shares = {}, {}, {}
    self.warmth = nil
    self.chill = 0
end

function StatPlan:atMost(stat, value)
    self.ceilings[stat] = math.min(value, self.ceilings[stat] or value)
end

function StatPlan:raise(stat, upTo, perHour)
    local rise = self.rises[stat] or { upTo = 0, perHour = 0 }
    rise.upTo, rise.perHour = math.max(rise.upTo, upTo), math.max(rise.perHour, perHour)
    self.rises[stat] = rise
end

function StatPlan:share(stat, amount)
    if amount > (self.shares[stat] or 0) then
        self.shares[stat] = amount
    end
end

function StatPlan:warm(celsius)
    self.warmth = math.max(celsius, self.warmth or celsius)
end

function StatPlan:cool(heat)
    self.chill = math.max(self.chill, heat)
end

return StatPlan
