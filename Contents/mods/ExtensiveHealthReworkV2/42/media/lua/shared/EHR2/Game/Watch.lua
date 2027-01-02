-- The medical watch: a vanilla wrist watch with a battery of its own, which shows its wearer how much blood they have.
-- Only the owner of the state changes a watch; the clients get its modData from the game.
--
--   Watch.isWatch(item)
--   Watch.worn(player)                 the medical watch on a wrist, one that works first, or nil
--   Watch.chargeOf(item)               0 to 1, or nil when there is no battery in it
--   Watch.percentOf(charge)            for texts; a full battery is a little more than 1 in the game
--   Watch.drain(player, item, hours)   after this many game hours on the wrist
--   Watch.insert(player, item, battery)     false when it cannot be done
--   Watch.remove(player, item)              the battery goes into the inventory; false when there is none
--   Watch.batteryOf(player)            the fullest battery the character has on them, or nil
--   Watch.seesTime(player)             true when anything on a wrist or in a hand shows the time

local Watch = { BATTERY = "Base.Battery", HOURS = 24 * 7 }

local WATCHES = { ["ExtensiveHealth.EHRMedicalWatch_Left"] = true, ["ExtensiveHealth.EHRMedicalWatch_Right"] = true }

-- item:getModData().EHR2_Charge: 0 to 1, EMPTY without a battery, nil in a watch nobody has touched yet.
local EMPTY = -1

function Watch.isWatch(item)
    return WATCHES[item:getFullType()] == true
end

function Watch.chargeOf(item)
    local charge = item:getModData().EHR2_Charge or 1
    return charge ~= EMPTY and charge or nil
end

local function onWrist(player, place)
    local item = player:getWornItem(place)
    return item and Watch.isWatch(item) and item or nil
end

function Watch.worn(player)
    local left, right = onWrist(player, ItemBodyLocation.LEFT_WRIST), onWrist(player, ItemBodyLocation.RIGHT_WRIST)
    if left and right and (Watch.chargeOf(right) or 0) > (Watch.chargeOf(left) or 0) then
        return right
    end
    return left or right
end

-- The game shows its clock for everything that can ring and is worn or held.
local function showsTime(item)
    if not item or not (instanceof(item, "AlarmClockClothing") or instanceof(item, "AlarmClock")) then
        return false
    end
    return not Watch.isWatch(item) or (Watch.chargeOf(item) or 0) > 0
end

function Watch.seesTime(player)
    return showsTime(player:getWornItem(ItemBodyLocation.LEFT_WRIST))
        or showsTime(player:getWornItem(ItemBodyLocation.RIGHT_WRIST))
        or showsTime(player:getPrimaryHandItem()) or showsTime(player:getSecondaryHandItem())
end

function Watch.percentOf(charge)
    return math.min(100, math.ceil(charge * 100))
end

-- Without power nothing rings.
local function silence(item)
    if item:isAlarmSet() then
        item:setAlarmSet(false)
        item:syncAlarmClock()
    end
end

function Watch.drain(player, item, hours)
    local charge = Watch.chargeOf(item)
    if not charge or charge == 0 then
        return
    end
    local left = math.max(0, charge - hours / Watch.HOURS)
    item:getModData().EHR2_Charge = left
    if left == 0 then
        silence(item)
    end
    if Watch.percentOf(left) ~= Watch.percentOf(charge) then
        syncItemModData(player, item)
    end
end

function Watch.insert(player, item, battery)
    local charge = battery:getCurrentUsesFloat()
    if Watch.chargeOf(item) or battery:getFullType() ~= Watch.BATTERY or charge <= 0 then
        return false
    end
    local container = battery:getContainer()
    container:Remove(battery)
    sendRemoveItemFromContainer(container, battery)
    item:getModData().EHR2_Charge = math.min(1, charge)
    syncItemModData(player, item)
    return true
end

function Watch.remove(player, item)
    local charge = Watch.chargeOf(item)
    if not charge then
        return false
    end
    item:getModData().EHR2_Charge = EMPTY
    silence(item)
    syncItemModData(player, item)
    local inventory = player:getInventory()
    local battery = inventory:AddItem(Watch.BATTERY)
    battery:setCurrentUsesFloat(charge)
    sendAddItemToContainer(inventory, battery)
    return true
end

function Watch.batteryOf(player)
    local batteries, best, most = player:getInventory():getAllTypeRecurse(Watch.BATTERY), nil, 0
    for i = 0, batteries:size() - 1 do
        local charge = batteries:get(i):getCurrentUsesFloat()
        if charge > most then
            best, most = batteries:get(i), charge
        end
    end
    return best
end

return Watch
