-- The windows of the game: its own Lua classes on a stand-in of the Java element under them, which checks every call
-- and writes down what is drawn.
--
--   local ui = Ui.install(env, game)         also game.ui
--   ui.language, ui.fontSize                 "EN" and "1x" as usual, see support/Fonts for other languages; ui.isTranslated = true gives the real texts
--   ui.screen = { 1920, 1080 }, ui.mouse = { x, y }
--   ui:frame()                               one frame; then ui.drawn = { { kind, x, y, w, h, color... }, ... }
--   ui:move(x, y), ui:press(x, y), ui:letGo(x, y), ui:click(x, y), ui:rightClick(x, y), ui:wheel(x, y, steps)
--   ui:texts()                               every line that the last frame has drawn
--   ui:find("line")                          where it is, or nil
--   ui.roots                                 windows that are open, the one in front last
--   ui.menus                                 { { part = "Hand_L", x, y }, ... }, treatment menus that were opened
--   ui.vanilla                               names of the game's tabs that were toggled
--   ui.layout                                lines of the file with the places of the windows

local Fonts = require "support/Fonts"
local Stub = require "support/Stub"

local Ui = {}
Ui.__index = Ui

local ELEMENT = "zombie.ui.UIElement"

-- What the panel builds on, in the order of the game.
local REAL = { "shared/ISBaseObject", "shared/luautils", "client/ISUI/ISUITextureGetter", "client/ISUI/Style/ISBrush",
    "client/ISUI/Style/ISStyle", "client/ISUI/Style/UIHorizontalAlignment", "client/ISUI/Layout/ISDock",
    "client/ISUI/Layout/ISBounds", "client/ISUI/ISUIElement", "client/ISUI/ISPanel", "client/ISUI/ISPanelJoypad",
    "client/ISUI/BodyParts/ISBodyPartPanel", "client/ISUI/ISLayoutManager", "client/PZAPI/ModOptions" }

-- The Java element ----------------------------------------------------------------------------------------------------

-- What the stand-ins know of themselves, by the stand-in.
local nodes = {}

local function absolute(node)
    local x, y = node.x, node.y
    while node.parent do
        node = node.parent
        x, y = x + node.x, y + node.y
    end
    return x, y
end

local function isIn(node, x, y)
    local left, top = absolute(node)
    return x >= left and y >= top and x < left + node.width and y < top + node.height
end

local function addFields(methods, node)
    for _, name in ipairs({ "x", "y", "width", "height" }) do
        local java = name:sub(1, 1):upper() .. name:sub(2)
        methods["set" .. java] = function(_, value) node[name] = value end
        methods["get" .. java] = function() return node[name] end
    end
    for _, name in ipairs({ "setAnchorLeft", "setAnchorRight", "setAnchorTop", "setAnchorBottom", "setWantKeyEvents",
        "setConsumeMouseEvents", "setWantExtraMouseEvents", "setForceCursorVisible" }) do
        methods[name] = function() end
    end
end

local function addDrawing(methods, node, ui)
    local function draw(kind, x, y, w, h, r, g, b, a, more)
        local left, top = absolute(node)
        more = more or {}
        more.kind, more.x, more.y, more.w, more.h = kind, left + x, top + y, w, h
        more.r, more.g, more.b, more.a, more.clip = r, g, b, a, ui.clip
        ui.drawn[#ui.drawn + 1] = more
    end
    methods.DrawTextureScaledColor = function(_, _, x, y, w, h, r, g, b, a) draw("rect", x, y, w, h, r, g, b, a) end
    methods.DrawTextureScaledAspect = function(_, texture, x, y, w, h, r, g, b, a)
        draw("picture", x, y, w, h, r, g, b, a, { path = texture.path })
    end
    methods.DrawTexture = function(_, texture, x, y, a)
        draw("picture", x, y, texture.width, texture.height, 1, 1, 1, a, { path = texture.path, isWhole = true })
    end
    methods.DrawTextureColor = function(_, texture, x, y, r, g, b, a)
        draw("picture", x, y, texture.width, texture.height, r, g, b, a, { path = texture.path, isWhole = true })
    end
    methods.DrawText = function(_, font, line, x, y, r, g, b, a)
        local real = ui:font(font.name)
        draw("text", x, y, Fonts.width(real, line), real.height, r, g, b, a, { line = line, font = real.path })
    end
    methods.setStencilRect = function(_, x, y, w, h)
        check.equal(ui.clip, nil, "one clip inside another")
        local left, top = absolute(node)
        ui.clip = { x = left + x, y = top + y, w = w, h = h }
    end
    methods.clearStencilRect = function() ui.clip = nil end
end

local function newElement(ui, owner)
    local node = { owner = owner, x = 0, y = 0, width = 0, height = 0, isVisible = true, children = {} }
    local methods = {
        getTable = function() return owner end,
        getAbsoluteX = function() return (absolute(node)) end,
        getAbsoluteY = function()
            local _, y = absolute(node)
            return y
        end,
        getXScroll = function() return 0 end,
        getYScroll = function() return 0 end,
        getScrollHeight = function() return 0 end,
        setVisible = function(_, value) node.isVisible = value end,
        isVisible = function() return node.isVisible end,
        isMouseOver = function() return isIn(node, ui.mouse[1], ui.mouse[2]) end,
        setCapture = function(_, value) ui.captured = value and node or nil end,
        bringToTop = function(self)
            if ui:isOpen(self) then
                ui:add(self)
            end
        end,
        AddChild = function(_, child)
            node.children[#node.children + 1] = nodes[child]
            nodes[child].parent = node
        end,
        RemoveChild = function(_, child)
            for i, other in ipairs(node.children) do
                if other == nodes[child] then
                    table.remove(node.children, i)
                end
            end
        end,
    }
    addFields(methods, node)
    addDrawing(methods, node, ui)
    local element = Stub.new(ELEMENT, methods)
    nodes[element], node.element = node, element
    return element
end

-- Windows -------------------------------------------------------------------------------------------------------------

function Ui:isOpen(element)
    for i, root in ipairs(self.roots) do
        if root == element then
            return true, i
        end
    end
    return false
end

function Ui:add(element)
    self:remove(element)
    self.roots[#self.roots + 1] = element
end

function Ui:remove(element)
    local isOpen, i = self:isOpen(element)
    if isOpen then
        table.remove(self.roots, i)
    end
end

local function draw(node)
    if not node.isVisible then
        return
    end
    node.owner:prerender()
    for _, child in ipairs(node.children) do
        draw(child)
    end
    node.owner:render()
end

function Ui:frame()
    self.drawn = {}
    for _, root in ipairs({ unpack(self.roots) }) do
        draw(nodes[root])
        check.equal(self.clip, nil, "a clip that was left open")
    end
end

function Ui:texts()
    local lines = {}
    for _, op in ipairs(self.drawn) do
        if op.kind == "text" then
            lines[#lines + 1] = op.line
        end
    end
    return lines
end

function Ui:find(line)
    for _, op in ipairs(self.drawn) do
        if op.kind == "text" and op.line:find(line, 1, true) then
            return op
        end
    end
    return nil
end

-- The mouse, as zombie.ui.UIElement hands its events on ------------------------------------------------------------------

local function call(node, name, x, y)
    local handler = node.owner[name]
    if not handler then
        return false
    end
    local left, top = absolute(node)
    local answer = handler(node.owner, x - left, y - top)
    -- Who does not answer has taken it.
    return answer == nil and true or answer
end

-- A button: the child in front takes it, everybody else is told that it was somewhere else.
local function sendButton(node, name, x, y)
    if not node.isVisible then
        return false
    end
    local isTaken = false
    for i = #node.children, 1, -1 do
        local child = node.children[i]
        if not isTaken and isIn(child, x, y) then
            isTaken = sendButton(child, name, x, y)
        else
            call(child, name .. "Outside", x, y)
        end
    end
    if isTaken then
        call(node, name .. "Outside", x, y)
        return true
    end
    return call(node, name, x, y) == true
end

-- A move: the element itself hears of it first, then its children.
local function sendMove(node, x, y, dx, dy)
    if not node.isVisible then
        return
    end
    if node.owner.onMouseMove then
        node.owner:onMouseMove(dx, dy)
    end
    for i = #node.children, 1, -1 do
        local child = node.children[i]
        if isIn(child, x, y) then
            sendMove(child, x, y, dx, dy)
        elseif child.owner.onMouseMoveOutside then
            child.owner:onMouseMoveOutside(dx, dy)
        end
    end
end

local function sendWheel(node, x, y, steps)
    for i = #node.children, 1, -1 do
        local child = node.children[i]
        if child.isVisible and isIn(child, x, y) and sendWheel(child, x, y, steps) then
            return true
        end
    end
    return node.owner.onMouseWheel ~= nil and node.owner:onMouseWheel(steps) == true
end

-- -> whether a window has taken it, otherwise it goes to the world
function Ui:button(name, x, y)
    self.mouse = { x, y }
    for i = #self.roots, 1, -1 do
        local node = nodes[self.roots[i]]
        if isIn(node, x, y) then
            if sendButton(node, name, x, y) then
                return true
            end
        elseif self.captured == node then
            return call(node, name .. "Outside", x, y)
        end
    end
    return false
end

function Ui:move(x, y)
    local dx, dy = x - self.mouse[1], y - self.mouse[2]
    self.mouse = { x, y }
    for i = #self.roots, 1, -1 do
        local node = nodes[self.roots[i]]
        if isIn(node, x, y) or self.captured == node then
            sendMove(node, x, y, dx, dy)
            return
        elseif node.owner.onMouseMoveOutside then
            node.owner:onMouseMoveOutside(dx, dy)
        end
    end
end

function Ui:press(x, y) return self:button("onMouseDown", x, y) end
function Ui:letGo(x, y) return self:button("onMouseUp", x, y) end
function Ui:rightClick(x, y) return self:button("onRightMouseUp", x, y) end

function Ui:click(x, y)
    self:press(x, y)
    return self:letGo(x, y)
end

function Ui:wheel(x, y, steps)
    self.mouse = { x, y }
    for i = #self.roots, 1, -1 do
        local node = nodes[self.roots[i]]
        if isIn(node, x, y) and sendWheel(node, x, y, steps) then
            return true
        end
    end
    return false
end

-- What the game gives to them -----------------------------------------------------------------------------------------

function Ui:font(name)
    return Fonts.load(self.language, self.fontSize)[name]
end

-- As the game does it: a text that the language does not have is shown in English.
local function textsOf(language)
    language = language:sub(1, 2)
    local texts = language == "EN" and {} or textsOf("EN")
    for _, path in ipairs({ "media/lua/shared/Translate/" .. language .. "/IG_UI.json",
        "media/lua/shared/Translate/" .. language .. "/ContextMenu.json" }) do
        for key, text in host.readGameFile(path):gmatch('"([^"]+)": "(.-[^\\])"') do
            texts[key] = text
        end
    end
    local own = "Contents/mods/ExtensiveHealthReworkV2/42/media/lua/shared/Translate/" .. language
    for _, file in ipairs({ "/IG_UI.json", "/ItemName.json" }) do
        for key, text in host.read(own .. file):gmatch('"([^"]+)": "(.-[^\\])"') do
            texts[key] = text
        end
    end
    return texts
end

function Ui:translate(key, ...)
    self.translations = self.translations or {}
    self.translations[self.language] = self.translations[self.language] or textsOf(self.language)
    local text, args = self.translations[self.language][key] or key, { ... }
    for i = 1, #args do
        text = text:gsub("%%" .. i, (tostring(args[i]):gsub("%%", "%%%%")))
    end
    return (text:gsub("%%%%", "%%"))
end

-- Sizes of pictures that matter here; the parts of the body scheme get a place each, one under another.
local function newTexture(path)
    local own = "Contents/mods/ExtensiveHealthReworkV2/42/" .. path
    if path:find("media/ui/EHR2/", 1, true) and not host.exists(own) then
        return nil
    end
    local isBody = path:find("BodyParts", 1, true)
    local texture = nil
    local sizes = { width = isBody and 123 or 64, height = isBody and 302 or 64 }
    texture = Stub.new("zombie.core.textures.Texture", {
        getWidth = function() return isBody and 14 or sizes.width end,
        getHeight = function() return isBody and 14 or sizes.height end,
        getWidthOrig = function() return sizes.width end,
        getHeightOrig = function() return sizes.height end,
        getOffsetX = function() return isBody and 20 or 0 end,
        getOffsetY = function() return isBody and texture.row * 16 or 0 end,
    })
    texture.path, texture.width, texture.height, texture.row = path, sizes.width, sizes.height, 0
    return texture
end

local PARTS = { "left-hand", "right-hand", "lower-left-arm", "lower-right-arm", "upper-left-arm", "upper-right-arm",
    "chest", "abdomen", "head", "neck", "groin", "left-thigh", "right-thigh", "left-calf", "right-calf", "left-foot",
    "right-foot" }

local function rowOf(path)
    for i, part in ipairs(PARTS) do
        if path:sub(-#part - 1) == "_" .. part then
            return i - 1
        end
    end
    return 0
end

local function installJava(env, ui)
    local textures = {}
    env.UIElement = { new = function(owner) return newElement(ui, owner) end }
    env.getTexture = function(path)
        if textures[path] == nil then
            textures[path] = newTexture(path) or false
            if textures[path] then
                textures[path].row = rowOf(path)
            end
        end
        return textures[path] or nil
    end
    local manager = Stub.new("zombie.ui.TextManager", {
        getFontHeight = function(_, font) return ui:font(font.name).height end,
        MeasureStringX = function(_, font, line) return Fonts.width(ui:font(font.name), line) end,
    })
    env.getTextManager = function() return manager end
    local core = Stub.new("zombie.core.Core", {
        getScreenWidth = function() return ui.screen[1] end,
        getScreenHeight = function() return ui.screen[2] end,
        isTutorial = function() return false end,
        getDebug = function() return false end,
    })
    env.getCore = function() return core end
    env.getMouseX, env.getMouseY = function() return ui.mouse[1] end, function() return ui.mouse[2] end
    env.getPlayerScreenLeft, env.getPlayerScreenTop = function() return 0 end, function() return 0 end
    env.getGameSpeed = function() return ui.isPaused and 0 or 1 end
    env.getItemNameFromFullType = function(fullType)
        return ui.isTranslated and ui:translate(fullType) or fullType
    end
    env.Color = { new = function(r, g, b)
        local color = { r, g, b }
        function color:getRedFloat() return self[1] end
        function color:getGreenFloat() return self[2] end
        function color:getBlueFloat() return self[3] end
        function color:interp(to, share, into)
            for i = 1, 3 do
                into[i] = self[i] + (to[i] - self[i]) * share
            end
        end
        return color
    end }
    env.PZMath = { clampFloat = function(value, low, high) return math.max(low, math.min(high, value)) end }
    env.JoypadState = { players = {} }
    env.ISMouseDrag = {}
    env.getISUIStackTrace = function() return "" end
    env.isTable = function(value) return type(value) == "table" and not Stub.classOf(value) end
    -- The file with the places of the windows.
    env.iter = ipairs
    env.GameFile = { LAYOUT = {
        lines = function() return ui.layout end,
        writer = function()
            local text = {}
            return {
                write = function(_, part) text[#text + 1] = part end,
                close = function()
                    ui.layout = {}
                    for line in table.concat(text):gmatch("[^\r\n]+") do
                        ui.layout[#ui.layout + 1] = line
                    end
                end,
            }
        end,
    } }
end

-- The windows of the game that are too large to run here. Only what the panel does with them.
local function installWindows(env, ui)
    local function newClass(name)
        local class = env.ISPanelJoypad:derive(name)
        function class:prerender() end
        function class:render()
            self:setWidthAndParentWidth(3000)
            self:setHeightAndParentHeight(3000)
            self:drawRect(0, 0, self.width, self.height, 1, 1, 1, 1)
        end
        return class
    end
    env.ISCharacterScreen, env.ISCharacterInfo = newClass("ISCharacterScreen"), newClass("ISCharacterInfo")
    env.ISCharacterProtection = newClass("ISCharacterProtection")
    env.ISHealthPanel, env.ISClothingInsPanel = newClass("ISHealthPanel"), newClass("ISClothingInsPanel")
    for name, isByPlayer in pairs({ ISCharacterScreen = false, ISCharacterInfo = false, ISCharacterProtection = false,
        ISHealthPanel = true, ISClothingInsPanel = true }) do
        env[name].new = function(class, a, b, c, d, e)
            local view = isByPlayer and env.ISPanelJoypad.new(class, b, c, d, e) or env.ISPanelJoypad.new(class, a, b, c, d)
            view.playerNum = not isByPlayer and e or a:getPlayerNum()
            if name == "ISHealthPanel" or name == "ISCharacterInfo" then
                class.instance = view
            end
            return view
        end
    end
    function env.ISCharacterScreen:createChildren()
        self.literatureButton = { target = self }
    end
    -- The list of injuries, always longer than any window.
    function env.ISHealthPanel:createChildren()
        self.listbox = env.ISPanel:new(150, 80, 100, 100)
        self.listbox.vscroll = env.ISPanel:new(0, 0, 10, 100)
    end
    local render = env.ISHealthPanel.render
    function env.ISHealthPanel:render()
        render(self)
        self.listbox:setHeight(5000)
        self.listbox.vscroll:setHeight(5000)
    end
    -- Everything has its place, whatever the window is like, and the button for more stands last.
    local draw = env.ISClothingInsPanel.render
    function env.ISClothingInsPanel:render()
        draw(self)
        self:setWidthAndParentWidth(self.width)
        self:setHeightAndParentHeight(env.ISClothingInsPanel.NEEDED)
    end
    env.ISClothingInsPanel.NEEDED = 649
    function env.ISHealthPanel:doBodyPartContextMenu(part, x, y)
        ui.menus[#ui.menus + 1] = { part = part, x = self:getAbsoluteX() + x, y = self:getAbsoluteY() + y,
            patient = self.character }
    end
    function env.ISHealthPanel:dropItemsOnBodyPart(part, items)
        ui.drops[#ui.drops + 1] = { part = part, items = items }
    end
    env.ISCharacterInfoWindow = env.ISPanel:derive("ISCharacterInfoWindow")
    function env.ISCharacterInfoWindow:toggleView(name)
        ui.vanilla[#ui.vanilla + 1] = name
    end
    env.ISEquippedItem = env.ISPanel:derive("ISEquippedItem")
    function env.ISEquippedItem:onOptionMouseDown(button)
        if button.internal == "HEALTH" then
            self.infopanel:toggleView(env.xpSystemText.health)
        end
    end
    env.xpSystemText = { info = "Info", skills = "Skills", health = "Health", protection = "Protection",
        clothingIns = "Temperature" }
    env.ISInventoryPane = env.ISInventoryPane or {}
    env.ISInventoryPane.getActualItems = function(items) return items end
    env.getPlayerInfoPanel = function(num)
        return { charScreen = { onShowLiterature = function() ui.literature = num end } }
    end
end

function Ui.install(env, game)
    local ui = setmetatable({ language = "EN", fontSize = "1x", screen = { 1920, 1080 }, mouse = { -1, -1 }, roots = {},
        drawn = {}, menus = {}, drops = {}, vanilla = {}, layout = {}, clip = nil }, Ui)
    game.ui = ui
    installJava(env, ui)
    -- They are loaded below in the right order.
    env.require = function() end
    for _, file in ipairs(REAL) do
        local path = "media/lua/" .. file .. ".lua"
        local chunk = host.load(host.readGameFile(path), path, env)
        if type(chunk) == "string" then
            error(chunk)
        end
        chunk()
    end
    installWindows(env, ui)
    return ui
end

return Ui
