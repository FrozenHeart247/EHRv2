-- The stand-ins for game objects refuse what the real classes refuse.

local Stub = require "support/Stub"
local World = require "support/World"

local CLIMATE = "zombie.iso.weather.ClimateManager"

local function answer()
    return 1
end

test("a method the class does not have cannot be stubbed", function()
    check.raises(function() Stub.new(CLIMATE, { getRoomTemperature = answer }) end, "has no method getRoomTemperature")
end)

test("the call that broke the old Indoor Climate fails here too", function()
    local square = Stub.new("zombie.iso.IsoGridSquare", { getDoor = answer, getWindow = answer })
    check.raises(function() square:getDoor(true) end, "No implementation found")
    check.raises(function() square:getWindow(false) end, "No implementation found")
end)

test("arguments are checked by count and type, objects by class", function()
    local climate = Stub.new(CLIMATE, { getAirTemperatureForCharacter = answer })
    local player = Stub.new("zombie.characters.IsoPlayer")
    local square = Stub.new("zombie.iso.IsoGridSquare")
    check.equal(climate:getAirTemperatureForCharacter(player, false), 1)
    check.equal(climate:getAirTemperatureForCharacter(player), 1)
    check.raises(function() climate:getAirTemperatureForCharacter(player, 1) end, "No implementation found")
    check.raises(function() climate:getAirTemperatureForCharacter(square, false) end, "No implementation found")
    check.raises(function() climate:getAirTemperatureForCharacter() end, "No implementation found")
end)

test("unknown events are refused", function()
    local world = World.start({ role = "server", mods = {} })
    check.raises(function() world.env.Events.OnServerStart.Add(answer) end, "no event OnServerStart")
    world.env.Events.OnServerStarted.Add(answer)
end)

test("constants are refused when the class has no such field", function()
    local env = World.start({ role = "server", mods = {} }).env
    check.raises(function() return env.CharacterStat.Hunger end, "has no Hunger")
    check.raises(function() return env.BodyPartType.Arm_L end, "has no Arm_L")
    check.isTrue(env.CharacterStat.HUNGER ~= nil and env.BodyPartType.ForeArm_L ~= nil, "real names")
end)
