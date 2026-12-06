-- Movement floor shared by the aimed-shot drills: the ship cannot go above
-- Floor.Y, so it can never park next to an emitter (where no shot may spawn)
-- and switch it off. Not a drill: the registry only loads the ids of its
-- ORDER list.
local Gfx = require("src.gfx")

local Floor = { Y = 320 }

local LINE_A = 0.3                  -- faint neon line

-- Simulation: called at the start of the drill's update.
function Floor.clamp(game)
    local p = game.player
    if p.y < Floor.Y then p.y = Floor.Y end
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
