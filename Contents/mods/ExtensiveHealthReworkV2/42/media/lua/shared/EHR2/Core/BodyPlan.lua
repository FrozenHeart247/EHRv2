-- What the health modules want from the body. They only ask; Game/BodyWriter, Game/VanillaPolicy and Game/Signs do it.
-- The plan is made anew in every step: what nobody asks for again is taken back.
--
--   body:pain("Head", 30, { by = "concussion" })           our share of the pain of a part, in points of 100
--   body:stiffness("UpperLeg_L", 20, { by = "tetanus" })   the same for the muscle strain
--   body:damage(2, { by = "sepsis" })                      once, points of the overall health
--   body:healthAtMost(60, { by = "pneumonia" })            the overall health is no higher than this
--   body:stopHealing()                                     the game's own recovery of health pauses
--   body:cold(65)                                          the strength of the game's own cold, 0 to 100
--   body:sign("cough")                                     once: "sneeze", "cough" or "severeCough"
--   body:say("IGUI_EHR2_Worse")                            once: the character says a line
--   body:wake()                                            a sleeper wakes up
--   body:faint()                                           the character falls unconscious
--   body:kill("blood")
--
-- When several modules want the same, the strongest wish counts; damage adds up.

local BodyPlan = {}
BodyPlan.__index = BodyPlan

function BodyPlan.new()
    local plan = setmetatable({}, BodyPlan)
    plan:clear()
    return plan
end

function BodyPlan:clear()
    self.shares = { pain = {}, stiffness = {} }
    self.lost, self.ceiling = 0, nil
    self.coldStrength = 0
    self.signs, self.lines = {}, {}
    self.isHealingStopped, self.isWaking, self.isFainting = false, false, false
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

function BodyPlan:healthAtMost(percent)
    self.ceiling = math.min(percent, self.ceiling or percent)
end

function BodyPlan:stopHealing()
    self.isHealingStopped = true
end

function BodyPlan:cold(strength)
    self.coldStrength = math.max(self.coldStrength, strength)
end

function BodyPlan:sign(kind)
    self.signs[#self.signs + 1] = kind
end

function BodyPlan:say(key)
    self.lines[#self.lines + 1] = key
end

function BodyPlan:wake()
    self.isWaking = true
end

function BodyPlan:faint()
    self.isFainting = true
end

-- The first cause counts.
function BodyPlan:kill(by)
    self.killedBy = self.killedBy or by
end

return BodyPlan
