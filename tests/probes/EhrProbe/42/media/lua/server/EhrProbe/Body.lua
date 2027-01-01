-- Readings and weather shared by the body probes.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"

local Body = {}

local PRECIPITATION, TEMPERATURE, WIND = 3, 4, 6

local function force(id, value)
    local float = getClimateManager():getClimateFloat(id)
    if value then
        float:setAdminValue(value)
    end
    float:setEnableAdmin(value ~= nil)
end

-- Calm dry weather at this temperature. nil gives the weather back: forced values are saved with the world.
function Body.weather(celsius)
    force(TEMPERATURE, celsius)
    force(WIND, celsius and 0)
    force(PRECIPITATION, celsius and 0)
end

function Body.thermo(player)
    return player:getBodyDamage():getThermoregulator()
end

function Body.core(player)
    return Body.thermo(player):getCoreTemperature()
end

function Body.air(player)
    return getClimateManager():getAirTemperatureForCharacter(player, false)
end

-- Average skin temperature, weighted by surface.
function Body.skin(player)
    local thermo = Body.thermo(player)
    local sum, weight = 0, 0
    for i = 0, thermo:getNodeSize() - 1 do
        local node = thermo:getNode(i)
        sum = sum + node:getSkinCelcius() * node:getSkinSurface()
        weight = weight + node:getSkinSurface()
    end
    return sum / weight
end

-- The nearest open square under the sky whose neighbour 15 tiles east is open too.
local function findOutdoors(player)
    local cell = getCell()
    local x0, y0 = math.floor(player:getX()), math.floor(player:getY())
    local function open(x, y)
        local square = cell:getGridSquare(x, y, 0)
        return square and square:isOutside() and square:isFree(false) and not square:getTree() and not square:getRoom()
    end
    for radius = 1, 40 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                local edge = math.abs(dx) == radius or math.abs(dy) == radius
                if edge and open(x0 + dx, y0 + dy) and open(x0 + dx + 15, y0 + dy) then
                    return x0 + dx, y0 + dy
                end
            end
        end
    end
    return nil
end

function Body.goOutdoors(player)
    local x, y = findOutdoors(player)
    if x then
        Link.ask(player, "teleport", { x = x + 0.5, y = y + 0.5, z = 0 })
        Script.seconds(2)
    end
    return Out.check("outdoors", x ~= nil and player:getCurrentSquare():isOutside(), "the player stands at %d,%d",
        math.floor(player:getX()), math.floor(player:getY()))
end

return Body
