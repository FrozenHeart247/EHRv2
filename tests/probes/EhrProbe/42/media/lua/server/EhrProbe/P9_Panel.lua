-- Probe 9: the health panel and the medical watch of stage 3, used the way a player does. Takes a picture of every tab.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local State = require "EhrProbe/State"
local Runtime = require "EHR2/Server/Runtime"
local Engine = require "EHR2/Domain/Conditions/Engine"
local Players = require "EHR2/Game/Players"
local Watch = require "EHR2/Game/Watch"

local WATCH = "ExtensiveHealth.EHRMedicalWatch_Left"
local BANDAGE = "Base.Bandage"

local function ask(player, command, args)
    return Link.ask(player, command, args) or {}
end

local function give(player, type)
    local inventory = player:getInventory()
    local item = inventory:AddItem(type)
    if isServer() then
        sendAddItemToContainer(inventory, item)
    end
end

-- Somebody with enough to see: a cut, a loss of blood, a cold, a drug.
local function prepare(player)
    local state, patient = State.living(player), Runtime.patient(Players.key(player))
    state.conditions, state.meds = {}, {}
    player:getBodyDamage():RestoreToFullHealth()
    state.blood.ml = 4000
    state.meds["ExtensiveHealth.ColdFluTablets"] = { streak = 2, age = 1, portion = 0, doses = {} }
    Engine.catch(patient, "common_cold").at = 0.55
    player:getBodyDamage():getBodyPart(BodyPartType.Hand_L):setCut(true)
    give(player, WATCH)
    Script.seconds(2)
end

-- Opening and the tabs ------------------------------------------------------------------------------------------------

-- A window is in the game's list from the next frame on.
local function press(player, command)
    ask(player, command)
    Script.seconds(1)
    return ask(player, "panel")
end

local function opening(player)
    local before = ask(player, "panel")
    if before.isGameOpen then
        -- The game shows it to those who play for the first time.
        before = press(player, "closeGame")
    end
    local key = press(player, "healthKey")
    Out.check("p9.key", not before.isOpen and not before.isGameOpen and key.isOpen and not key.isGameOpen
        and not key.isWide, "after the health key: our panel %s, the game's window %s, wide %s", tostring(key.isOpen),
        tostring(key.isGameOpen), tostring(key.isWide))
    Script.seconds(1)
    ask(player, "picture", { name = "panel_small" })
    Script.seconds(1)
    local heart = press(player, "heart")
    Out.check("p9.heart", heart.isOpen and heart.isGameOpen, "after the heart: our panel %s, the game's window %s",
        tostring(heart.isOpen), tostring(heart.isGameOpen))
    local again = press(player, "heart")
    Out.check("p9.heart_again", again.isOpen and not again.isGameOpen, "once more: our panel %s, the game's window %s",
        tostring(again.isOpen), tostring(again.isGameOpen))
    return before.errors or 0
end

local function tabs(player, errors)
    ask(player, "click", { click = "size" })
    Script.seconds(2)
    ask(player, "picture", { name = "panel_monitor" })
    Script.seconds(1)
    for _, tab in ipairs({ "immunity", "info", "skills", "health", "protection", "temperature", "monitor" }) do
        local isFound = ask(player, "click", { click = "tab", value = tab }).isFound
        Script.seconds(2)
        ask(player, "picture", { name = "panel_" .. tab })
        Script.seconds(1)
        local seen = ask(player, "panel")
        Out.check("p9.tab_" .. tab, isFound and seen.tab == tab and seen.isTabShown and seen.errors == errors,
            "found %s, now on %s, it is there %s, errors %s -> %s", tostring(isFound), tostring(seen.tab),
            tostring(seen.isTabShown), tostring(errors), tostring(seen.errors))
    end
end

-- What it says --------------------------------------------------------------------------------------------------------

local function contents(player)
    local seen = ask(player, "panel")
    Out.check("p9.no_watch", seen.percent == nil and seen.charge == nil, "without a watch: blood %s",
        tostring(seen.percent))
    ask(player, "wear", { type = WATCH })
    Script.seconds(8)
    local state = State.living(player)
    seen = ask(player, "panel")
    Out.check("p9.watch", seen.percent ~= nil and math.abs(seen.percent - state.blood.ml / 50) <= 2 and seen.charge == 100,
        "with a watch: blood %s, here %.1f, charge %s", tostring(seen.percent), state.blood.ml / 50, tostring(seen.charge))
    Out.check("p9.lists", seen.cards == 1 and seen.parts == 1 and seen.medications == 1,
        "diseases %s, injured parts %s, drugs %s", tostring(seen.cards), tostring(seen.parts), tostring(seen.medications))
    ask(player, "click", { click = "examine" })
    Script.seconds(18)
    seen = ask(player, "panel")
    Out.check("p9.exam", seen.title ~= nil and seen.title ~= "IGUI_EHR2_Title_unknown", "the card says %s",
        tostring(seen.title))
    ask(player, "picture", { name = "panel_watch" })
    ask(player, "measure")
    Script.seconds(20)
    local cost = ask(player, "measured")
    Out.info("p9.cost", "%s frames, %.3f ms each", tostring(cost.frames), (cost.ms or 0) / math.max(1, cost.frames or 1))
end

-- Treating ------------------------------------------------------------------------------------------------------------

local function isBandaged(player, part)
    local function check()
        return player:getBodyDamage():getBodyPart(BodyPartType[part]):bandaged()
    end
    return Script.waitFor(check, 20)
end

local function checkBandage(player, name, part, isStarted)
    local isDone = isStarted and isBandaged(player, part)
    Script.seconds(3)
    local seen = ask(player, "part", { part = part })
    Out.check(name, isDone and seen.isBandaged and not seen.isBleeding, "started %s, here %s; there %s, bleeding %s, lines %s",
        tostring(isStarted), tostring(isDone), tostring(seen.isBandaged), tostring(seen.isBleeding), tostring(seen.lines))
end

-- A right click on the line of the part, a right click on the body, a bandage dropped on the line.
local function treating(player)
    for _, part in ipairs({ "ForeArm_R", "LowerLeg_L" }) do
        player:getBodyDamage():getBodyPart(BodyPartType[part]):setCut(true)
    end
    for _ = 1, 3 do
        give(player, BANDAGE)
    end
    Script.seconds(3)
    local menu = ask(player, "treatMenu", { part = "Hand_L" })
    Script.seconds(1)
    ask(player, "picture", { name = "panel_menu" })
    Script.seconds(1)
    checkBandage(player, "p9.treat_line", "Hand_L", menu.isOpen and ask(player, "choose", { text = "ContextMenu_Bandage" }))
    menu = ask(player, "treatMenu", { part = "ForeArm_R", isOnBody = true })
    checkBandage(player, "p9.treat_body", "ForeArm_R",
        menu.isOpen and ask(player, "choose", { text = "ContextMenu_Bandage" }))
    local before = ask(player, "panel").loss
    checkBandage(player, "p9.treat_drop", "LowerLeg_L", ask(player, "drop", { part = "LowerLeg_L", type = BANDAGE }))
    -- The blood is counted once a game minute.
    Script.gameMinutes(2)
    Script.seconds(2)
    local after = ask(player, "panel").loss
    Out.check("p9.treat_loss", before ~= nil and after == nil, "the loss of blood on the panel: %s, then %s",
        tostring(before), tostring(after))
    ask(player, "picture", { name = "panel_treated" })
    Script.seconds(1)
end

-- The battery -----------------------------------------------------------------------------------------------------------

local function isNear(a, b)
    return a ~= nil and b ~= nil and math.abs(a - b) < 0.02
end

-- The clock follows the watch at the next step of the mod, up to a game minute later.
local function watchWhen(player, isClockShown)
    local seen = nil
    for _ = 1, 20 do
        Script.seconds(1)
        seen = ask(player, "watch")
        if seen.isClockShown == isClockShown then
            return seen
        end
    end
    return seen
end

local function battery(player)
    local watch, inventory = Watch.worn(player), player:getInventory()
    watch:getModData().EHR2_Charge = 0.5
    syncItemModData(player, watch)
    Script.seconds(1)
    local before = ask(player, "watch")
    local percent = tostring(Watch.percentOf(Watch.chargeOf(watch)))
    local isChosen = ask(player, "watchMenu", { text = "IGUI_EHR2_Watch_Remove", value = percent })
    local out = watchWhen(player, false)
    local here = Watch.batteryOf(player)
    Out.check("p9.battery_out", isChosen and before.isClockShown and out.isWorn and out.charge == nil and out.batteries == 1
        and isNear(out.battery, 0.5) and here ~= nil and isNear(here:getCurrentUsesFloat(), 0.5)
        and not Watch.chargeOf(watch), "there: batteries %s with %s, in the watch %s; here: %s",
        tostring(out.batteries), tostring(out.battery), tostring(out.charge),
        tostring(here and here:getCurrentUsesFloat()))
    Out.check("p9.clock", before.isClockShown and not out.isClockShown, "the clock of the game: %s, without a battery %s",
        tostring(before.isClockShown), tostring(out.isClockShown))
    percent = tostring(Watch.percentOf(here and here:getCurrentUsesFloat() or 0))
    isChosen = ask(player, "watchMenu", { text = "IGUI_EHR2_Watch_Insert", value = percent })
    local back = watchWhen(player, true)
    Out.check("p9.battery_in", isChosen and isNear(back.charge, 0.5) and back.batteries == 0 and isNear(Watch.chargeOf(watch), 0.5)
        and inventory:getCountTypeRecurse(Watch.BATTERY) == 0 and back.isClockShown,
        "there: batteries %s, in the watch %s, clock %s; here: batteries %s, in the watch %s", tostring(back.batteries),
        tostring(back.charge), tostring(back.isClockShown), tostring(inventory:getCountTypeRecurse(Watch.BATTERY)),
        tostring(Watch.chargeOf(watch)))
end

local function probe(player)
    prepare(player)
    local errors = opening(player)
    tabs(player, errors)
    contents(player)
    treating(player)
    battery(player)
    local closed = press(player, "healthKey")
    Out.check("p9.close", not closed.isOpen and closed.errors == errors, "open %s, errors %s -> %s",
        tostring(closed.isOpen), tostring(errors), tostring(closed.errors))
    State.living(player).conditions, State.living(player).meds = {}, {}
    player:getBodyDamage():RestoreToFullHealth()
end

return probe
