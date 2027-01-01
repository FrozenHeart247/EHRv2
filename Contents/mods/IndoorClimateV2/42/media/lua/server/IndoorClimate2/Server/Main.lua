-- Entry point of the room simulation: a dedicated server or a single-player game. A multiplayer client loads this
-- folder too and stops at the first line.

if isClient() then
    return
end

-- EHR V2 is always there: mod.info requires it, and the game loads a required mod itself or leaves the addon out.
local Log = require "EHR2/Core/Log"
local Air = require "EHR2/Game/Air"
local Version = require "IndoorClimate2/Version"

local log = Log.new("IndoorClimate2", "Server")

-- No rooms are simulated yet, so EHR V2 keeps using the game's air.
local function sample()
    return nil
end

if Air.provide("indoor_climate", { sample = sample }) then
    log:info("version %s connected to EHR V2", Version.VERSION)
end
