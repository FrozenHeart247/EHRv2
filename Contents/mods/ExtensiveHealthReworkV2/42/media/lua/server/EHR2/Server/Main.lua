-- Entry point where the health state lives: a dedicated server or a single-player game. A multiplayer client loads
-- this folder too and stops at the first line.

if isClient() then
    return
end

local Log = require "EHR2/Core/Log"
local Version = require "EHR2/Core/Version"
local Env = require "EHR2/Game/Env"
local Air = require "EHR2/Game/Air"

local log = Log.new("EHR2", "Server")

local function started()
    log:info("version %s ready, role: %s, air: %s", Version.VERSION, Env.role(), Air.source())
end

if Env.role() == "server" then
    Events.OnServerStarted.Add(started)
else
    Events.OnGameStart.Add(started)
end
