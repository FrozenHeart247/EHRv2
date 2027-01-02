-- The health panel of one player: a small window with the blood and the body, or a wide one with everything. It reads the
-- mirror and the body once a second and draws from what it has read in between. Closed, it costs nothing.
--
--   local window = Window.create(playerNum)
--   window:open(isWide), window:close()
--   window:isOpen()

require "ISUI/ISPanel"
require "ISUI/ISLayoutManager"
local Injuries = require "EHR2/Game/Injuries"
local ViewModel = require "EHR2/ViewModel/ViewModel"
local Mirror = require "EHR2/Client/Mirror"
local SelfExam = require "EHR2/Client/SelfExam"
local BodyScheme = require "EHR2/Client/Panel/BodyScheme"
local Chrome = require "EHR2/Client/Panel/Chrome"
local ImmunityTab = require "EHR2/Client/Panel/ImmunityTab"
local Monitor = require "EHR2/Client/Panel/Monitor"
local Sheet = require "EHR2/Client/Panel/Sheet"
local Text = require "EHR2/Client/Panel/Text"
local Theme = require "EHR2/Client/Panel/Theme"
local Treatment = require "EHR2/Client/Panel/Treatment"
local VanillaTabs = require "EHR2/Client/Panel/VanillaTabs"

local Window = ISPanel:derive("EHR2HealthPanel")

local SECOND = 1000

-- Points of the smallest font: the narrow window has one width, the wide one starts with the second and can be narrowed
-- to the third.
local NARROW, WIDE, LEAST_WIDE, HEIGHT = 420, 990, 820, 820

-- Size and place ------------------------------------------------------------------------------------------------------

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- Keeps the window large enough for what is in it and no larger than the screen. The game itself moves a window back onto
-- the screen when its size changes.
function Window:fit()
    local size = Theme.sizes()
    local screenW, screenH = getCore():getScreenWidth(), getCore():getScreenHeight()
    local least = math.min(screenW, size:unit(self.isWide and LEAST_WIDE or NARROW))
    local leastHeight = Chrome.height(size, self.isWide) + Monitor.minHeight(size) + size.gap
    self:setWidth(self.isWide and clamp(self.wideWidth, least, screenW) or least)
    self:setHeight(clamp(self.wantedHeight, leastHeight, math.max(leastHeight, screenH)))
    self.isStale = true
end

function Window:setWide(isWide)
    self.isWide = isWide
    if not isWide then
        self.tab = "monitor"
    end
    self:fit()
end

-- The game keeps the places of windows for every size of the screen.
function Window:SaveLayout(_, layout)
    layout.x, layout.y, layout.width, layout.height = self.x, self.y, self.wideWidth, self.wantedHeight
end

-- The size first: the game keeps a window of this size on the screen when it is moved.
function Window:RestoreLayout(_, layout)
    self.wideWidth = tonumber(layout.width) or self.wideWidth
    self.wantedHeight = tonumber(layout.height) or self.wantedHeight
    self:setHeight(self.wantedHeight)
    self:setX(tonumber(layout.x) or self.x)
    self:setY(tonumber(layout.y) or self.y)
end

-- What it shows -------------------------------------------------------------------------------------------------------

function Window:read()
    local player, known = self.player, Mirror.of(self.playerNum)
    self.view = known and ViewModel.build(known, Injuries.read(player)) or nil
    self.canExamine = known and SelfExam.isPossible(player, known) or false
    self.isStale = true
end

function Window:tabs()
    local tabs = { { id = "monitor", label = Text.of({ "IGUI_EHR2_Tab_Monitor" }) } }
    if self.view and self.view.immunity then
        tabs[2] = { id = "immunity", label = Text.of({ "IGUI_EHR2_Tab_Immunity" }) }
    end
    for _, tab in ipairs(VanillaTabs.all()) do
        tabs[#tabs + 1] = tab
    end
    return tabs
end

local function drawTab(window, sheet, box)
    local view = window.view
    if window.tab == "immunity" and view and view.immunity then
        ImmunityTab.draw(sheet, view.immunity, box.x, box.y, box.w, box.h)
    elseif window.tab == "monitor" and view then
        Monitor.draw(sheet, view, box, { isWide = window.isWide, selected = window.selected,
            canExamine = window.canExamine })
    elseif not view then
        sheet:textCentre(Text.of({ "IGUI_EHR2_Panel_Waiting" }), box.x, box.y + sheet.size.large, box.w, "medium",
            Theme.COLORS.dim)
    end
end

function Window:redraw()
    self.isStale = false
    if self.tab == "immunity" and self.view and not self.view.immunity then
        self.tab = "monitor"
    end
    local sheet = Sheet.new(Theme.sizes(), self.scrolls)
    local box = Chrome.draw(sheet, self.width, self.height, { isWide = self.isWide, tab = self.tab,
        tabs = self.isWide and self:tabs() or {} })
    drawTab(self, sheet, box)
    self.sheet, self.top = sheet, box.y
    VanillaTabs.show(self, self.tab, box)
    self.scheme:setVisible(sheet.scheme ~= nil)
    if sheet.scheme then
        self.scheme:setX(sheet.scheme.x)
        self.scheme:setY(sheet.scheme.y)
        BodyScheme.show(self.scheme, self.view.body)
    end
end

function Window:prerender()
    local now = getTimestampMs()
    if now - self.readAt >= SECOND then
        if self.player:isDead() then
            self:close()
            return
        end
        self.readAt = now
        self:read()
    end
    if self.isStale then
        self:redraw()
    end
    if self:isMouseOver() then
        self.sheet:draw(self, self:getMouseX(), self:getMouseY())
    else
        self.sheet:draw(self)
    end
end

-- After the children, so that they do not hide it.
function Window:render()
    if self:isMouseOver() then
        local area = self.sheet:areaAt(self:getMouseX(), self:getMouseY())
        if area and area.tip then
            Chrome.drawTip(self, self.sheet.size, area)
        end
    end
end

-- The mouse -----------------------------------------------------------------------------------------------------------

function Window:partChosen(name)
    if self.selected ~= name then
        self.selected, self.isStale = name, true
    end
end

local ACTIONS = {}

function ACTIONS.close(window)
    window:close()
end

function ACTIONS.size(window)
    window:setWide(not window.isWide)
end

function ACTIONS.tab(window, id)
    window.tab, window.isStale = id, true
end

function ACTIONS.examine(window)
    if Treatment.isPossible() and window.canExamine then
        SelfExam.start(window.player)
    end
end

function ACTIONS.select(window, part)
    BodyScheme.choose(window.scheme, window.selected ~= part and part or nil)
end

function ACTIONS.treat(window, part, x, y)
    BodyScheme.choose(window.scheme, part)
    Treatment.showMenu(window, part, x, y)
end

function Window:onMouseDown(x, y)
    self:bringToTop()
    self.pressed = self.sheet:areaAt(x, y)
    if self.pressed then
        return true
    end
    self.grip = { x = x, y = y, w = self.width, h = self.height }
    self.moving = y < self.top
    self.resizing = x > self.width - self.sheet.size:unit(18) and y > self.height - self.sheet.size:unit(18)
    self:setCapture(self.moving or self.resizing)
    return true
end

function Window:release()
    -- Some tabs wait for the end of it, see VanillaTabs.
    self.isStale = self.isStale or self.resizing
    self.moving, self.resizing, self.pressed = false, false, nil
    self:setCapture(false)
end

-- The drawing can be a new one by the time the button is let go.
local function isSame(pressed, area)
    return pressed and area and pressed.click == area.click and pressed.value == area.value
end

function Window:onMouseUp(x, y)
    local pressed, area = self.pressed, self.sheet:areaAt(x, y)
    self:release()
    if area and area.right == "treat" and ISMouseDrag.dragging then
        Treatment.drop(self, area.value)
    elseif isSame(pressed, area) then
        ACTIONS[area.click](self, area.value, x, y)
    end
    return true
end

function Window:onMouseUpOutside()
    self:release()
end

function Window:onRightMouseUp(x, y)
    local area = self.sheet:areaAt(x, y)
    if area and area.right then
        ACTIONS[area.right](self, area.value, x, y)
    end
    return true
end

function Window:onMouseMove(dx, dy)
    if self.moving then
        self:setX(self.x + dx)
        self:setY(self.y + dy)
    elseif self.resizing then
        -- The corner follows the mouse, but not over the edge of the screen: that would push the window away.
        if self.isWide then
            self.wideWidth = math.min(getCore():getScreenWidth() - self.x, self.grip.w + self:getMouseX() - self.grip.x)
        end
        self.wantedHeight = math.min(getCore():getScreenHeight() - self.y, self.grip.h + self:getMouseY() - self.grip.y)
        self:fit()
    end
end

function Window:onMouseMoveOutside(dx, dy)
    self:onMouseMove(dx, dy)
end

function Window:onMouseWheel(steps)
    self.sheet:scroll(self:getMouseX(), self:getMouseY(), steps)
    return true
end

-- Opening and closing -------------------------------------------------------------------------------------------------

function Window:isOpen()
    return self:getIsVisible()
end

function Window:open(isWide)
    if self.player:isDead() then
        return
    end
    self:setWide(isWide)
    self:read()
    self.readAt = getTimestampMs()
    self:redraw()
    self:setVisible(true)
    self:addToUIManager()
    self:bringToTop()
end

function Window:close()
    self:release()
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window.create(playerNum)
    local size = Theme.sizes()
    local left, top = getPlayerScreenLeft(playerNum), getPlayerScreenTop(playerNum)
    local window = Window:new(left + size:unit(70), top + size:unit(20), size:unit(NARROW), size:unit(HEIGHT))
    window.playerNum, window.player = playerNum, getSpecificPlayer(playerNum)
    window.wideWidth, window.wantedHeight = size:unit(WIDE), size:unit(HEIGHT)
    window.tab, window.isWide, window.scrolls, window.readAt = "monitor", false, {}, 0
    window.background = false
    window:initialise()
    window:instantiate()
    window:setVisible(false)
    window.scheme = BodyScheme.new(window)
    window:addChild(window.scheme)
    if playerNum == 0 then
        ISLayoutManager.RegisterWindow("ehr2healthpanel", Window, window)
    end
    return window
end

return Window
