-- The right-click menu on the world: looking at oneself when something is wrong, and the debug menu.

require "EHR2/Actions/ExamineSelf"
local DebugActions = require "EHR2/Core/DebugActions"
local Access = require "EHR2/Game/Access"
local Transport = require "EHR2/Game/Transport"
local DebugWindow = require "EHR2/Client/DebugWindow"
local Mirror = require "EHR2/Client/Mirror"

local function examine(player)
    ISTimedActionQueue.add(EHR2ExamineSelf:new(player))
end

local function run(player, action, value)
    Transport.toServer(player, "debug.run", { id = action.id, value = value })
end

local function addDebug(player, context)
    local option = context:addDebugOption(getText("IGUI_EHR2_Debug"), nil, nil)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(option, menu)
    menu:addOption(getText("IGUI_EHR2_Debug_Window"), player, DebugWindow.open)
    for _, action in ipairs(DebugActions.all()) do
        local values = ISContextMenu:getNew(menu)
        menu:addSubMenu(menu:addOption(getText(DebugActions.textKey(action)), nil, nil), values)
        for _, value in ipairs(action.values()) do
            values:addOption(value, player, run, action, value)
        end
    end
end

local function fill(playerNum, context, _, isTest)
    local player, known = getSpecificPlayer(playerNum), Mirror.of(playerNum)
    if isTest or not player or player:isDead() or not known then
        return
    end
    if #known.conditions > 0 and not player:getVehicle() then
        context:addOption(getText("IGUI_EHR2_ExamineSelf"), player, examine)
    end
    if Access.mayDebug(player) then
        addDebug(player, context)
    end
end

Events.OnFillWorldObjectContextMenu.Add(fill)
