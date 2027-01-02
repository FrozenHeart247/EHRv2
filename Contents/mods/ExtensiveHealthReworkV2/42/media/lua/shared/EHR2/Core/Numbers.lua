-- Small arithmetic that many modules need.

local Numbers = {}

function Numbers.clamp(value, min, max)
    return math.max(min, math.min(max, value))
end

-- False for NaN, infinity and everything that is not a number.
function Numbers.isWithin(value, min, max)
    return type(value) == "number" and value >= min and value <= max and value < math.huge
end

-- The value at x on a line through points { { x, value }, ... } in rising order of x; flat outside of them.
function Numbers.at(points, x)
    local before = points[1]
    for _, point in ipairs(points) do
        if x < point[1] then
            if point == before then
                return point[2]
            end
            return before[2] + (point[2] - before[2]) * (x - before[1]) / (point[1] - before[1])
        end
        before = point
    end
    return before[2]
end

-- The chance that something happens at least once in this many minutes.
function Numbers.chanceWithin(perMinute, minutes)
    return 1 - (1 - perMinute) ^ minutes
end

return Numbers
