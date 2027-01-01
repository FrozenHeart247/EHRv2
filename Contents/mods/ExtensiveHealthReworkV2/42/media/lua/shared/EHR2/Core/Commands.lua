-- The requests a client may send. Every command is declared with its arguments and its limit; anything else is refused.
-- The sender can be a modified client, so the handler only ever sees declared, checked arguments.
--
--   commands:register("blood.donate", {
--       args = { amount = { type = "number", min = 1, max = 500 }, note = { type = "string", max = 40, optional = true } },
--       rate = { count = 5, seconds = 10 },
--       handler = function(sender, args) end,
--   })
--   commands:handle(key, sender, name, args, seconds)   -> true, or false and the reason
--
--   commands:forget(key)                               the sender has left
--
-- key names the sender for the rate limit, seconds is real time.

local Commands = {}
Commands.__index = Commands

local TYPES = { number = true, string = true, boolean = true }

function Commands.new()
    return setmetatable({ specs = {}, calls = {} }, Commands)
end

function Commands:register(name, spec)
    if self.specs[name] then
        error("command " .. tostring(name) .. " is declared twice")
    end
    if type(spec.args) ~= "table" or type(spec.rate) ~= "table" or type(spec.handler) ~= "function" then
        error("command " .. tostring(name) .. " needs args, rate and a handler")
    end
    for arg, rule in pairs(spec.args) do
        if not TYPES[rule.type] then
            error("command " .. name .. ": argument " .. arg .. " has an unknown type")
        end
    end
    self.specs[name] = spec
end

local function isAllowed(value, rule)
    if type(value) ~= rule.type then
        return false
    end
    if rule.type == "number" then
        -- The comparison also refuses NaN.
        return value >= (rule.min or -math.huge) and value <= (rule.max or math.huge)
    end
    return rule.type ~= "string" or #value <= (rule.max or 100)
end

local function checked(spec, args)
    local clean = {}
    for name, rule in pairs(spec.args) do
        local value = args[name]
        if value == nil then
            if not rule.optional then
                return nil, name .. " is missing"
            end
        elseif not isAllowed(value, rule) then
            return nil, name .. " is not allowed"
        end
        clean[name] = value
    end
    return clean
end

-- Counts calls in windows of rate.seconds.
function Commands:isTooOften(key, name, rate, seconds)
    local windows = self.calls[key]
    if not windows then
        windows = {}
        self.calls[key] = windows
    end
    local window = windows[name]
    if not window or seconds - window.start >= rate.seconds or seconds < window.start then
        window = { start = seconds, count = 0 }
        windows[name] = window
    end
    window.count = window.count + 1
    return window.count > rate.count
end

function Commands:forget(key)
    self.calls[key] = nil
end

function Commands:handle(key, sender, name, args, seconds)
    local spec = self.specs[name]
    if not spec then
        return false, "unknown command"
    end
    if self:isTooOften(key, name, spec.rate, seconds) then
        return false, "too often"
    end
    local clean, problem = checked(spec, type(args) == "table" and args or {})
    if not clean then
        return false, problem
    end
    spec.handler(sender, clean)
    return true
end

return Commands
