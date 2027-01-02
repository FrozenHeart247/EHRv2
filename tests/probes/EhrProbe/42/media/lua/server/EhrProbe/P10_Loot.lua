-- Probe 10: medical watches in the loot, as often as the setting of this world says. Runs in a new world and again after
-- loading it: then the game builds its loot tables before it knows the settings of the save.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"

local WATCH, MODEL = "EHRMedicalWatch_Left", "WristWatch_Left_DigitalRed"
-- With fewer the numbers scatter more than the check allows.
local ROLLS = 2000

-- The room and the kind of container where the game takes this list from.
local function placeOf(list)
    for room, containers in pairs(SuburbsDistributions) do
        for container, rules in pairs(type(containers) == "table" and containers or {}) do
            for _, entry in ipairs(type(rules) == "table" and rules.procList or {}) do
                if entry.name == list then
                    return room, container
                end
            end
        end
    end
    return nil
end

-- The same calls as in the game's own window for testing the loot.
local function roll(player, list)
    local room, container = placeOf(list)
    local rules = room and ItemPickerJava.getItemContainer(room, container, list, false)
    local ours, models = 0, 0
    if not rules then
        return ours, models
    end
    local box = instanceItem("Base.Bag_Schoolbag"):getInventory()
    for _ = 1, ROLLS do
        ItemPickerJava.doRollItem(rules, box, 1, player, true, nil)
        ours, models = ours + box:getCountType(WATCH), models + box:getCountType(MODEL)
        box:removeAllItems()
    end
    return ours, models
end

local function probe(player)
    local wanted = SandboxVars.ExtensiveHealthRework.MedicalWatchLootMultiplier
    for _, list in ipairs({ "DepartmentStoreWatches", "JewelryWrist" }) do
        local ours, models = roll(player, list)
        Out.check("p10." .. list, models > 20 and math.abs(ours / models / wanted - 1) < 0.35,
            "the setting is %s; in %s rolls %s medical watches, %s digital red ones", tostring(wanted), tostring(ROLLS),
            tostring(ours), tostring(models))
    end
end

return probe
