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
--   anna.facts.pressesAim, .pressesMove                     keys that are down; they wake a sleeper as in the game
--   anna.facts.isHeld, .isHarmless, .attackers              unable to walk, unable to fight, zombies that attack now
--   anna.facts.inHand, .inOtherHand                         see newTissue
--   anna.facts.health, .chill, .firstAid, .traits           100, 0, 0 and { ["ExtensiveHealth:sickly"] = true } as usual
--   anna.facts.cold = { strength, catching, timer }         the game's own cold; strength nil: there is none
--   anna.facts.additions.StandardHealthAddition             what the game adds to the health
--   anna.facts.core, .nodes                                 body temperature, { { surface, insulation, wetness }, ... }
--   anna.facts.said, .noises                                lines and sounds of this player
--   anna.facts.worn, .items, .onWrist                       see Items.lua
--   anna.facts.isRemote                                     a player of another computer, as a client sees them
--   game.noises                                             sounds that zombies hear: { player, radius }
--   game.serverOptions = "SleepAllowed SleepNeeded"          options that are on; both are off on a new server
--   game.minutesPerDay                                      90 as usual, so a game minute takes 3.75 real seconds
--   game.onSave = function() end                            where the game saves a single-player world, in every frame
--   game.isBodyAlive = true                                 pain, stiffness and bleeding fade
--   game.sent                                               messages to the other side: { player, command, args }
--   game.settings.BloodLossMultiplier                       the sandbox settings

local Heat = require "support/Heat"
local Items = require "support/Items"
local Stub = require "support/Stub"
local Options = require "support/Options"

local Game = {}
Game.__index = Game


local BODY = "zombie.characters.BodyDamage."
local WOUNDS = {
    deep = "isDeepWounded", bullet = "haveBullet", glass = "haveGlass", cut = "isCut", bite = "bitten",
    scratch = "scratched",
}

-- What only the health panel reads: facts.cutTime and so on, bandageLife is 0 for a dirty bandage.
local PART_NUMBERS = {
    getCutTime = "cutTime", getScratchTime = "scratchTime", getBurnTime = "burn", getFractureTime = "fracture",
    getSplintFactor = "splint", getStitchTime = "stitch", getBandageLife = "bandageLife",
    getWoundInfectionLevel = "infection", getPlantainFactor = "plantain", getComfreyFactor = "comfrey",
    getGarlicFactor = "garlic",
}

-- In the order of the game.
local PARTS = { "Hand_L", "Hand_R", "ForeArm_L", "ForeArm_R", "UpperArm_L", "UpperArm_R", "Torso_Upper", "Torso_Lower",
    "Head", "Neck", "Groin", "UpperLeg_L", "UpperLeg_R", "LowerLeg_L", "LowerLeg_R", "Foot_L", "Foot_R" }

local PART_TEXTS = {}
for i, text in ipairs({ "Left_Hand", "Right_Hand", "Left_Forearm", "Right_Forearm", "Left_Upper_Arm", "Right_Upper_Arm",
    "Upper_Torso", "Lower_Torso", "Head", "Neck", "Groin", "Left_Thigh", "Right_Thigh", "Left_Shin", "Right_Shin",
    "Left_Foot", "Right_Foot" }) do
    PART_TEXTS[PARTS[i]] = "IGUI_health_" .. text
end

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
        noises = {}, itemChanges = {},
        settings = Options.defaults(),
    }, Game)
end

-- The fields of an enum or a class with constants, as Lua sees them: CharacterStat.PAIN.
-- kind: the class of the constants, when it is not the class that holds them.
local function newConstants(className, kind)
    local constants = {}
    local function constant(_, name)
        if not host.hasField(className, name) then
            error(className .. " has no " .. tostring(name))
        end
        constants[name] = constants[name] or Stub.new(kind or className, {})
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
        HasInjury = function()
            return facts.wound ~= nil or (facts.burn or 0) > 0 or (facts.fracture or 0) > 0 or facts.bleeding ~= nil
        end,
        bandaged = function() return facts.bandaged == true end,
        stitched = function() return facts.stitch ~= nil end,
        isInfectedWound = function() return facts.infection ~= nil end,
        isNeedBurnWash = function() return facts.needsWash == true end,
        -- Only the in-game probes call these.
        setBleedingTime = function(_, value) facts.bleeding = field(value) end,
        generateDeepWound = function() facts.wound, facts.bleeding = "deep", 4.6 end,
        setCut = function() facts.wound, facts.bleeding = "cut", 4 end,
        setBandaged = function(_, value) facts.bandaged = value end,
    }
    for wound, method in pairs(WOUNDS) do
        methods[method] = function() return string.find(facts.wound or "", wound, 1, true) ~= nil end
    end
    for method, name in pairs(PART_NUMBERS) do
        methods[method] = function() return field(facts[name] or 0) end
    end
    return Stub.new(BODY .. "BodyPart", methods)
end

local function newThermoregulator(facts)
    local stubs = {}
    local function stubOf(node)
        stubs[node] = stubs[node] or Stub.new(BODY .. "Thermoregulator$ThermalNode", {
            getSkinSurface = function() return node.surface end,
            getInsulation = function() return node.insulation end,
            getBodyWetness = function() return node.wetness end,
            getSkinCelcius = function() return node.skin or 33 end,
            getDistToCore = function() return node.distance or 0 end,
            getPrimaryDelta = function() return node.answer or 0 end,
            getWindresist = function() return 0 end,
        })
        return stubs[node]
    end
    return Stub.new(BODY .. "Thermoregulator", {
        getCatchAColdDelta = function() return facts.chill end,
        getCoreTemperature = function() return facts.core end,
        getDbg_totalHeat = function() return facts.heat or 0 end,
        getSetPoint = function() return Heat.normal(facts) end,
        getTemperatureAir = function() return 10 end,
        getTemperatureAirAndWind = function() return 10 - (facts.wind or 0) end,
        getNodeSize = function() return #facts.nodes end,
        getNode = function(_, index) return stubOf(facts.nodes[index + 1]) end,
    })
end

-- The game's own numbers, see the constructor of BodyDamage.
local ADDITIONS = { StandardHealthAddition = 0.002, ReducedHealthAddition = 0.0013,
    SeverlyReducedHealthAddition = 0.0008, SleepingHealthAddition = 0.02, HealthFromFood = 0.015 }

local function addColdAndHealing(methods, facts)
    local cold = facts.cold
    methods.isHasACold = function() return cold.strength ~= nil end
    methods.setHasACold = function(_, value) cold.strength = value and (cold.strength or 0) or nil end
    methods.setColdStrength = function(_, value) cold.strength = cold.strength and field(value, 100) end
    methods.setCatchACold = function(_, value) cold.catching = value end
    methods.setTimeToSneezeOrCough = function(_, value) cold.timer = value end
    for name, value in pairs(ADDITIONS) do
        facts.additions[name] = facts.additions[name] or value
        methods["get" .. name] = function() return facts.additions[name] end
        methods["set" .. name] = function(_, new) facts.additions[name] = new end
    end
end

local function newBody(facts)
    local parts = {}
    local function factsOf(name)
        facts.parts[name] = facts.parts[name] or {}
        return complete(facts.parts[name])
    end
    local thermoregulator = newThermoregulator(facts)
    local methods = {
        getThermoregulator = function() return thermoregulator end,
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
        ReduceGeneralHealth = function(_, amount)
            facts.lost, facts.health = (facts.lost or 0) + amount, math.max(0, facts.health - amount)
        end,
        getOverallBodyHealth = function() return facts.health end,
        RestoreToFullHealth = function()
            for _, part in pairs(facts.parts) do
                part.pain, part.stiffness, part.bleeding, part.wound, part.bandaged = 0, 0, nil, nil, nil
            end
        end,
    }
    addColdAndHealing(methods, facts)
    return Stub.new(BODY .. "BodyDamage", methods)
end

-- Every other stat starts at 0.
local DEFAULTS = { ENDURANCE = 1, FITNESS = 1 }
local LIMITS = { PAIN = 100, PANIC = 100, TEMPERATURE = 40 }
-- And no stat but this one has a lower end above 0.
local COLDEST = 20

local function newStats(facts)
    -- A copy: the table of the spec stays as it was written there.
    local given = facts.stats
    facts.stats = { TEMPERATURE = field(facts.core) }
    for name, value in pairs(given) do
        facts.stats[name] = value
    end
    return Stub.new("zombie.characters.Stats", {
        get = function(_, stat) return facts.stats[stat.name] or DEFAULTS[stat.name] or 0 end,
        set = function(_, stat, value)
            local old = facts.stats[stat.name] or DEFAULTS[stat.name] or 0
            value = stat.name == "TEMPERATURE" and math.max(COLDEST, value) or value
            facts.stats[stat.name] = field(value, LIMITS[stat.name] or 1)
            if stat.name == "TEMPERATURE" and not facts.isAlive then
                -- The game keeps half of what is written, see also Heat.lua.
                facts.core = (facts.core + facts.stats.TEMPERATURE) / 2
            end
            return facts.stats[stat.name] ~= old
        end,
    })
end

-- Falling asleep, and the keys and the time that wake up, see IsoPlayer.processWakingUp.
local function addSleep(methods, facts)
    methods.isAsleep = function() return facts.isAsleep == true end
    methods.setForceWakeUpTime = function(_, value) facts.wakesAt = value end
    methods.setAsleepTime = function() end
    methods.setAsleep = function(_, value) facts.isAsleep = value end
    methods.setBedType = function(_, value) facts.bed = value end
    methods.setBlockMovement = function(_, value) facts.isHeld = value end
    methods.isBlockMovement = function() return facts.isHeld == true end
    methods.getSurroundingAttackingZombies = function() return facts.attackers or 0 end
    methods.setBannedAttacking = function(_, value) facts.isHarmless = value end
    methods.pressedAim = function() return facts.pressesAim == true end
    methods.forceAwake = function()
        if facts.isAsleep then
            facts.isAsleep, facts.wakings = false, (facts.wakings or 0) + 1
        end
    end
end

local function pressKeys(facts)
    if facts.isAsleep and (facts.pressesAim or facts.pressesMove and not facts.isHeld) then
        facts.isAsleep, facts.keyWakings = false, (facts.keyWakings or 0) + 1
    end
end

-- The moodles of cold and heat come from Heat.lua.
local function addMoodles(methods, facts)
    local moodles = Stub.new("zombie.characters.Moodles.Moodles", {
        getMoodleLevel = function(_, moodle)
            return moodle.name == "HYPOTHERMIA" and math.max(0, -(facts.moodle or 0))
                or moodle.name == "HYPERTHERMIA" and math.max(0, facts.moodle or 0) or 0
        end,
    })
    methods.getMoodles = function() return moodles end
end

function Game:newPlayer(facts)
    facts.hours, facts.modData, facts.parts = facts.hours or 0, facts.modData or {}, facts.parts or {}
    facts.stats, facts.additions, facts.cold = facts.stats or {}, facts.additions or {}, facts.cold or {}
    facts.health, facts.chill, facts.firstAid = facts.health or 100, facts.chill or 0, facts.firstAid or 0
    facts.core, facts.nodes, facts.traits = facts.core or 37, facts.nodes or {}, facts.traits or {}
    facts.said, facts.noises = {}, {}
    local descriptor = Stub.new("zombie.characters.SurvivorDesc", {
        getForename = function() return facts.forename or "Anna" end,
        getSurname = function() return facts.surname or "Reed" end,
    })
    local body, stats = newBody(facts), newStats(facts)
    local methods = {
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
        isLocalPlayer = function() return not facts.isRemote end,
        isFemale = function() return facts.isFemale == true end,
        isTimedActionInstant = function() return facts.isInstant == true end,
        getVehicle = function() return facts.vehicle end,
        getPerkLevel = function(_, perk) return perk.name == "Doctor" and facts.firstAid or 0 end,
        getPrimaryHandItem = function() return facts.inHand end,
        getSecondaryHandItem = function() return facts.inOtherHand end,
        hasTrait = function(_, trait) return facts.traits[trait.name] == true end,
        getRole = function()
            return Stub.new("zombie.characters.Role", {
                hasCapability = function(_, capability) return facts.may == capability.name end,
            })
        end,
        getX = function() return facts.x or 100.5 end,
        getY = function() return facts.y or 100.5 end,
        getZ = function() return 0 end,
        Say = function(_, line) facts.said[#facts.said + 1] = line end,
        setVariable = function(_, name, value) facts[name] = value end,
        reportEvent = function() end,
        playerVoiceSound = function(_, sound)
            facts.noises[#facts.noises + 1] = sound
            return 1
        end,
        getAttackedBy = function() return facts.attacker end,
        Kill = function(_, killer) facts.isDead, facts.killer = true, killer end,
    }
    addSleep(methods, facts)
    addMoodles(methods, facts)
    Items.addTo(methods, facts)
    local player = Stub.new("zombie.characters.IsoPlayer", methods)
    player.facts = facts
    return player
end

-- A pill, or some food that lies in this container or on the ground: game:newItem("Base.Antibiotics", "Food", container).
function Game:newItem(fullType, kind, container, onGround)
    return Stub.new("zombie.inventory.types." .. (kind or "DrainableComboItem"), {
        getFullType = function() return fullType end,
        IsFood = function() return kind == "Food" end,
        getContainer = function() return container end,
        getWorldItem = function() return onGround end,
    })
end

-- What muffles a sneeze in the hand; uses: how many times it still can.
function Game:newTissue(uses)
    local tissue = nil
    tissue = Stub.new("zombie.inventory.types.DrainableComboItem", {
        hasTag = function(_, tag) return tag.name == "MUFFLE_SNEEZE" end,
        getCurrentUses = function() return tissue.uses end,
        UseAndSync = function() tissue.uses = tissue.uses - 1 end,
    })
    tissue.uses = uses
    return tissue
end

-- The traits that registries.lua of the mod registers. The game gives nil for any other id.
local function registeredTraits()
    local traits = {}
    for id in host.read("Contents/mods/ExtensiveHealthReworkV2/42/media/registries.lua")
        :gmatch('CharacterTrait%.register%("([^"]+)"') do
        traits[id] = true
    end
    return traits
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
    -- game.random: a number from 0 to 1, or a function that gives one.
    env.ZombRandFloat = counted(function(from, to)
        local value = type(self.random) == "function" and self.random() or self.random
        return from + (to - from) * value
    end)
    env.sendServerCommand, env.sendClientCommand = counted(send), counted(send)
    env.getOnlinePlayers = counted(function() return Stub.newList(self.players) end)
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
    env.BodyPartType.ToString = function(part) return part.name end
    env.BodyPartType.getDisplayName = function(part)
        return env.getText(PART_TEXTS[part.name])
    end
    env.BodyPartType.FromIndex = function(index) return env.BodyPartType[PARTS[index + 1]] end
    env.Capability = newConstants("zombie.characters.Capability")
    env.Perks = newConstants("zombie.characters.skills.PerkFactory$Perks",
        "zombie.characters.skills.PerkFactory$Perk")
    env.CharacterTrait = newConstants("zombie.scripting.objects.CharacterTrait")
    env.ItemTag = newConstants("zombie.scripting.objects.ItemTag")
    env.UIFont = newConstants("zombie.ui.UIFont")
    env.MoodleType = newConstants("zombie.scripting.objects.MoodleType")
    local registered = registeredTraits()
    env.CharacterTrait.get = counted(function(location)
        if not registered[location.name] then
            return nil
        end
        local trait = Stub.new("zombie.scripting.objects.CharacterTrait", {})
        trait.name = location.name
        return trait
    end)
    env.ResourceLocation = { of = function(name)
        local location = Stub.new("zombie.scripting.objects.ResourceLocation", {})
        location.name = name
        return location
    end }
    env.getServerOptions = counted(function()
        return Stub.new("zombie.network.ServerOptions", {
            getBoolean = function(_, name)
                if name ~= "SleepAllowed" and name ~= "SleepNeeded" then
                    error("unknown server option " .. tostring(name))
                end
                return (self.serverOptions or ""):find(name, 1, true) ~= nil
            end,
        })
    end)
    Items.install(env, self, newConstants)
    env.addSound = counted(function(player, _, _, _, radius)
        self.noises[#self.noises + 1] = { player = player, radius = radius }
    end)
    env.isDebugEnabled = function() return self.isDebug == true end
    env.getScriptManager = function()
        return Stub.new("zombie.scripting.ScriptManager", { getItem = function(_, name)
            return Stub.new("zombie.scripting.objects.Item", {
                DoParam = function(_, line)
                    self.itemChanges[#self.itemChanges + 1] = name .. ": " .. line
                end,
                getNormalTexture = function() return env.getTexture("media/textures/" .. name .. ".png") end,
            })
        end })
    end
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
                if world.env.isClient() or #self.players > 1 and not world.env.isServer() then
                    pressKeys(player.facts)
                end
                for _, part in pairs(self.isBodyAlive and player.facts.parts or {}) do
                    age(part, self.multiplier)
                end
                if player.facts.isAlive then
                    Heat.tick(player.facts, world.gameAirC, self.multiplier)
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
