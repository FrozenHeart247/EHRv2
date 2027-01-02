-- What the panel shows, without the panel: the tables of ViewModel, and that every text in them exists.

local World = require "support/World"
local Clinic = require "support/Clinic"
local Patient = require "support/Patient"

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local patients = Patient.within(world)
local ViewModel = world:require("EHR2/ViewModel/ViewModel")
local Engine = world:require("EHR2/Domain/Conditions/Engine")
local Registry = world:require("EHR2/Domain/Conditions/Registry")
local Symptoms = world:require("EHR2/Domain/Conditions/Symptoms")
local Drugs = world:require("EHR2/Domain/Medication/Drugs")
local Loads = world:require("EHR2/Domain/Medication/Loads")

local LUA = World.luaFolder("ExtensiveHealthReworkV2")
local TABLETS, TEA = "ExtensiveHealth.ColdFluTablets", "ExtensiveHealth.CommonColdTea"
local ANTIBIOTICS, SYRUP = "ExtensiveHealth.PrescriptionAntibiotics", "ExtensiveHealth.CoughSyrup"
local WELL = { health = 100, firstAid = 0, parts = {} }

-- Every text that any test has seen: its key and the number of its arguments.
local seenTexts = {}

local function isText(value)
    return type(value) == "table" and type(value[1]) == "string"
end

local function collect(value)
    if type(value) ~= "table" then
        return
    end
    if isText(value) then
        seenTexts[value[1]] = math.max(seenTexts[value[1]] or 0, #value - 1)
    end
    for _, item in pairs(value) do
        collect(item)
    end
end

local function viewOf(p, body)
    local view = ViewModel.build(patients.view(p), body or WELL)
    collect(view)
    return view
end

local function keys(texts)
    local list = {}
    for i, text in ipairs(texts) do
        list[i] = (text.text or text)[1]:gsub("^IGUI_EHR2_", ""):gsub("^IGUI_health_", "")
    end
    return table.concat(list, " ")
end

-- Blood -----------------------------------------------------------------------------------------------------------------------

test("without a working watch the blood is only felt", function()
    for _, case in ipairs({ { nil, true, "IGUI_EHR2_Blood_NoWatch" }, { 0, true, "IGUI_EHR2_Blood_NoPower" },
        { false, true, "IGUI_EHR2_Blood_NoBattery" }, { 0.5, true },
        { nil, false }, { 0, false } }) do
        local worn = case[1] ~= nil and { charge = case[1] or nil } or nil
        local p = patients.new({ watch = worn }, { MedicalWatchRequired = case[2] })
        p.state.blood.ml = 3500
        patients.step(p, 1)
        local blood = viewOf(p).blood
        local what = tostring(case[1]) .. " " .. tostring(case[2])
        check.equal(blood.missing and blood.missing[1], case[3], what)
        check.equal(blood.percent, not case[3] and 70 or nil, what .. ": percent")
        check.equal(blood.ml ~= nil, case[3] == nil, what .. ": ml")
        check.equal(blood.feeling[1], "IGUI_EHR2_Blood_Feeling_moderate", what .. ": the feeling")
        local share = viewOf(p).immunity.factors[5]
        check.equal(share.text[1] .. " " .. tostring(share.percent), "IGUI_EHR2_Factor_blood " .. (case[3] and "nil" or "50"),
            what .. ": its share in the immunity")
    end
end)

test("the blood has a colour for each stage and tells how fast it runs out", function()
    local tones = {}
    for i, ml in ipairs({ 5000, 4200, 3600, 2000 }) do
        local p = patients.new({ watch = { charge = 1 } })
        p.state.blood.ml = ml
        patients.step(p, 1)
        local blood = viewOf(p).blood
        tones[i] = blood.tone
        check.equal(blood.loss, nil, "nothing bleeds")
    end
    check.equal(table.concat(tones, " "), "good fair warning worst", "colours")
    local p = patients.new({ watch = { charge = 1 }, bleeding = { { part = "Head", kind = "deep", strength = 5 } } })
    patients.step(p, 1)
    check.equal(viewOf(p).blood.loss[2], math.ceil(p.state.blood.loss / 5) * 5, "the loss")
    check.equal(viewOf(p).blood.charge, 100, "the charge of the watch")
    for charge, tone in pairs({ [0.11] = "plain", [0.1] = "warning", [0.01] = "warning" }) do
        p = patients.new({ watch = { charge = charge } })
        patients.step(p, 1)
        check.equal(viewOf(p).blood.chargeTone, tone, "the battery at " .. charge)
    end
end)

-- The body --------------------------------------------------------------------------------------------------------------------

-- part: the facts of a hand, as in support/Game.
local function handOf(part, firstAid)
    local game = Clinic.newGame({ username = "anna", firstAid = firstAid, parts = { Hand_L = part }, health = 79.6 })
    local other = Clinic.start("single", game)
    local body = other:require("EHR2/Game/Injuries").read(game.players[1])
    local view = ViewModel.build(patients.view(patients.new()), body).body
    collect(view)
    return view
end

local function marksOf(part, firstAid)
    local hand = handOf(part, firstAid).parts[1]
    return hand and keys(hand.marks) or "", hand
end

test("a healthy body has no marks, and small pains are none", function()
    for _, part in ipairs({ {}, { pain = 0.5 }, { pain = 9 }, { stiffness = 4 } }) do
        check.equal(#handOf(part).parts, 0, "parts")
    end
    check.equal(handOf({}).health, 80, "the health")
    check.equal(handOf({}).tone, "warning", "its colour: not yet 80")
end)

test("the marks are those of the game's window, the worst one first", function()
    for expected, part in pairs({
        ["Bleeding Cut"] = { wound = "cut", bleeding = 4 }, ["DeepWound Bandaged"] = { wound = "deep", bandaged = true, bandageLife = 3 },
        ["DirtyBandage Scratched"] = { wound = "scratch", bandaged = true }, ["Pain"] = { pain = 11 },
        ["HeavyPain"] = { pain = 51 }, ["MinorStiffness"] = { stiffness = 5 }, ["Stiffness"] = { stiffness = 20 },
        ["Fracture"] = { fracture = 30 }, ["Splinted"] = { fracture = 30, splint = 3 }, ["Burned"] = { burn = 10, needsWash = true },
        ["LodgedBullet"] = { wound = "bullet" }, ["Bandaged"] = { wound = "bullet glass", bandaged = true, bandageLife = 1 },
        ["LodgedGlassShards Bitten"] = { wound = "glass bite" }, ["Stitched"] = { stitch = 10 },
        ["Bandaged ContextMenu_PlantainCataplasm ContextMenu_ComfreyCataplasm ContextMenu_GarlicCataplasm"] =
            { bandaged = true, bandageLife = 1, plantain = 1, comfrey = 1, garlic = 1 },
    }) do
        check.equal(marksOf(part), expected, expected)
    end
end)

-- What a mark says in brackets.
local function gradeOf(part, firstAid)
    local _, hand = marksOf(part, firstAid)
    for _, mark in ipairs(hand.marks) do
        if mark.text[1] == "IGUI_EHR2_Graded" then
            return mark.text[3][1]:gsub("^IGUI_health_", "")
        end
    end
    return nil
end

test("only who knows enough about wounds tells how bad they are", function()
    for _, case in ipairs({
        { { wound = "cut", cutTime = 18 }, 3, "Severe" }, { { wound = "cut", cutTime = 15 }, 3, "Moderate" },
        { { wound = "cut", cutTime = 14 }, 3, nil }, { { wound = "scratch", scratchTime = 18 }, 3, "Severe" },
        { { fracture = 51 }, 7, "Severe" }, { { fracture = 21 }, 7, "Moderate" }, { { fracture = 30, splint = 5 }, 5, "Good" },
        { { fracture = 30, splint = 4 }, 5, "Moderate" }, { { stitch = 41 }, 7, "Good" }, { { stitch = 40 }, 7, "NeedTime" },
        { { burn = 5, needsWash = true }, 5, "NeedCleaning" }, { { burn = 5 }, 5, nil },
    }) do
        check.equal(gradeOf(case[1], case[2]), case[3], "for a doctor")
        check.equal(gradeOf(case[1], case[2] - 1), nil, "for somebody else")
    end
end)

test("an infected wound is seen early by a good doctor only, and never through a bandage", function()
    check.equal(marksOf({ wound = "cut", infection = 0.1 }, 0), "Cut", "early")
    check.equal(marksOf({ wound = "cut", infection = 0.1 }, 2), "Infected Cut", "First Aid 2")
    check.equal(marksOf({ wound = "cut", infection = 0.01 }, 9), "Infected Cut", "First Aid 9")
    check.equal(marksOf({ wound = "cut", infection = 0.3 }, 0), "Infected Cut", "late")
    check.equal(marksOf({ wound = "cut", infection = 5, bandaged = true, bandageLife = 1 }, 10), "Cut Bandaged", "bandaged")
end)

test("the worst part comes first, and its colour is that of its worst mark", function()
    local game = Clinic.newGame({ username = "anna", parts = { Hand_L = { pain = 20 }, Foot_R = { wound = "cut", bleeding = 4 },
        Head = { pain = 20 }, Groin = { bandaged = true, bandageLife = 2 } } })
    local other = Clinic.start("single", game)
    local parts = ViewModel.build(patients.view(patients.new()), other:require("EHR2/Game/Injuries").read(game.players[1])).body.parts
    local names = {}
    for i, part in ipairs(parts) do
        names[i] = part.part .. ":" .. part.tone
    end
    check.equal(table.concat(names, " "), "Foot_R:worst Hand_L:warning Head:warning Groin:good", "the order")
    check.equal(parts[1].value, 1, "the colour on the body")
end)

-- Healing ---------------------------------------------------------------------------------------------------------------------

test("the panel tells whether the body heals and what keeps it from that", function()
    local p = patients.new()
    patients.step(p, 1)
    check.equal(viewOf(p).healing.isActive, true, "healing")
    p = patients.new({ hunger = 0.9, thirst = 0.9, fatigue = 0.9, stress = 0.9, pain = 90 }, { HealingRequiresNoPain = true })
    patients.step(p, 1)
    local healing = viewOf(p).healing
    check.equal(healing.isActive, false, "not healing")
    check.equal(keys(healing.reasons), "Healing_hunger Healing_thirst Healing_fatigue Healing_stress Healing_pain", "reasons")
end)

test("who bleeds is told to stop that first, not that all is well", function()
    local wounded = { health = 90, firstAid = 0, parts = { { part = "Head", cut = true, pain = 20, stiffness = 0 },
        { part = "Hand_L", bleeding = true, pain = 0, stiffness = 0 } } }
    for hunger, expected in pairs({ [0] = "Bleeding warning true", [0.9] = "Stopped warning false" }) do
        local p = patients.new({ hunger = hunger })
        patients.step(p, 1)
        local healing = viewOf(p, wounded).healing
        check.equal(healing.text[1]:match("_(%w+)$") .. " " .. healing.tone .. " " .. tostring(healing.isActive), expected,
            "hunger " .. hunger)
    end
    wounded.parts[2].bleeding = nil
    local p = patients.new()
    patients.step(p, 1)
    check.equal(viewOf(p, wounded).healing.text[1], "IGUI_EHR2_Healing_Active", "the bleeding has stopped")
end)

-- Diseases --------------------------------------------------------------------------------------------------------------------

local function ill(id, at, exam, seen)
    local p = patients.new(seen)
    Engine.catch(p, id).at = at
    p.state.conditions[id].exam = exam
    return p
end

local function examOf(diagnosis)
    return { diagnosis = diagnosis, certainty = "likely", level = 1, stagesLeft = 1, known = 1 }
end

test("a card names nausea only when it is strong enough for the game's moodle", function()
    for id, isNamed in pairs({ common_cold = false, pneumonia = true }) do
        local symptoms = keys(viewOf(ill(id, 0.5)).conditions[1].symptoms)
        check.equal(symptoms:find("Symptom_sickness", 1, true) ~= nil, isNamed, id .. ": " .. symptoms)
    end
    local p = ill("pneumonia", 0.2)
    check.contains(keys(viewOf(p).conditions[1].symptoms), "Symptom_sickness")
    p.state.conditions.pneumonia.isTurning = true
    local symptoms = keys(viewOf(p).conditions[1].symptoms)
    check.isTrue(not symptoms:find("Symptom_sickness", 1, true), "getting better: " .. symptoms)
    check.contains(symptoms, "Symptom_cough")
end)

test("before the exam a card shows what is felt and nothing else", function()
    local card = viewOf(ill("pneumonia", 0.5)).conditions[1]
    check.equal(card.icon, "unknown", "the picture")
    check.equal(card.title[1], "IGUI_EHR2_Title_unknown", "the name")
    check.equal(card.certainty, nil, "certainty")
    check.equal(card.advice[1], "IGUI_EHR2_Advice_Examine", "advice")
    check.equal(#card.symptoms, 6, "symptoms: " .. keys(card.symptoms))
    check.isTrue(not host.read(LUA .. "shared/EHR2/ViewModel/ConditionView.lua"):find("pneumonia", 1, true), "no disease by name")
end)

test("the card and its advice follow the diagnosis, even a wrong one", function()
    local p = ill("pneumonia", 0.5, examOf("common_cold"))
    local card = viewOf(p).conditions[1]
    check.equal(card.icon, "common_cold", "the picture")
    check.equal(card.advice[1], "IGUI_EHR2_Advice_Unknown", "who knows nothing about it")
    p.state.knowledge.pneumonia = true
    check.equal(viewOf(p).conditions[1].advice[1], "IGUI_EHR2_Advice_Unknown", "knowing the real one does not help")
    p.state.knowledge.common_cold = true
    local advice = viewOf(p).conditions[1].advice
    check.equal(advice[1], "IGUI_EHR2_Advice_Take", "what to take")
    check.equal(advice[2][1], "IGUI_EHR2_Action_cold_remedy", "a remedy for a cold")
end)

-- The only one for pneumonia that nobody knows the strength of.
local HOMEMADE = "ExtensiveHealth.PlantBasedAntibiotics"

test("the advice knows when the right medicine is taken", function()
    for _, case in ipairs({ { ANTIBIOTICS, 1, "Taking" }, { TABLETS, 1, "Take" }, { ANTIBIOTICS, 1300, "Take" },
        { HOMEMADE, 1, "Taken" }, { HOMEMADE, 1300, "Taken" }, { HOMEMADE, 3300, "Take" } }) do
        local p = ill("pneumonia", 0.5, examOf("pneumonia"))
        p.state.knowledge.pneumonia = true
        patients.take(p, case[1], 1, 1)
        for _ = 1, case[2] / 5 do
            patients.step(p, 5)
            p.state.conditions.pneumonia.at = 0.5
        end
        check.equal(viewOf(p).conditions[1].advice[1], "IGUI_EHR2_Advice_" .. case[3], case[1] .. " after " .. case[2])
    end
end)

test("words and colours for how bad it is, and where it goes", function()
    local words = {}
    for i, at in ipairs({ 0.12, 0.3, 0.6, 0.95 }) do
        words[i] = viewOf(ill("pneumonia", at)).conditions[1].word[1]:match("%a+$")
    end
    check.equal(table.concat(words, " "), "Light Moderate Severe Critical", "words")
    local p = ill("common_cold", 0.1)
    p.state.conditions.common_cold.told = 2
    local card = viewOf(p).conditions[1]
    check.equal(card.word[1] .. card.tone .. #card.symptoms, "IGUI_EHR2_Severity_Fadinggood0", "when nothing is felt any more")
    check.equal(card.advice[1], "IGUI_EHR2_Advice_Rest", "an exam would find nothing")
    patients.step(p, 1)
    card = viewOf(p).conditions[1]
    check.equal(card.trend[1] .. card.word[1] .. card.tone, "IGUI_EHR2_Trend_worseIGUI_EHR2_Severity_Lightfair", "growing again")
    p = ill("common_cold", 0.4)
    patients.step(p, 1)
    check.equal(viewOf(p).conditions[1].trend[1] .. viewOf(p).conditions[1].trendTone, "IGUI_EHR2_Trend_worsebad", "the trend")
end)

test("the worst disease comes first", function()
    local p = ill("pneumonia", 0.3)
    p.state.conditions.common_cold = { at = 0.95, hours = 40, n = 2 }
    check.equal(viewOf(p).conditions[1].severity, 0.5, "the cold")
    p.state.conditions.pneumonia.at = 0.9
    check.equal(viewOf(p).conditions[1].severity, 0.9, "pneumonia")
end)

-- Medicine --------------------------------------------------------------------------------------------------------------------

test("a course shows the next dose and its strength", function()
    local function after(item, minutes)
        local p = patients.new()
        patients.take(p, item, 1, minutes)
        local line = viewOf(p).medications[1]
        return line and line.state[1]:match("%a+$") .. " " .. line.tone .. " " .. (line.doses and line.doses[1]:match("%a+$") or "-"), line
    end
    local text, line = after(ANTIBIOTICS, 60)
    check.equal(text, "In plain Strength", "before the next dose")
    check.equal(line.state[2][1] .. line.state[2][2], "IGUI_EHR2_Time_Hours7", "hours left")
    check.equal(line.doses[2] .. "/" .. line.doses[3], "1/3", "the strength")
    check.equal(after(ANTIBIOTICS, 90), "In plain Strength", "hours and minutes")
    check.equal(after(ANTIBIOTICS, 480), "Now fair Strength", "when it is time")
    text, line = after(ANTIBIOTICS, 510)
    check.equal(text, "Late warning Strength", "when it is late")
    check.equal(line.isLate, true, "late")
    check.equal(line.state[2][2], 30, "minutes late")
    check.equal(after(ANTIBIOTICS, 800), "Late warning Over", "when it does nothing any more")
    check.equal(after(SYRUP, 60), "In plain Works", "a drug that only eases")
    check.equal(after(SYRUP, 300), "Late warning Over", "it eases nothing any more when the next dose is due")
end)

test("of a homemade drug only the time of the last dose is known", function()
    for _, drug in ipairs(Drugs.all()) do
        if drug.isHomemade then
            local p = patients.new()
            patients.take(p, drug.item, 1, 1)
            local line = viewOf(p).medications[1]
            check.equal(line.state[1], "IGUI_EHR2_Dose_JustNow", drug.item)
            patients.live(p, 129)
            line = viewOf(p).medications[1]
            check.equal(line.state[1], "IGUI_EHR2_Dose_Ago", drug.item)
            check.equal(line.state[2][2] .. ":" .. line.state[2][3], "2:10", drug.item)
            check.equal(line.doses, nil, "its strength")
            local sent = patients.view(p).meds[1]
            check.equal(sent.nextIn or sent.streak or sent.isWorking, nil, "what the client gets")
        end
    end
    local p = patients.new()
    world:require("EHR2/Domain/Medication/Medication").take(p, TEA, 0.3)
    check.equal(#viewOf(p).medications, 0, "a sip is no dose")
end)

test("the tooltips of homemade drugs and the panel agree which ones they are", function()
    local texts = host.read(LUA .. "shared/Translate/EN/Tooltip.json")
    for _, drug in ipairs(Drugs.all()) do
        local tip = texts:match('"Tooltip_EHR2_' .. drug.item:match("%.(.+)$") .. '": "([^\n]+)"')
        check.equal(drug.isHomemade == true, tip:find("Homemade", 1, true) ~= nil, drug.item)
    end
end)

test("too much medicine is felt and shown, the worst first", function()
    local p = patients.new()
    patients.take(p, TABLETS, 2, 1)
    check.equal(keys(viewOf(p).effects), "Effect_liver_1", "two tablets")
    patients.take(p, TABLETS, 1, 1)
    check.equal(keys(viewOf(p).effects), "Effect_liver_2", "three")
    patients.take(p, SYRUP, 2, 1)
    check.equal(keys(viewOf(p).effects), "Effect_liver_2 Effect_drowsiness_1", "and syrup")
    p.seen.isProtected = true
    patients.step(p, 1)
    check.equal(#viewOf(p).effects, 0, "who cannot be harmed")
end)

-- Immunity --------------------------------------------------------------------------------------------------------------------

test("the immunity shows where it goes and why", function()
    local p = patients.new({ hunger = 0.5, isSickly = true })
    p.state.immunity.score = 90
    patients.step(p, 1)
    local immunity = viewOf(p).immunity
    check.equal(immunity.score, 90, "the score")
    check.equal(immunity.word[1], "IGUI_EHR2_Immunity_Strong", "the word")
    check.equal(immunity.target, 64, "100 - 11 for hunger - 25 for the trait")
    check.equal(immunity.trend[1], "IGUI_EHR2_Immunity_Falling", "the trend")
    check.equal(keys(immunity.factors), "Factor_hunger Factor_thirst Factor_fatigue Factor_stress Factor_blood Factor_health", "factors")
    check.equal(immunity.factors[1].percent .. immunity.factors[1].tone, "50fair", "food")
    check.equal(keys(immunity.pressures), "Pressure_Sickly", "pressures")
    p = patients.new({ hunger = 1, thirst = 1, fatigue = 1, stress = 1 })
    p.state.immunity.score = 10
    patients.step(p, 1)
    immunity = viewOf(p).immunity
    check.equal(immunity.trend[1] .. immunity.word[1], "IGUI_EHR2_Immunity_RisingIGUI_EHR2_Immunity_Broken", "a wreck")
    check.equal(immunity.risk[1] .. immunity.riskTone, "IGUI_EHR2_Risk_Higherbad", "its risk")
    p.state.immunity.score = 28
    patients.step(p, 1)
    check.equal(viewOf(p).immunity.trend[1], "IGUI_EHR2_Immunity_Steady", "standing")
    for difference, trend in pairs({ [1] = "Steady", [2] = "Rising", [-1] = "Steady", [-2] = "Falling" }) do
        p.state.immunity.score = viewOf(p).immunity.target - difference
        check.equal(viewOf(p).immunity.trend[1], "IGUI_EHR2_Immunity_" .. trend, "points to go: " .. difference)
    end
end)

test("the immunity shows the same health as the first tab", function()
    local p = patients.new()
    patients.step(p, 1)
    local view = viewOf(p, { health = 97.6, firstAid = 0, parts = {} })
    check.equal(view.immunity.factors[6].percent .. " " .. view.body.health, "98 98", "the health")
end)

test("a disease that nobody feels yet does not show in the immunity", function()
    local p = ill("pneumonia", 0.05)
    patients.step(p, 1)
    check.equal(#viewOf(p).immunity.pressures, 0, "hidden")
    p.state.conditions.pneumonia.at = 0.5
    patients.step(p, 1)
    check.equal(keys(viewOf(p).immunity.pressures), "Pressure_Disease", "felt")
    check.equal(viewOf(p).immunity.pressures[1][2], nil, "a number would tell which disease it is")
end)

test("antibiotics hold the immunity down and the panel says so", function()
    local p = patients.new()
    patients.take(p, ANTIBIOTICS, 1, 2)
    local immunity = viewOf(p).immunity
    check.equal(immunity.pressures[1][1] .. immunity.pressures[1][2], "IGUI_EHR2_Pressure_Medicine35", "the ceiling")
end)

test("the risk is told in percent against a usual character", function()
    for score, expected in pairs({ [95] = "Lower", [50] = "Usual", [20] = "Higher" }) do
        local p = patients.new()
        p.state.immunity.score = score
        patients.step(p, 1)
        check.equal(viewOf(p).immunity.risk[1], "IGUI_EHR2_Risk_" .. expected, "at " .. score)
    end
end)

test("switched off in the settings there is no immunity to show", function()
    local p = patients.new(nil, { ImmunitySystemEnabled = false })
    patients.step(p, 1)
    check.equal(viewOf(p).immunity, nil, "the immunity")
    check.isTrue(viewOf(patients.new()).immunity.target == nil, "before the first step there is only the number")
end)

-- Texts -----------------------------------------------------------------------------------------------------------------------

-- Texts of parts that no test above has shown.
local function addTheRest()
    for _, def in ipairs(Registry.all()) do
        seenTexts["IGUI_EHR2_Title_" .. def.id] = 0
        for action in pairs(def.treatedBy) do
            seenTexts["IGUI_EHR2_Action_" .. action] = 0
        end
    end
    for _, name in ipairs(Symptoms.NAMES) do
        seenTexts["IGUI_EHR2_Symptom_" .. name] = 0
    end
    for kind, levels in pairs(Loads.KINDS) do
        for level = 1, #levels do
            seenTexts["IGUI_EHR2_Effect_" .. kind .. "_" .. level] = 0
        end
    end
    for _, certainty in ipairs({ "sure", "likely", "unsure" }) do
        seenTexts["IGUI_EHR2_Certainty_" .. certainty] = 0
    end
end

test("every text of the view exists and has a place for its numbers", function()
    addTheRest()
    local own = host.read(LUA .. "shared/Translate/EN/IG_UI.json")
    local game = host.readGameFile("media/lua/shared/Translate/EN/IG_UI.json")
        .. host.readGameFile("media/lua/shared/Translate/EN/ContextMenu.json")
    local problems, count = {}, 0
    for key, arguments in pairs(seenTexts) do
        count = count + 1
        if key:find("^IGUI_EHR2_") then
            local text = own:match('"' .. key .. '": "([^\n]*)"')
            if not text then
                problems[#problems + 1] = key
            end
            for i = 1, arguments do
                if text and not text:find("%" .. i, 1, true) then
                    problems[#problems + 1] = key .. " needs %" .. i
                end
            end
        elseif not game:find('"' .. key .. '"', 1, true) then
            problems[#problems + 1] = "the game has no " .. key
        end
    end
    table.sort(problems)
    check.none(problems, "texts")
    check.isTrue(count > 90, "texts of the view: " .. count)
end)

test("every disease, and an unknown one, has a picture", function()
    local folder = LUA:gsub("lua/$", "") .. "ui/EHR2/Disease_"
    check.isTrue(host.exists(folder .. "unknown.png"), "unknown")
    for _, def in ipairs(Registry.all()) do
        check.isTrue(host.exists(folder .. def.id .. ".png"), def.id)
    end
end)
