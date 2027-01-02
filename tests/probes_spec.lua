-- The in-game probes of tests/probes: their files compile on the game's VM, and the step runner waits as it should.

local World = require "support/World"
local Game = require "support/Game"
local Heat = require "support/Heat"
local Stub = require "support/Stub"

local ROOT = "tests/probes/EhrProbe/42/media/lua/"

local function loadModule(path, env)
    local chunk = host.load(host.read(ROOT .. path), path, env)
    check.equal(type(chunk), "function", path .. ": " .. tostring(chunk))
    return chunk
end

local function newEnv(modules)
    local env = setmetatable({}, { __index = _G })
    env.require = function(name) return modules and modules[name] or {} end
    return env
end

test("every probe file compiles and its functions have names", function()
    local files = host.files(ROOT, ".lua")
    check.isTrue(#files > 5, "probe files found")
    local unnamed = {}
    for _, path in ipairs(files) do
        loadModule(path:sub(#ROOT + 1), {})
        for _, line in ipairs(host.unnamedFunctions(host.read(path), path)) do
            unnamed[#unnamed + 1] = path .. ":" .. line
        end
    end
    check.none(unnamed, "functions without a name")
end)

-- An error inside a coroutine cannot be tested here: under pcall it breaks the VM's own call stack.
test("a sequence waits for real time, game time and conditions", function()
    local world, env = { now = 0, hours = 0 }, newEnv()
    env.getTimestampMs = function() return world.now end
    env.getGameTime = function()
        local time = {}
        function time:getWorldAgeHours() return world.hours end
        return time
    end
    local Script = loadModule("shared/EhrProbe/Script.lua", env)()
    local seen, flag, finished = "", false, nil
    local function body()
        seen = seen .. "a"
        Script.seconds(2)
        seen = seen .. "b"
        Script.gameMinutes(6)
        seen = seen .. "c"
        check.equal(Script.waitFor(function() return flag end, 5), true)
        seen = seen .. "d"
        check.equal(Script.waitFor(function() return false end, 5), false)
        seen = seen .. "e"
    end
    Script.start(body, function(ok) finished = ok end)
    local function expect(text)
        Script.onTick()
        check.equal(seen, text)
    end
    expect("a")
    world.now = 1900
    expect("a")
    world.now = 2000
    expect("ab")
    world.hours = 0.11
    expect("abc")
    flag = true
    expect("abcd")
    world.now = 8000
    expect("abcde")
    check.equal(finished, true)
end)

-- Lets the files of the probes find each other and the real mod.
local function connectProbes(world)
    local env, loaded = world.env, {}
    env.coroutine = coroutine
    env.require = function(path)
        if not path:find("^EhrProbe/") then
            return world:require(path)
        end
        for _, folder in ipairs({ "shared/", "client/", "server/" }) do
            if not loaded[path] and host.exists(ROOT .. folder .. path .. ".lua") then
                loaded[path] = { loadModule(folder .. path .. ".lua", env)() }
            end
        end
        return loaded[path][1]
    end
    env.getModStorage = function()
        return { reader = function() return nil end }
    end
    return env
end

-- The game loads the folder "server" there too.
test("the server's probe files do nothing on a multiplayer client", function()
    local world = World.start({ role = "client", mods = { "ExtensiveHealthReworkV2" } })
    local env = connectProbes(world)
    for _, name in ipairs({ "State", "P2_State", "P4_Pain", "P6_Blood", "P9_Panel", "Main" }) do
        env.require("EhrProbe/" .. name)
    end
end)

-- A run in the real game takes minutes, so the sequences that watch the real mod are tried here first. prepare(env,
-- world, facts): what else of the game the probe needs.
local function playProbe(name, prepare)
    local game = Game.new()
    local player = game:newPlayer({ username = "ann", hours = 5 })
    game.players = { player }
    local world = World.start({ role = "single", mods = { "ExtensiveHealthReworkV2" }, game = game })
    local env, fps = connectProbes(world), 60
    env.getText = function(key) return "text of " .. key:gsub("Sandbox_", "") end
    env.getPlayer = function() return player end
    env.setGameSpeed = function(speed) game.speed = speed == 4 and 40 or 1 end
    env.getSleepingEvent = function() return { setPlayerFallAsleep = function() end } end
    env.getPerformance = function()
        return { setFramerate = function(_, value) fps = value end }
    end
    world:fire("OnGameStart")
    local Script, State = env.require("EhrProbe/Script"), env.require("EhrProbe/State")
    env.require("EhrProbe/Client")
    env.require("EhrProbe/PanelClient")
    local probe, finished = env.require("EhrProbe/" .. name), nil
    world.env.Events.OnTick.Add(Script.onTick)
    game.isBodyAlive = true
    game:play(world, 10, fps)
    if prepare then
        prepare(env, world, player.facts)
    end
    Script.start(function() (type(probe) == "table" and probe.run or probe)(player) end, function(ok) finished = ok end)
    for _ = 1, 800 do
        if finished == nil then
            game:play(world, 1, fps)
        end
    end
    check.equal(finished, true, "the probe came to its end, " .. tostring(world.log[#world.log]))
    check.isTrue(State.living(player) ~= nil, "the player is alive")
    local passed = 0
    for _, line in ipairs(world.log) do
        check.isTrue(not line:find("RESULT FAIL", 1, true), line)
        passed = passed + (line:find("RESULT PASS", 1, true) and 1 or 0)
    end
    return passed
end


test("the blood probe passes on the stand", function()
    check.isTrue(playProbe("P6_Blood") >= 11, "enough checks")
end)

test("the pain probe passes on the stand", function()
    check.equal(playProbe("P4_Pain"), 7)
end)

-- A menu with the fields and the handler of the game's own.
local function newGameMenu()
    local menu = { options = {}, subMenus = {}, isShown = true }
    function menu:addOption(name, target, onSelect, ...)
        local option = { name = name, target = target, onSelect = onSelect, params = { ... } }
        self.options[#self.options + 1] = option
        return option
    end
    function menu:addSubMenu(option, sub)
        self.subMenus[#self.subMenus + 1] = sub
        option.subOption, sub.isShown = #self.subMenus, false
    end
    function menu:getSubMenu(num) return self.subMenus[num] end
    function menu:displaySubMenu(sub) sub.isShown = true end
    function menu:getIsVisible() return self.isShown end
    function menu:getHeight() return 20 * #self.options end
    function menu:onMouseUp()
        local option = self.isShown and self.options[self.mouseOver]
        if option and option.onSelect then
            self.isShown = false
            option.onSelect(option.target, unpack(option.params))
        end
    end
    return menu
end

-- Treating a part of the body and a right click in the inventory. Everything is done at once.
local function prepareMenus(env, world)
    local menu = nil
    local function bandage(part) part:setBandaged(true, 10) end
    env.getPlayerContextMenu = function() return menu end
    function env.ISHealthPanel.doBodyPartContextMenu(_, part)
        menu = newGameMenu()
        local sub = newGameMenu()
        sub:addOption("a bandage", part, bandage)
        menu:addSubMenu(menu:addOption(env.getText("ContextMenu_Bandage")), sub)
    end
    function env.ISHealthPanel.dropItemsOnBodyPart(_, part, items)
        check.equal(items[1]:getFullType(), "Base.Bandage")
        bandage(part)
    end
    env.ISInventoryPaneContextMenu.createMenu = function(num, _, items)
        menu = newGameMenu()
        world:fire("OnFillInventoryObjectContextMenu", num, menu, items)
    end
end

-- The windows of the game and the person's own actions, as far as the probe of the panel needs them.
local function prepareScreen(env, world, facts)
    local game, pictures, info = world.game, {}, nil
    local ui = game.ui
    -- The game shows its window to those who play for the first time. Every switch after that is noted in ui.vanilla.
    local closedAt = -1
    info = env.ISCharacterInfoWindow:new(0, 0, 100, 100)
    info.playerNum, info.isOpen = 0, false
    env.UIManager.getUI = function() return Stub.newList(ui.roots) end
    env.getPlayerInfoPanel = function() return info end
    function info:getIsVisible() return (#ui.vanilla - closedAt) % 2 == 1 end
    function info:close() closedAt = #ui.vanilla end
    env.ISEquippedItem.instance = { infopanel = info, healthBtn = { internal = "HEALTH" },
        onOptionMouseDown = env.ISEquippedItem.onOptionMouseDown }
    env.getLuaDebuggerErrorCount = function() return 0 end
    env.takeScreenshot = function(name) pictures[#pictures + 1] = name end
    env.ISInventoryPaneContextMenu = { wearItem = function(item) facts.onWrist.LEFT_WRIST = item end }
    prepareMenus(env, world)
    env.ISTimedActionQueue.add = function(action)
        if action:isValid() then
            action:complete()
        end
    end
    world.env.Events.OnTick.Add(function()
        -- The game shows its clock again in every frame while something on a wrist can ring.
        game.screen.isClockShown = facts.onWrist.LEFT_WRIST ~= nil
        world:fire("OnPreUIDraw")
        ui:frame()
    end)
    return pictures
end

test("the panel probe passes on the stand", function()
    local pictures = nil
    local function prepare(env, world, facts) pictures = prepareScreen(env, world, facts) end
    check.equal(playProbe("P9_Panel", prepare), 22)
    check.equal(#pictures, 12, "pictures")
end)

test("the panel probe notices a tab that stays empty", function()
    local function prepare(env, world, facts)
        prepareScreen(env, world, facts)
        world:require("EHR2/Client/Panel/VanillaTabs").show = function() end
    end
    local ok, message = pcall(playProbe, "P9_Panel", prepare)
    check.isTrue(not ok and tostring(message):find("RESULT FAIL p9.tab_info", 1, true) ~= nil, tostring(message))
end)

-- A voice that is heard for a second, and tissues.
local function prepareSounds(env, world, facts)
    local player, voice, silentAt = env.getPlayer(), nil, 0
    local speak, inventory = player.playerVoiceSound, player:getInventory()
    player.playerVoiceSound = function(_, name)
        voice, silentAt = "VoiceMale" .. name, env.getTimestampMs() + 1000
        return speak(_, name)
    end
    player.getEmitter = function()
        return { isPlaying = function(_, name) return name == voice and env.getTimestampMs() < silentAt end }
    end
    player:getDescriptor().getVoicePrefix = function() return "VoiceMale" end
    player.getInventory = function() return inventory end
    inventory.AddItem = function() return world.game:newTissue(3) end
    player.setPrimaryHandItem = function(_, item) facts.inHand = item end
    player.setSecondaryHandItem = function(_, item) facts.inOtherHand = item end
    env.require("EhrProbe/SoundClient")
end

test("the sound probe passes on the stand", function()
    check.equal(playProbe("P11_Sounds", prepareSounds), 6)
end)

-- The loot of the game: every roll gives a digital watch, and of ours as many as the setting says.
local function prepareLoot(given)
    return function(env)
        local rolled = {}
        env.SuburbsDistributions = {
            all = 5,
            gallery = { counter = { procList = { { name = "JewelryWrist" } } } },
            shop = { isShop = true, shelves = { procList = { { name = "Other" }, { name = "DepartmentStoreWatches" } } } },
        }
        env.SandboxVars.ExtensiveHealthRework.MedicalWatchLootMultiplier = 3
        env.instanceItem = function()
            return { getInventory = function()
                return {
                    getCountType = function(_, kind) return rolled[kind] or 0 end,
                    removeAllItems = function() rolled = {} end,
                }
            end }
        end
        env.ItemPickerJava = {
            getItemContainer = function(room, container, list)
                check.isTrue(env.SuburbsDistributions[room][container].procList ~= nil, "a place of the game")
                return list
            end,
            doRollItem = function()
                rolled = { WristWatch_Left_DigitalRed = 1, EHRMedicalWatch_Left = given }
            end,
        }
    end
end

test("the loot probe passes on the stand", function()
    check.equal(playProbe("P10_Loot", prepareLoot(3)), 2)
end)

test("the loot probe notices a setting that does not work", function()
    local ok, message = pcall(playProbe, "P10_Loot", prepareLoot(1))
    check.isTrue(not ok and tostring(message):find("RESULT FAIL", 1, true) ~= nil, tostring(message))
end)

test("the cold room probe passes on the stand", function()
    local function prepare(env, world, facts)
        local Body = env.require("EhrProbe/Body")
        function Body.weather(celsius) world.gameAirC = celsius end
        function Body.goOutdoors() end
        facts.nodes = Heat.nodes(Heat.NAKED, 0)
        Heat.start(facts)
    end
    check.equal(playProbe("P8_Room", prepare), 8)
end)
