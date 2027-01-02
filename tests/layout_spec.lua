-- The drawing of the health panel: every text fits and lies on nothing else, whatever the font, the language, the screen
-- and the size of the window.

local Scenes = require "support/Scenes"

-- The part of a drawn text that can be seen.
local function visible(op)
    local clip = op.clip or { x = 0, y = 0, w = 10000, h = 10000 }
    local x, y = math.max(op.x, clip.x), math.max(op.y, clip.y)
    return { line = op.line, x = x, y = y, right = math.min(op.x + op.w, clip.x + clip.w),
        bottom = math.min(op.y + op.h, clip.y + clip.h) }
end

local function textsOf(ui)
    local texts = {}
    for _, op in ipairs(ui.drawn) do
        if op.kind == "text" and op.line ~= "" then
            local text = visible(op)
            if text.right > text.x and text.bottom > text.y then
                texts[#texts + 1] = text
            end
        end
    end
    return texts
end

-- Letters do not fill the whole height of a line.
local function doOverlap(a, b)
    return math.min(a.right, b.right) - math.max(a.x, b.x) > 1 and math.min(a.bottom, b.bottom) - math.max(a.y, b.y) > 4
end

local function problemsOf(window, ui, mayCut)
    local texts, problems = textsOf(ui), {}
    local scheme = { line = "the body", x = window.x + window.scheme.x, y = window.y + window.scheme.y }
    scheme.right, scheme.bottom = scheme.x + 123, scheme.y + 302
    if window.scheme:getIsVisible() then
        texts[#texts + 1] = scheme
    end
    for i, a in ipairs(texts) do
        if a.x < window.x or a.y < window.y or a.right > window.x + window.width or a.bottom > window.y + window.height then
            problems[#problems + 1] = a.line .. " is outside"
        end
        if not mayCut and a.line:sub(-3) == "..." then
            problems[#problems + 1] = a.line .. " is cut"
        end
        for j = i + 1, #texts do
            if doOverlap(a, texts[j]) then
                problems[#problems + 1] = a.line .. " lies on " .. texts[j].line
            end
        end
    end
    return problems
end

-- The option of the game for dyslexic players has wider letters, in English only. Other languages come here together with
-- their translations, "RU" works already; the test with texts of double length stands in for them.
local LANGUAGES = { "EN", "EN dyslexic" }
local SCREENS = { ["1x"] = { { 1280, 720 }, { 1920, 1080 } }, ["2x"] = { { 1920, 1080 } }, ["3x"] = { { 1920, 1080 } },
    ["4x"] = { { 1920, 1080 }, { 2560, 1440 } } }

-- One game for each state, the rest can change while it runs.
local games = {}

local function checkViews(scene, name, problems, mayCut)
    local ui, window = scene.ui, scene.panel(false)
    for _, view in ipairs({ "small", "monitor", "immunity" }) do
        if view ~= "small" then
            window:setWide(true)
            window.tab, window.isStale = view, true
            ui:frame()
        end
        local where = table.concat({ ui.language, ui.screen[1], name, view }, " ") .. ": "
        if window.x + window.width > ui.screen[1] or window.y + window.height > ui.screen[2] then
            problems[#problems + 1] = where .. "larger than the screen: " .. window.width .. "x" .. window.height
        end
        for _, problem in ipairs(problemsOf(window, ui, mayCut or name == "worst")) do
            problems[#problems + 1] = where .. problem
        end
    end
    window:close()
end

-- One font size at a time, so that a failure names it.
local function checkSize(fontSize)
    local problems = {}
    for _, name in ipairs(Scenes.NAMES) do
        games[name] = games[name] or Scenes.start(name)
        local scene = games[name]
        scene.ui.fontSize = fontSize
        for _, screen in ipairs(SCREENS[fontSize]) do
            for _, language in ipairs(LANGUAGES) do
                scene.ui.screen, scene.ui.language = screen, language
                checkViews(scene, name, problems)
            end
        end
    end
    check.none(problems, "with the font " .. fontSize)
end

for _, fontSize in ipairs({ "1x", "2x", "3x", "4x" }) do
    test("every text fits, lies on nothing else and is not cut, font " .. fontSize, function()
        checkSize(fontSize)
    end)
end

test("a small window on a low screen still names the illness", function()
    for _, language in ipairs(LANGUAGES) do
        local scene = Scenes.start("ill", { language = language, screen = { 1280, 720 } })
        scene.panel(false)
        check.isTrue(scene.ui:find(scene.ui:translate("IGUI_EHR2_Title_pneumonia")) ~= nil, language)
    end
end)

test("the small window has room for the loss of blood and the feeling side by side", function()
    for fontSize, screens in pairs(SCREENS) do
        for _, language in ipairs(LANGUAGES) do
            local scene = Scenes.start("ill", { language = language, fontSize = fontSize, screen = screens[1] })
            local known, window = Scenes.state("ill"), scene.panel(false)
            for stage, ml in pairs({ healthy = 4900, mild = 4000, moderate = 3500, critical = 2600 }) do
                for _, loss in ipairs({ 5, 1200 }) do
                    known.blood = { ml = ml, loss = loss, stage = stage }
                    scene.receive(known)
                    window:read()
                    scene.ui:frame()
                    local where = table.concat({ fontSize, language, stage, loss }, " ")
                    check.isTrue(scene.ui:find(scene.ui:translate("IGUI_EHR2_Blood_Loss", tostring(loss))) ~= nil, where)
                    check.isTrue(scene.ui:find(scene.ui:translate("IGUI_EHR2_Blood_Feeling_" .. stage)) ~= nil,
                        where .. ": the feeling")
                end
            end
        end
    end
end)

-- As if every text were twice as long, in a language that nobody has tried yet.
test("texts that are too long are cut, not drawn over others", function()
    for _, name in ipairs(Scenes.NAMES) do
        local scene = Scenes.start(name)
        local ui = scene.ui
        local translate = ui.translate
        function ui:translate(key, ...)
            local text = translate(self, key, ...)
            return text .. " " .. text
        end
        local problems = {}
        checkViews(scene, name, problems, true)
        check.none(problems, name)
    end
end)

test("the narrowest wide window holds everything too", function()
    for _, language in ipairs(LANGUAGES) do
        for _, tab in ipairs({ "monitor", "immunity" }) do
            local scene = Scenes.start("ill", { language = language })
            local window = scene.panel(true)
            window.wideWidth, window.wantedHeight, window.tab = 0, 0, tab
            window:fit()
            scene.ui:frame()
            check.none(problemsOf(window, scene.ui), language .. " " .. tab)
        end
    end
end)
