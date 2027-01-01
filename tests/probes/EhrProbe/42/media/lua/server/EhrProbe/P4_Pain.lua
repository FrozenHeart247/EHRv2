-- Probe 4: pain and stiffness we add to a body part can be taken back exactly. Each case uses a pair of body parts: both
-- get the same vanilla values and the same injury, only the left one gets ours.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Beat = require "EhrProbe/Beat"
local Ledger = require "EhrProbe/Ledger"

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

local function part(player, name)
    return player:getBodyDamage():getBodyPart(BodyPartType[name])
end

local function change(case, body, value)
    Ledger.write(case[body], case.kind, value)
end

local function read(case, body)
    return Ledger.read(case[body], case.kind)
end

function P4.run(player)
    local want = P4.SHARE
    for _, case in ipairs(CASES) do
        case.left, case.right = part(player, case.part .. "_L"), part(player, case.part .. "_R")
        change(case, "left", case.start)
        change(case, "right", case.start)
        case.ledger = Ledger.new(case.left, case.kind, 0)
    end
    local function settle()
        for _, case in ipairs(CASES) do
            Ledger.settle(case.ledger, want)
        end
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
    local stopSettling, stopPausing = Beat.every(settle), Script.everyTick(pause)

    Beat.wait(24)
    for _, case in ipairs(CASES) do
        case.share = read(case, "left") - read(case, "right")
        case.shareWanted = case.kind == "pain" and want or math.min(want, 90 - read(case, "right"))
        case.before = read(case, "right")
        for _, body in ipairs({ "left", "right" }) do
            change(case, body, case.set or read(case, body) + case.add)
        end
    end
    Beat.wait(24)
    want = 0
    Beat.wait(3)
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
    local example = CASES[1]
    Out.info("p4.fading", "untouched part: 20 -> %.2f, +15, -> %.2f", example.before, read(example, "right"))
    stopSettling()
    stopPausing()
end

-- For the restart: a twin pair again, our share stays on the left part and is remembered in the saved state.
function P4.keep(player, state)
    local left, right = part(player, "LowerLeg_L"), part(player, "LowerLeg_R")
    left:setAdditionalPain(60)
    right:setAdditionalPain(60)
    local ledger = Ledger.new(left, "pain", 0)
    local function settle()
        Ledger.settle(ledger, P4.SHARE)
        state.share = ledger.ours
    end
    Beat.every(settle)
    Beat.wait(2)
end

function P4.release(player, state)
    local left, right = part(player, "LowerLeg_L"), part(player, "LowerLeg_R")
    local before = left:getAdditionalPain()
    local ledger = Ledger.new(left, "pain", state.share)
    Ledger.settle(ledger, 0)
    Out.check("p4.after_restart", before > right:getAdditionalPain() + P4.SHARE - 1
        and math.abs(left:getAdditionalPain() - right:getAdditionalPain()) <= 0.3,
        "loaded %.2f with our share %.2f, after removal %.3f, untouched twin %.3f", before, state.share,
        left:getAdditionalPain(), right:getAdditionalPain())
end

return P4
