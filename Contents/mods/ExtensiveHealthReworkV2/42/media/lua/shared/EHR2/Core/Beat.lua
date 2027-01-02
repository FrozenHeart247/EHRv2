-- The rhythm of the corrections to the vanilla body. The game's own body runs on GameTime:getMultiplier(), 48 units per
-- real second at normal speed whatever the length of the day, so the corrections count the same units.
--
--   local beat = Beat.new()
--   local units, ticks = beat:add(multiplier)      every tick; nil until a beat is due, then the units and the ticks
--                                                  since the last one
--
-- A correction that depends on time uses the returned units: a beat is a little longer than UNITS at a low frame rate
-- and much longer when the game runs fast.

local Beat = {}
Beat.__index = Beat

Beat.UNITS = 24

function Beat.new()
    return setmetatable({ units = 0, ticks = 0 }, Beat)
end

function Beat:add(multiplier)
    self.units, self.ticks = self.units + multiplier, self.ticks + 1
    if self.units < Beat.UNITS then
        return nil
    end
    local units, ticks = self.units, self.ticks
    self.units, self.ticks = 0, 0
    return units, ticks
end

return Beat
