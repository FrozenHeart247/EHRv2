-- Messages between the owner of the state and the players' clients. In single player both are the same Lua state and
-- a message is a direct call with a copy of its data.
--
--   Transport.toClient(player, command, args)      owner -> the client of this player
--   Transport.toServer(player, command, args)      client -> owner; player is a local one
--   Transport.receiveOnServer(handler)             handler(player, command, args)
--   Transport.receiveOnClient(handler)             handler(command, args)
--
-- The game does not tell a client which of its local players a message is for, so args carry that themselves.

local Tables = require "EHR2/Core/Tables"
local Env = require "EHR2/Game/Env"

local Transport = { MODULE = "EHR2" }

local serverHandler, clientHandler = nil, nil

function Transport.toClient(player, command, args)
    if Env.role() == "server" then
        sendServerCommand(player, Transport.MODULE, command, args)
    elseif clientHandler then
        clientHandler(command, Tables.copy(args))
    end
end

function Transport.toServer(player, command, args)
    if Env.role() == "client" then
        sendClientCommand(player, Transport.MODULE, command, args)
    elseif serverHandler then
        serverHandler(player, command, Tables.copy(args))
    end
end

local function onClientCommand(module, command, player, args)
    if module == Transport.MODULE then
        serverHandler(player, command, args)
    end
end

local function onServerCommand(module, command, args)
    if module == Transport.MODULE then
        clientHandler(command, args)
    end
end

function Transport.receiveOnServer(handler)
    serverHandler = handler
    if Env.role() == "server" then
        Events.OnClientCommand.Add(onClientCommand)
    end
end

function Transport.receiveOnClient(handler)
    clientHandler = handler
    if Env.role() == "client" then
        Events.OnServerCommand.Add(onServerCommand)
    end
end

return Transport
