-- Both mods load in every role, alone and together.

local World = require "support/World"

local EHR, CLIMATE = "ExtensiveHealthReworkV2", "IndoorClimateV2"
local STARTED = { server = "OnServerStarted", client = "OnGameStart", single = "OnGameStart" }

for role, event in pairs(STARTED) do
    for _, mods in ipairs({ { EHR }, { EHR, CLIMATE } }) do
        for _, backwards in ipairs({ false, true }) do
            local name = role .. ", " .. table.concat(mods, " + ") .. (backwards and ", reverse file order" or "")
            test("loads without errors: " .. name, function()
                local world = World.start({ role = role, mods = mods, backwards = backwards })
                world:fire(event)
                check.none(world.missing, "modules not found")
                check.contains(world:logText(), "version 0.1.0 ready, role: " .. role)
                check.equal(world:logText():find("ERROR", 1, true), nil, "errors in the log")
            end)
        end
    end
end

test("the server side stays off on a multiplayer client", function()
    local world = World.start({ role = "client", mods = { EHR, CLIMATE } })
    world:fire("OnGameStart")
    check.equal(world:logText():find("[Server]", 1, true), nil, "server lines on a client")
end)

test("single player runs both sides", function()
    local world = World.start({ role = "single", mods = { EHR } })
    world:fire("OnGameStart")
    check.contains(world:logText(), "[EHR2][Server]")
    check.contains(world:logText(), "[EHR2][Client]")
end)

test("the addon connects to EHR V2", function()
    local world = World.start({ role = "server", mods = { EHR, CLIMATE } })
    world:fire("OnServerStarted")
    check.contains(world:logText(), "air: indoor_climate")
end)

test("EHR V2 uses the game's air without the addon", function()
    local world = World.start({ role = "server", mods = { EHR } })
    world:fire("OnServerStarted")
    check.contains(world:logText(), "air: game")
end)
