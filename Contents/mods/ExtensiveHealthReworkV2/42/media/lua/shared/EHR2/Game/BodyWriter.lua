-- The only place that changes the pain, the muscle strain and the health of a character, by the wishes in BodyPlan.
--
--   BodyWriter.declare(schema)     adds the section "applied": our shares, so that they can be taken back after a load
--   BodyWriter.strike(patient)     after a step: damage, waking and death -> true when the character was killed
--   BodyWriter.settle(patient)     every beat: pain and stiffness of the parts where we have a share
--
-- patient = { player, state, body, ledgers }

local Ledger = require "EHR2/Core/Ledger"
local BodyParts = require "EHR2/Domain/BodyParts"
local Transport = require "EHR2/Game/Transport"

local BodyWriter = {}

local FIELDS = {
    -- The game cuts stiffness off at 100, and what it adds above that would be lost. So we stop a little below.
    stiffness = { get = "getStiffness", set = "setStiffness", limit = 90 },
    pain = { get = "getAdditionalPain", set = "setAdditionalPain" },
}

local function fresh()
    return { pain = {}, stiffness = {} }
end

local isPart = {}
for _, name in ipairs(BodyParts) do
    isPart[name] = true
end

-- A client can have changed them. The game knows more names than a body has parts and fails on those.
local function areShares(shares)
    if type(shares) ~= "table" then
        return false
    end
    for part, amount in pairs(shares) do
        if not isPart[part] or type(amount) ~= "number" or not (amount >= 0 and amount < math.huge) then
            return false
        end
    end
    return true
end

local function isValid(applied)
    return areShares(applied.pain) and areShares(applied.stiffness)
end

function BodyWriter.declare(schema)
    schema:section("applied", { fresh = fresh, isValid = isValid })
end

function BodyWriter.strike(patient)
    local plan, player = patient.body, patient.player
    if plan.killedBy then
        -- The argument is the killer. As in the game's own die(): whoever wounded the player, or nobody.
        player:Kill(player:getAttackedBy())
        return true
    end
    local lost, body = plan.lost, player:getBodyDamage()
    if plan.ceiling then
        lost = math.max(lost, body:getOverallBodyHealth() - plan.ceiling)
    end
    if lost > 0 then
        body:ReduceGeneralHealth(lost)
    end
    if plan.isWaking then
        -- forceAwake() works only on the side of the player. On a server it would change nothing for them.
        Transport.toClient(player, "wake", { player = player:getPlayerNum() })
    end
    return false
end

local function settlePart(patient, kind, name, want)
    local field, applied, ledgers = FIELDS[kind], patient.state.applied[kind], patient.ledgers[kind]
    local entry = ledgers[name]
    if not entry then
        local part = patient.player:getBodyDamage():getBodyPart(BodyPartType[name])
        entry = { part = part, ledger = Ledger.new(part[field.get](part), applied[name] or 0, field.limit) }
        ledgers[name] = entry
    end
    local part, ledger = entry.part, entry.ledger
    part[field.set](part, ledger:settle(part[field.get](part), want))
    ledger:wrote(part[field.get](part))
    if want > 0 then
        applied[name] = ledger.ours
    else
        applied[name], ledgers[name] = nil, nil
    end
end

function BodyWriter.settle(patient)
    for kind in pairs(FIELDS) do
        local wanted, finished = patient.body.shares[kind], {}
        for name, amount in pairs(wanted) do
            settlePart(patient, kind, name, amount)
        end
        for name in pairs(patient.state.applied[kind]) do
            if not wanted[name] then
                finished[#finished + 1] = name
            end
        end
        for _, name in ipairs(finished) do
            settlePart(patient, kind, name, 0)
        end
    end
end

return BodyWriter
