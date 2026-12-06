-- Herding (misdirection): the work zone is where the ship wants to be. The
-- emitter flashes, then locks its aim on the ship and pours a short stream
-- of 5-way fans along that line. Stand away from the zone at the lock (the
-- bait), then slip into the zone while the stream lands where you were;
-- once it has landed, go back out to bait the next one. A cycle earns
-- credit only if it was baited: then the share of its landing window spent
-- in the zone. Measures that credit, the baited cycles and the hits.
local Pilot = require("src.pilot")
local Game = require("src.game")
local Gfx = require("src.gfx")
local Floor = require("src.drills.floor")

local atan2 = math.atan2 or math.atan

local EMITTER = { x = 240, y = 60 }
local ZONE = { 300, 420 }           -- the work zone, at every level
local CYCLE = { 300, 270, 240 }     -- ticks of a flash, lock and stream cycle
local FLASH = { 60, 50, 40 }        -- the emitter flashes, then locks its aim
local STREAM, GAP = 90, 4           -- ticks of fire after the lock, ticks between two fans
local OFFSETS = { -6, -3, 0, 3, 6 } -- degrees from the locked line
local SPEED = { 220, 250, 280 }     -- units per second
local TARGET = { 92, 91, 89 }       -- zone percentage for 100: the largest that keeps the fast human anchor at S
local SAFE = 150                    -- no bullet spawned closer than this to the ship
local HIT_COST = 15
-- Distance at which a fan bullet touches the ship (the game's rule: 0.75 x
-- the bullet's radius, plus the ship's hit radius). The radius of a fan
-- bullet, 4, is BULLET_R.fan in src/game.lua.
local REACH = 4 * 0.75 + Game.HIT_R
local ROW = 550                     -- the ship's starting row

-- Baited: at the lock the ship stands far enough left of the zone that the
-- stream's rightmost line (the locked line - 6 degrees), widened by REACH,
-- crosses the ship's row left of the zone. The largest such lock position
-- for a ship at `row`. (Right of the zone is never far enough: it would
-- need x > 470.)
local function baitMaxX(row)
    local dy = row - EMITTER.y
    local edge = atan2(dy, ZONE[1] - REACH - EMITTER.x)
    local lock = edge + math.rad(-OFFSETS[1])
    return EMITTER.x + dy * math.cos(lock) / math.sin(lock)
end
-- The threshold for a ship on its starting row: about 243.
local BAIT_MAX_X = baitMaxX(ROW)

-- Pilot: goes to BAIT_X when the stream's tail has landed (and at the first
-- flash), into the zone INSET past its edge at the lock. Pilot.dodge only
-- as a safety.
local BAIT_X, INSET = 232, 12
local STOP, SLOW = 3.5, 10
local LOOK, MARGIN = 10, 2
local LANDED = REACH + 1            -- a bullet this far below the ship has landed
local BAND_A, EDGE_A, MARKER_A = 0.07, 0.3, 0.22

local function fan(game, state)
    local p = game.player
    if (p.x - EMITTER.x) ^ 2 + (p.y - EMITTER.y) ^ 2 < SAFE * SAFE then return end
    local speed = SPEED[game.drill.level]
    for _, deg in ipairs(OFFSETS) do
        game:spawnBullet(EMITTER.x, EMITTER.y, state.angle + math.rad(deg), speed, "fan")
        game.bullets[#game.bullets].cycle = state.cycle
    end
end

-- True while a bullet of the current cycle's stream has not yet passed the
-- ship's row (or the stream is still firing).
local function landing(game, state)
    if game.tick < state.window.fireEnd then return true end
    local limit = game.player.y + LANDED
    for _, b in ipairs(game.bullets) do
        if b.cycle == state.cycle and b.y < limit then return true end
    end
    return false
end

-- Closes the landing window of the current cycle and adds its credit.
local function closeWindow(state)
    local w = state.window
    if w.baited then
        state.baited = state.baited + 1
        state.credit = state.credit + w.inZone / math.max(1, w.ticks)
    end
    state.cycles = state.cycles + 1
    state.window = nil
end

local function draw(game, state)
    local lg = love.graphics
    Gfx.color(Gfx.C.good, BAND_A)
    lg.rectangle("fill", ZONE[1], Floor.Y, ZONE[2] - ZONE[1], game.H - Floor.Y)
    lg.setLineWidth(1.5)
    Gfx.color(Gfx.C.good, EDGE_A)
    lg.line(ZONE[1], Floor.Y, ZONE[1], game.H)
    lg.line(ZONE[2], Floor.Y, ZONE[2], game.H)
    if game.drill.level == 1 then
        Gfx.color(Gfx.C.accent, MARKER_A)
        lg.line(BAIT_X, Floor.Y, BAIT_X, game.H)
    end
    lg.setLineWidth(1)
    Floor.draw(game)
end

return {
    id = "herd", theme = "aimed",
    duration = { 45, 45, 45 },
    bombs = 0,
    randomSeed = false,
    shown = { "zone", "baited", "hits" },

    BAIT_MAX_X = BAIT_MAX_X,
    baitMaxX = baitMaxX,

    setup = function(game)
        local e = game:spawn({ shape = "diamond", x = EMITTER.x, y = EMITTER.y,
            move = { kind = "straight", vx = 0, vy = 0 }, invincible = true })
        return { emitter = e, phase = "bait", cycle = 0, angle = 0, window = nil,
            credit = 0, cycles = 0, baited = 0 }
    end,

    update = function(game, state)
        Floor.clamp(game)
        local level, p = game.drill.level, game.player
        local c = (game.tick - 1) % CYCLE[level]
        local lock = FLASH[level]
        if c == lock then
            -- The lock. A window still open (a tail that has not landed)
            -- closes here.
            if state.window then closeWindow(state) end
            state.cycle = state.cycle + 1
            state.angle = atan2(p.y - EMITTER.y, p.x - EMITTER.x)
            local baited = p.x <= baitMaxX(p.y)
            state.window = { baited = baited, ticks = 0, inZone = 0, fireEnd = game.tick + STREAM }
        end
        if c >= lock and c < lock + STREAM and (c - lock) % GAP == 0 then fan(game, state) end
        local w = state.window
        if w then
            w.ticks = w.ticks + 1
            if p.x >= ZONE[1] and p.x <= ZONE[2] then w.inZone = w.inZone + 1 end
            if not landing(game, state) then closeWindow(state) end
        end
        -- Phases, the cues a player reacts to: the lock starts "stream" (go
        -- into the zone), the tail having landed starts "bait" (go back out).
        -- The flash is only a warning: the bait is already on its way.
        state.phase = state.window and "stream" or "bait"
        state.emitter.warn = c < lock
    end,

    metrics = function(game, state)
        return { zone = math.floor(100 * state.credit / math.max(1, state.cycles) + 0.5),
            baited = state.baited, hits = game.stats.hits, cycles = state.cycles }
    end,

    score = function(m, level)
        return 100 * m.zone / TARGET[level] - HIT_COST * m.hits
    end,

    advice = function(m, level)
        if m.hits > 0 then return "advice.herd.hits" end
        if m.baited < m.cycles then return "advice.herd.bait" end
        if m.zone < TARGET[level] then return "advice.herd.late" end
        return "advice.herd.clean"
    end,

    pilot = function(game, state, inp)
        local p = game.player
        local tx = state.phase == "stream" and ZONE[1] + INSET or BAIT_X
        if math.abs(tx - p.x) > STOP then
            local dir = tx > p.x and 1 or -1
            if Pilot.pathClear(game, p.x, p.y, dir * Game.SPEED_TICK, LOOK, MARGIN) then
                Pilot.toward(inp, game, tx, p.y, SLOW)
                return
            end
        elseif Pilot.clear(game, p.x, p.y, LOOK, MARGIN) then
            return
        end
        Pilot.dodge(game, inp)
    end,

    draw = draw,
}
