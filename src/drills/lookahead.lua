-- Look ahead: an emitter appears at the top over one half of the screen and
-- flashes, then drops a solid wall across that half and a little past the
-- centre. The wall falls too fast to dodge once it is on its way: watch the
-- top of the screen, not your ship, and cross to the other half while the
-- emitter is still flashing. Measures the hits and the walls met early (the
-- ship already on the safe half when the wall was fired).
local Pilot = require("src.pilot")
local Game = require("src.game")
local Floor = require("src.drills.floor")

-- The movement floor keeps the ship at least 260 units below the walls'
-- row, so no bullet ever spawns within 150 units of it.
local SIDES = { 120, 360 }          -- the emitter's x: the centre of its half
local EMITTER_Y = 60
local PERIOD = { 150, 124, 95 }     -- ticks between two emitters (L2 124, not 120: the slow human anchor)
local FLASH = { 60, 45, 45 }        -- the emitter flashes this long, then fires (L3 45: the fast human anchor)
local FIRST = 60                    -- tick of the first emitter
local MAX_RUN = 3                   -- never more emitters than this on one side in a row
local PAST, GAP = 20, 10            -- the wall reaches PAST units past the centre; a bullet every GAP units
local SPEED = { 420, 480, 540 }     -- units per second
local LINGER = 20                   -- the emitter leaves this long after firing
local HIT_COST, LATE_COST = 15, 3
-- Distance at which a wall bullet touches the ship (the game's rule: 0.75 x
-- the ring bullet's radius of 5, plus the ship's hit radius).
local REACH = 5 * 0.75 + Game.HIT_R
local CENTRE = Game.W / 2
-- Pilot: crosses to the centre of the other half at full speed as soon as
-- an emitter appears, if its way is clear for LOOK ticks.
local LOOK, MARGIN, STOP = 10, 2, 3.5

-- Horizontal span of the wall fired by an emitter at x (bullet centres).
local function span(x)
    if x < CENTRE then return 0, CENTRE + PAST end
    return CENTRE - PAST, Game.W
end

-- True when x is clear of the wall's footprint, hit radius included.
local function clearOf(x, ex)
    local a, b = span(ex)
    return x < a - REACH or x > b + REACH
end

local function fire(game, state)
    local a, b = span(state.emitter.x)
    for x = a, b, GAP do
        game:spawnBullet(x, EMITTER_Y, math.pi / 2, SPEED[game.drill.level], "ring")
    end
    state.walls = state.walls + 1
    if clearOf(game.player.x, state.emitter.x) then state.early = state.early + 1 end
end

-- Side of the next emitter: random, but never more than MAX_RUN in a row.
local function nextSide(state)
    local side = state.rng:random(1, 2)
    if side == state.last and state.run >= MAX_RUN then side = 3 - side end
    state.run = side == state.last and state.run + 1 or 1
    state.last = side
    return SIDES[side]
end

return {
    id = "lookahead", theme = "reading",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = true,
    shown = { "hits", "early" },

    FLASH = FLASH,

    setup = function(game, level, rng)
        -- emitter: the latest emitter (it stays here after it has left).
        return { rng = rng, emitter = nil, fireAt = nil, leaveAt = nil, last = nil, run = 0,
            walls = 0, early = 0 }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick = game.drill.level, game.tick
        if tick >= FIRST and (tick - FIRST) % PERIOD[level] == 0 then
            if state.emitter then state.emitter.dead = true end
            state.emitter = game:spawn({ shape = "big", x = nextSide(state), y = EMITTER_Y,
                move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
            state.fireAt, state.leaveAt = tick + FLASH[level], nil
        end
        local e = state.emitter
        if not e then return end
        if tick == state.fireAt then
            fire(game, state)
            state.leaveAt = tick + LINGER
        end
        if tick == state.leaveAt then e.dead = true end
        e.warn = state.fireAt ~= nil and tick < state.fireAt
    end,

    metrics = function(game, state)
        return { hits = game.stats.hits, early = state.early, walls = state.walls }
    end,

    score = function(m)
        return 100 - HIT_COST * m.hits - LATE_COST * (m.walls - m.early)
    end,

    advice = function(m)
        if m.hits > 0 then return "advice.lookahead.hits" end
        if m.early < m.walls then return "advice.lookahead.late" end
        return "advice.lookahead.clean"
    end,

    pilot = function(game, state, inp)
        local e, p = state.emitter, game.player
        if not e then return end
        local tx = e.x < CENTRE and SIDES[2] or SIDES[1]
        if math.abs(tx - p.x) > STOP then
            local dir = tx > p.x and 1 or -1
            if Pilot.pathClear(game, p.x, p.y, dir * Game.SPEED_TICK, LOOK, MARGIN) then
                Pilot.toward(inp, game, tx, p.y)
                return
            end
        end
        if not Pilot.clear(game, p.x, p.y, LOOK, MARGIN) then Pilot.dodge(game, inp) end
    end,

    draw = function(game) Floor.draw(game) end,
}
