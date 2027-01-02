-- A card for each disease: what the character thinks it is, what they feel, what would help and how bad it is.
--
--   ConditionList.draw(sheet, conditions, x, y, w)  -> y under it          conditions: see ViewModel/ConditionView

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Widgets = require "EHR2/Client/Panel/Widgets"

local ConditionList = {}

local COLORS, TONES = Theme.COLORS, Theme.TONES

-- The name and, if there is room, how sure the character is of it.
local function drawName(sheet, card, x, y, w)
    local size, title = sheet.size, Text.of(card.title)
    sheet:text(title, x, y, "medium", COLORS.text, w)
    if card.certainty then
        local wide = Text.width(title, "medium") + size.gap
        local line = "(" .. Text.of(card.certainty) .. ")"
        if wide + Text.width(line, "small") <= w then
            sheet:text(line, x + wide, y + math.floor((size.medium - size.small) * 0.7), "small", COLORS.dim)
        end
    end
end

local function draw(sheet, card, x, y, w)
    local size, tone = sheet.size, TONES[card.tone]
    local icon, bar = size:unit(72), size:unit(7)
    local left, right = x + size.pad + icon + size.pad, x + w - size.pad
    local word, trend = Text.of(card.word):upper(), Text.of(card.trend)
    local column = math.max(Text.width(word, "medium"), Text.width(trend, "small"))
    local details = Text.wrap(Text.list(card.symptoms), "small", right - column - size.pad - left, 3)
    local advice = Text.wrap(Text.of(card.advice), "small", right - left, 2)
    local h = size.medium + (math.max(1, #details) + #advice) * size.small + bar + 2 * size.pad + size:unit(6)
    h = math.max(h, icon + size.pad)
    Widgets.card(sheet, x, y, w, h, tone)
    Widgets.stripes(sheet, right, y + size:unit(5), tone)
    sheet:picture(Theme.picture("Disease_" .. card.icon), x + size.pad, y + math.floor((h - icon) / 2), icon, icon)
    local top = y + size.pad
    sheet:textRight(word, right, top, "medium", tone)
    sheet:textRight(trend, right, top + size.medium, "small", TONES[card.trendTone])
    drawName(sheet, card, left, top, right - column - size.pad - left)
    top = top + size.medium
    for i, line in ipairs(details) do
        sheet:text(line, left, top + (i - 1) * size.small, "small", COLORS.dim)
    end
    top = top + math.max(1, #details) * size.small
    for i, line in ipairs(advice) do
        sheet:text(line, left, top + (i - 1) * size.small, "small", TONES[card.adviceTone])
    end
    Widgets.bar(sheet, left, y + h - size.pad - bar, right - left, bar, card.severity, tone)
    return y + h + size.gap
end

function ConditionList.draw(sheet, conditions, x, y, w)
    y = Widgets.heading(sheet, Text.of({ "IGUI_EHR2_Panel_Conditions" }), x, y, w)
    if #conditions == 0 then
        sheet:text(Text.of({ "IGUI_EHR2_Panel_NoConditions" }), x + sheet.size.gap, y, "medium", TONES.good,
            w - 2 * sheet.size.gap)
        return y + sheet.size.medium + sheet.size.pad
    end
    for _, card in ipairs(conditions) do
        y = draw(sheet, card, x, y, w)
    end
    return y + sheet.size:unit(4)
end

return ConditionList
