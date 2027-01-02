-- The mod's own page in the game's options, kept by the game for this computer.
--
--   Options.isPrimary()        the health key opens the panel of the mod and the heart the window of the game, or the
--                              other way round
--   Options.opensSmall()       the panel opens as a small window

require "PZAPI/ModOptions"

local Options = {}

local page = PZAPI.ModOptions:create("EHR2", "IGUI_EHR2_Options")
local primary = page:addTickBox("PrimaryHealthPanel", "IGUI_EHR2_Options_Primary", true, "IGUI_EHR2_Options_Primary_Tip")
local small = page:addTickBox("OpenHealthPanelCompact", "IGUI_EHR2_Options_Small", true, "IGUI_EHR2_Options_Small_Tip")

function Options.isPrimary()
    return primary:getValue()
end

function Options.opensSmall()
    return small:getValue()
end

return Options
