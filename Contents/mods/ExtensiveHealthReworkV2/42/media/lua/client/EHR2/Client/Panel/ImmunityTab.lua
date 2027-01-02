-- The immunity: how strong it is, where it goes and what moves it.
--
--   ImmunityTab.draw(sheet, immunity, x, y, w, h)          immunity: see ViewModel/ImmunityView

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Widgets = require "EHR2/Client/Panel/Widgets"

local ImmunityTab = {}

local COLORS, TONES = Theme.COLORS, Theme.TONES

local function drawScore(sheet, immunity, x, y, w)
    local size, tone = sheet.size, TONES[immunity.tone]
    local barH = size:unit(24)
    local h = Widgets.titleHeight(size) + size.gap + size.large + barH + size.small + 2 * size.gap + size.pad
    local top = Widgets.frame(sheet, x, y, w, h, Text.of({ "IGUI_EHR2_Panel_Immunity" }))
    local left, right = x + size.pad, x + w - size.pad
    sheet:text(immunity.score .. "%", left, top, "large", tone)
    sheet:textRight(Text.of(immunity.word), right, top + math.floor((size.large - size.medium) / 2), "medium", tone)
    top = top + size.large + size.gap
    Widgets.bar(sheet, left, top, right - left, barH, immunity.score / 100, tone,
        immunity.target and immunity.target / 100)
    top = top + barH + size.gap
    if immunity.target then
        local half = math.floor((right - left - size.gap) / 2)
        sheet:text(Text.of(immunity.trend), left, top, "small", TONES[immunity.trendTone], half)
        sheet:textRight(Text.of(immunity.risk), right, top, "small", TONES[immunity.riskTone], half)
    end
    return y + h
end

-- Even the lowest window has room for all of them.
local function drawFactors(sheet, factors, x, y, w, h)
    local size = sheet.size
    local top = Widgets.frame(sheet, x, y, w, h, Text.of({ "IGUI_EHR2_Panel_Factors" }))
    local inner = h - (top - y) - size.gap
    local left, right, barH = x + size.pad, x + w - size.pad, size:unit(9)
    local step = math.min(size:unit(56), math.floor(inner / #factors))
    for i, factor in ipairs(factors) do
        local rowY, tone = top + (i - 1) * step, TONES[factor.tone]
        sheet:text(Text.of(factor.text), left, rowY, "small", COLORS.text, right - left - Text.width("100% ", "small"))
        sheet:textRight(factor.percent and factor.percent .. "%" or "?", right, rowY, "small", tone)
        Widgets.bar(sheet, left, rowY + size.small + size:unit(2), right - left, barH, (factor.percent or 0) / 100, tone)
    end
end

local function drawPressures(sheet, pressures, x, y, w, h)
    local size = sheet.size
    local top = Widgets.frame(sheet, x, y, w, h, Text.of({ "IGUI_EHR2_Panel_Pressures" }))
    local left, wide = x + size.pad, w - 2 * size.pad
    if #pressures == 0 then
        for i, line in ipairs(Text.wrap(Text.of({ "IGUI_EHR2_Panel_NoPressures" }), "small", wide, 3)) do
            sheet:text(line, left, top + (i - 1) * size.small, "small", TONES.good)
        end
    end
    local dot = size:unit(7)
    for _, pressure in ipairs(pressures) do
        sheet:rect(left, top + math.floor((size.small - dot) / 2) + 1, dot, dot, TONES.warning)
        for _, line in ipairs(Text.wrap(Text.of(pressure), "small", wide - 2 * dot, 4)) do
            sheet:text(line, left + 2 * dot, top, "small", COLORS.text)
            top = top + size.small
        end
        top = top + size:unit(6)
    end
end

function ImmunityTab.draw(sheet, immunity, x, y, w, h)
    local size = sheet.size
    local top = drawScore(sheet, immunity, x, y, w) + size.gap
    if not immunity.target then
        return
    end
    local left, lower = math.floor((w - size.gap) * 0.6), y + h - top
    drawFactors(sheet, immunity.factors, x, top, left, lower)
    drawPressures(sheet, immunity.pressures, x + left + size.gap, top, w - left - size.gap, lower)
end

return ImmunityTab
