-- The diseases, as the character knows them: what they feel, what they think it is, and what would help if it is that.
--
--   ConditionView.build(conditions, knowledge, meds)  -> { {
--       icon                          the disease they think of, or "unknown"
--       title = text, certainty = text or nil
--       symptoms = { text, ... }      empty when nothing is felt any more
--       advice = text, adviceTone
--       severity, word = text, tone   0 to 1
--       trend = text, trendTone
--   }, ... }

local Registry = require "EHR2/Domain/Conditions/Registry"
local Drugs = require "EHR2/Domain/Medication/Drugs"

local ConditionView = {}

-- { up to this severity, word, tone }
local SEVERITY = {
    { 0.25, "Light", "fair" }, { 0.5, "Moderate", "warning" }, { 0.75, "Severe", "bad" }, { 1, "Critical", "worst" },
}

local TRENDS = { worse = "bad", same = "plain", better = "good" }

local function isFor(course, treatedBy)
    for action in pairs(Drugs.get(course.item).cures) do
        if treatedBy[action] then
            return true
        end
    end
    return false
end

-- Of a homemade drug nobody knows whether it still works, only that it was taken.
local function takenOf(meds, treatedBy)
    local advice, tone = "IGUI_EHR2_Advice_Take", "warning"
    for _, course in ipairs(meds) do
        if isFor(course, treatedBy) then
            if course.isWorking then
                return "IGUI_EHR2_Advice_Taking", "good"
            elseif course.ago then
                advice, tone = "IGUI_EHR2_Advice_Taken", "plain"
            end
        end
    end
    return advice, tone
end

-- Everything here follows from what the character thinks they have, even when that is wrong. An exam finds nothing any
-- more when nothing is felt.
local function adviceOf(card, knowledge, meds)
    if not card.diagnosis then
        return { card.level == "fading" and "IGUI_EHR2_Advice_Rest" or "IGUI_EHR2_Advice_Examine" }, "plain"
    end
    if not knowledge[card.diagnosis] then
        return { "IGUI_EHR2_Advice_Unknown" }, "plain"
    end
    local treatedBy = Registry.get(card.diagnosis).treatedBy
    for action in pairs(treatedBy) do
        local advice, tone = takenOf(meds, treatedBy)
        return { advice, { "IGUI_EHR2_Action_" .. action } }, tone
    end
    return { "IGUI_EHR2_Advice_Rest" }, "plain"
end

-- Without symptoms it is on its way out, unless it grows again.
local function severityOf(card)
    if card.level == "fading" and card.trend ~= "worse" then
        return "Fading", "good"
    end
    for _, row in ipairs(SEVERITY) do
        if card.severity <= row[1] then
            return row[2], row[3]
        end
    end
    return "Critical", "worst"
end

local function build(card, knowledge, meds)
    local symptoms = {}
    for i, name in ipairs(card.symptoms) do
        symptoms[i] = { "IGUI_EHR2_Symptom_" .. name }
    end
    local word, tone = severityOf(card)
    local advice, adviceTone = adviceOf(card, knowledge, meds)
    return {
        icon = card.diagnosis or "unknown",
        title = { "IGUI_EHR2_Title_" .. (card.diagnosis or "unknown") },
        certainty = card.certainty and { "IGUI_EHR2_Certainty_" .. card.certainty },
        symptoms = symptoms, advice = advice, adviceTone = adviceTone,
        severity = card.severity, word = { "IGUI_EHR2_Severity_" .. word }, tone = tone,
        trend = { "IGUI_EHR2_Trend_" .. card.trend }, trendTone = TRENDS[card.trend],
    }
end

local function isWorse(a, b)
    if a.severity ~= b.severity then
        return a.severity > b.severity
    end
    return a.n < b.n
end

function ConditionView.build(conditions, knowledge, meds)
    local cards = {}
    for i, card in ipairs(conditions) do
        cards[i] = build(card, knowledge, meds)
        cards[i].n = card.n
    end
    table.sort(cards, isWorse)
    return cards
end

return ConditionView
