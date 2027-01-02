-- When the body does not recover by itself: hungry, thirsty, tired, stressed or in pain, as the settings say. The
-- wounds keep closing at the game's own pace, only the overall health stands still.
--
--   Healing.declare(schema)     adds the section "healing": { [reason] = true }, for the panel
--   Healing.step(p)

local Healing = {}

-- At this health the body heals even when it is tired, so that nobody is stuck at the edge of death.
local NEARLY_DEAD = 10

local REASONS = {
    { name = "hunger", setting = "HealingRequiresFed", limit = 0.3 },
    { name = "thirst", setting = "HealingRequiresHydrated", limit = 0.3 },
    { name = "fatigue", setting = "HealingRequiresRested", limit = 0.5 },
    { name = "stress", setting = "HealingRequiresCalm", limit = 0.5 },
    { name = "pain", setting = "HealingRequiresNoPain", limit = 5 },
}

local function fresh()
    return {}
end

local function isValid(healing)
    for _, isReason in pairs(healing) do
        if isReason ~= true then
            return false
        end
    end
    return true
end

local function view(healing)
    return healing
end

function Healing.declare(schema)
    schema:section("healing", { fresh = fresh, isValid = isValid, view = view })
end

-- Who sleeps is resting.
local function counts(p, reason)
    return reason.name ~= "fatigue" or not p.seen.isAsleep and p.seen.health > NEARLY_DEAD
end

function Healing.step(p)
    local healing = {}
    for _, reason in ipairs(REASONS) do
        if p.settings[reason.setting] and p.seen[reason.name] > reason.limit and counts(p, reason) then
            healing[reason.name] = true
            p.body:stopHealing()
        end
    end
    p.state.healing = healing
end

return Healing
