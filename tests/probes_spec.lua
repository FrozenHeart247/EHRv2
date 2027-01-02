-- The in-game probes of tests/probes: their files compile on the game's VM, and the step runner waits as it should.

local World = require "support/World"
local Game = require "support/Game"
local Heat = require "support/Heat"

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
    for _, name in ipairs({ "State", "P2_State", "P4_Pain", "P6_Blood", "Main" }) do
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
    check.equal(finished, true, "the probe came to its end")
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
