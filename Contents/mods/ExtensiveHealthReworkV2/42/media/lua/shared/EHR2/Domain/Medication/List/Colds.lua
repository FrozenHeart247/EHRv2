-- Drugs for colds and coughs.

local Drugs = require "EHR2/Domain/Medication/Drugs"

Drugs.add({
    item = "ExtensiveHealth.ColdFluTablets",
    every = 3.5,
    cures = { cold_remedy = 1 },
    relief = { fever = 0.35, fatigue = 0.30, pain = 0.25 },
    loads = { liver = 1 },
})

Drugs.add({
    item = "ExtensiveHealth.CommonColdTea",
    every = 3.5,
    isHomemade = true,
    cures = { cold_remedy = 0.6 },
    relief = { fever = 0.25 },
})

Drugs.add({
    item = "ExtensiveHealth.CoughSyrup",
    every = 4,
    relief = { cough = 0.50 },
    loads = { drowsiness = 1 },
})

Drugs.add({
    item = "ExtensiveHealth.HomemadeCoughSyrup",
    every = 4,
    isHomemade = true,
    relief = { cough = 0.30 },
    loads = { drowsiness = 0.5 },
})

Drugs.add({
    item = "ExtensiveHealth.CoughSuppressant",
    every = 6,
    relief = { cough = 0.45 },
    loads = { drowsiness = 1 },
})

return Drugs
