-- What is around every tab: background, title, the two buttons, the row of tabs, the corner for resizing and the tips.
--
--   Chrome.height(size, isWide)                       of everything above the tab itself
--   Chrome.draw(sheet, w, h, state)                   -> { x, y, w, h }, the room for the tab
--       state    { isWide, tab = id, tabs = { { id, label }, ... } }; the narrow window has no tabs
--   Chrome.drawTip(element, size, area)               right away, not into a sheet

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"

local Chrome = {}

local COLORS = Theme.COLORS

local function headerHeight(size)
    return size.medium + size:unit(10)
end

local function tabHeight(size)
    return size:unit(52)
end

function Chrome.height(size, isWide)
    return headerHeight(size) + (isWide and tabHeight(size) + size.gap or 0) + size.gap
end

local function drawCross(sheet, x, y, side, color)
    local arm = math.floor(side * 0.3)
    local middle = math.floor(side / 2)
    for i = -arm, arm do
        sheet:rect(x + middle + i, y + middle + i, 2, 1, color)
        sheet:rect(x + middle + i, y + middle - i, 2, 1, color)
    end
end

-- A plus that opens the wide window, a minus that closes it.
local function drawSign(sheet, x, y, side, color, isPlus)
    local arm, middle = math.floor(side * 0.3), math.floor(side / 2)
    sheet:rect(x + middle - arm, y + middle, 2 * arm + 1, 2, color)
    if isPlus then
        sheet:rect(x + middle, y + middle - arm, 2, 2 * arm + 2, color)
    end
end

local function drawHeader(sheet, w, isWide)
    local size = sheet.size
    local h = headerHeight(size)
    sheet:rect(0, 0, w, h, COLORS.header)
    sheet:rect(0, h - 1, w, 1, COLORS.border, 0.85)
    local side = size:unit(22)
    local y, x = math.floor((h - side) / 2), w - size.gap - side
    for _, button in ipairs({ { click = "close", tip = "IGUI_EHR2_Panel_Close" },
        { click = "size", tip = isWide and "IGUI_EHR2_Panel_Less" or "IGUI_EHR2_Panel_Full" } }) do
        sheet:rect(x, y, side, side, COLORS.redDark, 0.5)
        sheet:border(x, y, side, side, COLORS.border)
        if button.click == "close" then
            drawCross(sheet, x, y, side, COLORS.text)
        else
            drawSign(sheet, x, y, side, COLORS.text, not isWide)
        end
        sheet:area(x, y, side, side, { click = button.click, tip = Text.of({ button.tip }), isButton = true })
        x = x - side - size:unit(6)
    end
    sheet:text(Text.of({ "IGUI_EHR2_Panel_Title" }), size.pad, math.floor((h - size.medium) / 2), "medium", COLORS.text, x
        - size.pad)
    return h
end

local function drawTabs(sheet, y, w, state)
    local size = sheet.size
    local h, gap = tabHeight(size), size:unit(5)
    sheet:rect(0, y, w, h + gap, COLORS.header, 0.92)
    sheet:rect(0, y + h + gap - 1, w, 1, COLORS.border, 0.8)
    local step = (w - 2 * size.gap + gap) / #state.tabs
    local icon = math.min(h - size:unit(12), math.floor(step) - gap - size:unit(8))
    for i, tab in ipairs(state.tabs) do
        local x, isActive = size.gap + math.floor((i - 1) * step), tab.id == state.tab
        local wide = size.gap + math.floor(i * step) - gap - x
        local border = isActive and COLORS.red or COLORS.borderDim
        local top, tall = y + gap, h - gap
        sheet:rect(x, top, wide, tall, isActive and COLORS.redDark or COLORS.background, isActive and 0.98 or 0.82)
        sheet:border(x, top, wide, tall, border, isActive and 0.95 or 0.62)
        if isActive then
            sheet:rect(x + 2, top + 2, wide - 4, tall - 4, COLORS.red, 0.18)
            sheet:rect(x + 3, top + tall - 5, wide - 6, 2, COLORS.red, 0.7)
        end
        sheet:picture(Theme.picture("Tab_" .. tab.id), x + math.floor((wide - icon) / 2), top + math.floor((tall - icon)
            / 2), icon, icon, isActive and 1 or 0.9)
        sheet:area(x, top, wide, tall, { click = "tab", value = tab.id, tip = tab.label, isButton = true })
    end
    return y + h + gap
end

local function drawCorner(sheet, w, h)
    for i = 1, 3 do
        local long = sheet.size:unit(4 * i)
        sheet:rect(w - sheet.size:unit(4 * (4 - i)) - 1, h - long - 3, 2, long, COLORS.border, 0.3 + 0.13 * i)
    end
end

function Chrome.draw(sheet, w, h, state)
    local size = sheet.size
    sheet:rect(0, 0, w, h, COLORS.background)
    local y = drawHeader(sheet, w, state.isWide)
    if #state.tabs > 0 then
        y = drawTabs(sheet, y, w, state)
    end
    sheet:border(0, 0, w, h, COLORS.border)
    drawCorner(sheet, w, h)
    y = y + size.gap
    return { x = size.gap, y = y, w = w - 2 * size.gap, h = h - y - size.gap }
end

function Chrome.drawTip(element, size, area)
    local wide, tall = Text.width(area.tip, "small") + 2 * size.gap, size.small + size.gap
    local x = math.max(2, math.min(element.width - wide - 2, area.x + math.floor((area.w - wide) / 2)))
    local y, border, text = area.y + area.h + size:unit(6), COLORS.border, COLORS.text
    element:drawRect(x, y, wide, tall, 0.97, 0.015, 0.012, 0.012)
    element:drawRectBorder(x, y, wide, tall, 0.88, border.r, border.g, border.b)
    element:drawText(area.tip, x + size.gap, y + math.floor(size.gap / 2), text.r, text.g, text.b, 1, UIFont.Small)
end

return Chrome
