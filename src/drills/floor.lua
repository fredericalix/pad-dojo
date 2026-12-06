-- Movement floor shared by the shot drills: the ship cannot go above
-- Floor.Y, so it can never park next to an emitter (where no shot may spawn)
-- and switch it off. Floor.clamp also applies a drill's optional horizontal
-- limits. Not a drill: the registry only loads the ids of its ORDER list.
local Gfx = require("src.gfx")

local Floor = { Y = 320 }

local LINE_A = 0.3                  -- faint neon line

-- Ship position at the end of the last clamp, by player table: where this
-- tick's move started (nothing moves the ship between two drill updates).
local last = setmetatable({}, { __mode = "k" })

local function dist(x0, y0, x1, y1) return math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) end

-- Simulation: called at the start of the drill's update. Keeps the ship
-- below Floor.Y and, if given, between minX and maxX. The game has already
-- counted the attempted move in stats.travel: the part that the clamp
-- takes back is removed again (never below zero).
function Floor.clamp(game, minX, maxX)
    local p = game.player
    local x, y = p.x, math.max(p.y, Floor.Y)
    if minX then x = math.max(minX, math.min(maxX, x)) end
    if x ~= p.x or y ~= p.y then
        local from = last[p]
        local undone
        if from then
            undone = dist(from.x, from.y, p.x, p.y) - dist(from.x, from.y, x, y)
        else
            undone = dist(x, y, p.x, p.y)
        end
        local st = game.stats
        st.travel = math.max(0, st.travel - undone)
        p.x, p.y = x, y
    end
    local mark = last[p]
    if not mark then
        mark = {}
        last[p] = mark
    end
    mark.x, mark.y = p.x, p.y
end

-- Rendering only, in playfield coordinates.
function Floor.draw(game)
    local lg = love.graphics
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, LINE_A)
    lg.line(0, Floor.Y, game.W, Floor.Y)
    lg.setLineWidth(1)
end

return Floor
