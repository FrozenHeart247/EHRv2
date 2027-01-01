-- What the health modules want from the body. They only ask, Game/BodyWriter writes. The plan is made anew in every
-- step: what nobody asks for again is taken back.
--
--   body:pain("Head", 30, { by = "concussion" })           our share of the pain of a part, in points of 100
--   body:stiffness("UpperLeg_L", 20, { by = "tetanus" })   the same for the muscle strain
--   body:damage(2, { by = "sepsis" })                      once, points of the overall health
--   body:wake()                                            a sleeper wakes up
--   body:kill("blood")
--
-- When several modules want pain in the same part, the strongest wish counts; damage adds up.

local BodyPlan = {}
BodyPlan.__index = BodyPlan

function BodyPlan.new()
    local plan = setmetatable({}, BodyPlan)
    plan:clear()
    return plan
end

function BodyPlan:clear()
    self.shares = { pain = {}, stiffness = {} }
    self.lost = 0
    self.isWaking = false
    self.killedBy = nil
end

function BodyPlan:share(kind, part, amount)
    local shares = self.shares[kind]
    if amount > (shares[part] or 0) then
        shares[part] = amount
    end
end

function BodyPlan:pain(part, amount)
    self:share("pain", part, amount)
end

function BodyPlan:stiffness(part, amount)
    self:share("stiffness", part, amount)
end

function BodyPlan:damage(amount)
    self.lost = self.lost + math.max(0, amount)
end

function BodyPlan:wake()
    self.isWaking = true
end

-- The first cause counts.
function BodyPlan:kill(by)
    self.killedBy = self.killedBy or by
end

return BodyPlan
