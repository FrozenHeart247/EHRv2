-- The main tab: blood on top, the body on the left and, in the wide window, diseases and medicine on the right.
--
--   Monitor.minHeight(size)                          the least it needs; in a low window some titles make room
--   Monitor.draw(sheet, view, box, state)
--       view     see ViewModel
--       box      { x, y, w, h }
--       state    { isWide, selected = part or nil, canExamine }

local BloodPanel = require "EHR2/Client/Panel/BloodPanel"
local BodyPanel = require "EHR2/Client/Panel/BodyPanel"
local ConditionList = require "EHR2/Client/Panel/ConditionList"
local MedicationList = require "EHR2/Client/Panel/MedicationList"
local Overview = require "EHR2/Client/Panel/Overview"
local Widgets = require "EHR2/Client/Panel/Widgets"

local Monitor = {}

local LEFT_WIDTH = 390

-- Before the titles go: a disease, a late dose and what else there is.
local IMPORTANT_LINES = 3

local function heightOf(size, lines, isTight)
    return BloodPanel.height(size, isTight) + size.gap + Overview.height(size, lines) + size.gap
        + BodyPanel.height(size, isTight)
end

function Monitor.minHeight(size)
    return heightOf(size, 0, true)
end

-- How many lines the overview should have: in the wide window the cards say it all.
local function wantedLines(view, state)
    return state.isWide and 0 or #Overview.linesOf(view)
end

-- The body takes what it needs, the lines of the overview share the rest.
local function drawLeft(sheet, view, x, y, w, h, state)
    local size, lines = sheet.size, 0
    local wanted = wantedLines(view, state)
    local free = h - size.gap - BodyPanel.height(size, state.isTight)
    while lines < wanted and Overview.height(size, lines + 1) <= free do
        lines = lines + 1
    end
    local overview = Overview.height(size, lines)
    Overview.draw(sheet, view, x, y, w, overview, lines, state.canExamine)
    BodyPanel.draw(sheet, view.body, x, y + overview + size.gap, w, h - overview - size.gap, state.selected, state.isTight)
end

local function drawRight(sheet, view, x, y, w, h)
    local size = sheet.size
    Widgets.frame(sheet, x, y, w, h)
    local top, left = y + size.gap, x + size.gap
    sheet:open("cards", left, top, w - 2 * size.gap, h - 2 * size.gap)
    -- Room for the scroll bar.
    local inner = w - 2 * size.gap - size:unit(8)
    local bottom = ConditionList.draw(sheet, view.conditions, left, top, inner)
    sheet:close(MedicationList.draw(sheet, view.medications, view.effects, left, bottom, inner))
end

function Monitor.draw(sheet, view, box, state)
    local size = sheet.size
    state.isTight = heightOf(size, math.min(IMPORTANT_LINES, wantedLines(view, state)), false) > box.h
    local y = BloodPanel.draw(sheet, view.blood, box.x, box.y, box.w, state.isTight) + size.gap
    local h = box.y + box.h - y
    if not state.isWide then
        drawLeft(sheet, view, box.x, y, box.w, h, state)
        return
    end
    local left = math.min(size:unit(LEFT_WIDTH), math.floor(box.w * 0.45))
    drawLeft(sheet, view, box.x, y, left, h, state)
    drawRight(sheet, view, box.x + left + size.gap, y, box.w - left - size.gap, h)
end

return Monitor
