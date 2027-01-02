-- The character looks at themselves for a while and decides what they have. The class is global: a server builds the
-- action from the global table by this name.

require "TimedActions/ISBaseTimedAction"
local Deeds = require "EHR2/Game/Deeds"

EHR2ExamineSelf = ISBaseTimedAction:derive("EHR2ExamineSelf")

-- About ten real seconds.
local DURATION = 480

function EHR2ExamineSelf:isValid()
    return true
end

function EHR2ExamineSelf:start()
    self:setActionAnim("Loot")
end

function EHR2ExamineSelf:complete()
    Deeds.tell(self.character, "examine", {})
    return true
end

function EHR2ExamineSelf:getDuration()
    if self.character:isTimedActionInstant() then
        return 1
    end
    return DURATION
end

function EHR2ExamineSelf:new(character)
    local action = ISBaseTimedAction.new(self, character)
    action.stopOnWalk = true
    action.stopOnRun = true
    action.maxTime = action:getDuration()
    return action
end

return EHR2ExamineSelf
