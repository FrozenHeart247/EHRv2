-- Writing into the game's own fields: our share of pain and stiffness can always be taken back.

local World = require "support/World"
local Game = require "support/Game"

local shared = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local Ledger = shared:require("EHR2/Core/Ledger")
local BodyPlan = shared:require("EHR2/Core/BodyPlan")
local StatPlan = shared:require("EHR2/Core/StatPlan")

-- A field of the game that fades, next to a twin we never touch. `change(value)` is an injury or a healing.
local function newField(start, limit)
    local field = { value = start, twin = start, ledger = Ledger.new(start, 0, limit) }
    function field.fade(amount)
        field.value, field.twin = math.max(0, field.value - amount), math.max(0, field.twin - amount)
    end
    function field.change(change)
        field.value, field.twin = change(field.value), change(field.twin)
    end
    function field.settle(want)
        field.value = field.ledger:settle(field.value, want)
        field.ledger:wrote(field.value)
    end
    return field
end

local function isNear(actual, expected, what)
    check.isTrue(math.abs(actual - expected) < 0.001, what .. ": " .. actual .. " instead of " .. expected)
end

test("our share stays on top of the game's pain and comes off without a trace", function()
    local field = newField(20)
    for i = 1, 40 do
        field.fade(0.12)
        if i == 20 then
            field.change(function(value) return value + 15 end)
        end
        field.settle(30)
        isNear(field.value - field.twin, 30, "our share")
    end
    field.fade(0.12)
    field.settle(0)
    isNear(field.value, field.twin, "after removal")
end)

test("stiffness stops below the game's limit", function()
    local field = newField(80, 90)
    field.settle(30)
    isNear(field.value, 90, "with our share")
    field.fade(5)
    field.settle(30)
    isNear(field.value, 90, "after fading")
    field.settle(0)
    isNear(field.value, field.twin, "after removal")
end)

test("a fall that sets stiffness to 100 is the game's own", function()
    local field = newField(10, 90)
    field.settle(30)
    field.change(function() return 100 end)
    field.settle(30)
    isNear(field.value, 100, "right after the fall")
    field.fade(20)
    field.settle(0)
    isNear(field.value, field.twin, "after removal")
end)

test("the strongest wish counts, damage adds up, the first cause kills", function()
    local plan = BodyPlan.new()
    plan:pain("Head", 10)
    plan:pain("Head", 30)
    plan:pain("Head", 20)
    plan:damage(1)
    plan:damage(2)
    plan:kill("blood")
    plan:kill("sepsis")
    check.equal(plan.shares.pain.Head, 30, "pain")
    check.equal(plan.lost, 3, "damage")
    check.equal(plan.killedBy, "blood", "cause")
    plan:clear()
    check.equal(plan.shares.pain.Head, nil, "pain in the next step")
    check.equal(plan.killedBy, nil, "cause in the next step")
    local stats = StatPlan.new()
    stats:atMost("ENDURANCE", 0.7)
    stats:atMost("ENDURANCE", 0.2)
    stats:atMost("ENDURANCE", 0.45)
    check.equal(stats.ceilings.ENDURANCE, 0.2, "ceiling")
end)

-- A server with one player and a module that wants pain in the head while `wish.amount` is above 0.
local function start(facts, wish, copies)
    local game = Game.new()
    game.players = { game:newPlayer(facts) }
    game.globalModData = copies or game.globalModData
    local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" }, game = game })
    world:require("EHR2/Server/Runtime").onStep("test", function(patient)
        if wish.amount > 0 then
            patient.body[wish.kind or "pain"](patient.body, "Head", wish.amount)
        end
        patient.body:damage(wish.damage or 0)
    end)
    world:fire("OnServerStarted")
    return world, game
end

test("a module's wish reaches the body and ends with the wish", function()
    local facts, wish = { username = "anna", parts = { Head = { pain = 12 } } }, { amount = 30, damage = 2 }
    local world, game = start(facts, wish)
    game:play(world, 10)
    isNear(facts.parts.Head.pain, 42, "pain")
    isNear(facts.modData.EHR2.applied.pain.Head, 30, "our share in the state")
    check.equal(facts.lost, 4, "damage of two steps")
    wish.amount, wish.damage = 0, 0
    game:play(world, 10)
    isNear(facts.parts.Head.pain, 12, "pain afterwards")
    check.equal(facts.modData.EHR2.applied.pain.Head, nil, "our share afterwards")
end)

test("our share is recognised after a restart", function()
    local facts, wish = { username = "anna", hours = 5, parts = { Head = { pain = 12 } } }, { amount = 30 }
    local world, game = start(facts, wish)
    game:play(world, 10)
    -- The game saves the pain with our share in it.
    world, game = start({ username = "anna", hours = facts.hours, modData = facts.modData,
        parts = { Head = { pain = facts.parts.Head.pain } } }, { amount = 0 }, game.globalModData)
    game:play(world, 10)
    isNear(game.players[1].facts.parts.Head.pain, 12, "pain after the restart")
end)

test("muscle strain has its own field and stops below the game's limit", function()
    local facts = { username = "anna", parts = { Head = { pain = 12, stiffness = 70 } } }
    local wish = { amount = 30, kind = "stiffness" }
    local world, game = start(facts, wish)
    game:play(world, 10)
    isNear(facts.parts.Head.stiffness, 90, "stiffness")
    isNear(facts.parts.Head.pain, 12, "pain")
    wish.amount = 0
    game:play(world, 10)
    isNear(facts.parts.Head.stiffness, 70, "stiffness afterwards")
end)

test("broken saved shares are forgotten", function()
    local facts = { username = "anna", hours = 5, parts = { Head = { pain = 12 } } }
    local world, game = start(facts, { amount = 30 })
    game:play(world, 10)
    for _, broken in ipairs({ { pain = { Head = -5 } }, { pain = { Head = "30" }, stiffness = {} },
        { pain = {}, stiffness = { Head = 0 / 0 } }, { pain = { Head = 30 } },
        { pain = { Head = math.huge }, stiffness = {} }, { pain = { MAX = 5 }, stiffness = {} } }) do
        facts.modData.EHR2.applied = broken
        local again = { username = "anna", hours = facts.hours, modData = facts.modData, parts = { Head = { pain = 42 } } }
        world, game = start(again, { amount = 0 })
        game:play(world, 10)
        check.equal(again.modData.EHR2.applied.pain.Head, nil, "the share")
        check.equal(again.modData.EHR2.applied.pain.MAX, nil, "the share of a part that does not exist")
        isNear(again.parts.Head.pain, 42, "pain")
    end
end)
