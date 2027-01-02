-- Medicine from the game's point of view. The items of the mod, and the game's own antibiotics, name this function in
-- their scripts (OnEat), so a pill is taken through the usual menu and the usual actions, a tea is drunk like any tea,
-- and the game itself carries it out on the right side and takes the pill away.

local Deeds = require "EHR2/Game/Deeds"
local Env = require "EHR2/Game/Env"

EHR2Items = {}

-- A client can tell the server that it eats some food, and the game believes it without looking. Food that lies nowhere
-- was made up. Pills are only ever taken by the server itself.
local function isMadeUp(item)
    return Env.role() == "server" and item:IsFood() and not item:getContainer() and not item:getWorldItem()
end

-- part: how much of the food was eaten, nil for a pill.
function EHR2Items.take(item, character, part)
    if isMadeUp(item) then
        return
    end
    Deeds.tell(character, "take", { item = item:getFullType(), portion = part or 1 })
end

-- Two properties of a vanilla item, the rest of it stays as it is.
local antibiotics = getScriptManager():getItem("Base.Antibiotics")
antibiotics:DoParam("OnEat = EHR2Items.take")
antibiotics:DoParam("Tooltip = Tooltip_EHR2_Antibiotics")

return EHR2Items
