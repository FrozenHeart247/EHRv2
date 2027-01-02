-- The body scheme of the game inside the panel: every part in the colour of what is wrong with it. Pointing at a part
-- chooses it, a click keeps it, a right click treats it, and so does dropping something on it.
--
--   local scheme = BodyScheme.new(panel)         panel:partChosen(name or nil) is called when another part is chosen
--   BodyScheme.show(scheme, body)                body: see ViewModel/BodyView
--   BodyScheme.choose(scheme, name)              nil chooses nothing

require "ISUI/BodyParts/ISBodyPartPanel"
local Treatment = require "EHR2/Client/Panel/Treatment"

local BodyScheme = {}

-- From well to very bad, see `value` in ViewModel/BodyView.
local COLORS = { { 0, 0.76, 0.86, 0.8 }, { 0.2, 0.22, 0.88, 0.3 }, { 0.4, 0.96, 0.74, 0.18 }, { 0.6, 1, 0.4, 0.12 },
    { 0.8, 0.66, 0.26, 0.82 }, { 1, 0.96, 0.1, 0.08 } }

local function chosen(panel, bp)
    panel:partChosen(bp and bp.part or nil)
end

-- A click beside the body lets go of the part. The game would keep "no part" then and forget the mouse.
local function onMouseDown(scheme, x, y)
    ISBodyPartPanel.onMouseDown(scheme, x, y)
    scheme.lockedSelection = scheme.lockedSelection and scheme.selectedBp ~= nil
end

-- Not the chosen part: that one can be another than the one under the mouse.
local function onMouseUp(scheme, x, y)
    local bp = scheme:getPartForCoordinate(x, y)
    if bp then
        Treatment.drop(scheme.functionTarget, bp.part)
    end
end

local function onRightMouseUp(scheme, x, y)
    local bp = scheme:getPartForCoordinate(x, y)
    if bp then
        Treatment.showMenu(scheme.functionTarget, bp.part, scheme:getX() + x, scheme:getY() + y)
    end
end

function BodyScheme.new(panel)
    local scheme = ISBodyPartPanel:new(panel.player, 0, 0, panel, chosen)
    scheme.onMouseDown, scheme.onMouseUp, scheme.onRightMouseUp = onMouseDown, onMouseUp, onRightMouseUp
    scheme:initialise()
    for _, bp in ipairs(scheme.bps) do
        bp.part = BodyPartType.ToString(bp.bodyPartType)
    end
    local colors = {}
    for i, row in ipairs(COLORS) do
        colors[i] = { val = row[1], color = Color.new(row[2], row[3], row[4], 1) }
    end
    scheme:setAlphas(0.62, 1, 1, 0.38, 0.38)
    scheme:setColorScheme(colors)
    scheme:enableNodes("media/ui/BodyParts/bps_node_diamond", "media/ui/BodyParts/bps_node_diamond_outline")
    return scheme
end

function BodyScheme.show(scheme, body)
    local values = {}
    for _, part in ipairs(body.parts) do
        values[part.part] = part.value
    end
    for _, bp in ipairs(scheme.bps) do
        scheme:setValue(bp.bodyPartType, values[bp.part] or 0)
    end
end

function BodyScheme.choose(scheme, name)
    scheme:deselect()
    for _, bp in ipairs(scheme.bps) do
        if bp.part == name then
            scheme.selectedBp, scheme.lockedSelection = bp, true
        end
    end
    chosen(scheme.functionTarget, scheme.selectedBp)
end

return BodyScheme
