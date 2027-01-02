-- Pneumonia: what a neglected cold turns into when the immunity is weak. Only antibiotics help.

local Registry = require "EHR2/Domain/Conditions/Registry"

return Registry.add({
    id = "pneumonia",
    setting = "PneumoniaEnabled",
    kind = "deadly",
    hours = { 120, 216 },
    stages = {
        { share = 0.10, hidden = true },
        { share = 0.25, cough = 2, fever = 38, sickness = 0.3, fatigue = 0.3, endurance = 0.85,
            pain = { Torso_Upper = 6 } },
        { share = 0.45, cough = 1, isCoughSevere = true, fever = 39, sickness = 0.55, fatigue = 0.5, endurance = 0.7,
            pain = { Torso_Upper = 20 } },
        { share = 0.20, cough = 0.75, isCoughSevere = true, fever = 39.5, sickness = 0.8, fatigue = 0.7, endurance = 0.5,
            pain = { Torso_Upper = 35 } },
    },
    health = { { 0.35, 100 }, { 0.80, 45 }, { 1, 0 } },
    treatedBy = { antibiotic = 0.08 },
    pressure = 25,
    learnedAt = 3,
    lookalikes = { "common_cold" },
    follows = { common_cold = 0.35 },
})
