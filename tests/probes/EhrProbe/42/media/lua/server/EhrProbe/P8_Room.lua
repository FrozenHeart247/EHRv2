-- Probe 8: a room colder than the game believes against the same cold outdoors, on a real body, naked and dressed. And
-- whether the moodles stay calm while the mod leads the body temperature, and the fever gives way to the frost.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Body = require "EhrProbe/Body"
local State = require "EhrProbe/State"
local Air = require "EHR2/Game/Air"
local Engine = require "EHR2/Domain/Conditions/Engine"
local Players = require "EHR2/Game/Players"
local Runtime = require "EHR2/Server/Runtime"

local SECONDS, PARTS = 60, 4
local CLOTHES = { "Base.Jacket_Padded", "Base.Trousers_Denim", "Base.Shoes_ArmyBoots" }

-- Fed, dry and well, and as warm as in every other round.
local function prepare(player)
    local state = State.living(player)
    state.conditions, state.meds, state.exposure.cold = {}, {}, 0
    for _, name in ipairs({ "HUNGER", "THIRST", "FATIGUE", "WETNESS" }) do
        player:getStats():set(CharacterStat[name], 0)
    end
    player:getStats():set(CharacterStat.ENDURANCE, 1)
    Body.weather(30)
    local function isWarm()
        return Body.core(player) > 36.9
    end
    -- At the low frame rate of a server the body warms up half as fast.
    Script.waitFor(isWarm, 240)
end

-- The place of the addon's rooms: the same provider, another answer. nil takes the room away.
local function setRoom(celsius)
    local function sample()
        return celsius and { airC = celsius, indoors = true } or nil
    end
    Air.provide(Air.source(), { sample = sample })
end

-- Counts how often a moodle changes its level until the returned function is called.
local function countTurns(player, moodle)
    local level, turns = player:getMoodles():getMoodleLevel(moodle), 0
    local function look()
        local now = player:getMoodles():getMoodleLevel(moodle)
        level, turns = now, turns + (now ~= level and 1 or 0)
    end
    local stop = Script.everyTick(look)
    return function()
        stop()
        return turns
    end
end

-- How much the body has lost after every part of the time.
local function coolDown(player, celsius, roomC)
    prepare(player)
    Body.weather(celsius)
    setRoom(roomC)
    Script.seconds(1)
    local began, lost, words = Body.core(player), {}, {}
    -- A body that begins colder loses less, and then the two rounds cannot be compared.
    Out.check("p8.start", began > 36.8, "the round begins at %.2f C", began)
    local turnsSoFar = countTurns(player, MoodleType.HYPOTHERMIA)
    for i = 1, PARTS do
        Script.seconds(SECONDS / PARTS)
        lost[i] = began - Body.core(player)
        words[i] = string.format("%.2f", lost[i])
    end
    setRoom(nil)
    return lost, string.format("%.2f: -%s", began, table.concat(words, " -")), turnsSoFar()
end

local function dress(player)
    local inventory = player:getInventory()
    for _, name in ipairs(CLOTHES) do
        local item = inventory:AddItem(name)
        if isServer() then
            sendAddItemToContainer(inventory, item)
        end
        player:setWornItem(item:getBodyLocation(), item)
    end
end

local function describe(player)
    local thermo, warmth, wetness = Body.thermo(player), 0, 0
    for i = 0, thermo:getNodeSize() - 1 do
        local node = thermo:getNode(i)
        warmth = warmth + node:getInsulation() * node:getSkinSurface()
        wetness = wetness + node:getBodyWetness() * node:getSkinSurface()
    end
    Out.info("p8.body", "insulation %.2f, wetness %.2f, %.2f units in a tick, the game's chill %.2f", warmth, wetness,
        getGameTime():getMultiplier(), thermo:getCatchAColdDelta())
end

-- believedC: what the game takes for the air of the house. Returns what the body has lost outdoors after every part of the
-- time.
local function compare(player, name, frostC, believedC)
    local outdoors, realWords, realTurns = coolDown(player, frostC)
    describe(player)
    local inRoom, roomWords, roomTurns = coolDown(player, believedC, frostC)
    local real, room = outdoors[PARTS], inRoom[PARTS]
    Out.check("p8." .. name, math.abs(room - real) < math.max(0.1, 0.15 * real) and roomTurns <= realTurns + 4,
        "degrees lost in %d s: outdoors at %d C %s | in a room of %d C that the game takes for %d C %s | the moodle "
        .. "changed %d and %d times", SECONDS, frostC, realWords, frostC, believedC, roomWords, realTurns, roomTurns)
    return outdoors
end

-- healthy: what the same body in the same clothes has lost in the frost without the disease. A hot body loses more.
local function fever(player, healthy)
    prepare(player)
    Body.weather(22)
    local patient = Runtime.patient(Players.key(player))
    Engine.catch(patient, "pneumonia").at = 0.5
    Script.seconds(40)
    local turnsSoFar = countTurns(player, MoodleType.HYPERTHERMIA)
    Script.seconds(20)
    local turns, core = turnsSoFar(), Body.core(player)
    Out.check("p8.fever", math.abs(core - 39) < 0.25 and turns <= 2, "%.2f C, the moodle changed %d times in 20 s", core,
        turns)
    Body.weather(-10)
    Script.seconds(SECONDS / PARTS * 3)
    local lost, warmth = core - Body.core(player), patient.stats.warmth
    Out.check("p8.fever_in_frost", not warmth and lost >= healthy[3], "lost in %d s at -10 C: %.2f, a healthy one %.2f, "
        .. "the fever holds the body at: %s", SECONDS / PARTS * 3, lost, healthy[3], tostring(warmth))
end

local function probe(player)
    Body.goOutdoors(player)
    compare(player, "naked", -10, 22)
    dress(player)
    fever(player, compare(player, "dressed", -10, 22))
    prepare(player)
    Body.weather(22)
end

return probe
