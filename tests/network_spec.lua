-- Commands, messages and the client's mirror, each alone and then a server and a client together.

local World = require "support/World"
local Game = require "support/Game"

local MODS = { "ExtensiveHealthReworkV2" }
local shared = World.start({ role = "server", mods = MODS })
local Commands = shared:require("EHR2/Core/Commands")
local Schema = shared:require("EHR2/Core/Schema")
local Sync = shared:require("EHR2/Core/Sync")
local Tables = shared:require("EHR2/Core/Tables")

local function newCommands(got)
    local commands = Commands.new()
    commands:register("take", {
        args = { amount = { type = "number", min = 1, max = 10 }, note = { type = "string", max = 5, optional = true } },
        rate = { count = 3, seconds = 10 },
        handler = function(_, args) got[#got + 1] = args end,
    })
    return commands
end

test("a command gets only declared and checked arguments", function()
    local got = {}
    local commands = newCommands(got)
    check.equal(commands:handle("a", {}, "take", { amount = 5, note = "hi", extra = 1 }, 0), true, "a good command")
    check.equal(got[1].amount .. got[1].note, "5hi", "arguments")
    check.equal(got[1].extra, nil, "an undeclared argument")
    local bad = { {}, { amount = 11 }, { amount = 0 / 0 }, { amount = "5" }, { amount = 5, note = "too long" }, "text" }
    for i, args in ipairs(bad) do
        check.equal(commands:handle("bad" .. i, {}, "take", args, 0), false, "bad arguments " .. i)
    end
    check.equal(commands:handle("a", {}, "give", {}, 0), false, "an unknown command")
    check.equal(#got, 1, "handled commands")
end)

test("a command is limited per player", function()
    local got = {}
    local commands = newCommands(got)
    for _ = 1, 8 do
        commands:handle("a", {}, "take", { amount = 1 }, 1)
    end
    check.equal(#got, 3, "commands in the window")
    commands:handle("b", {}, "take", { amount = 1 }, 1)
    commands:handle("a", {}, "take", { amount = 1 }, 12)
    check.equal(#got, 5, "another player and a later command")
    commands:forget("a")
    check.equal(commands.calls.a, nil, "counts of a player who left")
    check.isTrue(commands.calls.b ~= nil, "counts of the other one")
end)

local function newSync()
    local schema = Schema.new(1)
    local function isValid() return true end
    schema:section("blood", { fresh = function() return { ml = 5000 } end, isValid = isValid,
        view = function(blood) return { ml = math.floor(blood.ml) } end })
    schema:section("secret", { fresh = function() return { x = 1 } end, isValid = isValid })
    return Sync.new(schema), schema:fresh({ hours = 0, name = "Anna Reed" })
end

test("the first message is full, later ones carry only changes", function()
    local sync, state = newSync()
    local first = sync:message("a", state)
    check.equal(first.full, true, "full")
    check.equal(first.sections.blood.ml, 5000, "blood")
    check.equal(first.sections.secret, nil, "a section without a view")
    check.equal(sync:message("a", state), nil, "a message without changes")
    state.blood.ml, state.secret.x = 4999.9, 2
    local second = sync:message("a", state)
    check.equal(second.n, 2, "number")
    check.equal(second.full, nil, "full")
    check.equal(second.sections.blood.ml, 4999, "blood")
    state.blood.ml = 4999.5
    check.equal(sync:message("a", state), nil, "a change the view does not show")
end)

-- A server and a client with a wire between them that can lose messages. count: players on the client's screen.
local function connect(count)
    local server, client = Game.new(), Game.new()
    for i = 1, count or 1 do
        server.players[i] = server:newPlayer({ username = "anna", num = i - 1, onlineId = i - 1 })
        client.players[i] = client:newPlayer({ username = "anna", num = i - 1 })
        client.players[i].facts.modData.EHR2 = { stolen = true }
    end
    local pair = {
        server = World.start({ role = "server", mods = MODS, game = server }),
        client = World.start({ role = "client", mods = MODS, game = client }),
    }
    pair.runtime = pair.server:require("EHR2/Server/Runtime")
    pair.mirror = pair.client:require("EHR2/Client/Mirror")
    pair.server:fire("OnServerStarted")
    pair.client:fire("OnGameStart")
    return pair
end

local function run(pair, seconds, isLost)
    for _ = 1, seconds * 10 do
        pair.server.game.milliseconds = pair.server.game.milliseconds + 100
        pair.server:fire("OnTick", 0)
        pair.client:fire("OnTick", 0)
        -- Answers written during the delivery travel with the next tick.
        local toClient, toServer = pair.server.game.sent, pair.client.game.sent
        pair.server.game.sent, pair.client.game.sent = {}, {}
        for _, message in ipairs(toClient) do
            if not isLost then
                pair.client:fire("OnServerCommand", "EHR2", message.command, Tables.copy(message.args))
            end
        end
        for _, message in ipairs(toServer) do
            local sender = pair.server.game.players[message.player.facts.num + 1]
            pair.server:fire("OnClientCommand", "EHR2", message.command, sender, message.args)
        end
    end
end

test("a client gets the state and follows it", function()
    local pair = connect()
    run(pair, 3)
    check.equal(pair.mirror.of(0).blood.ml, 5000, "blood after joining")
    check.equal(pair.client.game.players[1].facts.modData.EHR2, nil, "the client's copy in modData")
    pair.runtime.patient("anna#0#0").state.blood.ml = 4200
    run(pair, 2)
    check.equal(pair.mirror.of(0).blood.ml, 4200, "blood after a change")
end)

test("a lost message is noticed and repaired", function()
    local pair = connect()
    run(pair, 3)
    local blood = pair.runtime.patient("anna#0#0").state.blood
    blood.ml = 4000
    run(pair, 2, true)
    check.equal(pair.mirror.of(0).blood.ml, 5000, "blood while messages are lost")
    blood.ml = 3900
    run(pair, 3)
    check.equal(pair.mirror.of(0).blood.ml, 3900, "blood afterwards")
end)

test("a gap is noticed even when the lost section does not change again", function()
    local sync, state = newSync()
    sync.schema:section("illness", { fresh = function() return { n = 0 } end, isValid = function() return true end,
        view = function(illness) return { n = illness.n } end })
    state.illness = { n = 0 }
    local mirror = World.start({ role = "client", mods = MODS }):require("EHR2/Client/Mirror")
    local function receive(message)
        message.player = 0
        return mirror.receive(Tables.copy(message))
    end
    check.equal(receive(sync:message("a", state)), true, "the full message")
    state.blood.ml = 4000
    sync:message("a", state)
    state.illness.n = 1
    check.equal(receive(sync:message("a", state)), false, "the message after the lost one")
    check.equal(receive(sync:message("a", state, true)), true, "a full message")
    check.equal(mirror.of(0).blood.ml, 4000, "blood")
    check.equal(mirror.of(0).illness.n, 1, "illness")
end)

test("two players on one screen each see their own blood", function()
    local pair = connect(2)
    run(pair, 3)
    pair.runtime.patient("anna#0#0").state.blood.ml = 4200
    pair.runtime.patient("anna#0#1").state.blood.ml = 3100
    run(pair, 2)
    check.equal(pair.mirror.of(0).blood.ml, 4200, "blood of the first")
    check.equal(pair.mirror.of(1).blood.ml, 3100, "blood of the second")
    for i, player in ipairs(pair.client.game.players) do
        check.equal(player.facts.modData.EHR2, nil, "the client's copy of player " .. i)
    end
end)

test("the second player on a screen asks again too", function()
    local pair = connect(2)
    run(pair, 4, true)
    run(pair, 8)
    check.equal(pair.mirror.of(1).blood.ml, 5000, "blood of the second after the wire is back")
end)

test("the client drops its copy in modData whenever it appears", function()
    local pair = connect()
    local facts = pair.client.game.players[1].facts
    -- The server's first message arrives before the client has done anything.
    for _ = 1, 20 do
        pair.server.game.milliseconds = pair.server.game.milliseconds + 100
        pair.server:fire("OnTick", 0)
    end
    for _, message in ipairs(pair.server.game.sent) do
        pair.client:fire("OnServerCommand", "EHR2", message.command, Tables.copy(message.args))
    end
    pair.server.game.sent = {}
    check.isTrue(pair.mirror.of(0) ~= nil, "a mirror")
    run(pair, 2)
    check.equal(facts.modData.EHR2, nil, "the copy from the login")
    facts.modData.EHR2 = { old = true }
    run(pair, 2)
    check.equal(facts.modData.EHR2, nil, "a copy that came later")
end)

test("the copy from the login is gone before the first frame, in multiplayer only", function()
    for _, role in ipairs({ "client", "single" }) do
        local game = Game.new()
        game.players = { game:newPlayer({ username = "anna", hours = 5, modData = { EHR2 = { old = true } } }) }
        local world = World.start({ role = role, mods = { "ExtensiveHealthReworkV2" }, game = game })
        world:fire("OnGameStart")
        check.equal(game.players[1].facts.modData.EHR2 == nil, role == "client", "dropped, " .. role)
    end
end)

test("changes are sent at most once a second", function()
    local pair = connect()
    run(pair, 3)
    local blood, sent = pair.runtime.patient("anna#0#0").state.blood, 0
    for i = 1, 50 do
        blood.ml = 4900 - i * 20
        pair.server.game.milliseconds = pair.server.game.milliseconds + 100
        pair.server:fire("OnTick", 0)
        sent = sent + #pair.server.game.sent
        pair.server.game.sent = {}
    end
    check.isTrue(sent >= 3 and sent <= 5, "messages in 5 seconds: " .. sent)
end)

test("a player who comes back with a new object gets a full message", function()
    local pair = connect()
    run(pair, 3)
    local facts = pair.server.game.players[1].facts
    pair.server.game.players[1] = pair.server.game:newPlayer({ username = "anna", hours = facts.hours })
    pair.server.game.sent = {}
    local isFull = false
    for _ = 1, 20 do
        pair.server.game.milliseconds = pair.server.game.milliseconds + 100
        pair.server:fire("OnTick", 0)
    end
    for _, message in ipairs(pair.server.game.sent) do
        isFull = isFull or message.args.full == true
    end
    check.isTrue(isFull, "a full message")
end)

test("a player who left is forgotten by everybody", function()
    local pair = connect()
    run(pair, 2)
    local runtime, left = pair.server:require("EHR2/Server/Runtime"), {}
    pair.server:fire("OnClientCommand", "EHR2", "state.full", pair.server.game.players[1], {})
    check.isTrue(runtime.commands.calls["anna#0#0"] ~= nil, "counted requests")
    runtime.onLeave(function(patient) left[#left + 1] = patient.key end)
    pair.server.game.players = {}
    run(pair, 2)
    check.equal(table.concat(left, " "), "anna#0#0", "who left")
    check.equal(runtime.commands.calls["anna#0#0"], nil, "counted requests afterwards")
end)

test("a client that heard nothing keeps asking", function()
    local pair = connect()
    run(pair, 4, true)
    check.equal(pair.mirror.of(0), nil, "a state")
    run(pair, 7)
    check.equal(pair.mirror.of(0).blood.ml, 5000, "blood after the wire is back")
end)

test("strangers and broken commands do no harm", function()
    local pair = connect()
    run(pair, 2)
    local stranger = pair.server.game:newPlayer({ username = "mallory" })
    pair.server:fire("OnClientCommand", "EHR2", "state.full", stranger, {})
    pair.server:fire("OnClientCommand", "EHR2", "nonsense", pair.server.game.players[1], nil)
    check.equal(#pair.server.game.sent, 0, "answers")
    check.contains(pair.server:logText(), "nonsense refused")
end)

test("refused commands cannot fill or fake the server's log", function()
    local pair = connect()
    run(pair, 2)
    local before = #pair.server.log
    for i = 1, 500 do
        local name = "line\n[EHR2][Server] ERROR: forged " .. i .. string.rep("x", 1000)
        pair.server:fire("OnClientCommand", "EHR2", name, pair.server.game.players[1], {})
        pair.server:fire("OnClientCommand", "EHR2", "state.full", pair.server.game.players[1], {})
    end
    check.isTrue(#pair.server.log - before <= 2, "new lines: " .. #pair.server.log - before)
    for i = before + 1, #pair.server.log do
        check.isTrue(not pair.server.log[i]:find("\n", 1, true) and #pair.server.log[i] < 200, pair.server.log[i])
    end
end)

test("nobody can ask in the name of another player's old object", function()
    local pair = connect()
    run(pair, 2)
    local double = pair.server.game:newPlayer({ username = "anna" })
    pair.server:fire("OnClientCommand", "EHR2", "state.full", double, {})
    check.equal(#pair.server.game.sent, 0, "answers")
end)

test("a server wakes its player through the client, and only the one who bleeds", function()
    local pair = connect(2)
    run(pair, 1)
    for _, game in ipairs({ pair.server.game, pair.client.game }) do
        for _, player in ipairs(game.players) do
            player.facts.isAsleep = true
        end
    end
    pair.server.game.players[2].facts.parts.Head = { bleeding = 7, wound = "deep" }
    for _ = 1, 15 do
        pair.server.game.minute = pair.server.game.minute + 1
        run(pair, 1)
    end
    check.equal(pair.client.game.players[1].facts.wakings, nil, "wakings of the healthy one")
    check.equal(pair.client.game.players[2].facts.wakings, 1, "wakings of the wounded one")
    check.equal(pair.server.game.players[2].facts.wakings, nil, "the game cannot do it on the server")
end)

test("the client ignores what it does not know", function()
    local pair = connect()
    run(pair, 2)
    pair.client:fire("OnServerCommand", "EHR2", "dance", {})
    pair.client:fire("OnServerCommand", "EHR2", "wake", { player = 3 })
    check.equal(pair.client.game.players[1].facts.wakings, nil, "wakings")
end)

test("single player shows the state without a network", function()
    local game = Game.new()
    game.players = { game:newPlayer({ username = "anna" }) }
    local world = World.start({ role = "single", mods = MODS, game = game })
    world:fire("OnGameStart")
    for _ = 1, 30 do
        game.milliseconds = game.milliseconds + 100
        world:fire("OnTick", 0)
    end
    check.isTrue(world:require("EHR2/Client/Mirror").of(0) ~= nil, "a mirror")
    check.isTrue(game.players[1].facts.modData.EHR2 ~= nil, "the state stays in modData")
    check.equal(#game.sent, 0, "messages over the network")
end)
