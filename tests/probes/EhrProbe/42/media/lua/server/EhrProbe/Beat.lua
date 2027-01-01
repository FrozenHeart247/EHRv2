-- The rhythm of the corrections to the vanilla body. The game's own body runs on GameTime:getMultiplier(), 48 units per
-- real second at normal speed, whatever the length of the day. So do we.

local Script = require "EhrProbe/Script"

local Beat = { UNITS = 24 }

-- Calls listener() once per beat until the returned function is called.
function Beat.every(listener)
    local units = 0
    local function count()
        units = units + getGameTime():getMultiplier()
        if units >= Beat.UNITS then
            units = 0
            listener()
        end
    end
    return Script.everyTick(count)
end

function Beat.wait(beats)
    local units = 0
    local function reached()
        units = units + getGameTime():getMultiplier()
        return units >= beats * Beat.UNITS
    end
    Script.waitFor(reached, 600)
end

return Beat
