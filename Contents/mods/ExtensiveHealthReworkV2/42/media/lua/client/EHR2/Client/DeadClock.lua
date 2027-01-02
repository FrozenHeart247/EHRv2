-- Hides the clock of the game while the only watch on a wrist is a medical one without power. The game shows its clock
-- for everything that can ring, and decides that anew in every frame, so this has to follow right after it. It costs
-- nothing as long as nobody wears a dead watch.

local Watch = require "EHR2/Game/Watch"
local Mirror = require "EHR2/Client/Mirror"

local function isAnyDead(count)
    for num = 0, count - 1 do
        local known = Mirror.of(num)
        if known and known.watch.percent == 0 then
            return true
        end
    end
    return false
end

local function hide()
    local count = getNumActivePlayers()
    if not isAnyDead(count) then
        return
    end
    for num = 0, count - 1 do
        local player = getSpecificPlayer(num)
        if player and Watch.seesTime(player) then
            return
        end
    end
    UIManager.getClock():setVisible(false)
end

Events.OnPreUIDraw.Add(hide)
