-- Looking at oneself: when it makes sense, and starting it.
--
--   SelfExam.isPossible(player, known)        known: see Mirror
--   SelfExam.start(player)

require "EHR2/Actions/ExamineSelf"

local SelfExam = {}

-- What is not felt any more cannot be found either.
local function isAnythingFelt(conditions)
    for _, card in ipairs(conditions) do
        if card.level ~= "fading" then
            return true
        end
    end
    return false
end

function SelfExam.isPossible(player, known)
    return isAnythingFelt(known.conditions) and not player:getVehicle()
end

function SelfExam.start(player)
    ISTimedActionQueue.add(EHR2ExamineSelf:new(player))
end

return SelfExam
