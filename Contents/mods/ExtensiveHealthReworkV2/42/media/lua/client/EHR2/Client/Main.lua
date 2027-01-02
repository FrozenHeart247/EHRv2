-- Entry point on the player's side: single player and multiplayer clients.

local Beat = require "EHR2/Core/Beat"
local Log = require "EHR2/Core/Log"
local Version = require "EHR2/Core/Version"
local Env = require "EHR2/Game/Env"
local Transport = require "EHR2/Game/Transport"
local DebugWindow = require "EHR2/Client/DebugWindow"
local Faint = require "EHR2/Client/Faint"
local Mirror = require "EHR2/Client/Mirror"
local Signs = require "EHR2/Client/Signs"

-- Beats between two requests for the full state, about five seconds.
local PATIENCE = 10

local log = Log.new("EHR2", "Client")
local beat = Beat.new()
local gameTime = nil
local asked = {}

local function ask(playerNum)
    local player = getSpecificPlayer(playerNum)
    if player then
        asked[playerNum] = 0
        Transport.toServer(player, "state.full", {})
    end
end

local function update(message)
    local isFirst = Mirror.of(message.player) == nil
    if not Mirror.receive(message) then
        -- One request is enough, the next ones come from onTick.
        if not asked[message.player] then
            ask(message.player)
        end
        return
    end
    asked[message.player] = nil
    if isFirst then
        log:info("state of player %d received", message.player)
    end
end

local HANDLERS = { state = update, wake = Faint.wake, faint = Faint.start, say = Signs.say, noise = Signs.noise,
    debug = DebugWindow.receive }

local function receive(command, message)
    local handler = HANDLERS[command]
    if handler then
        handler(message)
    end
end

-- Login sends the whole modData here, and a mod on the server can send it again at any time. Without this copy the
-- hotbar and Lifestyle cannot send it back to the server. In single player it is the living state itself and must stay.
local function dropCopies()
    for i = 0, getNumActivePlayers() - 1 do
        local player = getSpecificPlayer(i)
        if player then
            player:getModData().EHR2 = nil
        end
    end
end

-- Only in multiplayer. Asks for the state until it arrives.
local function onTick()
    if not gameTime or not beat:add(gameTime:getMultiplier()) then
        return
    end
    dropCopies()
    for i = 0, getNumActivePlayers() - 1 do
        if asked[i] then
            asked[i] = asked[i] + 1
        end
        if (not Mirror.of(i) and not asked[i]) or (asked[i] and asked[i] >= PATIENCE) then
            ask(i)
        end
    end
end

local function started()
    gameTime = getGameTime()
    if Env.role() == "client" then
        -- Not in the first beat, half a second later: Lifestyle sends the modData back sooner than that.
        dropCopies()
    end
    log:info("version %s ready, role: %s", Version.VERSION, Env.role())
end

Transport.receiveOnClient(receive)
Events.OnGameStart.Add(started)
Events.OnTick.Add(Faint.step)
if Env.role() == "client" then
    Events.OnTick.Add(onTick)
end
