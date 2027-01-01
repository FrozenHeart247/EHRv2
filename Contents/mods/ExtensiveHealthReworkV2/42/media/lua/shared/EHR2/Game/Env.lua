-- Where this Lua state runs.
--
--   "server"   dedicated server, or the server process of a hosted game: owns the state
--   "client"   a player connected to a server: shows what the server sends
--   "single"   single player: owns the state and shows it

local Env = {}

function Env.role()
    if isServer() then
        return "server"
    end
    if isClient() then
        return "client"
    end
    return "single"
end

-- True where the simulation runs and the health state lives.
function Env.ownsState()
    return Env.role() ~= "client"
end

return Env
