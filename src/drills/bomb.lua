-- Reflex bomb ("bomb, don't die"): unlimited bombs. An emitter fires single
-- aimed shots to dodge. Every few seconds a warning line flashes at the top,
-- then a full-width wall of bullets falls. Some walls have one gap near the
-- ship: walk through it. Others have none: bomb, the moment you see there is
-- no way out. Measures the walls handled well (closed walls bombed, open
-- walls passed through), the walls met, the wasted bombs and the hits.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Gfx = require("src.gfx")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

-- The movement floor keeps the ship at least 260 units below the emitter and
-- 300 below the walls' row, so no bullet ever spawns within 150 units of it.
local EMITTER = { x = 240, y = 60 }
local SHOT_RATE, SHOT_SPEED = 50, 220   -- ticks between two aimed shots; units per second
local SHOT_FIRST, SHOT_WARN = 40, 20    -- tick of the first aimed shot; the emitter flashes this long before it
local WALL_Y = 12                       -- row of the warning line, where the walls appear
local PERIOD = { 300, 240, 190 }        -- ticks between two walls, give or take JITTER
local JITTER = 30
local FIRST_WARN = 60                   -- tick of the first warning
local WARN = { 48, 40, 32 }             -- the warning line flashes this long, then the wall falls
local SPEED = { 300, 340, 380 }         -- units per second
local SPACING = 9                       -- distance between two bullets of a wall
local GAP = { 70, 60, 50 }              -- width of an open wall's gap (between the centres of its border bullets)
local GAP_DIST = { 40, 150 }            -- distance of the gap's centre from the ship's x when the wall appears
local MIN_X, MAX_X = 40, 440            -- range of the gaps' centres
local WASTE_COST, HIT_COST = 10, 10
-- Distance at which a wall bullet touches the ship (the game's rule: 0.75 x
-- the ring bullet's radius of 5, plus the ship's hit radius).
local REACH = 5 * 0.75 + Game.HIT_R
local GONE = Game.H + 20                -- bullets below this row are culled
-- Pilot: bombs a closed wall once it is below BOMB_Y; goes to an open
-- wall's gap at full speed, focused for the last SLOW units.
local BOMB_Y, SLOW, STOP, LOOK, MARGIN = 250, 10, 3.5, 10, 2
local AHEAD = 40                        -- between walls the pilot steps aside from an aimed shot this early
local LINE_A, LINE_W = 0.75, 3

-- Current row of a wall. In drill mode bullets move before the drill's
-- update; a wall's first move comes on the tick after it is spawned.
local function wallY(game, w) return WALL_Y + w.vy * (game.tick - w.tick) end

-- Half-width of the band of an open wall's gap where the ship is safe.
local function safeHalf(level) return GAP[level] / 2 - REACH end

-- Kinds come in shuffled pairs (one open, one closed): never more than two
-- of a kind in a row, and as many of each, give or take one.
local function nextKind(state)
    if #state.bag == 0 then
        local first = state.rng:random(0, 1) == 0
        state.bag = { first and "open" or "closed", first and "closed" or "open" }
    end
    return table.remove(state.bag, 1)
end

-- Centre of an open wall's gap: GAP_DIST from the ship, on a random side
-- that fits in MIN_X..MAX_X.
local function gapX(state, px)
    local rng = state.rng
    local d = rng:random(GAP_DIST[1], GAP_DIST[2])
    local dir = rng:random(0, 1) == 0 and -1 or 1
    if px + dir * d < MIN_X or px + dir * d > MAX_X then dir = -dir end
    return px + dir * d
end

local function spawnWall(game, state, level)
    local w = { tick = game.tick, vy = SPEED[level] / 60, kind = nextKind(state), id = state.walls + 1 }
    local function bullet(x)
        game:spawnBullet(x, WALL_Y, math.pi / 2, SPEED[level], "ring")
        game.bullets[#game.bullets].wall = w.id
    end
    if w.kind == "open" then
        w.gap = gapX(state, game.player.x)
        local half = GAP[level] / 2
        for x = w.gap - half, -SPACING, -SPACING do bullet(x) end
        for x = w.gap + half, Game.W + SPACING, SPACING do bullet(x) end
    else
        for x = SPACING / 2, Game.W, SPACING do bullet(x) end
    end
    state.walls = state.walls + 1
    state.list[#state.list + 1] = w
    state.wall = w
end

-- Walls still on screen (not cleared by a bomb, not yet below GONE).
local function onScreen(game, w) return not w.cleared and wallY(game, w) <= GONE end

-- Ticks a wall takes from its row to GONE.
local function fallTicks(level) return math.ceil((GONE - WALL_Y) / (SPEED[level] / 60)) end

local function draw(game, state, tick)
    Floor.draw(game)
    if state.warnUntil and game.tick < state.warnUntil and tick % 8 < 5 then
        local lg = love.graphics
        lg.setLineWidth(LINE_W)
        Gfx.color(Gfx.C.warn, LINE_A)
        lg.line(0, WALL_Y, game.W, WALL_Y)
        lg.setLineWidth(1)
    end
end

return {
    id = "bomb", theme = "attack",
    duration = { 45, 45, 45 },
    bombs = math.huge,
    randomSeed = true,
    shown = { "good", "walls", "wasted", "hits" },

    setup = function(game, level, rng)
        local e = game:spawn({ shape = "diamond", x = EMITTER.x, y = EMITTER.y,
            move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        -- wall: the latest wall; list: every wall. warnUntil: the end of
        -- the current warning, when its wall appears.
        return { rng = rng, emitter = e, bag = {}, list = {}, wall = nil, nextWarn = FIRST_WARN, warnUntil = nil,
            walls = 0, bombed = 0, passed = 0, wasted = 0 }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, tick, p = game.drill.level, game.tick, game.player
        -- The bomb of this tick (it has already cleared every bullet). A
        -- closed wall that has already hit the ship was bombed too late: it
        -- does not count as bombed, but the bomb is not wasted either.
        if game.justBombed then
            local closed = false
            for _, w in ipairs(state.list) do
                if onScreen(game, w) then
                    w.cleared = true
                    if w.kind == "closed" then
                        closed = true
                        if not w.hit then state.bombed = state.bombed + 1 end
                    end
                end
            end
            if not closed then state.wasted = state.wasted + 1 end
        end
        -- A hit by a wall bullet: the bullet that hit is flagged dead but
        -- still on screen (culled bullets are below GONE).
        if game.justHit then
            for _, b in ipairs(game.bullets) do
                if b.dead and b.wall and b.y <= GONE then state.list[b.wall].hit = true end
            end
        end
        -- An open wall is passed when it crosses the ship's row with the ship
        -- inside its gap, and leaves the screen with no bomb and no hit.
        for _, w in ipairs(state.list) do
            local y = wallY(game, w)
            if w.kind == "open" and w.inGap == nil and y >= p.y then
                w.inGap = math.abs(p.x - w.gap) < safeHalf(level)
            end
            if not w.done and (w.cleared or y > GONE) then
                w.done = true
                if w.kind == "open" and not w.cleared and not w.hit and w.inGap then
                    state.passed = state.passed + 1
                end
            end
        end
        -- Warnings and walls; no wall that could not leave the screen
        -- before the end of the run.
        if tick == state.nextWarn and tick + WARN[level] + fallTicks(level) < game.total then
            state.warnUntil = tick + WARN[level]
        end
        if tick == state.warnUntil then
            spawnWall(game, state, level)
            state.nextWarn = tick + PERIOD[level] + state.rng:random(-JITTER, JITTER) - WARN[level]
        end
        -- Aimed shots.
        if tick >= SHOT_FIRST and (tick - SHOT_FIRST) % SHOT_RATE == 0 then
            game:spawnBullet(EMITTER.x, EMITTER.y, atan2(p.y - EMITTER.y, p.x - EMITTER.x), SHOT_SPEED, "aimed")
        end
        state.emitter.warn = tick < SHOT_FIRST and tick >= SHOT_FIRST - SHOT_WARN
    end,

    metrics = function(game, state)
        local closed = 0
        for _, w in ipairs(state.list) do if w.kind == "closed" then closed = closed + 1 end end
        return { good = state.bombed + state.passed, walls = state.walls, wasted = state.wasted, hits = game.stats.hits,
            bombed = state.bombed, passed = state.passed, closed = closed }
    end,

    score = function(m)
        return 100 * m.good / math.max(1, m.walls) - WASTE_COST * m.wasted
            - HIT_COST * math.max(0, m.hits - (m.walls - m.good))
    end,

    advice = function(m)
        if m.bombed < m.closed then return "advice.bomb.late" end
        if m.wasted > 0 then return "advice.bomb.wasted" end
        if m.good < m.walls then return "advice.bomb.gap" end
        if m.hits > 0 then return "advice.bomb.hits" end
        return "advice.bomb.clean"
    end,

    -- The latest wall still above the ship: bomb it once it is below BOMB_Y
    -- if it is closed, go to its gap if it is open. Pilot.dodge for the
    -- aimed shots (inside the gap's safe band while an open wall is coming).
    pilot = function(game, state, inp)
        local p, w, level = game.player, state.wall, game.drill.level
        local coming = w and not w.cleared and wallY(game, w) < p.y + REACH
        if coming and w.kind == "closed" and wallY(game, w) > BOMB_Y then
            inp.bomb = true
        elseif coming and w.kind == "open" then
            local half = safeHalf(level) - MARGIN
            if math.abs(w.gap - p.x) > STOP then
                local dir = w.gap > p.x and 1 or -1
                if Pilot.pathClear(game, p.x, p.y, dir * Game.SPEED_TICK, LOOK, MARGIN) then
                    Pilot.toward(inp, game, w.gap, p.y, SLOW)
                    return
                end
            end
            if not Pilot.clear(game, p.x, p.y, LOOK, MARGIN) then
                Pilot.dodge(game, inp, { minX = w.gap - half, maxX = w.gap + half })
            end
            return
        end
        if not Pilot.clear(game, p.x, p.y, AHEAD, MARGIN) then Pilot.dodge(game, inp) end
    end,

    draw = draw,
}
