-- A running game with patients, for the specs that look at what the mod does to a real character.
--
--   local world = Clinic.start("server", Clinic.newGame({ username = "anna" }))
--   local world, facts, patient = Clinic.startIll("server", "pneumonia", 0.6)      also: facts, settings
--   Clinic.play(world, 5)                                                        real seconds
--   Clinic.recover(world, "pneumonia")
--   Clinic.told(world, "faint")                                                  messages of this name to the other side

local World = require "support/World"
local Game = require "support/Game"

local Clinic = {}

function Clinic.newGame(...)
    local game = Game.new()
    for _, facts in ipairs({ ... }) do
        game.players[#game.players + 1] = game:newPlayer(facts)
    end
    return game
end

function Clinic.start(role, game)
    local world = World.start({ role = role, mods = { "ExtensiveHealthReworkV2" }, game = game })
    world:fire(role == "server" and "OnServerStarted" or "OnGameStart")
    if role ~= "client" then
        world.runtime = world:require("EHR2/Server/Runtime")
        world.engine = world:require("EHR2/Domain/Conditions/Engine")
    end
    return world
end

function Clinic.play(world, seconds)
    world.game:play(world, seconds)
end

-- Plays until something is so; fails after this many real seconds.
function Clinic.playUntil(world, seconds, isSo, what)
    for _ = 1, seconds do
        if isSo() then
            return
        end
        Clinic.play(world, 1)
    end
    check.isTrue(isSo(), what .. " after " .. seconds .. " seconds")
end

function Clinic.patientOf(world)
    return world.runtime.present()[1]
end

-- Anna, alone at home, with a disease at this place on its way.
function Clinic.startIll(role, id, at, facts, settings)
    local game = Clinic.newGame(facts or { username = "anna" })
    for name, value in pairs(settings or {}) do
        game.settings[name] = value
    end
    local world = Clinic.start(role, game)
    Clinic.play(world, 5)
    world.engine.catch(Clinic.patientOf(world), id).at = at
    Clinic.play(world, 5)
    return world, game.players[1].facts, Clinic.patientOf(world)
end

function Clinic.recover(world, id)
    local state = Clinic.patientOf(world).state
    state.conditions[id].at, state.conditions[id].isTurning = 0.00001, true
    if id == "pneumonia" then
        state.meds["ExtensiveHealth.PrescriptionAntibiotics"] = { streak = 3, age = 0, portion = 0, doses = {} }
    end
    local function isGone()
        return not Clinic.patientOf(world).state.conditions[id]
    end
    Clinic.playUntil(world, 120, isGone, id .. " is gone")
    Clinic.play(world, 5)
end

function Clinic.told(world, command)
    local found = {}
    for _, message in ipairs(world.game.sent) do
        if message.command == command then
            found[#found + 1] = message
        end
    end
    return found
end

return Clinic
