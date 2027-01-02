-- The player's side of the game that the mod touches: texts, the context menu, a window, sleep. Only as much as the
-- mod uses; the look of it is checked in the game.
--
--   game.screen.asleep      hours of every sleep that was started
--   game.screen.speed       the game speed that was set
--   game.screen.queue       timed actions that were started
--   game.screen.windows     open windows
--   game.screen.isClockShown            false when the mod has just hidden the game's clock

local Stub = require "support/Stub"

local Screen = {}

local function derive(parent, name)
    local class = { Type = name }
    class.__index = class
    return setmetatable(class, { __index = parent })
end

local function newClass(methods)
    methods.__index = methods
    methods.derive = derive
    return methods
end

local function nothing() end

local function newAction(class, character)
    return setmetatable({ character = character }, class)
end

local function newWindow(screen)
    return newClass({
        new = function(class) return setmetatable({ width = 700 }, class) end,
        initialise = nothing, setTitle = nothing, prerender = nothing, render = nothing,
        addToUIManager = function(self) screen.windows[#screen.windows + 1] = self end,
        removeFromUIManager = function() screen.windows = {} end,
        titleBarHeight = function() return 16 end,
        drawText = function(_, text) screen.drawn[#screen.drawn + 1] = text end,
    })
end

-- A menu as a list: { { text, target, call, args, menu }, ... }.
function Screen.newMenu()
    local menu = { options = {} }
    function menu:addOption(text, target, call, ...)
        local option = { text = text, target = target, call = call, args = { ... } }
        self.options[#self.options + 1] = option
        return option
    end
    menu.addDebugOption = menu.addOption
    function menu:addSubMenu(option, sub)
        option.menu = sub
    end
    function menu:find(text)
        for _, option in ipairs(self.options) do
            if option.text == text then
                return option
            end
        end
        return nil
    end
    return menu
end

function Screen.choose(option)
    option.call(option.target, unpack(option.args))
end

function Screen.install(env, game)
    local screen = { asleep = {}, queue = {}, windows = {}, drawn = {} }
    game.screen = screen
    env.ISBaseTimedAction = newClass({ new = newAction, setActionAnim = nothing })
    env.ISTimedActionQueue = {
        add = function(action) screen.queue[#screen.queue + 1] = action end,
        clear = function() screen.queue = {} end,
    }
    env.ISCollapsableWindow = newWindow(screen)
    env.ISContextMenu = { getNew = function() return Screen.newMenu() end }
    env.getText = function(key, ...)
        if game.ui and game.ui.isTranslated then
            return game.ui:translate(key, ...)
        end
        return table.concat({ key, ... }, ":")
    end
    env.IsoPlayer = {
        allPlayersAsleep = function()
            for _, player in ipairs(game.players) do
                if not player.facts.isAsleep then
                    return false
                end
            end
            return true
        end,
    }
    local clock = Stub.new("zombie.ui.Clock", {
        setVisible = function(_, value) screen.isClockShown = value end,
        isVisible = function() return screen.isClockShown ~= false end,
    })
    env.UIManager = {
        setFadeBeforeUI = nothing, FadeOut = nothing, getClock = function() return clock end,
        AddUI = function(element) game.ui:add(element) end,
        RemoveElement = function(element) game.ui:remove(element) end,
        getSpeedControls = function()
            return { SetCurrentGameSpeed = function(_, speed) screen.speed = speed end }
        end,
    }
    env.getSleepingEvent = function()
        return Stub.new("zombie.ai.sadisticAIDirector.SleepingEvent", {
            setPlayerFallAsleep = function(_, _, hours) screen.asleep[#screen.asleep + 1] = hours end,
        })
    end
end

return Screen
