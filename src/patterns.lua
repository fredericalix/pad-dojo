-- Bullet patterns and wave schedule.
-- Three families: aimed shots, radial rings, continuous fan streams.
-- All randomness is drawn once, at the start of the session, from the seed:
-- the schedule never depends on what the player does.
local Patterns = {}

local PI = math.pi
local atan2 = math.atan2 or math.atan

-- Difficulty affects bullet speed, bullet density (tables below) and the
-- interval between two waves.
Patterns.DIFFICULTY = {
    { speed = 0.75, gap = 3.8 },   -- easy
    { speed = 1.00, gap = 3.0 },   -- normal
    { speed = 1.30, gap = 2.3 },   -- hard
}

-- Durations in ticks (1/60 s), speeds in units per second, angles in radians.
local AIMED = {
    { interval = 120, burst = 2, gap = 7, ways = 1, spread = 0,   speed = 165 },
    { interval = 90,  burst = 3, gap = 6, ways = 1, spread = 0,   speed = 165 },
    { interval = 66,  burst = 3, gap = 5, ways = 3, spread = 0.5, speed = 165 },
}
local RING = {
    { interval = 100, count = 10, speed = 105 },
    { interval = 72,  count = 14, speed = 105 },
    { interval = 52,  count = 20, speed = 105 },
}
local FAN = {
    { rate = 13, ways = 3, arc = 0.8, sweep = 0.6, freq = 0.030, on = 140, off = 70, speed = 150 },
    { rate = 9,  ways = 4, arc = 0.9, sweep = 0.7, freq = 0.035, on = 150, off = 60, speed = 150 },
    { rate = 6,  ways = 5, arc = 1.0, sweep = 0.8, freq = 0.040, on = 160, off = 50, speed = 150 },
}

----------------------------------------------------------------------------
-- Emitters
----------------------------------------------------------------------------

-- Creates the state of an emitter. `phase` delays the first shot (aimed
-- shots) or sets the starting angle (rings, fans).
function Patterns.emitter(kind, level, phase)
    local mult = Patterns.DIFFICULTY[level].speed
    local src = (kind == "aimed" and AIMED or kind == "ring" and RING or FAN)[level]
    local em = { kind = kind, t = 0, phase = phase }
    for k, v in pairs(src) do em[k] = v end
    em.speed = em.speed * mult
    if kind == "aimed" then
        em.t = em.interval - 20 - (phase % 40)
        em.left, em.wait, em.lock = 0, 0, PI / 2
    elseif kind == "ring" then
        em.t = math.floor(em.interval / 2)
        em.twist = PI / em.count
    end
    return em
end

-- Fires `ways` bullets spread over the arc `arc` around `center`.
local function volley(game, x, y, center, ways, arc, speed, kind)
    if ways <= 1 then
        game:spawnBullet(x, y, center, speed, kind)
        return
    end
    for i = 0, ways - 1 do
        game:spawnBullet(x, y, center - arc / 2 + arc * i / (ways - 1), speed, kind)
    end
end

-- Advances the emitter by one tick. Called while the enemy is in firing position.
function Patterns.update(em, e, game)
    em.t = em.t + 1
    if em.kind == "aimed" then
        -- Aimed burst: the angle is locked on the player when the burst starts.
        if em.left > 0 then
            em.wait = em.wait - 1
            if em.wait <= 0 then
                volley(game, e.x, e.y, em.lock, em.ways, em.spread, em.speed, "aimed")
                em.left = em.left - 1
                em.wait = em.gap
            end
        elseif em.t >= em.interval then
            em.t = 0
            em.lock = atan2(game.player.y - e.y, game.player.x - e.x)
            em.left, em.wait = em.burst, 0
        end
    elseif em.kind == "ring" then
        -- Radial ring: each ring is offset by half a step from the previous one.
        if em.t >= em.interval then
            em.t = 0
            for i = 0, em.count - 1 do
                game:spawnBullet(e.x, e.y, em.phase + i * 2 * PI / em.count, em.speed, "ring")
            end
            em.phase = em.phase + em.twist
        end
    else
        -- Fan stream: continuous fire whose axis sweeps from left to right.
        local cycle = em.t % (em.on + em.off)
        if cycle < em.on and em.t % em.rate == 0 then
            local center = PI / 2 + math.sin(em.t * em.freq + em.phase) * em.sweep
            volley(game, e.x, e.y, center, em.ways, em.arc, em.speed, "fan")
        end
    end
end

----------------------------------------------------------------------------
-- Wave schedule
----------------------------------------------------------------------------

-- Builds the full spawn list of a session. The same seed and the same
-- difficulty always give the same list; a 60 s session is the exact start of
-- the matching 120 s session.
function Patterns.schedule(seed, level, duration)
    local rng = love.math.newRandomGenerator(seed)
    local D = Patterns.DIFFICULTY[level]
    local events = {}

    local function add(time, shape, x, move, kind, phase)
        events[#events + 1] = {
            tick = math.floor(time * 60), order = #events + 1,
            shape = shape, x = x, move = move, kind = kind, phase = phase,
        }
    end

    local function drift(amp, phase)
        return { kind = "drift", vy = 70, amp = amp, freq = 0.03, phase = phase }
    end

    -- The first three waves cover the three families, in a random order.
    local first = { 1, 2, 3 }
    for i = 3, 2, -1 do
        local j = rng:random(1, i)
        first[i], first[j] = first[j], first[i]
    end

    local t, n = 1.5, 0
    while t < duration - 3 do
        n = n + 1
        local family = first[n] or rng:random(1, 4)
        if family == 1 then
            -- Squadron of squares: aimed shots.
            local count = rng:random(3, 5)
            local side = (rng:random(0, 1) == 0) and -1 or 1
            local cx = rng:random(150, 330)
            local amp = rng:random(20, 45)
            local phase = rng:random() * 2 * PI
            for i = 1, count do
                local x = cx + side * (i - (count + 1) / 2) * 46
                add(t + (i - 1) * 0.35, "square", x, drift(amp, phase + i * 0.5), "aimed", i * 17)
            end
        elseif family == 2 then
            -- One or two diamonds: radial rings.
            local count = rng:random(1, 2)
            local y = rng:random(110, 180)
            local phase = rng:random() * 2 * PI
            if count == 1 then
                add(t, "diamond", rng:random(110, 370), { kind = "park", y = y, hold = 300 }, "ring", phase)
            else
                add(t, "diamond", 120 + rng:random(-30, 30), { kind = "park", y = y, hold = 300 }, "ring", phase)
                add(t + 0.5, "diamond", 360 + rng:random(-30, 30), { kind = "park", y = y + 30, hold = 300 }, "ring", phase + 0.4)
            end
        elseif family == 3 then
            -- Big square: continuous fan stream.
            local x = rng:random(130, 350)
            local y = rng:random(90, 130)
            add(t, "big", x, { kind = "park", y = y, hold = 380 }, "fan", rng:random() * 2 * PI)
        else
            -- Mixed wave: a diamond in the centre, a square on each side.
            local phase = rng:random() * 2 * PI
            local x = rng:random(180, 300)
            local y = rng:random(120, 170)
            add(t, "diamond", x, { kind = "park", y = y, hold = 300 }, "ring", phase)
            add(t + 0.4, "square", 60 + rng:random(0, 40), drift(25, phase), "aimed", 5)
            add(t + 0.8, "square", 420 - rng:random(0, 40), drift(25, phase + PI), "aimed", 25)
        end
        t = t + D.gap * (0.85 + 0.3 * rng:random())
    end

    table.sort(events, function(a, b)
        if a.tick ~= b.tick then return a.tick < b.tick end
        return a.order < b.order
    end)
    return events
end

return Patterns
