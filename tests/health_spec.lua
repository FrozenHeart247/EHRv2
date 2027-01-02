-- Health in the running game: what the mod writes into the game's own fields, and that nothing of it stays behind.

local World = require "support/World"
local Patient = require "support/Patient"
local Clinic = require "support/Clinic"

local LUA = World.luaFolder("ExtensiveHealthReworkV2")
local newGame, start, play, patientOf = Clinic.newGame, Clinic.start, Clinic.play, Clinic.patientOf
local startIll, recover = Clinic.startIll, Clinic.recover

local function near(value, expected, what, tolerance)
    check.isTrue(value ~= nil and math.abs(value - expected) < (tolerance or 0.001),
        what .. ": " .. tostring(value) .. " instead of " .. expected)
end

test("the patient of the other specs has the same modules in the same order", function()
    local names = {}
    for name in host.read(LUA .. "server/EHR2/Server/Systems.lua"):gmatch('Runtime%.onStep%("[%w_]+", (%w+)%.step%)') do
        names[#names + 1] = name
    end
    check.equal(#names, #Patient.ORDER, "the number of modules")
    for i, path in ipairs(Patient.ORDER) do
        check.equal(path:match("%w+$"), names[i], "step " .. i)
    end
end)

test("the senses read what they say", function()
    local traits = { PRONE_TO_ILLNESS = true, ["ExtensiveHealth:sickly"] = true }
    local game = newGame({ username = "anna", chill = 0.7, firstAid = 4, traits = traits, stats = { PANIC = 40 } },
        { username = "ben" })
    local world = start("server", game)
    play(world, 5)
    local seen = world.runtime.patient("anna#0#0").seen
    near(seen.chill, 0.7, "the chill")
    near(seen.coldFactor, 1.7, "the game's own trait")
    near(seen.panic, 0.4, "the panic")
    check.equal(seen.firstAid, 4, "First Aid")
    check.equal(seen.isSickly, true, "our trait")
    check.equal(seen.isNeverTired, true, "a server without sleep")
    seen = world.runtime.patient("ben#0#0").seen
    check.equal(seen.isSickly, false, "without the trait")
    for options, isNeverTired in pairs({ SleepAllowed = true, SleepNeeded = true, ["SleepAllowed SleepNeeded"] = false }) do
        game = newGame({ username = "anna" })
        game.serverOptions = options
        world = start("server", game)
        play(world, 5)
        check.equal(patientOf(world).seen.isNeverTired, isNeverTired, "a server with " .. options)
    end
end)

-- The cold --------------------------------------------------------------------------------------------------------------------

test("a cold drives the game's own one and takes it away again", function()
    for _, role in ipairs({ "server", "single" }) do
        local world, facts = startIll(role, "common_cold", 0.55)
        check.equal(facts.cold.strength, 65, role .. ": the strength")
        check.equal(facts.cold.timer, -1, role .. ": the game's timer stands")
        check.equal(facts.cold.catching, 0, role .. ": the way to a second cold")
        check.isTrue(facts.stats.SICKNESS > 0.1, role .. ": the moodle")
        recover(world, "common_cold")
        check.equal(facts.cold.strength, nil, role .. ": the cold after recovery")
        check.isTrue(facts.stats.SICKNESS < 0.00001, role .. ": the sickness after recovery")
    end
end)

-- The game saves the stats, the cold and the player's modData, but not the second copies.
local function restart(facts, settings)
    local game = newGame({ username = "anna", hours = facts.hours, modData = facts.modData, stats = facts.stats,
        cold = facts.cold })
    for name, value in pairs(settings or {}) do
        game.settings[name] = value
    end
    local world = start("server", game)
    play(world, 10)
    return world, game.players[1].facts
end

test("after a restart in the middle nothing stays behind either", function()
    for _, id in ipairs({ "common_cold", "pneumonia" }) do
        local _, facts = startIll("server", id, 0.55, { username = "anna", hours = 5 })
        local sickness = facts.stats.SICKNESS
        check.isTrue(sickness > 0.1, "sick before the restart")
        local again, after = restart(facts)
        check.equal(after.stats.SICKNESS, sickness, id .. ": the sickness after the restart")
        recover(again, id)
        check.isTrue(after.stats.SICKNESS < 0.00001, id .. ": the sickness after recovery")
        check.equal(after.cold.strength, nil, id .. ": the cold after recovery")
    end
end)

test("our cold goes when it is switched off, also while the server is down", function()
    local world, facts = startIll("server", "common_cold", 0.55)
    world.game.settings.CommonColdEnabled = false
    play(world, 6)
    check.equal(facts.cold.strength, nil, "switched off in the game")
    for _, setting in ipairs({ "CommonColdEnabled", "DiseaseEnabled" }) do
        _, facts = startIll("server", "common_cold", 0.55, { username = "anna", hours = 5 })
        check.equal(facts.cold.strength, 65, "before the restart")
        _, facts = restart(facts, { [setting] = false })
        check.equal(facts.cold.strength, nil, setting .. " switched off during the restart")
        check.isTrue(facts.stats.SICKNESS < 0.00001, setting .. ": the sickness")
    end
end)

test("the game's own cold works only when ours is switched off", function()
    local game = newGame({ username = "anna", cold = { strength = 30, catching = 50 } })
    local world = start("server", game)
    play(world, 10)
    check.equal(game.players[1].facts.cold.strength, nil, "ours is on")
    check.equal(game.players[1].facts.cold.catching, 0, "the way to the game's cold")
    for _, setting in ipairs({ "CommonColdEnabled", "DiseaseEnabled" }) do
        game = newGame({ username = "anna", cold = { strength = 30, catching = 50 } })
        game.settings[setting] = false
        world = start("server", game)
        play(world, 10)
        check.equal(game.players[1].facts.cold.strength, 30, setting .. " is off")
        check.equal(game.players[1].facts.cold.catching, 50, "the way to the game's cold")
    end
end)

-- The stats -------------------------------------------------------------------------------------------------------------------

test("the sickness of another mod stays", function()
    local world, facts = startIll("server", "pneumonia", 0.6, { username = "anna", stats = { SICKNESS = 0.2 } })
    near(facts.stats.SICKNESS, 0.55, "the larger one, not the sum")
    recover(world, "pneumonia")
    near(facts.stats.SICKNESS, 0.2, "theirs")
end)

test("a disease makes tired slowly, and never less tired than before", function()
    local world, facts = startIll("single", "pneumonia", 0.5, { username = "anna", stats = { ENDURANCE = 0.5 } })
    play(world, 150)
    check.isTrue((facts.stats.FATIGUE or 0) > 0.02 and facts.stats.FATIGUE < 0.05, "after 40 game minutes: "
        .. tostring(facts.stats.FATIGUE))
    near(facts.stats.ENDURANCE, 0.5, "a lower endurance stays")
    facts.stats.FATIGUE = 0.9
    play(world, 10)
    near(facts.stats.FATIGUE, 0.9, "a worse tiredness stays")
end)

test("on a server without sleep the tiredness costs endurance instead", function()
    local world, facts = startIll("server", "common_cold", 0.55)
    play(world, 10)
    check.equal(facts.stats.FATIGUE or 0, 0, "the tiredness")
    near(facts.stats.ENDURANCE, 1 - 0.6 * 0.45, "the endurance")
end)

-- The temperature ---------------------------------------------------------------------------------------------------------------

test("a fever warms the body slowly and lets it cool down after recovery", function()
    local world, facts, patient = startIll("server", "pneumonia", 0.05)
    check.equal(facts.core, 37, "before the fever")
    patient.state.conditions.pneumonia.at = 0.3
    local before = 37
    for _ = 1, 36 do
        play(world, 0.5)
        check.isTrue(facts.core - before < 0.2, "a jump from " .. before .. " to " .. facts.core)
        -- The game cools the body a little all the time.
        facts.core = facts.core - 0.02
        facts.stats.TEMPERATURE = facts.core
        before = facts.core
    end
    near(facts.core, 38, "the fever", 0.1)
    facts.core = 39.5
    play(world, 5)
    near(facts.core, 39.5, "a fever never cools a warmer body")
    recover(world, "pneumonia")
    facts.core = 37.2
    play(world, 5)
    near(facts.core, 37.2, "after recovery nobody touches it")
end)

test("a cold room takes warmth away", function()
    local nodes = {}
    for i = 1, 17 do
        nodes[i] = { surface = 1 / 17, insulation = 0, wetness = 0 }
    end
    local world = start("server", newGame({ username = "anna", nodes = nodes }))
    local facts = world.game.players[1].facts
    play(world, 20)
    check.equal(facts.core, 37, "where the game is right")
    -- The game believes in 10 degrees here.
    world:require("EHR2/Game/Air").provide("cold room", { sample = function() return { airC = -10 } end })
    play(world, 20)
    local before = facts.core
    play(world, 20)
    check.isTrue(before - facts.core > 0.5 and before - facts.core < 2.5, "naked, in 20 s: " .. before - facts.core)
end)

-- Health ------------------------------------------------------------------------------------------------------------------------

test("the health goes no higher than pneumonia allows", function()
    local _, facts = startIll("server", "pneumonia", 0.8)
    check.isTrue(facts.health <= 45.1 and facts.health > 40, "the health: " .. facts.health)
end)

test("hunger stops the healing of the game; food, leaving and death bring it back", function()
    for _, way in ipairs({ "food", "leaving", "death" }) do
        local game = newGame({ username = "anna", stats = { HUNGER = 0.5 } })
        local world = start("server", game)
        local facts = game.players[1].facts
        play(world, 10)
        for name, value in pairs(facts.additions) do
            check.equal(value, 0, name .. " while hungry")
        end
        if way == "leaving" then
            game.players = {}
        elseif way == "death" then
            facts.isDead = true
        else
            facts.stats.HUNGER = 0
        end
        play(world, 10)
        check.equal(facts.additions.StandardHealthAddition, 0.002, way .. ": the game's number")
        check.equal(facts.additions.HealthFromFood, 0.015, way .. ": the game's number for food")
    end
end)
