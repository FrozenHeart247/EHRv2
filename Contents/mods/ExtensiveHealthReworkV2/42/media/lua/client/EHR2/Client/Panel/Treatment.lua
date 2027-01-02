-- Treating a part of the body with the game's own menu and its own actions: the panel only says for which part.
--
--   Treatment.showMenu(panel, part, x, y)        x, y: in the panel
--   Treatment.drop(panel, part)                  what the mouse drags from the inventory

require "XpSystem/ISUI/ISHealthPanel"

local Treatment = {}

-- The handlers of the game ask its health window for these few things. Everything else they use works without a window.
local Window = setmetatable({}, { __index = ISHealthPanel })
Window.__index = Window

function Window:getAbsoluteX()
    return self.panel:getAbsoluteX()
end

function Window:getAbsoluteY()
    return self.panel:getAbsoluteY()
end

function Window:toString()
    return "EHR2HealthPanel"
end

local function windowOf(panel)
    return setmetatable({ panel = panel, character = panel.player, playerNum = panel.playerNum, actions = {} }, Window)
end

local function partOf(panel, name)
    return panel.player:getBodyDamage():getBodyPart(BodyPartType[name])
end

-- The game does not treat anybody while it is paused, except in debug mode.
function Treatment.isPossible()
    return getGameSpeed() ~= 0 or isDebugEnabled()
end

function Treatment.showMenu(panel, part, x, y)
    if Treatment.isPossible() then
        windowOf(panel):doBodyPartContextMenu(partOf(panel, part), x, y)
    end
end

function Treatment.drop(panel, part)
    if ISMouseDrag.dragging and Treatment.isPossible() then
        windowOf(panel):dropItemsOnBodyPart(partOf(panel, part), ISInventoryPane.getActualItems(ISMouseDrag.dragging))
    end
end

return Treatment
