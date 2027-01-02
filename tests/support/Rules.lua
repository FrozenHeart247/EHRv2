-- The code rules of docs/ARCHITECTURE.md (sections 3 and 15) as functions: each takes a file's path inside media/lua
-- and its text, and returns a list of problems.

local Rules = {}

Rules.MAX_LINES = 400

-- What a file of each layer may require. A new folder has to be added here before it can be used.
Rules.LAYERS = {
    { folder = "shared/EHR2/Core/", uses = { "EHR2/Core/" } },
    { folder = "shared/EHR2/Domain/", uses = { "EHR2/Core/", "EHR2/Domain/" } },
    { folder = "shared/EHR2/Game/", uses = { "EHR2/Core/", "EHR2/Domain/", "EHR2/Game/" } },
    { folder = "shared/EHR2/Actions/", uses = { "EHR2/Game/", "TimedActions/" } },
    { folder = "shared/EHR2/ViewModel/", uses = { "EHR2/Core/", "EHR2/Domain/", "EHR2/ViewModel/" } },
    { folder = "server/EHR2/Server/", uses = { "EHR2/Core/", "EHR2/Domain/", "EHR2/Game/", "EHR2/Server/" } },
    { folder = "client/EHR2/Client/", uses = { "EHR2/Core/", "EHR2/Game/", "EHR2/Actions/", "EHR2/ViewModel/", "EHR2/Client/",
        "ISUI/", "XpSystem/", "PZAPI/" } },
    { folder = "shared/IndoorClimate2/", uses = { "EHR2/Core/", "EHR2/Game/", "IndoorClimate2/" } },
    { folder = "server/IndoorClimate2/", uses = { "EHR2/Core/", "EHR2/Game/", "IndoorClimate2/" } },
}

-- Modules of the game itself.
local GAME_MODULES = { "TimedActions/", "ISUI/", "XpSystem/", "PZAPI/" }

-- Globals of our own: the game finds timed actions and the functions of items by name.
local OWN_GLOBALS = { folder = "shared/EHR2/Actions/", start = "EHR2" }

-- Layers that never call the game.
local PURE = { "shared/EHR2/Core/", "shared/EHR2/Domain/", "shared/EHR2/ViewModel/" }

-- The only files that may use OnTick.
local TICK_FILES = { ["server/EHR2/Server/Main.lua"] = true, ["client/EHR2/Client/Main.lua"] = true }

-- The only files that may use pcall: the borders with other mods.
local PCALL_FILES = { ["shared/EHR2/Game/Air.lua"] = true }

local LUA = {}
for _, name in ipairs({ "assert", "error", "ipairs", "math", "pairs", "pcall", "print", "rawget", "rawset", "require",
    "select", "setmetatable", "getmetatable", "string", "table", "tonumber", "tostring", "type", "unpack" }) do
    LUA[name] = true
end

local GAME = { Events = true, ModData = true, SandboxVars = true, CharacterStat = true, BodyPartType = true,
    Capability = true, CharacterTrait = true, ItemTag = true, Perks = true, ResourceLocation = true, UIFont = true, UIManager = true,
    IsoPlayer = true, ItemBodyLocation = true, ProceduralDistributions = true, Color = true, PZAPI = true,
    JoypadState = true, xpSystemText = true, IsoWorld = true }
-- Classes and functions that the game's own Lua files make.
for _, name in ipairs({ "ISInventoryPane", "ISBaseTimedAction", "ISCollapsableWindow", "ISContextMenu", "ISTimedActionQueue",
    "ISPanel", "ISLayoutManager", "ISMouseDrag", "ISBodyPartPanel", "ISHealthPanel", "ISCharacterScreen",
    "ISCharacterInfo", "ISCharacterProtection", "ISClothingInsPanel", "ISCharacterInfoWindow", "ISEquippedItem",
    "getPlayerInfoPanel", "getPlayerScreenLeft", "getPlayerScreenTop" }) do
    GAME[name] = true
end
for _, name in ipairs(host.gameFunctions()) do
    GAME[name] = true
end

local function startsWith(text, start)
    return text:sub(1, #start) == start
end

local function startsWithAny(text, starts)
    for _, start in ipairs(starts) do
        if startsWith(text, start) then
            return true
        end
    end
    return false
end

-- Source without comments, so a rule does not trip over words in them.
local function code(source)
    return (source:gsub("%-%-%[%[.-%]%]", ""):gsub("%-%-[^\n]*", ""))
end

function Rules.size(path, source)
    local _, breaks = source:gsub("\n", "")
    if breaks > Rules.MAX_LINES then
        return { path .. " has " .. breaks .. " lines" }
    end
    return {}
end

function Rules.globals(path, source)
    local problems = {}
    local pure = startsWithAny(path, PURE)
    for _, use in ipairs(host.globals(source, path)) do
        local where = string.format("%s:%d ", path, use.line)
        local isOwn = startsWith(use.name, OWN_GLOBALS.start)
            and (not use.write and not pure or startsWith(path, OWN_GLOBALS.folder))
        if isOwn then
            -- Nothing to check.
        elseif use.write then
            problems[#problems + 1] = where .. "sets global " .. use.name
        elseif use.name == "pcall" and not PCALL_FILES[path] then
            problems[#problems + 1] = where .. "uses pcall"
        elseif GAME[use.name] and pure and not LUA[use.name] then
            problems[#problems + 1] = where .. "calls the game: " .. use.name
        elseif not LUA[use.name] and not GAME[use.name] then
            problems[#problems + 1] = where .. "reads unknown global " .. use.name
        end
    end
    return problems
end

-- `exists(name)` tells whether a module with this require name is there.
function Rules.layers(path, source, exists)
    local uses
    for _, layer in ipairs(Rules.LAYERS) do
        if startsWith(path, layer.folder) then
            uses = layer.uses
        end
    end
    if not uses then
        return { path .. " is in no known layer, see Rules.LAYERS" }
    end
    local problems = {}
    for name in code(source):gmatch("require%s*%(?%s*[\"']([^\"']+)[\"']") do
        if not startsWithAny(name, uses) then
            problems[#problems + 1] = path .. " may not require " .. name
        elseif not startsWithAny(name, GAME_MODULES) and not exists(name) then
            problems[#problems + 1] = path .. " requires a missing module " .. name
        end
    end
    return problems
end

function Rules.ticks(path, source)
    if not TICK_FILES[path] and code(source):find("OnTick", 1, true) then
        return { path .. " uses OnTick" }
    end
    return {}
end

function Rules.names(path, source)
    local problems = {}
    for _, line in ipairs(host.unnamedFunctions(source, path)) do
        problems[#problems + 1] = string.format("%s:%d has a function without a name, give it one", path, line)
    end
    return problems
end

-- mod.info as a table.
function Rules.modInfo(text)
    local info = {}
    for line in text:gmatch("[^\r\n]+") do
        local key, value = line:match("^(%w+)=(.*)$")
        if key then
            info[key] = value
        end
    end
    return info
end

-- 42.23 turns ModStorage off for an id it does not accept. Our ids use letters and digits only.
function Rules.isGoodId(id)
    return type(id) == "string" and id:match("^%w+$") ~= nil
end

return Rules
