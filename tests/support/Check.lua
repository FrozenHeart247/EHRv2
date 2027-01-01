-- Checks for tests. A failed check stops its test.

local check = {}
local MARK = "check failed: "

local function fail(text)
    error(MARK .. text)
end

-- True when an error message came from a check, not from broken code.
function check.isFailure(message)
    return type(message) == "string" and message:find(MARK, 1, true) ~= nil
end

function check.equal(actual, expected, what)
    if actual ~= expected then
        fail(string.format("%sexpected %s, got %s", what and what .. ": " or "", tostring(expected), tostring(actual)))
    end
end

function check.isTrue(value, what)
    if value ~= true then
        fail((what or "value") .. ": expected true, got " .. tostring(value))
    end
end

function check.contains(text, part)
    if type(text) ~= "string" or not text:find(part, 1, true) then
        fail(string.format("expected text with '%s', got '%s'", part, tostring(text)))
    end
end

-- The list must be empty. Its items are shown, so a rule can report every offender at once.
function check.none(list, what)
    if #list > 0 then
        fail(what .. ":\n    " .. table.concat(list, "\n    "))
    end
end

-- The function must raise an error that contains `part`.
function check.raises(body, part)
    local ok, message = pcall(body)
    if ok then
        fail("expected an error with '" .. part .. "'")
    end
    check.contains(tostring(message), part)
end

return check
