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
    return kind == "cough" and "Cough" or ZombRandFloat(0, 1) < 0.5 and "Sneeze1" or "Sneeze2"
end

local function voiceOf(kind, isMuffled)
    if kind == "cough" then
        return isMuffled and "MuffledCough" or "Cough"
    end
    return isMuffled and "SneezeLight" or "SneezeHeavy"
end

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
    player:Say(getText("IGUI_PlayerText_" .. (message.kind == "cough" and "Cough" or "Sneeze")
        .. (message.isMuffled and "Muffled" or "")))
    player:playerVoiceSound(voiceOf(message.kind, message.isMuffled))
end

return Signs
