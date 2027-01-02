-- Everything the health panel shows, ready to be drawn: which lines, in which order and in which colour. The panel
-- counts nothing and decides nothing. The same function makes the picture of a patient for a doctor.
--
--   ViewModel.build(known, body)
--       known    what the client knows about the character, see Client/Mirror: the sections of Core/Sync
--       body     see Game/Injuries
--   -> { blood, healing, body, conditions, medications, effects, immunity }, each described in its own file
--
-- A text is { key, arguments... }, an argument can be a text again or { part = "Hand_L" }; the player's side translates
-- it. A tone is the name of a colour: "good", "fair", "warning", "bad", "worst" or "plain".

local BloodView = require "EHR2/ViewModel/BloodView"
local BodyView = require "EHR2/ViewModel/BodyView"
local ConditionView = require "EHR2/ViewModel/ConditionView"
local ImmunityView = require "EHR2/ViewModel/ImmunityView"
local MedicationView = require "EHR2/ViewModel/MedicationView"

local ViewModel = {}

-- What keeps the body from healing, in this order.
local REASONS = { "hunger", "thirst", "fatigue", "stress", "pain" }

local function isBleeding(body)
    for _, part in ipairs(body.parts) do
        if part.bleeding then
            return true
        end
    end
    return false
end

-- -> { isActive, text, tone, reasons = { text, ... } }
-- The game goes on healing a character who bleeds, but the wound takes health at the same time.
local function healingOf(healing, body)
    local reasons = {}
    for _, name in ipairs(REASONS) do
        if healing[name] then
            reasons[#reasons + 1] = { "IGUI_EHR2_Healing_" .. name }
        end
    end
    local word = #reasons > 0 and "Stopped" or isBleeding(body) and "Bleeding" or "Active"
    return { isActive = #reasons == 0, reasons = reasons, tone = word == "Active" and "good" or "warning",
        text = { "IGUI_EHR2_Healing_" .. word } }
end

function ViewModel.build(known, body)
    local blood, parts = BloodView.build(known.blood, known.watch), BodyView.build(body)
    return {
        blood = blood,
        healing = healingOf(known.healing, body),
        body = parts,
        conditions = ConditionView.build(known.conditions, known.knowledge, known.meds),
        medications = MedicationView.build(known.meds),
        effects = MedicationView.effects(known.loads),
        immunity = ImmunityView.build(known.immunity, parts.health, blood.missing ~= nil),
    }
end

return ViewModel
