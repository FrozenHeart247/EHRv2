-- Stand-ins for the game's Java objects, checked against the real classes of the installed game.
--
--   local climate = Stub.new("zombie.iso.weather.ClimateManager", {
--       getAirTemperatureForCharacter = function(self, player, windChill) return 20 end,
--   })
--
-- A method the class does not have cannot be stubbed, and a call with a wrong number or type of arguments fails, as
-- it does in the game. Checking names alone is not enough: getDoor exists, but getDoor(true) fails in 42.23.

-- calls: how many calls into the game were made so far.
local Stub = { calls = 0 }

local classOf = {}

local NUMBERS = {
    ["int"] = true, ["long"] = true, ["float"] = true, ["double"] = true, ["short"] = true, ["byte"] = true,
    ["java.lang.Integer"] = true, ["java.lang.Long"] = true, ["java.lang.Float"] = true,
    ["java.lang.Double"] = true, ["java.lang.Number"] = true,
}
local PRIMITIVES = {
    ["int"] = true, ["long"] = true, ["float"] = true, ["double"] = true, ["short"] = true, ["byte"] = true,
    ["char"] = true, ["boolean"] = true,
}
local ACCEPTED = {
    boolean = { ["boolean"] = true, ["java.lang.Boolean"] = true },
    string = { ["java.lang.String"] = true },
    number = NUMBERS,
    table = { ["se.krka.kahlua.vm.KahluaTable"] = true },
    ["function"] = { ["se.krka.kahlua.vm.LuaClosure"] = true },
}

local function accepts(javaType, value)
    if value == nil then
        return not PRIMITIVES[javaType]
    end
    if javaType == "java.lang.Object" then
        return true
    end
    if classOf[value] then
        return not PRIMITIVES[javaType] and host.isAssignable(javaType, classOf[value])
    end
    local accepted = ACCEPTED[type(value)]
    return accepted ~= nil and accepted[javaType] == true
end

local function matches(signature, count, args)
    if #signature ~= count then
        return false
    end
    for i = 1, count do
        if not accepts(signature[i], args[i]) then
            return false
        end
    end
    return true
end

local function checked(className, method, body)
    local signatures = host.signatures(className, method)
    if #signatures == 0 then
        error(className .. " has no method " .. method)
    end
    return function(self, ...)
        local count, args = select("#", ...), { ... }
        for _, signature in ipairs(signatures) do
            if matches(signature, count, args) then
                Stub.calls = Stub.calls + 1
                return body(self, ...)
            end
        end
        local types = {}
        for i = 1, count do
            types[i] = classOf[args[i]] or type(args[i])
        end
        error("No implementation found for " .. className .. ":" .. method .. "(" .. table.concat(types, ", ") .. ")")
    end
end

function Stub.classOf(object)
    return classOf[object]
end

function Stub.newList(items)
    return Stub.new("java.util.ArrayList", {
        size = function() return #items end,
        get = function(_, index) return items[index + 1] end,
    })
end

function Stub.new(className, methods)
    local object = {}
    for name, body in pairs(methods or {}) do
        object[name] = checked(className, name, body)
    end
    classOf[object] = className
    return object
end

return Stub
