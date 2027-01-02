-- The short answer to "how am I": whether the body heals and what stops it. In the small window there is no room for the
-- cards, so the diseases and late doses get a line each here.
--
--   Overview.linesOf(view)                       those lines
--   Overview.height(size, lines)                 lines: how many of them are shown
--   Overview.draw(sheet, view, x, y, w, h, lines, canExamine)

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Widgets = require "EHR2/Client/Panel/Widgets"

local Overview = {}

local COLORS, TONES = Theme.COLORS, Theme.TONES

local function lineHeight(size)
    return size.small + size:unit(3)
end

-- { { text, color }, ... }
function Overview.linesOf(view)
    local lines = {}
    for _, card in ipairs(view.conditions) do
        lines[#lines + 1] = { color = TONES[card.tone],
            text = Text.of(card.title) .. ": " .. Text.of(card.word) .. ", " .. Text.of(card.trend) }
    end
    for _, course in ipairs(view.medications) do
        if course.isLate then
            lines[#lines + 1] = { color = TONES[course.tone],
                text = getItemNameFromFullType(course.item) .. ": " .. Text.of(course.state) }
        end
    end
    for _, effect in ipairs(view.effects) do
        lines[#lines + 1] = { color = TONES[effect.tone], text = Text.of(effect.text) }
    end
    return lines
end

function Overview.height(size, lines)
    return Widgets.titleHeight(size) + size.gap + size.medium + lineHeight(size) + lines * lineHeight(size) + size.gap
end

local function addLines(sheet, view, x, y, w, count)
    local lines = Overview.linesOf(view)
    for i = 1, math.min(count, #lines) do
        local line = lines[i]
        if i == count and #lines > count then
            line = { text = Text.of({ "IGUI_EHR2_Panel_More", #lines - count + 1 }), color = COLORS.dim }
        end
        sheet:text(line.text, x, y + (i - 1) * lineHeight(sheet.size), "small", line.color, w)
    end
end

-- In the row of the title.
local function addExamButton(sheet, line, x, y, w)
    local size = sheet.size
    local tall = size.small + size:unit(6)
    Widgets.button(sheet, x, y + math.floor((Widgets.titleHeight(size) - tall) / 2), w, tall, line, { click = "examine" })
end

function Overview.draw(sheet, view, x, y, w, h, lines, canExamine)
    local size, healing = sheet.size, view.healing
    local left, wide = x + size.pad, w - 2 * size.pad
    local line = Text.of({ "IGUI_EHR2_ExamineSelf" })
    local button = canExamine and Text.width(line, "small") + 2 * size.gap or 0
    local top = Widgets.frame(sheet, x, y, w, h, Text.of({ "IGUI_EHR2_Panel_Overview" }), "Overview", button + size.gap)
    if canExamine then
        addExamButton(sheet, line, left + wide - button, y, button)
    end
    sheet:text(Text.of(healing.text), left, top, "medium", TONES[healing.tone], wide)
    top = top + size.medium
    if not healing.isActive then
        sheet:text(Text.of({ "IGUI_EHR2_Panel_Reason", Text.list(healing.reasons) }), left, top, "small", COLORS.dim, wide)
    end
    addLines(sheet, view, left, top + lineHeight(size), wide, lines)
end

return Overview
