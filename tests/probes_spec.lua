-- The in-game probes of tests/probes: their files compile on the game's VM, and the parts that stage 1 will build on
-- (step runner, state guard, pain ledger) do what the probes expect of them.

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

-- A server with one player "ann". restart() forgets everything that is not on disk.
local function newServer()
    local server = { disk = {}, hours = 5 }
    function server.restart()
        local env = newEnv({ ["EhrProbe/Out"] = { note = function() end } })
        env.isServer = function() return true end
        env.getTimestampMs = function() return tostring({}) end
        env.ModData = { getOrCreate = function(key)
            server.disk[key] = server.disk[key] or {}
            return server.disk[key]
        end }
        server.State = loadModule("server/EhrProbe/State.lua", env)()
    end
    function server.join(modData)
        local player = { modData = modData }
        function player:getUsername() return "ann" end
        function player:getModData() return self.modData end
        function player:getHoursSurvived() return server.hours end
        server.player = player
        return server.State.look(player), server.State.source
    end
    server.restart()
    return server
end

local function forged(hours)
    return { EhrProbeState = { nonce = "FORGED", forged = true, hours = hours } }
end

test("the guard puts the living state back", function()
    local server = newServer()
    local living = server.join({})
    for _, attack in ipairs({ forged(5), {} }) do
        server.player.modData.EhrProbeState = attack.EhrProbeState
        check.isTrue(server.State.look(server.player) == living, "living state kept")
        check.isTrue(server.player.modData.EhrProbeState == living, "modData repaired")
    end
end)

test("a rejoin takes server memory, a restart the second copy, whatever modData says", function()
    local server = newServer()
    local living = server.join({})
    living.hours = 5
    local state, source = server.join(forged(5))
    check.equal(source, "memory")
    check.isTrue(state == living)
    server.restart()
    state, source = server.join(forged(5))
    check.equal(source, "backup")
    check.equal(state.forged, nil)
    server.restart()
    state, source = server.join({})
    check.equal(source, "backup")
end)

test("after a crash the newer modData wins over an old second copy", function()
    local server = newServer()
    server.join({}).hours = 5
    server.restart()
    server.hours = 7
    local state, source = server.join({ EhrProbeState = { nonce = "row", hours = 6.99 } })
    check.equal(source, "saved")
    check.equal(state.nonce, "row")
end)

test("a new character never inherits a state", function()
    local server = newServer()
    local old = server.join({})
    old.hours = 5
    server.hours = 0
    local state, source = server.join(forged(0))
    check.equal(source, "new")
    check.isTrue(state ~= old and not state.forged, "clean state")
    -- Someone who died in the first minutes leaves nothing to the next character either.
    state.hours = 0.01
    state.sick = true
    server.hours = 0.01
    state, source = server.join({})
    check.equal(source, "new")
    check.equal(state.sick, nil)
end)

-- A body part as the game treats it, stepped at the given ticks per second. Returns ours and an untouched twin.
local function runLedger(case)
    local Ledger = loadModule("server/EhrProbe/Ledger.lua", newEnv())()
    local cap, rate = case.kind == "pain" and math.huge or 100, case.kind == "pain" and 0.005 or 0.002
    local function newPart()
        local part = { value = case.start }
        function part:getAdditionalPain() return self.value end
        part.getStiffness = part.getAdditionalPain
        function part:setAdditionalPain(value) self.value = math.max(0, math.min(cap, value)) end
        part.setStiffness = part.setAdditionalPain
        return part
    end
    local left, right = newPart(), newPart()
    local ledger, units, multiplier = Ledger.new(left, case.kind, 0), 0, 48 / case.fps
    local function run(seconds, want)
        for _ = 1, seconds * case.fps do
            for _, part in ipairs({ left, right }) do
                part:setStiffness(part.value - (case.paused and 0 or rate * multiplier))
            end
            units = units + multiplier
            if units >= 24 then
                units = 0
                Ledger.settle(ledger, want)
            end
        end
    end
    run(10, 30)
    for _, part in ipairs({ left, right }) do
        part:setStiffness(case.set or part.value + case.add)
    end
    run(10.5, 30)
    run(3, 0)
    return left.value, right.value
end

test("our pain and stiffness come off exactly at any frame rate", function()
    for _, fps in ipairs({ 10, 30, 60, 244 }) do
        for _, case in ipairs({
            { kind = "pain", start = 20, add = 15 },
            { kind = "pain", start = 20, set = 0 },
            { kind = "pain", start = 0, add = 15, tolerance = 0.13 },
            { kind = "stiffness", start = 20, add = 10 },
            { kind = "stiffness", start = 80, add = 5 },
            { kind = "stiffness", start = 20, add = 10, paused = true },
            { kind = "stiffness", start = 10, set = 100 },
        }) do
            case.fps = fps
            local ours, twin = runLedger(case)
            check.isTrue(math.abs(ours - twin) <= (case.tolerance or 0.001), string.format(
                "%s %d at %d fps: %.3f, twin %.3f", case.kind, case.start, fps, ours, twin))
        end
    end
end)
