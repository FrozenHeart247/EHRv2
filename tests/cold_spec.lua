-- A room colder than the game believes against the same air outdoors, on the game's own formulas of the body temperature.

local Clinic = require "support/Clinic"
local ColdRoom = require "support/ColdRoom"
local Heat = require "support/Heat"

-- The core after every part of the time, and how often the moodle of cold has changed.
local function coolDown(options, parts, seconds)
    local game, world, facts = ColdRoom.start(options)
    local cores = {}
    for i = 1, parts do
        game:play(world, seconds, options.fps)
        cores[i] = facts.core
    end
    return cores, facts.turns
end

local function compare(options, parts, seconds, tolerance)
    local outdoors, turns = coolDown({ clothes = options.clothes, wetness = options.wetness, fps = options.fps,
        speed = options.speed, gameAirC = options.roomC }, parts, seconds)
    local room, turnsInRoom = coolDown(options, parts, seconds)
    for i, core in ipairs(outdoors) do
        check.isTrue(math.abs(core - room[i]) < tolerance, string.format("%d fps, after %d s: outdoors %.2f, in the room %.2f",
            options.fps, i * seconds, core, room[i]))
    end
    check.isTrue(turnsInRoom <= turns + 1, string.format("%d fps: the moodle changes %d times, outdoors %d", options.fps,
        turnsInRoom, turns))
    return outdoors[parts]
end

for name, case in pairs({ naked = { Heat.NAKED }, ["in light clothes"] = { Heat.LIGHT },
    ["in warm clothes"] = { Heat.WARM }, ["in wet clothes"] = { Heat.LIGHT, 0.5 } }) do
    test("a cold room cools a character " .. name .. " like the same air outdoors", function()
        for _, fps in ipairs({ 10, 60 }) do
            local last = compare({ clothes = case[1], wetness = case[2], fps = fps, gameAirC = 15, roomC = -10 }, 6, 20, 0.1)
            check.isTrue(36.9 - last > 0.7, fps .. " fps: the frost only takes it to " .. last)
        end
    end)
end

-- A heated house whose air the game takes for 22 degrees, or a place by the fire. In ten minutes the body comes close to
-- its balance, and there every mistake adds up.
for name, case in pairs({ ["a long stay in the cold"] = { Heat.LIGHT, 0, 22, 0 },
    ["a long stay at a limit of the moodle"] = { Heat.LIGHT, 0, 22, 5 },
    ["a wet character by a fire that does not warm the room"] = { Heat.LIGHT, 0.5, 28, 10 } }) do
    test(name .. " ends as outdoors", function()
        for _, fps in ipairs({ 10, 60 }) do
            compare({ clothes = case[1], wetness = case[2], fps = fps, gameAirC = case[3], roomC = case[4] }, 5, 120, 0.1)
        end
    end)
end

-- Single player asleep, and a server where everybody sleeps: then a single tick is longer than a beat.
for name, case in pairs({ ["single player"] = { 60, 40, 0.1 }, ["a server"] = { 10, 120, 0.8 } }) do
    test("a night asleep in a cold house ends as outdoors: " .. name, function()
        local fps, speed, tolerance = unpack(case)
        for _, clothes in ipairs({ Heat.LIGHT, Heat.WARM }) do
            compare({ clothes = clothes, fps = fps, speed = speed, gameAirC = 22, roomC = 0 }, 4, 450 / speed, tolerance)
        end
    end)
end

test("the warm air that the game sees would hardly cool the same character", function()
    check.isTrue(coolDown({ clothes = Heat.LIGHT, fps = 10, gameAirC = 15 }, 1, 120)[1] > 36, "without the addon")
    check.isTrue(coolDown({ clothes = Heat.LIGHT, fps = 10, gameAirC = 15, roomC = 15 }, 1, 120)[1] > 36, "the same air")
end)

-- Where the game begins to halve its steps, a little more loss makes a body outdoors cool more slowly.
test("a room a little colder never warms the body", function()
    for gameAirC = -6, 2, 2 do
        local options = { clothes = Heat.LIGHT, fps = 60, gameAirC = gameAirC }
        local without = coolDown(options, 3, 20)
        options.roomC = gameAirC - 2
        for i, core in ipairs(coolDown(options, 3, 20)) do
            check.isTrue(core <= without[i] + 0.005, string.format("%d C after %d s: %.3f, without the room %.3f",
                options.roomC, 20 * i, core, without[i]))
        end
    end
end)

-- The game calls for a moodle below 36.5 degrees. Outdoors the body rests a few hundredths above it in this air.
for name, case in pairs({ ["in light clothes"] = { Heat.LIGHT, 18, 28 }, ["in warm clothes"] = { Heat.WARM, 13, 22 } }) do
    test("the moodle stays calm in a room just warm enough, " .. name, function()
        for step = 0, 3 do
            local roomC = case[2] + step / 4
            local game, world, facts = ColdRoom.start({ clothes = case[1], gameAirC = case[3], roomC = roomC })
            game:play(world, 100, 60)
            facts.turns = 0
            game:play(world, 60, 60)
            check.isTrue(facts.turns <= 1, string.format("%.2f C: %d changes at %.3f", roomC, facts.turns, facts.core))
        end
    end)
end

test("a freezing body passes a limit of the moodle once, at a high frame rate too", function()
    local turns = {}
    for i, gameAirC in ipairs({ 3, 22 }) do
        local game, world, facts = ColdRoom.start({ clothes = Heat.LIGHT, wetness = 0.5, gameAirC = gameAirC, roomC = 3,
            core = 30.6 })
        for _, node in ipairs(facts.nodes) do
            node.skin = 22
        end
        game:play(world, 40, 144)
        check.isTrue(facts.core < 30, "it comes to " .. facts.core)
        turns[i] = facts.turns
    end
    check.isTrue(turns[2] <= turns[1] + 1, turns[2] .. " changes, outdoors " .. turns[1])
end)

test("what another mod does to the body temperature is not lost", function()
    local game, world, facts = ColdRoom.start({ clothes = Heat.LIGHT, gameAirC = 15, roomC = 0 })
    game:play(world, 10, 10)
    -- In the same frame as our own write, before it.
    local patient = Clinic.patientOf(world)
    local BodyHeat = world:require("EHR2/Game/BodyHeat")
    local function hold(theirs)
        facts.stats.TEMPERATURE = host.float32(facts.core) + theirs
        patient.heat = nil
        BodyHeat.hold(patient, 24, 5)
        return facts.stats.TEMPERATURE
    end
    check.isTrue(math.abs(hold(1) - hold(0) - 1) < 0.001, "a degree more")
    check.isTrue(math.abs(hold(-1) - hold(0) + 1) < 0.001, "a degree less")
    -- The body has not moved since our write: nothing piles up.
    local value = hold(0)
    BodyHeat.hold(patient, 24, 5)
    check.isTrue(math.abs(facts.stats.TEMPERATURE - value) < 0.02, "twice without a tick of the body")
end)
