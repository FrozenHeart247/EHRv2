-- The parts every tab of the panel is built from. All of them add to a sheet, see Sheet.
--
--   Widgets.titleHeight(size)
--   Widgets.frame(sheet, x, y, w, h, title, picture, taken) -> y of what comes under the title
--                                                           taken: room at the right of the title for something else
--   Widgets.heading(sheet, line, x, y, w)                   -> y under it
--   Widgets.card(sheet, x, y, w, h, color)                  a smaller frame for one thing
--   Widgets.bar(sheet, x, y, w, h, share, color, mark)      share and mark from 0 to 1
--   Widgets.button(sheet, x, y, w, h, line, area)
--   Widgets.stripes(sheet, right, y, color)

local Theme = require "EHR2/Client/Panel/Theme"

local Widgets = {}

local COLORS = Theme.COLORS

function Widgets.titleHeight(size)
    return size.medium + size:unit(12)
end

-- Four small corners.
local function addBolts(sheet, x, y, w, h, color)
    local near, long = 5, 5
    local right, bottom = x + w - near - 1, y + h - near - 1
    for _, corner in ipairs({ { x + near, y + near, 0, 0 }, { right, y + near, 1, 0 }, { x + near, bottom, 0, 1 },
        { right, bottom, 1, 1 } }) do
        sheet:rect(corner[1] - corner[3] * (long - 1), corner[2], long, 1, color, 0.3)
        sheet:rect(corner[1], corner[2] - corner[4] * (long - 1), 1, long, color, 0.3)
    end
end

local function addEdges(sheet, x, y, w, h, color)
    sheet:border(x, y, w, h, COLORS.borderDim, 0.58)
    sheet:rect(x, y, w, 1, color, 0.6)
    sheet:rect(x, y + h - 1, w, 1, color, 0.18)
    addBolts(sheet, x, y, w, h, color)
end

function Widgets.frame(sheet, x, y, w, h, title, picture, taken)
    local size = sheet.size
    sheet:rect(x, y, w, h, COLORS.panel)
    addEdges(sheet, x, y, w, h, COLORS.border)
    if not title then
        return y + size.pad
    end
    local height, left = Widgets.titleHeight(size), x + size.pad
    local texture = picture and Theme.picture(picture)
    if texture then
        local tall = size:unit(20)
        local wide = math.floor(tall * texture:getWidth() / texture:getHeight())
        sheet:picture(texture, left, y + math.floor((height - tall) / 2), wide, tall)
        left = left + wide + size.gap
    end
    sheet:text(title, left, y + math.floor((height - size.medium) / 2), "medium", COLORS.text,
        x + w - size.pad - left - (taken or 0))
    sheet:rect(x + size.pad, y + height, w - 2 * size.pad, 1, COLORS.border, 0.7)
    return y + height + size.gap
end

function Widgets.heading(sheet, line, x, y, w)
    local size = sheet.size
    local height = size.medium + size:unit(4)
    sheet:rect(x, y, w, height, COLORS.redDark, 0.46)
    sheet:text(line, x + size.gap, y + size:unit(2), "medium", COLORS.red, w - 2 * size.gap)
    sheet:rect(x + size.gap, y + height - 1, w - 2 * size.gap, 1, COLORS.border, 0.72)
    return y + height + size.gap
end

function Widgets.card(sheet, x, y, w, h, color)
    sheet:rect(x, y, w, h, COLORS.card)
    addEdges(sheet, x, y, w, h, color)
end

function Widgets.bar(sheet, x, y, w, h, share, color, mark)
    sheet:rect(x, y, w, h, COLORS.hole)
    local filled = math.floor(w * share + 0.5)
    if filled > 0 then
        sheet:rect(x, y, filled, h, color)
        sheet:rect(x, y, filled, math.max(1, math.floor(h * 0.2)), COLORS.shine, 0.22)
    end
    sheet:border(x, y, w, h, COLORS.border, 0.82)
    if mark then
        sheet:rect(x + math.floor((w - 2) * mark), y - 2, 2, h + 4, COLORS.text, 0.92)
    end
end

function Widgets.button(sheet, x, y, w, h, line, area)
    sheet:rect(x, y, w, h, COLORS.redDark, 0.6)
    sheet:border(x, y, w, h, COLORS.border)
    sheet:textCentre(line, x, y + math.floor((h - sheet.size.small) / 2), w, "small", COLORS.text)
    area.isButton = true
    sheet:area(x, y, w, h, area)
end

function Widgets.stripes(sheet, right, y, color)
    for i = 1, 5 do
        local x = right - i * 13
        sheet:rect(x, y, 8, 3, color, 0.55)
        sheet:rect(x + 3, y + 3, 8, 3, color, 0.45)
    end
end

return Widgets
