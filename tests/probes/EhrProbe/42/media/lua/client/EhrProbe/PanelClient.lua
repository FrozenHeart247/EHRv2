-- The health panel and the medical watch as the person at the keyboard uses them. Clicks go to the same functions that the
-- game calls for the mouse.

local Link = require "EhrProbe/Link"

local Watch = require "EHR2/Game/Watch"

local handlers = Link.handlers

-- The panel of the mod among the windows of the game.
local function panel()
    local windows = UIManager.getUI()
    for i = 0, windows:size() - 1 do
        local window = windows:get(i):getTable()
        if window and window.Type == "EHR2HealthPanel" then
            return window
        end
    end
    return nil
end

-- The mod draws these tabs itself: a title that only this one has. The others are views of the game.
local OWN_TABS = { monitor = "IGUI_EHR2_Panel_Conditions", immunity = "IGUI_EHR2_Panel_Immunity" }

local function hasText(sheet, line)
    for _, target in ipairs({ sheet, unpack(sheet.regions) }) do
        for _, op in ipairs(target.ops) do
            if op.line == line then
                return true
            end
        end
    end
    return false
end

-- True when the chosen tab really fills the window, and no other lies over it.
local function isTabShown(window)
    local shown = {}
    for id, view in pairs(window.gameTabs or {}) do
        if view:getIsVisible() and view:getHeight() > 0 then
            shown[#shown + 1] = id
        end
    end
    local title = OWN_TABS[window.tab]
    if title then
        return #shown == 0 and hasText(window.sheet, getText(title))
    end
    return #shown == 1 and shown[1] == window.tab
end

local function look()
    local window = panel()
    local view = window and window.view
    return {
        isOpen = window ~= nil and window:isOpen(), isGameOpen = getPlayerInfoPanel(0):getIsVisible(),
        tab = window and window.tab, isTabShown = window and isTabShown(window),
        isWide = window and window.isWide, percent = view and view.blood.percent,
        charge = view and view.blood.charge, loss = view and view.blood.loss and view.blood.loss[2],
        cards = view and #view.conditions, title = view and view.conditions[1]
            and view.conditions[1].title[1], parts = view and #view.body.parts, medications = view and #view.medications,
        errors = getLuaDebuggerErrorCount(),
    }
end

function handlers.panel(_, answer)
    answer(look())
end

function handlers.healthKey(_, answer)
    getPlayerInfoPanel(0):toggleView(xpSystemText.health)
    answer(true)
end

function handlers.heart(_, answer)
    ISEquippedItem.instance:onOptionMouseDown(ISEquippedItem.instance.healthBtn, 0, 0)
    answer(true)
end

function handlers.closeGame(_, answer)
    getPlayerInfoPanel(0):close()
    answer(true)
end

-- The lists have places of their own. What is scrolled out of sight is found too.
local function find(window, click, value)
    for _, target in ipairs({ window.sheet, unpack(window.sheet.regions) }) do
        for _, area in ipairs(target.areas) do
            if area.click == click and (value == nil or area.value == value) then
                return area
            end
        end
    end
    return nil
end

local function middle(area)
    return area.x + area.w / 2, area.y + area.h / 2
end

-- click: what the place does, see Sheet:area; value: which of them.
function handlers.click(args, answer)
    local window = panel()
    local area = window and find(window, args.click, args.value)
    if area then
        local x, y = middle(area)
        window:onMouseDown(x, y)
        window:onMouseUp(x, y)
    end
    answer({ isFound = area ~= nil })
end

-- Treating ------------------------------------------------------------------------------------------------------------

local function pointOnBody(scheme, part)
    for y = 0, scheme.height, 2 do
        for x = 0, scheme.width, 2 do
            local bp = scheme:getPartForCoordinate(x, y)
            if bp and bp.part == part then
                return x, y
            end
        end
    end
    return nil
end

function handlers.treatMenu(args, answer)
    local window = panel()
    if args.isOnBody then
        local x, y = pointOnBody(window.scheme, args.part)
        if x then
            window.scheme:onRightMouseUp(x, y)
        end
    else
        local area = find(window, "select", args.part)
        if area then
            window:onRightMouseUp(middle(area))
        end
    end
    local menu = getPlayerContextMenu(0)
    answer({ isOpen = menu:getIsVisible() and #menu.options > 0 })
end

-- Clicks the line of the open menu with this text, and the first line of the menu behind it.
local function choose(text)
    local menu = getPlayerContextMenu(0)
    for i, option in ipairs(menu.options) do
        if option.name == text then
            local behind = option.subOption and menu:getSubMenu(option.subOption)
            if behind then
                menu:displaySubMenu(behind, option)
            end
            menu, i = behind or menu, behind and 1 or i
            menu.mouseOver = i
            menu:onMouseUp(0, menu:getHeight() / 2)
            return true
        end
    end
    return false
end

function handlers.choose(args, answer)
    answer(choose(getText(args.text)))
end

function handlers.drop(args, answer)
    local window = panel()
    local area = find(window, "select", args.part)
    if area then
        ISMouseDrag.dragging = { getPlayer():getInventory():getFirstTypeRecurse(args.type) }
        window:onMouseUp(middle(area))
        ISMouseDrag.dragging = nil
    end
    answer(area ~= nil)
end

function handlers.part(args, answer)
    local part, lines = getPlayer():getBodyDamage():getBodyPart(BodyPartType[args.part]), {}
    for _, shown in ipairs(panel().view.body.parts) do
        for _, mark in ipairs(shown.part == args.part and shown.marks or {}) do
            lines[#lines + 1] = mark.text[1]
        end
    end
    answer({ isBandaged = part:bandaged(), isBleeding = part:bleeding(), lines = table.concat(lines, ", ") })
end

-- Pictures and time -----------------------------------------------------------------------------------------------------

-- The game writes the picture into the folder Screenshots of its data.
function handlers.picture(args, answer)
    takeScreenshot(args.name .. ".png")
    answer(true)
end

-- How long the drawing of the open panel takes. The clock counts whole milliseconds, but the mean of many frames is true.
local cost = nil

local function measureDrawing(element, name, isNewFrame)
    local draw = element[name]
    local function timed(self)
        local began = getTimestampMs()
        draw(self)
        cost.frames, cost.ms = cost.frames + (isNewFrame and 1 or 0), cost.ms + getTimestampMs() - began
    end
    element[name] = timed
end

-- The window and the body scheme in it, which the game draws on its own.
function handlers.measure(_, answer)
    local window = panel()
    cost = { frames = 0, ms = 0 }
    measureDrawing(window, "prerender", true)
    measureDrawing(window, "render")
    measureDrawing(window.scheme, "prerender")
    measureDrawing(window.scheme, "render")
    answer(true)
end

function handlers.measured(_, answer)
    local window = panel()
    for _, element in ipairs({ window, window.scheme }) do
        element.prerender, element.render = nil, nil
    end
    answer(cost)
end

function handlers.wear(args, answer)
    ISInventoryPaneContextMenu.wearItem(getPlayer():getInventory():getFirstTypeRecurse(args.type), 0)
    answer(true)
end

-- A right click on the watch in the inventory, then the line with this text.
function handlers.watchMenu(args, answer)
    ISInventoryPaneContextMenu.createMenu(0, true, { Watch.worn(getPlayer()) }, 200, 200)
    answer(choose(getText(args.text, args.value)))
end

function handlers.watch(_, answer)
    local player = getPlayer()
    local watch, battery = Watch.worn(player), Watch.batteryOf(player)
    answer({ charge = watch and Watch.chargeOf(watch), isWorn = watch ~= nil,
        batteries = player:getInventory():getCountTypeRecurse(Watch.BATTERY),
        battery = battery and battery:getCurrentUsesFloat(), isClockShown = UIManager.getClock():isVisible() })
end
