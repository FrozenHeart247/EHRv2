-- Probe 7: what stage 2 of the mod does to a real body. Pills through the game's own action, a cold and a fever that
-- come and go, healing, fainting, the exam.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local Body = require "EhrProbe/Body"
local State = require "EhrProbe/State"
local Runtime = require "EHR2/Server/Runtime"
local Engine = require "EHR2/Domain/Conditions/Engine"
local Players = require "EHR2/Game/Players"

local TABLETS = "ExtensiveHealth.ColdFluTablets"

local function patientOf(player)
    return Runtime.patient(Players.key(player))
end

local function stat(player, name)
    return player:getStats():get(CharacterStat[name])
end

-- A healthy, fed and warm character without anything of ours.
local function reset(player)
    local state = State.living(player)
    state.conditions, state.meds, state.blood.ml, state.immunity.score = {}, {}, 5000, 70
    player:getBodyDamage():RestoreToFullHealth()
    for _, name in ipairs({ "HUNGER", "THIRST", "FATIGUE", "STRESS", "PANIC", "WETNESS" }) do
        player:getStats():set(CharacterStat[name], 0)
    end
    Script.seconds(6)
end

local function there(player)
    Script.seconds(1.5)
    return Link.ask(player, "health") or {}
end

-- Pills ---------------------------------------------------------------------------------------------------------------------

local function pills(player)
    local inventory = player:getInventory()
    local item = inventory:AddItem(TABLETS)
    if isServer() then
        sendAddItemToContainer(inventory, item)
    end
    Script.seconds(1.5)
    local before = item:getCurrentUses()
    Link.ask(player, "pill", { type = TABLETS })
    Script.seconds(7)
    local course = State.living(player).meds[TABLETS]
    Out.check("p7.pill", course ~= nil and course.streak == 1 and #course.doses == 1 and before - item:getCurrentUses() == 1,
        "doses counted %s, uses %s -> %s", tostring(course and #course.doses), tostring(before),
        tostring(item:getCurrentUses()))
end

-- A cold --------------------------------------------------------------------------------------------------------------------

local function cold(player)
    reset(player)
    local state = State.living(player)
    Engine.catch(patientOf(player), "common_cold").at = 0.55
    Script.seconds(8)
    Link.ask(player, "sign")
    state.conditions.common_cold.sign = 0
    Script.seconds(5)
    local sign = tostring(Link.ask(player, "sign"))
    local seen = there(player)
    Out.check("p7.cold", math.abs(player:getBodyDamage():getColdStrength() - 65) < 1 and seen.cold == 3
        and seen.sick == 0, "strength %.1f, on the player's side: cold moodle %s, sick moodle %s, sickness %.3f",
        player:getBodyDamage():getColdStrength(), tostring(seen.cold), tostring(seen.sick), seen.sickness or -1)
    Out.check("p7.sneeze", sign:find("Sneeze", 1, true) ~= nil and player:getBodyDamage():getTimeToSneezeOrCough() < 0,
        "the animation on the player's side: %s; the game's own timer: %s", sign,
        tostring(player:getBodyDamage():getTimeToSneezeOrCough()))

    -- Looking at oneself.
    Link.ask(player, "examine")
    Script.seconds(16)
    local exam = state.conditions.common_cold and state.conditions.common_cold.exam
    local known = there(player)
    Out.check("p7.exam", exam ~= nil and known.diagnosis == exam.diagnosis, "here %s, %s; on the player's side %s",
        tostring(exam and exam.diagnosis), tostring(exam and exam.certainty), tostring(known.diagnosis))

    state.conditions.common_cold.at, state.conditions.common_cold.isTurning = 0.00001, true
    Script.seconds(10)
    seen = there(player)
    Out.check("p7.cold_gone", state.conditions.common_cold == nil and not player:getBodyDamage():isHasACold()
        and stat(player, "SICKNESS") < 0.001 and seen.cold == 0 and (seen.sickness or 1) < 0.001,
        "ill here %s, moodle there %s, sickness %.4f and %.4f", tostring(player:getBodyDamage():isHasACold()),
        tostring(seen.cold), stat(player, "SICKNESS"), seen.sickness or -1)
end

-- Pneumonia -----------------------------------------------------------------------------------------------------------------

local function pneumonia(player)
    reset(player)
    Body.weather(22)
    Script.seconds(10)
    local state, before = State.living(player), Body.core(player)
    Engine.catch(patientOf(player), "pneumonia").at = 0.6
    Script.seconds(40)
    local seen, core = there(player), Body.core(player)
    Out.info("p7.tired", "a server without sleep: %s, tiredness %.3f, endurance %.3f",
        tostring(patientOf(player).seen.isNeverTired), stat(player, "FATIGUE"), stat(player, "ENDURANCE"))
    Out.check("p7.fever", math.abs(core - 39) < 0.25 and math.abs((seen.core or 0) - core) < 0.3,
        "%.2f -> %.2f in 40 s, on the player's side %.2f", before, core, seen.core or -1)
    Out.check("p7.sick", seen.sick == 2 and math.abs((seen.sickness or 0) - 0.55) < 0.01,
        "sick moodle %s, sickness %.3f", tostring(seen.sick), seen.sickness or -1)
    state.conditions.pneumonia.at = 0.9
    Script.seconds(12)
    local health = player:getBodyDamage():getOverallBodyHealth()
    Script.seconds(10)
    local later = player:getBodyDamage():getOverallBodyHealth()
    seen = there(player)
    Out.check("p7.ceiling", health < 24 and later < 24 and later > 15 and math.abs((seen.health or 0) - later) < 3,
        "health %.1f, ten seconds later %.1f, on the player's side %.1f", health, later, seen.health or -1)
    state.conditions.pneumonia.at = 0.00001
    state.meds["ExtensiveHealth.PrescriptionAntibiotics"] = { streak = 3, age = 1, portion = 0, doses = {} }
    Script.seconds(40)
    seen = there(player)
    Out.check("p7.pneumonia_gone", state.conditions.pneumonia == nil and stat(player, "SICKNESS") < 0.001
        and Body.core(player) < 37.6 and seen.sick == 0, "sickness %.4f, core %.2f, moodle there %s",
        stat(player, "SICKNESS"), Body.core(player), tostring(seen.sick))
end

-- Healing ---------------------------------------------------------------------------------------------------------------------

local function healedIn(player, seconds)
    local body = player:getBodyDamage()
    local before = body:getOverallBodyHealth()
    Script.seconds(seconds)
    return body:getOverallBodyHealth() - before
end

local function healing(player)
    reset(player)
    player:getBodyDamage():ReduceGeneralHealth(40)
    player:getStats():set(CharacterStat.HUNGER, 0.4)
    Script.seconds(6)
    local hungry = healedIn(player, 30)
    player:getStats():set(CharacterStat.HUNGER, 0)
    Script.seconds(6)
    local fed = healedIn(player, 30)
    Out.check("p7.healing", math.abs(hungry) < 0.01 and fed > 0.02, "in 30 s: hungry %.4f, fed %.4f", hungry, fed)
end

-- A faint ---------------------------------------------------------------------------------------------------------------------

local function faint(player)
    reset(player)
    local patient = patientOf(player)
    patient.state.blood.ml = 2200
    -- The dice of this one player show what makes it happen at once.
    local random = patient.random
    local function lowest()
        return 0
    end
    patient.random = lowest
    local function isAsleep()
        return player:isAsleep()
    end
    local hasFallen, from = Script.waitFor(isAsleep, 30), getGameTime():getWorldAgeHours()
    patient.random = random
    local began = getTimestampMs()
    Script.seconds(3)
    local seen = there(player)
    local function isAwake()
        return not player:isAsleep()
    end
    local hasWoken = Script.waitFor(isAwake, 120)
    Out.check("p7.faint", hasFallen and hasWoken and seen.isAsleep ~= nil, "fell %s, there asleep %s, woke up %s after "
        .. "%.1f real seconds and %.2f game hours", tostring(hasFallen), tostring(seen.isAsleep), tostring(hasWoken),
        (getTimestampMs() - began) / 1000, getGameTime():getWorldAgeHours() - from)
    Script.seconds(3)
    seen = there(player)
    Out.check("p7.faint_over", seen.isAsleep == false and seen.speed == 1, "there asleep %s, game speed %s",
        tostring(seen.isAsleep), tostring(seen.speed))
end

local function probe(player)
    pills(player)
    cold(player)
    pneumonia(player)
    healing(player)
    faint(player)
    reset(player)
end

return probe
