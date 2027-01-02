-- The server's side of the debug menu: carries out its actions and tells the whole truth about a character, but only to
-- those who may use it.

if isClient() then
    return
end

local DebugActions = require "EHR2/Core/DebugActions"
local Tables = require "EHR2/Core/Tables"
local Access = require "EHR2/Game/Access"
local Transport = require "EHR2/Game/Transport"
local Runtime = require "EHR2/Server/Runtime"

local function run(patient, args)
    if Access.mayDebug(patient.player) then
        DebugActions.run(patient, args.id, args.value)
    end
end

-- The state as it is, and the numbers of the last step.
local function show(patient)
    if not Access.mayDebug(patient.player) then
        return
    end
    Transport.toClient(patient.player, "debug", {
        player = patient.player:getPlayerNum(),
        state = Tables.copy(patient.state),
        seen = Tables.copy(patient.seen or {}),
    })
end

Runtime.commands:register("debug.run", {
    args = { id = { type = "string", max = 40 }, value = { type = "string", max = 60 } },
    rate = { count = 10, seconds = 5 },
    handler = run,
})

Runtime.commands:register("debug.show", { args = {}, rate = { count = 10, seconds = 5 }, handler = show })
