-- The body: health, the scheme of the game and the parts with something on them. The scheme itself is an element of the
-- game, see BodyScheme; here it only gets its place.
--
--   BodyPanel.height(size, isTight)              the least it needs; isTight: without a title, for low screens
--   BodyPanel.draw(sheet, body, x, y, w, h, selected, isTight)
--       body: see ViewModel/BodyView; selected: a part or nil

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Widgets = require "EHR2/Client/Panel/Widgets"

local BodyPanel = {}

local COLORS, TONES = Theme.COLORS, Theme.TONES

-- The scheme of the game has one size, whatever the font is.
BodyPanel.SCHEME_WIDTH, BodyPanel.SCHEME_HEIGHT = 123, 302

local function barHeight(size)
    return size.medium - size:unit(5)
end

function BodyPanel.height(size, isTight)
    local title = isTight and size.pad or Widgets.titleHeight(size) + size.gap
    return title + barHeight(size) + size.gap + BodyPanel.SCHEME_HEIGHT + size.small + 2 * size.gap
end

local function addPart(sheet, part, x, y, w, isSelected)
    local size = sheet.size
    local line = size.small
    local h = line * (#part.marks + 1) + size:unit(6)
    if isSelected then
        sheet:rect(x, y, w, h, COLORS.redDark, 0.7)
        sheet:rect(x, y, size:unit(2), h, COLORS.red)
    end
    local left, dot = x + size.gap, size:unit(6)
    sheet:text(Text.of({ part = part.part }), left, y + size:unit(2), "small", COLORS.text, w - size.gap)
    for i, mark in ipairs(part.marks) do
        local markY = y + size:unit(2) + i * line
        sheet:rect(left, markY + math.floor((line - dot) / 2) + 1, dot, dot, TONES[mark.tone])
        sheet:text(Text.of(mark.text), left + 2 * dot, markY, "small", TONES[mark.tone], w - size.gap - 2 * dot)
    end
    sheet:area(x, y, w, h, { click = "select", right = "treat", value = part.part, isButton = true })
    return y + h + size:unit(2)
end

local function addParts(sheet, body, x, y, w, h, selected)
    sheet:open("parts", x, y, w, h)
    local bottom = y
    -- Room for the scroll bar.
    local inner = w - sheet.size:unit(8)
    for _, part in ipairs(body.parts) do
        bottom = addPart(sheet, part, x, bottom, inner, part.part == selected)
    end
    if #body.parts == 0 then
        for i, line in ipairs(Text.wrap(Text.of({ "IGUI_EHR2_Panel_NoInjuries" }), "small", inner, 3)) do
            sheet:text(line, x, y + (i - 1) * sheet.size.small, "small", TONES.good)
        end
    end
    sheet:close(bottom)
end

-- What the line at the bottom says: which part is chosen, or how to treat one.
local function hintOf(body, selected)
    if not selected then
        return #body.parts > 0 and { "IGUI_EHR2_Panel_TreatHint" } or nil
    end
    for _, part in ipairs(body.parts) do
        if part.part == selected then
            return { "IGUI_EHR2_Panel_TreatHint" }
        end
    end
    return { "IGUI_EHR2_Panel_Well", { part = selected } }
end

function BodyPanel.draw(sheet, body, x, y, w, h, selected, isTight)
    local size = sheet.size
    local top = Widgets.frame(sheet, x, y, w, h, not isTight and Text.of({ "IGUI_EHR2_Panel_Body" }) or nil, "BodyStatus")
    local left, wide, barH = x + size.pad, w - 2 * size.pad, barHeight(size)
    Widgets.bar(sheet, left, top, wide, barH, body.health / 100, TONES[body.tone])
    -- On a dark ground: the bar can be as bright as the text.
    local percent = body.health .. "%"
    local ground = Text.width(percent, "small") + size.gap
    sheet:rect(left + wide - ground - size:unit(4), top + 2, ground, barH - 4, COLORS.hole, 0.7)
    sheet:textRight(percent, left + wide - size.gap, top + math.floor((barH - size.small) / 2), "small", COLORS.text)
    top = top + barH + size.gap
    local hintY = y + h - size.small - size.gap
    local free = hintY - size.gap - top - BodyPanel.SCHEME_HEIGHT
    sheet.scheme = { x = left, y = top + math.min(size.gap, math.floor(free / 2)) }
    local listX = left + BodyPanel.SCHEME_WIDTH + size.pad
    addParts(sheet, body, listX, top, left + wide - listX, hintY - size.gap - top, selected)
    local hint = hintOf(body, selected)
    if hint then
        sheet:text(Text.of(hint), left, hintY, "small", COLORS.dim, wide)
    end
end

return BodyPanel
