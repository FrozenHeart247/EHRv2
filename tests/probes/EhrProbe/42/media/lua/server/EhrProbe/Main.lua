-- Runs the probes one after another where the health state lives: on the server or in single player.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local State = require "EhrProbe/State"
local P2 = require "EhrProbe/P2_State"

local PROBES = {
    p1 = require "EhrProbe/P1_Action",
    p2 = isServer() and P2.multiplayer or P2.single,
    p3 = require "EhrProbe/P3_Temperature",
    cold = require "EhrProbe/P3_Cold",
    p4 = require("EhrProbe/P4_Pain").run,
    p5 = require "EhrProbe/P5_Heat",
    blood = require "EhrProbe/P6_Blood",
    health = require "EhrProbe/P7_Health",
    room = require "EhrProbe/P8_Room",
    panel = require "EhrProbe/P9_Panel",
    loot = require "EhrProbe/P10_Loot",
    sounds = require "EhrProbe/P11_Sounds",
    spoil = P2.spoil,
    rejoin = P2.rejoined,
    restarted = P2.restarted,
    crash = P2.crash,
    crashed = P2.crashed,
    death = P2.death,
    reborn = P2.reborn,
    loaded = P2.loaded,
    spoiledcrash = P2.spoiledCrash,
    spoiledcrashed = P2.spoiledCrashed,
}

-- On a server the client leaves before these, and the launcher starts it again.
local NEEDS_REJOIN = { rejoin = true, reborn = true }

local config = Out.config()
local started, isReady = false, false

local function currentPlayer()
    if not isServer() then
        return getSpecificPlayer(0)
    end
    local players = getOnlinePlayers()
    return players:size() > 0 and players:get(0) or nil
end

local function ready()
    return isReady
end

-- The mod looks at the players twice a second. Until then a player who has just appeared has no state.
local function waitForState(player)
    local function hasState()
        return State.living(player) ~= nil
    end
    Script.waitFor(hasState, 30)
end

local function run()
    local player = currentPlayer()
    waitForState(player)
    Out.note("probes %s, %s minutes per day, god mode %s, %.3f h lived", config.probes,
        tostring(getGameTime():getMinutesPerDay()), tostring(player:isGodMod()), player:getHoursSurvived())
    for name in string.gmatch(config.probes, "%w+") do
        Out.note("BEGIN " .. name)
        if isServer() and NEEDS_REJOIN[name] then
            isReady = false
            Link.ask(player, "finish")
            Script.waitFor(ready, 600)
            player = currentPlayer()
            waitForState(player)
        end
        PROBES[name](player)
    end
end

local function done(ok)
    Out.note(ok and "FINISHED" or "BROKEN")
    if isServer() then
        Out.host("quit")
    else
        Link.handlers.finish({}, Out.note)
    end
end

local function start()
    if not started then
        started = true
        Script.start(run, done)
    end
end

local function onTick()
    local player = currentPlayer()
    if player then
        if not isServer() and player:getHoursSurvived() > 0.01 then
            start()
        end
        Script.onTick()
    end
end

local function onClientCommand(module, command, player, args)
    if module == Link.MODULE and command == "ready" then
        isReady = true
        start()
    end
    Link.onClientCommand(module, command, player, args)
end

-- Lifestyle's own handler for this command, when the mod itself is not loaded (LSservercommands.lua:286).
local function standInForLifestyle(module, command, player, args)
    if module == "LS" and command == "SavePlayerData" then
        local modData = player:getModData()
        for key, value in pairs(args[1]) do
            modData[key] = value
        end
    end
end

local function connectLifestyle()
    local mods = getActivatedMods()
    local isReal = mods:contains("LifestyleHobbies") or mods:contains("\\LifestyleHobbies")
    Out.note("Lifestyle: " .. (isReal and "the real mod" or "stand-in"))
    if not isReal then
        Events.OnClientCommand.Add(standInForLifestyle)
    end
end

-- Written after the player in single player, so it only reports.
local function onSave()
    local player = currentPlayer()
    local state = player and not isServer() and State.living(player)
    if state then
        Out.note("SAVING %.4f h, intact=%s", state.hours, tostring(State.isIntact(player)))
    end
end

if config.probes then
    Events.OnTick.Add(onTick)
    Events.OnClientCommand.Add(onClientCommand)
    Events.OnSave.Add(onSave)
    Events[isServer() and "OnServerStarted" or "OnGameStart"].Add(connectLifestyle)
end
