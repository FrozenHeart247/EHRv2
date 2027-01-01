-- The running mod against a small imitation of the game: joining, leaving, death, attacks on modData.

local World = require "support/World"
local Game = require "support/Game"

local COPIES = "EHR2_States"

local function start(role, game)
    local world = World.start({ role = role, mods = { "ExtensiveHealthReworkV2" }, game = game })
    world:fire(role == "server" and "OnServerStarted" or "OnGameStart")
    world.runtime = world:require("EHR2/Server/Runtime")
    return world
end

local function play(world, seconds, fps)
    world.game:play(world, seconds, fps)
end

local function isEmpty(list)
    for _ in pairs(list) do
        return false
    end
    return true
end

local function newGame(...)
    local game = Game.new()
    for _, facts in ipairs({ ... }) do
        game.players[#game.players + 1] = game:newPlayer(facts)
    end
    return game
end

for _, role in ipairs({ "server", "single" }) do
    test(role .. ": a player joins, lives and keeps the hours in the state", function()
        local world = start(role, newGame({ username = "anna" }))
        play(world, 60)
        local facts = world.game.players[1].facts
        local state = world.runtime.patient(role == "server" and "anna#0#0" or "single#0").state
        check.isTrue(facts.modData.EHR2 == state, "the state is in modData")
        check.isTrue(math.abs(state.hours - facts.hours) < 0.03, "hours in the state: " .. tostring(state.hours))
        check.equal(world.game.globalModData[COPIES] ~= nil, role == "server", "a second copy")
    end)

    test(role .. ": an overwritten state is back after one tick", function()
        local world = start(role, newGame({ username = "anna" }))
        play(world, 5)
        local facts = world.game.players[1].facts
        local state = facts.modData.EHR2
        facts.modData.EHR2 = { v = 1, hours = facts.hours, name = "Anna Reed", forged = true }
        play(world, 0.1)
        check.isTrue(facts.modData.EHR2 == state, "the living state")
    end)
end

test("every minute is simulated once for every player", function()
    local game = newGame({ username = "anna" }, { username = "ben", forename = "Ben" }, { username = "ben", num = 1 })
    local world = start("server", game)
    local minutes = {}
    world.runtime.onStep("count", function(patient, count)
        minutes[patient.key] = (minutes[patient.key] or 0) + count
    end)
    play(world, 75)
    for _, key in ipairs({ "anna#0#0", "ben#0#0", "ben#0#1" }) do
        check.isTrue(minutes[key] and minutes[key] >= 19 and minutes[key] <= 20, key .. ": " .. tostring(minutes[key]))
    end
end)

test("a player who returns finds the state as it was left", function()
    local world = start("server", newGame({ username = "anna" }))
    play(world, 30)
    local anna = world.game.players[1]
    local state = anna.facts.modData.EHR2
    world.game.players = {}
    play(world, 30)
    check.equal(world.runtime.patient("anna#0#0"), nil, "a patient while away")
    world.game.players = { world.game:newPlayer({ username = "anna", hours = anna.facts.hours }) }
    play(world, 2)
    check.isTrue(world.runtime.patient("anna#0#0").state == state, "the same state")
end)

test("a server restart takes the second copy", function()
    local world = start("server", newGame({ username = "anna", hours = 5 }))
    play(world, 30)
    local hours, copies = world.game.players[1].facts.hours, world.game.globalModData
    local game = newGame({ username = "anna", hours = hours, modData = { EHR2 = { forged = true } } })
    game.globalModData = copies
    world = start("server", game)
    play(world, 1)
    check.contains(world:logText(), "state: second copy")
end)

test("the new character of a dead player starts clean", function()
    local world = start("server", newGame({ username = "anna", hours = 20 }))
    play(world, 30)
    local old = world.game.players[1]
    old.facts.isDead = true
    play(world, 2)
    check.equal(world.runtime.patient("anna#0#0"), nil, "a patient after death")
    check.isTrue(isEmpty(world.game.globalModData[COPIES]), "no second copy after death")
    world.game.players = { world.game:newPlayer({ username = "anna", forename = "Eve" }) }
    play(world, 2)
    local state = world.runtime.patient("anna#0#0").state
    check.isTrue(state ~= old.facts.modData.EHR2 and state.name == "Eve Reed", "a state of her own")
end)

test("a player without a name yet is left alone", function()
    local world = start("server", newGame({}))
    play(world, 5)
    check.isTrue(isEmpty(world.game.globalModData[COPIES]), "no states")
end)

test("a blank name in single player is no reason to do nothing", function()
    local world = start("single", newGame({ username = "", forename = "", surname = "" }))
    play(world, 5)
    check.isTrue(world.game.players[1].facts.modData.EHR2 ~= nil, "a state")
end)

test("a Steam id of full length goes into the key", function()
    local world = start("server", newGame({ username = "anna", steamId = 76561198012345678 }))
    play(world, 2)
    check.contains(world:logText(), "anna#765611980123456")
end)

test("a renamed character keeps the state", function()
    local world = start("server", newGame({ username = "anna", hours = 5 }))
    play(world, 5)
    local anna = world.game.players[1]
    local state = anna.facts.modData.EHR2
    anna.facts.forename = "Annabel"
    play(world, 5)
    world.game.players = {}
    play(world, 5)
    world.game.players = { world.game:newPlayer({ username = "anna", forename = "Annabel", hours = anna.facts.hours }) }
    play(world, 2)
    check.isTrue(world.runtime.patient("anna#0#0").state == state, "the same state")
end)

test("the second player on a screen is known by the account of the first", function()
    local first = { username = "anna", onlineId = 8, hours = 5 }
    local world = start("server", newGame(first, { username = "ben", num = 1, onlineId = 9, hours = 5 }))
    play(world, 5)
    local second = world.game.players[2]
    local state = second.facts.modData.EHR2
    check.isTrue(world.runtime.patient("anna#0#1").state == state, "a state of his own")
    check.isTrue(state ~= first.modData.EHR2, "not the state of the first player")
    world.game.players = { world.game.players[1] }
    play(world, 5)
    world.game.players[2] = world.game:newPlayer({ username = "ben2", num = 1, onlineId = 9, hours = second.facts.hours,
        modData = { EHR2 = { v = 1, hours = second.facts.hours, name = "Anna Reed", forged = true } } })
    play(world, 2)
    check.isTrue(world.runtime.patient("anna#0#1").state == state, "the same state under another name")
end)

test("the key stays while the first player on the screen is replaced", function()
    local world = start("server", newGame({ username = "anna", onlineId = 8 }, { username = "ben", num = 1, onlineId = 9 }))
    play(world, 5)
    local first, second = world.game.players[1], world.game.players[2]
    local state = second.facts.modData.EHR2
    -- She died, and until her new character is loaded the game does not know her.
    world.game.players = { second }
    play(world, 5)
    check.isTrue(world.runtime.patient("anna#0#1").state == state, "the key of the second player")
    world.game.players = { first, second }
    play(world, 5)
    check.isTrue(world.runtime.patient("anna#0#1").state == state, "afterwards")
end)

test("a group woken by zombies does not pay for the whole night", function()
    local game = newGame()
    for i = 1, 20 do
        game.players[i] = game:newPlayer({ username = "player" .. i, hours = 5 })
    end
    local world = start("server", game)
    play(world, 5)
    game.speed = 120
    play(world, 15)
    game.speed = 1
    local facts = game.players[20].facts
    facts.parts = { ForeArm_L = { bleeding = 5, wound = "deep" } }
    play(world, 20)
    local lost = 5000 - facts.modData.EHR2.blood.ml
    -- Twenty seconds are 200 ml. The rest are the last minutes of the night.
    check.isTrue(lost > 150 and lost < 750, "ml lost: " .. lost)
end)

test("the same account with a new player object starts no second simulation", function()
    local world = start("server", newGame({ username = "anna", hours = 5 }))
    local minutes = 0
    world.runtime.onStep("count", function(_, count) minutes = minutes + count end)
    play(world, 20)
    local old = world.game.players[1]
    world.game.players = { world.game:newPlayer({ username = "anna", hours = old.facts.hours, modData = {} }) }
    play(world, 1)
    minutes = 0
    play(world, 75)
    check.isTrue(minutes >= 19 and minutes <= 21, "minutes simulated in 20: " .. minutes)
end)

test("the hours stay current while everybody sleeps", function()
    local game = newGame()
    for i = 1, 8 do
        game.players[i] = game:newPlayer({ username = "player" .. i, hours = 5 })
    end
    local world = start("server", game)
    play(world, 5)
    -- The game's fast-forward: 3.2 game minutes in a tick of a tenth of a second.
    for _ = 1, 100 do
        game.minute = game.minute + 3.2
        for _, player in ipairs(game.players) do
            player.facts.hours = player.facts.hours + 3.2 / 60
        end
        game.multiplier = 120 * 4.8
        world:fire("OnTick", 0)
        for i, player in ipairs(game.players) do
            local behind = player.facts.hours - world.runtime.patient("player" .. i .. "#0#0").state.hours
            check.isTrue(behind < 0.1, "hours behind: " .. behind)
        end
    end
end)

test("single player: the game saves the living state in every frame, also in a pause", function()
    local world = start("single", newGame({ username = "anna" }))
    play(world, 5)
    local facts = world.game.players[1].facts
    local state, isSaved = facts.modData.EHR2, true
    world.game.onSave = function()
        isSaved = isSaved and facts.modData.EHR2 == state
    end
    -- Another mod overwrites it after our own work in the frame.
    world.env.Events.OnTick.Add(function() facts.modData.EHR2 = { forged = true } end)
    play(world, 2)
    check.isTrue(isSaved, "what every save wrote")
    facts.modData.EHR2 = nil
    world:fire("OnTickEvenPaused", 0)
    check.isTrue(facts.modData.EHR2 == state, "in a pause")
end)

test("a failure for one player does not stop the others", function()
    local world = start("server", newGame({ username = "anna" }, { username = "ben" }, { username = "eve" }))
    local beats, failures = {}, 0
    world.runtime.onBeat("test", function(patient)
        if patient.key ~= "eve#0#0" then
            failures = failures + 1
            error("broken")
        end
        beats[patient.key] = (beats[patient.key] or 0) + 1
    end)
    local flushed = 0
    for _ = 1, 600 do
        -- The game catches an error of a handler and goes on.
        pcall(play, world, 0.1)
        flushed = flushed + #world.game.sent
        world.game.sent = {}
    end
    check.isTrue((beats["eve#0#0"] or 0) > 80, "beats of the healthy one in a minute: " .. tostring(beats["eve#0#0"]))
    check.isTrue(failures <= 2 * 17, "failures in 16 game minutes: " .. failures)
    check.isTrue(flushed >= 3, "messages: " .. flushed)
end)

test("after a failure the beats go on with the next step", function()
    local world = start("server", newGame({ username = "anna" }))
    local beats, isBroken = 0, true
    world.runtime.onBeat("test", function()
        beats = beats + 1
        if isBroken then
            isBroken = false
            error("broken once")
        end
    end)
    for _ = 1, 100 do
        pcall(play, world, 0.1)
    end
    check.isTrue(beats > 8, "beats in ten seconds: " .. beats)
end)

test("a step sees every stat and the sleep of the character", function()
    local stats = { HUNGER = 0.1, THIRST = 0.2, STRESS = 0.3, FATIGUE = 0.4, PAIN = 50 }
    local game = newGame({ username = "anna", isAsleep = true, stats = stats })
    local world = start("server", game)
    local seen = world:require("EHR2/Game/Sensors").read(game.players[1])
    for name, value in pairs(stats) do
        check.equal(seen[name:lower()], value, name)
    end
    check.equal(seen.isAsleep, true, "asleep")
    check.equal(seen.isProtected, false, "protected")
end)

test("our saved share of pain is not taken back before the first step", function()
    local world = start("server", newGame({ username = "anna", hours = 5, parts = { Head = { pain = 42 } } }))
    world.runtime.onStep("test", function(patient) patient.body:pain("Head", 30) end)
    local facts = world.game.players[1].facts
    facts.modData.EHR2 = world.runtime.schema:fresh({ hours = 5, name = "Anna Reed" })
    facts.modData.EHR2.applied.pain.Head = 30
    for _ = 1, 100 do
        play(world, 0.1)
        check.equal(facts.parts.Head.pain, 42, "pain")
    end
end)

test("copies of players who never return are removed after a while", function()
    local day = 24 * 3600
    local game = newGame({ username = "anna" })
    game.milliseconds = 200 * day * 1000
    game.globalModData[COPIES] = { old = { seenAt = 100 * day }, recent = { seenAt = 150 * day }, unknown = {}, broken = 5 }
    local world = start("server", game)
    play(world, 2)
    local copies = game.globalModData[COPIES]
    check.equal(copies.old, nil, "a copy of 100 days")
    check.equal(copies.broken, nil, "no state at all")
    check.isTrue(copies.recent ~= nil and copies.unknown ~= nil, "the others")
    local came = copies["anna#0#0"].seenAt
    check.isTrue(came >= 200 * day and came < 200 * day + 2, "the time of coming")
    game.players = {}
    play(world, 10)
    check.isTrue(copies["anna#0#0"].seenAt > came + 1, "the time of leaving")
end)
