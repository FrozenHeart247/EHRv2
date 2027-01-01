-- Probe 1: complete() of our own timed action runs on the server and uses up the item exactly once.

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"

local TYPE = "Base.Bandage"

local function give(player, count)
    local inventory = player:getInventory()
    for _ = 1, count do
        local item = inventory:AddItem(TYPE)
        if isServer() then
            sendAddItemToContainer(inventory, item)
        end
    end
end

-- Counts on both sides. They must agree, or a client that only looks right would pass.
local function counts(player)
    Script.seconds(1.5)
    return player:getInventory():getCountType(TYPE), Link.ask(player, "count", { type = TYPE })
end

local function here(token, what)
    local trace = EhrProbeTakeAction.trace[token]
    return trace and trace[what] or 0
end

local function describe(trace)
    local parts = {}
    for what, count in pairs(trace or {}) do
        parts[#parts + 1] = what .. "=" .. tostring(count)
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

local function probe(player)
    local multiplayer = isServer()
    local base = counts(player)
    give(player, 5)
    local server, client = counts(player)
    if not Out.check("p1.items", server == base + 5 and client == server, "server %s, client %s", server, client) then
        return
    end

    Link.ask(player, "take", { type = TYPE, token = "T1" })
    Script.seconds(4)
    local after, afterClient = counts(player)
    local there = Link.ask(player, "trace", { token = "T1" })
    Out.check("p1.once", here("T1", "complete") == 1 and after == server - 1 and afterClient == after,
        "complete here %s, server %s -> %s, client %s; server side: %s; client side: %s", here("T1", "complete"),
        server, after, afterClient, describe(EhrProbeTakeAction.trace.T1), describe(there))
    if multiplayer then
        Out.check("p1.server_only", (there.complete or 0) == 0 and there.perform == 1, "client: %s", describe(there))
    end

    Link.ask(player, "take", { type = TYPE, token = "T2" })
    Script.seconds(1)
    Link.ask(player, "cancel")
    Script.seconds(3)
    local cancelled = counts(player)
    local began = here("T2", multiplayer and "serverStart" or "start") == 1
    Out.check("p1.cancel", began and here("T2", "complete") == 0 and cancelled == after, "server side: %s, count %s -> %s",
        describe(EhrProbeTakeAction.trace.T2), after, cancelled)

    Link.ask(player, "takeTwice", { type = TYPE, token = "T3" })
    Script.seconds(7)
    local twice, twiceClient = counts(player)
    Out.check("p1.same_item_twice", here("T3a", "complete") + here("T3b", "complete") == 1 and twice == cancelled - 1
        and twiceClient == twice, "first: %s; second: %s; count %s -> %s, client %s",
        describe(EhrProbeTakeAction.trace.T3a), describe(EhrProbeTakeAction.trace.T3b), cancelled, twice, twiceClient)
end

return probe
