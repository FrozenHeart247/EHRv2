-- A client whose player has a health panel to look at, with states that the real rules have made.
--
--   local scene = Scenes.start("ill", { language = "RU", fontSize = "2x", screen = { 1280, 720 } })
--   scene.world, scene.game, scene.ui, scene.facts
--   scene.panel(isWide)                 the open window
--   scene.receive(known)                a new state from the server
--   scene:wait(seconds)                 frames of real time
--   Scenes.NAMES                        "well", "ill" and "worst"

local Clinic = require "support/Clinic"
local Patient = require "support/Patient"
local World = require "support/World"

local Scenes = { NAMES = { "well", "ill", "worst" } }

local server = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local patients = Patient.within(server)
local Engine = server:require("EHR2/Domain/Conditions/Engine")
Scenes.patients = patients

local ITEM = "ExtensiveHealth."

local function examine(p, id, exam)
    p.state.conditions[id].exam = exam
end

local function catch(p, id, at, exam)
    Engine.catch(p, id).at = at
    examine(p, id, exam)
end

local STATES = {}

function STATES.well()
    local p = patients.new({ watch = { charge = 1 } })
    patients.step(p, 1)
    return p, {}
end

function STATES.ill()
    local p = patients.new({ watch = { charge = 0.12 }, hunger = 0.5, fatigue = 0.6, health = 74,
        bleeding = { { part = "ForeArm_L", kind = "cut", strength = 4 } } })
    p.state.blood.ml, p.state.immunity.score, p.state.knowledge.pneumonia = 3900, 61, true
    catch(p, "pneumonia", 0.45, { diagnosis = "pneumonia", certainty = "likely", level = 1, stagesLeft = 1, known = 1 })
    patients.take(p, ITEM .. "PrescriptionAntibiotics", 2, 480)
    patients.take(p, ITEM .. "CoughSyrup", 2, 30)
    p.state.conditions.pneumonia.at = 0.45
    patients.step(p, 1)
    return p, { ForeArm_L = { wound = "cut", bleeding = 4, pain = 30 }, Hand_R = { wound = "scratch", bandaged = true },
        LowerLeg_R = { stiffness = 30 } }
end

function STATES.worst()
    local p = patients.new({ hunger = 1, thirst = 1, fatigue = 1, stress = 1, pain = 90, health = 23, isSickly = true,
        bleeding = { { part = "Head", kind = "deep", strength = 5 }, { part = "Torso_Upper", kind = "deep", strength = 5 } } },
        { HealingRequiresNoPain = true })
    p.state.blood.ml, p.state.immunity.score = 2100, 9
    for _, item in ipairs({ "PrescriptionAntibiotics", "ColdFluTablets", "CoughSyrup", "CommonColdTea", "PlantBasedAntibiotics" }) do
        patients.take(p, ITEM .. item, 4, 5)
    end
    patients.step(p, 1)
    catch(p, "pneumonia", 0.9)
    -- The rules never let anybody have both, a later disease may come together with another one.
    p.state.conditions.common_cold = { at = 0.6, hours = 40, n = 7 }
    examine(p, "common_cold", { diagnosis = "common_cold", certainty = "unsure", level = 1, stagesLeft = 1, known = 1 })
    local parts = {}
    for _, name in ipairs(server:require("EHR2/Domain/BodyParts")) do
        parts[name] = { wound = "cut deep glass bite", cutTime = 18, bleeding = 5, pain = 80, stiffness = 60, fracture = 60,
            infection = 5 }
    end
    return p, parts
end

-- What a server would send, and the injuries that only the game knows.
function Scenes.state(name)
    local p, parts = STATES[name]()
    return patients.view(p), parts, p
end

local function pass(scene, seconds)
    for _ = 1, math.floor(seconds * 10 + 0.5) do
        scene.game.milliseconds = scene.game.milliseconds + 100
        scene.ui:frame()
    end
end

function Scenes.start(name, options)
    options = options or {}
    local known, parts, p = Scenes.state(name)
    local game = Clinic.newGame({ username = "anna", parts = parts, health = p.seen.health, firstAid = options.firstAid or 7 })
    local world = Clinic.start(options.role or "client", game)
    local ui, number = game.ui, 0
    ui.language, ui.fontSize = options.language or "EN", options.fontSize or "1x"
    ui.screen, ui.isTranslated = options.screen or { 1920, 1080 }, options.isTranslated ~= false
    local scene = { world = world, game = game, ui = ui, facts = game.players[1].facts, patient = p, wait = pass }

    function scene.receive(sections)
        number = number + 1
        world:require("EHR2/Client/Mirror").receive({ player = 0, full = true, n = number, sections = sections })
    end

    function scene.panel(isWide)
        local window = world:require("EHR2/Client/Panel/Window").create(0)
        window:open(isWide)
        ui:frame()
        return window
    end

    if not options.isEarly then
        scene.receive(known)
    end
    return scene
end

return Scenes
