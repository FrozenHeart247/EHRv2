-- What the owner of the state tells a player's client. The first message carries every shown section, later ones only
-- the sections that changed since the last message. Nobody has to report a change: the sections are compared.
--
--   sync:message(key, state, isFull)   -> { n, full, sections } or nil when there is nothing to tell
--   sync:forget(key)                   the next message is a full one
--
-- A section is shown when its schema entry has view(section, state): the plain table the client may know. A view hides
-- what the character does not know, such as the name of a disease.
--
-- n counts the messages of one player. A client that misses a number asks for a full message.

local Tables = require "EHR2/Core/Tables"

local Sync = {}
Sync.__index = Sync

function Sync.new(schema)
    return setmetatable({ schema = schema, sent = {} }, Sync)
end

function Sync:forget(key)
    self.sent[key] = nil
end

function Sync:message(key, state, isFull)
    local sent = self.sent[key]
    if not sent then
        sent = { n = 0, sections = {} }
        self.sent[key] = sent
        isFull = true
    end
    local sections = {}
    for _, name in ipairs(self.schema.names) do
        local view = self.schema.sections[name].view
        if view then
            local shown = view(state[name], state)
            if isFull or not Tables.isSame(shown, sent.sections[name]) then
                sections[name] = shown
                sent.sections[name] = Tables.copy(shown)
            end
        end
    end
    if not isFull and Tables.isEmpty(sections) then
        return nil
    end
    sent.n = sent.n + 1
    return { n = sent.n, full = isFull or nil, sections = sections }
end

return Sync
