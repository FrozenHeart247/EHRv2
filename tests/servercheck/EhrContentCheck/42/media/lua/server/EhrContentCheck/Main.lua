-- Asks the running game what it made of the mod's scripts. A mistake there gives no error that names the mod: an unknown
-- tag or property is simply ignored, and the item lacks its menu or does nothing. Names and tooltips cannot be seen
-- here: a dedicated server reads the texts before it knows its mods.

if not isServer() then
    return
end

local Drugs = require "EHR2/Domain/Medication/Drugs"

local problems = {}

local function expect(what, actual, expected)
    if actual ~= expected then
        problems[#problems + 1] = string.format("%s is %s instead of %s", what, tostring(actual), tostring(expected))
    end
end

local function checkItem(drug)
    local item = instanceItem(drug.item)
    if not item then
        problems[#problems + 1] = "no item " .. drug.item
        return
    end
    local isFood = instanceof(item, "Food")
    expect("OnEat of " .. drug.item, item:getOnEat(), "EHR2Items.take")
    if not isFood then
        expect("the pill menu of " .. drug.item, instanceof(item, "DrainableComboItem")
            and item:hasTag(ItemTag.CONSUMABLE), true)
    end
    print(string.format("[EHR2][Check] %s, %s uses", drug.item, isFood and "1" or tostring(item:getMaxUses())))
end

local function checkTrait()
    local trait = CharacterTrait.get(ResourceLocation.of("ExtensiveHealth:sickly"))
    local definition = trait and CharacterTraitDefinition.getCharacterTraitDefinition(trait)
    if not definition then
        problems[#problems + 1] = "no trait ExtensiveHealth:sickly"
        return
    end
    expect("the cost of the trait", definition:getCost(), -6)
end

-- The last one does not exist, so that a game that knows everything is noticed.
local function checkSounds()
    for name, isThere in pairs({ VoiceMaleEhrSevereCough = true, VoiceFemaleEhrSevereCough = true,
        VoiceMaleEhrNobody = false }) do
        expect("the sound " .. name, GameSounds.isKnownSound(name), isThere)
    end
    print("[EHR2][Check] sounds")
end

local function check()
    expect("EHR2Items.take", type(EHR2Items.take), "function")
    for _, drug in ipairs(Drugs.all()) do
        checkItem(drug)
    end
    checkTrait()
    checkSounds()
    for _, problem in ipairs(problems) do
        print("[EHR2][Check] ERROR: " .. problem)
    end
    print("[EHR2][Check] finished")
end

Events.OnServerStarted.Add(check)
