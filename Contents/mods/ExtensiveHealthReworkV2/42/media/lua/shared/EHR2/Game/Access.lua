-- Who may use the debug menu: everybody in a single-player game started in debug mode, on a server those whose role
-- may use the game's own health cheats.

local Env = require "EHR2/Game/Env"

local Access = {}

function Access.mayDebug(player)
    if Env.role() == "single" then
        return isDebugEnabled()
    end
    return player:getRole():hasCapability(Capability.UseHealthCheat)
end

return Access
