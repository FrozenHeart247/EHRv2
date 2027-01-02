-- The health panel: opening it, the mouse, treating a wound, the tabs of the game.

local Scenes = require "support/Scenes"
local Stub = require "support/Stub"

local function keyOf(scene, name)
    local window = setmetatable({ playerNum = 0 }, { __index = scene.world.env.ISCharacterInfoWindow })
    window:toggleView(scene.world.env.xpSystemText[name or "health"])
end

local function heartOf(scene)
    local env = scene.world.env
    local info = setmetatable({ playerNum = 0 }, { __index = env.ISCharacterInfoWindow })
    env.ISEquippedItem.onOptionMouseDown({ infopanel = info }, { internal = "HEALTH" }, 0, 0)
end

local function press(scene, line)
    local op = scene.ui:find(line)
    check.isTrue(op ~= nil, "nothing says " .. line)
    scene.ui:click(op.x + 2, op.y + 2)
    scene.ui:frame()
end

-- The areas of the drawing by what they do.
local function areaOf(window, click, value)
    for _, target in ipairs({ window.sheet, unpack(window.sheet.regions) }) do
        for _, area in ipairs(target.areas) do
            if (area.click == click or area.right == click) and (value == nil or area.value == value) then
                return area
            end
        end
    end
    return nil
end

local function pressArea(scene, window, click, value)
    local area = areaOf(window, click, value)
    check.isTrue(area ~= nil, "no place to click: " .. click .. " " .. tostring(value))
    scene.ui:click(window.x + area.x + 3, window.y + area.y + 3)
    scene.ui:frame()
end

-- Opening -------------------------------------------------------------------------------------------------------------

test("the health key opens and closes the panel, the heart opens the window of the game", function()
    local scene = Scenes.start("well")
    keyOf(scene)
    check.equal(#scene.ui.roots, 1, "windows after the key")
    scene.ui:frame()
    check.isTrue(scene.ui:find("EHR MEDICAL STATUS") ~= nil, "the title")
    check.equal(#scene.ui.vanilla, 0, "the window of the game")
    heartOf(scene)
    check.equal(table.concat(scene.ui.vanilla, " "), "Health", "after the heart")
    check.equal(#scene.ui.roots, 1, "the panel stays")
    keyOf(scene)
    check.equal(#scene.ui.roots, 0, "after the key again")
    keyOf(scene, "skills")
    check.equal(scene.ui.vanilla[2], "Skills", "other keys are not ours")
end)

local function choose(scene, id, value)
    scene.world.env.PZAPI.ModOptions:getOptions("EHR2"):getOption(id):setValue(value)
end

test("the options swap the key and the heart and choose the size of the window", function()
    local scene = Scenes.start("well")
    choose(scene, "PrimaryHealthPanel", false)
    keyOf(scene)
    check.equal(#scene.ui.roots .. table.concat(scene.ui.vanilla), "0Health", "the key")
    heartOf(scene)
    check.equal(#scene.ui.roots, 1, "the heart")
    scene.ui:frame()
    check.isTrue(scene.ui:find("CONDITIONS") == nil, "the small window")
    heartOf(scene)
    choose(scene, "OpenHealthPanelCompact", false)
    heartOf(scene)
    scene.ui:frame()
    check.isTrue(scene.ui:find("CONDITIONS") ~= nil, "the wide window")
end)

test("a player with a controller keeps the window of the game", function()
    local scene = Scenes.start("well")
    scene.world.env.JoypadState.players[1] = {}
    keyOf(scene)
    check.equal(#scene.ui.roots .. table.concat(scene.ui.vanilla), "0Health", "the key")
end)

test("before the first message the panel says that it waits, and fills itself", function()
    local scene = Scenes.start("ill", { isEarly = true })
    scene.panel(true)
    check.isTrue(scene.ui:find("Waiting for the data") ~= nil, "waiting")
    scene.receive(Scenes.state("ill"))
    scene:wait(1.1)
    check.isTrue(scene.ui:find("Pneumonia") ~= nil, "the disease")
end)

test("the panel of a dead character closes, and the next one gets a new one", function()
    local scene = Scenes.start("well")
    keyOf(scene)
    scene.facts.isDead = true
    scene:wait(1.1)
    check.equal(#scene.ui.roots, 0, "windows after the death")
    keyOf(scene)
    check.equal(#scene.ui.roots, 0, "the dead have no panel")
    scene.game.players[1] = scene.game:newPlayer({ username = "anna", health = 41 })
    keyOf(scene)
    scene.ui:frame()
    check.isTrue(scene.ui:find("41%") ~= nil, "the health of the next one")
end)

test("on a divided screen only the first player's window is kept in the file", function()
    local scene = Scenes.start("well")
    local layout, names = scene.world.env.ISLayoutManager, {}
    layout.RegisterWindow = function(name) names[#names + 1] = name end
    scene.game.players[2] = scene.game:newPlayer({ username = "ben", num = 1 })
    for num = 0, 1 do
        scene.world:require("EHR2/Client/Panel/Window").create(num)
    end
    check.equal(table.concat(names, " "), "ehr2healthpanel")
end)

-- What it shows -------------------------------------------------------------------------------------------------------

-- Every text in a part of the view, those inside of other texts left out.
local function textsIn(view, found)
    if type(view[1]) == "string" and view[1]:find("^IGUI_") then
        found[#found + 1] = view
        return found
    end
    for _, value in pairs(view) do
        if type(value) == "table" then
            textsIn(value, found)
        end
    end
    return found
end

test("everything the view says can be read in the wide window", function()
    for _, name in ipairs(Scenes.NAMES) do
        local scene = Scenes.start(name, { screen = { 2560, 1440 } })
        local window, Text = scene.panel(true), scene.world:require("EHR2/Client/Panel/Text")
        window.wantedHeight, window.wideWidth = 1440, 1800
        window:fit()
        scene.ui:frame()
        local function checkAll(view)
            -- A long text stands in several lines, one after the other. The severity is in capitals.
            local all = table.concat(scene.ui:texts(), " "):lower()
            for _, text in ipairs(textsIn(view, {})) do
                check.isTrue(all:find(Text.of(text):lower(), 1, true) ~= nil, name .. ": " .. Text.of(text))
            end
        end
        local view = window.view
        checkAll({ view.blood, view.healing, view.body, view.conditions, view.medications, view.effects })
        check.equal(scene.ui:find("Watch: ") ~= nil, view.blood.charge ~= nil, name .. ": the charge of the watch")
        for _, course in ipairs(view.medications) do
            check.isTrue(scene.ui:find(scene.world.env.getItemNameFromFullType(course.item)) ~= nil, course.item)
        end
        pressArea(scene, window, "tab", "immunity")
        checkAll({ view.immunity })
    end
end)

test("a window on a screen that became smaller comes back onto it", function()
    local scene = Scenes.start("ill", { screen = { 2560, 1440 } })
    keyOf(scene)
    local window = scene.ui.roots[1]:getTable()
    window:setX(1500)
    window:setY(600)
    scene.ui.screen = { 1280, 720 }
    scene.world:fire("OnResolutionChange", 2560, 1440, 1280, 720)
    check.isTrue(window.x + window.width <= 1280 and window.y + window.height <= 720 and window.x >= 0 and window.y >= 0,
        table.concat({ window.x, window.y, window.width, window.height }, " "))
end)

test("the window opens on the player's own part of a divided screen", function()
    local scene = Scenes.start("well")
    scene.world.env.getPlayerScreenLeft = function(num) return num * 960 end
    scene.world.env.getPlayerScreenTop = function(num) return num * 200 end
    scene.game.players[2] = scene.game:newPlayer({ username = "ben", num = 1 })
    local create = scene.world:require("EHR2/Client/Panel/Window").create
    local first, second = create(0), create(1)
    check.equal(second.x - first.x .. " " .. second.y - first.y, "960 200", "the second player")
end)

-- What it costs -------------------------------------------------------------------------------------------------------

test("closed it does nothing, open it asks the game once a second", function()
    local scene = Scenes.start("worst")
    local Injuries, reads = scene.world:require("EHR2/Game/Injuries"), 0
    local read = Injuries.read
    Injuries.read = function(player)
        reads = reads + 1
        return read(player)
    end
    local window = scene.panel(true)
    scene:wait(5)
    check.isTrue(reads >= 5 and reads <= 6, "times it looked at the body in five seconds: " .. reads)
    local sheet, before = window.sheet, Stub.calls
    scene:wait(0.1)
    check.equal(window.sheet, sheet, "a frame without news repeats the same drawing")
    check.isTrue(Stub.calls - before < 800, "calls into the game for one frame: " .. Stub.calls - before)
    window:close()
    reads, before = 0, Stub.calls
    scene:wait(5)
    check.equal(reads .. " " .. Stub.calls - before, "0 0", "closed")
end)

-- The mouse -----------------------------------------------------------------------------------------------------------

test("buttons: wide and small, close", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local small = window.width
    pressArea(scene, window, "size")
    check.isTrue(window.width > 2 * small, "wide")
    pressArea(scene, window, "tab", "immunity")
    check.isTrue(scene.ui:find("WHAT WEAKENS IT") ~= nil, "the immunity")
    pressArea(scene, window, "size")
    check.equal(window.width, small, "small again")
    check.isTrue(scene.ui:find("OVERVIEW") ~= nil, "with the main tab")
    pressArea(scene, window, "close")
    check.equal(#scene.ui.roots, 0, "closed")
end)

test("a click counts only where it began, and also when the panel was drawn anew in between", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local close, size = areaOf(window, "close"), areaOf(window, "size")
    scene.ui:press(window.x + close.x + 3, window.y + close.y + 3)
    scene.ui:letGo(window.x + size.x + 3, window.y + size.y + 3)
    check.equal(#scene.ui.roots .. tostring(window.isWide), "1false", "let go over another button")
    scene.ui:press(window.x + size.x + 3, window.y + size.y + 3)
    scene:wait(2)
    scene.ui:letGo(window.x + size.x + 3, window.y + size.y + 3)
    check.equal(window.isWide, true, "pressed for two seconds")
end)

test("the title drags the window, and nothing else does", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local x, y, ui = window.x, window.y, scene.ui
    ui:move(x + 100, y + 10)
    ui:press(x + 100, y + 10)
    ui:move(x + 400, y + 110)
    ui:letGo(x + 400, y + 110)
    ui:move(x, y)
    check.equal(window.x - x .. " " .. window.y - y, "300 100", "moved")
    x, y = window.x, window.y
    ui:move(x + 300, y + 400)
    ui:press(x + 300, y + 400)
    ui:move(x + 350, y + 450)
    ui:letGo(x + 350, y + 450)
    check.equal(window.x .. " " .. window.y, x .. " " .. y, "by its middle")
end)

test("the corner resizes the window, which stays on the screen and large enough", function()
    local scene = Scenes.start("ill", { screen = { 1400, 900 } })
    local window, ui = scene.panel(true), scene.ui
    local function pull(toX, toY)
        local x, y = window.x + window.width - 4, window.y + window.height - 4
        ui:move(x, y)
        ui:press(x, y)
        ui:move(toX, toY)
        ui:letGo(toX, toY)
        ui:frame()
    end
    local x, y = window.x, window.y
    pull(5000, 5000)
    check.equal(window.x .. " " .. window.y, x .. " " .. y, "its place")
    check.equal(x + window.width .. " " .. y + window.height, "1400 900", "pulled out of the screen")
    pull(x, y)
    check.isTrue(window.width > 700 and window.height > 550, "pulled to nothing: " .. window.width .. "x" .. window.height)
    check.isTrue(window.height < 720, "the least height: " .. window.height)
end)

test("a window that grows or comes from a larger screen stays on the screen", function()
    local scene = Scenes.start("ill", { screen = { 1280, 800 } })
    local window = scene.panel(false)
    window:setX(1280 - window.width)
    window:setY(800 - 100)
    window:setWide(true)
    check.isTrue(window.x >= 0 and window.x + window.width <= 1280, "x " .. window.x .. ", wide " .. window.width)
    check.isTrue(window.y >= 0 and window.y + window.height <= 800, "y " .. window.y .. ", high " .. window.height)
end)

test("while it is dragged the window keeps the mouse, and then lets it go", function()
    local scene = Scenes.start("ill")
    local window, ui = scene.panel(false), scene.ui
    ui:press(window.x + 100, window.y + 10)
    check.isTrue(ui.captured ~= nil, "dragged")
    ui:letGo(window.x + 100, window.y + 10)
    check.equal(ui.captured, nil, "let go")
    ui:press(window.x + 100, window.y + 300)
    check.equal(ui.captured, nil, "pressed in the middle")
    ui:press(window.x + 100, window.y + 10)
    window:close()
    check.equal(ui.captured, nil, "closed while it is dragged")
end)

test("a click brings the window in front of others", function()
    local scene = Scenes.start("well")
    local window = scene.panel(true)
    local other = scene.world.env.ISPanel:new(1500, 900, 50, 50)
    other:initialise()
    other:addToUIManager()
    check.equal(#scene.ui.roots, 2, "windows")
    scene.ui:click(window.x + 300, window.y + 10)
    check.equal(scene.ui.roots[2]:getTable(), window, "the last one is drawn over the others")
end)

test("a button lights up under the mouse", function()
    local scene = Scenes.start("well")
    local window = scene.panel(true)
    local before = #scene.ui.drawn
    local area = areaOf(window, "size")
    scene.ui:move(window.x + 300, window.y + 10)
    scene.ui:frame()
    check.equal(#scene.ui.drawn, before, "beside it")
    scene.world:require("EHR2/Client/Panel/Chrome").drawTip = function() end
    scene.ui:move(window.x + area.x + 3, window.y + area.y + 3)
    scene.ui:frame()
    check.isTrue(#scene.ui.drawn > before, "on it")
end)

test("the wheel scrolls the list under the mouse and goes no further", function()
    local scene = Scenes.start("worst")
    local window, ui = scene.panel(true), scene.ui
    local first = ui:find("Left Hand")
    local y, second = first.y, ui:find("Right Hand").y
    check.equal(ui:wheel(first.x, y, 1), true, "taken")
    ui:frame()
    check.isTrue(ui:find("Right Hand").y < second, "scrolled")
    for _ = 1, 200 do
        ui:wheel(first.x, y, 1)
    end
    ui:frame()
    check.isTrue(ui:find("Right Foot") ~= nil, "the last part")
    for _ = 1, 200 do
        ui:wheel(first.x, y, -1)
    end
    ui:frame()
    check.equal(ui:find("Left Hand").y, y, "back at the top")
    check.equal(ui:wheel(window.x + 100, window.y + 10, 1), true, "over the title: not the zoom of the world")
end)

test("a list with more than fits has a scroll bar that shows where it is", function()
    local function barOf(scene, window)
        local region = window.sheet.regions[1]
        for _, op in ipairs(scene.ui.drawn) do
            if op.kind == "rect" and op.a == 1 and op.x == window.x + region.x + region.w - op.w and op.w == 5 then
                return op
            end
        end
        return nil
    end
    local scene = Scenes.start("well")
    check.equal(barOf(scene, scene.panel(true)), nil, "everything fits")
    scene = Scenes.start("worst")
    local window = scene.panel(true)
    local y = barOf(scene, window).y
    scene.ui:wheel(window.x + window.sheet.regions[1].x + 5, window.y + window.sheet.regions[1].y + 5, 200)
    scene.ui:frame()
    local bar, region = barOf(scene, window), window.sheet.regions[1]
    check.isTrue(bar.y > y, "moved down")
    check.equal(bar.y + bar.h, window.y + region.y + region.h, "at the end")
end)

-- None between two rows.
local function lightOf(ui)
    for _, op in ipairs(ui.drawn) do
        if op.kind == "rect" and op.r == 1 and op.g == 1 and op.a == 0.1 then
            return op
        end
    end
    return nil
end

test("the light on a row ends where its list ends", function()
    local scene = Scenes.start("worst")
    local window, ui = scene.panel(true), scene.ui
    local region = window.sheet.regions[1]
    local top, bottom, cut = window.y + region.y, window.y + region.y + region.h, 0
    for steps = 0, 12 do
        for _, y in ipairs({ top + 2, bottom - 2 }) do
            ui:move(window.x + region.x + 5, y)
            ui:frame()
            local light = lightOf(ui)
            if light then
                check.isTrue(light.y >= top and light.y + light.h <= bottom and light.h > 0,
                    table.concat({ steps, y, light.y, light.h, top, bottom }, " "))
                cut = cut + ((light.y == top or light.y + light.h == bottom) and 1 or 0)
            end
        end
        ui:wheel(window.x + region.x + 5, top + 5, 1)
    end
    check.isTrue(cut > 10, "rows that reach over an end: " .. cut)
end)

test("a list that became shorter does not stay scrolled away", function()
    local scene = Scenes.start("worst")
    scene.panel(true)
    local medicine = scene.ui:find("MEDICINE")
    for _ = 1, 50 do
        scene.ui:wheel(medicine.x, medicine.y, 1)
    end
    scene.receive(Scenes.state("well"))
    scene:wait(1.1)
    check.isTrue(scene.ui:find("Nothing bothers you") ~= nil, "the heading and what is under it")
end)

test("the places of the window are kept by the game's own file", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(true)
    window:setX(333)
    window:setY(44)
    window.wideWidth, window.wantedHeight = 1100, 800
    scene.world.env.ISLayoutManager.OnPostSave()
    local saved = scene.ui.layout
    check.contains(table.concat(saved, "\n"), "ehr2healthpanel")
    local next = Scenes.start("ill")
    next.ui.layout = saved
    window = next.panel(true)
    check.equal(window.x .. " " .. window.y .. " " .. window.width .. " " .. window.height, "333 44 1100 800", "the next game")
    window.wantedHeight = 720
    window:fit()
    window:setY(340)
    next.world.env.ISLayoutManager.OnPostSave()
    saved = next.ui.layout
    next = Scenes.start("ill")
    next.ui.layout = saved
    window = next.panel(true)
    check.equal(window.y .. " " .. window.height, "340 720", "a low window far down")
end)

-- Treating ------------------------------------------------------------------------------------------------------------

local function menusOf(scene)
    local names = {}
    for i, menu in ipairs(scene.ui.menus) do
        names[i] = menu.part == scene.game.players[1]:getBodyDamage():getBodyPart(scene.world.env.BodyPartType.ForeArm_L)
            and "ForeArm_L" or "another"
    end
    return table.concat(names, " ")
end

-- A point of the scheme over a part, in the order of the stand's pictures.
local function onScheme(window, number)
    return window.x + window.scheme.x + 25, window.y + window.scheme.y + (number - 1) * 16 + 5
end

test("a right click on a part, in the list or on the body, opens the game's menu of this part", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local line = scene.ui:find("Left Forearm")
    scene.ui:rightClick(line.x, line.y)
    check.equal(menusOf(scene), "ForeArm_L", "in the list")
    check.equal(scene.ui.menus[1].x .. " " .. scene.ui.menus[1].y, line.x .. " " .. line.y, "where the mouse is")
    check.equal(scene.ui.menus[1].patient, scene.game.players[1], "of whom")
    scene.ui:rightClick(onScheme(window, 3))
    check.equal(menusOf(scene), "ForeArm_L ForeArm_L", "on the body")
    scene.ui:rightClick(onScheme(window, 2))
    check.equal(menusOf(scene), "ForeArm_L ForeArm_L another", "on another part")
    scene.ui.isPaused = true
    scene.ui:rightClick(line.x, line.y)
    check.equal(#scene.ui.menus, 3, "in a paused game")
    scene.game.isDebug = true
    scene.ui:rightClick(line.x, line.y)
    check.equal(#scene.ui.menus, 4, "the debug mode treats in a paused game, as the game does")
end)

test("the menu of a part in the scheme opens where the mouse is", function()
    local scene = Scenes.start("ill")
    local x, y = onScheme(scene.panel(true), 3)
    scene.ui:rightClick(x, y)
    check.equal(scene.ui.menus[1].x .. " " .. scene.ui.menus[1].y, x .. " " .. y)
end)

test("on the body every part has the colour of its worst injury", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local values = {}
    for _, bp in ipairs(window.scheme.bps) do
        values[bp.part] = bp.value
    end
    for _, part in ipairs(window.view.body.parts) do
        check.equal(values[part.part], part.value, part.part)
        check.isTrue(part.value > 0, part.part .. " is hurt")
    end
    check.equal(values.Head, 0, "a healthy one")
end)

-- The lines of the small window.
local function overviewOf(known)
    local scene = Scenes.start("well")
    scene.receive(known)
    scene.panel(false)
    return scene.ui
end

test("the small window names late doses only, and counts what it has no room for", function()
    local known = Scenes.state("well")
    known.meds = { { item = "ExtensiveHealth.CoughSyrup", streak = 1, nextIn = 30, isWorking = true },
        { item = "ExtensiveHealth.ColdFluTablets", streak = 1, nextIn = -30, isWorking = true } }
    local ui = overviewOf(known)
    check.equal(ui:find(ui:translate("ExtensiveHealth.CoughSyrup") .. ":"), nil, "a dose that is not due")
    check.isTrue(ui:find(ui:translate("ExtensiveHealth.ColdFluTablets") .. ":") ~= nil, "a late one")
    for i = 1, 30 do
        known.meds[i] = { item = "ExtensiveHealth.ColdFluTablets", streak = 1, nextIn = -i, isWorking = true }
    end
    ui = overviewOf(known)
    local shown = 0
    for _, line in ipairs(ui:texts()) do
        shown = shown + (line:find(ui:translate("ExtensiveHealth.ColdFluTablets") .. ":", 1, true) and 1 or 0)
    end
    check.isTrue(shown > 1 and ui:find(ui:translate("IGUI_EHR2_Panel_More", 30 - shown)) ~= nil, "and the rest: " .. shown)
end)

test("a bandage is dropped on the part under the mouse, whatever part is chosen", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local parts = scene.game.players[1]:getBodyDamage()
    local types = scene.world.env.BodyPartType
    scene.ui:click(onScheme(window, 1))
    scene.ui:frame()
    local bandage = { "a bandage" }
    scene.world.env.ISMouseDrag.dragging = bandage
    scene.ui:letGo(onScheme(window, 3))
    check.equal(scene.ui.drops[1].part, parts:getBodyPart(types.ForeArm_L), "on the body")
    check.equal(scene.ui.drops[1].items, bandage, "what")
    local line = scene.ui:find("Right Hand")
    scene.ui:letGo(line.x, line.y)
    check.equal(scene.ui.drops[2].part, parts:getBodyPart(types.Hand_R), "in the list")
    scene.ui.isPaused = true
    scene.ui:letGo(line.x, line.y)
    check.equal(#scene.ui.drops, 2, "in a paused game")
end)

test("the list and the body choose the same part, and a second click lets it go", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    press(scene, "Right Shin")
    check.equal(window.selected, "LowerLeg_R", "by the list")
    check.equal(window.scheme.selectedBp.part, "LowerLeg_R", "on the body")
    press(scene, "Right Shin")
    check.equal(tostring(window.selected) .. tostring(window.scheme.selectedBp), "nilfalse", "let go")
    scene.ui:move(onScheme(window, 9))
    scene.ui:frame()
    check.isTrue(scene.ui:find("Head: nothing wrong") ~= nil, "pointing at a healthy part")
    scene.ui:move(window.x + 5, window.y + 5)
    scene.ui:frame()
    check.equal(window.selected, nil, "the mouse is gone")
end)

test("a click beside the body lets go of a part, and pointing works on", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(false)
    local function beside()
        return window.x + window.scheme.x + 110, window.y + window.scheme.y + 5
    end
    local function pointAt(number)
        scene.ui:move(onScheme(window, number))
        scene.ui:frame()
        return window.selected
    end
    scene.ui:click(onScheme(window, 3))
    check.equal(pointAt(9), "ForeArm_L", "a chosen part stays")
    for _ = 1, 2 do
        scene.ui:move(beside())
        scene.ui:click(beside())
        check.equal(window.selected, nil, "let go")
        check.equal(pointAt(9), "Head", "pointing at another")
    end
end)

test("a watch stands where the bag of blood was when the amount cannot be seen", function()
    local scene = Scenes.start("ill")
    scene.panel(true)
    local function bags()
        local count = 0
        for _, op in ipairs(scene.ui.drawn) do
            count = count + (op.kind == "picture" and op.path:find("BloodBag", 1, true) and 1 or 0)
        end
        return count
    end
    check.equal(bags(), 1, "with a watch")
    local known = Scenes.state("ill")
    known.watch.percent = nil
    scene.receive(known)
    scene:wait(1.1)
    check.isTrue(scene.ui:find("A medical watch is needed") ~= nil, "what is missing")
    check.equal(bags(), 0, "without one")
    check.equal(scene.ui:find("?"), nil, "nothing else is unknown here")
    pressArea(scene, scene.ui.roots[1]:getTable(), "tab", "immunity")
    check.isTrue(scene.ui:find("?") ~= nil, "the share of the blood in the immunity")
end)

test("examining oneself starts from the panel, when there is something to examine", function()
    local scene = Scenes.start("ill")
    scene.panel(false)
    press(scene, "Examine yourself")
    check.equal(#scene.game.screen.queue, 1, "the action")
    scene.ui.isPaused = true
    press(scene, "Examine yourself")
    check.equal(#scene.game.screen.queue, 1, "in a paused game")
    scene = Scenes.start("well")
    scene.panel(false)
    check.equal(scene.ui:find("Examine yourself"), nil, "without an illness")
    local known = Scenes.state("ill")
    known.conditions[1].level = "fading"
    scene.receive(known)
    scene:wait(1.1)
    check.equal(scene.ui:find("Examine yourself"), nil, "of an illness that is not felt any more")
end)

-- Tabs ----------------------------------------------------------------------------------------------------------------

test("the tabs of the game open inside the panel and leave the game's own ones alone", function()
    local scene = Scenes.start("ill")
    local env, window = scene.world.env, scene.panel(true)
    env.ISHealthPanel.instance, env.ISCharacterInfo.instance = "own health", "own skills"
    local seen = {}
    for _, id in ipairs({ "info", "skills", "health", "protection", "temperature" }) do
        pressArea(scene, window, "tab", id)
        local shown = {}
        for _, child in ipairs(window.childrenInOrder) do
            if child:getIsVisible() then
                shown[#shown + 1] = child
            end
        end
        check.equal(#shown, 1, "elements in the tab " .. id)
        local view = shown[1]
        check.equal(seen[view], nil, "its own element")
        seen[view] = true
        check.isTrue(view.x + view.width < window.width and view.y + view.height < window.height, id .. " is too large")
        check.isTrue(view.width > 900 and view.height > 500, id .. " is too small")
    end
    check.equal(env.ISHealthPanel.instance .. env.ISCharacterInfo.instance, "own healthown skills", "the game's own")
    local count = #window.childrenInOrder
    pressArea(scene, window, "tab", "info")
    check.equal(#window.childrenInOrder, count, "opened twice, made once")
    pressArea(scene, window, "tab", "monitor")
    check.equal(window.scheme:getIsVisible(), true, "the body is back")
end)

test("nothing of these tabs is drawn outside of their place", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(true)
    for _, id in ipairs({ "skills", "temperature" }) do
        pressArea(scene, window, "tab", id)
        local view = window.childrenInOrder[#window.childrenInOrder]
        local clips = 0
        for _, op in ipairs(scene.ui.drawn) do
            if op.clip and op.clip.x == window.x + view.x and op.clip.y == window.y + view.y then
                clips = clips + 1
                check.equal(op.clip.w .. " " .. op.clip.h, view.width .. " " .. view.height, id .. ": the place")
            end
        end
        check.isTrue(clips > 0, id .. " is cut to its place")
    end
end)

test("the list of injuries in the health tab ends above the last line, whatever the height", function()
    local scene = Scenes.start("worst")
    local window = scene.panel(true)
    pressArea(scene, window, "tab", "health")
    local view = window.childrenInOrder[#window.childrenInOrder]
    for _, height in ipairs({ window.wantedHeight, 600 }) do
        window.wantedHeight = height
        window:fit()
        scene.ui:frame()
        local list = view.listbox
        check.isTrue(list.y + list.height <= view.height - 35 and list.height > 200, height .. ": " .. list.height)
        check.equal(list.vscroll.height, list.height, height .. ": its scroll bar")
    end
end)

test("the temperature tab is made anew for another width, once the corner is let go", function()
    local scene = Scenes.start("ill")
    local window, ui = scene.panel(true), scene.ui
    pressArea(scene, window, "tab", "temperature")
    local count, view = #window.childrenInOrder, window.gameTabs.temperature
    local x, y = window.x + window.width - 4, window.y + window.height - 4
    ui:move(x, y)
    ui:press(x, y)
    ui:move(x - 60, y)
    ui:frame()
    check.equal(window.gameTabs.temperature, view, "while it is pulled")
    ui:letGo(x - 60, y)
    ui:frame()
    check.isTrue(window.gameTabs.temperature ~= view, "a new one")
    check.equal(window.gameTabs.temperature.width, window.width - 16, "as wide as the window")
    check.equal(#window.childrenInOrder, count, "instead of the old one")
    view = window.gameTabs.temperature
    window:setWide(true)
    ui:frame()
    check.equal(window.gameTabs.temperature, view, "the same width")
end)

test("in a low window the temperature tab is scrolled to its last button", function()
    local scene = Scenes.start("ill")
    local window, ui = scene.panel(true), scene.ui
    pressArea(scene, window, "tab", "temperature")
    local frame, needed = window.gameTabs.temperature, scene.world.env.ISClothingInsPanel.NEEDED
    local function wheel(steps)
        ui:wheel(window.x + 200, window.y + 300, steps)
        ui:frame()
        return frame.view.y
    end
    check.equal(frame.view.height, needed, "as high as it wants to be")
    check.isTrue(frame.height > needed, "the usual window is high enough")
    check.equal(wheel(3), 0, "nothing to scroll")
    window.wantedHeight = 0
    window:fit()
    ui:frame()
    check.isTrue(frame.height < needed, "the lowest window")
    check.equal(wheel(-3), 0, "starts at the top")
    check.isTrue(wheel(1) < 0, "moved up")
    check.equal(wheel(20), frame.height - needed, "the end")
    local bar = ui.drawn[#ui.drawn]
    check.equal(bar.y + bar.h, window.y + frame.y + frame.height, "its scroll bar")
    check.equal(wheel(-1) > frame.height - needed, true, "turns back at once")
    wheel(20)
    window.wantedHeight = 780
    window:fit()
    ui:frame()
    check.equal(frame.view.y, 0, "a higher window shows all of it")
end)

test("a tab that is opened again is up to date", function()
    local scene = Scenes.start("ill", { firstAid = 2 })
    local window = scene.panel(true)
    for _, id in ipairs({ "info", "health" }) do
        pressArea(scene, window, "tab", id)
        local view = window.childrenInOrder[#window.childrenInOrder]
        check.equal(view.refreshNeeded, true, id .. ": the picture")
        check.equal(view.doctorLevel, 2, id .. ": first aid")
        view.refreshNeeded = false
        pressArea(scene, window, "tab", "monitor")
        scene.facts.firstAid = 6
        pressArea(scene, window, "tab", id)
        check.equal(view.refreshNeeded, true, id .. ": the picture, again")
        check.equal(view.doctorLevel, 6, id .. ": first aid has grown")
        scene.facts.firstAid = 2
    end
end)

test("the picture of the character follows the clothes, and reading opens the game's window", function()
    local scene = Scenes.start("ill")
    keyOf(scene)
    scene.world:fire("OnClothingUpdated", scene.game.players[1])
    local window = scene.ui.roots[1]:getTable()
    window:setWide(true)
    scene.ui:frame()
    pressArea(scene, window, "tab", "info")
    local info = window.childrenInOrder[#window.childrenInOrder]
    info.refreshNeeded = false
    scene.world:fire("OnClothingUpdated", scene.game:newPlayer({ username = "ben" }))
    check.equal(info.refreshNeeded, false, "somebody else")
    scene.world:fire("OnClothingUpdated", scene.game.players[1])
    check.equal(info.refreshNeeded, true, "this player")
    info.literatureButton.onclick(info.literatureButton.target)
    check.equal(scene.ui.literature, 0, "the list of books")
end)

test("without the immunity in the settings there is no such tab", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(true)
    pressArea(scene, window, "tab", "immunity")
    local known = Scenes.state("ill")
    known.immunity = { score = 50, isOff = true }
    scene.receive(known)
    scene:wait(1.1)
    check.equal(window.tab, "monitor", "the tab that was open")
    check.equal(areaOf(window, "tab", "immunity"), nil, "its button")
end)

test("the tip of a button is drawn over everything and only under the mouse", function()
    local scene = Scenes.start("ill")
    local window = scene.panel(true)
    local area = areaOf(window, "tab", "immunity")
    check.equal(scene.ui:find("Immune system"), nil, "without the mouse")
    scene.ui:move(window.x + area.x + 5, window.y + area.y + 5)
    scene.ui:frame()
    check.equal(scene.ui.drawn[#scene.ui.drawn].line, "Immune system", "the last thing drawn")
    for _, place in ipairs({ "monitor", "immunity", "temperature" }) do
        area = areaOf(window, "tab", place)
        scene.ui:move(window.x + area.x + 5, window.y + area.y + 5)
        scene.ui:frame()
        local tip = scene.ui.drawn[#scene.ui.drawn]
        check.isTrue(tip.x > window.x and tip.x + tip.w < window.x + window.width, place .. ": inside the window")
        check.isTrue(tip.x + tip.w > window.x + area.x and tip.x < window.x + area.x + area.w, place .. ": at its button")
    end
    local middle = window.x + areaOf(window, "tab", "immunity").x + areaOf(window, "tab", "immunity").w / 2
    scene.ui:move(middle, window.y + area.y + 5)
    scene.ui:frame()
    local tip = scene.ui.drawn[#scene.ui.drawn]
    check.isTrue(math.abs(tip.x + tip.w / 2 - middle) <= 1, "under the middle of its button")
end)

test("a tip wider than its button stays inside the window", function()
    for _, fontSize in ipairs({ "1x", "4x" }) do
        local scene = Scenes.start("ill", { language = "RU", fontSize = fontSize })
        local window = scene.panel(false)
        for _, case in ipairs({ { "close" }, { "size" }, { "tab", "monitor", true }, { "tab", "temperature", true } }) do
            window:setWide(case[3] == true)
            scene.ui:frame()
            local area = areaOf(window, case[1], case[2])
            scene.ui:move(window.x + area.x + 5, window.y + area.y + 5)
            scene.ui:frame()
            local tip, where = scene.ui.drawn[#scene.ui.drawn], fontSize .. " " .. (case[2] or case[1])
            check.equal(tip.line, area.tip, where)
            check.isTrue(tip.x >= window.x + 2 and tip.x + tip.w <= window.x + window.width - 2, where .. ": inside")
        end
    end
end)
