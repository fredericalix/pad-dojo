-- Scoring rules shared by drills, progress tracking and badges: grades,
-- the usual score, belts and the exam score. Pure: no dependency.
local Grading = {}

Grading.POINTS = { C = 1, B = 2, A = 3, S = 4 }
Grading.BELTS = { "white", "yellow", "orange", "green", "blue", "brown", "black" }

local BELT_FROM = { 0, 0.10, 0.25, 0.40, 0.55, 0.75, 0.90 }

-- Integer in 0..100, rounding half up.
function Grading.clamp(x)
    local r = math.floor(x + 0.5)
    if r < 0 then return 0 end
    if r > 100 then return 100 end
    return r
end

function Grading.grade(score)
    if score >= 95 then return "S" end
    if score >= 80 then return "A" end
    if score >= 60 then return "B" end
    if score >= 40 then return "C" end
    return nil
end

-- Median of the last five scores (oldest first); lower middle with an even
-- count; nil under three attempts. Does not modify its argument.
function Grading.usual(scores)
    local n = #scores
    if n < 3 then return nil end
    local last = {}
    for i = math.max(1, n - 4), n do last[#last + 1] = scores[i] end
    table.sort(last)
    return last[math.ceil(#last / 2)]
end

-- Share (0..1) of the last ten scores (oldest first; fewer if fewer exist)
-- at 60 or more, a B or better; nil without any score.
function Grading.regularity(scores)
    local n = #scores
    if n == 0 then return nil end
    local good, first = 0, math.max(1, n - 9)
    for i = first, n do
        if scores[i] >= 60 then good = good + 1 end
    end
    return good / (n - first + 1)
end

-- Index into BELTS of the highest belt whose threshold the ratio reaches.
function Grading.belt(ratio)
    local idx = 1
    for i, from in ipairs(BELT_FROM) do
        if ratio >= from then idx = i end
    end
    return idx
end

function Grading.exam(result)
    local score
    if result.mode == "waves" then
        score = 100 * result.cleared / math.max(1, result.waves) - 8 * result.hits
    else
        score = 100 - 12 * result.hits - 4 * result.bombs
    end
    return Grading.clamp(score)
end

return Grading
