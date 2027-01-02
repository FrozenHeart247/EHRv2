-- A fever on the game's own formulas of the body temperature: it warms, but it does not save from the cold, and the
-- moodle of heat does not blink.

local ColdRoom = require "support/ColdRoom"
local Heat = require "support/Heat"

-- Half a minute in the warmth with this disease, then the cold. Returns the moodle's changes and the core.
local function goIntoCold(options, id, at)
    options.gameAirC, options.roomC = 22, 22
    local game, world, facts, air = ColdRoom.start(options)
    if id then
        ColdRoom.fallIll(world, id, at)
    end
    game:play(world, 40, options.fps)
    facts.turns, air.roomC, facts.wind = 0, options.airC, options.wind
    if options.isOutdoors then
        world.gameAirC = options.airC
    end
    game:play(world, options.seconds or 60, options.fps)
    return facts.turns, facts.core
end

for name, case in pairs({ ["light clothes in the frost"] = { Heat.LIGHT, -10 }, ["nothing on"] = { Heat.NAKED, 5 },
    ["wet clothes"] = { Heat.LIGHT, 5, 0.5 }, ["an icy wind"] = { Heat.LIGHT, 12, 0, 20 } }) do
    test("a fever does not keep a character warm: " .. name, function()
        for id, at in pairs({ pneumonia = 0.55, common_cold = 0.55 }) do
            local function coreAfter(disease)
                local _, core = goIntoCold({ clothes = case[1], airC = case[2], wetness = case[3], wind = case[4], fps = 10,
                    isOutdoors = true, seconds = 200 }, disease, at)
                return core
            end
            local healthy, ill = coreAfter(nil), coreAfter(id)
            check.isTrue(healthy < 35.5, "a healthy one: " .. healthy)
            -- It begins two degrees warmer.
            check.isTrue(ill < healthy + 1.5, string.format("%s: %.2f, a healthy one: %.2f", id, ill, healthy))
        end
    end)
end

test("warm clothes let a fever stay, in a cold room as outdoors", function()
    for _, airC in ipairs({ 9.5, 10.5 }) do
        for _, isOutdoors in ipairs({ true, false }) do
            local _, core = goIntoCold({ clothes = { body = 4, shoes = 4 }, airC = airC, fps = 10, isOutdoors = isOutdoors,
                seconds = 90 }, "pneumonia", 0.55)
            check.isTrue(core > 38.7, airC .. " C: " .. core)
        end
    end
end)

test("a body that loses its fever in a cold room passes the limits once", function()
    for _, fps in ipairs({ 10, 60 }) do
        for _, at in ipairs({ 0.55, 0.9 }) do
            local outdoors, core = goIntoCold({ clothes = Heat.LIGHT, airC = 5, fps = fps, isOutdoors = true }, "pneumonia", at)
            local room, coreInRoom = goIntoCold({ clothes = Heat.LIGHT, airC = 5, fps = fps }, "pneumonia", at)
            check.isTrue(room <= outdoors + 1, string.format("%d fps, at %.2f: %d changes, outdoors %d", fps, at, room, outdoors))
            check.isTrue(math.abs(core - coreInRoom) < 0.3, string.format("%.2f and %.2f", core, coreInRoom))
        end
    end
end)

test("a room whose air goes up and down does not switch the fever on and off", function()
    local game, world, facts, air = ColdRoom.start({ clothes = Heat.LIGHT, gameAirC = 22, roomC = 10 })
    ColdRoom.fallIll(world, "pneumonia", 0.55)
    game:play(world, 40, 10)
    facts.turns = 0
    for i = 1, 24 do
        air.roomC = i % 2 == 0 and 9.4 or 10.6
        game:play(world, 10, 10)
    end
    check.isTrue(facts.turns <= 4, facts.turns .. " changes")
end)

-- The goal of a fever can be a limit of the moodle itself: the 39 degrees of pneumonia, half a fever of 38 degrees.
-- theirs: what another mod adds to the stat in every tick.
for name, case in pairs({ ["pneumonia"] = { "pneumonia", 39 }, ["a cold that gets better"] = { "common_cold", 37.5 } }) do
    test("a fever does not make the moodle blink: " .. name, function()
        for _, theirs in ipairs({ 0, -0.002, 0.0015 }) do
            for _, fps in ipairs({ 10, 60 }) do
                local game, world, facts = ColdRoom.start({ clothes = Heat.LIGHT, gameAirC = 22 })
                facts.theirs = theirs
                ColdRoom.fallIll(world, case[1], 0.55).isTurning = case[1] == "common_cold"
                game:play(world, 35, fps)
                check.isTrue(math.abs(facts.core - case[2]) < 0.2, fps .. " fps: the fever is " .. facts.core)
                facts.turns = 0
                game:play(world, 15, fps)
                check.isTrue(facts.turns <= 1, string.format("%d fps, another mod %.4f: %d changes", fps, theirs, facts.turns))
            end
        end
    end)
end
