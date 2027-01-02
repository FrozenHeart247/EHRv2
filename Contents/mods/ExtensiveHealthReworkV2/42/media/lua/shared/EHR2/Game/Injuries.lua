-- What the body of a character looks like right now, for the panel: the overall health and the parts with something on
-- them. It shows nothing the game's own health window would not show.
--
--   Injuries.read(player)  -> {
--       health = 87,                    0 to 100
--       firstAid = 3,                   of the one who looks
--       parts = { {
--           part = "ForeArm_L",         a name from Domain/BodyParts
--           bleeding, deep, cut, scratch, bite, glass, bullet, burn = true
--           cutTime, scratchTime, fracture, splint, stitch = numbers of the game, nil when there is none
--           needsWash = true            a burn
--           bandage = "clean" | "dirty"
--           infection = 0 to 10         of the wound, not the one from a bite
--           plantain, comfrey, garlic = true
--           pain, stiffness = 0 to 100
--       }, ... },
--   }

local PARTS = require "EHR2/Domain/BodyParts"

local Injuries = {}

local function positive(value)
    return value > 0 and value or nil
end

local function bandageOf(part)
    if not part:bandaged() then
        return nil
    end
    return part:getBandageLife() > 0 and "clean" or "dirty"
end

-- Most parts of most characters are well, so the long list of questions is asked only about the others.
local function isWell(part, pain, stiffness)
    return pain < 1 and stiffness < 1 and not part:HasInjury() and not part:bandaged() and not part:stitched()
        and part:getSplintFactor() == 0
end

local function readPart(part, name)
    local pain, stiffness = part:getAdditionalPain(), part:getStiffness()
    if isWell(part, pain, stiffness) then
        return nil
    end
    return {
        part = name, pain = pain, stiffness = stiffness,
        bleeding = part:bleeding(), deep = part:isDeepWounded(), bite = part:bitten(), glass = part:haveGlass(),
        bullet = part:haveBullet(), cut = part:isCut(), cutTime = positive(part:getCutTime()), scratch = part:scratched(),
        scratchTime = positive(part:getScratchTime()), burn = part:getBurnTime() > 0, needsWash = part:isNeedBurnWash(),
        fracture = positive(part:getFractureTime()), splint = positive(part:getSplintFactor()),
        stitch = part:stitched() and part:getStitchTime() or nil, bandage = bandageOf(part),
        infection = part:isInfectedWound() and part:getWoundInfectionLevel() or nil,
        plantain = part:getPlantainFactor() > 0, comfrey = part:getComfreyFactor() > 0,
        garlic = part:getGarlicFactor() > 0,
    }
end

function Injuries.read(player)
    local body, parts = player:getBodyDamage(), {}
    for _, name in ipairs(PARTS) do
        parts[#parts + 1] = readPart(body:getBodyPart(BodyPartType[name]), name)
    end
    return { health = body:getOverallBodyHealth(), firstAid = player:getPerkLevel(Perks.Doctor), parts = parts }
end

return Injuries
