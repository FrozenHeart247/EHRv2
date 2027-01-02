-- A drawing that is made once and repeated in every frame. Translating, measuring and looking for pictures costs far more
-- than drawing, so it happens only when there is something new to show.
--
--   local sheet = Sheet.new(size, scrolls)            size: see Theme; scrolls: how far each region is scrolled, by name
--   sheet:rect(x, y, w, h, color, alpha)              alpha only when it is not that of the colour; the same for border
--   sheet:text(line, x, y, font, color, width)        cut when it is longer than width
--   sheet:textRight(line, right, y, font, color, width)
--   sheet:textCentre(line, x, y, width, font, color)
--   sheet:picture(texture, x, y, w, h, alpha)
--   sheet:area(x, y, w, h, { click = "name", right = "name", value = any, tip = line, isButton = true })
--   sheet:open("conditions", x, y, w, h), sheet:close(bottom)
--                                                     what is drawn in between is cut to this region and can be scrolled
--   sheet:draw(element, mouseX, mouseY)               in every frame; no mouse coordinates when it is somewhere else
--   sheet:areaAt(x, y), sheet:scroll(x, y, steps)

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"

local Sheet = {}
Sheet.__index = Sheet

local FONTS = { small = UIFont.Small, medium = UIFont.Medium, large = UIFont.Large }

function Sheet.new(size, scrolls)
    local sheet = { size = size, scrolls = scrolls, ops = {}, areas = {}, regions = {} }
    -- Where things are added to: the sheet itself or the open region.
    sheet.target = sheet
    return setmetatable(sheet, Sheet)
end

local function add(sheet, op)
    local ops = sheet.target.ops
    ops[#ops + 1] = op
    return op
end

-- What is drawn in every frame ----------------------------------------------------------------------------------------

local function drawRect(element, op, y)
    element:drawRect(op.x, y, op.w, op.h, op.alpha, op.color.r, op.color.g, op.color.b)
end

local function drawBorder(element, op, y)
    element:drawRectBorder(op.x, y, op.w, op.h, op.alpha, op.color.r, op.color.g, op.color.b)
end

local function drawText(element, op, y)
    element:drawText(op.line, op.x, y, op.color.r, op.color.g, op.color.b, op.alpha, FONTS[op.font])
end

local function drawPicture(element, op, y)
    element:drawTextureScaledAspect(op.texture, op.x, y, op.w, op.h, op.alpha, op.color.r, op.color.g, op.color.b)
end

local function offsetOf(sheet, region)
    return math.min(sheet.scrolls[region.name] or 0, region.hidden)
end

-- region: { x, y, w, h, hidden }
function Sheet.drawScrollBar(element, size, region, offset)
    if region.hidden <= 0 then
        return
    end
    local w, colors = size:unit(5), Theme.COLORS
    local thumb = math.max(size:unit(24), math.floor(region.h * region.h / (region.h + region.hidden)))
    local y = region.y + math.floor(offset / region.hidden * (region.h - thumb))
    element:drawRect(region.x + region.w - w, region.y, w, region.h, 0.45, 0.04, 0.04, 0.04)
    element:drawRect(region.x + region.w - w, y, w, thumb, 1, colors.border.r, colors.border.g, colors.border.b)
end

local function drawRegion(element, sheet, region)
    local offset = offsetOf(sheet, region)
    element:setStencilRect(region.x, region.y, region.w, region.h)
    for _, op in ipairs(region.ops) do
        local y = op.y - offset
        if y + op.h > region.y and y < region.y + region.h then
            op.draw(element, op, y)
        end
    end
    element:clearStencilRect()
    Sheet.drawScrollBar(element, sheet.size, region, offset)
end

-- No further than the list goes, when only a part of the button is in it.
local function drawButtonUnder(element, sheet, x, y)
    local area, top, region = sheet:areaAt(x, y)
    if area and area.isButton then
        local bottom = top + area.h
        if region then
            top, bottom = math.max(top, region.y), math.min(bottom, region.y + region.h)
        end
        element:drawRect(area.x, top, area.w, bottom - top, 0.1, 1, 1, 1)
    end
end

function Sheet:draw(element, mouseX, mouseY)
    for _, op in ipairs(self.ops) do
        op.draw(element, op, op.y)
    end
    for _, region in ipairs(self.regions) do
        drawRegion(element, self, region)
    end
    if mouseX then
        drawButtonUnder(element, self, mouseX, mouseY)
    end
end

-- What is added once --------------------------------------------------------------------------------------------------

function Sheet:rect(x, y, w, h, color, alpha)
    add(self, { draw = drawRect, x = x, y = y, w = w, h = h, color = color, alpha = alpha or color.a })
end

function Sheet:border(x, y, w, h, color, alpha)
    add(self, { draw = drawBorder, x = x, y = y, w = w, h = h, color = color, alpha = alpha or color.a })
end

function Sheet:picture(texture, x, y, w, h, alpha)
    if texture then
        add(self, { draw = drawPicture, texture = texture, x = x, y = y, w = w, h = h, color = Theme.COLORS.white,
            alpha = alpha or 1 })
    end
end

function Sheet:text(line, x, y, font, color, width)
    line = width and Text.fit(line, font, width) or line
    add(self, { draw = drawText, line = line, x = x, y = y, h = self.size[font], font = font, color = color,
        alpha = color.a })
end

function Sheet:textRight(line, right, y, font, color, width)
    line = width and Text.fit(line, font, width) or line
    self:text(line, right - Text.width(line, font), y, font, color)
end

function Sheet:textCentre(line, x, y, width, font, color)
    line = Text.fit(line, font, width)
    self:text(line, x + math.floor((width - Text.width(line, font)) / 2), y, font, color)
end

function Sheet:area(x, y, w, h, area)
    area.x, area.y, area.w, area.h = x, y, w, h
    local areas = self.target.areas
    areas[#areas + 1] = area
end

function Sheet:open(name, x, y, w, h)
    local region = { name = name, x = x, y = y, w = w, h = h, hidden = 0, ops = {}, areas = {} }
    self.regions[#self.regions + 1] = region
    self.target = region
end

-- bottom: where the content ends
function Sheet:close(bottom)
    local region = self.target
    region.hidden = math.max(0, bottom - region.y - region.h)
    self.target = self
end

-- The mouse -----------------------------------------------------------------------------------------------------------

local function isInside(box, x, y)
    return x >= box.x and x < box.x + box.w and y >= box.y and y < box.y + box.h
end

local function regionAt(sheet, x, y)
    for _, region in ipairs(sheet.regions) do
        if isInside(region, x, y) then
            return region
        end
    end
    return nil
end

-- -> the area under a point, its y in the element, the list it is in
function Sheet:areaAt(x, y)
    local region = regionAt(self, x, y)
    local offset = region and offsetOf(self, region) or 0
    for _, area in ipairs(region and region.areas or self.areas) do
        if isInside(area, x, y + offset) then
            return area, area.y - offset, region
        end
    end
    return nil
end

-- -> whether there was something to scroll
function Sheet:scroll(x, y, steps)
    local region = regionAt(self, x, y)
    if not region or region.hidden <= 0 then
        return false
    end
    local offset = offsetOf(self, region) + steps * self.size:unit(32)
    self.scrolls[region.name] = math.max(0, math.min(region.hidden, offset))
    return true
end

return Sheet
