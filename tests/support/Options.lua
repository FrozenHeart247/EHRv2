-- The mod's sandbox options as the game reads them from sandbox-options.txt.
--
--   Options.list()          { { name, type, min, max, default, page, translation }, ... }
--   Options.defaults()      name -> default

local Options = { PATH = "Contents/mods/ExtensiveHealthReworkV2/42/media/sandbox-options.txt" }

local function value(text)
    if text == "true" or text == "false" then
        return text == "true"
    end
    return tonumber(text) or text
end

function Options.list()
    local list = {}
    for name, body in host.read(Options.PATH):gmatch("option%s+ExtensiveHealthRework%.(%w+)%s*(%b{})") do
        local option = { name = name }
        for key, text in body:gmatch("(%w+)%s*=%s*([^,%s]+)%s*,") do
            option[key] = value(text)
        end
        list[#list + 1] = option
    end
    return list
end

function Options.defaults()
    local defaults = {}
    for _, option in ipairs(Options.list()) do
        defaults[option.name] = option.default
    end
    return defaults
end

return Options
