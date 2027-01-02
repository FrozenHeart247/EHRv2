-- The drawing that the health panel makes once and repeats: cutting and wrapping texts, scrolling, clicks.

local Scenes = require "support/Scenes"

local scene = Scenes.start("well")
local Sheet = scene.world:require("EHR2/Client/Panel/Sheet")
local Text = scene.world:require("EHR2/Client/Panel/Text")
local Theme = scene.world:require("EHR2/Client/Panel/Theme")

local WHITE = Theme.COLORS.white

test("a text that is too long is cut with dots and always fits", function()
    local line = "Long name of a very rare medicine"
    local full = Text.width(line, "small")
    check.equal(Text.fit(line, "small", full), line, "it just fits")
    for width = 0, full - 1, 7 do
        local cut = Text.fit(line, "small", width)
        check.isTrue(Text.width(cut, "small") <= width, width .. ": " .. cut)
        check.isTrue(cut == "" or cut:sub(-3) == "...", width .. ": " .. cut)
        check.isTrue(width < 30 or #cut > 3, width .. ": nothing is left of it")
    end
end)

test("a text in lines keeps its words, no line is too wide, the last one is cut", function()
    local words = "one two three four five six seven eight nine ten"
    local lines = Text.wrap(words, "small", 60, 99)
    check.equal(table.concat(lines, " "), words, "all the words")
    check.isTrue(#lines > 3, "lines: " .. #lines)
    lines = Text.wrap(words, "small", 60, 2)
    check.equal(#lines, 2, "no more lines than asked for")
    check.equal(lines[2]:sub(-3), "...", "the rest is missing")
    for _, line in ipairs(Text.wrap("Donaudampfschifffahrtsgesellschaft is long", "small", 60, 5)) do
        check.isTrue(Text.width(line, "small") <= 60, "too wide: " .. line)
    end
end)

test("texts are translated with the texts inside them", function()
    check.equal(Text.of({ "IGUI_EHR2_Dose_In", { "IGUI_EHR2_Time_Both", 3, 20 } }),
        scene.ui:translate("IGUI_EHR2_Dose_In", scene.ui:translate("IGUI_EHR2_Time_Both", 3, 20)))
    check.equal(Text.of({ part = "Hand_L" }), "Left Hand")
end)

test("a text with a width stays in it, at the left and at the right", function()
    local sheet = Sheet.new(Theme.sizes(), {})
    sheet:text("Something far too long for this", 10, 0, "small", WHITE, 50)
    sheet:textRight("Something far too long for this", 200, 0, "small", WHITE, 50)
    sheet:textCentre("Something far too long for this", 300, 0, 50, "small", WHITE)
    for i, from in ipairs({ 10, 150, 300 }) do
        local op = sheet.ops[i]
        check.isTrue(op.x >= from and op.x + Text.width(op.line, "small") <= from + 50, i .. ": " .. op.line)
    end
end)

-- Ten buttons of 20 points in a place for three of them.
local function newList(scrolls)
    local sheet = Sheet.new(Theme.sizes(), scrolls)
    sheet:area(0, 0, 100, 20, { click = "title" })
    sheet:open("list", 0, 100, 100, 60)
    for i = 1, 10 do
        sheet:area(0, 100 + (i - 1) * 20, 100, 20, { click = "line", value = i })
    end
    sheet:close(300)
    return sheet
end

test("in a scrolled list a click finds what is under the mouse", function()
    local sheet = newList({ list = 50 })
    for y, line in pairs({ [100] = 3, [109] = 3, [110] = 4, [159] = 6 }) do
        check.equal(sheet:areaAt(5, y).value, line, "at " .. y)
    end
    local _, y = sheet:areaAt(5, 115)
    check.equal(y, 110, "where the button is now")
    check.equal(sheet:areaAt(5, 170), nil, "under the list nothing can be clicked")
    check.equal(sheet:areaAt(5, 5).click, "title", "outside of it")
end)

test("the wheel stops at both ends, and turns back at once", function()
    local scrolls = {}
    local sheet = newList(scrolls)
    for _ = 1, 50 do
        sheet:scroll(5, 120, 1)
    end
    check.equal(scrolls.list, 140, "the end")
    sheet:scroll(5, 120, -1)
    check.isTrue(scrolls.list < 140, "one step back")
    for _ = 1, 50 do
        sheet:scroll(5, 120, -1)
    end
    check.equal(scrolls.list, 0, "the beginning")
    check.equal(sheet:scroll(5, 50, 1), false, "outside of the list")
end)
