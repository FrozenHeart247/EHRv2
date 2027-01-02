-- The blood: a bar with numbers for those who wear a medical watch, a feeling for everybody else.
--
--   BloodPanel.height(size, isTight)            isTight: without a title, for low screens
--   BloodPanel.draw(sheet, blood, x, y, w, isTight)          blood: see ViewModel/BloodView

local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Widgets = require "EHR2/Client/Panel/Widgets"

local BloodPanel = {}

local COLORS, TONES = Theme.COLORS, Theme.TONES

local function rowHeight(size)
    return size.large + size.small + size:unit(4)
end

function BloodPanel.height(size, isTight)
    return rowHeight(size) + size.pad + (isTight and size.pad or Widgets.titleHeight(size) + size.gap)
end

local function addPicture(sheet, blood, x, y, w, h)
    local texture = Theme.picture("BloodBag")
    if not blood.missing then
        sheet:picture(texture, x, y, math.floor(h * 70 / 128), h)
        return
    end
    sheet:picture(Theme.itemPicture("ExtensiveHealth.EHRMedicalWatch_Left"), x, y + math.floor((h - w) / 2), w, w, 0.45)
end

-- As many of these as there is room for, the first ones matter most.
local function addNotes(sheet, notes, x, y, w)
    local right = x + w
    for i, note in ipairs(notes) do
        local line = Text.of(note.text)
        local wide = Text.width(line, "small")
        if x + wide > right then
            if i == 1 then
                sheet:text(line, x, y, "small", note.color, right - x)
            end
            return
        end
        if i > 1 then
            sheet:rect(x - sheet.size.gap, y + sheet.size:unit(4), 1, sheet.size:unit(11), COLORS.red, 0.62)
        end
        sheet:text(line, x, y, "small", note.color)
        x = x + wide + 2 * sheet.size.gap
    end
end

local function notesOf(blood)
    local notes = {}
    if blood.loss then
        notes[1] = { text = blood.loss, color = TONES.bad }
    end
    notes[#notes + 1] = { text = blood.feeling, color = TONES[blood.tone] }
    if blood.charge and blood.charge > 0 then
        notes[#notes + 1] = { text = { "IGUI_EHR2_Panel_Watch", blood.charge },
            color = TONES[blood.chargeTone] }
    end
    return notes
end

function BloodPanel.draw(sheet, blood, x, y, w, isTight)
    local size = sheet.size
    local h = BloodPanel.height(size, isTight)
    local top = Widgets.frame(sheet, x, y, w, h, not isTight and Text.of({ "IGUI_EHR2_Panel_Blood" }) or nil)
    local tall, wide = rowHeight(size), size:unit(36)
    local left, right = x + size.pad, x + w - size.pad
    addPicture(sheet, blood, left, top, wide, tall)
    left = left + wide + size.gap
    local barY, barH, notesY = top + size:unit(4), size.large - size:unit(6), top + tall - size.small
    if blood.missing then
        sheet:rect(left, barY, right - left, barH, COLORS.hole)
        sheet:border(left, barY, right - left, barH, COLORS.borderDim)
        sheet:textCentre(Text.of(blood.missing), left + size.gap, barY + math.floor((barH - size.small) / 2),
            right - left - 2 * size.gap, "small", COLORS.dim)
    else
        local volume = Text.of({ "IGUI_EHR2_Panel_Volume", blood.ml, blood.full })
        local column = math.max(Text.width(volume, "small"), Text.width("100%", "large"))
        sheet:textRight(blood.percent .. "%", right, top, "large", COLORS.red)
        sheet:textRight(volume, right, notesY, "small", COLORS.dim)
        right = right - column - 2 * size.gap
        Widgets.bar(sheet, left, barY, right - left, barH, blood.percent / 100, COLORS.red)
    end
    addNotes(sheet, notesOf(blood), left, notesY, right - left)
    return y + h
end

return BloodPanel
