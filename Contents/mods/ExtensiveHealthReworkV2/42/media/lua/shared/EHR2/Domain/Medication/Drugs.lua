-- Every drug the mod knows. The files in Medication/List call Drugs.add when they are loaded; nothing else names a drug.
--
--   Drugs.add({
--       item = "ExtensiveHealth.ColdFluTablets",   the full type of the item; its tooltip is Tooltip_EHR2_<name>
--       every = 3.5,                               game hours between two doses
--       cures = { cold_remedy = 1 },               its action and the size of a dose: 0.6 is a weak, homemade drug.
--                                                  Which disease yields to an action is written in the disease
--       relief = { fever = 0.35 },                 how much of a symptom a dose takes away while it works
--       loads = { liver = 1 },                     what it costs the body, see Medication/Loads
--       immunityAtMost = 35,                       the immunity goes no higher while it works
--       isHomemade = true,                         without a label: neither its tooltip nor the panel tell its numbers
--   })
--   Drugs.get(item)        nil for an unknown one
--   Drugs.all()            sorted by item

local Drugs = {}

local known, sorted = {}, {}

local function isBefore(a, b)
    return a.item < b.item
end

function Drugs.add(drug)
    if type(drug.item) ~= "string" or known[drug.item] then
        error("drug " .. tostring(drug.item) .. " needs an item of its own")
    end
    if type(drug.every) ~= "number" or drug.every <= 0 then
        error("drug " .. drug.item .. " needs the time between two doses")
    end
    for _, name in ipairs({ "cures", "relief", "loads" }) do
        drug[name] = drug[name] or {}
    end
    known[drug.item] = drug
    sorted[#sorted + 1] = drug
    table.sort(sorted, isBefore)
    return drug
end

function Drugs.get(item)
    return known[item]
end

function Drugs.all()
    return sorted
end

return Drugs
