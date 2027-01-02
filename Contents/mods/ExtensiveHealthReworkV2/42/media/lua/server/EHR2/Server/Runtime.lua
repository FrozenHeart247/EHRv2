-- Keeps the health states of the present players and runs the simulation over them. Server/Main calls it:
--
--   Runtime.tidy()           once, when the world is there
--   Runtime.guard()          every tick, in single player every frame: the state stays in modData
--   Runtime.beat(units, ticks, worldHours)      twice a second: who is here, who died, what time it is
--   Runtime.run()            every tick: the steps that are due
--
--   Runtime.onStep(name, step)    step(patient, minutes), in the order of registration
--   Runtime.onBeat(name, beat)    beat(patient, units)
--   Runtime.onJoin(listener)      listener(patient), before the first step
--   Runtime.onLeave(listener)     listener(patient), after death too
--   Runtime.present()             the patients with a living state
--   Runtime.onDeed(name, act)     act(patient, args): what a character has done, see Game/Deeds
--   Runtime.commands              what clients may ask for, see Core/Commands; the sender is a patient
--
-- patient = {
--     key, player, state, modData
--     seen, settings, random      what a step may look at: Game/Sensors, Game/Settings, a number from 0 to 1
--     body, stats                 what a step may ask for: Core/BodyPlan, Core/StatPlan
--     ledgers, heat               belong to Game/BodyWriter and Game/StatWriter
--     additions                   belongs to Game/VanillaPolicy
--     isStuck                     its last beat failed, see Runtime.beat
-- }

if isClient() then
    return
end

local BodyPlan = require "EHR2/Core/BodyPlan"
local Commands = require "EHR2/Core/Commands"
local Log = require "EHR2/Core/Log"
local Schema = require "EHR2/Core/Schema"
local Scheduler = require "EHR2/Core/Scheduler"
local StatPlan = require "EHR2/Core/StatPlan"
local Store = require "EHR2/Core/Store"
local BodyWriter = require "EHR2/Game/BodyWriter"
local Deeds = require "EHR2/Game/Deeds"
local Env = require "EHR2/Game/Env"
local Players = require "EHR2/Game/Players"
local Sensors = require "EHR2/Game/Sensors"
local Settings = require "EHR2/Game/Settings"
local Signs = require "EHR2/Game/Signs"
local StatWriter = require "EHR2/Game/StatWriter"
local Transport = require "EHR2/Game/Transport"
local VanillaPolicy = require "EHR2/Game/VanillaPolicy"

local Runtime = {}

Runtime.VERSION = 1
-- Real minutes in a game day.
Runtime.USUAL_DAY = 90
-- The server's second copy of the states, in the global ModData.
Runtime.COPIES = "EHR2_States"

local log = Log.new("EHR2", "State")

Runtime.schema = Schema.new(Runtime.VERSION)
BodyWriter.declare(Runtime.schema)
StatWriter.declare(Runtime.schema)
VanillaPolicy.declare(Runtime.schema)
Runtime.store = Store.new(Runtime.schema, log)
Runtime.commands = Commands.new()

local scheduler = Scheduler.new()
local patients = {}
-- keys[player]: the key a player joined with. It stays the same as long as the player object does.
local keys = {}
local steps, beats, joins, leaves, deeds = {}, {}, {}, {}, {}

function Runtime.onStep(name, step)
    steps[#steps + 1] = { name = name, call = step }
end

function Runtime.onBeat(name, beat)
    beats[#beats + 1] = { name = name, call = beat }
end

function Runtime.onDeed(name, act)
    deeds[name] = act
end

function Runtime.onJoin(listener)
    joins[#joins + 1] = listener
end

function Runtime.onLeave(listener)
    leaves[#leaves + 1] = listener
end

Runtime.onLeave(function(patient)
    Runtime.commands:forget(patient.key)
end)
Runtime.onLeave(VanillaPolicy.release)

local function copies()
    if Env.role() == "server" then
        return ModData.getOrCreate(Runtime.COPIES)
    end
    return nil
end

local function realSeconds()
    return getTimestampMs() / 1000
end

function Runtime.tidy()
    local all = copies()
    local count = all and Runtime.store:prune(all, realSeconds()) or 0
    if count > 0 then
        log:info("removed the second copies of %d players who have not been here for long", count)
    end
end

-- The player's record while the state is alive, or nil.
function Runtime.patient(key)
    local patient = patients[key]
    return patient and patient.state and patient or nil
end

function Runtime.present()
    local list = {}
    for _, patient in pairs(patients) do
        if patient.state then
            list[#list + 1] = patient
        end
    end
    return list
end

local function random()
    return ZombRandFloat(0, 1)
end

local function join(key, player)
    local patient = {
        key = key,
        player = player,
        -- The game empties and refills this table, but never replaces it, so it is asked for once.
        modData = player:getModData(),
        settings = Settings,
        random = random,
        body = BodyPlan.new(),
        stats = StatPlan.new(),
        ledgers = { pain = {}, stiffness = {}, stats = {} },
    }
    patients[key] = patient
    if player:isDead() then
        return
    end
    local character = Players.character(player)
    local state, from = Runtime.store:join(key, character, patient.modData, copies())
    patient.state = state
    log:info("%s joined: %s, %.2f hours lived, state: %s", key, character.name, character.hours, from)
    if state then
        state.seenAt = realSeconds()
        scheduler:join(key)
        for _, listener in ipairs(joins) do
            listener(patient)
        end
    end
end

local function stop(patient)
    scheduler:leave(patient.key)
    for _, listener in ipairs(leaves) do
        listener(patient)
    end
end

local function die(patient)
    log:info("%s died", patient.key)
    patient.state = nil
    Runtime.store:forget(patient.key, copies())
    stop(patient)
end

-- The state stays in memory: it is the best copy when the player returns.
local function leave(patient)
    log:info("%s left", patient.key)
    if patient.state then
        patient.state.seenAt = realSeconds()
    end
    patients[patient.key] = nil
    stop(patient)
end

local function look()
    local present, known = {}, keys
    keys = {}
    for _, player in ipairs(Players.list()) do
        local key = known[player] or Players.key(player)
        if key then
            present[key], keys[player] = true, key
            local patient = patients[key]
            if not patient or patient.player ~= player then
                join(key, player)
            elseif patient.state and player:isDead() then
                -- OnPlayerDeath never comes on a server.
                die(patient)
            end
        end
    end
    local gone = {}
    for key, patient in pairs(patients) do
        if not present[key] then
            gone[#gone + 1] = patient
        end
    end
    for _, patient in ipairs(gone) do
        leave(patient)
    end
end

function Runtime.guard()
    for key, patient in pairs(patients) do
        if patient.state then
            Runtime.store:guard(key, patient.modData)
        end
    end
end

local function beatOf(patient, units, ticks)
    -- Before the first step nobody has asked for anything yet, and our old shares would be taken back.
    if patient.seen then
        BodyWriter.settle(patient)
        StatWriter.hold(patient, units, ticks)
        VanillaPolicy.hold(patient)
    end
    for _, beat in ipairs(beats) do
        beat.call(patient, units)
    end
end

-- A step is a whole game minute, which is a few real seconds at the usual length of the day. With longer days it is a
-- part of one: at a day of 24 hours a new wound would otherwise cost the blood of a whole real minute at once.
local function minuteOf(worldHours)
    local parts = math.max(1, math.floor(getGameTime():getMinutesPerDay() / Runtime.USUAL_DAY))
    return math.floor(worldHours * 60 * parts) / parts
end

function Runtime.beat(units, ticks, worldHours)
    scheduler:setMinute(minuteOf(worldHours))
    look()
    for _, patient in ipairs(Runtime.present()) do
        -- Here and not in the step: while everybody sleeps, a step can be many minutes late.
        Runtime.store:stamp(patient.key, Players.character(patient.player))
        -- An error ends the whole beat, and the mark stays. Until the next step this player is left out, so that a
        -- failure for one of them neither stops the others nor fills the log.
        if not patient.isStuck then
            patient.isStuck = true
            beatOf(patient, units, ticks)
            patient.isStuck = nil
        end
    end
end

local function step(key, minutes)
    local patient = patients[key]
    patient.isStuck = nil
    patient.seen = Sensors.read(patient.player)
    patient.body:clear()
    patient.stats:clear()
    for _, system in ipairs(steps) do
        system.call(patient, minutes)
    end
    if BodyWriter.strike(patient) then
        log:info("%s was killed by: %s", key, patient.body.killedBy)
        die(patient)
        return
    end
    StatWriter.step(patient, minutes)
    Signs.show(patient)
end

function Runtime.run()
    scheduler:run(step)
end

-- The name of a command comes from the client and can be anything.
local function printable(text)
    return (string.gsub(string.sub(tostring(text), 1, 40), "%c", "?"))
end

-- A request of a player without a living state is dropped; the client asks again.
local function receive(player, command, args)
    local key = keys[player]
    local patient = key and Runtime.patient(key)
    if not patient then
        return
    end
    local isDone, problem = Runtime.commands:handle(key, patient, command, args, realSeconds())
    if not isDone then
        log:once(key .. " " .. problem, "%s: command %s refused, %s", key, printable(command), problem)
    end
end

-- The act looks at the body as it is now. Before the first step nothing may be left behind here, see beatOf.
local function did(player, deed, args)
    local key = keys[player]
    local patient = key and Runtime.patient(key)
    if patient and deeds[deed] then
        local before = patient.seen
        patient.seen = Sensors.read(player)
        deeds[deed](patient, args)
        patient.seen = before and patient.seen
    end
end

Transport.receiveOnServer(receive)
Deeds.listen(did)

return Runtime
