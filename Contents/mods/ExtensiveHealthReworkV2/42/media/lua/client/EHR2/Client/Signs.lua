-- What the player sees and hears of an illness: lines, sneezes, coughs. The owner of the state decides when.
--
--   Signs.say, Signs.noise       handlers of messages, see Client/Main

local Env = require "EHR2/Game/Env"

local Signs = {}

-- The server tells every player nearby, and two of them can sit at this screen: the same noise comes twice then.
local SAME_NOISE = 1
local heardAt = {}

function Signs.say(message)
    local player = getSpecificPlayer(message.player)
    if player and not player:isAsleep() then
        local name = message.name and getText(message.name)
        player:Say(name and getText(message.key, name) or getText(message.key))
    end
end

-- A sneeze has two animations.
local function animationOf(kind)
    return kind ~= "sneeze" and "Cough" or ZombRandFloat(0, 1) < 0.5 and "Sneeze1" or "Sneeze2"
end

-- Voices of the game, and one of ours, see scripts/EHR2_Sounds.txt.
local VOICES = {
    sneeze = { open = "SneezeHeavy", muffled = "SneezeLight" },
    cough = { open = "Cough", muffled = "MuffledCough" },
    severeCough = { open = "EhrSevereCough", muffled = "MuffledCough" },
}

-- As the game itself plays the sneeze of another player, see SneezeCoughPacket.
function Signs.noise(message)
    local player, now = nil, getTimestampMs() / 1000
    if Env.role() == "client" then
        player = getPlayerByOnlineID(message.id)
    else
        player = getSpecificPlayer(message.player)
    end
    if not player or now - (heardAt[player] or -SAME_NOISE) < SAME_NOISE then
        return
    end
    heardAt = { [player] = now }
    if player:isLocalPlayer() then
        player:setVariable("Ext", animationOf(message.kind))
        player:reportEvent("EventDoExt")
    end
    player:Say(getText("IGUI_PlayerText_" .. (message.kind == "sneeze" and "Sneeze" or "Cough")
        .. (message.isMuffled and "Muffled" or "")))
    if not message.isSilent then
        player:playerVoiceSound(VOICES[message.kind][message.isMuffled and "muffled" or "open"])
    end
end

return Signs
