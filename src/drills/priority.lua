-- Priority target: waves of four small squares and one big ship. The big
-- ship flashes, then fires an aimed fan stream: get under it and destroy it
-- with focused fire before its first shot, the squares can wait. Measures
-- the big ships destroyed in time (timely), the big ships met (total), the
-- hits and every ship destroyed (kills).
local Pilot = require("src.pilot")
local Game = require("src.game")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

-- The movement floor keeps the ship at least 240 units below the big ships'
-- row, so no bullet ever spawns within 150 units of it.
local PERIOD = { 210, 180, 150 }    -- ticks between two waves
local FIRST = 30                    -- tick of the first wave
local FLASH = { 97, 92, 72 }        -- the big ship flashes this long, then fires (L2, L3: the human anchors; L1: no less time than L2)
local KILL = { 50, 45, 40 }         -- ticks for focused fire from below the start row to destroy it
local BIG_Y, BIG_HALF = 80, 24      -- row of the big ships; half-size of the "big" shape in src/game.lua
local DIST = { 60, 100 }            -- distance of a new big ship from the ship's x (100: the human anchors)
local MIN_X, MAX_X = 40, 440        -- range of the ships' x
-- The aimed fan stream: ticks between two fans, bullets per fan, spread
-- (radians), speed (units per second), and how long it lasts.
local RATE = { 13, 9, 6 }
local WAYS = { 3, 5, 5 }            -- odd: the middle path runs through the ship
local ARC = { 0.8, 0.9, 1.0 }
local SPEED = { 112, 150, 195 }
local STREAM = 120
local LEAVE = 2                     -- units per tick: the big ship flies back up after its stream
-- Squares: they come down to a row between SQUARE_Y and SQUARE_Y + 60,
-- hold, then fly back up; they never fire and stay above the floor.
local SQUARES, SQUARE_Y, SQUARE_HOLD = 4, 110, 30
local SQUARE_GAP = 44               -- a square never stands this close to the big ship's column, nor to another square
local HIT_COST = 12
-- The player's shots (src/game.lua): a volley every 4 ticks, 14 units per
-- tick, the centre shot leaving 14 units above the ship. ROW: the ship's
-- starting row.
local FIRE_PERIOD, SHOT_SPEED, NOSE, ROW = 4, 14, 14, 550
-- Pilot: under the big ship at full speed, focused within FOCUS of its x.
local FOCUS, SLOW, LOOK, MARGIN = 12, 10, 10, 2

-- Hit points such that focused fire (three shots per volley) from directly
-- below, on the starting row, destroys a big ship in `ticks` ticks, the
-- flight of the first volley included. A shot hits once it is within
-- BIG_HALF + 8 of the ship's row; it moves on the tick it is fired.
local function hpFor(ticks)
    local flight = math.floor((ROW - NOSE - (BIG_Y + BIG_HALF + 8)) / SHOT_SPEED) + 1
    return 3 * (math.floor((ticks - flight) / FIRE_PERIOD) + 1)
end

-- x of a new big ship: at a random distance in DIST from the ship, on a
-- random side that fits in MIN_X..MAX_X.
local function bigX(state, px)
    local rng = state.rng
    local d = rng:random(DIST[1], DIST[2])
    local dir = rng:random(0, 1) == 0 and -1 or 1
    if px + dir * d < MIN_X or px + dir * d > MAX_X then dir = -dir end
    return px + dir * d
end

-- x of a square: random, away from the big ship's column and the other
-- squares of the wave (the last draw is kept if none fits).
local function squareX(rng, taken)
    local x
    for _ = 1, 20 do
        x = rng:random(MIN_X, MAX_X)
        local ok = true
        for _, t in ipairs(taken) do
            if math.abs(x - t) < SQUARE_GAP then ok = false end
        end
        if ok then break end
    end
    return x
end

local function spawnWave(game, state, level)
    local rng = state.rng
    local x = bigX(state, game.player.x)
    local e = game:spawn({ shape = "big", x = x, y = BIG_Y, hp = hpFor(KILL[level]),
        move = { kind = "straight", vx = 0, vy = 0 } })
    local big = { e = e, fireAt = game.tick + FLASH[level], fired = false, counted = false }
    state.bigs[#state.bigs + 1] = big
    state.big = big
    state.total = state.total + 1
    local taken = { x }
    for _ = 1, SQUARES do
        local sx = squareX(rng, taken)
        taken[#taken + 1] = sx
        game:spawn({ shape = "square", x = sx,
            move = { kind = "park", y = SQUARE_Y + rng:random(0, 60), hold = SQUARE_HOLD } })
    end
end

local function fan(game, big, level)
    local e, p = big.e, game.player
    local aim, ways, arc = atan2(p.y - e.y, p.x - e.x), WAYS[level], ARC[level]
    for i = 0, ways - 1 do
        game:spawnBullet(e.x, e.y, aim - arc / 2 + arc * i / (ways - 1), SPEED[level], "fan")
    end
    big.fired = true
end

local function updateBig(game, state, big, level)
    local e, tick = big.e, game.tick
    if e.killed then
        if not big.counted then
            big.counted = true
            if not big.fired then state.timely = state.timely + 1 end
        end
        return
    end
    if e.dead then return end
    e.warn = tick < big.fireAt
    local since = tick - big.fireAt
    if since >= 0 and since < STREAM and since % RATE[level] == 0 then fan(game, big, level) end
    if since == STREAM then e.move = { kind = "straight", vx = 0, vy = -LEAVE } end
    if e.y < -40 then e.dead = true end
end

-- The lowest ship on the field, or nil.
local function lowest(game)
    local best
    for _, e in ipairs(game.enemies) do
        if not e.dead and (not best or e.y > best.y) then best = e end
    end
    return best
end

return {
    id = "priority", theme = "attack",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = true,
    shown = { "timely", "total", "hits", "kills" },

    hpFor = hpFor,
    KILL = KILL,
    FLASH = FLASH,
    DIST = DIST,

    setup = function(game, level, rng)
        -- big: the latest big ship ({ e, fireAt, fired, counted }); bigs: all of them.
        return { rng = rng, big = nil, bigs = {}, timely = 0, total = 0 }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick = game.drill.level, game.tick
        -- A wave only if its big ship's flash ends before the run does.
        if tick >= FIRST and (tick - FIRST) % PERIOD[level] == 0 and tick + FLASH[level] < game.total then
            spawnWave(game, state, level)
        end
        for _, big in ipairs(state.bigs) do updateBig(game, state, big, level) end
    end,

    metrics = function(game, state)
        return { timely = state.timely, total = state.total, hits = game.stats.hits, kills = game.stats.kills }
    end,

    score = function(m)
        return 100 * m.timely / math.max(1, m.total) - HIT_COST * m.hits
    end,

    advice = function(m)
        if m.hits > 0 then return "advice.priority.hits" end
        if m.timely < m.total then return "advice.priority.late" end
        return "advice.priority.clean"
    end,

    -- Under the big ship that has not fired yet, focused fire; otherwise
    -- under the lowest ship. Pilot.dodge when a bullet comes close.
    pilot = function(game, state, inp)
        local p, big = game.player, state.big
        local target = big and not big.e.dead and not big.fired and big.e or lowest(game)
        inp.fire = true
        if target and math.abs(target.x - p.x) > 1.2 then
            local dir = target.x > p.x and 1 or -1
            if Pilot.pathClear(game, p.x, p.y, dir * Game.SPEED_TICK, LOOK, MARGIN) then
                Pilot.toward(inp, game, target.x, p.y, SLOW)
                inp.focus = math.abs(target.x - p.x) < FOCUS
                return
            end
        elseif Pilot.clear(game, p.x, p.y, LOOK, MARGIN) then
            inp.focus = target ~= nil
            return
        end
        Pilot.dodge(game, inp)
    end,

    draw = function(game) Floor.draw(game) end,
}
