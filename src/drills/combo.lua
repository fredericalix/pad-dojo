-- Static and aimed together: two emitters fire fixed fans whose paths fence
-- off lanes, while a third fires single aimed shots at the ship. Stay in
-- your lane and dodge each aimed shot with a small step inside it: a long
-- dash runs into the fans. Measures the hits and the distance travelled
-- against a budget per aimed shot.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

-- The movement floor keeps the ship at least 250 units below the emitters,
-- so no bullet ever spawns within 150 units of it.
local STATIC = { { x = 140, y = 70 }, { x = 340, y = 70 } }
local OFFSETS = { -30, -15, 0, 15, 30 }     -- degrees from straight down: the 5-way fan
local STATIC_RATE = 30                      -- ticks between two fans
local STATIC_SPEED = { 150, 170, 190 }      -- units per second
local AIMED = { x = 240, y = 60 }
local AIMED_RATE = { 50, 40, 30 }           -- ticks between two aimed shots
local AIMED_SPEED = { 230, 260, 290 }
local AIMED_FIRST = 60                      -- tick of the first aimed shot
local WARN = 20                             -- the aimed emitter flashes this long before it starts
local HIT_COST = 15
local BUDGET, TRAVEL_COST = 14, 40          -- units per aimed shot; points for a whole budget over
-- Distance at which a fan bullet touches the ship (the game's rule: 0.75 x
-- the fan bullet's radius of 4, plus the ship's hit radius).
local REACH = 4 * 0.75 + Game.HIT_R
local PAD = 4                               -- the pilot keeps this far inside its lane

-- Horizontal span of the lane holding (or nearest to) x at row y: between
-- the static paths crossing that row, each widened by REACH + PAD.
local function laneAt(x, y)
    local walls = {}
    for _, e in ipairs(STATIC) do
        for _, deg in ipairs(OFFSETS) do
            walls[#walls + 1] = e.x + (y - e.y) * math.tan(math.rad(deg))
        end
    end
    table.sort(walls)
    local left, right = 10, Game.W - 10
    for _, w in ipairs(walls) do
        if w <= x then left = math.max(left, w + REACH + PAD) end
        if w > x then right = math.min(right, w - REACH - PAD) end
    end
    return left, right
end

return {
    id = "combo", theme = "static",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "travel" },

    setup = function(game)
        local function still(x, y, shape)
            return game:spawn({ shape = shape, x = x, y = y,
                move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        end
        for _, e in ipairs(STATIC) do still(e.x, e.y, "square") end
        local p = game.player
        local minX, maxX = laneAt(p.x, p.y)
        return { aimer = still(AIMED.x, AIMED.y, "diamond"), shots = 0, minX = minX, maxX = maxX, side = "L" }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick, p = game.drill.level, game.tick, game.player
        if (tick - 1) % STATIC_RATE == 0 then
            for _, e in ipairs(STATIC) do
                for _, deg in ipairs(OFFSETS) do
                    game:spawnBullet(e.x, e.y, math.rad(90 + deg), STATIC_SPEED[level], "fan")
                end
            end
        end
        if tick >= AIMED_FIRST and (tick - AIMED_FIRST) % AIMED_RATE[level] == 0 then
            game:spawnBullet(AIMED.x, AIMED.y, atan2(p.y - AIMED.y, p.x - AIMED.x), AIMED_SPEED[level], "aimed")
            state.shots = state.shots + 1
        end
        state.aimer.warn = tick < AIMED_FIRST and tick >= AIMED_FIRST - WARN
    end,

    metrics = function(game, state)
        return { hits = game.stats.hits, travel = math.floor(game.stats.travel + 0.5), shots = state.shots }
    end,

    score = function(m)
        local budget = BUDGET * math.max(1, m.shots)
        return 100 - HIT_COST * m.hits - TRAVEL_COST * math.max(0, m.travel - budget) / budget
    end,

    advice = function(m)
        local over = m.travel > BUDGET * math.max(1, m.shots)
        if m.hits > 0 and over then return "advice.combo.dash" end
        if m.hits > 0 then return "advice.combo.hits" end
        if over then return "advice.combo.travel" end
        return "advice.combo.clean"
    end,

    -- Pilot.dodge inside the starting lane, keeping the side of its last
    -- step first so that it does not swing back across a shot's path.
    pilot = function(game, state, inp)
        local on = state.side
        local back = on == "L" and "R" or "L"
        local choice = Pilot.dodge(game, inp, { minX = state.minX, maxX = state.maxX,
            prefer = { "stay", "slow" .. on, "slow" .. back, "fast" .. on, "fast" .. back } })
        if choice ~= "stay" then state.side = choice:sub(-1) end
    end,

    draw = function(game) Floor.draw(game) end,

    laneAt = laneAt,
}
