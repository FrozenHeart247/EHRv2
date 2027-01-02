-- The budgets of docs/ARCHITECTURE.md, section 13, in calls into the game per real second.

local World = require "support/World"
local Game = require "support/Game"
local Heat = require "support/Heat"
local Stub = require "support/Stub"

local function measure(role, players, fps, facts)
    local game = Game.new()
    for i = 1, players do
        game.players[i] = game:newPlayer({ username = "player" .. i, num = role == "single" and i - 1 or 0,
            parts = facts and facts() or nil, nodes = Heat.nodes(Heat.LIGHT, 0) })
    end
    local world = World.start({ role = role, mods = { "ExtensiveHealthReworkV2" }, game = game })
    world:fire(role == "server" and "OnServerStarted" or "OnGameStart")
    game:play(world, 5, fps)
    local before = Stub.calls
    game:play(world, 15, fps)
    return (Stub.calls - before) / 15
end

for _, case in ipairs({ { "single", 1, 60, 500 }, { "single", 1, 244, 500 }, { "server", 20, 10, 4000 } }) do
    test(string.format("%s, %d players, %d fps: at most %d calls a second", unpack(case)), function()
        local calls = measure(case[1], case[2], case[3])
        check.isTrue(calls <= case[4], string.format("%.0f calls a second", calls))
        host.write(string.format("    %s, %d players, %d fps: %.0f calls a second", case[1], case[2], case[3], calls))
    end)
end

test("an ill player in a room colder than the game believes costs at most 500 calls a second", function()
    local game = Game.new()
    game.players[1] = game:newPlayer({ username = "anna", nodes = Heat.nodes(Heat.LIGHT, 0) })
    local world = World.start({ role = "single", mods = { "ExtensiveHealthReworkV2" }, game = game })
    world:fire("OnGameStart")
    game:play(world, 5, 60)
    local patient = world:require("EHR2/Server/Runtime").present()[1]
    local Engine = world:require("EHR2/Domain/Conditions/Engine")
    Engine.catch(patient, "common_cold").at = 0.55
    Engine.catch(patient, "pneumonia").at = 0.5
    world:require("EHR2/Domain/Medication/Medication").take(patient, "Base.Antibiotics", 1)
    world:require("EHR2/Game/Air").provide("rooms", { sample = function() return { airC = -10, indoors = true } end })
    local before = Stub.calls
    game:play(world, 15, 60)
    local calls = (Stub.calls - before) / 15
    check.isTrue(calls <= 500, calls .. " calls a second")
    host.write(string.format("    an ill player in a cold room, 60 fps: %.0f calls a second", calls))
end)

test("one step of a player who bleeds everywhere takes at most 400 calls", function()
    local function wounds()
        local parts = {}
        for _, name in ipairs({ "Hand_L", "Hand_R", "ForeArm_L", "ForeArm_R", "UpperArm_L", "UpperArm_R", "Torso_Upper",
            "Torso_Lower", "Head", "Neck", "Groin", "UpperLeg_L", "UpperLeg_R", "LowerLeg_L", "LowerLeg_R", "Foot_L",
            "Foot_R" }) do
            parts[name] = { bleeding = 5 }
        end
        return parts
    end
    local game = Game.new()
    local player = game:newPlayer({ username = "anna", parts = wounds(), nodes = Heat.nodes(Heat.LIGHT, 0) })
    local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" }, game = game })
    local Sensors = world:require("EHR2/Game/Sensors")
    local before = Stub.calls
    Sensors.read(player)
    local calls = Stub.calls - before
    check.isTrue(calls <= 400, calls .. " calls")
    host.write("    a step with wounds everywhere: " .. calls .. " calls")
end)
