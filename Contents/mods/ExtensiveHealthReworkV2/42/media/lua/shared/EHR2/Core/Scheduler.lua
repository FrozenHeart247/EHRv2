-- Hands out the steps of the health simulation. One step is one game minute of one player, or a part of it. The steps of many players are
-- spread over the ticks, and a player who is behind gets all missing steps at once, so the body is written once.
--
--   scheduler:setMinute(minute)        world time rounded down to whole steps, as often as the clock is read
--   scheduler:join(key)                from now on; minutes before that do not count
--   scheduler:leave(key)
--   scheduler:run(step)                every tick; calls step(key, minutes) for the players whose turn it is

local Scheduler = {}
Scheduler.__index = Scheduler

-- One tick serves one of this many waiting players, rounded up.
Scheduler.SPREAD = 10
-- Who is this many minutes behind is served at once. While everybody sleeps, a server tick is more than three minutes
-- long. A player who is far behind would pay for all those minutes with the wounds of the moment of waking.
Scheduler.LATE = 10
-- Older minutes are dropped: nobody gets that far behind, so somebody has set the clock.
Scheduler.MAX_BEHIND = 30

function Scheduler.new()
    return setmetatable({ minute = 0, entries = {}, joined = 0 }, Scheduler)
end

function Scheduler:setMinute(minute)
    self.minute = minute
    for _, entry in ipairs(self.entries) do
        -- A clock turned back gives no minute twice, a clock turned forward is not simulated.
        entry.done = math.max(math.min(entry.done, minute), minute - Scheduler.MAX_BEHIND)
    end
end

function Scheduler:leave(key)
    for i, entry in ipairs(self.entries) do
        if entry.key == key then
            table.remove(self.entries, i)
            return
        end
    end
end

function Scheduler:join(key)
    self:leave(key)
    self.joined = self.joined + 1
    self.entries[#self.entries + 1] = { key = key, done = self.minute, number = self.joined }
end

-- The player who waits longest first, then the one who joined first.
local function isBefore(a, b)
    if a.done ~= b.done then
        return a.done < b.done
    end
    return a.number < b.number
end

function Scheduler:waiting()
    local waiting = {}
    for _, entry in ipairs(self.entries) do
        if entry.done < self.minute then
            waiting[#waiting + 1] = entry
        end
    end
    return waiting
end

function Scheduler:run(step)
    local waiting = self:waiting()
    if #waiting > 1 then
        table.sort(waiting, isBefore)
    end
    local turn = math.ceil(#waiting / Scheduler.SPREAD)
    for i, entry in ipairs(waiting) do
        local minutes = self.minute - entry.done
        if i > turn and minutes < Scheduler.LATE then
            return
        end
        -- Counted before the call: a step that fails must not come back every tick.
        entry.done = self.minute
        step(entry.key, minutes)
    end
end

return Scheduler
