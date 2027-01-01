-- Probe 3, first part: the body temperature can be led to a target and held there, up and down.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local Body = require "EhrProbe/Body"
local Beat = require "EhrProbe/Beat"

-- The aim moves to the target by at most this much per beat. Each write makes up for all that is missing to the aim: the
-- body returns to its own temperature all the time, and the faster the further away it is.
local AIM_STEP = 0.1

local state = {}

-- Shifts the core temperature by delta: the game keeps half of what is written.
local function shift(delta)
    local stats = state.player:getStats()
    stats:set(CharacterStat.TEMPERATURE, state.core + 2 * delta)
    state.ordered = (stats:get(CharacterStat.TEMPERATURE) - state.core) / 2
end

-- The core temperature after this tick, from the game's own heat balance and our last write.
local function forecast(thermo, multiplier)
    local before, set = state.core, thermo:getSetPoint()
    local own = thermo:getDbg_totalHeat() * 0.00025 * multiplier
    if own < 0 and before > set then
        own = own * (1 + (before - set) / 2)
    elseif own >= 0 and before < set then
        own = own * (1 + (set - before) / 4)
    end
    local gap = 2 * state.ordered - own
    return before + own + (math.abs(gap) > 0.001 and gap / 2 or 0), own
end

local function moodles(player)
    local levels = player:getMoodles()
    return levels:getMoodleLevel(MoodleType.HYPOTHERMIA) .. "/" .. levels:getMoodleLevel(MoodleType.HYPERTHERMIA)
end

local function follow()
    local thermo = Body.thermo(state.player)
    local multiplier, core = getGameTime():getMultiplier(), thermo:getCoreTemperature()
    if state.core then
        local expected, own = forecast(thermo, multiplier)
        state.worstError = math.max(state.worstError, math.abs(core - expected))
        state.worstStep = math.max(state.worstStep, math.abs(core - state.core))
        state.ownStep, state.lastOwn = math.max(state.ownStep, math.abs(own)), own
    end
    state.core, state.ordered = core, 0
    state.ticks, state.units = state.ticks + 1, state.units + multiplier
    if state.target then
        state.worstMiss = math.max(state.worstMiss, math.abs(core - state.target))
        local level = moodles(state.player)
        state.flips = state.flips + ((state.level and state.level ~= level) and 1 or 0)
        state.level = level
        if state.units >= Beat.UNITS then
            state.units = 0
            state.aim = state.aim + math.max(-AIM_STEP, math.min(AIM_STEP, state.target - state.aim))
            shift(state.aim - core)
        end
    end
end

local function measure()
    state.worstError, state.worstStep, state.ownStep, state.worstMiss = 0, 0, 0, 0
    state.ticks, state.flips, state.level = 0, 0, nil
end

local function settled()
    for _ = 1, 15 do
        local before = state.core
        Script.seconds(8)
        if math.abs(state.core - before) < 0.005 then
            return true
        end
    end
    return false
end

local function temperature(player)
    state = { player = player, ordered = 0, units = 0 }
    measure()
    local stop = Script.everyTick(follow)
    Script.seconds(1)
    local isSettled = settled()
    local rest = state.core
    Out.check("p3.model", isSettled and state.worstError < 0.0001 and state.ownStep > 0,
        "at rest %.3f; largest own step %.5f, largest error of the forecast %.6f in %d ticks", rest, state.ownStep,
        state.worstError, state.ticks)

    for _, delta in ipairs({ 0.3, -0.3 }) do
        local before = state.core
        local function applied()
            return state.ordered == 0
        end
        shift(delta)
        Script.waitFor(applied, 2)
        local moved = state.core - before - state.lastOwn / 2
        Out.check("p3.half " .. (delta > 0 and "up" or "down"), math.abs(moved - delta) < 0.002,
            "ordered %.2f, moved %.4f", delta, moved)
        Beat.wait(24)
        Out.info("p3.return " .. (delta > 0 and "up" or "down"), "%.0f%% of the shift is left after 12 seconds",
            100 * (state.core - rest) / delta)
        settled()
    end

    for _, delta in ipairs({ 0.3, -0.3, -2, 2 }) do
        local target = rest + delta
        local function arrived()
            return math.abs(state.core - target) < 0.05
        end
        measure()
        state.target, state.aim = target, state.core
        local isThere = Script.waitFor(arrived, 90)
        local largestStep = state.worstStep
        Beat.wait(6)
        measure()
        Link.ask(player, "watchMoodles")
        Beat.wait(30)
        local seen = Link.ask(player, "watchedMoodles") or {}
        Out.check(string.format("p3.hold %+.1f", delta), isThere and state.worstMiss < 0.1 and state.flips == 0
            and (seen.flips or 0) == 0 and largestStep < 0.25 and state.worstError < 0.0001,
            "target %.2f, rest %.2f: 15 s within %.3f; largest step in one tick %.3f; cold/heat moodles %s, client "
            .. "%s (changes %d, %s)", target, rest, state.worstMiss, largestStep, state.level, tostring(seen.level),
            state.flips, tostring(seen.flips))
    end
    stop()
end

local function probe(player)
    Body.goOutdoors(player)
    Body.weather(22)
    Script.seconds(3)
    temperature(player)
end

return probe
