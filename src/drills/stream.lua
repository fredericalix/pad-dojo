-- Streaming: an emitter at the top fires a continuous aimed stream, in
-- spells separated by short pauses. Each bullet goes where the ship was when
-- it left, so drifting slowly and steadily keeps the whole stream trailing
-- just behind the ship, in one tidy line. Measures the hits, the screen
-- pollution and the distance travelled.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Gfx = require("src.gfx")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

local EMITTER = { x = 240, y = 70 }
local RATE = { 7, 6, 5 }            -- ticks between two bullets of a spell
local SPEED = { 200, 240, 280 }     -- units per second
local SPELL, PAUSE = 240, 120       -- ticks of fire, ticks of rest
local FIRST = 90                    -- tick of the first spell
local WARN = 20                     -- the emitter flashes this long before a spell
local SAFE = 150                    -- no bullet spawned closer than this to the ship
local P = { 2.2, 2.2, 2.0 }         -- pollution allowed before it costs points
local HIT_COST, POLLUTION_COST = 15, 20
local CENTRE = Game.W / 2
-- Pilot: during a pause it goes to the next start side (alternating);
-- during a spell it stays put until the stream comes, then steps slowly
-- away from the wall. The sides are 130 units from the walls: nearer to a
-- wall, the line from the centre emitter to the ship slants across up to
-- four pollution columns, even for a perfect stream.
local SIDES = { 130, 350 }
local ARRIVED = 4                   -- close enough to the start side
local NEAR = 16                     -- focused moves this close to it
local MARKER_A = 0.22               -- level 1: faint marker of the start side

-- Ticks since the start of the current fire / rest cycle, or nil before the
-- first spell.
local function cycle(tick)
    local since = tick - FIRST
    if since < 0 then return nil end
    return since % (SPELL + PAUSE)
end

local function firing(tick)
    local c = cycle(tick)
    return c ~= nil and c < SPELL
end

-- Ticks until the next spell starts (0 during a spell).
local function untilSpell(tick)
    local c = cycle(tick)
    if c == nil then return FIRST - tick end
    if c < SPELL then return 0 end
    return SPELL + PAUSE - c
end

local function fire(game)
    local p = game.player
    local dx, dy = p.x - EMITTER.x, p.y - EMITTER.y
    if dx * dx + dy * dy < SAFE * SAFE then return end
    game:spawnBullet(EMITTER.x, EMITTER.y, atan2(dy, dx), SPEED[game.drill.level], "aimed")
end

-- Start side of the next spell (or of the current one).
local function sideOf(state) return SIDES[state.spells % 2 + 1] end

-- Rendering only: the movement floor and, at level 1 between spells, a
-- faint marker of the next start side.
local function draw(game, state)
    Floor.draw(game)
    if game.drill.level ~= 1 or firing(game.tick) then return end
    local lg = love.graphics
    local x = sideOf(state)
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.accent, MARKER_A)
    lg.line(x, 0, x, game.H)
    lg.setLineWidth(1)
end

return {
    id = "stream", theme = "aimed",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "hits", "pollution", "travel" },

    setup = function(game)
        local e = game:spawn({ shape = "diamond", x = EMITTER.x, y = EMITTER.y,
            move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        return { emitter = e, spells = 0 }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local tick = game.tick
        local c = cycle(tick)
        if c ~= nil and c < SPELL and c % RATE[game.drill.level] == 0 then fire(game) end
        if c == SPELL then state.spells = state.spells + 1 end
        local wait = untilSpell(tick)
        state.emitter.warn = wait > 0 and wait <= WARN
    end,

    metrics = function(game)
        local st = game.stats
        local pollution = st.pollutionSum / math.max(1, st.pollutionTicks)
        return { hits = st.hits, pollution = math.floor(10 * pollution + 0.5) / 10,
            travel = math.floor(st.travel + 0.5) }
    end,

    score = function(m, level)
        return 100 - HIT_COST * m.hits - POLLUTION_COST * math.max(0, m.pollution - P[level])
    end,

    advice = function(m, level)
        if m.hits > 0 and m.pollution <= P[level] then return "advice.stream.hits" end
        if m.pollution > P[level] then return "advice.stream.spread" end
        return "advice.stream.clean"
    end,

    pilot = function(game, state, inp)
        local p = game.player
        if not firing(game.tick + 1) then
            local x = sideOf(state)
            if math.abs(x - p.x) <= ARRIVED then return end
            local dir = x > p.x and "R" or "L"
            local back = dir == "R" and "L" or "R"
            local first, second = "fast" .. dir, "slow" .. dir
            if math.abs(x - p.x) <= NEAR then first, second = second, first end
            Pilot.dodge(game, inp, { prefer = { first, second, "stay", "slow" .. back, "fast" .. back },
                horizon = 12, minX = math.min(p.x, x), maxX = math.max(p.x, x) })
            return
        end
        local away = p.x < CENTRE and "R" or "L"
        local wall = away == "R" and "L" or "R"
        Pilot.dodge(game, inp, { prefer = { "stay", "slow" .. away, "slow" .. wall, "fast" .. away, "fast" .. wall } })
    end,

    draw = draw,
}
