-- At a critical loss of blood a character can faint at any minute.
--
--   Faint.declare(schema)        adds the section "faint": { rest = game minutes until it can happen again }
--   Faint.step(p, minutes)       after Blood.step
--
-- The pause begins when the character is awake again: in single player the faint itself takes as long as the usual pause.
--
-- Fear keeps awake: nobody faints in a fight.

local Blood = require "EHR2/Domain/Blood/Blood"
local DebugActions = require "EHR2/Core/DebugActions"
local Numbers = require "EHR2/Core/Numbers"

local Faint = {}

local ALERT = 0.5

local function fresh()
    return { rest = 0 }
end

local function isValid(faint)
    return Numbers.isWithin(faint.rest, 0, math.huge)
end

function Faint.declare(schema)
    schema:section("faint", { fresh = fresh, isValid = isValid })
end

local function canFaint(p)
    local seen = p.seen
    return p.settings.BlackoutEnabled and p.state.blood.stage == Blood.STAGES.CRITICAL and not seen.isProtected
        and not seen.isAsleep and not seen.isInVehicle and seen.panic <= ALERT and seen.stress <= ALERT
end

function Faint.step(p, minutes)
    local faint = p.state.faint
    if not p.seen.isAsleep then
        faint.rest = math.max(0, faint.rest - minutes)
    end
    if faint.rest > 0 or not canFaint(p) then
        return
    end
    if p.random() < Numbers.chanceWithin(1 / p.settings.BlackoutChance, minutes) then
        faint.rest = p.settings.BlackoutCooldownHours * 60
        p.body:faint()
    end
end

local function debugValues()
    return { "+" }
end

-- Loses blood to the critical stage and makes the next minutes count.
local function debugRun(p)
    p.state.blood.ml = math.min(p.state.blood.ml, Blood.FULL * 0.45)
    p.state.faint.rest = 0
end

DebugActions.add({ id = "faint", values = debugValues, run = debugRun })

return Faint
