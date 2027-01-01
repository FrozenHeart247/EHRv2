-- Runs a probe as one readable sequence spread over game ticks:
--
--   Script.start(function() doThis() Script.seconds(2) checkThat() end, onDone)
--
-- Listeners added with Script.everyTick run before the sequence continues in the same tick.

local Out = require "EhrProbe/Out"

local Script = { listeners = {} }

local thread, ready, finished = nil, nil, nil

function Script.start(body, onDone)
    thread, ready, finished = coroutine.create(body), nil, onDone
end

-- Waits until condition() is true. Returns false when it did not become true in time.
function Script.waitFor(condition, seconds)
    local deadline = getTimestampMs() + seconds * 1000
    local met = false
    local function poll()
        met = condition() == true
        return met or getTimestampMs() >= deadline
    end
    if not poll() then
        ready = poll
        coroutine.yield()
    end
    return met
end

local function never()
    return false
end

function Script.seconds(seconds)
    Script.waitFor(never, seconds)
end

-- Waits for game time, whatever the day length.
function Script.gameMinutes(minutes)
    local target = getGameTime():getWorldAgeHours() + minutes / 60
    local function reached()
        return getGameTime():getWorldAgeHours() >= target
    end
    return Script.waitFor(reached, 600)
end

-- Calls listener() every tick until the returned function is called.
function Script.everyTick(listener)
    Script.listeners[listener] = true
    local function stop()
        Script.listeners[listener] = nil
    end
    return stop
end

function Script.onTick()
    for listener in pairs(Script.listeners) do
        listener()
    end
    if not thread or (ready and not ready()) then
        return
    end
    ready = nil
    -- For an error inside a coroutine the game loses the message, only the trace names the line.
    local ok, message, trace = coroutine.resume(thread)
    if not ok then
        Out.check("script", false, "stopped: %s %s", tostring(message), (string.gsub(tostring(trace), "\n", " ")))
    end
    if not ok or coroutine.status(thread) == "dead" then
        thread = nil
        Script.listeners = {}
        finished(ok)
    end
end

return Script
