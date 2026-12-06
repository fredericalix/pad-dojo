-- Game logic: player, shots, enemies, bullets, collisions and measures.
-- Advances in fixed 1/60 s ticks; no dependency on rendering.
local Patterns = require("src.patterns")
local Waves = require("src.waves")
local Grading = require("src.grading")

local Game = {}
Game.__index = Game

local W, H = 480, 640
Game.W, Game.H = W, H

local DT = 1 / 60
local SPEED, FOCUS_SPEED = 300, 125      -- units per second
local HIT_R, GRAZE_R = 2.5, 16           -- hitbox and graze zone
local FIRE_PERIOD = 4                    -- ticks between two volleys
local SHOT_SPEED = 14                    -- units per tick
local HIT_INVULN = 90                    -- ticks of invulnerability after a hit
local BOMB_STOCK, BOMB_COOLDOWN, BOMB_INVULN = 3, 90, 60
local DIAG = 0.70710678
local atan2 = math.atan2 or math.atan

Game.HIT_R, Game.GRAZE_R = HIT_R, GRAZE_R
Game.BOMB_STOCK, Game.BOMB_COOLDOWN = BOMB_STOCK, BOMB_COOLDOWN
-- Player movement per tick along one axis (autopilots plan with these).
Game.SPEED_TICK, Game.FOCUS_TICK = SPEED / 60, FOCUS_SPEED / 60

-- Screen pollution: the field is cut into eight 60-unit columns; a column is
-- polluted when it holds an enemy bullet in the lower two thirds.
local COLUMN_W, COLUMNS, POLLUTION_Y = 60, 8, 213

local SHAPES = {
    square  = { half = 13, hp = 8 },
    diamond = { half = 17, hp = 40 },
    big     = { half = 24, hp = 90 },
}
local BULLET_R = { aimed = 5, ring = 5, fan = 4 }

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- Removes the items flagged `dead` in place, keeping the order.
local function compact(list)
    local n, count = 0, #list
    for i = 1, count do
        local item = list[i]
        if not item.dead then
            n = n + 1
            list[n] = item
        end
    end
    for i = n + 1, count do list[i] = nil end
end

function Game.new()
    local g = setmetatable({}, Game)
    g.level, g.duration, g.seed = 2, 60, 1
    g.mode = "session"   -- "session" (bullet patterns), "waves" (enemy waves) or "drill"
    g.autoFire = false
    g:reset()
    return g
end

function Game:configure(level, duration, seed, mode)
    self.level, self.duration, self.seed = level, duration, seed
    self.mode = mode or "session"
    self.drill = nil
    self:reset()
end

-- Drill mode: `def` is a drill module (see src/drills/init.lua). Like
-- configure, it does not start the run; start() calls def.setup.
function Game:configureDrill(def, level, seed)
    self.level, self.duration, self.seed = level, def.duration[level], seed
    self.mode = "drill"
    self.drill = { def = def, level = level, seed = seed, state = nil }
    self:reset()
end

-- Resets the session to standby ("ready" phase: free practice, with no
-- enemies and no timer).
function Game:reset()
    self.phase = "ready"   -- "ready", "run" or "done"
    self.tick = 0
    self.total = self.duration * 60
    self.player = { x = W / 2, y = H - 90, invuln = 0, fireCd = 0, focus = false }
    self.shots, self.bullets, self.enemies, self.fx = {}, {}, {}, {}
    self.schedule, self.cursor = nil, 1
    self.waveDefs, self.wave = nil, nil
    -- waves, cleared, escaped, clearTicks: wave-mode measures.
    -- travel: units moved by the player; pollutionSum / pollutionTicks: sum
    -- of the polluted columns over the running ticks, and their number.
    self.stats = { hits = 0, bombs = 0, graze = 0, kills = 0, waves = 0, cleared = 0, escaped = 0, clearTicks = 0,
        travel = 0, pollutionSum = 0, pollutionTicks = 0 }
    self.bombStock, self.bombCd, self.bombRequested = BOMB_STOCK, 0, false
    -- True only during the tick a hit or a bomb happened.
    self.justHit, self.justBombed = false, false
    if self.drill then self.drill.state = nil end
    self.flash = 0
    self.result = nil
end

function Game:start()
    self:reset()
    if self.mode == "waves" then
        self.waveDefs = Waves.schedule(self.seed, 400)
        self.wave = { index = 0, active = false, nextAt = 60, queue = {}, cursor = 1, alive = 0, escaped = 0, start = 0 }
    elseif self.mode == "drill" then
        -- No pattern schedule and no wave: the field holds only what the
        -- drill spawns.
        local d = self.drill
        self.bombStock = d.def.bombs
        d.state = d.def.setup(self, d.level, love.math.newRandomGenerator(self.seed))
    else
        self.schedule = Patterns.schedule(self.seed, self.level, self.duration)
    end
    self.phase = "run"
end

function Game:spawnBullet(x, y, angle, speed, kind)
    self.bullets[#self.bullets + 1] = {
        x = x, y = y,
        vx = math.cos(angle) * speed * DT, vy = math.sin(angle) * speed * DT,
        kind = kind, r = BULLET_R[kind], grazed = false,
    }
end

-- Asks for the sound effect `name` (see src/synth.lua). Only the scene that
-- shows this game listens (it sets `onSound`); a game run without a
-- listener, as in the tests, is silent. Nothing in the game depends on it.
function Game:sound(name)
    if self.onSound then self.onSound(name) end
end

function Game:addFx(kind, x, y, life, size)
    self.fx[#self.fx + 1] = { kind = kind, x = x, y = y, life = life, max = life, size = size }
end

-- Adds an enemy and returns it. `ev`: shape ("square", "diamond", "big"),
-- x, y (default -30), move (see updateEnemies), optional kind and phase (a
-- pattern emitter), fire (single aimed shots), hp (overrides the shape's hit
-- points), invincible (shots hit it but never take hit points away).
function Game:spawn(ev)
    local shape = SHAPES[ev.shape]
    local e = {
        shape = ev.shape, half = shape.half, hp = ev.hp or shape.hp,
        x = ev.x, x0 = ev.x, y = ev.y or -30,
        move = ev.move, state = "enter", age = 0, timer = 0, vy = 0, flash = 0,
        em = ev.kind and Patterns.emitter(ev.kind, self.level, ev.phase or 0) or nil,
        fire = ev.fire,       -- single aimed shots (wave mode)
        inWave = ev.inWave,   -- belongs to the current wave
        invincible = ev.invincible,
    }
    self.enemies[#self.enemies + 1] = e
    return e
end

-- Wave mode: starts the next wave when it is due, then spawns its ships
-- tick after tick.
local function advanceWaves(self)
    local w = self.wave
    if not w.active and self.tick >= w.nextAt then
        w.index = w.index + 1
        local def = self.waveDefs[(w.index - 1) % #self.waveDefs + 1]
        w.queue = Waves.spawns(def, self.level, w.index)
        w.cursor, w.alive, w.escaped, w.start, w.active = 1, 0, 0, self.tick, true
    end
    if w.active then
        while w.queue[w.cursor] and w.start + w.queue[w.cursor].dt <= self.tick do
            local ev = w.queue[w.cursor]
            ev.inWave = true
            self:spawn(ev)
            w.alive = w.alive + 1
            w.cursor = w.cursor + 1
        end
    end
end

-- Wave mode: counts the ships that left without being destroyed and closes
-- the wave when none is left. A wave is "cleared" if no ship escaped; the
-- time taken feeds the average shown at the end of the session.
local function closeWaves(self)
    local w = self.wave
    for _, e in ipairs(self.enemies) do
        if e.dead and e.inWave then
            w.alive = w.alive - 1
            if not e.killed then
                w.escaped = w.escaped + 1
                self.stats.escaped = self.stats.escaped + 1
            end
        end
    end
    if w.active and w.cursor > #w.queue and w.alive <= 0 then
        w.active = false
        w.nextAt = self.tick + Waves.PAUSE[self.level]
        self.stats.waves = self.stats.waves + 1
        if w.escaped == 0 then
            self.stats.cleared = self.stats.cleared + 1
            self.stats.clearTicks = self.stats.clearTicks + (self.tick - w.start)
        end
    end
end

-- Hit: no death, only a counter, a flash and a short invulnerability.
local function hit(self)
    local p = self.player
    self.stats.hits = self.stats.hits + 1
    self.justHit = true
    p.invuln = HIT_INVULN
    self.flash = 18
    self:addFx("hit", p.x, p.y, 24, 46)
    self:sound("hit")
end

local function updatePlayer(self, inp)
    local p = self.player
    local dx, dy = inp.dx, inp.dy
    -- Normalised diagonals: same speed as along one axis.
    if dx ~= 0 and dy ~= 0 then dx, dy = dx * DIAG, dy * DIAG end
    local speed = inp.focus and FOCUS_SPEED or SPEED
    local x0, y0 = p.x, p.y
    p.x = clamp(p.x + dx * speed * DT, 10, W - 10)
    p.y = clamp(p.y + dy * speed * DT, 16, H - 12)
    if p.x ~= x0 or p.y ~= y0 then
        self.stats.travel = self.stats.travel + math.sqrt((p.x - x0) ^ 2 + (p.y - y0) ^ 2)
    end
    p.focus = inp.focus
    if p.invuln > 0 then p.invuln = p.invuln - 1 end

    -- Continuous upward fire; focus narrows the three shots.
    if p.fireCd > 0 then p.fireCd = p.fireCd - 1 end
    if (inp.fire or self.autoFire) and p.fireCd <= 0 then
        p.fireCd = FIRE_PERIOD
        self:sound("shot")
        local shots = self.shots
        shots[#shots + 1] = { x = p.x, y = p.y - 14, vx = 0, vy = -SHOT_SPEED }
        if inp.focus then
            shots[#shots + 1] = { x = p.x - 7, y = p.y - 8, vx = 0, vy = -SHOT_SPEED }
            shots[#shots + 1] = { x = p.x + 7, y = p.y - 8, vx = 0, vy = -SHOT_SPEED }
        else
            shots[#shots + 1] = { x = p.x - 9, y = p.y - 6, vx = -2.2, vy = -SHOT_SPEED }
            shots[#shots + 1] = { x = p.x + 9, y = p.y - 6, vx = 2.2, vy = -SHOT_SPEED }
        end
    end

    -- Bomb: clears every bullet. Limited stock during a session, unlimited
    -- in free practice.
    if self.bombCd > 0 then self.bombCd = self.bombCd - 1 end
    if self.bombRequested then
        self.bombRequested = false
        if self.bombCd <= 0 and (self.phase ~= "run" or self.bombStock > 0) then
            for _, b in ipairs(self.bullets) do
                self:addFx("spark", b.x, b.y, 12, 6)
            end
            self.bullets = {}
            self.bombCd = BOMB_COOLDOWN
            self.justBombed = true
            if p.invuln < BOMB_INVULN then p.invuln = BOMB_INVULN end
            self:addFx("bomb", p.x, p.y, 36, 520)
            self:sound("bomb")
            if self.phase == "run" then
                self.bombStock = self.bombStock - 1
                self.stats.bombs = self.stats.bombs + 1
            end
        end
    end
end

-- Direct contact between an enemy and the player.
local function touch(self, e)
    local p = self.player
    if not e.dead and p.invuln <= 0 then
        local dx, dy = math.abs(p.x - e.x), math.abs(p.y - e.y)
        local hits
        if e.shape == "diamond" then
            hits = dx + dy < e.half + HIT_R
        else
            hits = dx < e.half + HIT_R and dy < e.half + HIT_R
        end
        if hits then hit(self) end
    end
end

-- Moves the enemies and runs their emitters. Move kinds: "drift", "straight"
-- (vx, vy per tick; vx = vy = 0 keeps the enemy still), "dive", and anything
-- else parks (enter, hold, leave). `noContact`: the caller checks contact.
local function updateEnemies(self, noContact)
    local p = self.player
    for _, e in ipairs(self.enemies) do
        local m = e.move
        local firing = false
        e.age = e.age + 1
        if e.flash > 0 then e.flash = e.flash - 1 end
        if m.kind == "drift" then
            -- Continuous descent with a sideways sway.
            e.y = e.y + m.vy * DT
            e.x = e.x0 + m.amp * math.sin(e.age * m.freq + m.phase)
            firing = e.y > 10 and e.y < H * 0.55
            if e.y > H + 40 then e.dead = true end
        elseif m.kind == "straight" then
            -- Straight path (wave mode): descent or crossing.
            e.x, e.y = e.x + m.vx, e.y + m.vy
            if e.y > H + 40 or (m.vx > 0 and e.x > W + 40) or (m.vx < 0 and e.x < -40) then e.dead = true end
        elseif m.kind == "dive" then
            -- Dive: move into place, wait (blinks before leaving), then a
            -- straight line to where the player was at the moment of departure.
            if e.state == "enter" then
                e.y = e.y + math.max(1, (m.y - e.y) * 0.12)
                if e.y >= m.y - 0.5 then
                    e.y = m.y
                    e.state, e.timer = "hold", m.wait
                end
            elseif e.state == "hold" then
                e.timer = e.timer - 1
                e.warn = e.timer < 18
                if e.timer <= 0 then
                    local a = atan2(p.y - e.y, p.x - e.x)
                    e.dvx, e.dvy = math.cos(a) * m.speed, math.sin(a) * m.speed
                    e.state, e.warn = "dive", false
                end
            else
                e.x, e.y = e.x + e.dvx, e.y + e.dvy
                if e.y > H + 40 or e.y < -60 or e.x < -40 or e.x > W + 40 then e.dead = true end
            end
        elseif e.state == "enter" then
            -- Descent to the firing position, then hold, then retreat.
            e.y = e.y + math.max(0.6, (m.y - e.y) * 0.06)
            if e.y >= m.y - 0.5 then
                e.y = m.y
                e.state, e.timer = "hold", m.hold
            end
        elseif e.state == "hold" then
            firing = true
            e.timer = e.timer - 1
            if e.timer <= 0 then e.state = "leave" end
        else
            e.vy = e.vy - 0.08
            e.y = e.y + e.vy
            if e.y < -50 then e.dead = true end
        end
        if firing and e.em then Patterns.update(e.em, e, self) end

        -- Single aimed shots, only from the top half of the screen.
        local f = e.fire
        if f and not e.dead and e.y > 0 and e.y < H * 0.6 then
            f.t = f.t - 1
            if f.t <= 0 then
                self:spawnBullet(e.x, e.y, atan2(p.y - e.y, p.x - e.x),
                    165 * Patterns.DIFFICULTY[self.level].speed, "aimed")
                f.n = f.n - 1
                if f.n <= 0 then e.fire = nil else f.t = 40 end
            end
        end

        if not noContact then touch(self, e) end
    end
end

local function updateShots(self)
    for _, s in ipairs(self.shots) do
        s.x, s.y = s.x + s.vx, s.y + s.vy
        if s.y < -20 or s.x < -10 or s.x > W + 10 then
            s.dead = true
        else
            for _, e in ipairs(self.enemies) do
                if not e.dead and math.abs(s.x - e.x) < e.half + 2 and math.abs(s.y - e.y) < e.half + 8 then
                    s.dead = true
                    if not e.invincible then e.hp = e.hp - 1 end
                    e.flash = 3
                    if e.hp <= 0 then
                        e.dead, e.killed = true, true
                        self.stats.kills = self.stats.kills + 1
                        self:addFx("burst", e.x, e.y, 20, e.half * 2.2)
                        self:sound("explosion")
                    end
                    break
                end
            end
        end
    end
end

local function updateBullets(self)
    local p = self.player
    for _, b in ipairs(self.bullets) do
        b.x, b.y = b.x + b.vx, b.y + b.vy
        if b.x < -20 or b.x > W + 20 or b.y < -20 or b.y > H + 20 then
            b.dead = true
        elseif p.invuln <= 0 then
            local dx, dy = b.x - p.x, b.y - p.y
            local d2 = dx * dx + dy * dy
            local hr = b.r * 0.75 + HIT_R
            local gr = b.r + GRAZE_R
            if d2 < hr * hr then
                b.dead = true
                hit(self)
            elseif not b.grazed and d2 < gr * gr then
                -- Graze: counted only once per bullet.
                b.grazed = true
                self.stats.graze = self.stats.graze + 1
                self:addFx("spark", b.x, b.y, 10, 5)
                self:sound("graze")
            end
        end
    end
end

local function updateFx(self)
    if self.flash > 0 then self.flash = self.flash - 1 end
    for _, f in ipairs(self.fx) do
        f.life = f.life - 1
        if f.life <= 0 then f.dead = true end
    end
    compact(self.fx)
end

-- Counts the polluted columns of this tick (see COLUMN_W).
local polluted = {}
local function measurePollution(self)
    local n = 0
    for c = 0, COLUMNS - 1 do polluted[c] = false end
    for _, b in ipairs(self.bullets) do
        if b.y > POLLUTION_Y and b.y <= H and b.x >= 0 and b.x < W then
            local c = math.floor(b.x / COLUMN_W)
            if not polluted[c] then
                polluted[c] = true
                n = n + 1
            end
        end
    end
    self.stats.pollutionSum = self.stats.pollutionSum + n
    self.stats.pollutionTicks = self.stats.pollutionTicks + 1
end

local function finish(self)
    self.phase = "done"
    local st = self.stats
    if self.mode == "drill" then
        local def = self.drill.def
        local m = def.metrics(self, self.drill.state)
        self.result = {
            mode = "drill", drill = def.id, level = self.level, seed = self.seed,
            hits = st.hits, bombs = st.bombs, graze = st.graze, kills = st.kills,
            metrics = m, score = Grading.clamp(def.score(m, self.level)),
        }
        return
    end
    self.result = {
        mode = self.mode,
        hits = st.hits, bombs = st.bombs, graze = st.graze, kills = st.kills,
        -- Wave mode: waves cleared, waves faced, enemies escaped,
        -- average duration of a cleared wave (in ticks).
        cleared = st.cleared, waves = st.waves, escaped = st.escaped,
        avg = (st.cleared > 0) and math.floor(st.clearTicks / st.cleared + 0.5) or 0,
        level = self.level, duration = self.duration, seed = self.seed,
    }
end

-- Advances by one tick. `inp`: { dx, dy, fire, focus }.
function Game:step(inp)
    if self.phase == "done" then
        updateFx(self)
        return
    end
    self.justHit, self.justBombed = false, false
    local running = self.phase == "run"

    updatePlayer(self, inp)
    if running then self.tick = self.tick + 1 end

    if self.mode == "drill" then
        -- Every collision with the player is resolved before the drill's
        -- update, so update sees the hits and the bomb of the current tick
        -- (justHit, justBombed). Enemies move after update; bullets spawned
        -- by update or by emitters first move on the next tick.
        updateBullets(self)
        for _, e in ipairs(self.enemies) do touch(self, e) end
        local def = self.drill.def
        if running and def.update then def.update(self, self.drill.state) end
        updateEnemies(self, true)
        updateShots(self)
    else
        if running then
            if self.mode == "waves" then
                advanceWaves(self)
            else
                local sched = self.schedule
                while sched[self.cursor] and sched[self.cursor].tick <= self.tick do
                    self:spawn(sched[self.cursor])
                    self.cursor = self.cursor + 1
                end
            end
        end
        updateEnemies(self)
        updateShots(self)
        updateBullets(self)
    end
    if self.wave then closeWaves(self) end
    compact(self.shots)
    compact(self.enemies)
    compact(self.bullets)
    if running then measurePollution(self) end
    updateFx(self)

    if running and self.tick >= self.total then finish(self) end
end

return Game
