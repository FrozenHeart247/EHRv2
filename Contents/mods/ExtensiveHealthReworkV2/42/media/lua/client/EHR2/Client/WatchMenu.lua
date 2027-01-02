-- The battery of a medical watch in the right-click menu of the inventory.

require "EHR2/Actions/ChangeWatchBattery"
local Watch = require "EHR2/Game/Watch"

local function change(player, watch, battery)
    ISTimedActionQueue.add(EHR2ChangeWatchBattery:new(player, watch, battery))
end

local function addOption(context, player, watch)
    local charge = Watch.chargeOf(watch)
    if charge then
        context:addOption(getText("IGUI_EHR2_Watch_Remove", tostring(Watch.percentOf(charge))), player, change, watch)
        return
    end
    local battery = Watch.batteryOf(player)
    if battery then
        local percent = tostring(Watch.percentOf(battery:getCurrentUsesFloat()))
        context:addOption(getText("IGUI_EHR2_Watch_Insert", percent), player, change, watch, battery)
    else
        context:addOption(getText("IGUI_EHR2_Watch_NoBattery"), nil, nil).notAvailable = true
    end
end

local function fill(playerNum, context, items)
    local player = getSpecificPlayer(playerNum)
    for _, item in ipairs(ISInventoryPane.getActualItems(items)) do
        if Watch.isWatch(item) and player:getInventory():containsRecursive(item) then
            addOption(context, player, item)
            return
        end
    end
end

Events.OnFillInventoryObjectContextMenu.Add(fill)
