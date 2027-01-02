-- How much more heat the body loses in a room than the game believes, by the game's own formulas for a part of the body.
--
--   HeatLoss.of(nodes, core, gameAirC, airC)
--   HeatLoss.usual(nodes, airC)                  what a body with the usual skin loses, whatever its own skin is now
--
--   nodes = { { surface, insulation, wetness, draft, skin, distance, response }, ... }     see Game/Sensors
--
-- The skin matters as much as the air: in the cold it gets colder and then loses less. But the game never lets it get
-- colder than the air that it believes in, so in the room it is too warm. We take the skin that the real air would make.

local Numbers = require "EHR2/Core/Numbers"

local HeatLoss = {}

-- From Thermoregulator.updateNodesHeatDelta: what a degree of air changes, and how water helps the cold and the heat.
local PER_DEGREE, WET_COLD, WET_HEAT = 0.3, 0.75, 3

local function heatOf(node, skin, airC)
    local gap = airC - skin
    gap = gap <= 0 and gap * (1 + WET_COLD * node.wetness) or gap / (1 + WET_HEAT * node.wetness)
    return PER_DEGREE * gap * node.surface / (1 + node.insulation)
end

local function smooth(from, to, part)
    return from + (to - from) * (1 - math.cos(part * math.pi)) / 2
end

-- The coldest skin that the game allows in this air. A skin of 33 degrees is the usual one.
local USUAL_SKIN = 33

local function coldestIn(core, airC)
    return math.max(core - 20, math.min(airC, USUAL_SKIN))
end

-- Where the skin goes in this air, from Thermoregulator.updateNodes. response: below 0 the body saves heat, above 0 it
-- gives heat away.
local function goalIn(node, core, airC)
    local goal, clothes = core - 4, 1 + node.insulation
    if node.response < 0 then
        goal = smooth(goal, goal - 12 * (0.4 + 0.6 * node.distance) / clothes, -node.response)
    else
        local reach = 0.4 + 0.6 * (1 - node.distance)
        goal = smooth(goal, math.min(core, goal + 4 * reach * math.max(1, 0.5 * clothes * reach)), node.response)
    end
    return Numbers.clamp(goal, coldestIn(core, airC), core)
end

-- The skin of the game is right until it comes to the air that the game believes in. Ours goes on from there, as far on
-- its longer way as that one is on its own.
local function skinIn(node, core, gameAirC, airC)
    local goal, stop = goalIn(node, core, airC), coldestIn(core, gameAirC)
    if goal >= stop then
        return node.skin
    end
    local left = stop < USUAL_SKIN and Numbers.clamp((node.skin - stop) / (USUAL_SKIN - stop), 0, 1) or 0
    return math.min(node.skin, goal + (USUAL_SKIN - goal) * left)
end

function HeatLoss.of(nodes, core, gameAirC, airC)
    local loss = 0
    for _, node in ipairs(nodes) do
        local skin = skinIn(node, core, gameAirC, airC)
        loss = loss + heatOf(node, node.skin, gameAirC) - heatOf(node, skin, airC)
    end
    return loss
end

function HeatLoss.usual(nodes, airC)
    local loss = 0
    for _, node in ipairs(nodes) do
        loss = loss - heatOf(node, USUAL_SKIN, airC - node.draft)
    end
    return loss
end

return HeatLoss
