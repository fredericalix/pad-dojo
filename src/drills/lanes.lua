-- Safe lanes: one emitter fires a dense, fixed fan. Between its paths are
-- lanes where nothing ever passes: sit in the middle of one and the pattern
-- cannot touch you. Every few seconds the emitter flashes and stops; when
-- the flash ends it re-aims the fan so that one of its paths runs through
-- the ship, and fires again. Wait for the old bullets to pass, then step
-- into the middle of a new lane before the new ones arrive. Measures the
-- hits and the distance travelled beyond one short move per switch.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Gfx = require("src.gfx")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

-- The movement floor keeps the ship at least 260 units below the emitter,
-- so no bullet ever spawns within 150 units of it.
local EMITTER = { x = 240, y = 60 }
local STEP = { 6, 5, 4 }            -- degrees between two paths of the fan
local HALF_WIDTH = 48               -- the fan covers this many degrees each side of straight down
local RATE = { 40, 32, 26 }         -- ticks between two fans
local SPEED = { 150, 180, 210 }     -- units per second
local PERIOD = { 480, 420, 360 }    -- ticks between two switches
local FLASH = 60                    -- before a switch the emitter flashes this long, without firing
local FIRST = 30                    -- tick of the first fan
local HIT_COST = 15
local TRAVEL_FREE, TRAVEL_COST = 80, 0.1    -- free units per switch, points per unit beyond
-- Distance at which a ring bullet touches the ship (the game's rule: 0.75 x
-- the bullet's radius, plus the ship's hit radius). The radius of a ring
-- bullet, 5, is BULLET_R.ring in src/game.lua.
local REACH = 5 * 0.75 + Game.HIT_R
-- Pilot: after a switch, moves (focused) to the nearest lane centre of the
-- new set once the old bullets have passed that spot, or at once if a new
-- bullet would reach the ship first, and stays once within STOP of it.
-- PAD: safety margin around a bullet.
local PAD, LOOK, STOP = 2, 10, 3.5
local MARKER_A, MARKER_H = 0.35, 18 -- level 1: faint ticks on the lane centres

-- Angles (radians) of the paths of a fan rotated by `rot` degrees.
local function paths(level, rot)
    local step, out = STEP[level], {}
    for k = math.ceil((-HALF_WIDTH - rot) / step), math.floor((HALF_WIDTH - rot) / step) do
        out[#out + 1] = math.rad(90 + rot + k * step)
    end
    return out
end

-- x at row y of the line leaving the emitter at angle a.
local function xAt(a, y) return EMITTER.x + (y - EMITTER.y) * math.cos(a) / math.sin(a) end

-- x of the lane centres (midway in angle between two neighbouring paths)
-- at row y, inside the playfield, from left to right.
local function centres(level, rot, y)
    local list, out = paths(level, rot), {}
    for i = #list - 1, 1, -1 do
        local x = xAt((list[i] + list[i + 1]) / 2, y)
        if x >= 10 and x <= Game.W - 10 then out[#out + 1] = x end
    end
    return out
end

-- Rotation (at most half a step) that puts a path through (x, y).
local function aimAt(level, x, y)
    local off = math.deg(atan2(y - EMITTER.y, x - EMITTER.x)) - 90
    local step = STEP[level]
    return off - step * math.floor(off / step + 0.5)
end

-- Ticks until the next switch, or nil if the run ends before it.
local function untilSwitch(game, level)
    local since = game.tick - FIRST
    if since < 0 then return nil end
    local left = PERIOD[level] - since % PERIOD[level]
    if game.tick + left > game.total then return nil end
    return left
end

-- Bullets of `set` (true) or of the other sets (false) that will cross the
-- ship's row within REACH + PAD of x: the time of the first and of the last.
local function crossing(game, x, set, same)
    local p, first, last = game.player, nil, nil
    for _, b in ipairs(game.bullets) do
        if (b.set == set) == same and b.vy > 0 and b.y < p.y + REACH then
            local t = (p.y - b.y) / b.vy
            if math.abs(b.x + b.vx * t - x) < REACH + PAD then
                if not first or t < first then first = t end
                if not last or t > last then last = t end
            end
        end
    end
    return first, last
end

local function fire(game, state, level)
    for _, a in ipairs(paths(level, state.rot)) do
        game:spawnBullet(EMITTER.x, EMITTER.y, a, SPEED[level], "ring")
        game.bullets[#game.bullets].set = state.set
    end
end

-- Rendering only: the movement floor and, at level 1, a faint tick on each
-- lane centre of the current set at the ship's row.
local function draw(game, state)
    Floor.draw(game)
    if game.drill.level ~= 1 then return end
    local lg, p = love.graphics, game.player
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, MARKER_A)
    for _, x in ipairs(centres(1, state.rot, p.y)) do lg.line(x, p.y - MARKER_H, x, p.y + MARKER_H) end
    lg.setLineWidth(1)
end

return {
    id = "lanes", theme = "static",
    duration = { 40, 40, 40 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "travel" },

    setup = function(game, level)
        local e = game:spawn({ shape = "square", x = EMITTER.x, y = EMITTER.y,
            move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        -- The first set puts the start position in the middle of a lane.
        return { emitter = e, set = 0, rot = STEP[level] / 2, since = FIRST, flashing = false,
            switches = 0, pilot = { set = 0, x = game.player.x, there = true } }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick, p = game.drill.level, game.tick, game.player
        if tick < FIRST then return end
        if tick > FIRST and (tick - FIRST) % PERIOD[level] == 0 then
            -- The switch: a path of the new set runs through the ship.
            state.set, state.switches, state.since = state.set + 1, state.switches + 1, tick
            state.rot = aimAt(level, p.x, p.y)
        end
        local left = untilSwitch(game, level)
        state.flashing = left ~= nil and left <= FLASH
        if not state.flashing and (tick - state.since) % RATE[level] == 0 then fire(game, state, level) end
        state.emitter.warn = state.flashing
    end,

    metrics = function(game, state)
        return { hits = game.stats.hits, travel = math.floor(game.stats.travel + 0.5), switches = state.switches }
    end,

    score = function(m)
        return 100 - HIT_COST * m.hits - TRAVEL_COST * math.max(0, m.travel - TRAVEL_FREE * m.switches)
    end,

    advice = function(m)
        if m.hits > 0 then return "advice.lanes.hits" end
        if m.travel > TRAVEL_FREE * m.switches then return "advice.lanes.travel" end
        return "advice.lanes.clean"
    end,

    pilot = function(game, state, inp)
        local ps, p, level = state.pilot, game.player, game.drill.level
        if ps.set ~= state.set then
            -- After the lock: the nearest lane centre of the new set.
            ps.set, ps.x, ps.go, ps.there = state.set, p.x, false, false
            local best = math.huge
            for _, x in ipairs(centres(level, state.rot, p.y)) do
                if math.abs(x - p.x) < best then ps.x, best = x, math.abs(x - p.x) end
            end
        end
        if math.abs(ps.x - p.x) <= STOP then ps.there = true end
        if not ps.go and not ps.there then
            local _, oldLast = crossing(game, ps.x, state.set, false)
            local newFirst = crossing(game, p.x, state.set, true)
            ps.go = not oldLast or (newFirst ~= nil and newFirst < oldLast)
        end
        if ps.go and not ps.there then
            local dir = ps.x > p.x and 1 or -1
            if Pilot.pathClear(game, p.x, p.y, dir * Game.FOCUS_TICK, LOOK, PAD) then
                Pilot.toward(inp, game, ps.x, p.y, math.huge)
                return
            end
        end
        if not Pilot.clear(game, p.x, p.y, LOOK, PAD) then Pilot.dodge(game, inp) end
    end,

    draw = draw,

    centres = centres,
}
