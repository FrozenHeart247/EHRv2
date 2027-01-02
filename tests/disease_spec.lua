-- The diseases and their engine: the whole way of a cold and of pneumonia, treatment, and how a cold is caught.

local World = require "support/World"
local Patient = require "support/Patient"

local LUA = World.luaFolder("ExtensiveHealthReworkV2")
local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local patients = Patient.within(world)
local Engine = world:require("EHR2/Domain/Conditions/Engine")
local Exposure = world:require("EHR2/Domain/Conditions/Weather/Exposure")
local Registry = world:require("EHR2/Domain/Conditions/Registry")

local DAY = 24 * 60
local STRONG, USUAL, BROAD = "ExtensiveHealth.PrescriptionAntibiotics", "Base.Antibiotics",
    "ExtensiveHealth.BroadSpectrumAntibiotics"
local PLANTS, TABLETS, TEA = "ExtensiveHealth.PlantBasedAntibiotics", "ExtensiveHealth.ColdFluTablets",
    "ExtensiveHealth.CommonColdTea"

-- With these settings the immunity counts as 50, so the numbers are those of the disease alone.
local function neutral(seen)
    return patients.new(seen, { ImmunityGameplayEffects = false })
end

-- A character `passed` of the way into a stage, which usually takes the middle length.
local function ill(id, number, passed, seen)
    local p, def, start = neutral(seen), Registry.get(id), 0
    for i = 1, number - 1 do
        start = start + def.stages[i].share
    end
    Engine.catch(p, id).at = start + def.stages[number].share * passed
    return p
end

local function has(list, value)
    for _, item in ipairs(list) do
        if item == value then
            return true
        end
    end
    return false
end

-- How many doses in a row until the disease is gone; nil when it kills or does not go.
local function dosesToCure(p, id, item, hours)
    for count = 1, 60 do
        patients.take(p, item, 1, hours * 60)
        if p.killedBy then
            return nil
        elseif not p.state.conditions[id] then
            return count
        end
    end
    return nil
end

test("an untreated cold passes by itself and leaves nothing", function()
    for _, score in ipairs({ 0, 35, 70, 100 }) do
        local p = patients.new()
        p.state.immunity.score, p.settings.ImmunityRecoveryRate, p.settings.ImmunityDeclineRate = score, 0, 0
        p.settings.PneumoniaEnabled = false
        Engine.catch(p, "common_cold")
        patients.live(p, 6 * DAY)
        check.equal(p.killedBy, nil, "dead")
        check.equal(p.state.conditions.common_cold, nil, "the cold after six days at an immunity of " .. score)
        check.equal(p.body.coldStrength, 0, "the game's cold")
        check.equal(p.said[1], "IGUI_EHR2_Say_Felt", "the first line")
        check.equal(p.said[#p.said], "IGUI_EHR2_Say_Healthy", "the last line")
    end
end)

local function hoursOfCold(score)
    local p = patients.new(nil, { PneumoniaEnabled = false, ImmunityRecoveryRate = 0, ImmunityDeclineRate = 0 })
    p.state.immunity.score = score
    Engine.catch(p, "common_cold")
    while p.state.conditions.common_cold do
        patients.live(p, 10)
    end
    return p.minutes / 60
end

test("a strong immunity ends a cold sooner", function()
    local weak, usual, strong = hoursOfCold(20), hoursOfCold(50), hoursOfCold(90)
    check.isTrue(strong < usual and usual < weak, strong .. " < " .. usual .. " < " .. weak)
    check.isTrue(usual > 40 and usual < 80, "the usual cold takes hours: " .. usual)
end)

test("untreated pneumonia kills in five to nine days, after a warning", function()
    for _, case in ipairs({ { 0, 120 }, { 1, 216 } }) do
        local p = neutral()
        p.luck = case[1]
        Engine.catch(p, "pneumonia")
        patients.live(p, 10 * DAY)
        check.equal(p.killedBy, "pneumonia", "the killer")
        check.isTrue(math.abs(p.minutes / 60 - case[2]) < 1, "hours: " .. p.minutes / 60)
        check.isTrue(has(p.said, "IGUI_EHR2_Say_Last"), "the warning")
    end
end)

test("pneumonia lowers the highest health, a cold never touches it", function()
    local before = 101
    for number = 2, 4 do
        local p = ill("pneumonia", number, 0.9)
        patients.step(p, 1)
        check.isTrue(p.body.ceiling < before, "the ceiling in stage " .. number .. ": " .. p.body.ceiling)
        before = p.body.ceiling
    end
    local p = ill("common_cold", 3, 0.5)
    patients.step(p, 1)
    check.equal(p.body.ceiling, nil, "the ceiling of a cold")
end)

test("a later stage needs more doses, and any stage can be cured", function()
    local before = 0
    for number = 2, 4 do
        local doses = dosesToCure(ill("pneumonia", number, 0.1), "pneumonia", STRONG, 8)
        check.isTrue(doses ~= nil and doses > before, "doses in stage " .. number .. ": " .. tostring(doses))
        before = doses
    end
end)

test("a cheap drug cures every stage too, but takes longer", function()
    for number = 2, 4 do
        local usual = dosesToCure(ill("pneumonia", number, 0.1), "pneumonia", STRONG, 8)
        local cheap = dosesToCure(ill("pneumonia", number, 0.1), "pneumonia", PLANTS, 8)
        local broad = dosesToCure(ill("pneumonia", number, 0.1), "pneumonia", BROAD, 8)
        check.isTrue(cheap ~= nil and cheap > usual, "homemade: " .. tostring(cheap) .. ", usual: " .. usual)
        check.isTrue(broad < usual, "broad: " .. broad .. ", usual: " .. usual)
    end
    local tablets = dosesToCure(ill("common_cold", 3, 0.1), "common_cold", TABLETS, 3.5)
    local tea = dosesToCure(ill("common_cold", 3, 0.1), "common_cold", TEA, 3.5)
    check.isTrue(tablets < tea, "tablets " .. tablets .. ", tea " .. tea)
    check.isTrue(dosesToCure(ill("pneumonia", 2, 0.1), "pneumonia", USUAL, 4) ~= nil, "the game's own antibiotics")
end)

test("the wrong drug does nothing", function()
    local treated, left = ill("pneumonia", 2, 0.5), ill("pneumonia", 2, 0.5)
    patients.take(treated, TABLETS, 6, 210)
    patients.live(left, 6 * 210)
    check.equal(treated.state.conditions.pneumonia.at, left.state.conditions.pneumonia.at, "the way")
end)

test("the first dose only slows, the third in a row cures at full strength", function()
    local p, steps = ill("pneumonia", 3, 0.5), {}
    for i = 1, 4 do
        local before = p.state.conditions.pneumonia.at
        patients.take(p, STRONG, 1, 480)
        steps[i] = p.state.conditions.pneumonia.at - before
    end
    check.isTrue(steps[1] > 0, "after the first dose it still grows: " .. steps[1])
    check.isTrue(steps[2] < 0 and steps[3] < steps[2], "then it goes back")
    check.isTrue(math.abs(steps[3] - steps[4]) < 0.001 and math.abs(steps[3] + 0.08) < 0.001, "full: " .. steps[3])
end)

test("a course given up too early lets the disease grow again", function()
    local p = ill("pneumonia", 3, 0.5)
    patients.take(p, STRONG, 4, 480)
    local best = p.state.conditions.pneumonia.at
    patients.live(p, 10 * DAY)
    check.isTrue(best < 0.5, "better after four doses: " .. best)
    check.equal(p.killedBy, "pneumonia", "the killer")
end)

test("two different drugs do not help more than the better one", function()
    local one, two = ill("pneumonia", 3, 0.5), ill("pneumonia", 3, 0.5)
    for _ = 1, 4 do
        patients.take(one, STRONG, 1, 480)
        patients.take(two, PLANTS, 1, 0)
        patients.take(two, STRONG, 1, 480)
    end
    check.equal(two.state.conditions.pneumonia.at, one.state.conditions.pneumonia.at, "the way")
end)

test("in the last quarter of the last stage medicine only delays", function()
    local cured = ill("pneumonia", 4, 0.74)
    patients.take(cured, STRONG, 30, 480)
    check.equal(cured.killedBy, nil, "just before it")
    check.equal(cured.state.conditions.pneumonia, nil, "the disease just before it")
    local left, treated = ill("pneumonia", 4, 0.8), ill("pneumonia", 4, 0.8)
    patients.live(left, 5 * DAY)
    patients.take(treated, STRONG, 30, 480)
    check.equal(treated.killedBy, "pneumonia", "the killer")
    check.isTrue(treated.minutes > left.minutes * 1.8, "minutes: " .. treated.minutes .. " and " .. left.minutes)
end)

test("the warning comes before it is too late, and again after a relapse", function()
    local p, at = ill("pneumonia", 4, 0.1), nil
    while not at and not p.killedBy do
        patients.live(p, 1)
        at = has(p.said, "IGUI_EHR2_Say_Last") and p.state.conditions.pneumonia.at
    end
    local _, passed = Engine.stageAt(Registry.get("pneumonia"), at)
    check.isTrue(passed >= Engine.WARNING and passed < Engine.TOO_LATE, "the warning at " .. passed)
    p.state.conditions.pneumonia.at, p.said = 0.5, {}
    patients.live(p, 1)
    p.state.conditions.pneumonia.at = 0.93
    patients.live(p, 1)
    check.isTrue(has(p.said, "IGUI_EHR2_Say_Last"), "the second warning")
end)

local function endsInPneumonia(score, luck)
    local p = patients.new(nil, { ImmunityRecoveryRate = 0, ImmunityDeclineRate = 0 })
    p.state.immunity.score, p.luck = score, luck
    Engine.catch(p, "common_cold")
    patients.live(p, 4 * DAY)
    return p.state.conditions.pneumonia ~= nil
end

test("a cold turns into pneumonia only at a weak immunity", function()
    check.isTrue(endsInPneumonia(20, 0.34), "a weak immunity, 34 of 100")
    check.isTrue(not endsInPneumonia(20, 0.5), "a weak immunity, 50 of 100")
    check.isTrue(not endsInPneumonia(70, 0.01), "a strong immunity")
end)

test("a god's disease waits, a disease that was switched off is gone", function()
    local p = ill("pneumonia", 3, 0.5)
    local before = p.state.conditions.pneumonia.at
    p.seen.isProtected = true
    patients.live(p, 600)
    check.equal(p.state.conditions.pneumonia.at, before, "a god")
    p.seen.isProtected, p.settings.PneumoniaEnabled = false, false
    patients.live(p, 1)
    check.equal(p.state.conditions.pneumonia, nil, "switched off")
    check.equal(Engine.catch(p, "pneumonia"), nil, "a new one")
end)

test("nobody has both a fresh cold and pneumonia", function()
    local p = ill("pneumonia", 2, 0.5)
    check.equal(Engine.catch(p, "common_cold"), nil, "a cold on top")
    check.equal(Engine.catch(p, "pneumonia"), nil, "the same again")
end)

-- Exposure ----------------------------------------------------------------------------------------------------------

local COUNT, LONGEST = 20, 50

-- The mean time in this cold until the disease comes, in hours and no more than LONGEST. The dice go through all values
-- evenly.
local function hoursUntilCold(seen, settings)
    local sum, i = 0, 0
    for _ = 1, COUNT do
        local p = patients.new(seen, settings)
        p.luck = function()
            i = (i + 37) % 101
            return i / 101
        end
        while not p.state.conditions.common_cold and p.minutes < LONGEST * 60 do
            patients.step(p, 10)
        end
        sum = sum + p.minutes / 60
    end
    return sum / COUNT
end

test("only a chilled character catches a cold, and not in the first two hours", function()
    local p = patients.new({ chill = Exposure.CHILLED })
    p.luck = 0
    patients.live(p, 20 * 60)
    check.equal(p.state.conditions.common_cold, nil, "a cold at a light chill")
    p = patients.new({ chill = 0.5 })
    p.luck = 0
    patients.live(p, 119)
    check.equal(p.state.conditions.common_cold, nil, "a cold in the first two hours")
    patients.live(p, 62)
    check.isTrue(p.state.conditions.common_cold ~= nil, "a cold in the third hour and a throw of 0")
    check.isTrue(p.state.exposure.cold < 1.1, "the hours start again")
end)

test("the hours in the cold go away in the warmth", function()
    local p = patients.new({ chill = 0.5 })
    p.luck = 1
    patients.live(p, 5 * 60)
    check.isTrue(math.abs(p.state.exposure.cold - 5) < 0.01, "five hours: " .. p.state.exposure.cold)
    p.seen.chill = 0
    patients.live(p, 6 * 60)
    check.equal(p.state.exposure.cold, 0, "six hours later")
end)

test("traits, chill and the settings change how soon a cold comes", function()
    local usual = hoursUntilCold({ chill = 0.5 })
    check.isTrue(usual > 4 and usual < 12, "usually after hours: " .. usual)
    check.isTrue(hoursUntilCold({ chill = 1.5 }) < usual, "badly chilled")
    check.isTrue(hoursUntilCold({ chill = 0.5, coldFactor = 1.7 }) < usual, "prone to illness")
    check.isTrue(hoursUntilCold({ chill = 0.5, coldFactor = 0.25 }) > usual, "outdoorsman")
    check.isTrue(hoursUntilCold({ chill = 0.5, isSickly = true }) < usual, "sickly")
    check.equal(hoursUntilCold({ chill = 0.5 }, { CommonColdExposureMultiplier = 0 }), LONGEST, "no exposure")
    local p = patients.new({ chill = 0.5 }, { CommonColdExposureMultiplier = 0 })
    p.state.exposure.cold, p.luck = 12, 0
    patients.live(p, 5 * 60)
    check.equal(p.state.conditions.common_cold, nil, "no exposure from now on")
    check.isTrue(math.abs(p.state.exposure.cold - 7) < 0.01, "the hours from before go away: " .. p.state.exposure.cold)
    check.equal(hoursUntilCold({ chill = 0.5 }, { CommonColdChanceMultiplier = 0 }), LONGEST, "no chance")
end)

test("the immunity changes the chance to catch a cold, and three hours in one are the most", function()
    local function isCaught(score)
        local p = patients.new({ chill = 0.5 }, { ImmunityRecoveryRate = 0, ImmunityDeclineRate = 0 })
        p.state.immunity.score, p.luck, p.state.exposure.cold = score, 0.12, 2
        patients.live(p, 60)
        return p.state.conditions.common_cold ~= nil
    end
    check.isTrue(isCaught(0), "a weak one")
    check.isTrue(not isCaught(100), "a strong one")
    local p = patients.new({ chill = 5 })
    p.luck = 1
    patients.live(p, 60)
    check.isTrue(math.abs(p.state.exposure.cold - 3) < 0.01, "after an hour: " .. p.state.exposure.cold)
end)

-- The registry --------------------------------------------------------------------------------------------------------

test("the links between diseases are right, and mistakes are found", function()
    check.none(Registry.problems(), "the diseases of the mod")
    check.raises(function() Registry.add({ id = "pneumonia" }) end, "id of its own")
    check.raises(function() Registry.add({ id = "x", kind = "odd" }) end, "unknown kind")
    check.raises(function() Registry.add({ id = "x", kind = "deadly", stages = {} }) end, "has health")
    check.raises(function() Registry.add({ id = "x", kind = "light", stages = { { share = 1 } } }) end, "two stages")
    check.raises(function() Registry.add({ id = "x", kind = "light", stages = { { share = 0.5 }, { share = 0.4 } } }) end,
        "add up to 0.9")
end)

test("a new disease needs only its own file", function()
    local other = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
    local there = Patient.within(other)
    other:require("EHR2/Domain/Conditions/Registry").add({
        id = "measles", setting = "PneumoniaEnabled", kind = "deadly", hours = { 10, 10 },
        stages = { { share = 0.5, hidden = true }, { share = 0.5, fever = 39 } }, health = { { 0, 100 }, { 1, 0 } },
        treatedBy = { antibiotic = 0.5 }, pressure = 5, learnedAt = 2, lookalikes = { "common_cold" },
    })
    local p = there.new({ firstAid = 2 }, { ImmunityGameplayEffects = false })
    other:require("EHR2/Domain/Conditions/Engine").catch(p, "measles")
    there.live(p, 6 * 60)
    check.equal(p.stats.warmth, 39, "the fever")
    check.equal(p.state.knowledge.measles, true, "knowledge")
    check.equal(there.view(p).conditions[1].symptoms[1], "fever", "what the client sees")
    there.take(p, STRONG, 6, 480)
    check.equal(p.state.conditions.measles, nil, "after the treatment")
end)

test("the client never learns the name of a disease", function()
    for _, def in ipairs(Registry.all()) do
        local p = ill(def.id, 1, 0.5)
        check.equal(#patients.view(p).conditions, 0, "a hidden " .. def.id)
        p = ill(def.id, 2, 0.5)
        patients.step(p, 1)
        local shown = patients.view(p).conditions[1]
        for name, value in pairs(shown) do
            check.isTrue(value ~= def.id, name .. " gives " .. def.id .. " away")
        end
        check.isTrue(#shown.symptoms > 0, "symptoms of " .. def.id)
        check.equal(shown.diagnosis, nil, "a diagnosis nobody made")
    end
end)

test("no other file names a disease", function()
    local named = {}
    for _, path in ipairs(host.files(LUA, ".lua")) do
        for line in host.read(path):gmatch("[^\n]+") do
            local code = line:gsub("%-%-.*", "")
            for _, def in ipairs(Registry.all()) do
                if code:find('"' .. def.id .. '"', 1, true) and not path:find("/Conditions/Weather/", 1, true) then
                    named[#named + 1] = path .. ": " .. def.id
                end
            end
        end
    end
    check.none(named, "files with the name of a disease")
end)
