-- The budgets of docs/ARCHITECTURE.md, section 13, in calls into the game per real second.

local World = require "support/World"
local Game = require "support/Game"
local Stub = require "support/Stub"

local function measure(role, players, fps, facts)
    local game = Game.new()
    for i = 1, players do
        game.players[i] = game:newPlayer({ username = "player" .. i, num = role == "single" and i - 1 or 0,
            parts = facts and facts() or nil })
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
    local player = game:newPlayer({ username = "anna", parts = wounds() })
    local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" }, game = game })
    local Sensors = world:require("EHR2/Game/Sensors")
    local before = Stub.calls
    Sensors.read(player)
    check.isTrue(Stub.calls - before <= 400, (Stub.calls - before) .. " calls")
end)
