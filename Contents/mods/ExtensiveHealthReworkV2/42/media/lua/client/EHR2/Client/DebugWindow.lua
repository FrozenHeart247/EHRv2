-- Shows the true health state of a character, as the owner of the state has it. Only for debugging.
--
--   DebugWindow.open(player)
--   DebugWindow.receive(message)     the answer to "debug.show"
--   DebugWindow.linesOf(table)       the text of it

require "ISUI/ISCollapsableWindow"
local Transport = require "EHR2/Game/Transport"

local DebugWindow = {}

local Window = ISCollapsableWindow:derive("EHR2DebugWindow")

-- One window for each player of this screen.
local windows = {}

local SECONDS = 1
local INDENT = "    "

local function isBefore(a, b)
    return tostring(a) < tostring(b)
end

local function textOf(value)
    if type(value) == "number" and value ~= math.floor(value) then
        return string.format("%.4f", value)
    end
    return tostring(value)
end

local function addLines(lines, data, indent)
    local names = {}
    for name in pairs(data) do
        names[#names + 1] = name
    end
    table.sort(names, isBefore)
    for _, name in ipairs(names) do
        local value = data[name]
        if type(value) == "table" then
            lines[#lines + 1] = indent .. tostring(name)
            addLines(lines, value, indent .. INDENT)
        else
            lines[#lines + 1] = indent .. tostring(name) .. " = " .. textOf(value)
        end
    end
end

function DebugWindow.linesOf(data)
    local lines = {}
    addLines(lines, data, "")
    return lines
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    local now = getTimestampMs() / 1000
    if now - (self.askedAt or 0) >= SECONDS then
        self.askedAt = now
        Transport.toServer(self.player, "debug.show", {})
    end
end

-- Two columns: the state and what the last step saw.
function Window:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed then
        return
    end
    local height = getTextManager():getFontHeight(UIFont.Small)
    for column, lines in ipairs(self.columns) do
        for i, line in ipairs(lines) do
            self:drawText(line, 10 + (column - 1) * self.width / 2, self:titleBarHeight() + 4 + (i - 1) * height, 1, 1, 1,
                1, UIFont.Small)
        end
    end
end

function Window:close()
    windows[self.playerNum] = nil
    self:removeFromUIManager()
end

function DebugWindow.open(player)
    local num = player:getPlayerNum()
    if windows[num] then
        windows[num]:close()
    end
    local window = Window:new(80, 80, 700, 760)
    window.player, window.playerNum, window.columns = player, num, {}
    window:initialise()
    window:setTitle(getText("IGUI_EHR2_Debug"))
    window:addToUIManager()
    windows[num] = window
end

function DebugWindow.receive(message)
    local window = windows[message.player]
    if window then
        window.columns = { DebugWindow.linesOf(message.state), DebugWindow.linesOf(message.seen) }
    end
end

return DebugWindow
