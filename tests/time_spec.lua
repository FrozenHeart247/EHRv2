-- The two rhythms of the simulation: body beats and steps of one game minute.

local World = require "support/World"

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local Beat = world:require("EHR2/Core/Beat")
local Scheduler = world:require("EHR2/Core/Scheduler")

-- Runs ticks and returns what was handed out: steps[key], and the calls in order.
local function run(scheduler, ticks)
    local steps, calls = {}, {}
    local function step(key, count)
        steps[key] = (steps[key] or 0) + count
        calls[#calls + 1] = count
    end
    for _ = 1, ticks do
        scheduler:run(step)
    end
    return steps, calls
end

for _, fps in ipairs({ 10, 30, 60, 244 }) do
    test("a minute of body beats loses no time at " .. fps .. " fps", function()
        local beat, beats, units, ticks = Beat.new(), 0, 0, 0
        for _ = 1, fps * 60 do
            local passed, count = beat:add(48 / fps)
            if passed then
                beats, units, ticks = beats + 1, units + passed, ticks + count
            end
        end
        check.equal(math.abs(units + beat.units - 48 * 60) < 0.001, true, "units are lost")
        check.equal(ticks + beat.ticks, fps * 60, "the ticks")
        check.equal(beats >= 95 and beats <= 120, true, "beats in a minute: " .. beats)
    end)
end

test("every player gets each minute once, spread over the ticks", function()
    local scheduler = Scheduler.new()
    for i = 1, 20 do
        scheduler:join("player" .. i)
    end
    scheduler:setMinute(1)
    local _, first = run(scheduler, 1)
    check.equal(#first, 2, "players in the first tick")
    run(scheduler, 20)
    check.equal(#scheduler:waiting(), 0, "players still waiting")
    scheduler:setMinute(2)
    local steps = run(scheduler, 30)
    for i = 1, 20 do
        check.equal(steps["player" .. i], 1, "steps of player " .. i)
    end
end)

test("fast time gives several steps at once", function()
    local scheduler = Scheduler.new()
    scheduler:join("a")
    scheduler:setMinute(25)
    local _, calls = run(scheduler, 5)
    check.equal(table.concat(calls, " "), "25", "steps per tick")
end)

-- A full server asleep: 3.2 game minutes in every tick.
test("nobody falls far behind while everybody sleeps, and no minute is lost", function()
    local scheduler, steps, highest = Scheduler.new(), {}, 0
    for i = 1, 50 do
        scheduler:join("player" .. i)
    end
    local function step(key, count)
        steps[key], highest = (steps[key] or 0) + count, math.max(highest, count)
    end
    for tick = 1, 150 do
        scheduler:setMinute(math.floor(tick * 3.2))
        scheduler:run(step)
    end
    for _ = 1, 50 do
        scheduler:run(step)
    end
    check.isTrue(highest <= 13, "minutes in one step: " .. highest)
    for i = 1, 50 do
        check.equal(steps["player" .. i], 480, "minutes of player " .. i)
    end
end)

test("a clock turned forward is not simulated", function()
    local scheduler = Scheduler.new()
    scheduler:join("a")
    scheduler:setMinute(22 * 60)
    check.equal(run(scheduler, 10).a, 30, "steps after the jump")
    scheduler:setMinute(22 * 60 + 1)
    check.equal(run(scheduler, 1).a, 1, "steps in the next minute")
end)

test("the longest waiting player comes first", function()
    local scheduler = Scheduler.new()
    scheduler:join("late")
    scheduler:setMinute(5)
    scheduler:join("new")
    scheduler:setMinute(6)
    local steps = run(scheduler, 1)
    check.equal(steps.late, 6, "steps of the one who waited")
    check.equal(steps.new, nil, "steps of the other one")
end)

test("time without the player does not count", function()
    local scheduler = Scheduler.new()
    scheduler:join("a")
    scheduler:setMinute(10)
    run(scheduler, 1)
    scheduler:leave("a")
    scheduler:setMinute(500)
    check.equal(run(scheduler, 1).a, nil, "steps while away")
    scheduler:join("a")
    scheduler:setMinute(501)
    check.equal(run(scheduler, 1).a, 1, "steps after the return")
end)

test("a clock turned back does not stop or repeat the simulation", function()
    local scheduler = Scheduler.new()
    scheduler:join("a")
    scheduler:setMinute(1000)
    run(scheduler, 40)
    scheduler:setMinute(200)
    check.equal(run(scheduler, 1).a, nil, "steps right after the jump")
    scheduler:setMinute(201)
    check.equal(run(scheduler, 1).a, 1, "steps in the next minute")
end)

test("a failing step is not repeated", function()
    local scheduler = Scheduler.new()
    scheduler:join("a")
    scheduler:setMinute(1)
    local function fail()
        error("broken step")
    end
    check.equal(pcall(scheduler.run, scheduler, fail), false, "the error is passed on")
    check.equal(#scheduler:waiting(), 0, "players still waiting")
end)
