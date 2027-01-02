-- What a character carries and wears: batteries, watches, clothes.
--
--   local battery = Items.battery(0.5)                      kind: another full type than Base.Battery
--   local watch = Items.watch("Left", 0.5)                  a medical one; charge nil: untouched, -1: no battery
--   local clock = Items.watch("Left", nil, "Base.WristWatch_Left_DigitalRed")
--   watch.facts.rings = true                                its alarm is set
--   anna.facts.items[1] = battery                           in the inventory
--   anna.facts.onWrist.LEFT_WRIST = watch                   on the character, and in the inventory too
--   anna.facts.inHand = Items.alarm()                       in a hand, see support/Game
--   game.itemMessages                                       what the server tells about items: { what, item }

local Stub = require "support/Stub"

local Items = {}

-- As in the item scripts of the game: one use of a battery.
local USE = 0.007

-- The game keeps whole uses only.
local function newUses(item, charge)
    item.facts.uses = math.floor(charge / USE + 0.5)
end

function Items.battery(charge, kind)
    local item = nil
    item = Stub.new("zombie.inventory.types.DrainableComboItem", {
        getFullType = function() return kind or "Base.Battery" end,
        getCurrentUsesFloat = function() return item.facts.uses * USE end,
        setCurrentUsesFloat = function(_, value) newUses(item, math.min(1, value)) end,
        getContainer = function() return item.facts.container end,
    })
    item.facts = {}
    newUses(item, charge)
    return item
end

function Items.watch(side, charge, kind)
    local item, modData = nil, { EHR2_Charge = charge }
    item = Stub.new("zombie.inventory.types.AlarmClockClothing", {
        getFullType = function() return kind or "ExtensiveHealth.EHRMedicalWatch_" .. side end,
        getModData = function() return modData end,
        isAlarmSet = function() return item.facts.rings == true end,
        setAlarmSet = function(_, value) item.facts.rings = value end,
        syncAlarmClock = function() item.facts.alarmSent = true end,
        getContainer = function() return item.facts.container end,
    })
    item.facts = {}
    return item
end

function Items.alarm()
    return Stub.new("zombie.inventory.types.AlarmClock", { getFullType = function() return "Base.AlarmClock2" end })
end

local function newClothing(name)
    local place = Stub.new("zombie.scripting.objects.ItemBodyLocation", {})
    return Stub.new("zombie.inventory.types.Clothing", {
        getFullType = function() return name end,
        getBodyLocation = function() return place end,
    })
end

local function indexOf(list, item)
    for i, other in ipairs(list) do
        if other == item then
            return i
        end
    end
    return nil
end

local function newInventory(facts)
    local inventory = nil
    local function own(item)
        if item.facts then
            item.facts.container = inventory
        end
        return item
    end
    local function find(kind)
        local found = {}
        for _, item in ipairs(facts.items) do
            if item:getFullType() == kind then
                found[#found + 1] = own(item)
            end
        end
        return found
    end
    inventory = Stub.new("zombie.inventory.ItemContainer", {
        AddItem = function(_, name)
            local side = name:match("EHRMedicalWatch_(%a+)$")
            local item = side and Items.watch(side) or name == "Base.Battery" and Items.battery(1) or newClothing(name)
            facts.items[#facts.items + 1] = own(item)
            return item
        end,
        Remove = function(_, item)
            own(item).facts.container = nil
            table.remove(facts.items, indexOf(facts.items, item))
        end,
        containsRecursive = function(_, item)
            return indexOf(facts.items, own(item)) ~= nil or item == facts.onWrist.LEFT_WRIST
                or item == facts.onWrist.RIGHT_WRIST
        end,
        getAllTypeRecurse = function(_, kind) return Stub.newList(find(kind)) end,
        getFirstTypeRecurse = function(_, kind) return find(kind)[1] end,
        getCountTypeRecurse = function(_, kind) return #find(kind) end,
    })
    return inventory
end

-- worn: what was put on, by full type.
function Items.addTo(methods, facts)
    facts.worn, facts.items, facts.onWrist = {}, facts.items or {}, facts.onWrist or {}
    local inventory = newInventory(facts)
    methods.getInventory = function() return inventory end
    methods.setWornItem = function(_, _, item) facts.worn[#facts.worn + 1] = item:getFullType() end
    methods.getWornItem = function(_, place) return facts.onWrist[place.name] end
end

local function actualItems(items)
    return items
end

function Items.install(env, game, newConstants)
    game.itemMessages = {}
    local function message(what)
        return function(_, item)
            game.itemMessages[#game.itemMessages + 1] = { what = what, item = item }
        end
    end
    env.ItemBodyLocation = newConstants("zombie.scripting.objects.ItemBodyLocation")
    env.syncItemModData = message("modData")
    env.sendAddItemToContainer = message("added")
    env.sendRemoveItemFromContainer = message("removed")
    env.instanceof = function(object, name)
        return (Stub.classOf(object) or ""):match("[%w_]+$") == name
    end
    env.ISInventoryPane = { getActualItems = actualItems }
end

return Items
