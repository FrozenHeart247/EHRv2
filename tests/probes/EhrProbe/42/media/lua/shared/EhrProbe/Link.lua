-- Lets the script on the server ask the player's client to do something and get an answer. In single player the same
-- handlers are called directly.

local Script = require "EhrProbe/Script"

local Link = { MODULE = "EHRPROBE", handlers = {} }

local lastId, answers = 0, {}

-- Returns the answer, or nil when none came.
function Link.ask(player, command, args)
    lastId = lastId + 1
    local id = lastId
    local function answer(value)
        answers[id] = { value = value }
    end
    if isServer() then
        sendServerCommand(player, Link.MODULE, command, { id = id, args = args or {} })
    else
        Link.handlers[command](args or {}, answer)
    end
    local function answered()
        return answers[id] ~= nil
    end
    Script.waitFor(answered, 10)
    local result = answers[id]
    answers[id] = nil
    return result and result.value
end

-- Server: an answer arrived.
function Link.onClientCommand(module, command, _, args)
    if module == Link.MODULE and command == "answer" then
        answers[args.id] = { value = args.value }
    end
end

-- Client: a question arrived.
function Link.onServerCommand(module, command, packet)
    if module ~= Link.MODULE then
        return
    end
    local function answer(value)
        sendClientCommand(getPlayer(), Link.MODULE, "answer", { id = packet.id, value = value })
    end
    Link.handlers[command](packet.args or {}, answer)
end

return Link
