-- Precision tap: a narrow gate appears a short distance away; stop inside it
-- and hold still for 0.3 s. Measures the gates cleared and the overshoots
-- (entering a gate, then leaving it on the far side before clearing it).
local Pilot = require("src.pilot")
local Gfx = require("src.gfx")

local HALF = { 14, 9, 5 }           -- gate half-width per level
local TARGET = { 48, 46, 44 }       -- gates for a score of 100
local HOLD = 18                     -- consecutive ticks inside to clear a gate
local NEAR, FAR = 4, 60             -- distance of the next gate from the ship:
                                    -- half-width + NEAR .. FAR (never around it)
local MIN_X, MAX_X = 40, 440        -- range of the gate centres
local OVERSHOOT_COST = 4
local PILOT_INSIDE = 1              -- the pilot stops this far inside the gate

-- Side of x relative to the gate: 0 inside, -1 left, 1 right.
local function side(gate, x)
    if x < gate.x - gate.half then return -1 end
    if x > gate.x + gate.half then return 1 end
    return 0
end

local function newGate(state, x)
    local d = state.rng:random(state.half + NEAR, FAR)
    local dir = state.rng:random(0, 1) == 0 and -1 or 1
    local cx = x + dir * d
    if cx < MIN_X or cx > MAX_X then cx = x - dir * d end
    -- Ship against a wall: neither direction fits.
    cx = math.max(MIN_X, math.min(MAX_X, cx))
    state.gate = { x = cx, half = state.half }
    state.held = 0
    -- A gate that appears around the ship has no entry side: leaving it is
    -- not an overshoot.
    state.from = nil
    state.lastSide = side(state.gate, x)
end

-- Rendering only, in playfield coordinates: the gate's two edges, and a fill
-- rising while the ship holds inside.
local function draw(game, state)
    local lg = love.graphics
    local g, H = state.gate, game.H
    local x1, x2 = g.x - g.half, g.x + g.half
    if state.held > 0 then
        local h = H * state.held / HOLD
        Gfx.color(Gfx.C.good, 0.18)
        lg.rectangle("fill", x1, H - h, x2 - x1, h)
    end
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, 0.4)
    lg.line(x1, 0, x1, H)
    lg.line(x2, 0, x2, H)
    lg.setLineWidth(1)
end

return {
    id = "tap", theme = "control",
    duration = { 40, 40, 40 },
    bombs = 0,
    randomSeed = false,
    shown = { "gates", "overshoots" },

    setup = function(game, level, rng)
        local state = { rng = rng, half = HALF[level], gates = 0, overshoots = 0 }
        newGate(state, game.player.x)
        return state
    end,

    update = function(game, state)
        local x = game.player.x
        local s = side(state.gate, x)
        if s == 0 then
            if state.lastSide ~= 0 then state.from = state.lastSide end
            state.held = state.held + 1
            if state.held >= HOLD then
                state.gates = state.gates + 1
                game:sound("goal")
                newGate(state, x)
                return
            end
        else
            state.held = 0
            -- Left on the far side (or jumped across the gate in one tick).
            local from = state.lastSide
            if from == 0 then from = state.from end
            if from and s == -from then
                state.overshoots = state.overshoots + 1
            end
            state.from = nil
        end
        state.lastSide = s
    end,

    metrics = function(_, state)
        return { gates = state.gates, overshoots = state.overshoots }
    end,

    score = function(m, level)
        return 100 * m.gates / TARGET[level] - OVERSHOOT_COST * m.overshoots
    end,

    advice = function(m)
        if m.overshoots > m.gates / 5 then return "advice.tap.overshoot" end
        return "advice.tap.slow"
    end,

    -- Stops as soon as the ship is comfortably inside, as a player would,
    -- rather than hunting for the exact centre.
    pilot = function(game, state, inp)
        if math.abs(state.gate.x - game.player.x) <= state.gate.half - PILOT_INSIDE then return end
        Pilot.toward(inp, game, state.gate.x, game.player.y, 20)
    end,

    draw = draw,
}
