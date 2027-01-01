-- Probe 3, second part: the vanilla cold stays under our control.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Body = require "EhrProbe/Body"

local function clearCold(body)
    body:setCatchACold(0)
    if body:isHasACold() then
        body:setColdStrength(0)
        body:setHasACold(false)
        body:setSneezeCoughActive(0)
        body:setSneezeCoughTime(0)
    end
end

local function probe(player)
    Body.goOutdoors(player)
    local body = player:getBodyDamage()
    local function soak()
        player:getStats():set(CharacterStat.WETNESS, 100)
    end
    Body.weather(3)
    local stopSoaking = Script.everyTick(soak)
    local thermo = Body.thermo(player)
    local function isChilled()
        return thermo:getCatchAColdDelta() > 1
    end
    Script.waitFor(isChilled, 180)
    local chill = thermo:getCatchAColdDelta()

    -- Control: the same start without our writes ends in a cold.
    local START, minutes = 95, 0
    body:setCatchACold(START)
    while minutes < 20 and not body:isHasACold() do
        Script.gameMinutes(1)
        minutes = minutes + 1
    end
    Out.check("p3.cold_control", body:isHasACold() and minutes > 1, "wet at 3 C, chill %.2f, from %d of 100: has a "
        .. "cold: %s, after %d game minutes", chill, START, tostring(body:isHasACold()), minutes)

    clearCold(body)
    Script.seconds(2)
    body:setCatchACold(START)
    local ill, moodle, least, most = 0, 0, 999, 0
    local function watch()
        ill = ill + (body:isHasACold() and 1 or 0)
        moodle = math.max(moodle, player:getMoodles():getMoodleLevel(MoodleType.HAS_A_COLD))
    end
    local stopWatching = Script.everyTick(watch)
    for minute = 1, minutes + 4 do
        Script.gameMinutes(1)
        if minute > 1 then
            least, most = math.min(least, body:getCatchACold()), math.max(most, body:getCatchACold())
        end
        clearCold(body)
    end
    Out.check("p3.cold_suppressed", ill == 0 and moodle == 0 and least > 0 and most < 3 and body:getCatchACold() == 0,
        "%d game minutes with one reset per minute: cold in %d ticks, moodle %d, grew by %.2f to %.2f between resets",
        minutes + 4, ill, moodle, least, most)

    body:setHasACold(true)
    body:setColdStrength(30)
    local lowest, highest = 999, 0
    local function range()
        lowest, highest = math.min(lowest, body:getColdStrength()), math.max(highest, body:getColdStrength())
    end
    local stopMeasuring = Script.everyTick(range)
    for _ = 1, 5 do
        body:setColdStrength(30)
        Script.gameMinutes(1)
    end
    stopMeasuring()
    Out.check("p3.cold_held", lowest > 27 and highest < 33, "held at 30: %.2f to %.2f", lowest, highest)
    clearCold(body)
    stopWatching()
    stopSoaking()
    player:getStats():set(CharacterStat.WETNESS, 0)
    Body.weather(22)
end

return probe
