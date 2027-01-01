-- The characters this Lua state is responsible for: everybody on a server, the local ones in single player.
--
--   Players.list()               living or dead IsoPlayer objects, in the game's order
--   Players.key(player)          names the player in memory and in the server's second copy, or nil while connecting
--   Players.character(player)    { hours, name } as the game keeps them, see Core/Store

local Env = require "EHR2/Game/Env"

local Players = {}

local function onServer()
    local list, online = {}, getOnlinePlayers()
    for i = 0, online:size() - 1 do
        list[#list + 1] = online:get(i)
    end
    return list
end

local function here()
    local list = {}
    for i = 0, getNumActivePlayers() - 1 do
        -- A player who died in split screen leaves an empty place.
        list[#list + 1] = getSpecificPlayer(i)
    end
    return list
end

function Players.list()
    if Env.role() == "server" then
        return onServer()
    end
    return here()
end

-- The save belongs to the account of player 1 on that screen. Players 2 to 4 type a name of their own at every join.
-- The game numbers the players of one connection in a row.
local function accountOf(player, num)
    local first = num > 0 and getPlayerByOnlineID(player:getOnlineID() - num) or player
    return first:getUsername()
end

-- The account name alone is not enough. Players on one screen share it, and in a game hosted through Steam it is the
-- profile name, which nobody checks for repeats. Lua numbers lose the last digits of a Steam id, so the id only helps
-- together with the name. In single player the "account" is the character's name, which may be blank.
function Players.key(player)
    local num = player:getPlayerNum()
    if Env.role() ~= "server" then
        return string.format("single#%d", num)
    end
    local name = accountOf(player, num)
    if not name or name == "" then
        return nil
    end
    return string.format("%s#%.0f#%d", name, player:getSteamID(), num)
end

function Players.character(player)
    local descriptor = player:getDescriptor()
    return {
        hours = player:getHoursSurvived(),
        name = tostring(descriptor:getForename()) .. " " .. tostring(descriptor:getSurname()),
    }
end

return Players
