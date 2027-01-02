-- Opens the health panel where the game opens its own window: with the health key and with the heart on the left of the
-- screen. One of them stays with the game's window, see Options. Players with a controller always get that one.

require "XpSystem/ISUI/ISCharacterInfoWindow"
require "ISUI/ISEquippedItem"
local Options = require "EHR2/Client/Options"
local VanillaTabs = require "EHR2/Client/Panel/VanillaTabs"
local Window = require "EHR2/Client/Panel/Window"

-- One for each player of this screen.
local windows = {}

-- The heart goes through the same function as the key.
local isHeart = false

local function toggle(playerNum)
    local window = windows[playerNum]
    if window and window.player ~= getSpecificPlayer(playerNum) then
        -- The character has died and this is the next one.
        window:close()
        window = nil
    end
    window = window or Window.create(playerNum)
    windows[playerNum] = window
    if window:isOpen() then
        window:close()
    else
        window:open(not Options.opensSmall())
    end
end

local toggleView, onOptionMouseDown = ISCharacterInfoWindow.toggleView, ISEquippedItem.onOptionMouseDown

function ISCharacterInfoWindow:toggleView(name)
    local isOurs = name == xpSystemText.health and not JoypadState.players[self.playerNum + 1]
        and Options.isPrimary() ~= isHeart
    if isOurs then
        toggle(self.playerNum)
    else
        toggleView(self, name)
    end
end

function ISEquippedItem:onOptionMouseDown(button, x, y)
    isHeart = button.internal == "HEALTH"
    onOptionMouseDown(self, button, x, y)
    isHeart = false
end

local function onClothingUpdated(character)
    for _, window in pairs(windows) do
        if window.player == character then
            VanillaTabs.refresh(window)
        end
    end
end

-- The game puts only its own windows back onto a smaller screen.
local function onResolutionChange()
    for _, window in pairs(windows) do
        window:fit()
    end
end

Events.OnClothingUpdated.Add(onClothingUpdated)
Events.OnResolutionChange.Add(onResolutionChange)
