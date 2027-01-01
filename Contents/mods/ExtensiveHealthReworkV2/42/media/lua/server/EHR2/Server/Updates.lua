-- Keeps the players' clients up to date: a full state for a player who joined or asked, then only what changed, at most
-- once a real second.
--
--   Updates.flush(seconds)     after the simulation ran; seconds is real time

if isClient() then
    return
end

local Sync = require "EHR2/Core/Sync"
local Transport = require "EHR2/Game/Transport"
local Runtime = require "EHR2/Server/Runtime"

local Updates = { SECONDS = 1 }

local sync = Sync.new(Runtime.schema)
local flushed = nil

local function send(patient, isFull)
    local message = sync:message(patient.key, patient.state, isFull)
    if message then
        message.player = patient.player:getPlayerNum()
        Transport.toClient(patient.player, "state", message)
    end
end

function Updates.flush(seconds)
    if flushed and seconds >= flushed and seconds - flushed < Updates.SECONDS then
        return
    end
    flushed = seconds
    for _, patient in ipairs(Runtime.present()) do
        send(patient, false)
    end
end

local function sendEverything(patient)
    send(patient, true)
end

local function forget(patient)
    sync:forget(patient.key)
end

-- The same key can join again without having left, and its client may be a new one that knows nothing.
Runtime.onJoin(forget)
Runtime.onLeave(forget)

Runtime.commands:register("state.full", {
    args = {},
    rate = { count = 5, seconds = 10 },
    handler = sendEverything,
})

return Updates
