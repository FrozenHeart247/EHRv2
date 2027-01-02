-- Every disease the mod knows. A disease is one file in this folder that calls Registry.add when it is loaded, and its
-- texts; nothing else in the mod names it.
--
--   Registry.add({
--       id = "pneumonia",                      texts: IGUI_EHR2_Condition_<id>
--       setting = "PneumoniaEnabled",          the sandbox setting that turns it off
--       kind = "deadly",                       grows to the end and kills; or "light": the body turns it by itself
--       hours = { 120, 216 },                  from the first moment to the end, when nobody treats it
--       stages = {                             two or more, in order; the shares add up to 1
--           { share = 0.1, hidden = true },
--           { share = 0.9, cough = 2, fever = 38 },     symptoms, see Conditions/Symptoms
--       },
--       health = { { 0.3, 100 }, { 1, 0 } },   deadly only: the highest overall health on the way
--       treatedBy = { antibiotic = 0.08 },     what one full dose of a drug with this action takes back of the way
--       pressure = 25,                         how much it lowers the immunity
--       learnedAt = 3,                         the First Aid level that teaches it
--       lookalikes = { "common_cold" },        can be taken for these, and these for it
--       follows = { common_cold = 0.35 },      comes after a light disease at this chance, see Conditions/Engine
--       notWith = { "pneumonia" },             is not caught while the character has one of these
--   })
--   Registry.get(id)        nil for an unknown one
--   Registry.all()          sorted by id
--   Registry.problems()     mistakes in the links between diseases, for the tests

local Registry = {}

local known, sorted = {}, {}

local KINDS = { deadly = true, light = true }

local function fail(def, text)
    error("disease " .. tostring(def.id) .. ": " .. text)
end

local function checkStages(def)
    local sum = 0
    for _, stage in ipairs(def.stages) do
        sum = sum + stage.share
    end
    if #def.stages < 2 then
        fail(def, "needs two stages or more")
    end
    if math.abs(sum - 1) > 0.0001 then
        fail(def, "the shares of the stages add up to " .. sum .. " instead of 1")
    end
end

local function isBefore(a, b)
    return a.id < b.id
end

function Registry.add(def)
    if type(def.id) ~= "string" or known[def.id] then
        fail(def, "needs an id of its own")
    end
    if not KINDS[def.kind] then
        fail(def, "unknown kind " .. tostring(def.kind))
    end
    if (def.kind == "deadly") ~= (def.health ~= nil) then
        fail(def, "only a deadly disease has health, and it needs it")
    end
    checkStages(def)
    for _, name in ipairs({ "treatedBy", "lookalikes", "follows", "notWith" }) do
        def[name] = def[name] or {}
    end
    known[def.id] = def
    sorted[#sorted + 1] = def
    table.sort(sorted, isBefore)
    return def
end

function Registry.get(id)
    return known[id]
end

function Registry.all()
    return sorted
end

-- Both directions: a disease only names those that were there before it.
function Registry.lookalikes(id)
    local found, list = {}, {}
    for _, name in ipairs(known[id].lookalikes) do
        found[name] = true
    end
    for _, other in ipairs(sorted) do
        for _, name in ipairs(other.lookalikes) do
            if name == id then
                found[other.id] = true
            end
        end
        if found[other.id] then
            list[#list + 1] = other.id
        end
    end
    return list
end

function Registry.problems()
    local problems = {}
    local function check(def, name)
        if not known[name] then
            problems[#problems + 1] = def.id .. " names an unknown disease " .. tostring(name)
        end
    end
    for _, def in ipairs(sorted) do
        for _, name in ipairs(def.lookalikes) do
            check(def, name)
        end
        for _, name in ipairs(def.notWith) do
            check(def, name)
        end
        for name in pairs(def.follows) do
            check(def, name)
        end
    end
    return problems
end

return Registry
