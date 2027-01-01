-- What this client knows about the health of its local players. The owner of the state sends it; nothing here is saved,
-- and nothing here may be changed by the UI.
--
--   Mirror.of(playerNum)            sections by name, or nil before the first message
--   Mirror.receive(message)         -> true, or false when a message was missed and a full one is needed
--   Mirror.forget(playerNum)

local Mirror = {}

local known = {}

function Mirror.of(playerNum)
    local mirror = known[playerNum]
    return mirror and mirror.sections
end

function Mirror.receive(message)
    local mirror = known[message.player]
    if message.full then
        known[message.player] = { n = message.n, sections = message.sections }
        return true
    end
    if not mirror or message.n ~= mirror.n + 1 then
        return false
    end
    mirror.n = message.n
    for name, section in pairs(message.sections) do
        mirror.sections[name] = section
    end
    return true
end

function Mirror.forget(playerNum)
    known[playerNum] = nil
end

return Mirror
