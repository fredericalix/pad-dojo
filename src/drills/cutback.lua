-- Cutback: the emitter's aimed stream never pauses and two limits hem the
-- ship in. Stream toward a limit; before running out of room, make a quick
-- move toward it to open a gap in the stream, then reverse through that gap
-- and stream the other way. Measures the hits and the clean reversals: a
-- change of direction followed by a crossing of the stream with no hit.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Gfx = require("src.gfx")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

local EMITTER = { x = 240, y = 70 }
local RATE = { 7, 6, 5 }            -- ticks between two bullets
local SPEED = { 200, 240, 280 }     -- units per second
local ROOM = { 80, 100, 120 }       -- the limits are this far from the walls
local FIRST = 30                    -- tick of the first bullet
local WARN = 20                     -- the emitter flashes this long before it starts
local SAFE = 150                    -- no bullet spawned closer than this to the ship
local HIT_COST = 15
local LIMIT_A = 0.35                -- the limits: faint neon lines
-- Pilot: streams toward a limit at about STREAM_V units per tick; within
-- TURN of it, dashes DASH units toward it at full speed, waits until the
-- stream has caught up with the dash (the next bullet crosses the ship's
-- height within CAUGHT of the ship) and a full-speed return of RETURN_T
-- ticks is clear, goes back BACK units, then streams the other way.
local STREAM_V = 0.6
local TURN, DASH, BACK, RETURN_T = 60, 40, 60, 12
local CAUGHT = 45
local STOP = 3.5                    -- close enough to a dash or return target
local SLOW = 10                     -- focused this close to it
local MARGIN = 2

local function sign(v)
    if v > 0 then return 1 elseif v < 0 then return -1 end
    return 0
end

-- Horizontal position at which the next bullet to reach the ship's height
-- crosses it; nil if no bullet is on its way down above the ship.
local function streamX(game)
    local p = game.player
    local best, bestT
    for _, b in ipairs(game.bullets) do
        if b.vy > 0 and b.y < p.y then
            local t = (p.y - b.y) / b.vy
            if not bestT or t < bestT then best, bestT = b.x + b.vx * t, t end
        end
    end
    return best
end

local function draw(game, state)
    Floor.draw(game)
    local lg = love.graphics
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, LIMIT_A)
    lg.line(state.minX, 0, state.minX, game.H)
    lg.line(state.maxX, 0, state.maxX, game.H)
    lg.setLineWidth(1)
end

-- Streaming toward `dir`: a slow step whenever the ship is behind a mark
-- moving at STREAM_V, otherwise stay; Pilot.dodge keeps it safe.
local function stream(game, state, inp, ps)
    local p = game.player
    local mark = ps.from + ps.dir * STREAM_V * (game.tick - ps.since)
    local on, back = ps.dir > 0 and "R" or "L", ps.dir > 0 and "L" or "R"
    local prefer = { "stay", "slow" .. on, "slow" .. back, "fast" .. on, "fast" .. back }
    if ps.dir * (mark - p.x) > 0 then prefer[1], prefer[2] = prefer[2], prefer[1] end
    Pilot.dodge(game, inp, { prefer = prefer, minX = state.minX, maxX = state.maxX })
end

local function setPhase(game, ps, phase, target)
    ps.phase, ps.target = phase, target
    ps.from, ps.since = game.player.x, game.tick
end

return {
    id = "cutback", theme = "aimed",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "reversals" },

    setup = function(game, level)
        local e = game:spawn({ shape = "diamond", x = EMITTER.x, y = EMITTER.y,
            move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        return {
            emitter = e, minX = ROOM[level], maxX = Game.W - ROOM[level],
            reversals = 0, lastX = game.player.x, dir = nil, pending = nil,
            pilot = { phase = "stream", dir = 1, from = game.player.x, since = 0 },
        }
    end,

    update = function(game, state)
        local p, tick = game.player, game.tick
        p.x = math.max(state.minX, math.min(state.maxX, p.x))
        Floor.clamp(game)
        if tick >= FIRST and (tick - FIRST) % RATE[game.drill.level] == 0 then
            local dx, dy = p.x - EMITTER.x, p.y - EMITTER.y
            if dx * dx + dy * dy >= SAFE * SAFE then
                game:spawnBullet(EMITTER.x, EMITTER.y, atan2(dy, dx), SPEED[game.drill.level], "aimed")
            end
        end
        state.emitter.warn = tick < FIRST and tick >= FIRST - WARN

        -- Reversals: a change of direction while ahead of the stream starts a
        -- crossing; it counts once the ship is on the stream's other side,
        -- unless a hit or another change of direction comes first.
        local sx = streamX(game)
        if game.justHit then state.pending = nil end
        local d = sign(p.x - state.lastX)
        state.lastX = p.x
        if d ~= 0 and d ~= state.dir then
            state.pending = nil
            if state.dir and sx and sign(p.x - sx) == state.dir then state.pending = state.dir end
            state.dir = d
        end
        if state.pending and sx and sign(p.x - sx) == -state.pending then
            state.reversals = state.reversals + 1
            state.pending = nil
        end
    end,

    metrics = function(game, state)
        return { hits = game.stats.hits, reversals = state.reversals }
    end,

    score = function(m)
        return 100 - HIT_COST * m.hits
    end,

    advice = function(m)
        if m.hits == 0 then return "advice.cutback.clean" end
        if m.reversals < 3 then return "advice.cutback.trapped" end
        return "advice.cutback.gap"
    end,

    pilot = function(game, state, inp)
        local ps, p = state.pilot, game.player
        if ps.phase == "stream" then
            local limit = ps.dir > 0 and state.maxX or state.minX
            if math.abs(limit - p.x) <= TURN then
                setPhase(game, ps, "dash", p.x + ps.dir * math.min(DASH, math.abs(limit - p.x)))
            else
                stream(game, state, inp, ps)
                return
            end
        end
        if ps.phase == "wait" then
            local sx = streamX(game)
            if sx and math.abs(sx - p.x) <= CAUGHT
                and Pilot.pathClear(game, p.x, p.y, -ps.dir * Game.SPEED_TICK, RETURN_T, MARGIN) then
                setPhase(game, ps, "back", p.x - ps.dir * BACK)
            else
                return
            end
        end
        if math.abs(ps.target - p.x) > STOP then
            Pilot.toward(inp, game, ps.target, p.y, SLOW)
        elseif ps.phase == "dash" then
            setPhase(game, ps, "wait", p.x)
        else
            ps.dir = -ps.dir
            setPhase(game, ps, "stream", nil)
        end
    end,

    draw = draw,
}
