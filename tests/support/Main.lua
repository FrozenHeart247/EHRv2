-- Runs one test file. KahluaRunner sets `host` (files and game classes) and `SPEC` (the file to run).
--
-- A test file registers tests:  test("what must hold", function() check.equal(actual, expected) end)

local loaded = {}

-- require for test code only: "support/World" -> tests/support/World.lua. Mod files get the require of World.lua.
function require(name)
    if loaded[name] == nil then
        local path = "tests/" .. name .. ".lua"
        local chunk = host.load(host.read(path) or error("no such test module: " .. path), path, _G)
        if type(chunk) == "string" then
            error(chunk)
        end
        loaded[name] = chunk() or true
    end
    return loaded[name]
end

local tests = {}

function test(name, body)
    tests[#tests + 1] = { name = name, body = body }
end

check = require "support/Check"

local chunk = host.load(host.read(SPEC), SPEC, _G)
if type(chunk) == "string" then
    error(chunk)
end
chunk()

local failed = 0
for _, entry in ipairs(tests) do
    local ok, message, trace = pcall(entry.body)
    if not ok then
        failed = failed + 1
        host.write("FAIL " .. SPEC .. ": " .. entry.name)
        host.write("  " .. tostring(message))
        if not check.isFailure(message) then
            host.write("  " .. tostring(trace))
        end
    end
end
host.write(string.format("%s: %d of %d passed", SPEC, #tests - failed, #tests))
return failed == 0 and #tests > 0
