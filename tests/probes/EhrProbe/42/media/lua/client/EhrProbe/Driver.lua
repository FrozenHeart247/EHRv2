-- Plays the part of the person at the keyboard: from the main menu into a new single-player world or onto the test
-- server, past "click to continue", and out again. Does nothing without mod_storage/ehrprobe/run.txt.

local Out = require "EhrProbe/Out"
local Link = require "EhrProbe/Link"

local config = Out.config()
local armedAt, loadedAt = nil, nil
local hasStarted, hasEntered, hasEnded = false, false, false

local function finish(status)
    if hasEnded then
        return
    end
    hasEnded = true
    Out.note("END " .. status)
    getCore():quitToDesktop()
end

function Link.handlers.finish(_, answer)
    answer("leaving")
    finish("DONE")
end

-- The same calls as the game's own DebugScenarios:launchScenario.
local function startSinglePlayer()
    ActiveMods.getById("currentGame"):copyFrom(ActiveMods.getById("default"))
    getSandboxOptions():resetToDefault()
    getSandboxOptions():toLua()
    SandboxVars.Zombies = 6
    SandboxVars.DayLength = tonumber(config.daylength)
    SandboxVars.StartTime = 2
    SandboxVars.ExtensiveHealthRework.MedicalWatchLootMultiplier = tonumber(config.watches)
    selectedDebugScenario = { name = "EhrProbe", startLoc = { x = tonumber(config.x), y = tonumber(config.y), z = 0 } }
    getWorld():setGameMode(GameMode.SANDBOX)
    getWorld():setMap("Muldraugh, KY")
    createWorld("ehrprobe")
    GameWindow.doRenderEvent(false)
    forceChangeState(LoadingQueueState.new())
end

-- A new character without the creation screens.
local function createCharacter()
    MapSpawnSelect.instance:setVisible(false)
    MapSpawnSelect.instance:useDefaultSpawnRegion()
    MainScreen.instance.charCreationProfession:setVisible(false)
    MainScreen.instance.charCreationMain:onOptionMouseDown({ internal = "NEXT" }, 0, 0)
end

-- The button "Load" of the menu, for the world of the run before.
local function loadSinglePlayer()
    MainScreen.continueLatestSave("Sandbox", "ehrprobe")
    local hasCharacter = checkSavePlayerExists()
    Out.note("LOAD hasCharacter=%s", tostring(hasCharacter))
    if not hasCharacter then
        createCharacter()
    end
end

local function joinServer()
    ConnectToServer.instance:connect(MainScreen.instance.bottomPanel, "", config.user, config.password, "127.0.0.1", "",
        config.port, "", false, true, 1)
end

-- Joining a server resets Lua and brings this event again, then as a client.
local function onMainMenuEnter()
    if not isClient() and not armedAt then
        armedAt = getTimestampMs()
        Out.note("MENU steam=%s debug=%s", tostring(getSteamModeActive()), tostring(getDebug()))
    end
end

local function onMenuTick()
    if armedAt and not hasStarted and not isClient() and getTimestampMs() - armedAt > 2000 then
        hasStarted = true
        Out.note("START " .. config.mode)
        if config.mode == "single" then
            startSinglePlayer()
        elseif config.mode == "load" then
            loadSinglePlayer()
        else
            joinServer()
        end
    end
end

local function onConnected()
    Out.note("CONNECTED hasCharacter=%s", tostring(checkSavePlayerExists()))
    if not checkSavePlayerExists() and isPlayerProfileReceived() then
        createCharacter()
    end
end

local function onConnectFailed(message, detail)
    finish("CONNECT_FAILED " .. tostring(message) .. " " .. tostring(detail))
end

local function onGameTimeLoaded()
    loadedAt = getTimestampMs()
    GameWindow.doRenderEvent(true)
end

-- Replaces the click at the end of loading.
local function onRenderTick()
    if loadedAt and not hasEntered and getTimestampMs() - loadedAt > (isClient() and 6000 or 3000) then
        hasEntered = true
        GameWindow.doRenderEvent(false)
        Out.note("ENTER")
        forceChangeState(GameLoadingState.new():redirectState())
    end
end

local function onGameStart()
    local player = getPlayer()
    Out.note("INGAME x=%d y=%d", math.floor(player:getX()), math.floor(player:getY()))
end

if config.mode then
    Events.OnMainMenuEnter.Add(onMainMenuEnter)
    Events.OnFETick.Add(onMenuTick)
    Events.OnConnected.Add(onConnected)
    Events.OnConnectFailed.Add(onConnectFailed)
    Events.OnGameTimeLoaded.Add(onGameTimeLoaded)
    Events.OnRenderTick.Add(onRenderTick)
    Events.OnGameStart.Add(onGameStart)
end
