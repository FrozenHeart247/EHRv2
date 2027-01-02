-- A frame for a view of the game that can be taller than its place. The wheel moves the view up and down in it.
--
--   Scroller.new(view, w, h)        the view becomes its child
--   Scroller.fit(scroller)          after a change of the size

local Sheet = require "EHR2/Client/Panel/Sheet"
local Theme = require "EHR2/Client/Panel/Theme"

local Scroller = {}

local function hiddenOf(scroller)
    return math.max(0, scroller.view.height - scroller.height)
end

local function scrollTo(scroller, offset)
    scroller.view:setY(-math.max(0, math.min(hiddenOf(scroller), offset)))
end

-- Nothing of the view may be drawn outside of its frame.
local function prerender(scroller)
    scroller:setStencilRect(0, 0, scroller.width, scroller.height)
end

local function render(scroller)
    scroller:clearStencilRect()
    Sheet.drawScrollBar(scroller, Theme.sizes(), { x = 0, y = 0, w = scroller.width, h = scroller.height,
        hidden = hiddenOf(scroller) }, -scroller.view.y)
end

local function onMouseWheel(scroller, steps)
    scrollTo(scroller, -scroller.view.y + steps * Theme.sizes():unit(32))
    return true
end

function Scroller.fit(scroller)
    scrollTo(scroller, -scroller.view.y)
end

function Scroller.new(view, w, h)
    local scroller = ISPanel:new(0, 0, w, h)
    scroller.view = view
    scroller.prerender, scroller.render, scroller.onMouseWheel = prerender, render, onMouseWheel
    scroller:initialise()
    scroller:addChild(view)
    return scroller
end

return Scroller
