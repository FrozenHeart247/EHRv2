-- The game's own body temperature, Thermoregulator of 42.23: the heat of every part of the body, the core, the skin, the
-- moodles. For the specs that compare a cold room with the same air outdoors. Left out: hunger, thirst, weight, fitness,
-- and that water dries.
--
--   local facts = { nodes = Heat.nodes(Heat.LIGHT, 0), ... }      clothes, how wet the body is from 0 to 1
--   Heat.start(facts)                 from now on Game:play gives this player a living body temperature
--   Heat.tick(facts, airC, units)     called by Game:play
--   facts.wind                        how many degrees colder the wind makes the air, 0 as usual
--   facts.theirs                      what another mod adds to the stat after every tick
--   facts.moodle, facts.turns         -4 to 2: how cold or hot the player feels, and how often that has changed
--   facts.chill                       the game's measure of a chilled skin

local Heat = {}

-- Surface, distance to the core, and which clothes cover it.
local PARTS = {
    { 0.01, 0.8 }, { 0.01, 0.8 }, { 0.035, 0.6 }, { 0.035, 0.6 }, { 0.045, 0.3, "body" }, { 0.045, 0.3, "body" },
    { 0.18, 0, "body" }, { 0.12, 0.05, "body" }, { 0.08, 0.05 }, { 0.02, 0.02 }, { 0.06, 0.3, "body" },
    { 0.09, 0.45, "body" }, { 0.09, 0.45, "body" }, { 0.07, 0.75, "body" }, { 0.07, 0.75, "body" },
    { 0.02, 1, "shoes" }, { 0.02, 1, "shoes" },
}

Heat.NAKED = { body = 0, shoes = 0 }
Heat.LIGHT = { body = 0.3, shoes = 0.5 }
Heat.WARM = { body = 1.5, shoes = 1.5 }

local RESTING, HIGHEST = 1.5, 10.3
-- A chilled chest, head or neck counts more.
local TENDER = { [7] = 16, [9] = 4, [10] = 8 }

-- Sickness moves the temperature that the body aims at.
function Heat.normal(facts)
    return 37 + 2 * (facts.stats.SICKNESS or 0)
end

local function clamp(value, low, high)
    return math.min(high, math.max(low, value))
end

local function smooth(from, to, part)
    return from + (to - from) * (1 - math.cos(part * math.pi)) / 2
end

function Heat.nodes(clothes, wetness)
    local nodes = {}
    for i, part in ipairs(PARTS) do
        nodes[i] = { surface = part[1], distance = part[2], insulation = clothes[part[3]] or 0, wetness = wetness }
    end
    return nodes
end

function Heat.start(facts)
    for _, node in ipairs(facts.nodes) do
        node.skin, node.answer = 33, 0
    end
    facts.stats.TEMPERATURE, facts.isAlive, facts.turns = facts.core, true, 0
end

-- The moodles look at the stat before the body does.
local COLD, HOT = { 36.5, 35, 30, 25 }, { 37.5, 39 }
-- What is left of the metabolism at the levels of hypothermia.
local METABOLISM = { 1, 0.66, 0.33, 0 }

local function look(facts)
    local shown, moodle = facts.stats.TEMPERATURE, 0
    for level, limit in ipairs(COLD) do
        moodle = shown < limit and -level or moodle
    end
    for level, limit in ipairs(HOT) do
        moodle = shown > limit and level or moodle
    end
    facts.turns = facts.turns + (moodle ~= (facts.moodle or moodle) and 1 or 0)
    facts.moodle = moodle
end

-- Below 0 the body shivers, above 0 it sweats.
local function heatOf(node, airC)
    local answer = node.answer
    local gap, clothes, strong = airC - node.skin, 1 + node.insulation, answer * answer * math.abs(answer)
    gap = gap <= 0 and gap * (1 + 0.75 * node.wetness) or gap / (1 + 3 * node.wetness)
    local heat = 0.3 * gap / clothes * node.surface
    if answer > 0 then
        return heat - (RESTING * answer + 0.75 * HIGHEST * strong) * node.surface / clothes
    end
    return heat + RESTING * (math.abs(answer) + strong) * node.surface
end

local function moveCore(facts, units)
    local change, core, normal = facts.heat * units * 0.00025, facts.core, Heat.normal(facts)
    if change < 0 and core > normal then
        change = change * (1 + (core - normal) / 2)
    elseif change > 0 and core < normal then
        change = change * (1 + (normal - core) / 4)
    end
    core = clamp(core + change, 20, 42)
    -- What somebody has written into the stat counts by half, and the game's own last value as well.
    if math.abs(core - facts.stats.TEMPERATURE) > 0.001 then
        core = (core + facts.stats.TEMPERATURE) / 2
    end
    facts.core, facts.stats.TEMPERATURE = core, math.min(core, 40)
end

local function answerOf(off)
    if off >= -1 then
        return off < 0 and off * 0.8 or math.min(1, off)
    end
    return -0.8 - 0.2 * (math.min(-off, 11) - 1) / 10
end

local function skinGoal(node, answer, core, airC)
    local goal, clothes = core - 4, 1 + node.insulation
    if answer < 0 then
        goal = smooth(goal, goal - 12 * (0.4 + 0.6 * node.distance) / clothes, -answer)
    else
        local far = 0.4 + 0.6 * (1 - node.distance)
        goal = smooth(goal, math.min(core, goal + 4 * far * math.max(1, 0.5 * clothes * far)), answer)
    end
    return clamp(goal, math.max(core - 20, math.min(airC, 33)), core)
end

local function chillOf(facts)
    local chill = 0
    for i, node in ipairs(facts.nodes) do
        local cold = math.max(0, 33 - node.skin) / 13
        chill = chill + 0.25 * cold * cold * node.surface * (1 + node.wetness) * (TENDER[i] or 1)
    end
    return chill * (facts.moodle < -1 and -facts.moodle or 1)
end

function Heat.tick(facts, airC, units)
    look(facts)
    local heat = RESTING * (0.2 + 0.8 * (METABOLISM[-facts.moodle] or 1))
    for _, node in ipairs(facts.nodes) do
        heat = heat + heatOf(node, airC - (facts.wind or 0))
    end
    facts.heat = heat
    moveCore(facts, units)
    local answer = answerOf(facts.core - Heat.normal(facts))
    for _, node in ipairs(facts.nodes) do
        local own = clamp(answer * (1 + (answer < 0 and node.distance or 1 - node.distance)), -1, 1)
        local way = skinGoal(node, own, facts.core, airC) - node.skin
        local isFast = way < 0 and node.skin > 33 or way > 0 and node.skin < 33
        node.answer = own
        node.skin = node.skin + way * math.min(1, 0.0025 * units * (isFast and 3 or 1))
    end
    facts.chill = chillOf(facts)
    facts.stats.TEMPERATURE = host.float32(facts.stats.TEMPERATURE + (facts.theirs or 0))
end

return Heat
