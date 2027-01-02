-- Probe 11: a sneeze and a cough can be heard, with and without a tissue. The launcher leaves the sound of the game on for
-- it, with the volume at zero.

if isClient() then
    return
end

local Out = require "EhrProbe/Out"
local Script = require "EhrProbe/Script"
local Link = require "EhrProbe/Link"
local Signs = require "EHR2/Game/Signs"

-- -> the voices that the player's side heard, as "name frames"
local function hear(player, kind)
    Link.ask(player, "listen")
    Signs.show({ player = player, body = { signs = { kind }, lines = {} } })
    Script.seconds(4)
    return tostring(Link.ask(player, "heard"))
end

local function check(player, name, kind, voice)
    local heard = hear(player, kind)
    Out.check(name, heard:find("^" .. voice .. " %d+$") ~= nil, "%s: heard %s", kind, heard)
end

local function probe(player)
    player:setPrimaryHandItem(nil)
    player:setSecondaryHandItem(nil)
    check(player, "p11.sneeze", "sneeze", "SneezeHeavy")
    check(player, "p11.cough", "cough", "Cough")
    local tissue = player:getInventory():AddItem("Base.Tissue")
    player:setPrimaryHandItem(tissue)
    local uses = tissue:getCurrentUses()
    check(player, "p11.sneeze_tissue", "sneeze", "SneezeLight")
    check(player, "p11.cough_tissue", "cough", "MuffledCough")
    Out.check("p11.tissue", tissue:getCurrentUses() == uses - 2, "uses of the tissue: %s, then %s", tostring(uses),
        tostring(tissue:getCurrentUses()))
    player:setPrimaryHandItem(nil)
    -- The last one: this recording can take nine seconds.
    check(player, "p11.severe_cough", "severeCough", "EhrSevereCough")
end

return probe
