-- Entry point where the health state lives: a dedicated server or a single-player game. A multiplayer client loads
-- this folder too and stops at the first line.

if isClient() then
    return
end

local Beat = require "EHR2/Core/Beat"
local Log = require "EHR2/Core/Log"
local Version = require "EHR2/Core/Version"
local Env = require "EHR2/Game/Env"
local Air = require "EHR2/Game/Air"
local Runtime = require "EHR2/Server/Runtime"
local Updates = require "EHR2/Server/Updates"
require "EHR2/Server/Systems"

local log = Log.new("EHR2", "Server")
local beat = Beat.new()
local gameTime = nil

-- One call into the game per tick, everything else waits for the beat.
local function onTick()
    if not gameTime then
        return
    end
    local units, ticks = beat:add(gameTime:getMultiplier())
    if units then
        Runtime.beat(units, ticks, gameTime:getWorldAgeHours())
    end
    Runtime.run()
    if units then
        Updates.flush(getTimestampMs() / 1000)
    end
end

local function onServerTick()
    Runtime.guard()
    onTick()
end

local function started()
    gameTime = getGameTime()
    Runtime.tidy()
    log:info("version %s ready, role: %s, air: %s", Version.VERSION, Env.role(), Air.source())
end

if Env.role() == "server" then
    Events.OnServerStarted.Add(started)
    Events.OnTick.Add(onServerTick)
else
    Events.OnGameStart.Add(started)
    Events.OnTick.Add(onTick)
    -- The game saves between two OnTick, but never before OnTickEvenPaused of the same frame.
    Events.OnTickEvenPaused.Add(Runtime.guard)
end
