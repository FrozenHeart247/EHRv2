-- Helpers for plain data: numbers, strings, booleans and tables of them. The game's Lua has no next().

local Tables = {}

function Tables.copy(value)
    if type(value) ~= "table" then
        return value
    end
    local result = {}
    for key, item in pairs(value) do
        result[key] = Tables.copy(item)
    end
    return result
end

function Tables.isEmpty(list)
    for _ in pairs(list) do
        return false
    end
    return true
end

function Tables.isSame(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return a == b
    end
    for key, item in pairs(a) do
        if not Tables.isSame(item, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

return Tables
