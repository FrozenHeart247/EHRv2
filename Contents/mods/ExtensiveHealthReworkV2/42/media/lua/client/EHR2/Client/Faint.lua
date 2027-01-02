-- A player who lies unconscious. It is the game's own sleep, see ISSleepDialog and the sleep menu, with two differences:
-- nothing that was being done goes on, and the player cannot get up by pressing a key.
--
--   Faint.start, Faint.wake     handlers of messages, see Client/Main
--   Faint.step()                every tick
--
-- In single player it lasts a game hour while the time runs fast. On a server and on a split screen the time does not run
-- faster while others are awake. A game hour is minutes of real time there, so some real seconds are enough.

local Env = require "EHR2/Game/Env"

local Faint = {}

local HOURS, SECONDS = 1, 15

-- A key that was down so short a time ago is what has woken the player, and then they fall asleep again after a moment;
-- both in real seconds. Every time the game wakes somebody it tells the server, so it should not happen in every frame.
local JUST_NOW, MOMENT = 0.2, 0.5

-- By player number: { timeOfDay, isReal, endsAt = real seconds or world hours, pressedAt, isWokenByKey, sleepsAt }.
local lying = {}

local function realSeconds()
    return getTimestampMs() / 1000
end

local function clock(isReal)
    return isReal and realSeconds() or getGameTime():getWorldAgeHours()
end

-- With others around the time goes on as usual, and the game wakes whoever moves or aims. Alone at the computer neither
-- is so.
local function areOthersHere()
    return Env.role() == "client" or getNumActivePlayers() > 1
end

-- Keeps the keys for walking from waking them, and between two falls they can do nothing either. The game takes this back
-- by itself: when a blow or a stumble ends and when the map is closed.
local function hold(player)
    player:setBlockMovement(true)
    player:setBannedAttacking(true)
end

local function layDown(num, player)
    player:setForceWakeUpTime(lying[num].timeOfDay)
    player:setAsleepTime(0)
    player:setAsleep(true)
    if Env.role() ~= "client" then
        getSleepingEvent():setPlayerFallAsleep(player, HOURS)
        if IsoPlayer.allPlayersAsleep() then
            UIManager.getSpeedControls():SetCurrentGameSpeed(3)
        end
    end
    UIManager.setFadeBeforeUI(num, true)
    UIManager.FadeOut(num, 1)
end

local function getUp(num, player)
    lying[num] = nil
    if player then
        player:setBlockMovement(false)
        player:setBannedAttacking(false)
        player:forceAwake()
    end
end

function Faint.start(message)
    local num, player = message.player, getSpecificPlayer(message.player)
    if not player or player:isAsleep() or player:isDead() then
        return
    end
    ISTimedActionQueue.clear(player)
    hold(player)
    -- Otherwise the bed of the last night decides how they feel afterwards.
    player:setBedType("averageBed")
    local isReal = areOthersHere()
    lying[num] = {
        timeOfDay = (getGameTime():getTimeOfDay() + HOURS) % 24,
        isReal = isReal,
        endsAt = clock(isReal) + (isReal and SECONDS or HOURS),
    }
    layDown(num, player)
end

function Faint.wake(message)
    local player = getSpecificPlayer(message.player)
    if lying[message.player] then
        getUp(message.player, player)
    elseif player then
        player:forceAwake()
    end
end

-- A bite or a noise wakes the character as it wakes a sleeper, only the keys do not count.
local function watch(num, player, faint)
    local now = realSeconds()
    -- When the game has just let go of the player, a key for walking may have done it as well.
    if player:pressedAim() or not player:isBlockMovement() then
        faint.pressedAt = now
    end
    hold(player)
    if player:isAsleep() then
        return
    end
    if areOthersHere() and now - (faint.pressedAt or 0) < JUST_NOW then
        faint.isWokenByKey = true
    end
    -- Nobody lies down again in front of a zombie, whatever key is down.
    if not faint.isWokenByKey or player:getSurroundingAttackingZombies() > 0 then
        getUp(num, player)
    elseif now >= (faint.sleepsAt or 0) then
        faint.isWokenByKey, faint.sleepsAt = nil, now + MOMENT
        layDown(num, player)
    end
end

function Faint.step()
    for num, faint in pairs(lying) do
        local player = getSpecificPlayer(num)
        if not player or player:isDead() or clock(faint.isReal) >= faint.endsAt then
            getUp(num, player)
        else
            watch(num, player, faint)
        end
    end
end

return Faint
