-- Probe 1: a timed action that uses up one item in complete(). The class has to be global: the server builds the action
-- from the global table by this name.

require "TimedActions/ISBaseTimedAction"

EhrProbeTakeAction = ISBaseTimedAction:derive("EhrProbeTakeAction")

-- What ran for each token on this side: trace.T1 = { start = 1, complete = 1 }
EhrProbeTakeAction.trace = {}

local function mark(action, what)
    local trace = EhrProbeTakeAction.trace
    trace[action.token] = trace[action.token] or {}
    trace[action.token][what] = (trace[action.token][what] or 0) + 1
end

function EhrProbeTakeAction:isValid()
    -- On a client the item may already be gone when the server's "done" arrives.
    return isClient() or self.item ~= nil
end

function EhrProbeTakeAction:start()
    mark(self, "start")
end

function EhrProbeTakeAction:serverStart()
    mark(self, "serverStart")
end

function EhrProbeTakeAction:serverStop()
    mark(self, "serverStop")
end

function EhrProbeTakeAction:stop()
    mark(self, "stop")
    ISBaseTimedAction.stop(self)
end

function EhrProbeTakeAction:perform()
    mark(self, "perform")
    ISBaseTimedAction.perform(self)
end

function EhrProbeTakeAction:complete()
    local inventory = self.character:getInventory()
    if not self.item or not inventory:contains(self.item) then
        mark(self, "refused")
        return false
    end
    inventory:Remove(self.item)
    if isServer() then
        sendRemoveItemFromContainer(inventory, self.item)
    end
    mark(self, "complete")
    return true
end

function EhrProbeTakeAction:getDuration()
    return 100
end

function EhrProbeTakeAction:new(character, item, token)
    local action = ISBaseTimedAction.new(self, character)
    action.item = item
    action.token = token
    action.stopOnWalk = false
    action.stopOnRun = false
    action.stopOnAim = false
    action.maxTime = action:getDuration()
    return action
end
