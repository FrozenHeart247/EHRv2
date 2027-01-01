-- How fast open wounds drain blood. The game itself keeps how strongly a part bleeds: BodyPart.bleedingTime, "bleeding
-- Time" in the health panel of the debug mode. It depends on the wound and the part, fades by itself, ten times faster
-- under a bandage, and never ends while there is glass inside. We only turn this strength into millilitres.
--
-- The strength fades in real time, whatever the length of the day. The blood has to follow: in a longer day a game
-- minute of bleeding costs more, and one and the same wound costs as much as on any server.

local Wounds = {}

-- ml in a real minute for each point of strength, at a BloodLossMultiplier of 1. A wound is described by its worst
-- feature; "other" is a bleeding without a visible wound. A burn alone does not bleed.
local KINDS = { deep = 55, bullet = 35, glass = 20, cut = 5, other = 5, bite = 4, scratch = 1 }

-- These stop by themselves before they become deadly, see Blood.SPARED.
local SHALLOW = { cut = true, other = true, bite = true, scratch = true }

-- A wound of the belly, the head or the neck can have a strength of 20 and more. Above this it bleeds no faster, so that
-- there is time for a bandage.
local STRONGEST = 7
-- A deep wound bleeds at least this strongly until it stops. The blood lost goes with the square of the strength, so the
-- weakest ones, a hand of a fast healer, would otherwise stop just before they become deadly.
local WEAKEST_DEEP = 2

local MINUTES_IN_DAY = 24 * 60

local function strengthOf(wound)
    local weakest = wound.kind == "deep" and wound.strength > 0 and WEAKEST_DEEP or 0
    return math.max(weakest, math.min(STRONGEST, wound.strength))
end

-- bleeding: a list of { part, kind, strength }. minutesPerDay: real minutes in a game day.
-- Returns two numbers in ml per game minute: what the serious wounds take and what the shallow ones take.
function Wounds.lossPerMinute(bleeding, settings, minutesPerDay)
    local serious, shallow = 0, 0
    for _, wound in ipairs(bleeding) do
        local loss = KINDS[wound.kind] * strengthOf(wound)
        if SHALLOW[wound.kind] then
            shallow = shallow + loss
        else
            serious = serious + loss
        end
    end
    local scale = settings.BloodLossMultiplier * minutesPerDay / MINUTES_IN_DAY
    return serious * scale, shallow * scale
end

return Wounds
