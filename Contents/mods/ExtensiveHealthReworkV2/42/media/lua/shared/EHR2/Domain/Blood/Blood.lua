-- Blood volume: open wounds drain it, rest restores it, too little of it weakens and kills.
--
--   Blood.declare(schema)         adds the section "blood" to the state
--   Blood.step(p, minutes)        p.state.blood, p.seen, p.settings, p.body, p.stats, p.random
--
-- state.blood = {
--     ml          what is left of Blood.FULL
--     loss        ml per real minute in the last step, as in the settings; 0 when nothing bleeds
--     regenDelay  game minutes until the body starts to make new blood
--     stage       see Blood.STAGES
-- }

local DebugActions = require "EHR2/Core/DebugActions"
local Wounds = require "EHR2/Domain/Blood/Wounds"

local Blood = {}

Blood.FULL = 5000
-- Cuts, bites and scratches take nothing below this share: alone they weaken a healthy character, but do not kill. They
-- stop earlier when the settings say that the body cannot recover from so little.
Blood.SPARED = 0.40
Blood.STAGES = { HEALTHY = "healthy", MILD = "mild", MODERATE = "moderate", CRITICAL = "critical" }

local STAGES = Blood.STAGES

-- The highest endurance each stage allows. The game slows a tired character down by itself.
local ENDURANCE = { [STAGES.MILD] = 0.7, [STAGES.MODERATE] = 0.45, [STAGES.CRITICAL] = 0.2 }

-- Below the first share of the blood the heart can stop at any minute, below the second it stops at once.
local DYING, DEAD = 0.20, 0.05
local DEATH_CHANCE_PER_MINUTE = 0.05

-- A sleeper wakes up at every tenth of the blood lost.
local WAKING = 0.10

-- A fed, rested and calm character makes blood faster.
local WELL_BONUS = 1.5

-- The thresholds are separate settings. One that is not below the previous one counts as this much below it, in percent,
-- so that no stage disappears.
local STEP = 5

local MINUTES_IN_DAY = 24 * 60

local function fresh()
    return { ml = Blood.FULL, loss = 0, regenDelay = 0, stage = STAGES.HEALTHY }
end

local function isNumber(value, min, max)
    return type(value) == "number" and value >= min and value <= max
end

local function isValid(blood)
    return isNumber(blood.ml, 0, Blood.FULL) and isNumber(blood.loss, 0, math.huge)
        and isNumber(blood.regenDelay, 0, math.huge) and type(blood.stage) == "string"
end

-- Rounded, so that slow changes do not cost a message every time.
local function view(blood)
    return { ml = math.floor(blood.ml / 10 + 0.5) * 10, loss = math.ceil(blood.loss / 5) * 5, stage = blood.stage }
end

function Blood.declare(schema)
    schema:section("blood", { fresh = fresh, isValid = isValid, view = view })
end

function Blood.stageOf(ml, settings)
    local percent = ml / Blood.FULL * 100
    local healthy = settings.BloodThresholdHealthy
    local mild = math.min(settings.BloodThresholdMild, healthy - STEP)
    local moderate = math.min(settings.BloodThresholdModerate, mild - STEP)
    if percent >= healthy then
        return STAGES.HEALTHY
    elseif percent >= mild then
        return STAGES.MILD
    elseif percent >= moderate then
        return STAGES.MODERATE
    end
    return STAGES.CRITICAL
end

local function isWell(seen)
    local isRested = seen.isAsleep or seen.fatigue <= 0.5
    return isRested and seen.hunger <= 0.3 and seen.thirst <= 0.3 and seen.stress <= 0.5 and seen.pain <= 5
end

local function recover(blood, p, minutes)
    local waited = math.min(minutes, blood.regenDelay)
    blood.regenDelay = blood.regenDelay - waited
    local settings = p.settings
    -- Rounded up: a shallow wound stops at this very limit, give or take the last digit.
    if not settings.BloodRegenEnabled or math.ceil(blood.ml) < Blood.FULL * settings.BloodRegenMinimumPercent / 100 then
        return
    end
    local perMinute = settings.BloodRegenRatePerHour / 60 * (isWell(p.seen) and WELL_BONUS or 1)
    blood.ml = math.min(Blood.FULL, blood.ml + perMinute * (minutes - waited))
end

-- Shallow wounds stop at the reserve, which can happen in the middle of a step.
local function drain(blood, serious, shallow, minutes, p)
    local reserve = Blood.FULL * math.max(Blood.SPARED, p.settings.BloodRegenMinimumPercent / 100)
    local spare = math.max(0, blood.ml - reserve)
    local lost = serious * minutes + shallow * math.min(minutes, spare / (serious + shallow))
    blood.ml = math.max(0, blood.ml - lost)
    blood.loss = lost / minutes * MINUTES_IN_DAY / p.seen.minutesPerDay
end

local function mayWake(before, p)
    local portion = Blood.FULL * WAKING
    if p.seen.isAsleep and math.ceil(p.state.blood.ml / portion) < math.ceil(before / portion) then
        p.body:wake()
    end
end

local function mayDie(blood, p, minutes)
    local share = blood.ml / Blood.FULL
    if share <= DEAD then
        p.body:kill("blood")
    elseif share < DYING and p.random() < 1 - (1 - DEATH_CHANCE_PER_MINUTE) ^ minutes then
        p.body:kill("blood")
    end
end

function Blood.step(p, minutes)
    local blood = p.state.blood
    local serious, shallow = Wounds.lossPerMinute(p.seen.bleeding, p.settings, p.seen.minutesPerDay)
    if serious + shallow > 0 and not p.seen.isProtected then
        local before = blood.ml
        drain(blood, serious, shallow, minutes, p)
        blood.regenDelay = p.settings.BloodRegenDelayHours * 60
        mayWake(before, p)
    else
        blood.loss = 0
        recover(blood, p, minutes)
    end
    blood.stage = Blood.stageOf(blood.ml, p.settings)
    if p.seen.isProtected then
        return
    end
    if ENDURANCE[blood.stage] then
        p.stats:atMost("ENDURANCE", ENDURANCE[blood.stage], { by = "blood" })
    end
    mayDie(blood, p, minutes)
end

-- What is left of the blood, in ml.
local function debugValues()
    return { "5000", "4100", "3700", "3000", "1200", "900" }
end

local function debugRun(p, value)
    p.state.blood.ml = tonumber(value)
end

DebugActions.add({ id = "blood", values = debugValues, run = debugRun })

return Blood
