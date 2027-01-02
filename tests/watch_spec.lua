-- The medical watch: its battery, who changes it, where it lies, and the clock of the game.

local World = require "support/World"
local Clinic = require "support/Clinic"
local Items = require "support/Items"
local Screen = require "support/Screen"
local Stub = require "support/Stub"

local newGame, start, play, patientOf = Clinic.newGame, Clinic.start, Clinic.play, Clinic.patientOf

local LEFT, RIGHT = "ExtensiveHealth.EHRMedicalWatch_Left", "ExtensiveHealth.EHRMedicalWatch_Right"
local MINUTE = 3.75

local function near(value, expected, what, tolerance)
    check.isTrue(value ~= nil and math.abs(value - expected) < (tolerance or 0.001),
        what .. ": " .. tostring(value) .. " instead of " .. expected)
end

local function chargeOf(watch)
    return watch:getModData().EHR2_Charge
end

-- Anna with a watch on her left wrist.
local function wearing(role, watch, settings)
    local game = newGame({ username = "anna", onWrist = { LEFT_WRIST = watch } })
    for name, value in pairs(settings or {}) do
        game.settings[name] = value
    end
    local world = start(role, game)
    play(world, 2 * MINUTE)
    return world, game.players[1], game
end

local function messagesOf(game, what)
    local found = {}
    for _, message in ipairs(game.itemMessages) do
        if message.what == what then
            found[#found + 1] = message.item
        end
    end
    return found
end

-- The battery -----------------------------------------------------------------------------------------------------------------

test("a new watch is full, and its battery lasts a week on the wrist", function()
    local watch = Items.watch("Left")
    local world = wearing("server", watch)
    near(patientOf(world).state.watch.charge, 1, "what the wearer sees", 0.01)
    local before = chargeOf(watch)
    play(world, 60 * MINUTE)
    near((before - chargeOf(watch)) * 24 * 7, 1, "hours of charge in an hour", 0.02)
end)

test("a watch in a bag or without power costs nothing", function()
    local game = newGame({ username = "anna", items = { Items.watch("Left", 0.5) }, onWrist = { RIGHT_WRIST = Items.watch("Right", -1) } })
    local world = start("server", game)
    play(world, 30 * MINUTE)
    check.equal(chargeOf(game.players[1].facts.items[1]), 0.5, "the one in the bag")
    check.equal(chargeOf(game.players[1].facts.onWrist.RIGHT_WRIST), -1, "the one without a battery")
    check.equal(#game.itemMessages, 0, "messages")
end)

test("the clients hear of every percent, not of every minute", function()
    local world, _, game = wearing("server", Items.watch("Left", 0.5))
    play(world, 200 * MINUTE)
    local count = #messagesOf(game, "modData")
    check.isTrue(count >= 1 and count <= 3, "messages in three hours: " .. count)
end)

test("when the battery runs out, the alarm is off and the panel knows it", function()
    local watch = Items.watch("Left", 0.00001)
    watch.facts.rings = true
    local world = wearing("server", watch)
    play(world, 3 * MINUTE)
    check.equal(chargeOf(watch), 0, "the charge")
    check.equal(watch.facts.rings, false, "the alarm")
    check.equal(watch.facts.alarmSent, true, "the clients know it")
    check.equal(patientOf(world).state.watch.charge, 0, "what the wearer sees")
    watch.facts.alarmSent = nil
    play(world, 3 * MINUTE)
    check.equal(watch.facts.alarmSent, nil, "told once")
end)

test("the panel gets the charge in percent, and whether a watch is needed at all", function()
    for _, case in ipairs({ { Items.watch("Left", 0.5), 50 }, { Items.watch("Left", -1), 0 }, {} }) do
        for _, isNeeded in ipairs({ true, false }) do
            local world = wearing("single", case[1], { MedicalWatchRequired = isNeeded })
            play(world, 2)
            local shown = world:require("EHR2/Client/Mirror").of(0).watch
            check.equal(shown.percent, case[2], "percent")
            check.equal(shown.isNeeded, isNeeded, "needed")
        end
    end
end)

test("of two watches the one that works is read", function()
    for _, charges in ipairs({ { 0.2, 0.9, 0.9 }, { 0.9, 0.2, 0.9 }, { -1, 0.2, 0.2 }, { 0.2, -1, 0.2 }, { 0.3 , 0, 0.3 } }) do
        local game = newGame({ username = "anna", onWrist = { LEFT_WRIST = Items.watch("Left", charges[1]),
            RIGHT_WRIST = Items.watch("Right", charges[2]) } })
        local world = start("server", game)
        play(world, 2 * MINUTE)
        near(patientOf(world).state.watch.charge, charges[3], "the charge", 0.01)
    end
    local other = Items.watch("Left", nil, "Base.WristWatch_Left_DigitalRed")
    local world = wearing("server", other)
    check.equal(patientOf(world).state.watch.charge, nil, "a usual watch")
    check.equal(chargeOf(other), nil, "a usual watch has no battery")
end)

-- Changing it -----------------------------------------------------------------------------------------------------------------

-- Both sides of the action: the player's computer starts it, the owner of the state finishes it.
local function actionOf(role, watch, items)
    local world, player, game = wearing(role, watch)
    for i, item in ipairs(items or {}) do
        player.facts.items[i] = item
    end
    game.itemMessages = {}
    return world, player, game, world.env.EHR2ChangeWatchBattery
end

test("a battery moves into the watch with its charge, once, on a server and in single player", function()
    for _, role in ipairs({ "server", "single" }) do
        local watch, battery = Items.watch("Left", -1), Items.battery(0.6)
        local _, player, game, Action = actionOf(role, watch, { battery })
        local action = Action:new(player, watch, battery)
        check.isTrue(action:isValid(), "it can start")
        check.equal(#player.facts.items, 1, "the battery is still there before the end")
        check.equal(chargeOf(watch), -1, "and the watch empty")
        check.equal(action:complete(), true, "done")
        near(chargeOf(watch), 0.6, role .. ": the charge", 0.004)
        check.equal(#player.facts.items, 0, role .. ": the battery")
        check.equal(messagesOf(game, "removed")[1], battery, "the clients know it is gone")
        check.equal(messagesOf(game, "modData")[1], watch, "the clients know the charge")
        check.isTrue(not action:isValid(), "the same battery a second time")
    end
end)

test("taken out, the battery comes back with what is left of it, even when that is nothing", function()
    for _, charge in ipairs({ 0.6, 1, 0 }) do
        local watch = Items.watch("Left", charge)
        watch.facts.rings = true
        local _, player, game, Action = actionOf("server", watch)
        local left = chargeOf(watch)
        check.equal(Action:new(player, watch):complete(), true, "done")
        check.equal(#player.facts.items, 1, "a battery")
        near(player.facts.items[1]:getCurrentUsesFloat(), left, "its charge", 0.005)
        check.equal(messagesOf(game, "added")[1], player.facts.items[1], "the clients get it")
        check.equal(chargeOf(watch), -1, "the watch")
        check.isTrue(watch.facts.rings == false, "the alarm")
    end
end)

test("a watch without a battery of ours gives none away", function()
    local usual, battery = Items.watch("Left", nil, "Base.WristWatch_Left_DigitalRed"), Items.battery(0.5)
    local _, player, game, Action = actionOf("server", usual, { battery })
    for _, item in ipairs({ false, battery }) do
        check.equal(Action:new(player, usual, item or nil):complete(), false, "done")
    end
    check.equal(#player.facts.items .. " " .. #game.itemMessages, "1 0", "batteries and messages")
end)

test("nothing is lost when a battery cannot go in", function()
    local full, empty, other = Items.watch("Left", 0.3), Items.battery(0), Items.battery(0.5, "Base.LightBulb")
    for _, case in ipairs({ { full, Items.battery(0.9), "one is in there" }, { Items.watch("Left", -1), empty, "it is empty" },
        { Items.watch("Left", -1), other, "it is none" } }) do
        local watch, battery, why = case[1], case[2], case[3]
        local _, player, game, Action = actionOf("server", watch, { battery })
        local before = chargeOf(watch)
        check.equal(Action:new(player, watch, battery):complete(), false, why)
        check.equal(player.facts.items[1], battery, why .. ": the battery stays")
        check.equal(chargeOf(watch), before, why .. ": the watch stays")
        check.equal(#game.itemMessages, 0, why .. ": messages")
    end
    local watch = Items.watch("Left", -1)
    local _, player, _, Action = actionOf("server", watch)
    check.equal(Action:new(player, watch):complete(), false, "there is none to take out")
    check.equal(#player.facts.items, 0, "no battery out of nothing")
end)

test("the action stops when the watch or the battery is gone, and takes some time", function()
    local watch, battery = Items.watch("Right", -1), Items.battery(0.6)
    local _, player, _, Action = actionOf("single", Items.watch("Left"), { watch, battery })
    local action = Action:new(player, watch, battery)
    check.equal(action.maxTime, 30, "the time")
    check.equal(action.stopOnRun, true, "running stops it")
    check.equal(action.stopOnWalk, false, "walking does not")
    check.isTrue(action:isValid(), "both are there")
    player.facts.items = { watch }
    check.isTrue(not action:isValid(), "the battery is gone")
    player.facts.items = { battery }
    check.isTrue(not action:isValid(), "the watch is gone")
    check.equal(action:complete(), false, "gone in the last moment")
    check.equal(player.facts.items[1], battery, "the battery stays")
    player.facts.isInstant = true
    check.equal(Action:new(player, watch, battery).maxTime, 1, "the cheat of the game")
end)

-- The menu --------------------------------------------------------------------------------------------------------------------

local function menuOf(world, ...)
    local menu = Screen.newMenu()
    world:fire("OnFillInventoryObjectContextMenu", 0, menu, { ... })
    return menu
end

test("the menu offers the one change that is possible, with the charge in it", function()
    local world, player, game = wearing("single", Items.watch("Left", 0.495))
    local watch, weak, strong = player.facts.onWrist.LEFT_WRIST, Items.battery(0.2), Items.battery(0.8)
    player.facts.items = { weak, strong, Items.battery(0) }
    local menu = menuOf(world, watch)
    check.equal(#menu.options, 1, "options")
    Screen.choose(menu.options[1])
    check.equal(menu.options[1].text, "IGUI_EHR2_Watch_Remove:50", "the text")
    check.equal(game.screen.queue[1].battery, nil, "take it out")
    watch:getModData().EHR2_Charge = -1
    menu = menuOf(world, watch)
    check.equal(#menu.options, 1, "options without a battery")
    check.equal(menu.options[1].text, "IGUI_EHR2_Watch_Insert:80", "the fullest one")
    Screen.choose(menu.options[1])
    check.equal(game.screen.queue[2].battery, strong, "put it in")
    check.equal(game.screen.queue[2].watch, watch, "into this watch")
    player.facts.items = { Items.battery(0) }
    check.equal(menuOf(world, watch).options[1].notAvailable, true, "no battery with power")
    player.facts.items = { Items.battery(1) }
    check.isTrue(player.facts.items[1]:getCurrentUsesFloat() > 1, "a full one of the game")
    check.equal(menuOf(world, watch).options[1].text, "IGUI_EHR2_Watch_Insert:100", "never more than all")
end)

test("other items, and a watch that lies somewhere else, have no such menu", function()
    local world = wearing("single", Items.watch("Left"))
    check.equal(#menuOf(world, Items.battery(1)).options, 0, "a battery")
    check.equal(#menuOf(world, Items.watch("Left", 0.5)).options, 0, "a watch on the ground")
    check.equal(#menuOf(world, Items.watch("Left", nil, "Base.WristWatch_Left_DigitalRed")).options, 0, "a usual watch")
end)

-- The clock of the game -------------------------------------------------------------------------------------------------------

-- inHands: { inHand = item, inOtherHand = item }
local function isClockShown(onWrist, inHands, others)
    local facts = { username = "anna", onWrist = onWrist }
    for hand, item in pairs(inHands or {}) do
        facts[hand] = item
    end
    local game = newGame(facts, unpack(others or {}))
    local world = start("single", game)
    play(world, 2 * MINUTE)
    world:fire("OnPreUIDraw")
    return game.screen.isClockShown ~= false
end

test("a dead watch shows no time, unless there is another clock", function()
    local usual = Items.watch("Right", nil, "Base.WristWatch_Right_DigitalRed")
    check.isTrue(isClockShown({}), "no watch: the game decides")
    check.isTrue(isClockShown({ LEFT_WRIST = Items.watch("Left", 0.5) }), "a watch that works")
    check.isTrue(not isClockShown({ LEFT_WRIST = Items.watch("Left", 0) }), "a dead one")
    check.isTrue(not isClockShown({ RIGHT_WRIST = Items.watch("Right", -1) }), "one without a battery")
    check.isTrue(isClockShown({ LEFT_WRIST = Items.watch("Left", 0), RIGHT_WRIST = usual }), "a usual one on the other wrist")
    for _, hand in ipairs({ "inHand", "inOtherHand" }) do
        check.isTrue(isClockShown({ LEFT_WRIST = Items.watch("Left", 0) }, { [hand] = Items.alarm() }), "an alarm clock, " .. hand)
    end
    check.isTrue(not isClockShown({ LEFT_WRIST = Items.watch("Left", 0) }, { inHand = Items.battery(1) }), "a battery")
    check.isTrue(isClockShown({ LEFT_WRIST = Items.watch("Left", 0) }, nil,
        { { username = "ben", num = 1, onWrist = { LEFT_WRIST = usual } } }), "a clock of the second player")
end)

test("a watch that works costs the clock nothing", function()
    local game = newGame({ username = "anna", onWrist = { LEFT_WRIST = Items.watch("Left", 0.5) } })
    local world = start("single", game)
    play(world, 2 * MINUTE)
    local before = Stub.calls
    world:fire("OnPreUIDraw")
    check.isTrue(Stub.calls - before <= 1, "calls into the game for one frame: " .. Stub.calls - before)
end)

-- Where it lies ---------------------------------------------------------------------------------------------------------------

-- saved: what the world brings with it once the lists are made; builds: how often the game had to read them again.
local function lootOf(multiplier, saved)
    local world, builds = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } }), 0
    local red = { "Belt", 2, "WristWatch_Left_DigitalRed", 0.1, "Hat", 1 }
    world.game.settings.MedicalWatchLootMultiplier = multiplier
    world.env.IsoWorld = { parseDistributions = function() builds = builds + 1 end }
    world.env.ProceduralDistributions = { list = { Red = { items = red }, Other = { items = { "Belt", 2 } }, Empty = {} } }
    world:fire("OnPreDistributionMerge")
    world.game.settings.MedicalWatchLootMultiplier = saved or multiplier
    world:fire("OnInitGlobalModData", false)
    return red, world.env.ProceduralDistributions.list.Other.items, builds
end

test("it lies where the red digital watch does", function()
    local red, other = lootOf(0.5)
    check.equal(#red, 8, "entries")
    check.equal(red[7], LEFT, "the watch")
    near(red[8], 0.05, "its chance")
    check.equal(#other, 2, "a place without watches")
    check.equal(#lootOf(0), 6, "switched off")
end)

test("a saved world gets the chance of its own settings", function()
    local red, _, builds = lootOf(1, 0.2)
    check.equal(#red .. red[7], "8" .. LEFT, "the watch, once")
    near(red[8], 0.02, "its chance")
    check.equal(builds, 1, "the game reads the lists again")
    red, _, builds = lootOf(1, 0)
    check.equal(table.concat(red, " "), "Belt 2 WristWatch_Left_DigitalRed 0.1 Hat 1", "never")
    check.equal(select(3, lootOf(1, 1)), 0, "the same settings cost nothing")
end)

test("the game still has the red digital watches in its loot", function()
    local lists = host.readGameFile("media/lua/server/Items/ProceduralDistributions.lua")
    check.contains(lists, '"WristWatch_Left_DigitalRed"')
    check.isTrue(not lists:find('"WristWatch_Right_DigitalRed"', 1, true), "and none for the right wrist")
end)

test("the item scripts belong together and have names, a picture and a tooltip with the right number", function()
    local media = World.luaFolder("ExtensiveHealthReworkV2"):gsub("lua/$", "")
    local script = host.read(media .. "scripts/EHR2_Watches.txt")
    for side, other in pairs({ Left = "Right", Right = "Left" }) do
        local body = script:match("item EHRMedicalWatch_" .. side .. "%s*(%b{})")
        check.contains(body, "BodyLocation = base:" .. side:lower() .. "wrist,")
        check.contains(body, "ClothingItemExtra = ExtensiveHealth.EHRMedicalWatch_" .. other .. ",")
        check.contains(body, "ClothingItem = WristWatch_" .. side .. "_DigitalRed,")
        check.contains(body, "Icon = EhrWatch,")
    end
    check.isTrue(host.exists(media .. "textures/Item_EhrWatch.png"), "the picture")
    local folder = media .. "lua/shared/Translate/EN/"
    check.contains(host.read(folder .. "ItemName.json"), '"' .. LEFT .. '"')
    check.contains(host.read(folder .. "ItemName.json"), '"' .. RIGHT .. '"')
    check.contains(host.read(folder .. "Tooltip.json"):match('"Tooltip_EHR2_EHRMedicalWatch": "([^"]+)"'), " 7 ")
end)
