-- Texts of the panel: translating what ViewModel gives, and making it fit.
--
--   Text.of({ "IGUI_EHR2_Dose_In", { "IGUI_EHR2_Time_Hours", 3 } })     "in 3 h"; { part = "Hand_L" } is a body part
--   Text.list(texts)                                                    joined with commas
--   Text.width(line, "small")
--   Text.fit(line, "small", width)                                      cut with dots when it is too long
--   Text.wrap(line, "small", width, maxLines)                           -> lines

local Text = {}

local FONTS = { small = UIFont.Small, medium = UIFont.Medium, large = UIFont.Large }

local DOTS = "..."

function Text.of(text)
    if type(text) ~= "table" then
        return tostring(text)
    elseif text.part then
        return BodyPartType.getDisplayName(BodyPartType[text.part])
    end
    local args = {}
    for i = 2, #text do
        args[i - 1] = Text.of(text[i])
    end
    return getText(text[1], unpack(args))
end

function Text.list(texts)
    local lines = {}
    for i, text in ipairs(texts) do
        lines[i] = Text.of(text)
    end
    return table.concat(lines, ", ")
end

function Text.width(line, font)
    return getTextManager():MeasureStringX(FONTS[font], line)
end

function Text.fit(line, font, width)
    local wide = Text.width(line, font)
    if wide <= width then
        return line
    end
    -- A first guess by the average letter, then one letter at a time.
    local length = math.min(#line - 1, math.floor(#line * width / wide))
    while length > 0 and Text.width(line:sub(1, length) .. DOTS, font) > width do
        length = length - 1
    end
    return length > 0 and line:sub(1, length) .. DOTS or ""
end

function Text.wrap(line, font, width, maxLines)
    local lines, current = {}, nil
    for word in line:gmatch("%S+") do
        local longer = current and current .. " " .. word or word
        if not current or #lines + 1 == maxLines or Text.width(longer, font) <= width then
            current = longer
        else
            lines[#lines + 1], current = current, word
        end
    end
    lines[#lines + 1] = current
    for i = 1, #lines do
        lines[i] = Text.fit(lines[i], font, width)
    end
    return lines
end

return Text
