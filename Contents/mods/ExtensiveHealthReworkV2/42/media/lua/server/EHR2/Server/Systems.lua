-- The health modules in the order of their steps (docs/ARCHITECTURE.md, section 6).

if isClient() then
    return
end

local Blood = require "EHR2/Domain/Blood/Blood"
local Runtime = require "EHR2/Server/Runtime"

Blood.declare(Runtime.schema)
Runtime.onStep("blood", Blood.step)
