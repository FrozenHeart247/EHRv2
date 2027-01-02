-- The way of a disease in numbers: how the immunity, the settings and medicine change it, what the character says about
-- it and what it feels like.

local World = require "support/World"
local Patient = require "support/Patient"

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local patients = Patient.within(world)
local Engine = world:require("EHR2/Domain/Conditions/Engine")
local Medication = world:require("EHR2/Domain/Medication/Medication")

local DAY = 24 * 60
local STRONG, TABLETS = "ExtensiveHealth.PrescriptionAntibiotics", "ExtensiveHealth.ColdFluTablets"
local SYRUP, TEA = "ExtensiveHealth.CoughSyrup", "ExtensiveHealth.CommonColdTea"

local function near(value, expected, what, tolerance)
    check.isTrue(value ~= nil and math.abs(value - expected) < (tolerance or 0.001),
        what .. ": " .. tostring(value) .. " instead of " .. expected)
end

-- A character whose immunity stands at this number, with a disease at this place on its way.
local function sick(id, at, score, settings, seen)
    local p = patients.new(seen, { ImmunityRecoveryRate = 0, ImmunityDeclineRate = 0, PneumoniaEnabled = id == "pneumonia" })
    for name, value in pairs(settings or {}) do
        p.settings[name] = value
    end
    p.state.immunity.score = score or 50
    Engine.catch(p, id).at = at
    return p
end

-- Lives until the disease is gone; item: a drug taken in time, no more than `count` doses.
local function hoursOf(p, id, item, every, count)
    local taken = 0
    while p.state.conditions[id] and not p.killedBy do
        if item and p.minutes >= taken * every * 60 and taken < count then
            Medication.take(p, item, 1)
            taken = taken + 1
        end
        patients.step(p, 5)
    end
    return p.minutes / 60
end

-- The speed ---------------------------------------------------------------------------------------------------------------

test("a weak immunity makes a deadly disease faster, a strong one slower", function()
    local function hours(score)
        local p = patients.new(nil, { ImmunityRecoveryRate = 0, ImmunityDeclineRate = 0 })
        p.state.immunity.score, p.luck = score, 0
        Engine.catch(p, "pneumonia")
        return hoursOf(p, "pneumonia")
    end
    near(hours(0), 96, "at 0", 1)
    near(hours(50), 120, "at 50", 1)
    near(hours(100), 160, "at 100", 1)
end)

test("how many hours a cold takes", function()
    for score, hours in pairs({ [0] = 80, [35] = 75, [50] = 60, [70] = 42, [100] = 26 }) do
        near(hoursOf(sick("common_cold", 0, score), "common_cold"), hours, "at an immunity of " .. score, 1)
    end
end)

test("the better the immunity, the shorter a cold", function()
    local before = math.huge
    for score = 0, 100, 10 do
        local hours = hoursOf(sick("common_cold", 0, score), "common_cold")
        check.isTrue(hours <= before, "at " .. score .. ": " .. hours .. " after " .. before)
        before = hours
    end
end)

test("the speed of the setting counts for the disease and for its treatment", function()
    local function change(speed, item)
        local p = sick("pneumonia", 0.6, 50, { DiseaseSpeed = speed })
        if item then
            Medication.take(p, item, 1)
            p.state.meds[item].streak = 3
        end
        patients.live(p, 60)
        return p.state.conditions.pneumonia.at - 0.6
    end
    near(change(2) / change(1), 2, "the disease", 0.01)
    near(change(2, STRONG) / change(1, STRONG), 2, "the treatment", 0.01)
end)

-- Treatment ------------------------------------------------------------------------------------------------------------------

test("medicine never makes a cold longer, whenever it is taken", function()
    for _, score in ipairs({ 0, 35, 50, 70, 100 }) do
        for at = 0.05, 0.95, 0.15 do
            local left = hoursOf(sick("common_cold", at, score), "common_cold")
            local where = " from " .. at .. " at an immunity of " .. score .. ": "
            for _, count in ipairs({ 1, 2, 9 }) do
                for _, item in ipairs({ TABLETS, TEA }) do
                    local treated = hoursOf(sick("common_cold", at, score), "common_cold", item, 3.5, count)
                    -- A step of this test is 5 minutes.
                    check.isTrue(treated <= left + 0.1, count .. " of " .. item .. where .. treated .. " and " .. left)
                end
            end
            local course = hoursOf(sick("common_cold", at, score), "common_cold", TABLETS, 3.5, 9)
            check.isTrue(course < 0.8 * left or course < 15, "a course" .. where .. course .. " and " .. left)
        end
    end
end)

test("one pill does not cure a cold", function()
    local left = hoursOf(sick("common_cold", 0.21), "common_cold")
    local treated = hoursOf(sick("common_cold", 0.21), "common_cold", TABLETS, 3.5, 1)
    check.isTrue(left - treated > 0.3 and left - treated < 0.7, "hours saved: " .. left - treated)
end)

test("the debug menu forgets what medicine did before", function()
    local p = sick("common_cold", 0.3)
    p.state.conditions.common_cold.spared, p.state.conditions.common_cold.isOver = 0.5, true
    world:require("EHR2/Core/DebugActions").run(p, "condition", "common_cold 2")
    check.equal(p.state.conditions.common_cold.spared, nil, "what was spared")
    check.equal(p.state.conditions.common_cold.isOver, nil, "that it was over")
end)

test("a pill does not stop a cold that is already passing", function()
    local function left(item)
        local p = sick("common_cold", 0.45)
        p.state.conditions.common_cold.isTurning = true
        if item then
            Medication.take(p, item, 1)
        end
        patients.live(p, 60)
        return p.state.conditions.common_cold.at
    end
    near(left(TABLETS), left(), "after an hour", 0.00001)
end)

test("a cold that medicine turns does not become pneumonia", function()
    for _, isTreated in ipairs({ false, true }) do
        local p = sick("common_cold", 0.3, 0, { PneumoniaEnabled = true })
        p.luck = 0
        hoursOf(p, "common_cold", isTreated and TABLETS, 3.5, 9)
        check.equal(p.state.conditions.pneumonia == nil, isTreated, "pneumonia")
    end
end)

test("doses taken late cure less, not more", function()
    local function after(hours)
        local p = sick("pneumonia", 0.6)
        patients.take(p, STRONG, 5, hours * 60)
        return (0.6 - p.state.conditions.pneumonia.at) / 5
    end
    local inTime, late, later = after(8), after(11), after(16)
    check.isTrue(inTime > late and late > later, "by dose: " .. inTime .. ", " .. late .. ", " .. later)
end)

test("the trait makes pneumonia likelier", function()
    for _, isSickly in ipairs({ true, false }) do
        local p = sick("common_cold", 0, 20, { PneumoniaEnabled = true }, { isSickly = isSickly })
        p.luck = 0.5
        patients.live(p, 4 * DAY)
        check.equal(p.state.conditions.pneumonia ~= nil, isSickly, "50 of 100 on the dice")
    end
end)

-- Lines ------------------------------------------------------------------------------------------------------------------------

local function saidBy(p)
    local words = {}
    for i, line in ipairs(p.said) do
        words[i] = line:match("Say_(%w+)")
    end
    return table.concat(words, " ")
end

test("the lines of a cold in order", function()
    local p = sick("common_cold", 0)
    hoursOf(p, "common_cold")
    check.equal(saidBy(p), "Felt Worse Better Better Healthy", "said")
end)

test("a sleeper hears the news in the morning, once", function()
    local p = sick("common_cold", 0, 50, nil, { isAsleep = true })
    patients.live(p, 20 * 60)
    check.equal(saidBy(p), "", "in the sleep")
    p.seen.isAsleep = false
    patients.live(p, 10)
    check.equal(saidBy(p), "Felt", "in the morning")
end)

test("who gets well in the sleep hears it in the morning and stays well", function()
    for id, item in pairs({ common_cold = TABLETS, pneumonia = STRONG }) do
        local p = sick(id, 0.02, 50, nil, { isAsleep = true })
        p.state.conditions[id].told, p.state.conditions[id].isTurning = 1, id == "common_cold"
        -- The last dose stops working during the night.
        Medication.take(p, item, 1)
        p.state.meds[item].streak, p.state.meds[item].age = 3, 60
        patients.live(p, 14 * 60)
        check.equal(saidBy(p), "", id .. ": in the sleep")
        p.seen.isAsleep = false
        patients.live(p, 10 * 60)
        check.equal(saidBy(p), "Healthy", id .. ": in the morning")
        check.equal(p.state.conditions[id], nil, id .. ": the disease")
    end
end)

test("the warning comes again when the disease grows again in its last stage", function()
    local p = sick("pneumonia", 0.905)
    patients.live(p, 300)
    check.equal(saidBy(p), "Felt Last", "the first time")
    p.state.conditions.pneumonia.at = 0.9
    patients.live(p, 300)
    check.equal(saidBy(p), "Felt Last", "hardly any better in between")
    patients.take(p, STRONG, 3, 480)
    check.equal(saidBy(p), "Felt Last", "a little better: " .. p.state.conditions.pneumonia.at)
    while p.state.conditions.pneumonia.at < 0.95 do
        patients.live(p, 10)
    end
    check.equal(saidBy(p), "Felt Last Last", "before it is too late again")
end)

test("the warning wakes a sleeper, and is said then", function()
    local p = sick("pneumonia", 0.88, 50, nil, { isAsleep = true })
    patients.step(p, 1)
    check.isTrue(not p.body.isWaking, "before it is time")
    p.state.conditions.pneumonia.at = 0.92
    patients.step(p, 1)
    check.isTrue(p.body.isWaking, "woken")
    check.equal(saidBy(p), "", "in the sleep")
    p.seen.isAsleep = false
    patients.live(p, 10)
    check.equal(saidBy(p), "Felt Last", "awake")
end)

test("nobody is glad about a cold that passes while pneumonia grows", function()
    local p = sick("pneumonia", 0.3)
    p.state.conditions.pneumonia.told = 2
    p.state.conditions.common_cold = { at = 0.55, hours = 40, n = 2, isTurning = true, told = 3 }
    p.settings.PneumoniaEnabled = true
    hoursOf(p, "common_cold")
    check.equal(p.state.conditions.common_cold, nil, "the cold")
    check.isTrue(not saidBy(p):find("Better") and not saidBy(p):find("Healthy"), "said: " .. saidBy(p))
end)

test("who gets over both diseases is glad about each", function()
    local p = sick("pneumonia", 0.3)
    p.state.conditions.pneumonia.told, p.state.conditions.pneumonia.isTurning = 2, true
    p.state.conditions.common_cold = { at = 0.51, hours = 40, n = 2, isTurning = true, told = 3 }
    patients.live(p, 60)
    check.contains(saidBy(p), "Better")
end)

-- Symptoms ------------------------------------------------------------------------------------------------------------------------

local function oneMinute(id, at, item, isTurning, seen)
    local p = sick(id, at, 50, nil, seen)
    p.state.conditions[id].isTurning = isTurning
    if item then
        Medication.take(p, item, 1)
    end
    patients.step(p, 1)
    return p
end

test("who is getting over a cold feels it half as much", function()
    local full, half = oneMinute("common_cold", 0.55), oneMinute("common_cold", 0.55, nil, true)
    near(full.stats.warmth, 38, "the fever")
    near(half.stats.warmth, 37.5, "half the fever")
    near(half.stats.shares.SICKNESS, full.stats.shares.SICKNESS / 2, "the sickness")
    near(half.body.coldStrength, full.body.coldStrength / 2, "the game's cold")
    near(half.stats.rises.FATIGUE.upTo, full.stats.rises.FATIGUE.upTo / 2, "the tiredness")
end)

test("what pneumonia does, and what tablets ease", function()
    local p = oneMinute("pneumonia", 0.5)
    near(p.stats.ceilings.ENDURANCE, 0.7, "the endurance")
    near(p.stats.rises.FATIGUE.perHour, 0.05, "the tiredness of an hour")
    p = oneMinute("pneumonia", 0.5, TABLETS)
    near(p.stats.warmth, 37 + 2 * 0.65, "the fever")
    near(p.stats.rises.FATIGUE.upTo, 0.35, "the tiredness")
    near(p.body.shares.pain.Torso_Upper, 15, "the pain")
    near(p.stats.ceilings.ENDURANCE, 0.7, "the endurance stays")
end)

test("where nobody gets tired, a disease costs endurance instead", function()
    local p = oneMinute("common_cold", 0.55, nil, nil, { isNeverTired = true })
    check.equal(p.stats.rises.FATIGUE, nil, "the tiredness")
    near(p.stats.ceilings.ENDURANCE, 1 - 0.6 * 0.45, "the endurance")
    p = patients.new({ isNeverTired = true })
    patients.take(p, SYRUP, 2, 1)
    near(p.stats.ceilings.ENDURANCE, 1 - 0.6 * 0.62, "the endurance of a drowsy one")
end)

local function coughsIn(hours, item, isAsleep, every)
    local p, count = sick("pneumonia", 0.5, 50, nil, { isAsleep = isAsleep }), 0
    for minute = 0, hours * 60 - 1 do
        p.state.conditions.pneumonia.at = 0.5
        if item and minute % every == 0 then
            p.state.meds[item] = nil
            Medication.take(p, item, 1)
        end
        p.signs = {}
        patients.step(p, 1)
        count = count + #p.signs
    end
    return count
end

test("how often pneumonia coughs, and that a syrup halves it", function()
    local plain, eased = coughsIn(48), coughsIn(48, SYRUP, false, 240)
    near(plain, 48, "in two days", 5)
    near(eased / plain, 0.5, "with a syrup", 0.06)
    check.equal(coughsIn(48, nil, true), 0, "asleep")
end)

test("a syrup also eases sneezes", function()
    local function sneezes(item)
        local p, count = sick("common_cold", 0.55), 0
        for minute = 0, 48 * 60 - 1 do
            p.state.conditions.common_cold.at = 0.55
            if item and minute % 240 == 0 then
                p.state.meds[item] = nil
                Medication.take(p, item, 1)
            end
            patients.step(p, 1)
            count = count + (p.body.signs[1] == "sneeze" and 1 or 0)
        end
        return count
    end
    near(sneezes(SYRUP) / sneezes(), 0.5, "with a syrup", 0.06)
end)

test("a syrup also helps before the cough that is due next", function()
    local p = sick("pneumonia", 0.5)
    p.state.conditions.pneumonia.sign = 0.5
    Medication.take(p, SYRUP, 1)
    patients.live(p, 31)
    check.equal(#p.signs, 0, "after half an hour")
    patients.live(p, 31)
    check.equal(#p.signs, 1, "after an hour")
end)

-- What the client sees ----------------------------------------------------------------------------------------------------------

test("what the card shows at the beginning, at the end and on the way back", function()
    local p = sick("pneumonia", 0.05)
    check.equal(#patients.view(p).conditions, 0, "nothing is felt yet")
    p.state.conditions.pneumonia.told = 2
    local card = patients.view(p).conditions[1]
    check.equal(card.level .. #card.symptoms, "fading0", "nothing is felt any more")
    check.equal(patients.view(sick("pneumonia", 0.9)).conditions[1].level, "last", "the last stage")
    p = sick("common_cold", 0.4)
    check.equal(patients.view(p).conditions[1].level, 1, "the first felt stage")
end)

test("the card shows how bad it is and where it goes", function()
    for _, case in ipairs({ { "pneumonia", 0.52, 0.6 }, { "pneumonia", 0.9, 0.9 }, { "common_cold", 0.55, 0.3 } }) do
        check.equal(patients.view(sick(case[1], case[2])).conditions[1].severity, case[3], case[1] .. " at " .. case[2])
    end
    local p = sick("common_cold", 0.4)
    check.equal(patients.view(p).conditions[1].trend, "same", "before the first step")
    patients.step(p, 1)
    check.equal(patients.view(p).conditions[1].trend, "worse", "on the way up")
    p.state.conditions.common_cold.isTurning = true
    patients.step(p, 1)
    check.equal(patients.view(p).conditions[1].trend, "better", "on the way back")
    p.settings.DiseaseSpeed = 0
    patients.step(p, 1)
    check.equal(patients.view(p).conditions[1].trend, "same", "standing")
end)
