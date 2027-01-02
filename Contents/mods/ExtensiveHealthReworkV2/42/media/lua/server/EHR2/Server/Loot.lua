-- Where the items of the mod lie in the world. The game asks for it once, before it builds its loot tables. A saved world
-- brings its own settings only after that, so they are looked at again when it is there.

if isClient() then
    return
end

local Settings = require "EHR2/Game/Settings"

-- A medical watch lies wherever its model, the red digital watch, does. The game has those for the left wrist only; any
-- watch can be moved to the other one.
local LIKE = {
    WristWatch_Left_DigitalRed = "ExtensiveHealth.EHRMedicalWatch_Left",
}

local OURS = {}
for _, name in pairs(LIKE) do
    OURS[name] = true
end

-- The multiplier behind what is in the lists now.
local applied = nil

-- items: { name, chance, name, chance, ... }
local function removeFrom(items)
    for i = #items - 1, 1, -2 do
        if OURS[items[i]] then
            table.remove(items, i + 1)
            table.remove(items, i)
        end
    end
end

local function addTo(items, multiplier)
    for i = 1, #items - 1, 2 do
        local ours = LIKE[items[i]]
        if ours then
            items[#items + 1] = ours
            items[#items + 1] = items[i + 1] * multiplier
        end
    end
end

local function fill()
    applied = Settings.MedicalWatchLootMultiplier
    for _, list in pairs(ProceduralDistributions.list) do
        if list.items then
            removeFrom(list.items)
            if applied > 0 then
                addTo(list.items, applied)
            end
        end
    end
end

-- The same call as in the game's own window for the settings of a running world.
local function refill()
    if Settings.MedicalWatchLootMultiplier ~= applied then
        fill()
        IsoWorld.parseDistributions()
    end
end

Events.OnPreDistributionMerge.Add(fill)
Events.OnInitGlobalModData.Add(refill)
