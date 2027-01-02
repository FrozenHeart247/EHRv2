-- Probe 6: the real mod's blood on a real body: the loss follows the game's own strength of the bleeding, at several
-- frame rates, a bandage, weakness, waking up, and what the player's side hears of it.

-- A multiplayer client loads this folder too.
if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local State = require "EhrProbe/State"
local Runtime = require "EHR2/Server/Runtime"

local FULL = 5000

-- ml in a game minute when a wound takes this much in a real one. It follows the length of the day, as the game's own
-- wounds do.
local function inGameMinute(ml)
    return ml * getGameTime():getMinutesPerDay() / 1440
end

-- Per real minute: what a deep wound and a cut take for each point of strength, and the most a deep wound takes.
local DEEP, CUT, HIGHEST = 110, 10, 770

local function forearm(player)
    return player:getBodyDamage():getBodyPart(BodyPartType.ForeArm_L)
end

-- A deep wound made by the game on a healthy body, bleeding so strongly that it takes the highest loss.
local function wound(player)
    local part = forearm(player)
    player:getBodyDamage():RestoreToFullHealth()
    part:generateDeepWound()
    part:setBleedingTime(10)
end

-- The game minutes the mod has simulated so far.
local simulated = 0

local function countMinutes(_, minutes)
    simulated = simulated + minutes
end

Runtime.onStep("probe.minutes", countMinutes)

local function minute()
    return math.floor(getGameTime():getWorldAgeHours() * 60)
end

-- Waits for the step that follows the change of the game minute.
local function nextMinute()
    local now = minute()
    local function changed()
        return minute() ~= now
    end
    Script.waitFor(changed, 300)
    Script.seconds(1)
end

local function measure(player, blood, name)
    wound(player)
    blood.ml = FULL
    nextMinute()
    local ml, from, steps, ticks, began = blood.ml, minute(), simulated, 0, getTimestampMs()
    local function count()
        ticks = ticks + 1
    end
    local stop = Script.everyTick(count)
    for _ = 1, 4 do
        nextMinute()
    end
    stop()
    local passed = minute() - from
    steps = simulated - steps
    local perMinute, perSecond = (ml - blood.ml) / steps, ticks / (getTimestampMs() - began) * 1000
    Out.check("p6.loss " .. name, math.abs(perMinute - inGameMinute(HIGHEST)) < 0.01
        and math.abs(steps - passed) <= math.max(1, passed * 0.1),
        "%.3f ml in a game minute, %d minutes simulated, %d on the clock, %.0f ticks a second", perMinute, steps, passed,
        perSecond)
end

-- The game makes the wound and decides how strongly it bleeds.
local function follow(player, blood, name, make, ml, lowest, highest)
    local part = forearm(player)
    player:getBodyDamage():RestoreToFullHealth()
    make(part)
    local began = part:getBleedingTime()
    nextMinute()
    local strength = part:getBleedingTime()
    local expected = inGameMinute(ml * strength)
    Out.check("p6.follows " .. name, part:bleeding() and began >= lowest and began <= highest and strength < began
        and math.abs(blood.loss - expected) < expected * 0.02,
        "strength %.3f, %.3f a game minute later: %.3f ml in a game minute, %.3f expected", began, strength, blood.loss,
        expected)
end

local function makeDeep(part)
    part:generateDeepWound()
end

local function makeCut(part)
    part:setCut(true)
end

-- The same calls as in the game's menu, see ISWorldObjectContextMenu.onSleepWalkToComplete.
local function sleep(player, blood)
    wound(player)
    blood.ml = FULL
    player:setForceWakeUpTime((getGameTime():getTimeOfDay() + 8) % 24)
    player:setAsleepTime(0)
    player:setAsleep(true)
    getSleepingEvent():setPlayerFallAsleep(player, 8)
    local from, isAsleep = minute(), player:isAsleep()
    local function isAwake()
        return not player:isAsleep()
    end
    local wokeUp = Script.waitFor(isAwake, 120)
    Out.check("p6.sleep", isAsleep and wokeUp and blood.ml <= 4500 and blood.ml > 3900,
        "asleep %s, woke up %s after %d game minutes with %.0f ml, health %.0f", tostring(isAsleep), tostring(wokeUp),
        minute() - from, blood.ml, player:getBodyDamage():getOverallBodyHealth())
end

local function mirror(player)
    return Link.ask(player, "mirror") or {}
end

local function weaken(player, blood)
    blood.ml, blood.regenDelay = 3000, 1000
    local highest, lowest = 0, 1
    nextMinute()
    local function watch()
        local endurance = player:getStats():get(CharacterStat.ENDURANCE)
        highest, lowest = math.max(highest, endurance), math.min(lowest, endurance)
    end
    local stop = Script.everyTick(watch)
    Script.seconds(20)
    stop()
    local shown = mirror(player)
    Out.check("p6.weakness", blood.stage == "critical" and highest < 0.21, "stage %s, endurance %.3f to %.3f in 20 s",
        blood.stage, lowest, highest)
    Out.check("p6.client", shown.stage == "critical" and shown.ml == 3000 and shown.endurance < 0.25,
        "the player's side knows: %s ml, %s, endurance %.3f", tostring(shown.ml), tostring(shown.stage),
        shown.endurance or -1)
end

-- Real time of the mod's own work for this one player, with a step of the simulation in every beat.
local function cost()
    local hours, count = getGameTime():getWorldAgeHours(), 2000
    local began = getTimestampMs()
    for i = 1, count do
        Runtime.beat(24, 24, hours + i / 60)
        Runtime.run()
    end
    local middle = getTimestampMs()
    for _ = 1, count * 10 do
        Runtime.guard()
    end
    local beat, guard = (middle - began) / count, (getTimestampMs() - middle) / count / 10
    Out.check("p6.cost", beat < 1 and guard < 0.01, "a beat with a step: %.4f ms, the guard: %.5f ms", beat, guard)
end

return function(player)
    local blood = State.living(player).blood
    measure(player, blood, "normal")
    local shown = mirror(player)
    Out.check("p6.mirror", math.abs((shown.loss or 0) - blood.loss) < 1
        and math.abs((shown.ml or 0) - blood.ml) <= 50,
        "the player's side knows: %s ml, loss %s; the owner has %.1f ml", tostring(shown.ml), tostring(shown.loss),
        blood.ml)
    if not isServer() then
        for _, fps in ipairs({ 30, 244 }) do
            getPerformance():setFramerate(fps)
            measure(player, blood, fps .. " fps")
        end
        getPerformance():setFramerate(60)
        -- The fastest speed the player can choose.
        setGameSpeed(4)
        measure(player, blood, "fast forward")
        setGameSpeed(1)
        sleep(player, blood)
    end
    follow(player, blood, "deep wound", makeDeep, DEEP, 1.5, 9.6)
    follow(player, blood, "cut", makeCut, CUT, 1, 9)
    wound(player)
    nextMinute()
    forearm(player):setBandaged(true, 10, false, "Base.Bandage")
    nextMinute()
    local ml = blood.ml
    nextMinute()
    Out.check("p6.bandage", blood.loss == 0 and blood.ml == ml and blood.regenDelay > 100,
        "loss %.1f, blood %.1f -> %.1f, recovery in %.0f minutes", blood.loss, ml, blood.ml, blood.regenDelay)
    weaken(player, blood)
    local texts = Link.ask(player, "settings") or {}
    Out.check("p6.settings", texts.value == 2 and not string.find(texts.label or "%%", "%%", 1, true)
        and not string.find(texts.label, "Sandbox_", 1, true), "value %s, label '%s', tooltip '%s'",
        tostring(texts.value), tostring(texts.label), tostring(texts.tooltip))
    blood.ml, blood.regenDelay = FULL, 0
    player:getBodyDamage():RestoreToFullHealth()
    nextMinute()
    cost()
end
