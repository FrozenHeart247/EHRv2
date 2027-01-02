-- The body: which parts have something, the worst first, and what it is. Names and rules are those of the game's health
-- window, such as the First Aid that tells a severe wound from a light one.
--
--   BodyView.build(body)  -> {
--       health, tone                                     0 to 100
--       parts = { { part = "Hand_L", tone, value, marks = { { text, tone }, ... } }, ... }
--   }
--
-- value: 0 to 1, the colour of the part on the body scheme.

local BodyView = {}

local HEALTH = { { 80, "good" }, { 50, "warning" }, { 0, "bad" } }

local SEVERE, MODERATE, GOOD = { "IGUI_health_Severe" }, { "IGUI_health_Moderate" }, { "IGUI_health_Good" }

-- How bad a wound is, for somebody who knows enough about it: { from, text }, the first fitting one counts.
local function graded(time, firstAid, needed, grades)
    if firstAid < needed then
        return nil
    end
    for _, grade in ipairs(grades) do
        if time > grade[1] then
            return grade[2]
        end
    end
    return nil
end

local WOUND, BROKEN = { { 17, SEVERE }, { 14, MODERATE } }, { { 50, SEVERE }, { 20, MODERATE } }

local function cut(part, firstAid)
    return part.cut, graded(part.cutTime or 0, firstAid, 3, WOUND)
end

local function scratch(part, firstAid)
    return part.scratch, graded(part.scratchTime or 0, firstAid, 3, WOUND)
end

local function fracture(part, firstAid)
    return part.fracture and not part.splint, graded(part.fracture or 0, firstAid, 7, BROKEN)
end

local function splint(part, firstAid)
    return part.splint, graded(part.splint or 0, firstAid, 5, { { 4, GOOD }, { 0, MODERATE } })
end

local function stitch(part, firstAid)
    return part.stitch, graded(part.stitch or 0, firstAid, 7, { { 40, GOOD }, { -1, { "IGUI_health_NeedTime" } } })
end

local function burn(part, firstAid)
    return part.burn and not part.bandage, firstAid >= 5 and part.needsWash and { "IGUI_health_NeedCleaning" } or nil
end

-- Only a good doctor sees at once that a wound is infected.
local function infection(part, firstAid)
    return part.infection and not part.bandage and (firstAid > 8 or part.infection * 10 >= 2.5 - firstAid)
end

local function bullet(part) return part.bullet and not part.bandage end
local function glass(part) return part.glass and not part.bandage end
local function dirtyBandage(part) return part.bandage == "dirty" end
local function cleanBandage(part) return part.bandage == "clean" end
local function heavyPain(part) return part.pain > 50 end
local function pain(part) return part.pain > 10 and part.pain <= 50 end
local function strain(part) return part.stiffness >= 20 end
local function minorStrain(part) return part.stiffness >= 5 and part.stiffness < 20 end

local function has(name)
    local function isThere(part)
        return part[name]
    end
    return isThere
end

-- The worst first. is(part, firstAid) -> whether it is there, a word in brackets
local MARKS = {
    { key = "IGUI_health_Bleeding", tone = "worst", value = 1, is = has("bleeding") },
    { key = "IGUI_health_Infected", tone = "worst", value = 0.8, is = infection },
    { key = "IGUI_health_Fracture", tone = "bad", value = 0.9, is = fracture },
    { key = "IGUI_health_LodgedBullet", tone = "bad", value = 0.9, is = bullet },
    { key = "IGUI_health_LodgedGlassShards", tone = "bad", value = 0.9, is = glass },
    { key = "IGUI_health_DirtyBandage", tone = "warning", value = 0.4, is = dirtyBandage },
    { key = "IGUI_health_Burned", tone = "bad", value = 0.6, is = burn },
    { key = "IGUI_health_DeepWound", tone = "bad", value = 0.8, is = has("deep") },
    { key = "IGUI_health_Bitten", tone = "bad", value = 0.9, is = has("bite") },
    { key = "IGUI_health_Cut", tone = "bad", value = 0.6, is = cut },
    { key = "IGUI_health_Scratched", tone = "warning", value = 0.4, is = scratch },
    { key = "IGUI_health_HeavyPain", tone = "bad", value = 0.6, is = heavyPain },
    { key = "IGUI_health_Pain", tone = "warning", value = 0.4, is = pain },
    { key = "IGUI_health_Stiffness", tone = "warning", value = 0.4, is = strain },
    { key = "IGUI_health_MinorStiffness", tone = "fair", value = 0.3, is = minorStrain },
    { key = "IGUI_health_Bandaged", tone = "good", value = 0.2, is = cleanBandage },
    { key = "IGUI_health_Stitched", tone = "good", value = 0.2, is = stitch },
    { key = "IGUI_health_Splinted", tone = "good", value = 0.2, is = splint },
    { key = "ContextMenu_PlantainCataplasm", tone = "good", value = 0.2, is = has("plantain") },
    { key = "ContextMenu_ComfreyCataplasm", tone = "good", value = 0.2, is = has("comfrey") },
    { key = "ContextMenu_GarlicCataplasm", tone = "good", value = 0.2, is = has("garlic") },
}

local function build(part, firstAid)
    local shown = nil
    for rank, mark in ipairs(MARKS) do
        local isThere, grade = mark.is(part, firstAid)
        if isThere then
            shown = shown or { part = part.part, tone = mark.tone, value = mark.value, rank = rank, marks = {} }
            local text = grade and { "IGUI_EHR2_Graded", { mark.key }, grade } or { mark.key }
            shown.marks[#shown.marks + 1] = { text = text, tone = mark.tone }
        end
    end
    return shown
end

local function isWorse(a, b)
    if a.rank ~= b.rank then
        return a.rank < b.rank
    end
    return a.number < b.number
end

local function toneOf(health)
    for _, row in ipairs(HEALTH) do
        if health >= row[1] then
            return row[2]
        end
    end
    return HEALTH[#HEALTH][2]
end

function BodyView.build(body)
    local parts = {}
    for number, part in ipairs(body.parts) do
        local shown = build(part, body.firstAid)
        if shown then
            shown.number = number
            parts[#parts + 1] = shown
        end
    end
    table.sort(parts, isWorse)
    return { health = math.floor(body.health + 0.5), tone = toneOf(body.health), parts = parts }
end

return BodyView
