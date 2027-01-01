-- Keeps our share of a body field (pain, stiffness) apart from the game's own. The game lowers the field all the time
-- and raises it on injuries. Whatever changed since our last write is the game's doing, so no decay formula is needed
-- and it does not matter when the game pauses the decay.
--
--   local ledger = Ledger.new(value, ours, limit)     ours: our share already in the field, for example after a load
--   field = ledger:settle(value, want)                want: our share from now on, 0 takes it back
--   ledger:wrote(value)                               what the field reads after the write; the game rounds it
--
-- limit: the field never goes above it because of us. nil when the field has no upper end.

local Ledger = {}
Ledger.__index = Ledger

-- After a fall the game sets stiffness to 100 outright. Our share is gone then, all of it is the game's.
local OUTRIGHT = 99

function Ledger.new(value, ours, limit)
    return setmetatable({ vanilla = math.max(0, value - ours), ours = ours, last = value, limit = limit }, Ledger)
end

function Ledger:settle(value, want)
    if self.limit and value > OUTRIGHT and value > self.last then
        self.vanilla = value
    else
        self.vanilla = math.max(0, self.vanilla + value - self.last)
    end
    self.ours = math.max(0, math.min(want, (self.limit or math.huge) - self.vanilla))
    return self.vanilla + self.ours
end

function Ledger:wrote(value)
    self.last = value
end

return Ledger
