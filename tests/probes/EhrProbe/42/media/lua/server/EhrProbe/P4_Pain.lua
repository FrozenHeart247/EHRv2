-- Probe 4: pain and muscle strain that the real mod adds to a body part come off again. Each case uses a pair of body
-- parts: both get the same vanilla values and the same injury, only the left one gets ours.

-- A multiplayer client loads this folder too.
if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Beat = require "EhrProbe/Beat"
local Runtime = require "EHR2/Server/Runtime"

-- BodyPart.DamageUpdate lowers the fields by this much per unit of GameTime:getMultiplier(). Only the checks use it.
local RATE = { pain = 0.005, stiffness = 0.002 }

local P4 = { SHARE = 30 }

local CASES = {
    { name = "pain over existing pain", kind = "pain", part = "ForeArm", start = 20, add = 15 },
    { name = "pain over nothing", kind = "pain", part = "UpperLeg", start = 0, add = 15 },
    { name = "pain healed to zero", kind = "pain", part = "UpperArm", start = 20, set = 0 },
    { name = "stiffness", kind = "stiffness", part = "ForeArm", start = 20, add = 10 },
    { name = "stiffness near its limit", kind = "stiffness", part = "UpperLeg", start = 80, add = 5 },
    { name = "stiffness set to 100 by a fall", kind = "stiffness", part = "Hand", start = 10, set = 100 },
    { name = "stiffness that does not fade", kind = "stiffness", part = "Foot", start = 20, add = 10, paused = true },
}

-- What a health module of the mod would ask for in every step.
local wishes = {}

local function ask(patient)
    for _, wish in ipairs(wishes) do
        patient.body[wish.kind](patient.body, wish.part, P4.SHARE, { by = "probe" })
    end
end

Runtime.onStep("probe", ask)

local function part(player, name)
    return player:getBodyDamage():getBodyPart(BodyPartType[name])
end

local function read(case, body)
    if case.kind == "pain" then
        return case[body]:getAdditionalPain()
    end
    return case[body]:getStiffness()
end

local function change(case, body, value)
    if case.kind == "pain" then
        case[body]:setAdditionalPain(value)
    else
        case[body]:setStiffness(value)
    end
end

-- A wish reaches the body with the next step and the beat after it.
local function waitForStep()
    Script.gameMinutes(1.2)
    Beat.wait(3)
end

function P4.run(player)
    wishes = {}
    for _, case in ipairs(CASES) do
        case.left, case.right = part(player, case.part .. "_L"), part(player, case.part .. "_R")
        change(case, "left", case.start)
        change(case, "right", case.start)
        wishes[#wishes + 1] = { kind = case.kind, part = case.part .. "_L" }
    end
    -- Exercise stops the fading of stiffness for hours. Here the same effect: what faded in this tick is given back.
    local function pause()
        local faded = RATE.stiffness * getGameTime():getMultiplier()
        for _, case in ipairs(CASES) do
            if case.paused then
                change(case, "left", read(case, "left") + faded)
                change(case, "right", read(case, "right") + faded)
            end
        end
    end
    local stopPausing = Script.everyTick(pause)

    waitForStep()
    for _, case in ipairs(CASES) do
        case.share = read(case, "left") - read(case, "right")
        case.shareWanted = case.kind == "pain" and P4.SHARE or math.min(P4.SHARE, 90 - read(case, "right"))
        for _, body in ipairs({ "left", "right" }) do
            change(case, body, case.set or read(case, body) + case.add)
        end
    end
    waitForStep()
    wishes = {}
    waitForStep()
    for _, case in ipairs(CASES) do
        local left, right = read(case, "left"), read(case, "right")
        -- On a part without vanilla pain our share fades until the next beat, and an injury loses as much.
        local beat = RATE[case.kind] * Beat.UNITS * 1.2
        local tolerance = 0.03 + ((case.start == 0 or case.set) and beat or 0)
        Out.check("p4." .. case.name, math.abs(case.share - case.shareWanted) < 0.03 + beat
            and math.abs(left - right) <= tolerance,
            "our share %.2f (wanted %.2f); after removal %.4f, untouched twin %.4f", case.share, case.shareWanted, left,
            right)
    end
    stopPausing()
end

-- For the restart: a twin pair again. The server stops while the left part has our share.
function P4.keep(player)
    part(player, "LowerLeg_L"):setAdditionalPain(60)
    part(player, "LowerLeg_R"):setAdditionalPain(60)
    wishes = { { kind = "pain", part = "LowerLeg_L" } }
    waitForStep()
end

-- After the restart nobody asks for the pain any more. joined: what the copy said when the player appeared.
function P4.released(player, joined, state)
    waitForStep()
    local left, right = part(player, "LowerLeg_L"), part(player, "LowerLeg_R")
    Out.check("p4.after_restart", joined.share and joined.share > P4.SHARE - 1 and right:getAdditionalPain() > 1
        and math.abs(left:getAdditionalPain() - right:getAdditionalPain()) <= 0.3 and not state.applied.pain.LowerLeg_L,
        "our share in the saved state %s; now %.3f, untouched twin %.3f", tostring(joined.share),
        left:getAdditionalPain(), right:getAdditionalPain())
end

return P4
