-- Takes the battery out of a medical watch or puts one in. The class is global: a server builds the action from the
-- global table by this name and fills the arguments of new() from the fields with the same names.

require "TimedActions/ISBaseTimedAction"
local Watch = require "EHR2/Game/Watch"

EHR2ChangeWatchBattery = ISBaseTimedAction:derive("EHR2ChangeWatchBattery")

-- As long as in the radios of the game.
local DURATION = 30

function EHR2ChangeWatchBattery:isValid()
    local inventory = self.character:getInventory()
    return Watch.isWatch(self.watch) and inventory:containsRecursive(self.watch)
        and (not self.battery or inventory:containsRecursive(self.battery))
end

-- Nothing is taken and nothing is given before this, so a stopped action loses nothing.
function EHR2ChangeWatchBattery:complete()
    if not self:isValid() then
        return false
    end
    if self.battery then
        return Watch.insert(self.character, self.watch, self.battery)
    end
    return Watch.remove(self.character, self.watch)
end

function EHR2ChangeWatchBattery:getDuration()
    return self.character:isTimedActionInstant() and 1 or DURATION
end

-- battery: nil to take the old one out.
function EHR2ChangeWatchBattery:new(character, watch, battery)
    local action = ISBaseTimedAction.new(self, character)
    action.watch, action.battery = watch, battery
    action.stopOnWalk = false
    action.stopOnRun = true
    action.maxTime = action:getDuration()
    return action
end

return EHR2ChangeWatchBattery
