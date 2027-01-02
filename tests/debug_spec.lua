-- The debug menu and window: they work in debug mode, show the true state, and only for those who may see it.

local Clinic = require "support/Clinic"
local Screen = require "support/Screen"

local newGame, start, play, patientOf = Clinic.newGame, Clinic.start, Clinic.play, Clinic.patientOf

local function choose(world, text)
    local menu = Screen.newMenu()
    world:fire("OnFillWorldObjectContextMenu", 0, menu, {}, false)
    return menu:find(text)
end

test("the debug menu works in debug mode and shows the true state", function()
    local world = start("single", newGame({ username = "anna" }))
    play(world, 6)
    check.equal(choose(world, "IGUI_EHR2_Debug"), nil, "without the debug mode")
    world.game.isDebug = true
    local debug = choose(world, "IGUI_EHR2_Debug").menu
    Screen.choose(debug:find("IGUI_EHR2_Debug_condition").menu:find("pneumonia 3"))
    check.isTrue(patientOf(world).state.conditions.pneumonia ~= nil, "pneumonia")
    Screen.choose(debug:find("IGUI_EHR2_Debug_Window"))
    local window = world.game.screen.windows[1]
    window:prerender()
    local text = table.concat(window.columns[1], "\n")
    check.contains(text, "pneumonia")
    check.contains(table.concat(window.columns[2], "\n"), "firstAid = 0")
    Screen.choose(debug:find("IGUI_EHR2_Debug_condition").menu:find("pneumonia 0"))
    check.equal(patientOf(world).state.conditions.pneumonia, nil, "taken away")
end)

test("every value of every debug action works", function()
    local world = start("single", newGame({ username = "anna" }))
    play(world, 6)
    local DebugActions = world:require("EHR2/Core/DebugActions")
    local patient = patientOf(world)
    for _, action in ipairs(DebugActions.all()) do
        for _, value in ipairs(action.values()) do
            check.isTrue(DebugActions.run(patient, action.id, value), action.id .. " " .. value)
            local _, repaired = world.runtime.schema:load(patient.state)
            check.none(repaired, "broken by " .. action.id .. " " .. value)
        end
        check.equal(DebugActions.run(patient, action.id, "rm -rf"), false, "an unknown value")
    end
end)

test("on a server only those with the right may use it", function()
    local game = newGame({ username = "anna" })
    local world = start("server", game)
    play(world, 5)
    local function ask()
        world:fire("OnClientCommand", "EHR2", "debug.run", game.players[1], { id = "condition", value = "pneumonia 4" })
        world:fire("OnClientCommand", "EHR2", "debug.show", game.players[1], {})
    end
    game.sent = {}
    ask()
    check.equal(patientOf(world).state.conditions.pneumonia, nil, "a usual player")
    check.equal(#Clinic.told(world, "debug"), 0, "the true state was told")
    game.players[1].facts.may = "UseHealthCheat"
    ask()
    check.isTrue(patientOf(world).state.conditions.pneumonia ~= nil, "an admin")
    check.equal(game.sent[#game.sent].command, "debug", "the true state")
end)
