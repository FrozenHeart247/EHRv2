-- The body temperature part of StatWriter: leads the body to a fever and cools it in a room that is colder than the
-- game believes.
--
--   BodyHeat.hold(patient, units, ticks)     every beat
--
--   patient.heat = {                         only while there is something to correct
--     aim         where the fever has led the body so far
--     left        the body temperature after our last write
--     wrote       the stat after our last write, nil when nothing was written
--     owed        cooling that a limit has held back, in degrees
--   }
--
-- The game keeps half of what is written into the stat. Until its next tick everybody sees twice the change that is
-- meant, and the moodles look first.

local HeatBalance = require "EHR2/Core/HeatBalance"
local Numbers = require "EHR2/Core/Numbers"

local BodyHeat = {}

-- The body is led to a fever by at most this much in a beat, in degrees. The write makes up for all that is missing,
-- because the body goes back to its own temperature all the time.
local AIM_STEP, LARGEST_PUSH = 0.1, 0.3

-- Where the game's moodles of cold and heat change. On a limit itself there is none yet, so a body that still has the
-- moodle is held a little aside.
local COLD, HOT = { 25, 30, 35, 36.5 }, { 37.5, 39 }
local ASIDE, NOTHING = 0.002, 0.001
-- A cooling body passes a limit only when it goes this far beyond. Between two beats the game warms it, and it would
-- come back over the limit every time. At a high frame rate it warms it more: then by what it has just given back.
local BEYOND, MOST_BEYOND, GIVEN_BACK = 0.03, 0.1, 1.3
-- What a limit has held back fades, or it would push a body over a limit that its balance does not reach. But only
-- near the normal temperature: a colder body does not make up for it.
local FADE, NEAR_NORMAL = 0.97, 1

-- How far the fever has to push the body in this beat. A warmer body is left alone.
local function pushOf(patient, core)
    local target, heat = patient.stats.warmth, patient.heat
    if not target then
        heat.aim = nil
        return 0
    end
    heat.aim = math.min(target, math.max(core, heat.aim or core) + AIM_STEP)
    return Numbers.clamp(heat.aim - core, 0, LARGEST_PUSH)
end

-- What the game has done to the body since our last write. The heat of the last tick tells it only roughly: within a
-- beat a moodle can change the metabolism, and the game can start to halve its steps. Whatever else has moved the body
-- is not ours to take back.
local function ownChange(heat, core, change, whole, ticks)
    if not heat.left then
        return change * ticks
    end
    return Numbers.clamp(core - heat.left, math.min(whole, whole / 2) * ticks, math.max(whole, whole / 2) * ticks)
end

-- The body of the same character outdoors, one beat further, against what the game has made of ours.
--   local cooling, own = coolingOf(...)     own: the game's own change
local function coolingOf(patient, thermoregulator, core, units, ticks)
    local chill = patient.stats.chill
    if chill == 0 then
        return 0, 0
    end
    local total, normal, size = thermoregulator:getDbg_totalHeat(), thermoregulator:getSetPoint(), units / ticks
    local change, whole = HeatBalance.change(total, size, core, normal)
    local own = ownChange(patient.heat, core, change, whole, ticks)
    local wanted = HeatBalance.change(total - chill, size, core, normal) * ticks
    return math.max(0, own - wanted + (patient.heat.owed or 0)), own
end

-- The value to write goes beyond the goal, but not beyond a limit that the body itself does not reach: the moodle would
-- blink in every beat. present: what is in the stat now, another mod may have put it there.
local function warmer(present, core, change)
    local goal, value = core + change, present + 2 * change
    local function stopAt(limit, edge)
        if present <= limit and goal <= limit + NOTHING then
            value = math.min(value, math.max(present, edge))
        end
    end
    for _, limit in ipairs(COLD) do
        stopAt(limit, limit - ASIDE)
    end
    for _, limit in ipairs(HOT) do
        stopAt(limit, limit)
    end
    return value
end

local function colder(present, core, change, own)
    local goal, value = core + change, present + 2 * change
    local beyond = Numbers.clamp(GIVEN_BACK * own, BEYOND, MOST_BEYOND)
    local function stopAt(limit, edge)
        if math.min(core, present) >= limit and goal >= limit - beyond then
            value = math.max(value, math.min(present, edge))
        end
    end
    for _, limit in ipairs(COLD) do
        stopAt(limit, limit)
    end
    for _, limit in ipairs(HOT) do
        stopAt(limit, limit + ASIDE)
    end
    return value
end

function BodyHeat.hold(patient, units, ticks)
    local plan = patient.stats
    if not plan.warmth and plan.chill == 0 then
        patient.heat = nil
        return
    end
    patient.heat = patient.heat or {}
    local heat, stats = patient.heat, patient.player:getStats()
    local thermoregulator = patient.player:getBodyDamage():getThermoregulator()
    local core, present = thermoregulator:getCoreTemperature(), stats:get(CharacterStat.TEMPERATURE)
    local cooling, own = coolingOf(patient, thermoregulator, core, units, ticks)
    local change = pushOf(patient, core) - cooling
    -- After a tick of the body the stat is its temperature. Anything else was written by another mod just now.
    local theirs = present ~= heat.wrote and present - core or 0
    heat.left, heat.wrote, heat.owed = (core + present) / 2, nil, nil
    if change == 0 then
        return
    end
    local from = math.abs(theirs) > NOTHING and present or core
    stats:set(CharacterStat.TEMPERATURE, change > 0 and warmer(from, core, change) or colder(from, core, change, own))
    heat.wrote = stats:get(CharacterStat.TEMPERATURE)
    heat.left = (core + heat.wrote) / 2
    if change < 0 then
        local fade = core > thermoregulator:getSetPoint() - NEAR_NORMAL and FADE or 1
        heat.owed = fade * math.max(0, heat.left - theirs / 2 - core - change)
    end
end

return BodyHeat
