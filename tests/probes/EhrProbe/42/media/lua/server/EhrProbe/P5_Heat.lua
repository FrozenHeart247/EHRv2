-- Probe 5: a heat source created by server Lua warms the player and is gone when it is removed.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local Body = require "EhrProbe/Body"

local function reading(player)
    return { air = Body.air(player), core = Body.core(player), skin = Body.skin(player) }
end

local function show(r)
    return string.format("air %.1f core %.2f skin %.2f", r.air, r.core, r.skin)
end

local function probe(player)
    if not Body.goOutdoors(player) then
        return
    end
    Body.weather(15)
    Script.seconds(3)
    local square = player:getCurrentSquare()
    Out.check("p5.start", not player:isGodMod() and math.abs(Body.air(player) - 15) < 0.5,
        "player at %d,%d, %s", square:getX(), square:getY(), show(reading(player)))

    -- Control: what happens without a source.
    Script.seconds(25)
    local before = reading(player)
    Script.seconds(10)
    local cold = reading(player)

    local source = IsoHeatSource.new(square:getX(), square:getY(), square:getZ(), 5, 60)
    getCell():addHeatSource(source)
    local onAir = Body.air(player)
    local farSquare = getCell():getGridSquare(square:getX() + 15, square:getY(), square:getZ())
    local farAir = farSquare and getClimateManager():getAirTemperatureForSquare(farSquare) or -99
    Script.seconds(10)
    local early = reading(player)
    Script.seconds(25)
    local warm = reading(player)
    local seen = Link.ask(player, "body")

    getCell():removeHeatSource(source)
    local offAir = Body.air(player)
    Script.seconds(25)
    local after = reading(player)

    Out.check("p5.air", onAir > cold.air + 20 and math.abs(farAir - cold.air) < 0.5,
        "%.1f -> %.1f at once, %.1f at 15 tiles", cold.air, onAir, farAir)
    Out.check("p5.warms", warm.core > cold.core + 0.2 and early.skin > cold.skin + 1.5,
        "control 10 s: %s -> %s; with source after 10 s: %s, after 35 s: %s", show(before), show(cold), show(early),
        show(warm))
    Out.check("p5.removed", math.abs(offAir - cold.air) < 0.5 and after.core < warm.core - 0.15
        and after.skin < warm.skin - 1.5, "air %.1f at once, 25 s later: %s", offAir, show(after))
    if isServer() and seen then
        Out.info("p5.client", "while the source was on the client saw air %.1f, core %.2f (server %.2f)", seen.air,
            seen.core, warm.core)
    end

    -- The size the addon uses: only the square of the source itself.
    local small = IsoHeatSource.new(square:getX(), square:getY(), square:getZ(), 1, 60)
    local nextSquare = getCell():getGridSquare(square:getX() + 1, square:getY(), square:getZ())
    getCell():addHeatSource(small)
    local own, beside = Body.air(player), getClimateManager():getAirTemperatureForSquare(nextSquare)
    getCell():removeHeatSource(small)
    Out.check("p5.radius_1", own > cold.air + 20 and math.abs(beside - cold.air) < 0.5, "own square %.1f, next one %.1f",
        own, beside)
    Body.weather(22)
end

return probe
