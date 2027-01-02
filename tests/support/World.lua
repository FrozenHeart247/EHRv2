-- Loads the mods the way the game does, into a separate global table, and lets a test fire the game's events.
--
--   local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
--   world:fire("OnServerStarted")
--   world.log                          lines the mods printed
--   world:require("EHR2/Game/Air")     a module of the running mods

local Stub = require "support/Stub"
local Game = require "support/Game"
local Screen = require "support/Screen"
local Ui = require "support/Ui"

local World = {}
World.__index = World

-- Folders each role runs, in the game's order. A multiplayer client runs server/ too.
World.FOLDERS = {
    server = { "shared", "server" },
    client = { "shared", "client", "server" },
    single = { "shared", "client", "server" },
}

local LUA_GLOBALS = {
    "assert", "error", "getmetatable", "ipairs", "math", "pairs", "pcall", "rawequal", "rawget", "rawset", "select",
    "setmetatable", "string", "table", "tonumber", "tostring", "type", "unpack",
}

function World.luaFolder(mod)
    return "Contents/mods/" .. mod .. "/42/media/lua/"
end

-- Events.<name>.Add, only for events the game really has.
local function newEvents(handlers)
    local function event(_, name)
        if not host.classMentions("zombie.Lua.LuaEventManager", name) then
            error("the game has no event " .. tostring(name))
        end
        handlers[name] = handlers[name] or {}
        local function add(handler)
            table.insert(handlers[name], handler)
        end
        return { Add = add }
    end
    return setmetatable({}, { __index = event })
end

local function newGlobals(world, role)
    local env = {}
    for _, name in ipairs(LUA_GLOBALS) do
        env[name] = _G[name]
    end
    env._G = env
    env.Events = newEvents(world.handlers)
    env.isServer = function() return role == "server" end
    env.isClient = function() return role == "client" end
    env.print = function(text)
        world.log[#world.log + 1] = tostring(text)
    end
    env.getClimateManager = function()
        return Stub.new("zombie.iso.weather.ClimateManager", {
            getAirTemperatureForCharacter = function() return world.gameAirC end,
        })
    end
    world.game:install(env)
    Screen.install(env, world.game)
    if role ~= "server" then
        Ui.install(env, world.game)
    end
    env.require = function(name)
        return world:require(name)
    end
    return env
end

function World:run(path)
    if self.ran[path] == nil then
        local chunk = host.load(host.read(path), path, self.env)
        if type(chunk) == "string" then
            error(chunk)
        end
        local result = chunk()
        self.ran[path] = { result = result }
    end
    return self.ran[path].result
end

-- Like the game: a missing module gives nil and a line in the log, not an error. A module of the game itself is only
-- checked to be there, its tables come from support/Lua.
function World:require(name)
    for _, mod in ipairs(self.mods) do
        for _, folder in ipairs({ "shared", "client", "server" }) do
            local path = World.luaFolder(mod) .. folder .. "/" .. name .. ".lua"
            if host.exists(path) then
                return self:run(path)
            end
        end
    end
    for _, folder in ipairs({ "shared", "client" }) do
        if host.gameFileExists("media/lua/" .. folder .. "/" .. name .. ".lua") then
            return nil
        end
    end
    self.missing[#self.missing + 1] = name
    return nil
end

function World:fire(event, ...)
    for _, handler in ipairs(self.handlers[event] or {}) do
        handler(...)
    end
end

function World:logText()
    return table.concat(self.log, "\n")
end

-- options: role, mods, backwards (load each folder's files in reverse order), game (see Game.lua)
function World.start(options)
    local world = setmetatable({
        mods = options.mods, log = {}, handlers = {}, ran = {}, missing = {}, gameAirC = 10,
        game = options.game or Game.new(),
    }, World)
    world.env = newGlobals(world, options.role)
    for _, folder in ipairs(World.FOLDERS[options.role]) do
        local files = {}
        for _, mod in ipairs(options.mods) do
            for _, path in ipairs(host.files(World.luaFolder(mod) .. folder, ".lua")) do
                files[#files + 1] = path
            end
        end
        for i = 1, #files do
            world:run(files[options.backwards and #files + 1 - i or i])
        end
    end
    return world
end

return World
