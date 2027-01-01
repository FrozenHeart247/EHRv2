-- Keeps the pain or stiffness we add to a body part apart from the game's own. The game lowers both fields all the time
-- and raises them on injuries. Whatever changed since the last look is the game's doing, so no decay formula is needed
-- and it does not matter when the game pauses the decay.

local Ledger = {}

-- The game cuts stiffness off at 100, what it adds above that would be lost for us too. So we stop a little below.
local LIMIT = { pain = math.huge, stiffness = 90 }

function Ledger.read(part, kind)
    if kind == "pain" then
        return part:getAdditionalPain()
    end
    return part:getStiffness()
end

function Ledger.write(part, kind, value)
    if kind == "pain" then
        part:setAdditionalPain(value)
    else
        part:setStiffness(value)
    end
end

-- ours: how much of the field is our share already, for example after loading a save.
function Ledger.new(part, kind, ours)
    local value = Ledger.read(part, kind)
    return { part = part, kind = kind, ours = ours, vanilla = math.max(0, value - ours), last = value }
end

-- want: our share from now on, 0 takes it back.
function Ledger.settle(ledger, want)
    local value = Ledger.read(ledger.part, ledger.kind)
    if ledger.kind == "stiffness" and value > 99 and value > ledger.last then
        -- After a fall the game sets 100 outright. Our share is gone then, all of it is the game's.
        ledger.vanilla = value
    else
        ledger.vanilla = math.max(0, ledger.vanilla + value - ledger.last)
    end
    ledger.ours = math.max(0, math.min(want, LIMIT[ledger.kind] - ledger.vanilla))
    Ledger.write(ledger.part, ledger.kind, ledger.vanilla + ledger.ours)
    ledger.last = Ledger.read(ledger.part, ledger.kind)
end

return Ledger
