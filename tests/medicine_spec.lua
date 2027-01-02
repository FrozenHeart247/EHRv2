-- Medicine, immunity, knowledge and diagnosis.

local World = require "support/World"
local Patient = require "support/Patient"

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local patients = Patient.within(world)
local Engine = world:require("EHR2/Domain/Conditions/Engine")
local Registry = world:require("EHR2/Domain/Conditions/Registry")
local Immunity = world:require("EHR2/Domain/Immunity/Immunity")
local Diagnosis = world:require("EHR2/Domain/Knowledge/Diagnosis")
local Drugs = world:require("EHR2/Domain/Medication/Drugs")
local Loads = world:require("EHR2/Domain/Medication/Loads")
local Medication = world:require("EHR2/Domain/Medication/Medication")

local STRONG, TABLETS = "ExtensiveHealth.PrescriptionAntibiotics", "ExtensiveHealth.ColdFluTablets"
local SYRUP, TEA = "ExtensiveHealth.CoughSyrup", "ExtensiveHealth.CommonColdTea"

-- Doses -----------------------------------------------------------------------------------------------------------------

local function near(value, expected, what, tolerance)
    check.isTrue(value ~= nil and math.abs(value - expected) < (tolerance or 0.001),
        what .. ": " .. tostring(value) .. " instead of " .. expected)
end

local function courseOf(p, item)
    return p.state.meds[item]
end

test("doses in time make a course, a dose too early does not count", function()
    local p = patients.new()
    patients.take(p, STRONG, 2, 480)
    check.equal(courseOf(p, STRONG).streak, 2, "two doses in time")
    patients.take(p, STRONG, 1, 120)
    patients.take(p, STRONG, 1, 480)
    check.equal(courseOf(p, STRONG).streak, 3, "one more in time and one too early")
end)

-- The strength of a course after one dose more, so many hours after the third.
local function strengthAfter(hours)
    local p = patients.new()
    patients.take(p, STRONG, 2, 480)
    patients.take(p, STRONG, 1, hours * 60)
    patients.take(p, STRONG, 1, 0)
    return courseOf(p, STRONG).streak
end

test("the later a dose, the weaker the course, without jumps", function()
    near(strengthAfter(13), 3, "13 hours instead of 8")
    near(strengthAfter(22), 2.75, "22 hours")
    near(strengthAfter(24), 2.5, "a day")
    near(strengthAfter(32), 1.5, "32 hours")
    near(strengthAfter(36), 1, "a forgotten course")
    local p = patients.new()
    patients.take(p, STRONG, 1, 36 * 60 + 5)
    check.equal(courseOf(p, STRONG), nil, "after one and a half days")
end)

test("pills taken far too often make a course too, and nothing more", function()
    local p = patients.new()
    patients.take(p, STRONG, 9, 120)
    check.equal(courseOf(p, STRONG).streak, 3, "every two hours: one in three counts")
    patients.take(p, STRONG, 1, 0)
    local age = courseOf(p, STRONG).age
    patients.take(p, STRONG, 1, 0)
    check.equal(courseOf(p, STRONG).age, age, "one too many does not move the next dose")
end)

test("the client counts whole steps of a course", function()
    local p = patients.new()
    patients.take(p, STRONG, 2, 480)
    patients.take(p, STRONG, 1, 22 * 60)
    patients.take(p, STRONG, 1, 0)
    check.equal(patients.view(p).meds[1].streak, 2, "at a strength of 2.75")
end)

test("the limits of a course", function()
    local p = patients.new()
    patients.take(p, STRONG, 1, 5 * 60 + 50)
    patients.take(p, STRONG, 1, 10)
    check.equal(courseOf(p, STRONG).streak, 1, "a dose ten minutes before six hours")
    patients.take(p, STRONG, 1, 11.5 * 60)
    check.equal(courseOf(p, STRONG).streak, 2, "a dose after six hours")
    local shown = patients.view(p).meds[1]
    check.equal(shown.isWorking, true, "11.5 hours after a dose")
    check.equal(shown.nextIn, -210, "the next dose is late")
    check.equal(Medication.immunityCeiling(p), 35, "the ceiling of the immunity")
    patients.live(p, 60)
    check.equal(patients.view(p).meds[1].isWorking, false, "12.5 hours after a dose")
    check.equal(Medication.immunityCeiling(p), 100, "no ceiling")
end)

test("the sips of one cup are one dose", function()
    local p = patients.new()
    for _ = 1, 3 do
        Medication.take(p, TEA, 0.25)
    end
    check.equal(courseOf(p, TEA).streak, 0, "three quarters of a cup")
    Medication.take(p, TEA, 0.245)
    check.equal(courseOf(p, TEA).streak, 1, "the whole cup")
    check.equal(Medication.take(p, "Base.Axe", 1), false, "no drug at all")
end)

test("a drug eases a symptom only until the next dose is due", function()
    local p = patients.new()
    Medication.take(p, SYRUP, 1)
    check.equal(Medication.relief(p, "cough"), 0.5, "the cough")
    check.equal(Medication.relief(p, "fever"), 0, "the fever")
    patients.live(p, 239)
    check.equal(Medication.relief(p, "cough"), 0.5, "the cough after almost four hours")
    patients.live(p, 2)
    check.equal(Medication.relief(p, "cough"), 0, "the cough after four hours")
end)

test("a usual course burdens nothing, two doses at once do", function()
    for _, drug in ipairs(Drugs.all()) do
        local p = patients.new()
        for _ = 1, 5 do
            patients.take(p, drug.item, 1, 1)
            check.equal(p.stats.shares.SICKNESS, nil, drug.item .. " makes sick")
            check.equal(p.body.lost, 0, drug.item .. " harms")
            patients.live(p, drug.every * 60 - 1)
        end
    end
    local p = patients.new()
    patients.take(p, TABLETS, 2, 1)
    check.equal(p.stats.shares.SICKNESS, 0.3, "two tablets at once")
    check.equal(p.body.lost, 0, "the harm of two")
    patients.take(p, TABLETS, 1, 1)
    check.isTrue(p.body.lost > 0, "the harm of three")
    patients.live(p, 4 * 60)
    check.equal(p.stats.shares.SICKNESS, nil, "four hours later")
end)

test("the loads of different drugs add up", function()
    local p = patients.new()
    patients.take(p, STRONG, 1, 1)
    check.equal(p.stats.shares.SICKNESS, nil, "one antibiotic")
    patients.take(p, "ExtensiveHealth.PlantBasedAntibiotics", 1, 1)
    check.equal(p.stats.shares.SICKNESS, 0.3, "two antibiotics")
    check.equal(p.body.shares.pain.Torso_Lower, 12, "the stomach")
    p = patients.new()
    patients.take(p, SYRUP, 1, 1)
    patients.take(p, "ExtensiveHealth.CoughSuppressant", 1, 1)
    check.equal(p.stats.rises.FATIGUE.upTo, 0.62, "two drowsy drugs")
    check.equal(p.stats.rises.FATIGUE.perHour, 0.15, "by the hour")
    p = patients.new({ isProtected = true })
    patients.take(p, STRONG, 3, 1)
    check.equal(p.stats.shares.SICKNESS, nil, "a god")
end)

test("how much an overdose costs", function()
    local p, lost = patients.new(), 0
    for _ = 1, 3 do
        Medication.take(p, TABLETS, 1)
    end
    for _ = 1, 300 do
        patients.step(p, 1)
        lost = lost + p.body.lost
    end
    check.isTrue(lost > 5 and lost < 12, "three tablets take " .. lost)
    p = patients.new()
    for _ = 1, 3 do
        Medication.take(p, STRONG, 1)
    end
    patients.step(p, 1)
    check.equal(p.stats.rises.HUNGER.upTo .. " " .. p.stats.rises.HUNGER.perHour, "1 0.08", "the hunger")
end)

test("any two usual drugs with the same load are felt", function()
    for _, one in ipairs(Drugs.all()) do
        for _, two in ipairs(Drugs.all()) do
            for kind, load in pairs(one.loads) do
                local other = two.loads[kind]
                if other and load >= 1 and other >= 0.5 then
                    check.isTrue(Loads.levelOf(kind, load + other) ~= nil, one.item .. " and " .. two.item .. ": " .. kind)
                end
            end
        end
    end
end)

test("nothing of ours reaches the last level of the sick moodle", function()
    for _, def in ipairs(Registry.all()) do
        for _, stage in ipairs(def.stages) do
            check.isTrue((stage.sickness or 0) <= 0.8, def.id)
        end
    end
    for kind, levels in pairs(Loads.KINDS) do
        for _, level in ipairs(levels) do
            check.isTrue((level.sickness or 0) <= 0.8, kind)
        end
    end
end)

-- Immunity ----------------------------------------------------------------------------------------------------------------

local function targetOf(seen, change)
    local p = patients.new(seen)
    if change then
        change(p)
    end
    return Immunity.target(p)
end

test("the immunity follows the life of a character", function()
    check.equal(targetOf(), 100, "a perfect life")
    for _, name in ipairs({ "hunger", "thirst", "fatigue", "stress" }) do
        check.isTrue(targetOf({ [name] = 0.8 }) < 95, name)
    end
    check.isTrue(targetOf({ health = 30 }) < 95, "a bad health")
    check.isTrue(targetOf(nil, function(p) p.state.blood.ml = 3000 end) < 95, "lost blood")
    check.equal(targetOf({ isSickly = true }), 75, "the trait")
    check.equal(targetOf(nil, function(p) Engine.catch(p, "pneumonia") end), 75, "pneumonia")
    check.equal(targetOf(nil, function(p) Medication.take(p, STRONG, 1) end), 35, "antibiotics")
    check.equal(targetOf({ hunger = 1, thirst = 1, fatigue = 1, stress = 1, health = 0, isSickly = true }), 0, "misery")
end)

test("the immunity moves slowly and stops at its target", function()
    local p = patients.new()
    patients.live(p, 120)
    check.isTrue(math.abs(p.state.immunity.score - 73) < 0.01, "two good hours: " .. p.state.immunity.score)
    patients.live(p, 60 * 60)
    check.equal(p.state.immunity.score, 100, "the top")
    p.seen.isSickly = true
    patients.live(p, 120)
    check.isTrue(math.abs(p.state.immunity.score - 94) < 0.01, "two bad hours: " .. p.state.immunity.score)
    patients.live(p, 60 * 60)
    check.equal(p.state.immunity.score, 75, "the new target")
end)

test("an immunity that is switched off stands still and counts as 50", function()
    local p = patients.new(nil, { ImmunitySystemEnabled = false })
    p.state.immunity.score = 0
    patients.live(p, 60)
    check.equal(p.state.immunity.score, 0, "the number")
    check.equal(Immunity.score(p) .. " " .. Immunity.pace(p) .. " " .. Immunity.risk(p), "50 1 1", "what it does")
end)

test("the immunity and the trait change the risk and the pace", function()
    local p = patients.new()
    local function at(score)
        p.state.immunity.score = score
        return Immunity.risk(p), Immunity.pace(p)
    end
    local lowRisk, lowPace = at(0)
    local highRisk, highPace = at(100)
    check.equal(lowRisk .. " " .. lowPace, "1.5 1.25", "no immunity")
    check.equal(highRisk .. " " .. highPace, "0.65 0.75", "a full one")
    p.settings.ImmunityGameplayEffects = false
    local risk, pace = at(0)
    check.equal(risk .. " " .. pace, "1 1", "without effects")
    p.seen.isSickly = true
    check.equal(Immunity.risk(p), 1.75, "the trait")
end)

-- Knowledge and diagnosis ---------------------------------------------------------------------------------------------------

test("First Aid teaches every disease at its level", function()
    for _, def in ipairs(Registry.all()) do
        local p = patients.new({ firstAid = def.learnedAt - 1 })
        patients.step(p, 1)
        check.equal(p.state.knowledge[def.id], nil, def.id .. " one level before")
        p.seen.firstAid = def.learnedAt
        patients.step(p, 1)
        check.equal(p.state.knowledge[def.id], true, def.id .. " at its level")
    end
end)

test("mistakes get rarer with the skill, the knowledge and the severity", function()
    local chance = Diagnosis.chanceOfMistake
    check.equal(chance(0, false, 5), 0.6, "no skill")
    for level = 1, 7 do
        check.isTrue(chance(level, false, 5) < chance(level - 1, false, 5), "level " .. level)
    end
    check.equal(chance(8, false, 5), 0, "level 8")
    check.isTrue(chance(3, true, 5) > 0 and chance(3, true, 5) < chance(3, false, 5) / 2, "who knows the disease")
    check.isTrue(chance(0, false, 0) < chance(0, false, 1) and chance(0, false, 1) < chance(0, false, 2), "severity")
    check.equal(Diagnosis.certainty(chance(0, false, 5)), "unsure", "a beginner")
    check.equal(Diagnosis.certainty(chance(3, true, 5)), "likely", "level 3, knows it")
    check.equal(Diagnosis.certainty(chance(8, false, 5)), "sure", "a doctor")
end)

test("the same exam gives the same answer, a better eye a new one", function()
    local p = patients.new()
    local def = Registry.get("pneumonia")
    local case = Engine.catch(p, "pneumonia")
    p.luck = 0
    check.equal(Diagnosis.examine(p, def, case, 2).diagnosis, "common_cold", "a mistake")
    p.luck = 0.99
    check.equal(Diagnosis.examine(p, def, case, 2).diagnosis, "common_cold", "asked again")
    p.seen.firstAid = 2
    check.equal(Diagnosis.examine(p, def, case, 2).diagnosis, "pneumonia", "a better eye")
    p.luck = 0
    check.equal(Diagnosis.examine(p, def, case, 1).diagnosis, "common_cold", "the next stage")
end)

test("the word does not tell whether it was right", function()
    for level = 0, 10 do
        for _, known in ipairs({ "common_cold", "pneumonia", "both", "none" }) do
            local words = {}
            for i, id in ipairs({ "common_cold", "pneumonia" }) do
                local p = patients.new({ firstAid = level })
                for _, other in ipairs({ "common_cold", "pneumonia" }) do
                    p.state.knowledge[other] = (known == other or known == "both") and true or nil
                end
                words[i] = Diagnosis.examine(p, Registry.get(id), {}, 1).certainty
            end
            check.equal(words[1], words[2], "at level " .. level .. " who knows " .. known)
        end
    end
end)

test("what one learns meanwhile changes the exam", function()
    local p = patients.new()
    local def, case = Registry.get("pneumonia"), Engine.catch(patients.new(), "pneumonia")
    p.luck = (Diagnosis.chanceOfMistake(0, true, 2) + Diagnosis.chanceOfMistake(0, false, 2)) / 2
    check.equal(Diagnosis.examine(p, def, case, 2).diagnosis, "common_cold", "knows nothing")
    p.state.knowledge.pneumonia = true
    check.equal(Diagnosis.examine(p, def, case, 2).diagnosis, "pneumonia", "knows pneumonia")
    local exam = Diagnosis.examine(p, def, case, 2)
    p.state.knowledge.common_cold = true
    check.isTrue(Diagnosis.examine(p, def, case, 2) ~= exam, "knows the cold too")
end)

test("a cold and pneumonia can be taken for each other, in both directions", function()
    check.equal(Registry.lookalikes("common_cold")[1], "pneumonia", "a cold")
    check.equal(Registry.lookalikes("pneumonia")[1], "common_cold", "pneumonia")
end)
