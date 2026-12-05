-- Autopilot helpers shared by the drills' pilots (tuning and the ghost
-- demonstration). They read the game and fill `inp` only; they never change
-- the game. Bullets are extrapolated linearly from their current velocity.
local Game = require("src.game")

local Pilot = {}

local STOP_WITHIN = 1.2     -- units: close enough, no input on that axis
local SLOW_WITHIN = 14      -- default distance under which focus is held

local function sign(v)
    if v > 0 then return 1 elseif v < 0 then return -1 end
    return 0
end

-- Sets inp.dx, inp.dy toward (tx, ty), and inp.focus when the remaining
-- distance on a moving axis is under `slowWithin`.
function Pilot.toward(inp, game, tx, ty, slowWithin)
    slowWithin = slowWithin or SLOW_WITHIN
    local p = game.player
    local ex, ey = tx - p.x, ty - p.y
    inp.dx = math.abs(ex) > STOP_WITHIN and sign(ex) or 0
    inp.dy = math.abs(ey) > STOP_WITHIN and sign(ey) or 0
    inp.focus = (inp.dx ~= 0 and math.abs(ex) < slowWithin) or (inp.dy ~= 0 and math.abs(ey) < slowWithin)
end

-- Earliest time in [t0, t1] (ticks from now) at which a bullet comes within
-- `reach` of a ship at (sx, sy) at time t0 moving `vx` per tick; nil if never.
local function contact(b, reach, sx, sy, vx, t0, t1)
    -- Relative position at t0 and relative velocity.
    local rx, ry = b.x + b.vx * t0 - sx, b.y + b.vy * t0 - sy
    local ux, uy = b.vx - vx, b.vy
    local c = rx * rx + ry * ry - reach * reach
    if c <= 0 then return t0 end
    local a = ux * ux + uy * uy
    local half = rx * ux + ry * uy
    if a == 0 or half >= 0 then return nil end      -- not getting closer
    local disc = half * half - a * c
    if disc < 0 then return nil end
    local t = t0 + (-half - math.sqrt(disc)) / a
    if t <= t1 then return t end
    return nil
end

-- Earliest collision time of a ship starting at (x, y) and moving `vx` per
-- tick, stopped at minX / maxX, with any bullet during `ticks`; nil if clear.
local function firstContact(game, x, y, vx, ticks, margin, minX, maxX)
    -- The ship moves until it reaches a bound (time tb), then stays there.
    -- A ship already past a bound stays where it is.
    local tb, xb = ticks, x + vx * ticks
    if vx < 0 and minX and xb < minX then
        xb = math.min(x, minX)
        tb = (xb - x) / vx
    elseif vx > 0 and maxX and xb > maxX then
        xb = math.max(x, maxX)
        tb = (xb - x) / vx
    end
    local first
    for _, b in ipairs(game.bullets) do
        local reach = b.r + Game.HIT_R + margin
        local t = contact(b, reach, x, y, vx, 0, tb)
        if not t and tb < ticks then t = contact(b, reach, xb, y, 0, tb, ticks) end
        if t and (not first or t < first) then first = t end
    end
    return first
end

-- True when no bullet comes within `bullet.r + Game.HIT_R + margin` of
-- (x, y) during the next `ticks` ticks.
function Pilot.clear(game, x, y, ticks, margin)
    return firstContact(game, x, y, 0, ticks, margin or 0) == nil
end

-- Same as Pilot.clear for a ship moving `vx` units per tick.
function Pilot.pathClear(game, x, y, vx, ticks, margin)
    return firstContact(game, x, y, vx, ticks, margin or 0) == nil
end

-- Horizontal dodge choices: input and speed per tick.
local CHOICES = {
    stay  = { dx = 0, focus = nil },
    slowL = { dx = -1, focus = true },
    slowR = { dx = 1, focus = true },
    fastL = { dx = -1, focus = false },
    fastR = { dx = 1, focus = false },
}
local PREFER = { "stay", "slowL", "slowR", "fastL", "fastR" }

-- Picks the first choice of `opts.prefer` whose path (stopped at
-- opts.minX..opts.maxX) stays clear for `opts.horizon` ticks with
-- `opts.margin`; if none is clear, the one whose collision comes last. Sets
-- inp.dx (and inp.focus, except for "stay") and returns the choice's name.
-- Defaults: horizon 40, margin 3, the playfield's horizontal bounds.
function Pilot.dodge(game, inp, opts)
    opts = opts or {}
    local horizon, margin = opts.horizon or 40, opts.margin or 3
    local minX, maxX = opts.minX or 10, opts.maxX or Game.W - 10
    local p = game.player
    local best, bestT
    for _, name in ipairs(opts.prefer or PREFER) do
        local ch = CHOICES[name]
        local speed = ch.focus and Game.FOCUS_TICK or Game.SPEED_TICK
        local t = firstContact(game, p.x, p.y, ch.dx * speed, horizon, margin, minX, maxX)
        if not t then
            best = name
            break
        end
        if not bestT or t > bestT then best, bestT = name, t end
    end
    local ch = CHOICES[best]
    inp.dx = ch.dx
    if ch.focus ~= nil then inp.focus = ch.focus end
    return best
end

return Pilot
