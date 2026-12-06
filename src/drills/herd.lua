-- Herding: two emitters in the top corners take turns firing wide aimed
-- volleys (three 5-way fans). Wherever the ship is when a volley leaves,
-- that is where the volley goes: bait every volley on the same side and
-- sidestep its middle bullet there, so the bullets pile up on that side and
-- the other side stays open. Measures the hits and the screen pollution.
local Pilot = require("src.pilot")
local Gfx = require("src.gfx")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

local EMITTERS = { { x = 60, y = 60 }, { x = 420, y = 60 } }
local FANS, FAN_GAP, WAYS = 3, 6, 5 -- fans per volley, ticks between them, bullets per fan
local SPREAD = { 50, 60, 70 }       -- total angle of a fan, degrees
local SPEED = { 170, 200, 230 }     -- units per second
local PERIOD = { 80, 65, 50 }       -- ticks between two volleys
local FIRST = 60                    -- tick of the first volley
local WARN = 15                     -- the next emitter flashes this long before its volley
local SAFE = 150                    -- no fan spawned closer than this to the ship
local P = { 5.9, 6.0, 6.7 }         -- pollution allowed: the pilot's (5.4, 5.5, 6.2) plus 0.5
local HIT_COST, POLLUTION_COST = 15, 15
local MARKER_A = 0.22               -- level 1: faint marker of the bait side
-- Pilot: keeps baiting the volleys near the left wall, sidestepping their
-- middle bullets and drifting back to BAIT when the way is clear.
local BAIT = 30
local HOME = 3                      -- close enough to BAIT
local TOWARD = { R = { "slowR", "stay", "slowL", "fastR", "fastL" }, L = { "slowL", "stay", "slowR", "fastL", "fastR" } }

-- Ticks until the next volley starts (0 on the tick it starts).
local function untilVolley(level, tick)
    local since = tick - FIRST
    if since < 0 then return -since end
    return (PERIOD[level] - since % PERIOD[level]) % PERIOD[level]
end

-- One fan from emitter `e`, its middle bullet aimed at the ship.
local function fan(game, e)
    local p = game.player
    local dx, dy = p.x - e.x, p.y - e.y
    if dx * dx + dy * dy < SAFE * SAFE then return end
    local level = game.drill.level
    local aim, spread = atan2(dy, dx), math.rad(SPREAD[level])
    for i = 0, WAYS - 1 do
        game:spawnBullet(e.x, e.y, aim + spread * (i / (WAYS - 1) - 0.5), SPEED[level], "fan")
    end
end

-- Rendering only: the movement floor and, at level 1, a faint marker of
-- the bait side.
local function draw(game, state)
    Floor.draw(game)
    if game.drill.level ~= 1 then return end
    local lg = love.graphics
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, MARKER_A)
    lg.line(BAIT, 0, BAIT, game.H)
    lg.setLineWidth(1)
end

return {
    id = "herd", theme = "aimed",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "pollution" },

    setup = function(game)
        local emitters = {}
        for i, e in ipairs(EMITTERS) do
            emitters[i] = game:spawn({ shape = "diamond", x = e.x, y = e.y,
                move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        end
        return { emitters = emitters, next = 1, volley = nil, volleys = 0, pilot = {} }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick = game.drill.level, game.tick
        local wait = untilVolley(level, tick)
        if wait == 0 then
            state.volley = { e = EMITTERS[state.next], left = FANS, at = tick }
            state.next = 3 - state.next
            state.volleys = state.volleys + 1
        end
        local v = state.volley
        if v and v.left > 0 and tick >= v.at then
            fan(game, v.e)
            v.left, v.at = v.left - 1, tick + FAN_GAP
        end
        for i, e in ipairs(state.emitters) do e.warn = i == state.next and wait > 0 and wait <= WARN end
    end,

    metrics = function(game)
        local st = game.stats
        local pollution = st.pollutionSum / math.max(1, st.pollutionTicks)
        return { hits = st.hits, pollution = math.floor(10 * pollution + 0.5) / 10 }
    end,

    score = function(m, level)
        return 100 - HIT_COST * m.hits - POLLUTION_COST * math.max(0, m.pollution - P[level])
    end,

    advice = function(m, level)
        if m.pollution > P[level] then return "advice.herd.spread" end
        if m.hits > 0 then return "advice.herd.hits" end
        return "advice.herd.clean"
    end,

    pilot = function(game, state, inp)
        local x = game.player.x
        local prefer
        if x < BAIT - HOME then prefer = TOWARD.R elseif x > BAIT + HOME then prefer = TOWARD.L end
        Pilot.dodge(game, inp, { prefer = prefer })
    end,

    draw = draw,
}
