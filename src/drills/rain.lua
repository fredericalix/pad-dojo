-- Rain: five emitters along the top drop small groups of bullets at
-- random, at slightly random angles and speeds. Nothing is aimed and
-- nothing repeats: read the bullets while they are still high, pick the gap
-- that stays open and move early and calmly, instead of jerking away at the
-- last moment into the next group. Measures the hits.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Floor = require("src.drills.floor")

-- The movement floor keeps the ship at least 280 units below the emitters,
-- so no bullet ever spawns within 150 units of it.
local EMITTERS = { 60, 150, 240, 330, 420 }
local EMITTER_Y = 40
local RATE = { 6, 4, 3 }                    -- ticks between two groups
-- A group: GROUP bullets GROUP_GAP degrees apart. Single bullets are too
-- easy to sidestep at the last moment for reading ahead to pay.
local GROUP, GROUP_GAP = 3, 6
local CONE = { 25, 30, 35 }                 -- degrees either side of straight down (the group's centre)
local SPEED = { { 120, 180 }, { 140, 220 }, { 160, 260 } }  -- units per second, uniform
local HIT_COST = 12
-- Pilot: Pilot.dodge over HORIZON ticks, preferring the choices that bring
-- the ship nearest to the centre after LEAD ticks.
local HORIZON, LEAD = 50, 4
local CHOICES = { stay = 0, slowL = -Game.FOCUS_TICK, slowR = Game.FOCUS_TICK,
    fastL = -Game.SPEED_TICK, fastR = Game.SPEED_TICK }
local NAMES = { "stay", "slowL", "slowR", "fastL", "fastR" }

-- Choices ordered by the distance to the centre they lead to (ties in the
-- order of NAMES).
local function preferences(x)
    local list = {}
    for i, name in ipairs(NAMES) do
        list[i] = { name = name, d = math.abs(x + CHOICES[name] * LEAD - Game.W / 2), i = i }
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        return a.i < b.i
    end)
    local out = {}
    for i, c in ipairs(list) do out[i] = c.name end
    return out
end

return {
    id = "rain", theme = "reading",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = true,
    shown = { "hits" },

    setup = function(game, level, rng)
        for _, x in ipairs(EMITTERS) do
            game:spawn({ shape = "square", x = x, y = EMITTER_Y,
                move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        end
        return { rng = rng }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, rng = game.drill.level, state.rng
        if (game.tick - 1) % RATE[level] ~= 0 then return end
        local x = EMITTERS[rng:random(1, #EMITTERS)]
        local angle = math.pi / 2 + math.rad(CONE[level]) * (2 * rng:random() - 1)
        local lo, hi = SPEED[level][1], SPEED[level][2]
        local speed = lo + (hi - lo) * rng:random()
        for k = 1, GROUP do
            game:spawnBullet(x, EMITTER_Y, angle + math.rad(GROUP_GAP * (k - (GROUP + 1) / 2)), speed, "ring")
        end
    end,

    metrics = function(game)
        return { hits = game.stats.hits }
    end,

    score = function(m)
        return 100 - HIT_COST * m.hits
    end,

    advice = function(m)
        if m.hits == 0 then return "advice.rain.clean" end
        if m.hits <= 2 then return "advice.rain.few" end
        return "advice.rain.read"
    end,

    pilot = function(game, state, inp)
        Pilot.dodge(game, inp, { horizon = HORIZON, prefer = preferences(game.player.x) })
    end,

    draw = function(game) Floor.draw(game) end,
}
