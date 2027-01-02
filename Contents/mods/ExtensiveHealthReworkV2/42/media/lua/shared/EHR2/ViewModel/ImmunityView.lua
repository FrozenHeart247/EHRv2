-- The immunity and everything that moves it.
--
--   ImmunityView.build(immunity, health, isBloodHidden)  -> nil when it is switched off in the settings, otherwise {
--       score, tone, word = text
--       target, trend = text, trendTone           where it goes; target is nil before the first step
--       risk = text, riskTone                     how easily the character catches something
--       factors = { { text, percent, tone }, ... }          no percent: the character cannot tell
--       pressures = { text, ... }                 what takes points away or holds it down
--   }

local ImmunityView = {}

-- { from this score, word, tone }
local WORDS = {
    { 80, "Strong", "good" }, { 60, "Stable", "good" }, { 40, "Strained", "fair" }, { 20, "Weak", "warning" },
    { 0, "Broken", "worst" },
}

local FACTORS = { "hunger", "thirst", "fatigue", "stress", "blood", "health" }

-- Smaller differences than these mean nothing to a player: points of the score, percent of the risk.
local STEADY, USUAL = 1, 5

local function wordOf(score)
    for _, row in ipairs(WORDS) do
        if score >= row[1] then
            return { "IGUI_EHR2_Immunity_" .. row[2] }, row[3]
        end
    end
    return { "IGUI_EHR2_Immunity_Broken" }, "worst"
end

local function trendOf(score, target)
    if math.abs(target - score) <= STEADY then
        return { "IGUI_EHR2_Immunity_Steady" }, "plain"
    elseif target > score then
        return { "IGUI_EHR2_Immunity_Rising", target }, "good"
    end
    return { "IGUI_EHR2_Immunity_Falling", target }, "warning"
end

local function riskOf(risk)
    if math.abs(risk) < USUAL then
        return { "IGUI_EHR2_Risk_Usual" }, "plain"
    elseif risk > 0 then
        return { "IGUI_EHR2_Risk_Higher", risk }, risk >= 40 and "bad" or "warning"
    end
    return { "IGUI_EHR2_Risk_Lower", -risk }, "good"
end

local function toneOf(percent)
    return percent >= 75 and "good" or percent >= 50 and "fair" or percent >= 25 and "warning" or "bad"
end

-- The share of the blood would tell without a watch how much of it is left. The shares come in rough steps, so the health
-- is taken from the body: the same number stands on the first tab.
local function factorsOf(shares, health, isBloodHidden)
    local factors = {}
    for i, name in ipairs(FACTORS) do
        local percent = name == "health" and health or not (name == "blood" and isBloodHidden) and shares[name] or nil
        factors[i] = { text = { "IGUI_EHR2_Factor_" .. name }, percent = percent, tone = percent and toneOf(percent) or "plain" }
    end
    return factors
end

local function pressuresOf(immunity)
    local pressures = {}
    if immunity.isIll then
        pressures[#pressures + 1] = { "IGUI_EHR2_Pressure_Disease" }
    end
    if immunity.sickly > 0 then
        pressures[#pressures + 1] = { "IGUI_EHR2_Pressure_Sickly", immunity.sickly }
    end
    if immunity.ceiling < 100 then
        pressures[#pressures + 1] = { "IGUI_EHR2_Pressure_Medicine", immunity.ceiling }
    end
    return pressures
end

function ImmunityView.build(immunity, health, isBloodHidden)
    if immunity.isOff then
        return nil
    end
    local word, tone = wordOf(immunity.score)
    local view = { score = immunity.score, word = word, tone = tone, factors = {}, pressures = {} }
    if immunity.target then
        view.target = immunity.target
        view.trend, view.trendTone = trendOf(immunity.score, immunity.target)
        view.risk, view.riskTone = riskOf(immunity.risk)
        view.factors, view.pressures = factorsOf(immunity.shares, health, isBloodHidden), pressuresOf(immunity)
    end
    return view
end

return ImmunityView
