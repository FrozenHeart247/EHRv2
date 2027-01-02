-- What a player sees, hears and does about an illness: sneezes, lines, pills, the exam, a faint.

local World = require "support/World"
local Clinic = require "support/Clinic"
local Screen = require "support/Screen"

local newGame, start, play, patientOf = Clinic.newGame, Clinic.start, Clinic.play, Clinic.patientOf
local startIll = Clinic.startIll

local TABLETS, TEA = "ExtensiveHealth.ColdFluTablets", "ExtensiveHealth.CommonColdTea"

-- Sneezes and coughs ----------------------------------------------------------------------------------------------------------

test("in single player a cold is seen and heard, and the zombies hear it too", function()
    local world, facts, patient = startIll("single", "common_cold", 0.55)
    patient.state.conditions.common_cold.sign = 0
    play(world, 5)
    check.equal(facts.noises[1], "SneezeHeavy", "the voice")
    check.equal(facts.said[#facts.said], "IGUI_PlayerText_Sneeze", "the words")
    check.contains(facts.Ext, "Sneeze")
    check.equal(world.game.noises[1].radius, 20, "the noise for the zombies")
end)

test("a cold never coughs, pneumonia never sneezes and coughs worse from its second stage on", function()
    for _, case in ipairs({ { "common_cold", 0.49, "SneezeHeavy" }, { "pneumonia", 0.15, "Cough" },
        { "pneumonia", 0.49, "EhrSevereCough" }, { "pneumonia", 0.85, "EhrSevereCough" } }) do
        local id, voice = case[1], case[3]
        local world, facts, patient = startIll("single", id, case[2])
        for i = 1, 20 do
            world.game.random = (i * 37 % 101) / 101
            patient.state.conditions[id].sign = 0
            play(world, 4)
        end
        check.isTrue(#facts.noises >= 15, id .. ": noises " .. #facts.noises)
        for _, noise in ipairs(facts.noises) do
            check.equal(noise, voice, id .. " at " .. case[2])
        end
        check.contains(facts.Ext, id == "pneumonia" and "Cough" or "Sneeze")
    end
end)

test("the game or the mod has every voice, for both sexes", function()
    local media = World.luaFolder("ExtensiveHealthReworkV2"):gsub("lua/$", "")
    local own = host.read(media .. "scripts/EHR2_Sounds.txt")
    local code, count = host.read(media .. "lua/client/EHR2/Client/Signs.lua"), 0
    for voice in code:gmatch('[%w]+ = "(%u%w+)"') do
        count = count + 1
        for _, sex in ipairs({ "Male", "Female" }) do
            local game = host.readGameFile("media/scripts/generated/sounds/player/sounds_player_voice_" .. sex:lower()
                .. ".txt")
            check.isTrue((game .. own):find("sound Voice" .. sex .. voice .. "%s") ~= nil, sex .. " " .. voice)
        end
    end
    check.equal(count, 6, "voices in the code")
    for file in own:gmatch("file = media/([%w_/%.]+),") do
        check.isTrue(host.exists(media .. file), file)
    end
end)

test("without the sounds of coughs the words and the noise for zombies stay, and sneezes are heard", function()
    for id, voices in pairs({ common_cold = 1, pneumonia = 0 }) do
        local world, facts, patient = startIll("single", id, 0.49, nil, { CoughSoundsEnabled = false })
        patient.state.conditions[id].sign = 0
        play(world, 4)
        check.equal(#facts.noises, voices, "voices, " .. id)
        check.equal(#world.game.noises, 1, "what zombies heard, " .. id)
        check.contains(facts.said[#facts.said], "IGUI_PlayerText_")
    end
end)

test("a tissue in the hand muffles it, so that zombies hear nothing, and is used up", function()
    for id, voice in pairs({ common_cold = "SneezeLight", pneumonia = "MuffledCough" }) do
        local world, facts, patient = startIll("single", id, 0.55)
        facts.inHand = world.game:newTissue(1)
        for i = 1, 2 do
            patient.state.conditions[id].sign = 0
            play(world, 4)
            check.equal(#world.game.noises, i - 1, "what zombies heard after " .. i)
        end
        check.equal(facts.noises[1], voice, "with a tissue")
        check.equal(facts.inHand.uses, 0, "the tissue")
        check.isTrue(facts.noises[2] ~= voice, "without one: " .. tostring(facts.noises[2]))
        facts.inOtherHand = world.game:newTissue(1)
        patient.state.conditions[id].sign = 0
        play(world, 4)
        check.equal(facts.noises[3], voice, "with a tissue in the other hand")
    end
end)

test("only players who are near hear it", function()
    local game = newGame({ username = "anna", onlineId = 7 }, { username = "ben", x = 120 }, { username = "cid", x = 300 })
    local world = start("server", game)
    play(world, 5)
    local anna = world.runtime.patient("anna#0#0")
    world.engine.catch(anna, "pneumonia").at = 0.5
    anna.state.conditions.pneumonia.sign = 0
    game.sent = {}
    play(world, 5)
    check.equal(game.noises[1].radius, 35, "the noise for the zombies")
    local heard = {}
    for _, message in ipairs(Clinic.told(world, "noise")) do
        heard[#heard + 1] = message.player.facts.username .. message.args.id .. message.args.kind
    end
    table.sort(heard)
    check.equal(table.concat(heard, " "), "anna7severeCough ben7severeCough", "who hears it")
end)

test("a player whom this client does not see does not make the own one cough", function()
    local world = start("client", newGame({ username = "a" }))
    local Signs, facts = world:require("EHR2/Client/Signs"), world.game.players[1].facts
    Signs.noise({ player = 0, id = 99, kind = "cough" })
    check.equal(#facts.noises, 0, "a stranger")
    facts.onlineId = 5
    Signs.noise({ player = 0, id = 5, kind = "cough" })
    Signs.noise({ player = 0, id = 5, kind = "cough" })
    check.equal(#facts.noises, 1, "the own cough, told twice")
    check.equal(facts.Ext, "Cough", "the animation")
end)

test("another player coughs without an animation of ours", function()
    local world = start("client", newGame({ username = "a" }))
    local other = world.game:newPlayer({ username = "ben", onlineId = 9, isRemote = true })
    world.env.getPlayerByOnlineID = function() return other end
    world:require("EHR2/Client/Signs").noise({ player = 0, id = 9, kind = "cough", isMuffled = true })
    check.equal(other.facts.noises[1], "MuffledCough", "the voice")
    check.equal(other.facts.said[1], "IGUI_PlayerText_CoughMuffled", "the words")
    check.equal(other.facts.Ext, nil, "the animation")
end)

-- Lines -------------------------------------------------------------------------------------------------------------------------

test("of several news the latest one is said, and never by a sleeper", function()
    local world = start("server", newGame({ username = "anna" }))
    play(world, 5)
    local patient = patientOf(world)
    patient.body:clear()
    patient.body:say("IGUI_EHR2_Say_Better")
    patient.body:say("IGUI_EHR2_Say_Last")
    world.game.sent = {}
    world:require("EHR2/Game/Signs").show(patient)
    local said = Clinic.told(world, "say")
    check.equal(#said .. said[1].args.key, "1IGUI_EHR2_Say_Last", "said")
    world = start("single", newGame({ username = "anna", isAsleep = true }))
    world:require("EHR2/Client/Signs").say({ player = 0, key = "IGUI_EHR2_Say_Felt" })
    check.equal(#world.game.players[1].facts.said, 0, "in the sleep")
end)

test("who sleeps when it gets too late is woken and warned", function()
    local world, facts = startIll("single", "pneumonia", 0.915, { username = "anna", isAsleep = true })
    play(world, 10)
    check.equal(facts.isAsleep, false, "asleep")
    check.equal(facts.said[#facts.said], "IGUI_EHR2_Say_Last", "the line")
end)

-- Medicine ------------------------------------------------------------------------------------------------------------------------

test("the functions of the items are where the game looks for them", function()
    local world = start("single", newGame({ username = "anna" }))
    play(world, 5)
    local game, player, meds = world.game, world.game.players[1], patientOf(world).state.meds
    world.env.EHR2Items.take(game:newItem(TABLETS), player)
    check.equal(meds[TABLETS].streak, 1, "a pill")
    world.env.EHR2Items.take(game:newItem(TEA, "Food"), player, 0.5)
    check.equal(meds[TEA].portion, 0.5, "half a cup")
    check.equal(table.concat(game.itemChanges, "; "), "Base.Antibiotics: OnEat = EHR2Items.take; Base.Antibiotics: "
        .. "Tooltip = Tooltip_EHR2_Antibiotics", "the game's antibiotics")
end)

test("a server does not believe in food that lies nowhere", function()
    local world = start("server", newGame({ username = "anna" }))
    play(world, 5)
    local game, player, meds = world.game, world.game.players[1], patientOf(world).state.meds
    world.env.EHR2Items.take(game:newItem(TEA, "Food"), player, 1)
    check.equal(meds[TEA], nil, "made up by a client")
    world.env.EHR2Items.take(game:newItem(TEA, "Food", {}), player, 1)
    check.equal(meds[TEA].streak, 1, "a real cup")
    world.env.EHR2Items.take(game:newItem("ExtensiveHealth.PlantBasedAntibiotics", "Food", nil, {}), player, 1)
    check.isTrue(meds["ExtensiveHealth.PlantBasedAntibiotics"] ~= nil, "food on the ground")
    world.env.EHR2Items.take(game:newItem(TABLETS), player)
    check.equal(meds[TABLETS].streak, 1, "the last pill of a bottle that is gone")
end)

test("on a client a pill changes nothing", function()
    local world = start("client", newGame({ username = "a" }))
    world.env.EHR2Items.take(world.game:newItem(TABLETS), world.game.players[1])
    check.equal(#world.game.sent, 0, "messages")
end)

-- The exam ------------------------------------------------------------------------------------------------------------------------

local function choose(world, text, isTest)
    local menu = Screen.newMenu()
    world:fire("OnFillWorldObjectContextMenu", 0, menu, {}, isTest == true)
    return menu:find(text), menu
end

test("who feels ill can look at themselves and says what it is", function()
    local world, facts = startIll("single", "common_cold", 0.1)
    check.equal(choose(world, "IGUI_EHR2_ExamineSelf"), nil, "the menu before anything is felt")
    patientOf(world).state.conditions.common_cold.at = 0.55
    play(world, 6)
    facts.firstAid, facts.vehicle = 10, {}
    check.equal(choose(world, "IGUI_EHR2_ExamineSelf"), nil, "in a car")
    facts.vehicle = nil
    local _, menu = choose(world, "", true)
    check.equal(#menu.options, 0, "the game only asks whether there is a menu")
    Screen.choose(choose(world, "IGUI_EHR2_ExamineSelf"))
    local action = world.game.screen.queue[1]
    check.equal(action.maxTime, 480, "how long it takes")
    check.equal(action.stopOnWalk, true, "walking ends it")
    check.isTrue(action:complete(), "the action")
    check.equal(facts.said[#facts.said], "IGUI_EHR2_Say_Sure:IGUI_EHR2_Condition_common_cold", "the line")
    play(world, 2)
    local known = world:require("EHR2/Client/Mirror").of(0).conditions[1]
    check.equal(known.diagnosis .. " " .. known.certainty, "common_cold sure", "what the panel will show")
end)

-- "Sure common_cold"
local function examine(world, patient)
    world.game.sent = {}
    world:require("EHR2/Game/Deeds").tell(patient.player, "examine", {})
    local args = Clinic.told(world, "say")[1].args
    return args.key:match("Say_(%w+)") .. " " .. (args.name and args.name:match("Condition_(.+)") or "-")
end

test("the exam names what matters most and nothing that is hidden", function()
    local world, _, patient = startIll("server", "pneumonia", 0.05, { username = "anna", firstAid = 10 })
    check.equal(examine(world, patient), "Nothing -", "a hidden disease")
    local conditions = patient.state.conditions
    conditions.common_cold = { at = 0.42, hours = 40, n = 2, isTurning = true }
    check.equal(examine(world, patient), "Sure common_cold", "a cold and a hidden disease")
    conditions.pneumonia.at = 0.12
    check.equal(examine(world, patient), "Sure pneumonia", "pneumonia that has just begun, and a cold that passes")
end)

test("of two deadly diseases the one that grows matters more", function()
    local world, _, patient = startIll("server", "pneumonia", 0.5, { username = "anna", firstAid = 10 })
    world:require("EHR2/Domain/Conditions/Registry").add({
        id = "measles", setting = "PneumoniaEnabled", kind = "deadly", hours = { 10, 10 },
        stages = { { share = 0.1, hidden = true }, { share = 0.9, fever = 39 } },
        health = { { 0, 100 }, { 1, 0 } }, treatedBy = {}, pressure = 5, learnedAt = 2,
    })
    local conditions = patient.state.conditions
    conditions.pneumonia.isTurning = true
    conditions.measles = { at = 0.2, hours = 10, n = 2 }
    check.equal(examine(world, patient), "Sure measles", "pneumonia that passes, measles that grow")
    conditions.measles = nil
    conditions.common_cold = { at = 0.6, hours = 40, n = 3 }
    check.equal(examine(world, patient), "Sure pneumonia", "pneumonia that passes, a cold that grows")
end)

test("the severity reaches the exam", function()
    local world, _, patient = startIll("server", "pneumonia", 0.9, { username = "anna", firstAid = 1 })
    world.game.random = 0.4
    check.equal(examine(world, patient), "Unsure pneumonia", "the last stage, 0.4 on the dice")
    patient.state.conditions.pneumonia = { at = 0.2, hours = 200, n = 5 }
    check.equal(examine(world, patient), "Unsure common_cold", "the first felt stage, 0.4 on the dice")
end)

-- A faint -------------------------------------------------------------------------------------------------------------------------

local function faint(role, game)
    local world = start(role, game)
    play(world, 5)
    world.game.screen.queue = { "a bandage" }
    world:fire("OnServerCommand", "EHR2", "faint", { player = 0 })
    if role == "single" then
        world:require("EHR2/Client/Faint").start({ player = 0 })
    end
    return world, game.players[1].facts
end

test("in a single-player game a faint is an hour of sleep, and nothing goes on meanwhile", function()
    local game = newGame({ username = "anna" })
    game.minute = 23.5 * 60
    local world, facts = faint("single", game)
    check.equal(world.game.screen.asleep[1], 1, "hours")
    check.equal(facts.isAsleep, true, "asleep")
    check.equal(facts.bed, "averageBed", "the bed")
    check.equal(world.game.screen.speed, 3, "the time runs")
    check.equal(#world.game.screen.queue, 0, "actions that go on")
    check.isTrue(math.abs(facts.wakesAt - 0.52) < 0.02, "the time after midnight: " .. facts.wakesAt)
    world:require("EHR2/Client/Faint").start({ player = 0 })
    check.equal(#world.game.screen.asleep, 1, "a second faint on top")
    play(world, 220)
    check.equal(facts.isAsleep, true, "after 59 game minutes")
    play(world, 10)
    check.equal(facts.isAsleep, false, "after the hour")
    check.equal(facts.isHeld or facts.isHarmless, false, "free to move and to fight")
end)

test("in a single-player game a bite wakes as usual", function()
    local world, facts = faint("single", newGame({ username = "anna" }))
    play(world, 5)
    facts.isAsleep, facts.pressesAim = false, true
    play(world, 1)
    check.equal(facts.isAsleep, false, "asleep")
    check.equal(facts.isHeld, false, "free to move")
end)

test("on a client a faint lasts for fifteen real seconds, whatever keys are pressed", function()
    local world, facts = faint("client", newGame({ username = "a" }))
    facts.pressesMove = true
    play(world, 7)
    check.equal(facts.keyWakings or 0, 0, "woken by walking")
    facts.pressesAim = true
    play(world, 2)
    check.equal(facts.isHeld, true, "unable to walk")
    check.equal(facts.isHarmless, true, "unable to fight")
    check.isTrue(facts.keyWakings > 1 and facts.keyWakings < 8, "the game woke them by the aim key: " .. facts.keyWakings)
    facts.pressesAim = false
    play(world, 1)
    check.equal(facts.isAsleep, true, "after the key is up")
    play(world, 4)
    check.equal(facts.isAsleep, true, "after 14 seconds")
    check.equal(#world.game.screen.asleep, 0, "the sleep of a single-player game")
    play(world, 2)
    check.equal(facts.isAsleep, false, "after 16 seconds")
    check.equal(facts.isHeld or facts.isHarmless, false, "free to move and to fight")
end)

test("the dead do not faint, and who dies in a faint gets up no more", function()
    local world = start("single", newGame({ username = "anna", isDead = true }))
    world:require("EHR2/Client/Faint").start({ player = 0 })
    check.equal(#world.game.screen.asleep, 0, "the sleep of a dead player")
    local client, facts = faint("client", newGame({ username = "a" }))
    play(client, 2)
    facts.isDead = true
    play(client, 1)
    check.equal(facts.isHeld, false, "the keys are free again")
end)

test("on a split screen keys do not end a faint either, and it does not last an hour", function()
    local world, facts = faint("single", newGame({ username = "anna" }, { username = "ben", num = 1 }))
    facts.pressesAim = true
    play(world, 0.3)
    facts.pressesAim = false
    play(world, 13)
    check.equal(facts.isAsleep, true, "after 13 seconds")
    check.equal(world.game.screen.speed, nil, "the time goes on as usual")
    play(world, 3)
    check.equal(facts.isAsleep, false, "after 16 seconds")
end)

test("the game lets go of a player in a faint, and a key for walking still does not end it", function()
    local world, facts = faint("client", newGame({ username = "a" }))
    play(world, 2)
    facts.pressesMove = true
    for _ = 1, 3 do
        facts.isHeld, facts.isHarmless = false, false
        play(world, 3)
        check.equal(facts.isHeld and facts.isHarmless, true, "held again")
    end
    check.isTrue(facts.keyWakings >= 1, "the key woke them: " .. tostring(facts.keyWakings))
    check.equal(facts.isAsleep, true, "after eleven seconds")
end)

test("a zombie that attacks ends the faint, also with the aim key down", function()
    local world, facts = faint("client", newGame({ username = "a" }))
    facts.pressesAim = true
    play(world, 2)
    facts.attackers, facts.isAsleep = 1, false
    play(world, 1)
    check.equal(facts.isHeld or facts.isHarmless, false, "free to move and to fight")
    check.equal(facts.isAsleep, false, "asleep")
end)

test("a sleep after a faint that ended early is a sleep of its own", function()
    local world, facts = faint("client", newGame({ username = "a" }))
    play(world, 2)
    world:fire("OnServerCommand", "EHR2", "wake", { player = 0 })
    check.equal(facts.isAsleep, false, "the loss of blood wakes up")
    check.equal(facts.isHeld, false, "free to move")
    facts.isAsleep = true
    play(world, 20)
    check.equal(facts.isAsleep, true, "gone to bed")
    world:fire("OnServerCommand", "EHR2", "wake", { player = 0 })
    check.equal(facts.isAsleep, false, "a usual sleeper is woken too")
end)

test("the server tells a bloodless player to faint", function()
    local game = newGame({ username = "anna" })
    local world = start("server", game)
    play(world, 5)
    patientOf(world).state.blood.ml, game.random = 2000, 0
    play(world, 8)
    check.equal(#Clinic.told(world, "faint"), 1, "messages")
end)
