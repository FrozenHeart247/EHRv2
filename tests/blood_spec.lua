-- Blood: the same loss at every frame rate, recovery, weakness and death.

local World = require "support/World"
local Game = require "support/Game"
local Options = require "support/Options"

local shared = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local Blood = shared:require("EHR2/Domain/Blood/Blood")
local BodyPlan = shared:require("EHR2/Core/BodyPlan")
local BodyParts = shared:require("EHR2/Domain/BodyParts")
local Schema = shared:require("EHR2/Core/Schema")
local StatPlan = shared:require("EHR2/Core/StatPlan")

local FOREARM = { part = "ForeArm_L", kind = "deep", strength = 6 }

-- What a step sees. options: ml, bleeding, seen, settings, random.
local function newPatient(options)
    local schema = Schema.new(1)
    Blood.declare(schema)
    local p = {
        state = schema:fresh({ hours = 0, name = "Anna Reed" }),
        seen = { hunger = 0, thirst = 0, stress = 0, fatigue = 0, pain = 0, minutesPerDay = 60,
            bleeding = options.bleeding or {} },
        settings = Options.defaults(), body = BodyPlan.new(), stats = StatPlan.new(),
        random = function() return options.random or 0.99 end,
    }
    for name, value in pairs(options.seen or {}) do
        p.seen[name] = value
    end
    for name, value in pairs(options.settings or {}) do
        p.settings[name] = value
    end
    p.state.blood.ml = options.ml or Blood.FULL
    return p
end

local function near(actual, expected, tolerance, what)
    check.isTrue(math.abs(actual - expected) <= tolerance, what .. ": " .. actual .. " instead of " .. expected)
end

-- By hand: ml a real minute for each point of strength, at most 7 points, multiplier 2. A game minute is 1/24 of it here.
-- The part changes nothing: the game's strength already depends on it.
test("each wound loses its number of ml in a real minute", function()
    for _, case in ipairs({
        { "ForeArm_L", "deep", 3, 330 }, { "Foot_L", "deep", 0.5, 220 }, { "Foot_L", "deep", 0, 0 }, { "ForeArm_L", "deep", 7, 770 }, { "Neck", "deep", 30, 770 },
        { "Head", "bullet", 6, 420 }, { "Foot_L", "glass", 3, 120 }, { "ForeArm_L", "cut", 6, 60 },
        { "Neck", "cut", 6, 60 }, { "Torso_Lower", "cut", 18, 70 }, { "Hand_R", "other", 6, 60 },
        { "Torso_Upper", "bite", 6, 48 }, { "ForeArm_L", "scratch", 6, 12 },
    }) do
        local part, kind, strength, loss = unpack(case)
        local p = newPatient({ bleeding = { { part = part, kind = kind, strength = strength } } })
        Blood.step(p, 1)
        near(p.state.blood.loss, loss, 0.001, part .. ", " .. kind)
        near(p.state.blood.ml, Blood.FULL - loss / 24, 0.001, "blood after " .. part .. ", " .. kind)
    end
end)

test("wounds add up", function()
    local p = newPatient({ bleeding = { FOREARM, { part = "Hand_R", kind = "cut", strength = 3 } } })
    Blood.step(p, 1)
    near(p.state.blood.loss, 690, 0.001, "loss")
end)

test("every part and every kind of wound has a number", function()
    for _, part in ipairs(BodyParts) do
        for _, kind in ipairs({ "deep", "bullet", "glass", "cut", "bite", "scratch", "other" }) do
            local p = newPatient({ bleeding = { { part = part, kind = kind, strength = 3 } } })
            Blood.step(p, 1)
            check.isTrue(p.state.blood.loss > 0, part .. ", " .. kind)
        end
    end
end)

test("one long step equals many short ones", function()
    for _, options in ipairs({ { bleeding = { FOREARM } }, { ml = 4000 }, { ml = 4970 } }) do
        local long, short = newPatient(options), newPatient(options)
        long.state.blood.regenDelay, short.state.blood.regenDelay = 12, 12
        Blood.step(long, 30)
        for _ = 1, 30 do
            Blood.step(short, 1)
        end
        near(long.state.blood.ml, short.state.blood.ml, 0.001, "blood")
        near(long.state.blood.loss, short.state.blood.loss, 0.001, "loss")
    end
end)

test("blood comes back after the delay, faster for a character who is well", function()
    local p = newPatient({ ml = 4000, bleeding = { FOREARM } })
    Blood.step(p, 1)
    p.seen.bleeding = {}
    local ml = p.state.blood.ml
    Blood.step(p, 120)
    near(p.state.blood.ml, ml, 0.001, "blood during the delay")
    Blood.step(p, 60)
    near(p.state.blood.ml, ml + 75, 0.001, "blood an hour later")
    p.seen.hunger = 0.6
    Blood.step(p, 60)
    near(p.state.blood.ml, ml + 125, 0.001, "blood after a hungry hour")
end)

test("any trouble slows the recovery down, sleep makes up for tiredness", function()
    local function gained(seen)
        local p = newPatient({ ml = 4000, seen = seen })
        Blood.step(p, 60)
        return p.state.blood.ml - 4000
    end
    for stat, limit in pairs({ hunger = 0.3, thirst = 0.3, stress = 0.5, fatigue = 0.5, pain = 5 }) do
        near(gained({ [stat] = limit }), 75, 0.001, "at the limit of " .. stat)
        near(gained({ [stat] = limit * 1.1 }), 50, 0.001, "above the limit of " .. stat)
    end
    near(gained({ fatigue = 0.9, isAsleep = true }), 75, 0.001, "asleep")
    near(gained({ hunger = 0.9, isAsleep = true }), 50, 0.001, "hungry and asleep")
end)

test("blood never goes above full or below nothing", function()
    local p = newPatient({ ml = 4990 })
    Blood.step(p, 600)
    check.equal(p.state.blood.ml, Blood.FULL, "after a long rest")
    p = newPatient({ ml = 10, bleeding = { FOREARM } })
    Blood.step(p, 30)
    check.equal(p.state.blood.ml, 0, "after the last drop")
end)

test("with too little blood the body does not recover", function()
    local p = newPatient({ ml = 1400 })
    Blood.step(p, 60)
    near(p.state.blood.ml, 1400, 0.001, "blood")
end)

test("less blood means less endurance", function()
    for _, case in ipairs({ { 4500, "healthy" }, { 4100, "mild", 0.7 }, { 3600, "moderate", 0.45 },
        { 3000, "critical", 0.2 } }) do
        local p = newPatient({ ml = case[1], settings = { BloodRegenEnabled = false } })
        Blood.step(p, 1)
        check.equal(p.state.blood.stage, case[2], "stage at " .. case[1])
        check.equal(p.stats.ceilings.ENDURANCE, case[3], "endurance at " .. case[1])
    end
end)

test("crossed thresholds keep every stage", function()
    local function stages(healthy, mild, moderate)
        local settings = { BloodThresholdHealthy = healthy, BloodThresholdMild = mild, BloodThresholdModerate = moderate }
        local seen = {}
        for percent = 100, 40, -1 do
            local stage = Blood.stageOf(Blood.FULL * percent / 100, settings)
            if stage ~= seen[#seen] then
                seen[#seen + 1] = stage
            end
        end
        return table.concat(seen, " ")
    end
    for _, case in ipairs({ { 85, 80, 70 }, { 70, 80, 70 }, { 85, 95, 90 }, { 70, 60, 90 }, { 70, 95, 90 } }) do
        check.equal(stages(unpack(case)), "healthy mild moderate critical", table.concat(case, " "))
    end
    check.equal(Blood.stageOf(3300, { BloodThresholdHealthy = 70, BloodThresholdMild = 80, BloodThresholdModerate = 70 }),
        "mild", "66 percent when healthy ends at 70")
end)

test("a broken saved section is replaced, a good one is kept", function()
    local schema = Schema.new(1)
    Blood.declare(schema)
    for _, case in ipairs({ { "ml", 6000 }, { "ml", -1 }, { "ml", 0 / 0 }, { "ml", "4000" }, { "loss", -5 },
        { "regenDelay", 0 / 0 }, { "stage", 3 } }) do
        local state = schema:fresh({ hours = 1, name = "Anna Reed" })
        state.blood.ml = 4000
        state.blood[case[1]] = case[2]
        schema:load(state)
        check.equal(state.blood.ml, Blood.FULL, case[1] .. " = " .. tostring(case[2]))
    end
    local state = schema:fresh({ hours = 1, name = "Anna Reed" })
    state.blood.ml = 4000
    schema:load(state)
    check.equal(state.blood.ml, 4000, "a good section")
end)

test("the player's side hears rounded numbers", function()
    local schema = Schema.new(1)
    Blood.declare(schema)
    local view = schema.sections.blood.view
    local shown = view({ ml = 4322.7, loss = 321.2, regenDelay = 50, stage = "healthy" })
    check.equal(shown.ml, 4320, "blood")
    check.equal(shown.loss, 325, "loss")
    check.equal(view({ ml = 4000, loss = 0.3, stage = "healthy" }).loss, 5, "a small loss is not none")
    check.equal(view({ ml = 4000, loss = 0, stage = "healthy" }).loss, 0, "none")
    check.equal(shown.stage, "healthy", "stage")
end)

test("death: never above 20 percent, by chance below, at once at 5 percent", function()
    for _, case in ipairs({ { 1010, 0, nil }, { 990, 0.045, "blood" }, { 990, 0.055, nil }, { 250, 0.99, "blood" } }) do
        local p = newPatient({ ml = case[1], random = case[2] })
        Blood.step(p, 1)
        check.equal(p.body.killedBy, case[3], "killed at " .. case[1] .. " ml")
    end
    -- Ten minutes at once: 1 - 0.95 ^ 10 is 0.401.
    for _, case in ipairs({ { 0.39, "blood" }, { 0.41, nil } }) do
        local p = newPatient({ ml = 990, random = case[1], settings = { BloodRegenEnabled = false } })
        Blood.step(p, 10)
        check.equal(p.body.killedBy, case[2], "killed in ten minutes at " .. case[1])
    end
end)

test("nothing happens to a protected character", function()
    local p = newPatient({ ml = 900, random = 0, bleeding = { FOREARM }, seen = { isProtected = true } })
    Blood.step(p, 1)
    check.equal(p.body.killedBy, nil, "killed by")
    check.equal(p.stats.ceilings.ENDURANCE, nil, "endurance")
    near(p.state.blood.ml, 900, 0.001, "blood")
end)

-- The whole mod with one wounded player.
local function bleed(role, seconds, fps, facts, settings)
    local game = Game.new()
    for name, value in pairs(settings or {}) do
        game.settings[name] = value
    end
    facts.username = "anna"
    facts.parts = facts.parts or { ForeArm_L = { bleeding = 5, wound = "deep" } }
    game.players = { game:newPlayer(facts) }
    local world = World.start({ role = role, mods = { "ExtensiveHealthReworkV2" }, game = game })
    world:fire(role == "server" and "OnServerStarted" or "OnGameStart")
    game:play(world, seconds, fps)
    return world
end

test("the loss does not depend on the frame rate or the side", function()
    for _, case in ipairs({ { "single", 30 }, { "single", 60 }, { "single", 244 }, { "server", 10 } }) do
        local facts = {}
        bleed(case[1], 60, case[2], facts)
        -- 16 game minutes in 60 seconds; the last one may still be on its way.
        local minutes = (Blood.FULL - facts.modData.EHR2.blood.ml) / 34.375
        check.isTrue(minutes > 14.99 and minutes < 16.01, case[1] .. " at " .. case[2] .. " fps: " .. minutes)
    end
end)

test("heavy blood loss weakens, kills and clears the state", function()
    local facts = {}
    local world = bleed("server", 300, 10, facts)
    check.equal(facts.modData.EHR2.blood.stage, "critical", "stage after 80 game minutes")
    near(facts.stats.ENDURANCE, 0.2, 0.001, "endurance")
    check.equal(facts.isDead, nil, "dead")
    world.game.random = 0
    world.game:play(world, 500)
    check.equal(facts.isDead, true, "dead after 210 game minutes")
    check.equal(facts.killer, nil, "nobody is blamed for it")
    check.contains(world:logText(), "anna#0#0 was killed by: blood")
    check.equal(world.game.globalModData.EHR2_States["anna#0#0"], nil, "second copy")
end)

local function lost(facts)
    return Blood.FULL - facts.modData.EHR2.blood.ml
end

test("the setting of the game changes the loss in the running mod", function()
    local slow, fast = {}, {}
    bleed("server", 60, 10, slow, { BloodLossMultiplier = 1 })
    bleed("server", 60, 10, fast, { BloodLossMultiplier = 4 })
    near(lost(fast) / lost(slow), 4, 0.001, "times more blood")
end)

test("the game's own strength of the bleeding decides", function()
    local facts = { parts = { ForeArm_L = { bleeding = 3, wound = "deep" } } }
    local world = bleed("server", 20, 10, facts)
    near(facts.modData.EHR2.blood.loss, 330, 0.001, "loss at a strength of 3")
    facts.parts.ForeArm_L.bleeding = 1
    world.game:play(world, 10)
    near(facts.modData.EHR2.blood.loss, 220, 0.001, "loss at a strength of 1, a deep wound counts as 2")
    facts.parts.ForeArm_L.wound = "bite"
    world.game:play(world, 10)
    near(facts.modData.EHR2.blood.loss, 8, 0.001, "loss of a bite")
    -- A bandage: the wound stays, the bleeding stops. Another part bleeds on.
    facts.parts.ForeArm_L.bandaged = true
    facts.parts.Hand_L.bleeding, facts.parts.Hand_L.wound = 4, "cut"
    world.game:play(world, 10)
    near(facts.modData.EHR2.blood.loss, 40, 0.001, "loss of the other wound")
    facts.parts.Hand_L.bleeding = nil
    world.game:play(world, 10)
    check.equal(facts.modData.EHR2.blood.loss, 0, "loss without bleeding")
end)

test("god mode: no loss, no weakness, no death", function()
    local facts = { isGod = true }
    local world = bleed("server", 30, 10, facts)
    check.equal(lost(facts), 0, "blood lost")
    facts.modData.EHR2.blood.ml = 500
    facts.parts.ForeArm_L.bleeding = nil
    world.game.random = 0
    world.game:play(world, 30)
    check.equal(facts.isDead, nil, "dead")
    check.equal(facts.stats.ENDURANCE, nil, "endurance was never touched")
end)

test("the ceiling only lowers endurance, and it ends with the recovery", function()
    local facts = { parts = {}, stats = { ENDURANCE = 0.05, HUNGER = 0.9, PAIN = 50 } }
    local world = bleed("server", 10, 10, facts)
    local blood = facts.modData.EHR2.blood
    blood.ml = 3000
    world.game:play(world, 20)
    near(facts.stats.ENDURANCE, 0.05, 0.001, "endurance of an exhausted character")
    check.isTrue(blood.ml > 3000 and blood.ml < 3000 + 6 * 0.84, "a hungry character in pain recovers slowly")
    facts.stats.ENDURANCE = 0.9
    world.game:play(world, 10)
    near(facts.stats.ENDURANCE, 0.2, 0.001, "endurance of a rested one")
    blood.ml = 4900
    world.game:play(world, 10)
    facts.stats.ENDURANCE = 0.9
    world.game:play(world, 10)
    near(facts.stats.ENDURANCE, 0.9, 0.001, "endurance after the recovery")
end)

test("whoever wounded the player is the killer, as in the game itself", function()
    local facts = {}
    local world = bleed("server", 10, 10, facts)
    facts.attacker = world.game:newPlayer({ username = "ben" })
    facts.modData.EHR2.blood.ml = 100
    world.game:play(world, 10)
    check.equal(facts.isDead, true, "dead")
    check.isTrue(facts.killer == facts.attacker, "the killer")
end)

test("the length of the day changes nothing for a wound", function()
    for _, minutesPerDay in ipairs({ 15, 60, 90, 1440 }) do
        local facts = {}
        local world = bleed("server", 1, 10, facts)
        world.game.minutesPerDay = minutesPerDay
        world.game:play(world, 130, 10)
        local before = lost(facts)
        world.game:play(world, 120, 10)
        near(lost(facts) - before, 1100, 36, "ml in two real minutes, " .. minutesPerDay .. " minutes a day")
    end
end)

-- The game's bleeding fades by 2e-5 in each of the 48 units of a real second, if nobody treats it.
local FADING = 0.00002 * 48 * 60

-- An untreated wound of a healthy character until it stops bleeding: after how many real minutes it becomes deadly
-- (below 20 percent of blood) or nil, and the lowest blood.
local function untreated(kind, strength, settings)
    local wound = { part = "ForeArm_L", kind = kind, strength = strength }
    local p = newPatient({ bleeding = { wound }, seen = { minutesPerDay = 90 }, settings = settings })
    local minutes, deadlyAt = 0, nil
    while wound.strength > 0 do
        Blood.step(p, 1)
        minutes = minutes + 90 / 1440
        wound.strength = wound.strength - FADING * 90 / 1440
        if p.state.blood.ml < Blood.FULL * 0.2 then
            deadlyAt = deadlyAt or minutes
        end
    end
    return deadlyAt, p.state.blood.ml
end

-- The strengths are those of the game: the weakest, the usual and the strongest of a wound on that part. These numbers
-- describe the balance; a change of it must be on purpose.
test("an untreated deep wound kills, even on a hand", function()
    for _, case in ipairs({ { "hand of a fast healer, weakest", 1.54, 18.2 }, { "hand, weakest", 2.1, 18.1 }, { "hand, usual", 3.1, 13.4 }, { "forearm, weakest", 3.15, 13.2 },
        { "forearm, usual", 4.6, 8.3 }, { "forearm, strongest", 6, 6 }, { "belly, usual", 13.7, 5.2 },
        { "neck, strongest", 30, 5.2 }, { "light injuries: forearm, usual", 1.1, 18.2 } }) do
        local deadlyAt = untreated("deep", case[2])
        check.isTrue(deadlyAt ~= nil, case[1] .. " is not deadly")
        near(deadlyAt, case[3], 0.3, case[1])
    end
    -- With light injuries the game stops the bleeding of a hand too soon, which leaves the character very weak.
    local deadlyAt, lowest = untreated("deep", 0.75)
    check.equal(deadlyAt, nil, "light injuries: hand, usual")
    near(lowest, 2135, 15, "light injuries: hand, usual")
end)

test("an untreated cut weakens, but never kills a healthy character", function()
    for _, case in ipairs({ { "cut", "forearm, weakest", 2.1, 4617 }, { "cut", "forearm, usual", 4, 3611 },
        { "cut", "forearm, strongest", 6, 2000 }, { "cut", "belly, strongest", 18, 2000 },
        { "bite", "forearm, usual", 3.4, 4197 }, { "scratch", "forearm, usual, by a weapon", 1, 4983 },
        { "scratch", "forearm, usual, by a window", 2.2, 4916 } }) do
        local deadlyAt, lowest = untreated(case[1], case[3])
        check.equal(deadlyAt, nil, case[1] .. ", " .. case[2] .. " becomes deadly after minutes")
        near(lowest, case[4], 5, case[1] .. ", " .. case[2])
    end
end)

test("shallow wounds spare 2000 ml, however many there are and whatever the settings", function()
    local wounds = {}
    for _, part in ipairs(BodyParts) do
        for _, kind in ipairs({ "cut", "bite", "scratch", "other" }) do
            wounds[#wounds + 1] = { part = part, kind = kind, strength = 30 }
        end
    end
    local p = newPatient({ bleeding = wounds, settings = { BloodLossMultiplier = 5 } })
    Blood.step(p, 7)
    check.isTrue(p.state.blood.ml < 4000, "they do take blood: " .. p.state.blood.ml)
    for _ = 1, 200 do
        Blood.step(p, 7)
    end
    near(p.state.blood.ml, 2000, 0.001, "blood")
    near(p.state.blood.loss, 0, 0.001, "loss")
    -- Someone who has even less loses nothing to them, but does not recover either.
    p = newPatient({ ml = 1800, bleeding = { { part = "Head", kind = "cut", strength = 20 } } })
    Blood.step(p, 600)
    near(p.state.blood.ml, 1800, 0.001, "blood of a weakened character")
    -- A deep wound takes its share to the end.
    p = newPatient({ ml = 2050, bleeding = { FOREARM, { part = "Head", kind = "cut", strength = 6 } } })
    Blood.step(p, 10)
    near(p.state.blood.ml, 2050 - 275 - 50 / 30 * 2.5, 0.001, "blood with a deep wound")
end)

test("a bullet and glass take the blood to the end", function()
    for _, kind in ipairs({ "bullet", "glass" }) do
        local p = newPatient({ ml = 2050, bleeding = { { part = "Head", kind = kind, strength = 6 } } })
        Blood.step(p, 60)
        check.isTrue(p.state.blood.ml < 1500, kind .. ": " .. p.state.blood.ml)
    end
end)

test("whatever a cut takes, the body can make up for", function()
    for _, percent in ipairs({ 10, 30, 40, 41, 55, 70 }) do
        local wound = { part = "Head", kind = "cut", strength = 20 }
        local p = newPatient({ bleeding = { wound }, settings = { BloodRegenMinimumPercent = percent } })
        for _ = 1, 3000 do
            Blood.step(p, 1)
        end
        near(p.state.blood.ml, 50 * math.max(40, percent), 0.001, "blood at a limit of " .. percent)
        p.seen.bleeding = {}
        Blood.step(p, 60 * 100)
        check.equal(p.state.blood.ml, Blood.FULL, "blood after a long rest at a limit of " .. percent)
    end
end)

test("the worst feature of a wound counts", function()
    for _, case in ipairs({ { "scratch bite cut glass bullet deep", 330 }, { "scratch bite cut glass bullet", 210 },
        { "scratch bite cut glass", 120 }, { "scratch bite cut", 30 }, { "scratch bite", 24 }, { "scratch", 6 } }) do
        local facts = { parts = { Head = { bleeding = 3, wound = case[1] } } }
        bleed("server", 10, 10, facts)
        near(facts.modData.EHR2.blood.loss, case[2], 0.001, case[1])
    end
end)

test("at a day of 24 hours a new wound costs seconds of bleeding, not a minute", function()
    local facts = { parts = { Neck = {} } }
    local world = bleed("server", 1, 10, facts)
    world.game.minutesPerDay = 1440
    world.game:play(world, 59, 10)
    facts.parts.Neck.bleeding, facts.parts.Neck.wound = 20, "deep"
    world.game:play(world, 2, 10)
    check.isTrue(lost(facts) < 60, "ml lost in two seconds: " .. lost(facts))
    world.game:play(world, 10, 10)
    check.isTrue(lost(facts) > 90 and lost(facts) < 200, "ml lost in twelve: " .. lost(facts))
    facts.parts.Neck.bandaged = true
    world.game:play(world, 5, 10)
    check.equal(facts.modData.EHR2.blood.loss, 0, "loss soon after the bandage")
end)

test("a sleeper wakes up at every tenth of the blood lost", function()
    local function wakes(ml, options)
        local p = newPatient({ ml = ml, bleeding = options.bleeding or { FOREARM },
            seen = { isAsleep = options.isAwake ~= true, isProtected = options.isProtected } })
        Blood.step(p, 1)
        return p.body.isWaking
    end
    for _, case in ipairs({ { 5000, false }, { 4510, true }, { 4500, false }, { 4490, false }, { 2020, true },
        { 1200, false }, { 1010, true } }) do
        check.equal(wakes(case[1], {}), case[2], "waking at " .. case[1] .. " ml")
    end
    check.equal(wakes(4510, { isAwake = true }), false, "somebody who is not asleep")
    check.equal(wakes(4510, { isProtected = true }), false, "in god mode")
    check.equal(wakes(4501, { bleeding = { { part = "Head", kind = "cut", strength = 6 } } }), true, "because of a cut")
end)

test("a wound wakes the sleeper in the running game", function()
    local facts = { isAsleep = true }
    local world = bleed("single", 50, 10, facts)
    check.equal(facts.wakings, nil, "wakings after 13 game minutes")
    world.game:play(world, 10)
    check.equal(facts.wakings, 1, "wakings after 16 game minutes")
    world.game:play(world, 10)
    check.equal(facts.wakings, 1, "nobody wakes those who are awake")
    facts.isAsleep = true
    world.game:play(world, 60)
    check.equal(facts.wakings, 2, "after the next tenth")
end)
