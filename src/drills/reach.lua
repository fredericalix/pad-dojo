-- Reach the mark: a round mark appears somewhere on the field; get the ship
-- inside it and stay there for 0.2 s. Measures the marks cleared and the
-- settling time (ticks wasted between the first entry and the clear, beyond
-- the 12 required).
local Pilot = require("src.pilot")
local Gfx = require("src.gfx")

local unpack = table.unpack or unpack

local RADIUS = { 16, 11, 7 }        -- mark radius per level
local TARGET = { 26, 24, 23 }       -- marks for a score of 100
local HOLD = 12                     -- consecutive ticks inside to clear a mark
local MIN_X, MAX_X = 40, 440        -- range of the mark centres
local MIN_Y, MAX_Y = 120, 600
local MIN_STEP = 120                -- distance from the previous mark (or the ship)
local SETTLE_ADVICE = 6             -- average settle above this: advice on settling
local PILOT_SLOW = 12               -- the pilot focuses this close to the centre
local PILOT_INSIDE = 2              -- and stops this far inside the mark

local function inside(mark, x, y)
    local dx, dy = x - mark.x, y - mark.y
    return dx * dx + dy * dy <= mark.r * mark.r
end

local function newMark(state, fromX, fromY)
    local x, y
    repeat
        x = state.rng:random(MIN_X, MAX_X)
        y = state.rng:random(MIN_Y, MAX_Y)
    until (x - fromX) ^ 2 + (y - fromY) ^ 2 >= MIN_STEP * MIN_STEP
    state.mark = { x = x, y = y, r = state.r }
    state.held = 0
    state.entered = nil     -- tick of the first entry into this mark
end

-- Rendering only, in playfield coordinates: the mark as a ring, and an arc
-- that closes around it while the ship holds inside.
local function draw(game, state, tick)
    local lg = love.graphics
    local m = state.mark
    local pulse = 0.5 + 0.5 * math.sin((tick or 0) * 0.12)
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, 0.10 + 0.08 * pulse)
    lg.circle("fill", m.x, m.y, m.r)
    Gfx.color(Gfx.C.accent, 0.55)
    lg.circle("line", m.x, m.y, m.r)
    if state.held > 0 then
        -- Progress arc, clockwise from the top, as a polyline.
        local ar = m.r + 6
        local steps = math.max(2, math.ceil(24 * state.held / HOLD))
        local sweep = 2 * math.pi * state.held / HOLD
        local pts = {}
        for i = 0, steps do
            local a = -math.pi / 2 + sweep * i / steps
            pts[#pts + 1] = m.x + ar * math.cos(a)
            pts[#pts + 1] = m.y + ar * math.sin(a)
        end
        lg.setLineWidth(3)
        Gfx.color(Gfx.C.good, 0.9)
        lg.line(unpack(pts))
    end
    lg.setLineWidth(1)
end

return {
    id = "reach", theme = "control",
    duration = { 40, 40, 40 },
    bombs = 0,
    randomSeed = false,
    shown = { "marks", "settle" },

    setup = function(game, level, rng)
        local state = { rng = rng, r = RADIUS[level], marks = 0, settleSum = 0 }
        newMark(state, game.player.x, game.player.y)
        return state
    end,

    update = function(game, state)
        local p = game.player
        if inside(state.mark, p.x, p.y) then
            state.entered = state.entered or game.tick
            state.held = state.held + 1
            if state.held >= HOLD then
                state.marks = state.marks + 1
                game:sound("goal")
                state.settleSum = state.settleSum + (game.tick - state.entered + 1 - HOLD)
                newMark(state, state.mark.x, state.mark.y)
            end
        else
            state.held = 0
        end
    end,

    metrics = function(_, state)
        local settle = 0
        if state.marks > 0 then settle = math.floor(10 * state.settleSum / state.marks + 0.5) / 10 end
        return { marks = state.marks, settle = settle }
    end,

    score = function(m, level)
        return 100 * m.marks / TARGET[level]
    end,

    advice = function(m)
        if m.marks > 0 and m.settle > SETTLE_ADVICE then return "advice.reach.settle" end
        return "advice.reach.slow"
    end,

    -- Stops once comfortably inside the mark, as a player would. Focus
    -- follows the distance to the mark, not each axis on its own: an axis
    -- already lined up must not slow the whole trip down.
    pilot = function(game, state, inp)
        local m, p = state.mark, game.player
        local d2 = (p.x - m.x) ^ 2 + (p.y - m.y) ^ 2
        if d2 <= (m.r - PILOT_INSIDE) ^ 2 then return end
        Pilot.toward(inp, game, m.x, m.y, PILOT_SLOW)
        inp.focus = d2 < PILOT_SLOW * PILOT_SLOW
    end,

    draw = draw,
}
