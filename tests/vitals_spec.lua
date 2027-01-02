-- The body temperature, fainting, the conditions of healing and the shares of stats, each alone.

local World = require "support/World"
local Patient = require "support/Patient"

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local patients = Patient.within(world)
local Engine = world:require("EHR2/Domain/Conditions/Engine")
local HeatLoss = world:require("EHR2/Domain/Temperature/HeatLoss")
local HeatBalance = world:require("EHR2/Core/HeatBalance")
local StatPlan = world:require("EHR2/Core/StatPlan")
local BodyPlan = world:require("EHR2/Core/BodyPlan")
local Numbers = world:require("EHR2/Core/Numbers")

-- The seventeen parts of a body with the same clothes; their surfaces add up to 1.
local function nodes(insulation, wetness, skin, response)
    local list = {}
    for i = 1, 17 do
        list[i] = { surface = 1 / 17, insulation = insulation, wetness = wetness, draft = 0,
            skin = skin or 33, distance = 0.5, response = response or 0 }
    end
    return list
end

test("a room colder than the game believes takes more heat, clothes slow it, water speeds it", function()
    local function loss(list, airC)
        return HeatLoss.of(list, 37, 20, airC)
    end
    local function near(value, expected, what)
        check.isTrue(math.abs(value - expected) < 0.001, what .. ": " .. value .. " instead of " .. expected)
    end
    near(loss(nodes(0, 0), 10), 3, "naked, the number of the game")
    near(loss(nodes(0, 0), 0), 6, "twice the gap")
    near(loss(nodes(1, 0), 10), 1.5, "dressed")
    near(loss(nodes(0, 1), 10), 5.25, "wet")
    check.equal(loss(nodes(0, 0), 20), 0, "the same air")
    check.equal(HeatLoss.of({}, 37, 20, 10), 0, "nothing read")
end)

test("a skin that the game keeps too warm loses what a colder one would", function()
    -- By a fire: the game keeps the skin at its 28 degrees, in the real air of 10 it would go to 22.6.
    local loss = HeatLoss.of(nodes(0, 0, 28, -1), 35, 28, 10)
    check.isTrue(math.abs(loss - 0.3 * 12.6) < 0.001, "loss " .. loss)
    -- Half of the way: 30.5 of 33 to 28, so 27.8 of 33 to 22.6.
    loss = HeatLoss.of(nodes(0, 0, 30.5, -1), 35, 28, 10)
    check.isTrue(math.abs(loss - 0.3 * (17.8 - 2.5)) < 0.001, "on the way " .. loss)
    -- And a wet skin is dried, not chilled, by air that is warmer than it.
    loss = HeatLoss.of(nodes(0, 1, 25, 0), 29, 29, 25)
    check.isTrue(math.abs(loss - 0.3 * 4 / 4) < 0.001, "wet " .. loss)
end)

test("heat changes the body temperature by the rules of the game", function()
    for _, case in ipairs({ { -2, 1, 36, -0.0005, "a cold body" }, { 2, 1, 35, 0.00075, "it warms up faster" },
        { -2, 1, 38, -0.00075, "a hot one cools faster" }, { 2, 1, 38, 0.0005, "and warms up as usual" },
        { -6, 1, 36, -0.00075, "half of a large change" }, { -2, 4, 36, -0.001, "half of a long tick" } }) do
        local change = HeatBalance.change(case[1], case[2], case[3], 37)
        check.isTrue(math.abs(change - case[4]) < 0.000001, case[5] .. ": " .. change)
    end
end)

local function planIn(airC, gameAirC, settings)
    local p = patients.new({ air = { airC = airC, gameAirC = gameAirC }, nodes = nodes(0.3, 0) }, settings)
    patients.step(p, 1)
    return p.stats
end

test("only a colder room is corrected", function()
    check.isTrue(planIn(-5, 15).chill > 0, "a cold room")
    check.equal(planIn(15, 15).chill, 0, "the same air")
    check.equal(planIn(25, 15).chill, 0, "a warmer room")
    check.equal(planIn(-5, 15, { BodyTemperatureEnabled = false }).chill, 0, "switched off")
    local god = patients.new({ air = { airC = -5, gameAirC = 15 }, nodes = nodes(0, 0), isProtected = true })
    patients.step(god, 1)
    check.equal(god.stats.chill, 0, "a god")
end)

local function feverIn(seen, settings)
    local p = patients.new(seen, settings)
    Engine.catch(p, "pneumonia").at = 0.5
    patients.step(p, 1)
    return p.stats.warmth
end

test("a disease brings fever, but never warms a freezing character", function()
    check.equal(feverIn(), 39, "the fever")
    check.equal(feverIn({ chill = 0.5 }), nil, "chilled")
    check.equal(feverIn({ air = { airC = -5, gameAirC = 15 }, nodes = nodes(0.3, 0) }), nil, "in a cold room")
    check.equal(feverIn({ air = { airC = -5, gameAirC = -5 }, nodes = nodes(0.3, 0) }), nil, "in the frost")
    check.equal(feverIn({ air = { airC = -5, gameAirC = -5 }, nodes = nodes(4, 0) }), 39, "dressed for the frost")
    check.equal(feverIn({ air = { airC = 15, gameAirC = 20 }, nodes = nodes(0.3, 0) }), 39, "in a cool room")
    local cool = { airC = 15, gameAirC = 15 }
    check.equal(feverIn({ air = cool, nodes = nodes(0.3, 0, 37) }), 39, "its own warm skin does not count")
    local windy = nodes(0.3, 0)
    for _, node in ipairs(windy) do
        node.draft = 10
    end
    check.equal(feverIn({ air = cool, nodes = windy }), nil, "in an icy wind")
    check.equal(feverIn(nil, { BodyTemperatureEnabled = false }), nil, "switched off")
end)

-- Fainting ------------------------------------------------------------------------------------------------------------------

local function bloodless(seen, settings)
    local p = patients.new(seen, settings)
    p.settings.BloodRegenEnabled, p.state.blood.ml = false, 2000
    return p
end

test("at a critical loss of blood a character faints, and then not for an hour", function()
    local p = bloodless()
    p.luck = 0
    patients.live(p, 1)
    check.equal(p.faints, 1, "the first minute")
    patients.live(p, 59)
    check.equal(p.faints, 1, "the rest of the hour")
    patients.live(p, 2)
    check.equal(p.faints, 2, "the next hour")
end)

test("nobody faints with enough blood, in fear, asleep, driving or as a god", function()
    local p = patients.new()
    p.luck = 0
    patients.live(p, 10)
    check.equal(p.faints, 0, "with all the blood")
    for name, value in pairs({ panic = 0.6, stress = 0.6, isAsleep = true, isInVehicle = true, isProtected = true }) do
        p = bloodless({ [name] = value })
        p.luck = 0
        patients.live(p, 10)
        check.equal(p.faints, 0, name)
    end
    p = bloodless(nil, { BlackoutEnabled = false })
    p.luck = 0
    patients.live(p, 10)
    check.equal(p.faints, 0, "switched off")
end)

test("the chance to faint does not depend on the length of a step", function()
    local once = Numbers.chanceWithin(1 / 50, 10)
    check.isTrue(math.abs(once - (1 - 0.98 ^ 10)) < 0.0001, "ten minutes at once: " .. once)
    for minutes, faints in pairs({ [1] = 0, [10] = 1 }) do
        local p = bloodless()
        p.luck = 0.1
        patients.step(p, minutes)
        check.equal(p.faints, faints, minutes .. " minutes, 0.1 on the dice")
    end
end)

test("the pause between two faints begins when the character is awake", function()
    local p = bloodless()
    p.luck = 0
    patients.step(p, 1)
    p.seen.isAsleep = true
    patients.live(p, 60)
    p.seen.isAsleep = false
    patients.live(p, 58)
    check.equal(p.faints, 1, "an hour asleep and an hour awake")
    patients.live(p, 3)
    check.equal(p.faints, 2, "after that")
end)

-- Healing --------------------------------------------------------------------------------------------------------------------

test("a hungry, thirsty, tired or stressed body does not heal", function()
    local limits = { hunger = 0.3, thirst = 0.3, fatigue = 0.5, stress = 0.5 }
    for name, limit in pairs(limits) do
        local p = patients.new({ [name] = limit })
        patients.step(p, 1)
        check.isTrue(not p.body.isHealingStopped, name .. " at the limit")
        p.seen[name] = limit + 0.01
        patients.step(p, 1)
        check.isTrue(p.body.isHealingStopped, name .. " over the limit")
        check.equal(p.state.healing[name], true, "the reason")
    end
    local p = patients.new({ pain = 50 })
    patients.step(p, 1)
    check.isTrue(not p.body.isHealingStopped, "pain is off by default")
    p.settings.HealingRequiresNoPain = true
    patients.step(p, 1)
    check.isTrue(p.body.isHealingStopped, "pain when it is on")
end)

test("a tired body heals asleep and at the edge of death", function()
    for _, seen in ipairs({ { fatigue = 0.9, isAsleep = true }, { fatigue = 0.9, health = 9 } }) do
        local p = patients.new(seen)
        patients.step(p, 1)
        check.isTrue(not p.body.isHealingStopped, "stopped")
    end
end)

-- The plans ------------------------------------------------------------------------------------------------------------------

test("the strongest wish counts", function()
    local stats, body = StatPlan.new(), BodyPlan.new()
    stats:share("SICKNESS", 0.3)
    stats:share("SICKNESS", 0.5)
    stats:share("SICKNESS", 0.4)
    check.equal(stats.shares.SICKNESS, 0.5, "the share")
    stats:warm(38)
    stats:warm(39)
    stats:warm(38.5)
    check.equal(stats.warmth, 39, "the fever")
    stats:raise("FATIGUE", 0.4, 0.05)
    stats:raise("FATIGUE", 0.6, 0.1)
    stats:raise("FATIGUE", 0.5, 0.02)
    check.equal(stats.rises.FATIGUE.upTo, 0.6, "the rise")
    body:healthAtMost(60)
    body:healthAtMost(40)
    body:healthAtMost(50)
    check.equal(body.ceiling, 40, "the ceiling")
    body:cold(30)
    body:cold(65)
    body:cold(20)
    check.equal(body.coldStrength, 65, "the cold")
    stats:clear()
    body:clear()
    check.equal(stats.shares.SICKNESS or stats.warmth or stats.rises.FATIGUE or body.ceiling, nil, "after clearing")
    check.equal(body.coldStrength, 0, "the cold after clearing")
end)
