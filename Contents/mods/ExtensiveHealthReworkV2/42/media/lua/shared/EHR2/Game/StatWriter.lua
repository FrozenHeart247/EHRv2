-- The only place that changes the character's stats, by the wishes in StatPlan.
--
--   StatWriter.declare(schema)          adds the section "raised": our shares, so that they can be taken back after a load
--   StatWriter.step(patient, minutes)   after a step: what grows slowly
--   StatWriter.hold(patient, units, ticks)   every beat: limits, shares and the body temperature
--
-- patient = { player, state, stats, ledgers, heat }
--
-- SICKNESS: the game itself only reads it, for the "sick" moodle and the warmth of the body, but other mods write it.
-- So we keep our share apart from theirs, as with pain. Poisoned food and corpses have a stat of their own.

local Ledger = require "EHR2/Core/Ledger"
local Numbers = require "EHR2/Core/Numbers"
local BodyHeat = require "EHR2/Game/BodyHeat"

local StatWriter = {}

-- The stats that can carry a share of ours, and their upper ends.
local SHARED = { SICKNESS = 1 }

local function fresh()
    return {}
end

local function isValid(raised)
    for stat, amount in pairs(raised) do
        if not SHARED[stat] or not Numbers.isWithin(amount, 0, SHARED[stat]) then
            return false
        end
    end
    return true
end

function StatWriter.declare(schema)
    schema:section("raised", { fresh = fresh, isValid = isValid })
end

function StatWriter.step(patient, minutes)
    for name, rise in pairs(patient.stats.rises) do
        local stats, stat = patient.player:getStats(), CharacterStat[name]
        local value = stats:get(stat)
        if value < rise.upTo then
            stats:set(stat, math.min(rise.upTo, value + rise.perHour * minutes / 60))
        end
    end
end

local function holdCeilings(patient)
    for name, ceiling in pairs(patient.stats.ceilings) do
        local stats, stat = patient.player:getStats(), CharacterStat[name]
        if stats:get(stat) > ceiling then
            stats:set(stat, ceiling)
        end
    end
end

-- Two illnesses are not worse than the worse one of them: we only add what is missing to theirs. So nothing that we do
-- brings the last level of the "sick" moodle, which costs health.
local function settle(patient, name, want)
    local stats, stat = patient.player:getStats(), CharacterStat[name]
    local raised, ledgers = patient.state.raised, patient.ledgers.stats
    local ledger = ledgers[name] or Ledger.new(stats:get(stat), raised[name] or 0, SHARED[name])
    ledgers[name] = ledger
    local theirs = ledger:settle(stats:get(stat), 0)
    stats:set(stat, ledger:settle(ledger.last, math.max(0, want - theirs)))
    ledger:wrote(stats:get(stat))
    if want > 0 then
        raised[name] = ledger.ours
    else
        raised[name], ledgers[name] = nil, nil
    end
end

local function holdShares(patient)
    for name in pairs(SHARED) do
        local want = patient.stats.shares[name] or 0
        if want > 0 or patient.state.raised[name] then
            settle(patient, name, want)
        end
    end
end

function StatWriter.hold(patient, units, ticks)
    holdCeilings(patient)
    holdShares(patient)
    BodyHeat.hold(patient, units, ticks)
end

return StatWriter
