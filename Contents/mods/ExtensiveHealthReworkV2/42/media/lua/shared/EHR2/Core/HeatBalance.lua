-- One tick of the game's own heat balance: by how many degrees this much heat changes the body temperature. What a cold
-- room takes from the body has to go by the same rules, or the body cools faster there than outdoors at the same air.
--
--   local change, whole = HeatBalance.change(heat, units, core, normal)     units: GameTime:getMultiplier() of the tick
--
-- From Thermoregulator.updateHeatDeltas. Its oddest rule is the last one: the game takes its own change of more than
-- 0.001 degrees in a tick for the work of somebody else, and keeps only half of it. So a body cools half as fast in
-- hard frost, and at a low frame rate in any. whole: the change without that rule.

local HeatBalance = {}

local DEGREES, NOTICED = 0.00025, 0.001

function HeatBalance.change(heat, units, core, normal)
    local change = heat * units * DEGREES
    if change < 0 and core > normal then
        change = change * (1 + (core - normal) / 2)
    elseif change > 0 and core < normal then
        change = change * (1 + (normal - core) / 4)
    end
    return math.abs(change) > NOTICED and change / 2 or change, change
end

return HeatBalance
