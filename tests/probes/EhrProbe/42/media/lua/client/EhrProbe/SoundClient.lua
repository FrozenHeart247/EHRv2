-- Listens to the voice of the player's own character.

local Link = require "EhrProbe/Link"

local VOICES = { "SneezeHeavy", "SneezeLight", "Cough", "MuffledCough", "EhrSevereCough" }

-- voice = in how many frames it was heard; nil when nobody listens
local heard = nil

function Link.handlers.listen(_, answer)
    heard = {}
    answer(true)
end

function Link.handlers.heard(_, answer)
    local list = {}
    for _, voice in ipairs(VOICES) do
        if heard[voice] then
            list[#list + 1] = voice .. " " .. heard[voice]
        end
    end
    heard = nil
    answer(#list > 0 and table.concat(list, ", ") or "nothing")
end

local function onTick()
    if not heard then
        return
    end
    local player = getPlayer()
    local prefix = player:getDescriptor():getVoicePrefix()
    for _, voice in ipairs(VOICES) do
        if player:getEmitter():isPlaying(prefix .. voice) then
            heard[voice] = (heard[voice] or 0) + 1
        end
    end
end

Events.OnTick.Add(onTick)
