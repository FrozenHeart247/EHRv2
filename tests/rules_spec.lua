-- Every mod file follows the code rules, and every rule is able to notice a breach.

local Rules = require "support/Rules"
local World = require "support/World"

local MODS = {
    { id = "ExtensiveHealthReworkV2", version = "EHR2/Core/Version" },
    { id = "IndoorClimateV2", version = "IndoorClimate2/Version" },
}

local function exists(name)
    for _, mod in ipairs(MODS) do
        for _, folder in ipairs({ "shared/", "client/", "server/" }) do
            if host.exists(World.luaFolder(mod.id) .. folder .. name .. ".lua") then
                return true
            end
        end
    end
    return false
end

local function everyFile(rule)
    local problems = {}
    for _, mod in ipairs(MODS) do
        local root = World.luaFolder(mod.id)
        local files = host.files(root, ".lua")
        check.isTrue(#files > 0, mod.id .. " has files")
        for _, path in ipairs(files) do
            for _, problem in ipairs(rule(path:sub(#root + 1), host.read(path), exists)) do
                problems[#problems + 1] = problem
            end
        end
    end
    return problems
end

test("files stay short", function() check.none(everyFile(Rules.size), "too long") end)
test("globals", function() check.none(everyFile(Rules.globals), "globals") end)
test("layers", function() check.none(everyFile(Rules.layers), "layers") end)
test("OnTick", function() check.none(everyFile(Rules.ticks), "OnTick") end)
test("functions have names", function() check.none(everyFile(Rules.names), "names") end)

test("no Lua file has the same path as a file of the game", function()
    local same = {}
    for _, mod in ipairs(MODS) do
        local root = World.luaFolder(mod.id)
        for _, path in ipairs(host.files(root, ".lua")) do
            if host.gameFileExists("media/lua/" .. path:sub(#root + 1)) then
                same[#same + 1] = path
            end
        end
    end
    check.none(same, "would replace a game file")
    check.isTrue(host.gameFileExists("media/lua/shared/luautils.lua"), "the game's files are visible")
end)

test("the two mods do not replace each other's files", function()
    local owner, same = {}, {}
    for _, mod in ipairs(MODS) do
        for _, folder in ipairs({ "common/", "42/" }) do
            local root = "Contents/mods/" .. mod.id .. "/" .. folder
            for _, path in ipairs(host.files(root, "")) do
                local name = path:sub(#root + 1):lower()
                if owner[name] and owner[name] ~= mod.id and name ~= "mod.info" then
                    same[#same + 1] = name
                end
                owner[name] = mod.id
            end
        end
    end
    check.none(same, "in both mods")
end)

for _, mod in ipairs(MODS) do
    test("mod.info of " .. mod.id, function()
        local root = "Contents/mods/" .. mod.id .. "/"
        local info = Rules.modInfo(host.read(root .. "42/mod.info"))
        local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2", "IndoorClimateV2" } })
        local version = world:require(mod.version)
        check.equal(info.id, mod.id, "id")
        check.isTrue(Rules.isGoodId(info.id), "id characters")
        check.equal(version.MOD_ID, info.id, "Version.MOD_ID")
        check.equal(version.VERSION, info.modversion, "Version.VERSION")
        check.isTrue(host.exists(root .. "common/" .. info.poster), "poster")
        check.isTrue(host.exists(root .. "common/" .. info.icon), "icon")
    end)
end

test("only the addon depends on the other mod", function()
    local ehr = Rules.modInfo(host.read("Contents/mods/ExtensiveHealthReworkV2/42/mod.info"))
    local climate = Rules.modInfo(host.read("Contents/mods/IndoorClimateV2/42/mod.info"))
    check.equal(ehr.require, nil)
    check.equal(climate.require, "\\ExtensiveHealthReworkV2")
    check.equal(ehr.incompatible, "\\ExtensiveHealthReworkEvolved,\\EHR,\\ExtensiveHealthRedone")
    check.equal(climate.incompatible, "\\IndoorClimateLiteB42,\\IndoorClimateRedone")
end)

-- The rules themselves.

local DOMAIN, SERVER = "shared/EHR2/Domain/Blood/Blood.lua", "server/EHR2/Server/Cycle.lua"

local BREACHES = {
    { Rules.size, SERVER, ("local a = 1\n"):rep(401), "401 lines" },
    { Rules.globals, SERVER, "total = 1", "sets global total" },
    { Rules.globals, SERVER, "local function f() return getPlayr(0) end", "unknown global getPlayr" },
    { Rules.globals, DOMAIN, "local function f() return getPlayer() end", "calls the game: getPlayer" },
    { Rules.globals, SERVER, "local ok = pcall(print)", "uses pcall" },
    { Rules.layers, DOMAIN, 'local Air = require "EHR2/Game/Air"', "may not require EHR2/Game/Air" },
    { Rules.layers, "shared/EHR2/Game/Body.lua", 'local M = require("EHR2/Server/Main")', "may not require EHR2/Server" },
    { Rules.layers, "client/EHR2/Client/Panel.lua", "local M = require 'EHR2/Server/Main'", "may not require" },
    { Rules.layers, SERVER, 'local V = require "IndoorClimate2/Version"', "may not require IndoorClimate2" },
    { Rules.layers, SERVER, 'local N = require "EHR2/Core/Nothing"', "missing module" },
    { Rules.layers, "shared/Other/File.lua", "", "no known layer" },
    { Rules.ticks, SERVER, "Events.OnTick.Add(print)", "uses OnTick" },
    { Rules.names, SERVER, "return { f = function() return 1 end }", "without a name" },
}

for i, breach in ipairs(BREACHES) do
    test("rule " .. i .. " notices: " .. breach[4], function()
        local problems = breach[1](breach[2], breach[3], exists)
        check.equal(#problems, 1, "problems")
        check.contains(problems[1], breach[4])
    end)
end

test("comments do not count as code", function()
    check.none(Rules.ticks(SERVER, "-- no OnTick here\n--[[ OnTick ]]"), "comment")
    check.none(Rules.layers(DOMAIN, '-- require "EHR2/Game/Air"', exists), "comment")
end)

test("ids with other characters are refused", function()
    for _, bad in ipairs({ "", "My Mod", "Mod!", "Mod'", "Мод" }) do
        check.equal(Rules.isGoodId(bad), false, bad)
    end
end)
