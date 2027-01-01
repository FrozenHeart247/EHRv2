-- Probe 2: the real mod's state survives the hotbar and Lifestyle overwriting modData, saves at the worst moment, a rejoin, a
-- restart and a crash of the server; and a new character does not inherit it.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local State = require "EhrProbe/State"
local P4 = require "EhrProbe/P4_Pain"

local P2 = {}

local BLOOD = 4321

local function living(player)
    return State.living(player)
end

-- A value that must come back after every save: nothing bleeds, and recovery is far away.
local function mark(player)
    local state = living(player)
    state.blood.ml, state.blood.regenDelay = BLOOD, 100000
    Out.note("NONCE " .. state.nonce)
end

local function attack(player, kind, guard)
    State.guard = guard
    local before = State.landed
    Link.ask(player, "attack", { kind = kind })
    Script.seconds(1)
    local landed, intact = State.landed > before, State.isIntact(player)
    Out.check("p2." .. (guard and "guard " or "control ") .. kind, landed and intact == guard,
        "%s guard: reached modData: %s (%s), our state is back: %s", guard and "with the" or "without the",
        tostring(landed), tostring(State.found), tostring(intact))
    State.guard = true
    Script.seconds(0.5)
end

function P2.multiplayer(player)
    for _, guard in ipairs({ true, false }) do
        for _, kind in ipairs({ "cleared", "hotbar", "lifestyle" }) do
            attack(player, kind, guard)
        end
    end
    living(player).bandages = player:getInventory():getCountType("Base.Bandage")
    mark(player)
    Out.host("save quiet")
    Script.seconds(6)

    -- Control for the reader of the saved file: an unguarded forged state must show up there.
    State.guard = false
    Link.ask(player, "attack", { kind = "hotbar" })
    Script.seconds(1)
    Out.host("save unguarded")
    Script.seconds(6)
    State.guard = true

    for _, kind in ipairs({ "cleared", "forged" }) do
        Link.ask(player, "flood", { kind = kind })
        Script.seconds(1)
        for run = 1, 3 do
            Out.host("save " .. kind .. run)
            Script.seconds(5)
        end
    end
    Link.ask(player, "flood")
    Script.seconds(1)
end

-- Makes sure that the player leaves with a forged copy on disk.
function P2.spoil(player)
    State.guard = false
    Link.ask(player, "attack", { kind = "forged" })
    Script.seconds(1)
end

local function isForged(copy)
    return copy ~= nil and copy.forged == true
end

-- The player came back while the server kept running.
function P2.rejoined(player)
    State.guard = true
    Out.check("p2.rejoin", State.source == "memory" and isForged(State.joined.saved) and not living(player).forged,
        "%s; taken from %s", State.joined.text, State.source)
    Out.info("p2.login_copy", "at login the client received %s", tostring(Link.ask(player, "loginCopy")))
    Out.check("p2.client_copy", Link.ask(player, "ownCopy") == false, "the client has removed its own copy")
    P4.keep(player)
    -- The server shuts down under this.
    Link.ask(player, "flood", { kind = "forged" })
    Script.seconds(1)
end

-- After a normal restart.
function P2.restarted(player)
    local state = living(player)
    Out.note("RESTORED %s", tostring(state.nonce))
    Out.check("p2.restart", State.source == "second copy" and isForged(State.joined.saved) and not state.forged
        and state.blood.ml == BLOOD, "%s; taken from %s, blood %s", State.joined.text, State.source, tostring(state.blood.ml))
    local server = player:getInventory():getCountType("Base.Bandage")
    local client = Link.ask(player, "count", { type = "Base.Bandage" })
    Out.check("p1.after_restart", server == state.bandages and client == server, "saved count %s, server %s, client %s",
        tostring(state.bandages), server, tostring(client))
    P4.released(player, State.joined.backup, state)
end

-- The game saves each player every 180 s. Then the server process is killed: the second copy on disk is old by then.
function P2.crash(player)
    Link.ask(player, "flood", { kind = "forged" })
    Script.seconds(200)
    Out.host("read periodic")
    Script.seconds(3)
    Out.note("CRASHING at %.3f h", player:getHoursSurvived())
    Out.host("kill")
    Script.seconds(60)
end

function P2.crashed(player)
    local joined = State.joined
    Out.note("RESTORED %s", tostring(living(player).nonce))
    Out.check("p2.crash", State.source == "modData" and joined.backup and joined.backup.hours < joined.saved.hours - 0.1
        and living(player).blood.ml == BLOOD, "%s; taken from %s", joined.text, State.source)
end

function P2.death(player)
    living(player).blood.ml = 200
    local function isDead()
        return player:isDead()
    end
    Script.waitFor(isDead, 60)
    Script.seconds(3)
    Out.check("p2.dead", player:isDead() and not living(player) and not State.copy(player),
        "no blood left: dead %s at %.3f h, state %s, second copy %s", tostring(player:isDead()),
        player:getHoursSurvived(), tostring(living(player)), tostring(State.copy(player)))
end

function P2.reborn(player)
    local joined = State.joined
    Out.check("p2.new_character", State.source == "new" and living(player).blood.ml == 5000 and not player:isDead(),
        "%s; state: %s, blood %s", joined.text, State.source, tostring(living(player).blood.ml))
end

function P2.single(player)
    attack(player, "lifestyle", true)
    attack(player, "lifestyle", false)
    mark(player)
    -- The attack goes on while the game saves itself every 10 s and exits.
    Link.ask(player, "flood", { kind = "lifestyle" })
    for run = 1, 4 do
        Script.seconds(6)
        Out.host("read autosave" .. run)
    end
end

-- The same single-player world, loaded from the menu. The copy in modData is the only one there.
function P2.loaded(player)
    local state = living(player)
    Out.note("RESTORED %s", tostring(state.nonce))
    Out.check("p2.load", State.source == "modData" and not state.forged and state.blood.ml == BLOOD
        and State.isIntact(player), "%s; taken from %s, blood %s", State.joined.text, State.source,
        tostring(state.blood.ml))
end

-- The player's row on disk is empty this time: the modData was overwritten at the moment of the 180 s save, and then the
-- server was killed. Only the older second copy is left.
function P2.spoiledCrash(player)
    living(player).blood.ml = BLOOD - 100
    Out.host("save")
    Script.seconds(6)
    Link.ask(player, "flood", { kind = "cleared" })
    State.guard = false
    Script.seconds(200)
    Out.host("read spoiled")
    Script.seconds(3)
    Out.host("kill")
    Script.seconds(60)
end

function P2.spoiledCrashed(player)
    local joined = State.joined
    Out.check("p2.crash_spoiled", State.source == "second copy" and not joined.saved
        and living(player).blood.ml == BLOOD - 100, "%s; taken from %s, blood %s", joined.text, State.source,
        tostring(living(player).blood.ml))
end

return P2
