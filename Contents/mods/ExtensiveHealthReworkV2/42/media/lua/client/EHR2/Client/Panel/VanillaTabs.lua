-- The tabs of the game's own character window inside the panel: info, skills, health, protection and temperature. They are
-- copies made by the game's classes, each one when it is opened for the first time.
--
--   VanillaTabs.all()                       -> { { id, label }, ... }
--   VanillaTabs.show(panel, id, box)        box: { x, y, w, h }; an id of another tab hides them all
--   VanillaTabs.refresh(panel)              the clothes of the character have changed

require "XpSystem/ISUI/ISCharacterScreen"
require "XpSystem/ISUI/ISCharacterInfo"
require "XpSystem/ISUI/ISHealthPanel"
require "XpSystem/ISUI/ISCharacterProtection"
require "XpSystem/ISUI/ISClothingInsPanel"
local Scroller = require "EHR2/Client/Panel/Scroller"

local VanillaTabs = {}

-- A copy must not end the window of reading at once: the game closes it when its owner is not the game's own screen. So
-- the button opens the one of the game.
local function openLiterature(view)
    getPlayerInfoPanel(view.playerNum).charScreen:onShowLiterature()
end

local function newInfo(panel, w, h)
    return ISCharacterScreen:new(0, 0, w, h, panel.playerNum)
end

-- The newest window of this class is the one that the rest of the game talks to, and that must stay the game's own.
local function newSkills(panel, w, h)
    local own = ISCharacterInfo.instance
    local view = ISCharacterInfo:new(0, 0, w, h, panel.playerNum)
    ISCharacterInfo.instance = own
    return view
end

local function newHealth(panel, w, h)
    local own = ISHealthPanel.instance
    local view = ISHealthPanel:new(panel.player, 0, 0, w, h)
    ISHealthPanel.instance = own
    return view
end

local function newProtection(panel, w, h)
    return ISCharacterProtection:new(0, 0, w, h, panel.playerNum)
end

-- The game lets the list of injuries grow with its window. Here it gets a scroll bar, above the line at the bottom.
local function fitList(view)
    local list = view.listbox
    local room = view.height - list.y - getTextManager():getFontHeight(UIFont.Small) - 20
    list:setHeight(math.max(0, math.min(list.height, room)))
    list.vscroll:setHeight(list.height)
end

local function newTemperature(panel, w, h)
    return ISClothingInsPanel:new(panel.player, 0, 0, w, h)
end

local TABS = {
    { id = "info", text = "info", new = newInfo },
    { id = "skills", text = "skills", new = newSkills },
    { id = "health", text = "health", new = newHealth, fit = fitList },
    { id = "protection", text = "protection", new = newProtection },
    -- It finds a place for everything when it is made, and never again. In a low window that is too much.
    { id = "temperature", text = "clothingIns", new = newTemperature, isFixed = true },
}

function VanillaTabs.all()
    local tabs = {}
    for i, tab in ipairs(TABS) do
        tabs[i] = { id = tab.id, label = xpSystemText[tab.text] }
    end
    return tabs
end

-- In the game's window these tabs give their size to the window. Here they take the room they are given.
local function keepWidth(view)
    ISPanel.setWidth(view, view.givenWidth)
end

local function keepHeight(view)
    ISPanel.setHeight(view, view.givenHeight)
end

-- And what does not fit must not be drawn over the frame.
local function prerender(view)
    view:setStencilRect(0, 0, view.width, view.height)
    view.ownPrerender(view)
end

local function render(view)
    view.ownRender(view)
    if view.fit then
        view:fit()
    end
    view:clearStencilRect()
end

local function newFixed(panel, tab, box)
    local view = tab.new(panel, box.w, box.h)
    view.givenWidth = box.w
    view.setWidthAndParentWidth, view.setHeightAndParentHeight = keepWidth, ISPanel.setHeight
    view:initialise()
    local scroller = Scroller.new(view, box.w, box.h)
    scroller.madeFor = box.w
    panel:addChild(scroller)
    scroller:setVisible(false)
    return scroller
end

local function newView(panel, tab, box)
    if tab.isFixed then
        return newFixed(panel, tab, box)
    end
    local view = tab.new(panel, box.w, box.h)
    view.givenWidth, view.givenHeight, view.fit = box.w, box.h, tab.fit
    view.setWidthAndParentWidth, view.setHeightAndParentHeight = keepWidth, keepHeight
    view.ownPrerender, view.ownRender = view.prerender, view.render
    view.prerender, view.render = prerender, render
    view:initialise()
    panel:addChild(view)
    view:setVisible(false)
    if view.literatureButton then
        view.literatureButton.target = view
        view.literatureButton.onclick = openLiterature
    end
    return view
end

local function place(view, box)
    view.givenWidth, view.givenHeight = box.w, box.h
    view:setX(box.x)
    view:setY(box.y)
    ISPanel.setWidth(view, box.w)
    ISPanel.setHeight(view, box.h)
    if view.madeFor then
        Scroller.fit(view)
    end
end

function VanillaTabs.show(panel, id, box)
    local views = panel.gameTabs or {}
    panel.gameTabs = views
    for _, tab in ipairs(TABS) do
        local isShown = tab.id == id
        if isShown and tab.isFixed and views[id] and views[id].madeFor ~= box.w and not panel.resizing then
            panel:removeChild(views[id])
            views[id] = nil
        end
        if isShown and not views[id] then
            views[id] = newView(panel, tab, box)
        end
        local view = views[tab.id]
        if view and view:getIsVisible() ~= isShown then
            view:setVisible(isShown)
            -- The picture of the character is made again only when asked for.
            view.refreshNeeded = isShown
            view.doctorLevel = panel.player:getPerkLevel(Perks.Doctor)
        end
        if isShown then
            place(view, box)
        end
    end
end

function VanillaTabs.refresh(panel)
    if panel.gameTabs and panel.gameTabs.info then
        panel.gameTabs.info.refreshNeeded = true
    end
end

return VanillaTabs
