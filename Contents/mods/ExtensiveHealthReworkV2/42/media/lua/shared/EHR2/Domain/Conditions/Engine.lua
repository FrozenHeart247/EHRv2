-- The course of every disease. A case is a place on a way from 0 to 1, and the stages are stretches of that way. An
-- untreated disease moves forward, medicine pushes it back, and at 0 the character is healthy. So a light stage needs
-- few doses, a heavy one turns into a light one during the course, and a course given up too early lets it grow again.
--
--   Engine.declare(schema)               adds the section "conditions"
--   Engine.step(p, minutes)              after Medication.step and Immunity.step
--   Engine.catch(p, id)                  -> the new case, or nil when the character cannot catch it now
--   Engine.stageAt(def, at)              -> number of the stage, how much of it has passed (0 to 1)
--   Engine.isHidden(def, case)
--
-- A deadly disease kills at the end of its way. The last quarter of the last stage cannot be cured any more, medicine
-- only slows it there. A light disease is turned around by the body itself, by a strong immunity earlier, by a weak one
-- at the very end, where it can also bring on another disease. Medicine turns it at once, as soon as it cures at all.
--
-- state.conditions[id] = {
--     at          the place on the way
--     hours       how long the whole way takes without treatment
--     n           number of the case, the only thing the client gets to tell cases apart
--     isTurning   the body is getting over it
--     spared      a light one: how much sooner it turns, because medicine has held it back
--     trend       how the last step moved it: "worse", "same" or "better"
--     told        number of the stage the character spoke of last, nil when nothing was felt yet
--     isWarned    the character has said how bad it is
--     isOver      it is over, but the character sleeps and does not know yet
--     sign        what is left until the next cough, see Symptoms
--     exam        what the character thinks it is, see Knowledge/Diagnosis
-- }

local DebugActions = require "EHR2/Core/DebugActions"
local Numbers = require "EHR2/Core/Numbers"
local Registry = require "EHR2/Domain/Conditions/Registry"
local Symptoms = require "EHR2/Domain/Conditions/Symptoms"
local Immunity = require "EHR2/Domain/Immunity/Immunity"
local Diagnosis = require "EHR2/Domain/Knowledge/Diagnosis"
local Medication = require "EHR2/Domain/Medication/Medication"

local Engine = {}

-- Shares of the last stage: from here medicine only slows a deadly disease, and here the character notices it.
Engine.TOO_LATE, Engine.WARNING = 0.75, 0.55
-- Only who got this much better is warned again.
local RELIEVED = 0.1
-- What medicine still does then.
local SLOWED = 0.5
local BEFORE_LINE = 0.001
-- Smaller steps than this are none.
local STILL = 1e-9

-- How bad the end of the way feels. Every character can tell that, whatever they think it is.
local WORST = { deadly = 1, light = 0.5 }
local TRENDS = { worse = true, same = true, better = true }

-- Where a light disease turns around: at an immunity of 35 at the end, at 70 long before.
local TURNS = { { 35, 1 }, { 70, 0.6 }, { 100, 0.4 } }
-- The way back is faster than the way there.
local RECOVERY = 1.5
-- What the first dose holds back, the body need not fight either: the turn comes sooner by this share of it. Without
-- this a single pill would only make a cold longer.
local SPARED = 2 / 3
-- How much of the chance in def.follows counts at this immunity.
local FOLLOWS = { { 0, 1.4 }, { 35, 1 }, { 70, 0 } }

local LINES = { FELT = "IGUI_EHR2_Say_Felt", WORSE = "IGUI_EHR2_Say_Worse", BETTER = "IGUI_EHR2_Say_Better",
    LAST = "IGUI_EHR2_Say_Last", HEALTHY = "IGUI_EHR2_Say_Healthy" }

local function fresh()
    return {}
end

local function isNumberOrNil(value)
    return value == nil or type(value) == "number"
end

local function isCase(case)
    return type(case) == "table" and Numbers.isWithin(case.at, 0, 1) and Numbers.isWithin(case.hours, 1, math.huge)
        and Numbers.isWithin(case.n, 1, math.huge) and isNumberOrNil(case.sign) and isNumberOrNil(case.spared)
        and isNumberOrNil(case.told) and (case.trend == nil or TRENDS[case.trend]) and Diagnosis.isValid(case.exam)
end

local function isValid(conditions)
    for _, case in pairs(conditions) do
        if not isCase(case) then
            return false
        end
    end
    return true
end

function Engine.stageAt(def, at)
    local start = 0
    for number, stage in ipairs(def.stages) do
        if at < start + stage.share or number == #def.stages then
            return number, Numbers.clamp((at - start) / stage.share, 0, 1)
        end
        start = start + stage.share
    end
end

function Engine.isHidden(def, case)
    return def.stages[Engine.stageAt(def, case.at)].hidden == true
end

-- How far it is: 1, 2, 3... in the order of the felt stages, or "fading" when nothing is felt any more but the course is
-- not finished. The last stage of a deadly disease is "last".
local function levelOf(def, number)
    if def.stages[number].hidden then
        return "fading"
    end
    return def.kind == "deadly" and number == #def.stages and "last" or number - 1
end

-- What the client may know: what the character feels and what they think it is. Never the name of the disease.
local function viewOf(def, case)
    local number = Engine.stageAt(def, case.at)
    local isHidden = def.stages[number].hidden == true
    if isHidden and not case.told then
        return nil
    end
    return {
        n = case.n,
        symptoms = isHidden and {} or Symptoms.names(def.stages[number], case),
        diagnosis = case.exam and case.exam.diagnosis,
        certainty = case.exam and case.exam.certainty,
        level = levelOf(def, number),
        severity = math.ceil(case.at * WORST[def.kind] * 10) / 10,
        trend = case.trend or "same",
    }
end

-- The order of the list must not tell more than the list itself.
local function isEarlier(a, b)
    return a.n < b.n
end

local function view(conditions)
    local list = {}
    for _, def in ipairs(Registry.all()) do
        local case = conditions[def.id]
        local shown = case and viewOf(def, case)
        if shown then
            list[#list + 1] = shown
        end
    end
    table.sort(list, isEarlier)
    return list
end

function Engine.declare(schema)
    schema:section("conditions", { fresh = fresh, isValid = isValid, view = view })
end

local function isEnabled(p, def)
    return p.settings.DiseaseEnabled and p.settings[def.setting]
end

local function nextNumber(conditions)
    local last = 0
    for _, case in pairs(conditions) do
        last = math.max(last, case.n)
    end
    return last + 1
end

function Engine.catch(p, id)
    local def, conditions = Registry.get(id), p.state.conditions
    if conditions[id] or not isEnabled(p, def) then
        return nil
    end
    for _, other in ipairs(def.notWith) do
        if conditions[other] then
            return nil
        end
    end
    local hours = def.hours[1] + (def.hours[2] - def.hours[1]) * p.random()
    conditions[id] = { at = 0, hours = hours, n = nextNumber(conditions) }
    return conditions[id]
end

-- The moment when a light disease turns: a weak body can catch something worse instead.
local function mayFollow(p, id)
    local weakness = Numbers.at(FOLLOWS, Immunity.score(p))
    for _, def in ipairs(Registry.all()) do
        local chance = def.follows[id]
        if chance and p.random() < chance * weakness * Immunity.sickliness(p) then
            Engine.catch(p, def.id)
        end
    end
end

-- The immunity decides when the body turns a light disease and how fast it gets over it, not how fast it grows.
local function moveLight(p, def, case, grown, treatment)
    if treatment.back > 0 then
        case.isTurning = true
    end
    if case.isTurning then
        case.at = case.at - grown * RECOVERY / Immunity.pace(p) - treatment.back
        return
    end
    case.spared = (case.spared or 0) + grown * treatment.hold * SPARED
    case.at = math.min(1, case.at + grown * (1 - treatment.hold))
    if case.at >= Numbers.at(TURNS, Immunity.score(p)) - case.spared then
        case.isTurning = true
        mayFollow(p, def.id)
    end
end

local function moveDeadly(def, case, grown, treatment)
    local number, passed = Engine.stageAt(def, case.at)
    if number == #def.stages and passed >= Engine.TOO_LATE then
        local isTreated = treatment.back > 0 or treatment.hold > 0
        case.at = case.at + grown * (isTreated and SLOWED or 1)
        return
    end
    case.at = case.at + grown * (1 - treatment.hold) - treatment.back
    if treatment.hold > 0 then
        -- The first dose does not stop the disease yet, but whoever took it in time is not carried over the line.
        local line = 1 - def.stages[#def.stages].share * (1 - Engine.TOO_LATE)
        case.at = math.min(case.at, line - BEFORE_LINE)
    end
end

local function move(p, def, case, minutes)
    local speed, before = p.settings.DiseaseSpeed * minutes / 60, case.at
    local treatment = Medication.treatment(p, def)
    treatment.back = treatment.back * speed
    if def.kind == "deadly" then
        moveDeadly(def, case, speed * Immunity.pace(p) / case.hours, treatment)
    else
        moveLight(p, def, case, speed / case.hours, treatment)
    end
    case.at = math.min(1, case.at)
    case.trend = math.abs(case.at - before) < STILL and "same" or case.at > before and "worse" or "better"
end

-- Good news waits while another disease is felt: a cold that passes is no reason to rest when it left pneumonia behind.
local function isOtherFelt(p, def, mustGrow)
    for _, other in ipairs(Registry.all()) do
        local case = p.state.conditions[other.id]
        if other ~= def and case and case.told and not (mustGrow and case.isTurning) then
            return true
        end
    end
    return false
end

-- The news since the character spoke of it last, or nil.
local function newsOf(p, def, case, number)
    if not case.told then
        return not def.stages[number].hidden and LINES.FELT or nil
    elseif number > case.told then
        return LINES.WORSE
    elseif number < case.told and not isOtherFelt(p, def, true) then
        return LINES.BETTER
    end
    return nil
end

local function speak(p, def, case, number, passed)
    local isLast = def.kind == "deadly" and number == #def.stages
    local mustWarn = isLast and passed >= Engine.WARNING and not case.isWarned
    if p.seen.isAsleep then
        -- A sleeper hears the news in the morning, but this cannot wait that long.
        if mustWarn then
            p.body:wake()
        end
        return
    end
    local news = newsOf(p, def, case, number)
    if news then
        p.body:say(news)
    end
    if case.told or news then
        case.told = number
    end
    case.isWarned = isLast and passed >= Engine.WARNING - RELIEVED and (case.isWarned or mustWarn) or nil
    if mustWarn then
        p.body:say(LINES.LAST)
    end
end

-- Whoever gets well in the sleep hears it in the morning. Until then the disease stands still, or it would grow again
-- when the medicine of the evening stops working.
local function finish(p, def, case)
    if case.told and p.seen.isAsleep then
        case.at, case.isOver = 0, true
        return
    end
    p.state.conditions[def.id] = nil
    if case.told and not isOtherFelt(p, def) then
        p.body:say(LINES.HEALTHY)
    end
end

local function advance(p, def, case, minutes)
    if not case.isOver then
        move(p, def, case, minutes)
    end
    if case.at <= 0 then
        finish(p, def, case)
        return
    end
    local number, passed = Engine.stageAt(def, case.at)
    speak(p, def, case, number, passed)
    Symptoms.apply(p, def, case, def.stages[number], minutes)
    if def.kind == "deadly" then
        p.body:healthAtMost(Numbers.at(def.health, case.at), { by = def.id })
        if case.at >= 1 then
            p.body:kill(def.id)
        end
    end
end

-- A god is not healed, the disease waits. A disease that was switched off is gone at once.
function Engine.step(p, minutes)
    if p.seen.isProtected then
        return
    end
    for _, def in ipairs(Registry.all()) do
        local case = p.state.conditions[def.id]
        if case and not isEnabled(p, def) then
            p.state.conditions[def.id] = nil
        elseif case then
            advance(p, def, case, minutes)
        end
    end
end

-- Values of the debug action: "common_cold 2" puts the character into the middle of that stage, 0 ends the disease.
local function debugValues()
    local values = {}
    for _, def in ipairs(Registry.all()) do
        for number = 0, #def.stages do
            values[#values + 1] = def.id .. " " .. number
        end
    end
    return values
end

local function debugRun(p, value)
    local id, number = string.match(value, "^(%S+) (%d+)$")
    local def, conditions = Registry.get(id), p.state.conditions
    number = tonumber(number)
    if number == 0 then
        conditions[id] = nil
        return
    end
    local case = conditions[id] or { hours = (def.hours[1] + def.hours[2]) / 2, n = nextNumber(conditions) }
    local start = 0
    for i = 1, number - 1 do
        start = start + def.stages[i].share
    end
    case.at, case.isTurning, case.spared, case.isOver = start + def.stages[number].share / 2, nil, nil, nil
    conditions[id] = case
end

DebugActions.add({ id = "condition", values = debugValues, run = debugRun })

return Engine
