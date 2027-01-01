-- The part of the running game that the simulation sees: players, their bodies, time, the sandbox settings and the
-- global ModData. Every object is checked against the real class, see Stub.
--
--   local game = Game.new()
--   local anna = game:newPlayer({ username = "anna" })      also: num, steamId, forename, surname, hours
--   game.players = { anna }
--   game:install(env)                                       puts the game's functions into a mod's globals
--   game:play(world, 60, 30)                                60 real seconds at 30 fps
--
--   anna.facts.hours, .isDead, .isGod, .isAsleep, .modData
--   anna.facts.stats.ENDURANCE
--   anna.facts.parts.Head = { pain, stiffness, bleeding, bandaged, wound }
--                                                           bleeding: its strength or nil
--                                                           wound: one or more of WOUNDS, such as "cut deep"
--   anna.facts.wakings                                      how often the game was asked to wake a sleeping player
--   game.minutesPerDay                                      90 as usual, so a game minute takes 3.75 real seconds
--   game.onSave = function() end                            where the game saves a single-player world, in every frame
--   game.isBodyAlive = true                                 pain, stiffness and bleeding fade
--   game.sent                                               messages to the other side: { player, command, args }
--   game.settings.BloodLossMultiplier                       the sandbox settings

local Stub = require "support/Stub"
local Options = require "support/Options"

local Game = {}
Game.__index = Game


local BODY = "zombie.characters.BodyDamage."
local WOUNDS = {
    deep = "isDeepWounded", bullet = "haveBullet", glass = "haveGlass", cut = "isCut", bite = "bitten",
    scratch = "scratched",
}

-- The fields of a body part are 32-bit in the game, and some have limits.
local function field(value, max)
    return host.float32(math.max(0, math.min(max or math.huge, value)))
end

local function complete(part)
    part.pain, part.stiffness = part.pain or 0, part.stiffness or 0
    return part
end

-- What the game itself does to a body in one tick, see BodyPart.DamageUpdate.
local function age(part, multiplier)
    complete(part)
    part.pain = field(part.pain - 0.005 * multiplier)
    part.stiffness = field(part.stiffness - 0.002 * multiplier, 100)
    if part.bleeding then
        part.bleeding = part.bleeding > 0.00002 * multiplier and field(part.bleeding - 0.00002 * multiplier) or nil
    end
end

function Game.new()
    return setmetatable({
        players = {}, minute = 0, minutesPerDay = 90, milliseconds = 0, speed = 1, multiplier = 4.8, globalModData = {}, sent = {}, random = 0.5,
        settings = Options.defaults(),
    }, Game)
end

local function newList(items)
    return Stub.new("java.util.ArrayList", {
        size = function() return #items end,
        get = function(_, index) return items[index + 1] end,
    })
end

-- The fields of an enum or a class with constants, as Lua sees them: CharacterStat.PAIN.
local function newConstants(className)
    local constants = {}
    local function constant(_, name)
        if not host.hasField(className, name) then
            error(className .. " has no " .. tostring(name))
        end
        constants[name] = constants[name] or Stub.new(className, {})
        constants[name].name = name
        return constants[name]
    end
    return setmetatable({}, { __index = constant })
end

-- The strength stays under a bandage, but the part does not count as bleeding.
local function isBleeding(facts)
    return facts.bleeding ~= nil and not facts.bandaged
end

local function newPart(facts)
    local methods = {
        bleeding = function() return isBleeding(facts) end,
        getBleedingTime = function() return field(facts.bleeding or 0) end,
        getAdditionalPain = function() return facts.pain end,
        setAdditionalPain = function(_, value) facts.pain = field(value) end,
        getStiffness = function() return facts.stiffness end,
        setStiffness = function(_, value) facts.stiffness = field(value, 100) end,
        -- Only the in-game probes call these.
        setBleedingTime = function(_, value) facts.bleeding = field(value) end,
        generateDeepWound = function() facts.wound, facts.bleeding = "deep", 4.6 end,
        setCut = function() facts.wound, facts.bleeding = "cut", 4 end,
        setBandaged = function(_, value) facts.bandaged = value end,
    }
    for wound, method in pairs(WOUNDS) do
        methods[method] = function() return string.find(facts.wound or "", wound, 1, true) ~= nil end
    end
    return Stub.new(BODY .. "BodyPart", methods)
end

local function newBody(facts)
    local parts = {}
    local function factsOf(name)
        facts.parts[name] = facts.parts[name] or {}
        return complete(facts.parts[name])
    end
    return Stub.new(BODY .. "BodyDamage", {
        getNumPartsBleeding = function()
            local count = 0
            for _, part in pairs(facts.parts) do
                count = count + (isBleeding(part) and 1 or 0)
            end
            return count
        end,
        getBodyPart = function(_, part)
            if part.name == "MAX" then
                error("the game's list of body parts ends before MAX")
            end
            parts[part.name] = parts[part.name] or newPart(factsOf(part.name))
            return parts[part.name]
        end,
        ReduceGeneralHealth = function(_, amount) facts.lost = (facts.lost or 0) + amount end,
        getOverallBodyHealth = function() return 100 end,
        RestoreToFullHealth = function()
            for _, part in pairs(facts.parts) do
                part.pain, part.stiffness, part.bleeding, part.wound, part.bandaged = 0, 0, nil, nil, nil
            end
        end,
    })
end

-- Every other stat starts at 0.
local DEFAULTS = { ENDURANCE = 1, FITNESS = 1 }

local function newStats(facts)
    return Stub.new("zombie.characters.Stats", {
        get = function(_, stat) return facts.stats[stat.name] or DEFAULTS[stat.name] or 0 end,
        set = function(_, stat, value)
            local old = facts.stats[stat.name] or DEFAULTS[stat.name] or 0
            facts.stats[stat.name] = field(value, stat.name == "PAIN" and 100 or 1)
            return facts.stats[stat.name] ~= old
        end,
    })
end

function Game:newPlayer(facts)
    facts.hours, facts.modData, facts.parts = facts.hours or 0, facts.modData or {}, facts.parts or {}
    facts.stats = facts.stats or {}
    local descriptor = Stub.new("zombie.characters.SurvivorDesc", {
        getForename = function() return facts.forename or "Anna" end,
        getSurname = function() return facts.surname or "Reed" end,
    })
    local body, stats = newBody(facts), newStats(facts)
    local player = Stub.new("zombie.characters.IsoPlayer", {
        getUsername = function() return facts.username end,
        getSteamID = function() return facts.steamId or 0 end,
        getPlayerNum = function() return facts.num or 0 end,
        getOnlineID = function() return facts.onlineId or 0 end,
        getHoursSurvived = function() return facts.hours end,
        getDescriptor = function() return descriptor end,
        getModData = function() return facts.modData end,
        getBodyDamage = function() return body end,
        getStats = function() return stats end,
        isDead = function() return facts.isDead == true end,
        isGodMod = function() return facts.isGod == true end,
        isAsleep = function() return facts.isAsleep == true end,
        -- Only the in-game probes call these three.
        setForceWakeUpTime = function() end,
        setAsleepTime = function() end,
        setAsleep = function(_, value) facts.isAsleep = value end,
        forceAwake = function()
            if facts.isAsleep then
                facts.isAsleep, facts.wakings = false, (facts.wakings or 0) + 1
            end
        end,
        getAttackedBy = function() return facts.attacker end,
        Kill = function(_, killer) facts.isDead, facts.killer = true, killer end,
    })
    player.facts = facts
    return player
end

-- Functions count as calls into the game too, see Stub.calls.
local function counted(body)
    return function(...)
        Stub.calls = Stub.calls + 1
        return body(...)
    end
end

function Game:install(env)
    local gameTime = Stub.new("zombie.GameTime", {
        getMultiplier = function() return self.multiplier end,
        getWorldAgeHours = function() return self.minute / 60 end,
        getMinutesPerDay = function() return self.minutesPerDay end,
        getTimeOfDay = function() return self.minute / 60 % 24 end,
    })
    local function send(player, _, command, args)
        self.sent[#self.sent + 1] = { player = player, command = command, args = args }
    end
    env.getGameTime = counted(function() return gameTime end)
    env.getTimestampMs = counted(function() return self.milliseconds end)
    env.ZombRandFloat = counted(function(from, to) return from + (to - from) * self.random end)
    env.sendServerCommand, env.sendClientCommand = counted(send), counted(send)
    env.getOnlinePlayers = counted(function() return newList(self.players) end)
    env.getNumActivePlayers = counted(function() return #self.players end)
    env.getSpecificPlayer = counted(function(index) return self.players[index + 1] end)
    env.getPlayerByOnlineID = counted(function(id)
        for _, player in ipairs(self.players) do
            if player.facts.onlineId == id then
                return player
            end
        end
        return nil
    end)
    env.SandboxVars = { ExtensiveHealthRework = self.settings }
    env.CharacterStat = newConstants("zombie.characters.CharacterStat")
    env.BodyPartType = newConstants(BODY .. "BodyPartType")
    env.ModData = {
        getOrCreate = counted(function(tag)
            self.globalModData[tag] = self.globalModData[tag] or {}
            return self.globalModData[tag]
        end),
    }
end

-- Runs the world for some real seconds at game.speed, with the events of its role.
function Game:play(world, seconds, fps)
    fps = fps or 10
    for _ = 1, math.floor(seconds * fps + 0.5) do
        self.multiplier = 48 / fps * self.speed
        local passed = self.speed / fps * 24 / self.minutesPerDay
        self.minute, self.milliseconds = self.minute + passed, self.milliseconds + 1000 / fps
        for _, player in ipairs(self.players) do
            if not player.facts.isDead then
                player.facts.hours = player.facts.hours + passed / 60
                for _, part in pairs(self.isBodyAlive and player.facts.parts or {}) do
                    age(part, self.multiplier)
                end
            end
        end
        if not world.env.isServer() then
            world:fire("OnTickEvenPaused", 0)
            if self.onSave then
                self.onSave()
            end
        end
        world:fire("OnTick", 0)
    end
end

return Game
