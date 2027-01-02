-- The common cold: a light disease of wet and freezing characters, see Weather/Exposure.

local Registry = require "EHR2/Domain/Conditions/Registry"

return Registry.add({
    id = "common_cold",
    setting = "CommonColdEnabled",
    kind = "light",
    hours = { 29, 58 },
    stages = {
        { share = 0.20, hidden = true },
        { share = 0.30, cold = 35, sneeze = 3, fatigue = 0.15, fever = 37.4 },
        { share = 0.50, cold = 65, sneeze = 1, fatigue = 0.45, fever = 38, sickness = 0.15 },
    },
    treatedBy = { cold_remedy = 0.09 },
    pressure = 10,
    learnedAt = 1,
    notWith = { "pneumonia" },
})
