-- How the health panel looks: colours, sizes and pictures. Every size follows from the height of the game's fonts, so the
-- panel fits whatever font size the player has chosen.
--
--   Theme.COLORS.border, Theme.TONES.warning      { r, g, b, a }; a tone is what ViewModel calls a colour
--   Theme.sizes()                                 measured anew for each drawing:
--       size.small, size.medium, size.large       heights of a line
--       size.pad, size.gap                        room inside and between frames
--       size:unit(20)                             20 points of the smallest font, more with a bigger one
--   Theme.picture("Overview")                     of media/ui/EHR2, nil when there is none
--   Theme.itemPicture("Base.Antibiotics")

local Theme = {}

local function color(r, g, b, a)
    return { r = r, g = g, b = b, a = a or 1 }
end

Theme.COLORS = {
    background = color(0.025, 0.025, 0.028, 0.97),
    header = color(0.035, 0.035, 0.038, 0.98),
    panel = color(0.055, 0.055, 0.06, 0.94),
    card = color(0.09, 0.085, 0.085, 0.48),
    hole = color(0.035, 0.03, 0.03, 0.95),
    border = color(0.48, 0.14, 0.12),
    borderDim = color(0.24, 0.1, 0.09),
    text = color(0.92, 0.91, 0.86),
    dim = color(0.62, 0.62, 0.62),
    red = color(0.86, 0.05, 0.045),
    redDark = color(0.3, 0.015, 0.015),
    shine = color(1, 0.84, 0.72),
    white = color(1, 1, 1),
}

Theme.TONES = {
    good = color(0.22, 0.88, 0.3),
    fair = color(0.9, 0.86, 0.3),
    warning = color(0.96, 0.66, 0.16),
    bad = color(1, 0.4, 0.16),
    worst = color(0.96, 0.14, 0.11),
    plain = Theme.COLORS.dim,
}

-- The smallest font of the game, for which the old panel was drawn.
local USUAL = 19

local Sizes = {}
Sizes.__index = Sizes

function Sizes:unit(points)
    return math.floor(points * self.small / USUAL + 0.5)
end

function Theme.sizes()
    local manager = getTextManager()
    local size = setmetatable({
        small = manager:getFontHeight(UIFont.Small),
        medium = manager:getFontHeight(UIFont.Medium),
        large = manager:getFontHeight(UIFont.Large),
    }, Sizes)
    size.pad, size.gap = size:unit(12), size:unit(8)
    return size
end

function Theme.picture(name)
    return getTexture("media/ui/EHR2/" .. name .. ".png")
end

function Theme.itemPicture(fullType)
    local item = getScriptManager():getItem(fullType)
    return item and item:getNormalTexture()
end

return Theme
