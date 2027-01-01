-- Entry point on the player's side: single player and multiplayer clients.

local Log = require "EHR2/Core/Log"
local Version = require "EHR2/Core/Version"
local Env = require "EHR2/Game/Env"

local log = Log.new("EHR2", "Client")

Events.OnGameStart.Add(function()
    log:info("version %s ready, role: %s", Version.VERSION, Env.role())
end)
