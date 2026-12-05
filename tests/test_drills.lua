-- Drills: determinism and the two tuning anchors for every registered drill
-- (the autopilot scores S, an idle player scores below C), the registry, and
-- the engine hooks drills rely on.
return function(H)
    H.boot()
    local Game, Drills = require("src.game"), require("src.drills")
    local function run(def, level, seed, driver)
        local g = Game.new()
        g:configureDrill(def, level, seed) g:start()
        local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        while g.phase == "run" do
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            if driver then driver(g, g.drill.state, inp) end
            if inp.bomb then g.bombRequested = true end
            g:step(inp)
        end
        return g.result
    end
    -- A pilot with human handicaps: neutral inputs for `reaction` ticks after
    -- the target (targetOf(state)) changes, then the pilot is consulted only
    -- every `hold` ticks and its inputs repeated in between.
    local function humanLike(def, reaction, hold, targetOf)
        local target, wait, left = {}, 0, 0
        local saved = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        return function(g, state, inp)
            local t = targetOf(state)
            if t ~= target then target, wait, left = t, reaction, 0 end
            if wait > 0 then
                wait = wait - 1
                return
            end
            if left <= 0 then
                def.pilot(g, state, inp)
                saved.dx, saved.dy, saved.fire, saved.focus, saved.bomb = inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb
                left = hold
            else
                inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = saved.dx, saved.dy, saved.fire, saved.focus, saved.bomb
            end
            left = left - 1
        end
    end
    local function seeds(def, level) return def.randomSeed and { 1, 2, 3, 4, 5 } or { 1 } end
    -- Every drill's strings exist in English (test_i18n makes fr and ja match).
    local en = require("src.i18n").keys("en")
    local function hasText(key, id) H.check(type(en[key]) == "string", id .. " text " .. key) end
    for _, def in ipairs(Drills.list()) do
        for _, part in ipairs({ "name", "what", "when", "mistake" }) do hasText("drill." .. def.id .. "." .. part, def.id) end
        for _, k in ipairs(def.shown) do hasText("measure." .. k, def.id) end
        for level = 1, 3 do
            for _, n in ipairs(seeds(def, level)) do
                local seed = Drills.seed(def, level, n)
                local a, b = run(def, level, seed, def.pilot), run(def, level, seed, def.pilot)
                H.check(a.score == b.score and a.hits == b.hits, def.id .. " L" .. level .. " deterministic")
                H.check(a.score >= 95, def.id .. " L" .. level .. " pilot scores S (got " .. a.score .. ")")
                local idle = run(def, level, seed, nil)
                H.check(idle.score < 40, def.id .. " L" .. level .. " idle below C (got " .. idle.score .. ")")
                for _, k in ipairs(def.shown) do H.check(type(a.metrics[k]) == "number", def.id .. " measure " .. k) end
                H.check(type(def.advice(idle.metrics, level)) == "string", def.id .. " advice")
                hasText(def.advice(idle.metrics, level), def.id)
                hasText(def.advice(a.metrics, level), def.id)
            end
        end
    end
    -- tap, two human anchors: a fast player (15-tick reaction, inputs held 3
    -- ticks) reaches S; a learner (36-tick reaction, inputs held 4 ticks)
    -- gets a B or an A, never an S.
    local tap = Drills.get("tap")
    local function gateOf(st) return st.gate.x end
    for level = 1, 3 do
        local seed = Drills.seed(tap, level, 1)
        local fast = run(tap, level, seed, humanLike(tap, 15, 3, gateOf))
        local slow = run(tap, level, seed, humanLike(tap, 36, 4, gateOf))
        print(string.format("tap L%d human-like: fast %d gates %d overshoots score %d | slow %d gates %d overshoots score %d",
            level, fast.metrics.gates, fast.metrics.overshoots, fast.score, slow.metrics.gates, slow.metrics.overshoots, slow.score))
        H.check(fast.score >= 95, "tap L" .. level .. " fast human-like scores S (got " .. fast.score .. ")")
        H.check(slow.score >= 60 and slow.score <= 94, "tap L" .. level .. " slow human-like scores B or A (got " .. slow.score .. ")")
    end
    -- tap: a new gate never appears around the ship (half-width + 4 at least),
    -- even with the ship against a wall.
    local free = 0
    for level = 1, 3 do
        for _, x in ipairs({ 10, 41, 240, 439, 470 }) do
            for seed = 1, 40 do
                local g = Game.new()
                g:configureDrill(tap, level, seed)
                g.player.x = x
                local st = tap.setup(g, level, love.math.newRandomGenerator(seed))
                if math.abs(st.gate.x - x) < st.half + 4 then free = free + 1 end
            end
        end
    end
    H.check(free == 0, "tap: no gate appears around the ship (got " .. free .. ")")

    -- reach, the same two human anchors (a new mark is a new target).
    local reach = Drills.get("reach")
    local function markOf(st) return st.mark end
    for level = 1, 3 do
        local seed = Drills.seed(reach, level, 1)
        local fast = run(reach, level, seed, humanLike(reach, 15, 3, markOf))
        local slow = run(reach, level, seed, humanLike(reach, 36, 4, markOf))
        print(string.format("reach L%d human-like: fast %d marks settle %.1f score %d | slow %d marks settle %.1f score %d",
            level, fast.metrics.marks, fast.metrics.settle, fast.score, slow.metrics.marks, slow.metrics.settle, slow.score))
        H.check(fast.score >= 95, "reach L" .. level .. " fast human-like scores S (got " .. fast.score .. ")")
        H.check(slow.score >= 60 and slow.score <= 94, "reach L" .. level .. " slow human-like scores B or A (got " .. slow.score .. ")")
    end

    -- focus: an idle player takes at least six hits; at level 3 the narrow
    -- gaps require focus. Both drivers below are the pilot with its inputs
    -- held 2 ticks (a short human tap); the second never uses focus.
    local focus = Drills.get("focus")
    local function lastGapOf(st) return st.lastGap end
    for level = 1, 3 do
        local seed = Drills.seed(focus, level, 1)
        local idle = run(focus, level, seed, nil)
        H.check(idle.hits >= 6, "focus L" .. level .. " idle takes six hits or more (got " .. idle.hits .. ")")
        local held = run(focus, level, seed, humanLike(focus, 0, 2, lastGapOf))
        local base = humanLike(focus, 0, 2, lastGapOf)
        local noFocus = run(focus, level, seed, function(g, st, inp) base(g, st, inp) inp.focus = false end)
        print(string.format("focus L%d: idle %d hits | 2-tick taps: with focus %d hits score %d, never focus %d hits score %d",
            level, idle.hits, held.hits, held.score, noFocus.hits, noFocus.score))
        if level == 3 then
            H.check(noFocus.score < held.score, "focus L3: never focusing scores lower (" .. noFocus.score .. " vs " .. held.score .. ")")
        end
    end

    -- draw (rendering only) runs against the strict love.graphics mock.
    for _, def in ipairs(Drills.list()) do
        if def.draw then
            local g = Game.new()
            g:configureDrill(def, 1, Drills.seed(def, 1, 1)) g:start()
            local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
            for t = 1, 120 do
                def.pilot(g, g.drill.state, inp)
                g:step(inp)
                def.draw(g, g.drill.state, t)
            end
        end
    end
    H.check(Drills.get("reach") and Drills.get("focus"), "control drills registered")
    H.check(#Drills.byTheme("control") == 3, "three control drills")
    H.check(#Drills.list() >= 1 and Drills.get("tap").theme == "control", "registry")
    H.check(Drills.get("nosuchdrill") == nil and #Drills.byTheme("control") >= 1, "registry lookups")
    H.check(Drills.seed(Drills.get("tap"), 2, 9) == 1002, "fixed seed ignores the attempt number")
    -- Generic measures.
    local r = run(Drills.get("tap"), 1, 1001, function(_, _, inp) inp.dx = 1 end)
    H.check(r.metrics ~= nil and r.score >= 0 and r.score <= 100, "score clamped")

    -- Engine hooks.
    local function fresh()
        local g = Game.new()
        g:configureDrill(Drills.get("tap"), 1, 1001) g:start()
        return g
    end
    local still = { dx = 0, dy = 0, fire = false, focus = false }

    local g = fresh()
    local right = { dx = 1, dy = 0, fire = false, focus = false }
    for _ = 1, 10 do g:step(right) end
    H.check(g.stats.travel == 50, "travel: 10 full-speed ticks = 50 units (got " .. g.stats.travel .. ")")
    H.check(Game.SPEED_TICK == 5 and Game.FOCUS_TICK == 125 / 60, "speed constants")

    -- tap: crossing a gate at full speed is an overshoot, not a clear.
    g = fresh()
    local st = g.drill.state
    st.gate.x, st.lastSide, st.held, st.from = g.player.x + 30, -1, 0, nil
    for _ = 1, 12 do g:step(right) end
    H.check(st.overshoots == 1 and st.gates == 0, "tap: overshoot counted")

    -- Pollution: columns of 60 units holding a bullet in the lower two thirds.
    g = fresh()
    for _, x in ipairs({ 30, 50, 130, 470 }) do g:spawnBullet(x, 400, math.pi / 2, 0, "aimed") end
    g:spawnBullet(250, 100, math.pi / 2, 0, "aimed")    -- upper third: ignored
    g:step(still)
    H.check(g.stats.pollutionSum == 3 and g.stats.pollutionTicks == 1, "pollution counts distinct low columns")

    -- Hits and bombs are flagged on the tick they happen, before the drill's update.
    g = fresh()
    local seen = {}
    g.drill.def = setmetatable({ update = function(game) seen[game.tick] = game.justHit end }, { __index = Drills.get("tap") })
    g:spawnBullet(g.player.x, g.player.y - 4, math.pi / 2, 60, "aimed")
    g:step(still)
    H.check(g.justHit and seen[g.tick] == true and g.stats.hits == 1, "justHit seen by update on the hit tick")
    g:step(still)
    H.check(not g.justHit, "justHit lasts one tick")
    g.bombRequested = true
    g:step(still)
    H.check(not g.justBombed and g.stats.bombs == 0 and g.bombStock == 0, "bomb refused in a drill with no stock")
    g = fresh()
    g.bombStock = math.huge
    g.bombRequested = true
    g:step(still)
    H.check(g.justBombed and g.stats.bombs == 1 and g.bombStock == math.huge, "unlimited bombs")
    g:step(still)
    H.check(not g.justBombed, "justBombed lasts one tick")

    -- Pilot: a bullet falling on the ship, 60 units above it.
    local Pilot = require("src.pilot")
    g = fresh()
    local px, py = g.player.x, g.player.y
    g:spawnBullet(px, py - 60, math.pi / 2, 120, "aimed")
    local b = g.bullets[1]
    H.check(not Pilot.clear(g, px, py, 40, 3) and Pilot.clear(g, px + 30, py, 40, 3), "Pilot.clear")
    H.check(Pilot.pathClear(g, px, py, Game.SPEED_TICK, 40, 3), "Pilot.pathClear")
    local pinp = { dx = 0, dy = 0, focus = false }
    local choice = Pilot.dodge(g, pinp)
    H.check(choice == "slowL" and pinp.dx == -1 and pinp.focus, "Pilot.dodge takes the first clear choice")
    choice = Pilot.dodge(g, pinp, { prefer = { "stay" } })
    H.check(choice == "stay" and pinp.dx == 0, "Pilot.dodge falls back on the latest collision")
    H.check(#g.bullets == 1 and b.x == px and b.y == py - 60 and g.player.x == px, "Pilot reads the game only")
    pinp = {}
    Pilot.toward(pinp, g, px + 40, py)
    H.check(pinp.dx == 1 and pinp.dy == 0 and not pinp.focus, "Pilot.toward: far, full speed")
    Pilot.toward(pinp, g, px - 10, py - 1)
    H.check(pinp.dx == -1 and pinp.dy == 0 and pinp.focus, "Pilot.toward: near, focus")

    -- Invincible targets take shots but keep their hit points.
    g = fresh()
    local e = g:spawn({ shape = "square", x = g.player.x, y = g.player.y - 120, move = { kind = "straight", vx = 0, vy = 0 }, invincible = true, hp = 3 })
    local fire = { dx = 0, dy = 0, fire = true, focus = true }
    local struck = false
    for _ = 1, 30 do
        g:step(fire)
        struck = struck or e.flash > 0
    end
    H.check(struck and e.hp == 3 and #g.enemies == 1 and g.stats.kills == 0, "invincible enemy is shot but keeps its hit points")
end
