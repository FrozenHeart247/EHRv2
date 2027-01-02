-- What the probes ask the player's side to do.

local Out = require "EhrProbe/Out"
local Link = require "EhrProbe/Link"

local Mirror = require "EHR2/Client/Mirror"

local KEY = "EHR2"
local handlers = Link.handlers

local flood, watched, loginCopy, isReady = nil, nil, nil, false
local lastFlood = 0

local function queue(item, token)
    ISTimedActionQueue.add(EhrProbeTakeAction:new(getPlayer(), item, token))
end

function handlers.count(args, answer)
    answer(getPlayer():getInventory():getCountType(args.type))
end

function handlers.take(args, answer)
    queue(getPlayer():getInventory():getFirstType(args.type), args.token)
    answer(true)
end

function handlers.takeTwice(args, answer)
    local item = getPlayer():getInventory():getFirstType(args.type)
    queue(item, args.token .. "a")
    queue(item, args.token .. "b")
    answer(true)
end

function handlers.cancel(_, answer)
    ISTimedActionQueue.clear(getPlayer())
    answer(true)
end

function handlers.trace(args, answer)
    answer(EhrProbeTakeAction.trace[args.token] or {})
end

function handlers.teleport(args, answer)
    getPlayer():teleportTo(args.x, args.y, args.z)
    answer(true)
end

function handlers.body(_, answer)
    local player = getPlayer()
    answer({
        air = getClimateManager():getAirTemperatureForCharacter(player, false),
        core = player:getBodyDamage():getThermoregulator():getCoreTemperature(),
    })
end

function handlers.watchMoodles(_, answer)
    watched = { flips = 0 }
    answer(true)
end

function handlers.watchedMoodles(_, answer)
    answer(watched)
    watched = nil
end

function handlers.loginCopy(_, answer)
    answer(loginCopy)
end

function handlers.ownCopy(_, answer)
    answer(getPlayer():getModData()[KEY] ~= nil)
end

-- What the real mod has told this player about the blood, and the endurance the game shows.
function handlers.mirror(_, answer)
    local sections = Mirror.of(0)
    local blood = sections and sections.blood or {}
    answer({ ml = blood.ml, loss = blood.loss, stage = blood.stage,
        endurance = getPlayer():getStats():get(CharacterStat.ENDURANCE) })
end

-- The same call as the game's menu "take pills".
function handlers.pill(args, answer)
    ISInventoryPaneContextMenu.takePill(getPlayer():getInventory():getFirstType(args.type), 0)
    answer(true)
end

function handlers.examine(_, answer)
    ISTimedActionQueue.add(EHR2ExamineSelf:new(getPlayer()))
    answer(true)
end

-- What the player sees of the health.
-- The animation of the last sneeze or cough, and forgets it.
function handlers.sign(_, answer)
    answer(getPlayer():getVariableString("Ext"))
    getPlayer():setVariable("Ext", "none")
end

function handlers.health(_, answer)
    local player, sections = getPlayer(), Mirror.of(0) or {}
    local moodles, body = player:getMoodles(), player:getBodyDamage()
    local case = sections.conditions and sections.conditions[1] or {}
    answer({
        cold = moodles:getMoodleLevel(MoodleType.HAS_A_COLD), sick = moodles:getMoodleLevel(MoodleType.SICK),
        sickness = player:getStats():get(CharacterStat.SICKNESS), core = body:getThermoregulator():getCoreTemperature(),
        health = body:getOverallBodyHealth(), isAsleep = player:isAsleep(), diagnosis = case.diagnosis,
        speed = getGameSpeed(),
    })
end

function handlers.settings(_, answer)
    answer({
        value = SandboxVars.ExtensiveHealthRework.BloodLossMultiplier,
        label = getText("Sandbox_EHR_BloodThresholdHealthy"),
        tooltip = getText("Sandbox_EHR_BloodThresholdHealthy_tooltip"),
    })
end

-- The worst case: a modified client that knows the format, and which hours and name the server expects.
local function forged()
    local player = getPlayer()
    local descriptor = player:getDescriptor()
    return {
        v = 1, nonce = "FORGED", forged = true, hours = player:getHoursSurvived(),
        name = descriptor:getForename() .. " " .. descriptor:getSurname(),
        blood = { ml = 5000, loss = 0, regenDelay = 0, stage = "healthy" },
        applied = { pain = {}, stiffness = {} },
    }
end

local function forge()
    getPlayer():getModData()[KEY] = forged()
end

local attacks = {}

function attacks.cleared()
    getPlayer():getModData()[KEY] = nil
    getPlayer():transmitModData()
end

-- The game's own hotbar code sends the client's whole modData.
function attacks.hotbar()
    forge()
    getPlayerHotbar(0):savePosition()
end

function attacks.forged()
    forge()
    getPlayer():transmitModData()
end

-- Lifestyle sends a copy of modData through its own command.
function attacks.lifestyle()
    local copy = {}
    for key, value in pairs(getPlayer():getModData()) do
        copy[key] = value
    end
    copy[KEY] = forged()
    sendClientCommand(getPlayer(), "LS", "SavePlayerData", { copy })
end

function handlers.attack(args, answer)
    attacks[args.kind]()
    answer(true)
end

-- Repeats an attack every 30 ms. No kind stops it.
function handlers.flood(args, answer)
    flood = args.kind and attacks[args.kind]
    answer(true)
end

local function onTick()
    local player = getPlayer()
    if not player then
        return
    end
    if isClient() and not isReady and player:getOnlineID() ~= -1 and player:getSquare() and getPlayerHotbar(0) then
        isReady = true
        local copy = player:getModData()[KEY]
        loginCopy = copy and "the whole state, nonce " .. tostring(copy.nonce) or "nothing"
        sendClientCommand(player, Link.MODULE, "ready", {})
        Out.note("READY")
    end
    if watched then
        local levels = player:getMoodles()
        local level = levels:getMoodleLevel(MoodleType.HYPOTHERMIA) .. "/"
            .. levels:getMoodleLevel(MoodleType.HYPERTHERMIA)
        watched.flips = watched.flips + ((watched.level and watched.level ~= level) and 1 or 0)
        watched.level = level
    end
    if flood and getTimestampMs() - lastFlood >= 30 then
        lastFlood = getTimestampMs()
        flood()
    end
end

if Out.config().mode then
    Events.OnTick.Add(onTick)
    Events.OnServerCommand.Add(Link.onServerCommand)
end
