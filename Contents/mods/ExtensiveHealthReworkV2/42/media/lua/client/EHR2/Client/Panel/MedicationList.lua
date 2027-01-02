-- The courses of medicine with the time of the next dose, and what too much of it does.
--
--   MedicationList.draw(sheet, medications, effects, x, y, w)  -> y under it       see ViewModel/MedicationView

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Widgets = require "EHR2/Client/Panel/Widgets"

local MedicationList = {}

local COLORS, TONES = Theme.COLORS, Theme.TONES

local function drawCourse(sheet, course, x, y, w)
    local size = sheet.size
    local icon, h = size:unit(34), 2 * size.small + 2 * size.gap
    local left, right = x + size.pad + icon + size.pad, x + w - size.pad
    Widgets.card(sheet, x, y, w, h, COLORS.borderDim)
    sheet:picture(Theme.itemPicture(course.item), x + size.pad, y + math.floor((h - icon) / 2), icon, icon)
    sheet:text(getItemNameFromFullType(course.item), left, y + size.gap, "small", COLORS.text, right - left)
    local state = Text.of(course.state)
    sheet:textRight(state, right, y + size.gap + size.small, "small", TONES[course.tone])
    if course.doses then
        sheet:text(Text.of(course.doses), left, y + size.gap + size.small, "small", COLORS.dim,
            right - Text.width(state, "small") - size.pad - left)
    end
    return y + h + size:unit(6)
end

local function drawNothing(sheet, x, y, w)
    local size = sheet.size
    local icon = size:unit(30)
    local h = icon + 2 * size.gap
    Widgets.card(sheet, x, y, w, h, COLORS.borderDim)
    sheet:picture(Theme.picture("NoMedicine"), x + size.pad, y + size.gap, icon, icon, 0.82)
    local left = x + 2 * size.pad + icon
    sheet:text(Text.of({ "IGUI_EHR2_Panel_NoMedicine" }), left, y + math.floor((h - size.medium) / 2), "medium", COLORS.dim,
        x + w - size.pad - left)
    return y + h + size.gap
end

function MedicationList.draw(sheet, medications, effects, x, y, w)
    local size = sheet.size
    y = Widgets.heading(sheet, Text.of({ "IGUI_EHR2_Panel_Medicine" }), x, y, w)
    if #medications == 0 then
        y = drawNothing(sheet, x, y, w)
    end
    for _, course in ipairs(medications) do
        y = drawCourse(sheet, course, x, y, w)
    end
    if #effects > 0 then
        y = Widgets.heading(sheet, Text.of({ "IGUI_EHR2_Panel_Effects" }), x, y + size:unit(4), w)
    end
    for _, effect in ipairs(effects) do
        for _, line in ipairs(Text.wrap(Text.of(effect.text), "small", w - 2 * size.gap, 2)) do
            sheet:text(line, x + size.gap, y, "small", TONES[effect.tone])
            y = y + size.small
        end
        y = y + size:unit(3)
    end
    return y
end

return MedicationList
