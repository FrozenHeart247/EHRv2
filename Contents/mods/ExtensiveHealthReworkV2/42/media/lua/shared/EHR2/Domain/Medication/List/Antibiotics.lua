-- Antibiotics. All of them hold the immunity down while they work, so taking them without need does harm.

local Drugs = require "EHR2/Domain/Medication/Drugs"

local IMMUNITY = 35

Drugs.add({
    item = "ExtensiveHealth.PrescriptionAntibiotics",
    every = 8,
    cures = { antibiotic = 1 },
    loads = { stomach = 1 },
    immunityAtMost = IMMUNITY,
})

Drugs.add({
    item = "ExtensiveHealth.BroadSpectrumAntibiotics",
    every = 8,
    cures = { antibiotic = 1.5 },
    loads = { stomach = 1.4, liver = 0.5 },
    immunityAtMost = IMMUNITY,
})

Drugs.add({
    item = "ExtensiveHealth.PlantBasedAntibiotics",
    every = 8,
    isHomemade = true,
    cures = { antibiotic = 0.6 },
    loads = { stomach = 1 },
    immunityAtMost = IMMUNITY,
})

-- The game's own ones, a single weak pill. What they do to infected wounds stays as it is.
Drugs.add({
    item = "Base.Antibiotics",
    every = 4,
    cures = { antibiotic = 0.3 },
    loads = { stomach = 0.5 },
    immunityAtMost = IMMUNITY,
})

return Drugs
