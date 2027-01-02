-- The fonts of the installed game, to measure texts exactly as it does.
--
--   Fonts.load("RU", "1x")  -> { Small = font, Medium = font, Large = font }; "EN dyslexic" is English with that option
--   Fonts.width(font, line), font.height

local Fonts = {}

local loaded = {}

local function load(path)
    if loaded[path] then
        return loaded[path]
    end
    local font, text = { widths = {} }, host.readGameFile(path)
    font.height = tonumber(text:match("lineHeight=(%d+)"))
    font.path = path:gsub("%.fnt$", "")
    for id, advance in text:gmatch("char id=(%d+)[^\n]-xadvance=(%-?%d+)") do
        font.widths[tonumber(id)] = tonumber(advance)
    end
    loaded[path] = font
    return font
end

local ENDINGS = { RU = "Cyrillic", ["EN dyslexic"] = "Dyslexic" }

function Fonts.load(language, size)
    local fonts = {}
    for _, name in ipairs({ "Small", "Medium", "Large" }) do
        fonts[name] = load(string.format("media/fonts/%s/%s/zomboid%s%s.fnt", language:sub(1, 2), size, name,
            ENDINGS[language] or ""))
    end
    return fonts
end

function Fonts.width(font, line)
    local width = 0
    for i = 1, #line do
        width = width + (font.widths[line:byte(i)] or 0)
    end
    return width
end

return Fonts
