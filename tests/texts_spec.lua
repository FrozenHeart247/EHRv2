-- Every text tells the truth about the numbers in the code. English comes first: the game shows the English text when a
-- language has none, so Russian may have fewer texts, but not wrong ones. If a Russian text fails here, delete it or
-- translate it again.

local World = require "support/World"

local LUA = World.luaFolder("ExtensiveHealthReworkV2")
local MEDIA = LUA:gsub("lua/$", "")
local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local DebugActions = world:require("EHR2/Core/DebugActions")
local Registry = world:require("EHR2/Domain/Conditions/Registry")
local Immunity = world:require("EHR2/Domain/Immunity/Immunity")
local Drugs = world:require("EHR2/Domain/Medication/Drugs")
local Loads = world:require("EHR2/Domain/Medication/Loads")
world:require("EHR2/Domain/Conditions/Engine")
world:require("EHR2/Domain/Conditions/Weather/Exposure")
world:require("EHR2/Domain/Medication/Medication")

local function textsOf(language, file)
    local texts = {}
    for key, text in host.read(LUA .. "shared/Translate/" .. language .. "/" .. file .. ".json")
        :gmatch('"([^"]+)": "(.-[^\\])"[,\n\r]') do
        texts[key] = text
    end
    return texts
end

local function missingIn(file, keys)
    local texts, missing = textsOf("EN", file), {}
    for _, key in ipairs(keys) do
        if not texts[key] then
            missing[#missing + 1] = key
        end
    end
    return missing
end

test("every line, disease and debug action has a text", function()
    local keys = {}
    for _, path in ipairs(host.files(LUA, ".lua")) do
        for key in host.read(path):gsub("%-%-[^\n]*", ""):gmatch('"(IGUI_EHR2_[%w_]*[%w])"') do
            keys[#keys + 1] = key
        end
    end
    check.isTrue(#keys > 10, "keys in the code: " .. #keys)
    for _, def in ipairs(Registry.all()) do
        keys[#keys + 1] = "IGUI_EHR2_Condition_" .. def.id
    end
    for _, action in ipairs(DebugActions.all()) do
        keys[#keys + 1] = DebugActions.textKey(action)
        check.isTrue(#action.values() > 0, action.id .. " has values")
    end
    check.none(missingIn("IG_UI", keys), "missing texts")
end)

-- -> the places for numbers and names in a text, as "12"
local function placesOf(text)
    local places = ""
    for i = 1, 9 do
        places = places .. (text:find("%" .. i, 1, true) and i or "")
    end
    return places
end

test("a Russian text belongs to an English one and has the same places for numbers", function()
    for _, file in ipairs({ "IG_UI", "ItemName", "Sandbox", "Tooltip", "UI" }) do
        local english = textsOf("EN", file)
        for key, text in pairs(textsOf("RU", file)) do
            check.isTrue(english[key] ~= nil, "EN " .. key)
            check.equal(placesOf(text), placesOf(english[key]), "places in " .. key)
        end
    end
end)

-- Items whose script, name, picture and tooltip belong to the mod.
local function ownDrugs()
    local own = {}
    for _, drug in ipairs(Drugs.all()) do
        local name = drug.item:match("^ExtensiveHealth%.(.+)$")
        if name then
            own[#own + 1] = { name = name, drug = drug }
        end
    end
    return own
end

test("every drug of the mod is an item with a name, a picture and a tooltip", function()
    local script, names, tips = host.read(MEDIA .. "scripts/EHR2_Medicine.txt"), {}, {}
    for _, own in ipairs(ownDrugs()) do
        local body = script:match("item " .. own.name .. "%s*(%b{})")
        check.isTrue(body ~= nil, "a script of " .. own.name)
        check.contains(body, "OnEat = EHR2Items.take,")
        check.contains(body, "Tooltip = Tooltip_EHR2_" .. own.name .. ",")
        check.contains(body, "Icon = " .. own.name .. ",")
        local delta = tonumber(body:match("UseDelta = ([%d%.]+)"))
        -- The game counts only whole uses: at 0.1666667 a bottle of six doses has five.
        check.isTrue(not delta or math.floor(1 / delta) == math.floor(1 / delta + 0.5), "whole doses in " .. own.name)
        check.isTrue(host.exists(MEDIA .. "textures/Item_" .. own.name .. ".png"), "a picture of " .. own.name)
        names[#names + 1], tips[#tips + 1] = "ExtensiveHealth." .. own.name, "Tooltip_EHR2_" .. own.name
    end
    check.none(missingIn("ItemName", names), "missing names")
    check.none(missingIn("Tooltip", tips), "missing tooltips")
    for name in script:gmatch("item (%w+)") do
        check.isTrue(Drugs.get("ExtensiveHealth." .. name) ~= nil, name .. " is a drug")
    end
end)

local LOAD_WORDS = { liver = "liver", stomach = "stomach", drowsiness = "drows" }

local function linesOf(text)
    return select(2, text:gsub("<br>", ""))
end

-- A bought drug tells everything, a homemade one only that nobody knows. The game's Lua cannot read Russian words in a
-- source file, so the Russian text is compared by its numbers and lines.
test("the tooltips tell the numbers of the code", function()
    local english, russian = textsOf("EN", "Tooltip"), textsOf("RU", "Tooltip")
    for _, drug in ipairs(Drugs.all()) do
        local name = drug.item:match("%.(.+)$")
        local key = "Tooltip_EHR2_" .. name
        check.equal(linesOf(russian[key] or english[key]), linesOf(english[key]), "lines of " .. name)
        if not english[key]:find("Homemade", 1, true) then
            local every = tostring(drug.every):gsub("%.0$", "")
            check.contains(english[key], " " .. every .. " hours")
            check.contains(russian[key] or " " .. every:gsub("%.", ",") .. " ", " " .. every:gsub("%.", ",") .. " ")
            for kind in pairs(drug.loads) do
                check.contains(english[key], LOAD_WORDS[kind])
            end
            for _, text in pairs({ english[key], russian[key] }) do
                for _, relief in pairs(drug.relief) do
                    check.contains(text, "-" .. math.floor(relief * 100 + 0.5) .. "%%")
                end
                check.contains(text, tostring(drug.immunityAtMost or ""))
            end
        end
    end
end)

-- What the English tooltips call the levels of each load.
local PRICES = {
    liver = { "makes sick", "harms" },
    stomach = { "nausea and stomach pain", "hunger" },
    drowsiness = { "very tired and weak" },
}

-- The number of the level at this load, 0 when nothing is felt.
local function levelNumber(kind, load)
    local found = Loads.levelOf(kind, load)
    for number, level in ipairs(Loads.KINDS[kind]) do
        if level == found then
            return number
        end
    end
    return 0
end

-- How many doses at once it takes until this load is felt.
local function dosesUntilFelt(kind, load)
    local count = 1
    while levelNumber(kind, count * load) == 0 do
        count = count + 1
    end
    return count
end

-- Whether another load of the same drug is felt sooner, so that nobody notices this one.
local function isHiddenByOther(drug, kind)
    for other, load in pairs(drug.loads) do
        if dosesUntilFelt(other, load) < dosesUntilFelt(kind, drug.loads[kind]) then
            return true
        end
    end
    return false
end

-- The worst that another drug can do together with a dose of this one.
local function worstWith(drug, kind)
    local worst = 0
    for _, other in ipairs(Drugs.all()) do
        if other ~= drug and other.loads[kind] then
            worst = math.max(worst, levelNumber(kind, drug.loads[kind] + other.loads[kind]))
        end
    end
    return worst
end

-- The line of the tooltip about this load.
local function lineAbout(text, kind)
    for line in text:gsub("<br>", "\n"):gmatch("[^\n]+") do
        if line:lower():find(LOAD_WORDS[kind], 1, true) and not line:find("infections", 1, true) then
            return line
        end
    end
end

test("the tooltips tell what two doses at once and two drugs together do", function()
    local english = textsOf("EN", "Tooltip")
    for _, drug in ipairs(Drugs.all()) do
        local name = drug.item:match("%.(.+)$")
        local text = english["Tooltip_EHR2_" .. name]
        for kind, load in pairs(text:find("Homemade", 1, true) and {} or drug.loads) do
            local line, twice, other = lineAbout(text, kind), levelNumber(kind, 2 * load), worstWith(drug, kind)
            check.equal(line:find("second dose", 1, true) ~= nil, twice > 0, name .. ": a second dose, " .. kind)
            if dosesUntilFelt(kind, load) == 3 and not isHiddenByOther(drug, kind) then
                check.contains(line, "a third dose too early")
            end
            check.equal(line:find("another", 1, true) ~= nil, other > 0, name .. ": another drug, " .. kind)
            check.contains(line, PRICES[kind][1])
            if twice > 1 then
                check.contains(line, "a second dose too early " .. PRICES[kind][2])
            end
            check.isTrue(other < 2, name .. " with another drug is worse than the text says, " .. kind)
        end
    end
end)

test("the trait is the same one everywhere, and its text tells its numbers", function()
    local script = host.read(MEDIA .. "scripts/EHR2_Traits.txt")
    local id = script:match("character_trait_definition (%S+)")
    check.contains(script, "CharacterTrait = " .. id .. ",")
    check.contains(script, "Cost = -6,")
    check.contains(host.read(MEDIA .. "registries.lua"), '"' .. id .. '"')
    check.contains(host.read(LUA .. "shared/EHR2/Game/Sensors.lua"), '"' .. id .. '"')
    local keys = {}
    for key in script:gmatch("UI_trait_[%w_]+") do
        keys[#keys + 1] = key
    end
    check.equal(#keys, 2, "the name and the description")
    check.none(missingIn("UI", keys), "missing texts")
    local p = { seen = { isSickly = true }, settings = { ImmunitySystemEnabled = false } }
    local factor = tostring(Immunity.sickliness(p))
    check.contains(textsOf("EN", "UI")[keys[2]], " " .. factor .. " times")
    check.contains(textsOf("EN", "UI")[keys[2]], " 25 points")
    local russian = textsOf("RU", "UI")[keys[2]]
    if russian then
        check.contains(russian, " " .. factor:gsub("%.", ",") .. " ")
        check.contains(russian, " 25 ")
    end
end)
