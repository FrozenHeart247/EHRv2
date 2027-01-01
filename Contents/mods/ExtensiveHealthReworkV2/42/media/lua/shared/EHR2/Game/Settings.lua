-- The sandbox settings of the mod: Settings.BloodLossMultiplier. Defaults and limits are only in sandbox-options.txt,
-- the game fills them in. A name that is not there is an error, never a silent default.

local function read(_, name)
    local value = SandboxVars.ExtensiveHealthRework[name]
    if value == nil then
        error("there is no sandbox setting " .. tostring(name))
    end
    return value
end

return setmetatable({}, { __index = read })
