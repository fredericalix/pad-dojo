-- Tap dodge: two turrets take turns firing short aimed bursts; every bullet
-- of a burst follows the line aimed at the ship when the first one leaves.
-- One small step per burst lets it pass; a long dash wastes movement.
-- Measures the hits and the distance travelled, against a budget of 16 units
-- per burst fired.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

local TURRETS = { { x = 140, y = 80 }, { x = 340, y = 80 } }
local COUNT = { 3, 4, 5 }           -- bullets per burst
local GAP = 4                       -- ticks between two bullets of a burst
local SPEED = { 220, 270, 320 }     -- units per second
local PERIOD = { 70, 55, 42 }       -- ticks between two bursts
local FIRST = 60                    -- tick of the first burst
local WARN = 12                     -- the next turret flashes this long before its burst
local SAFE = 150                    -- no burst starts closer than this to the ship
local BUDGET = 16                   -- travel allowed per burst fired
local HIT_COST, TRAVEL_COST = 15, 40
local CENTRE = Game.W / 2
-- Pilot: one focused step of about 10 units per burst (aims STEP away and
-- stops within STOP of it), toward the centre when further than FAR from
-- it, otherwise on in the same direction. Longer steps only when the short
-- one would meet a bullet already in flight.
local STEP, STOP, FAR = 12, 3.5, 120
local STEPS = { 1, 2, 3, -1, -2, -3 }   -- multiples of STEP, in order of preference
local LOOK, MARGIN = 160, 2         -- clearance checked at the destination
local MIN_X, MAX_X = 20, Game.W - 20

-- Ticks until the next burst starts (0 on the tick it starts).
local function untilBurst(level, tick)
    local since = tick - FIRST
    if since < 0 then return -since end
    return (PERIOD[level] - since % PERIOD[level]) % PERIOD[level]
end

local function tooClose(game, t)
    local p = game.player
    return (p.x - t.x) ^ 2 + (p.y - t.y) ^ 2 < SAFE * SAFE
end

-- The burst's next bullet; the rest of the burst is dropped if the ship has
-- come too close to the turret.
local function fire(game, state)
    local b = state.burst
    if tooClose(game, b) then
        b.left = 0
        return
    end
    game:spawnBullet(b.x, b.y, b.angle, SPEED[game.drill.level], "aimed")
    b.left, b.at = b.left - 1, game.tick + GAP
end

-- The next turret's burst, on the line aimed at the ship now; skipped when
-- the ship is too close to the turret.
local function startBurst(game, state)
    local t = TURRETS[state.next]
    state.next = 3 - state.next
    if tooClose(game, t) then return end
    local p = game.player
    state.burst = { x = t.x, y = t.y, angle = atan2(p.y - t.y, p.x - t.x), left = COUNT[game.drill.level] }
    state.bursts = state.bursts + 1
    fire(game, state)
end

-- The pilot's next destination when a burst starts: the first step of
-- STEPS whose path and destination stay clear of the bullets in flight;
-- nil (stay) if none is.
local function chooseStep(game, ps)
    local p = game.player
    local pref = ps.dir
    if math.abs(p.x - CENTRE) > FAR then pref = p.x > CENTRE and -1 or 1 end
    for _, k in ipairs(STEPS) do
        local dest = p.x + k * pref * STEP
        local dir = k > 0 and pref or -pref
        local speed = math.abs(k) == 1 and Game.FOCUS_TICK or Game.SPEED_TICK
        local ticks = math.ceil(math.abs(k) * STEP / speed)
        if dest >= MIN_X and dest <= MAX_X
            and Pilot.pathClear(game, p.x, p.y, dir * speed, ticks, MARGIN)
            and Pilot.clear(game, dest, p.y, LOOK, MARGIN) then
            ps.dir = dir
            return dest
        end
    end
    return nil
end

local function emitter(game, t)
    return game:spawn({ shape = "diamond", x = t.x, y = t.y, move = { kind = "straight", vx = 0, vy = 0 },
        invincible = true })
end

return {
    id = "tapdodge", theme = "aimed",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "travel" },

    setup = function(game)
        return {
            turrets = { emitter(game, TURRETS[1]), emitter(game, TURRETS[2]) },
            next = 1, bursts = 0, burst = nil,
            pilot = { seen = 0, dir = 1, target = nil },
        }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick = game.drill.level, game.tick
        local wait = untilBurst(level, tick)
        if wait == 0 then startBurst(game, state) end
        local b = state.burst
        if b and b.left > 0 and tick >= b.at then fire(game, state) end
        -- The turret about to fire flashes.
        for i, e in ipairs(state.turrets) do e.warn = i == state.next and wait > 0 and wait <= WARN end
    end,

    metrics = function(game, state)
        return { hits = game.stats.hits, travel = math.floor(game.stats.travel + 0.5), bursts = state.bursts }
    end,

    score = function(m)
        local budget = BUDGET * math.max(1, m.bursts)
        return 100 - HIT_COST * m.hits - TRAVEL_COST * math.max(0, m.travel - budget) / budget
    end,

    advice = function(m)
        if m.hits > 0 then return "advice.tapdodge.hits" end
        if m.travel > BUDGET * math.max(1, m.bursts) then return "advice.tapdodge.travel" end
        return "advice.tapdodge.clean"
    end,

    -- One step per burst, decided when the burst starts.
    pilot = function(game, state, inp)
        local ps, p = state.pilot, game.player
        if ps.seen ~= state.bursts then
            ps.seen = state.bursts
            ps.target = chooseStep(game, ps)
        end
        if ps.target and math.abs(ps.target - p.x) > STOP then
            Pilot.toward(inp, game, ps.target, p.y, STEP + 2)
        end
    end,

    draw = Floor.draw,
}
