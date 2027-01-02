-- Taking drugs: courses, relief and what several doses at once do to the body.
--
--   Medication.declare(schema)           adds the section "meds" and, for the panel, "loads", see Loads.apply
--   Medication.take(p, item, portion)    a dose, or a part of one (a sip of tea) -> true when it is a known drug
--   Medication.step(p, minutes)          before the diseases
--   Medication.treatment(p, def)         { hold, back }: what the best course does to this disease now
--   Medication.relief(p, symptom)        0 to 1, the best drug counts
--   Medication.immunityCeiling(p)        100, or less while an antibiotic works
--
-- Every drug has a course of its own: the doses of two different drugs never add up, and a new one starts from the
-- beginning. The first dose mostly stops a disease, from the third one in a row the drug has its full strength.
--
-- A dose does all its good until the next one is due, so taking them late saves nothing. For half of that time again it
-- still holds the disease. After that the course loses strength: as much as one dose gives for every dose missed.
--
-- state.meds[item] = {
--     streak     how strong the course is: 1 after the first dose, no more than 3
--     age        game minutes since the last dose that counted
--     portion    the part of the next dose already taken
--     doses      for each dose that still burdens the body, the game minutes left
-- }

local DebugActions = require "EHR2/Core/DebugActions"
local Numbers = require "EHR2/Core/Numbers"
local Tables = require "EHR2/Core/Tables"
local Drugs = require "EHR2/Domain/Medication/Drugs"
local Loads = require "EHR2/Domain/Medication/Loads"

local Medication = {}

-- By the strength of the course: the share of the growth of a disease that is held back, and the strength of the cure.
local FULL = 3
local HOLD, CURE = { { 1, 0.7 }, { 2, 1 } }, { { 1, 0 }, { FULL, 1 } }

-- Shares of the time between two doses: a dose works until LASTS, a dose before EARLY is one too many and does not
-- count for the course, and until EARLY a dose burdens the body.
local LASTS, EARLY = 1.5, 0.75

-- The strength of a course that cannot grow any more, for the panel.
Medication.FULL_STREAK = FULL

-- The client gets times in steps of this many minutes.
local STEP = 10

-- A course is forgotten when more doses than this are missed.
local FORGOTTEN = 3

local function fresh()
    return {}
end

local function areDoses(doses)
    if type(doses) ~= "table" then
        return false
    end
    for _, left in pairs(doses) do
        if not Numbers.isWithin(left, 0, math.huge) then
            return false
        end
    end
    return true
end

local function isValid(meds)
    for _, course in pairs(meds) do
        if type(course) ~= "table" or not Numbers.isWithin(course.streak, 0, FULL)
            or not Numbers.isWithin(course.age, 0, math.huge) or not Numbers.isWithin(course.portion, 0, 1)
            or not areDoses(course.doses) then
            return false
        end
    end
    return true
end

local function isWorking(drug, course)
    return course.streak > 0 and course.age <= drug.every * 60 * LASTS
end

-- The same dose eases the symptoms and cures until the next one is due.
local function isInTime(drug, course)
    return course.streak > 0 and course.age <= drug.every * 60
end

local function inSteps(minutes)
    return math.floor(minutes / STEP + 0.5) * STEP
end

-- Nobody knows how strong a homemade drug is and when the next dose is due, only when the last one was.
local function viewOf(drug, course)
    if drug.isHomemade then
        return { item = drug.item, ago = inSteps(course.age) }
    end
    -- A late dose still holds a disease for a while, but eases nothing. nextIn is negative when the next dose is late.
    local isActive = Tables.isEmpty(drug.cures) and isInTime or isWorking
    return { item = drug.item, streak = math.floor(course.streak), isWorking = isActive(drug, course),
        nextIn = inSteps(drug.every * 60 - course.age) }
end

local function view(meds)
    local list = {}
    for _, drug in ipairs(Drugs.all()) do
        local course = meds[drug.item]
        -- A cup that was only sipped at is no dose yet.
        if course and course.streak > 0 then
            list[#list + 1] = viewOf(drug, course)
        end
    end
    return list
end

local function areLoads(loads)
    for kind, level in pairs(loads) do
        if not Loads.KINDS[kind] or not Numbers.isWithin(level, 1, #Loads.KINDS[kind]) then
            return false
        end
    end
    return true
end

local function viewLoads(loads)
    return loads
end

function Medication.declare(schema)
    schema:section("meds", { fresh = fresh, isValid = isValid, view = view })
    schema:section("loads", { fresh = fresh, isValid = areLoads, view = viewLoads })
end

-- Doses missed since the last one stopped working, also a part of one.
local function missed(drug, course)
    return math.max(0, course.age / (drug.every * 60) - LASTS)
end

local function addDose(drug, course)
    course.doses[#course.doses + 1] = drug.every * 60 * EARLY
    -- One too many is a burden and nothing else. It must not move the time of the next one: who takes pills too often
    -- would never get past the first dose.
    if course.streak == 0 or course.age >= drug.every * 60 * EARLY then
        course.streak = math.min(FULL, math.max(0, course.streak - missed(drug, course)) + 1)
        course.age = 0
    end
end

function Medication.take(p, item, portion)
    local drug, meds = Drugs.get(item), p.state.meds
    if not drug then
        return false
    end
    local course = meds[item] or { streak = 0, age = 0, portion = 0, doses = {} }
    meds[item] = course
    course.portion = course.portion + Numbers.clamp(portion or 1, 0, 1)
    -- A little less than a whole one: the game cuts a cup of tea into parts that do not quite add up.
    if course.portion >= 0.99 then
        course.portion = 0
        addDose(drug, course)
    end
    return true
end

local function age(course, minutes)
    course.age = course.age + minutes
    local left = {}
    for _, dose in ipairs(course.doses) do
        if dose > minutes then
            left[#left + 1] = dose - minutes
        end
    end
    course.doses = left
end

function Medication.step(p, minutes)
    local meds, loads = p.state.meds, {}
    for _, drug in ipairs(Drugs.all()) do
        local course = meds[drug.item]
        if course then
            age(course, minutes)
            for kind, load in pairs(drug.loads) do
                loads[kind] = (loads[kind] or 0) + load * #course.doses
            end
            if missed(drug, course) > FORGOTTEN then
                meds[drug.item] = nil
            end
        end
    end
    p.state.loads = p.seen.isProtected and {} or Loads.apply(p, loads, minutes)
end

-- back: the share of the way a game hour of this course takes back.
function Medication.treatment(p, def)
    local best = { hold = 0, back = 0 }
    for _, drug in ipairs(Drugs.all()) do
        local course = p.state.meds[drug.item]
        if course and isWorking(drug, course) then
            local cure = isInTime(drug, course) and Numbers.at(CURE, course.streak) or 0
            for action, size in pairs(drug.cures) do
                if def.treatedBy[action] then
                    best.hold = math.max(best.hold, Numbers.at(HOLD, course.streak))
                    best.back = math.max(best.back, def.treatedBy[action] * size * cure / drug.every)
                end
            end
        end
    end
    return best
end

function Medication.relief(p, symptom)
    local best = 0
    for _, drug in ipairs(Drugs.all()) do
        local course = p.state.meds[drug.item]
        if course and isInTime(drug, course) then
            best = math.max(best, drug.relief[symptom] or 0)
        end
    end
    return best
end

function Medication.immunityCeiling(p)
    local ceiling = 100
    for _, drug in ipairs(Drugs.all()) do
        local course = p.state.meds[drug.item]
        if course and isWorking(drug, course) then
            ceiling = math.min(ceiling, drug.immunityAtMost or ceiling)
        end
    end
    return ceiling
end

local function debugValues()
    local values = { "-" }
    for _, drug in ipairs(Drugs.all()) do
        values[#values + 1] = drug.item
    end
    return values
end

-- A dose without an item; "-" forgets them all.
local function debugRun(p, value)
    if value == "-" then
        p.state.meds = {}
    else
        Medication.take(p, value, 1)
    end
end

DebugActions.add({ id = "dose", values = debugValues, run = debugRun })

return Medication
