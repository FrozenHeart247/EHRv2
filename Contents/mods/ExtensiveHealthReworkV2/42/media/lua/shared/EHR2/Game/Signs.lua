-- What others can see and hear of an illness: sneezes, coughs, a line, a fall. The owner of the state decides when.
--
--   Signs.show(patient)              after a step, by the wishes in BodyPlan
--   Signs.say(player, key, name)     a line; name is the key of a text to put into it, optional
--
-- A sneeze and a cough do what the game does in BodyDamage.TriggerSneezeCough: zombies hear them, unless there is a tissue
-- in a hand, which is used up. We cannot call the game's own function: it throws a coin between sneezing and
-- coughing, and in single player it shows the player nothing at all.

local Players = require "EHR2/Game/Players"
local Settings = require "EHR2/Game/Settings"
local Transport = require "EHR2/Game/Transport"

local Signs = {}

-- How far zombies hear it, and how loud it is; the numbers of the game.
local COUGH = { radius = 35, volume = 40 }
local NOISES = { sneeze = { radius = 20, volume = 25 }, cough = COUGH, severeCough = COUGH }
-- Players further away than this see and hear nothing.
local SEEN_FROM = 60

local function isTissue(item)
    return item ~= nil and item:hasTag(ItemTag.MUFFLE_SNEEZE) and item:getCurrentUses() > 0
end

-- True when the character has a tissue in a hand; one of them is gone then.
local function useTissue(player)
    local first, second = player:getPrimaryHandItem(), player:getSecondaryHandItem()
    local tissue = isTissue(first) and first or isTissue(second) and second
    if tissue then
        tissue:UseAndSync()
        return true
    end
    return false
end

local function isNear(player, x, y)
    return math.abs(player:getX() - x) <= SEEN_FROM and math.abs(player:getY() - y) <= SEEN_FROM
end

local function makeNoise(player, kind)
    local x, y, z = player:getX(), player:getY(), player:getZ()
    local isMuffled = useTissue(player)
    local isSilent = kind ~= "sneeze" and not Settings.CoughSoundsEnabled
    if not isMuffled then
        addSound(player, math.floor(x), math.floor(y), math.floor(z), NOISES[kind].radius, NOISES[kind].volume)
    end
    for _, other in ipairs(Players.list()) do
        if isNear(other, x, y) then
            Transport.toClient(other, "noise", { player = player:getPlayerNum(), id = player:getOnlineID(), kind = kind,
                isMuffled = isMuffled, isSilent = isSilent })
        end
    end
end

function Signs.say(player, key, name)
    Transport.toClient(player, "say", { player = player:getPlayerNum(), key = key, name = name })
end

function Signs.show(patient)
    local plan, player = patient.body, patient.player
    for _, kind in ipairs(plan.signs) do
        makeNoise(player, kind)
    end
    -- One line is enough, the latest news matters most.
    if #plan.lines > 0 then
        Signs.say(player, plan.lines[#plan.lines])
    end
    if plan.isFainting then
        Transport.toClient(player, "faint", { player = player:getPlayerNum() })
    end
end

return Signs
