-- The shape of a player's health state. Modules declare their sections; the state is a plain table of numbers, strings,
-- booleans and tables, because the game saves it in modData.
--
--   local schema = Schema.new(1, { [1] = function(state) ... end })     current version; steps n -> n + 1
--   schema:section("blood", {
--       fresh = function() return { ml = 5000 } end,       for a new character
--       isValid = function(blood) return ... end,          a saved section that fails this is replaced by a fresh one
--       view = function(blood, state) return { ... } end,  what the player's client gets, see Core/Sync; optional
--   })
--   schema:fresh(character)      a clean state; character = { hours, name }
--   schema:load(state)           repairs a saved state in place -> true, list of repairs, or false, reason

local Schema = {}
Schema.__index = Schema

Schema.NEWER = "newer"
Schema.BROKEN = "broken"

function Schema.new(version, migrations)
    return setmetatable({ version = version, migrations = migrations or {}, sections = {}, names = {} }, Schema)
end

function Schema:section(name, spec)
    if self.sections[name] then
        error("state section " .. tostring(name) .. " is declared twice")
    end
    if type(name) ~= "string" or type(spec.fresh) ~= "function" or type(spec.isValid) ~= "function" then
        error("a state section needs a name, fresh and isValid")
    end
    self.sections[name] = spec
    self.names[#self.names + 1] = name
end

function Schema:fresh(character)
    local state = { v = self.version, hours = character.hours, name = character.name }
    for _, name in ipairs(self.names) do
        state[name] = self.sections[name].fresh()
    end
    return state
end

-- True for data written by a newer version of the mod. Such data is never touched.
function Schema:isNewer(state)
    return type(state) == "table" and type(state.v) == "number" and state.v > self.version
end

function Schema:migrate(state)
    while state.v < self.version do
        local step = self.migrations[state.v]
        if not step then
            return false
        end
        step(state)
        state.v = state.v + 1
    end
    return true
end

function Schema:load(state)
    if self:isNewer(state) then
        return false, Schema.NEWER
    end
    if type(state) ~= "table" or type(state.v) ~= "number" or not self:migrate(state) then
        return false, Schema.BROKEN
    end
    local repaired = {}
    for _, name in ipairs(self.names) do
        local spec = self.sections[name]
        if state[name] == nil then
            -- A module that did not exist when this was saved.
            state[name] = spec.fresh()
        elseif type(state[name]) ~= "table" or not spec.isValid(state[name]) then
            state[name] = spec.fresh()
            repaired[#repaired + 1] = name
        end
    end
    return true, repaired
end

return Schema
