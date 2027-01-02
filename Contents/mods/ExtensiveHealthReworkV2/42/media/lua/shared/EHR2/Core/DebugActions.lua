-- What the debug menu can do to a character. Every module adds its own actions when its file is loaded, on the server
-- and on the client, so the menu needs no list of its own.
--
--   DebugActions.add({
--       id = "blood.lose",                                the text is IGUI_EHR2_Debug_blood_lose
--       values = function() return { "500", "1500" } end,
--       run = function(p, value) end,                     on the side of the state; value is one of values()
--   })
--   DebugActions.all()                                    sorted by id
--   DebugActions.run(p, id, value)                        -> true when there was such an action and such a value

local DebugActions = {}

local actions, sorted = {}, {}

local function isBefore(a, b)
    return a.id < b.id
end

function DebugActions.add(action)
    if actions[action.id] then
        error("debug action " .. action.id .. " is declared twice")
    end
    actions[action.id] = action
    sorted[#sorted + 1] = action
    table.sort(sorted, isBefore)
end

function DebugActions.all()
    return sorted
end

function DebugActions.textKey(action)
    return "IGUI_EHR2_Debug_" .. string.gsub(action.id, "%.", "_")
end

function DebugActions.run(p, id, value)
    local action = actions[id]
    for _, known in ipairs(action and action.values() or {}) do
        if known == value then
            action.run(p, value)
            return true
        end
    end
    return false
end

return DebugActions
