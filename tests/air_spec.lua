-- EHR2/Game/Air: the connection point for room temperature addons.

local Stub = require "support/Stub"
local World = require "support/World"

local function start()
    local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
    return world, world:require("EHR2/Game/Air"), Stub.new("zombie.characters.IsoPlayer")
end

local function provider(result)
    return { sample = function() return result end }
end

test("without a provider the game's air is used", function()
    local world, Air, player = start()
    world.gameAirC = 7
    local air = Air.read(player)
    check.equal(air.airC, 7)
    check.equal(air.gameAirC, 7)
    check.equal(air.source, "game")
end)

test("a provider's room replaces the game's air, which stays readable", function()
    local world, Air, player = start()
    world.gameAirC = 22
    check.isTrue(Air.provide("rooms", provider({ airC = 5, roomC = 4, roomKey = "a", indoors = true, leak = 0.5 })))
    local air = Air.read(player)
    check.equal(air.airC, 5)
    check.equal(air.gameAirC, 22)
    check.equal(air.source, "rooms")
    check.equal(air.roomC, 4)
    check.equal(air.roomKey, "a")
    check.equal(air.indoors, true)
    check.equal(air.leak, 0.5)
end)

test("the provider is asked about the player it is given", function()
    local _, Air, player = start()
    local asked
    Air.provide("rooms", { sample = function(who) asked = who end })
    Air.read(player)
    check.equal(asked, player)
end)

test("a provider without a room here leaves the game's air", function()
    local _, Air, player = start()
    Air.provide("rooms", provider(nil))
    check.equal(Air.read(player).source, "game")
end)

test("the first provider stays", function()
    local world, Air, player = start()
    Air.provide("first", provider({ airC = 1 }))
    check.equal(Air.provide("second", provider({ airC = 2 })), false)
    check.equal(Air.read(player).airC, 1)
    check.contains(world:logText(), "second ignored")
end)

test("a broken provider does not stop EHR V2 and is reported once", function()
    local world, Air, player = start()
    local function sample()
        error("boom")
    end
    Air.provide("rooms", { sample = sample })
    local before = #world.log
    for _ = 1, 5 do
        check.equal(Air.read(player).airC, 10)
    end
    check.equal(#world.log - before, 1, "log lines")
    check.contains(world:logText(), "boom")
    check.contains(world:logText(), "at sample:")
end)

test("a broken provider without a function name still leaves its line in the log", function()
    local world, Air, player = start()
    Air.provide("rooms", { sample = function() error("boom") end })
    check.equal(Air.read(player).airC, 10)
    check.contains(world:logText(), "at null:")
end)

test("readings that are not a temperature are refused", function()
    for _, bad in ipairs({ "12", 500, -500, 0 / 0, false }) do
        local world, Air, player = start()
        Air.provide("rooms", provider({ airC = bad }))
        check.equal(Air.read(player).source, "game", tostring(bad))
        check.contains(world:logText(), "no valid airC")
    end
end)

test("a provider needs an id and a sample function", function()
    local _, Air = start()
    check.raises(function() Air.provide(nil, provider(nil)) end, "Air.provide needs")
    check.raises(function() Air.provide("rooms", {}) end, "Air.provide needs")
end)
