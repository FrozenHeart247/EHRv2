-- Log lines of one part of the mod: "[EHR2][Server] text".
--
--   local log = Log.new("EHR2", "Server")
--   log:info("player %s joined", name)
--   log:once("air.failed", "text")      the same key is written only once per session

local Log = {}
Log.__index = Log

function Log.new(mod, part)
    return setmetatable({ prefix = "[" .. mod .. "][" .. part .. "] ", written = {} }, Log)
end

local function text(message, ...)
    if select("#", ...) == 0 then
        return tostring(message)
    end
    return string.format(message, ...)
end

function Log:info(message, ...)
    print(self.prefix .. text(message, ...))
end

function Log:warn(message, ...)
    print(self.prefix .. "WARNING: " .. text(message, ...))
end

function Log:error(message, ...)
    print(self.prefix .. "ERROR: " .. text(message, ...))
end

-- Writes an error the first time `key` is seen. For failures that would repeat every step.
function Log:once(key, message, ...)
    if self.written[key] then
        return
    end
    self.written[key] = true
    self:error(message, ...)
end

return Log
