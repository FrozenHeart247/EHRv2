-- The health state: its shape, the guard, and which copy a character gets when it appears.

local World = require "support/World"

local world = World.start({ role = "server", mods = { "ExtensiveHealthReworkV2" } })
local Log = world:require("EHR2/Core/Log")
local Schema = world:require("EHR2/Core/Schema")
local Store = world:require("EHR2/Core/Store")

local ANNA, BEN = "Anna Reed", "Ben Stone"

local function newSchema(version, migrations)
    local schema = Schema.new(version or 1, migrations)
    schema:section("blood", {
        fresh = function() return { ml = 5000 } end,
        isValid = function(blood) return type(blood.ml) == "number" and blood.ml >= 0 end,
    })
    return schema
end

local function newStore(schema)
    return Store.new(schema or newSchema(), Log.new("EHR2", "Store"))
end

local function character(hours, name)
    return { hours = hours, name = name or ANNA }
end

-- A saved state of Anna; ml tells the copies apart.
local function saved(hours, ml, name)
    return { v = 1, hours = hours, name = name or ANNA, blood = { ml = ml } }
end

test("a new character starts clean and is stored in every place", function()
    local store, modData, copies = newStore(), {}, {}
    local state, from = store:join("anna", character(0), modData, copies)
    check.equal(from, Store.NEW, "source")
    check.equal(state.blood.ml, 5000, "blood")
    check.isTrue(modData.EHR2 == state and copies.anna == state and store:get("anna") == state, "one table everywhere")
end)

test("a new character never gets the state of a dead one", function()
    local store = newStore()
    local copies = { anna = saved(0.05, 900) }
    local _, from = store:join("anna", character(0.05), { EHR2 = saved(0.05, 800) }, copies)
    check.equal(from, Store.NEW, "source with matching hours")
    -- The server crashed, the copy on disk is the dead Ben's, and the new character is no longer that new.
    local state
    state, from = newStore():join("anna", character(3), {}, { anna = saved(3, 900, BEN) })
    check.equal(from, Store.NEW, "source with another name")
    check.equal(state.blood.ml, 5000, "blood")
end)

test("the guard puts the living state back", function()
    local store, modData = newStore(), {}
    local state = store:join("anna", character(0), modData, {})
    check.equal(store:guard("anna", modData), false, "nothing to do")
    for _, attack in ipairs({ saved(0, 1), false }) do
        modData.EHR2 = attack or nil
        check.equal(store:guard("anna", modData), true, "put back")
        check.isTrue(modData.EHR2 == state, "the living table")
    end
end)

test("a player who returns gets the state from memory", function()
    local store = newStore()
    local state = store:join("anna", character(0), {}, {})
    state.blood.ml = 4000
    store:stamp("anna", character(2.95))
    local again, from = store:join("anna", character(2.96), { EHR2 = saved(2.96, 1) }, {})
    check.equal(from, Store.MEMORY, "source")
    check.isTrue(again == state, "the same table")
end)

test("after a restart the second copy wins over modData", function()
    local state, from = newStore():join("anna", character(3), { EHR2 = saved(3, 1) }, { anna = saved(2.98, 4000) })
    check.equal(from, Store.COPY, "source")
    check.equal(state.blood.ml, 4000, "blood")
end)

test("after a crash a fresh modData wins over an old second copy", function()
    local state, from = newStore():join("anna", character(3.76), { EHR2 = saved(3.75, 3500) },
        { anna = saved(2.97, 4000) })
    check.equal(from, Store.SAVED, "source")
    check.equal(state.blood.ml, 3500, "blood")
end)

test("without a matching copy the latest earlier one is used, and the log says so", function()
    local state, from = newStore():join("anna", character(9), { EHR2 = saved(5, 3500) }, { anna = saved(4, 4000) })
    check.equal(from, Store.SAVED, "source")
    check.equal(state.blood.ml, 3500, "blood")
    check.contains(world:logText(), "no state for 9.00 hours lived")
    -- Hours from the future cannot be this character's.
    state, from = newStore():join("anna", character(9), { EHR2 = saved(50, 1) }, { anna = saved(4, 4000) })
    check.equal(from, Store.COPY, "source with a forged modData")
    check.equal(state.blood.ml, 4000, "blood with a forged modData")
end)

test("single player needs no second copy", function()
    local state, from = newStore():join("anna", character(6), { EHR2 = saved(6, 3000) }, nil)
    check.equal(from, Store.SAVED, "source")
    check.equal(state.blood.ml, 3000, "blood")
end)

test("the mod added to an old save starts clean", function()
    local state, from = newStore():join("anna", character(700), {}, {})
    check.equal(from, Store.NEW, "source")
    check.equal(state.hours, 700, "hours")
end)

test("death removes the state and its second copy", function()
    local store, modData, copies = newStore(), {}, {}
    store:join("anna", character(0), modData, copies)
    store:forget("anna", copies)
    check.equal(copies.anna, nil, "second copy")
    check.equal(store:get("anna"), nil, "living state")
    check.equal(store:guard("anna", modData), false, "the guard leaves the dead alone")
end)

test("data of a newer version stays untouched", function()
    local newer = { v = 7, hours = 3, name = ANNA, future = "x" }
    local store, modData, copies = newStore(), { EHR2 = newer }, { anna = newer }
    local state, from = store:join("anna", character(3), modData, copies)
    check.equal(state, nil, "state")
    check.equal(from, Schema.NEWER, "reason")
    check.equal(store:guard("anna", modData), false, "the guard")
    check.isTrue(modData.EHR2 == newer and copies.anna == newer and newer.blood == nil, "nothing was written")
end)

test("old data is migrated step by step, damaged parts start clean", function()
    local schema = newSchema(3, {
        [1] = function(state) state.blood.ml = state.blood.ml + 1 end,
        [2] = function(state) state.blood.ml = state.blood.ml * 2 end,
    })
    local state = newStore(schema):join("anna", character(3), { EHR2 = saved(3, 100) }, {})
    check.equal(state.blood.ml, 202, "blood after both steps")
    check.equal(state.v, 3, "version")
    for _, damaged in ipairs({ { ml = -5 }, { ml = "much" }, 12 }) do
        local broken = saved(3, 0)
        broken.blood = damaged
        check.equal(newStore():join("anna", character(3), { EHR2 = broken }, {}).blood.ml, 5000, "damaged blood")
    end
end)

test("data that cannot be migrated is replaced by a clean state", function()
    local schema = newSchema(3, { [1] = function() end })
    check.equal(schema:load({ v = 1, hours = 5, name = "Anna Reed", blood = { ml = 4000 } }), false, "loaded")
end)

test("rubbish in modData does not stop a player from joining", function()
    for _, rubbish in ipairs({ "text", 5, true, {}, { hours = 3, name = ANNA }, { v = "1", hours = 3, name = ANNA } }) do
        local state = newStore():join("anna", character(3), { EHR2 = rubbish }, {})
        check.equal(state.blood.ml, 5000, "blood")
    end
end)
