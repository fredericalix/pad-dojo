-- Focus switch: rows of static bullets fall, each with one gap. The gaps
-- alternate: a wide one far from the previous gap (cross at full speed),
-- then a narrow one close to it (slip in with focus). Measures the hits and
-- the grazes. A gap's width is the distance between the centres of the two
-- bullets that border it.
local Pilot = require("src.pilot")

local SPEED = { 110, 140, 170 }     -- fall speed of the rows, units per second
local PERIOD = { 110, 95, 80 }      -- ticks between two rows
local NARROW = { 34, 28, 22 }       -- narrow gap width per level
local WIDE = 70                     -- wide gap width
local SPACING = 16                  -- distance between two bullets of a row
local WIDE_MIN, WIDE_MAX = 160, 240 -- distance of a wide gap from the previous gap
local NARROW_MAX = 40               -- distance of a narrow gap from the previous gap
local MIN_X, MAX_X = 40, 440        -- range of the gap centres
local ROW_Y = -8                    -- rows appear just above the field
local HIT_COST = 12
local PILOT_SLOW = 30               -- the pilot focuses this close to the gap
local PAST = 8                      -- a row is behind the ship this far below it

local function clamp(v) return math.max(MIN_X, math.min(MAX_X, v)) end

-- Centre of the next gap, from the previous one.
local function nextGap(state, prev, narrow)
    local rng = state.rng
    if narrow then return clamp(prev + rng:random(-NARROW_MAX, NARROW_MAX)) end
    local d = rng:random(WIDE_MIN, WIDE_MAX)
    local room = { [-1] = prev - MIN_X, [1] = MAX_X - prev }
    local dir = rng:random(0, 1) == 0 and -1 or 1
    if room[dir] < d then
        if room[-dir] >= d then
            dir = -dir
        else
            -- Neither side fits d: the roomier side, at least 200 away.
            dir = room[-1] > room[1] and -1 or 1
            d = room[dir]
        end
    end
    return prev + dir * d
end

local function spawnRow(game, state)
    local narrow = state.nextNarrow
    local level = game.drill.level
    local gap = nextGap(state, state.lastGap, narrow)
    local half = (narrow and NARROW[level] or WIDE) / 2
    local speed = SPEED[level]
    for x = gap - half, -SPACING, -SPACING do game:spawnBullet(x, ROW_Y, math.pi / 2, speed, "ring") end
    for x = gap + half, game.W + SPACING, SPACING do game:spawnBullet(x, ROW_Y, math.pi / 2, speed, "ring") end
    state.rows[#state.rows + 1] = { gap = gap, narrow = narrow, tick = game.tick, vy = speed / 60 }
    state.lastGap, state.nextNarrow = gap, not narrow
end

-- Current height of a row's bullets. In drill mode bullets move before the
-- drill's update, so this holds both in update and in the pilot (between
-- two steps); the row's first move comes on the tick after it is spawned.
local function rowY(game, row) return ROW_Y + row.vy * (game.tick - row.tick) end

return {
    id = "focus", theme = "control",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "graze" },

    setup = function(game, level, rng)
        return { rng = rng, rows = {}, lastGap = game.player.x, nextNarrow = false, narrowHits = 0, wideHits = 0 }
    end,

    update = function(game, state)
        if (game.tick - 1) % PERIOD[game.drill.level] == 0 then spawnRow(game, state) end
        local rows = state.rows
        -- The hit comes from the row nearest to the ship.
        if game.justHit then
            local best, bestD
            for _, row in ipairs(rows) do
                local d = math.abs(rowY(game, row) - game.player.y)
                if not bestD or d < bestD then best, bestD = row, d end
            end
            if best and best.narrow then
                state.narrowHits = state.narrowHits + 1
            else
                state.wideHits = state.wideHits + 1
            end
        end
        while rows[1] and rowY(game, rows[1]) > game.H + 20 do table.remove(rows, 1) end
    end,

    metrics = function(game, state)
        return { hits = game.stats.hits, graze = game.stats.graze,
            narrowHits = state.narrowHits, wideHits = state.wideHits }
    end,

    score = function(m)
        return 100 - HIT_COST * m.hits
    end,

    advice = function(m)
        if m.hits == 0 then return "advice.focus.clean" end
        if m.narrowHits >= m.wideHits then return "advice.focus.narrow" end
        return "advice.focus.wide"
    end,

    -- Lines up with the gap of the lowest row still above the ship: full
    -- speed while far, focus within PILOT_SLOW.
    pilot = function(game, state, inp)
        local p, target, ty = game.player, nil, nil
        for _, row in ipairs(state.rows) do
            local y = rowY(game, row)
            if y < p.y + PAST and (not ty or y > ty) then target, ty = row, y end
        end
        if target then Pilot.toward(inp, game, target.gap, p.y, PILOT_SLOW) end
    end,
}
