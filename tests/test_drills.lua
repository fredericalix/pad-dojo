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
        return g.result, g
    end
    -- A pilot with human handicaps: neutral inputs for `reaction` ticks after
    -- the target (targetOf(state)) changes, then the pilot is consulted only
    -- every `hold` ticks and its inputs repeated in between. Without
    -- `targetOf`, the reaction delay applies once, at the start.
    local function humanLike(def, reaction, hold, targetOf)
        local target, wait, left = {}, 0, 0
        local saved = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        return function(g, state, inp)
            local t = targetOf and targetOf(state)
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

    -- Aimed-shot drills.
    H.check(#Drills.byTheme("aimed") == 4, "four aimed drills")
    local Pilot = require("src.pilot")
    local aimedIds = { "tapdodge", "stream", "cutback", "herd" }
    local pilots = {}
    for _, id in ipairs(aimedIds) do
        local def = Drills.get(id)
        pilots[id] = {}
        for level = 1, 3 do
            local seed = Drills.seed(def, level, 1)
            local a, idle = run(def, level, seed, def.pilot), run(def, level, seed, nil)
            pilots[id][level] = a
            -- Feasibility: the pilot with its inputs held 3 ticks (a human tap).
            local held = run(def, level, seed, humanLike(def, 0, 3))
            print(string.format("%s L%d: pilot %d (%d hits) | held 3 ticks %d (%d hits) | idle %d (%d hits)",
                id, level, a.score, a.hits, held.score, held.hits, idle.score, idle.hits))
            if level == 1 then H.check(held.score >= 80, id .. " L1 held 3 ticks scores A (got " .. held.score .. ")") end
            if level == 2 then H.check(held.score >= 60, id .. " L2 held 3 ticks scores B (got " .. held.score .. ")") end
        end
        H.check(def.advice(pilots[id][1].metrics, 1) ~= def.advice(run(def, 1, Drills.seed(def, 1, 1), nil).metrics, 1),
            id .. ": different advice for the pilot and an idle player")
    end
    -- Every advice case has its text (metrics chosen to reach each case).
    local cases = {
        tapdodge = { { hits = 0, travel = 100, bursts = 10 }, { hits = 1, travel = 100, bursts = 10 },
            { hits = 0, travel = 300, bursts = 10 } },
        stream = { { hits = 0, pollution = 1, travel = 0 }, { hits = 2, pollution = 1, travel = 0 },
            { hits = 0, pollution = 4, travel = 0 } },
        cutback = { { hits = 0, reversals = 5 }, { hits = 2, reversals = 1 }, { hits = 2, reversals = 5 } },
        herd = { { hits = 0, zone = 95, baited = 9, cycles = 9 }, { hits = 1, zone = 95, baited = 9, cycles = 9 },
            { hits = 0, zone = 50, baited = 4, cycles = 9 }, { hits = 0, zone = 50, baited = 9, cycles = 9 } },
    }
    for id, list in pairs(cases) do
        local seen, n = {}, 0
        for _, m in ipairs(list) do
            local key = Drills.get(id).advice(m, 1)
            hasText(key, id)
            if not seen[key] then seen[key], n = true, n + 1 end
        end
        H.check(n == #list, id .. ": one advice per case (got " .. n .. ")")
    end

    -- Moves toward x at full speed (focused within 10 units), nothing within 2.
    local function toward(g, inp, x)
        if math.abs(x - g.player.x) > 2 then Pilot.toward(inp, g, x, g.player.y, 10) end
    end

    -- tapdodge: dodging every burst with a 40-unit full-speed dash goes over
    -- the travel budget.
    local tapdodge = Drills.get("tapdodge")
    for level = 1, 3 do
        local seen, target, dir = 0, nil, 1
        local dash = run(tapdodge, level, Drills.seed(tapdodge, level, 1), function(g, st, inp)
            local x = g.player.x
            if st.bursts ~= seen then
                seen = st.bursts
                if math.abs(x - 240) > 120 then dir = x > 240 and -1 or 1 end
                target = x + 40 * dir
            end
            if target then toward(g, inp, target) end
        end)
        local a = pilots.tapdodge[level]
        print(string.format("tapdodge L%d: 40-unit dashes score %d (%d hits, travel %d) | pilot travel %d",
            level, dash.score, dash.hits, dash.metrics.travel, a.metrics.travel))
        H.check(dash.score < a.score and dash.score < 80,
            "tapdodge L" .. level .. ": long dashes score lower and below A (" .. dash.score .. " vs " .. a.score .. ")")
    end

    -- stream: dashing left and right at full speed all the time spreads the
    -- stream over the screen.
    local stream = Drills.get("stream")
    for level = 1, 3 do
        local dir = 1
        local wild = run(stream, level, Drills.seed(stream, level, 1), function(g, _, inp)
            if g.player.x >= 470 then dir = -1 elseif g.player.x <= 10 then dir = 1 end
            inp.dx = dir
        end)
        local a = pilots.stream[level]
        print(string.format("stream L%d: wild %d (%d hits, pollution %.1f) | pilot pollution %.1f",
            level, wild.score, wild.hits, wild.metrics.pollution, a.metrics.pollution))
        H.check(wild.score < a.score, "stream L" .. level .. ": dashing about scores lower (" .. wild.score .. " vs " .. a.score .. ")")
    end

    -- cutback: the pilot cuts back at least three times; streaming to a limit
    -- and staying against it gets hit.
    local cutback = Drills.get("cutback")
    for level = 1, 3 do
        local a = pilots.cutback[level]
        H.check(a.metrics.reversals >= 3, "cutback L" .. level .. ": pilot reversals >= 3 (got " .. a.metrics.reversals .. ")")
        local stuck = run(cutback, level, Drills.seed(cutback, level, 1), function(g, st, inp)
            if st.pilot.phase == "stream" then cutback.pilot(g, st, inp) else inp.dx = st.pilot.dir end
        end)
        print(string.format("cutback L%d: pilot %d reversals | stays at the limit %d (%d hits)",
            level, a.metrics.reversals, stuck.score, stuck.hits))
        H.check(stuck.score < 60, "cutback L" .. level .. ": staying against the limit scores below B (got " .. stuck.score .. ")")
    end

    -- herd: the bait rule, then four drivers. The human-like drivers react
    -- to each phase change (the lock, the tail having landed). The camper
    -- sits in the zone at every lock and dodges as it likes; the bait-only
    -- driver baits correctly but never goes into the zone.
    local herd = Drills.get("herd")
    H.check(herd.BAIT_MAX_X > 240 and herd.BAIT_MAX_X < 246, "herd: bait threshold from the geometry (got " .. herd.BAIT_MAX_X .. ")")
    -- The stream's column widens lower down: a smaller limit on a lower row.
    H.check(herd.baitMaxX(620) < herd.baitMaxX(400),
        "herd: lower row, smaller bait limit (" .. herd.baitMaxX(620) .. " vs " .. herd.baitMaxX(400) .. ")")
    local function phaseOf(st) return st.phase end
    local function dodgeToward(g, inp, x)
        local p = g.player
        if math.abs(x - p.x) > 3.5 and Pilot.pathClear(g, p.x, p.y, (x > p.x and 1 or -1) * Game.SPEED_TICK, 12, 3)
            and Pilot.clear(g, x, p.y, 40, 3) then
            Pilot.toward(inp, g, x, p.y, 10)
        else
            Pilot.dodge(g, inp)
        end
    end
    for level = 1, 3 do
        local seed = Drills.seed(herd, level, 1)
        local a = pilots.herd[level]
        local fast = run(herd, level, seed, humanLike(herd, 15, 3, phaseOf))
        local slow = run(herd, level, seed, humanLike(herd, 36, 4, phaseOf))
        local camper = run(herd, level, seed, function(g, _, inp) dodgeToward(g, inp, 360) end)
        local baitOnly = run(herd, level, seed, function(g, _, inp) dodgeToward(g, inp, 232) end)
        print(string.format("herd L%d zone / baited / score: pilot %d/%d/%d | fast %d/%d/%d | slow %d/%d/%d | camper %d/%d/%d | bait only %d/%d/%d",
            level, a.metrics.zone, a.metrics.baited, a.score, fast.metrics.zone, fast.metrics.baited, fast.score,
            slow.metrics.zone, slow.metrics.baited, slow.score, camper.metrics.zone, camper.metrics.baited, camper.score,
            baitOnly.metrics.zone, baitOnly.metrics.baited, baitOnly.score))
        H.check(fast.score >= 95, "herd L" .. level .. ": fast human-like scores S (got " .. fast.score .. ")")
        if level <= 2 then
            H.check(slow.score >= 60, "herd L" .. level .. ": slow human-like scores B or better (got " .. slow.score .. ")")
        end
        H.check(camper.score < 40, "herd L" .. level .. ": camping in the zone scores below C (got " .. camper.score .. ")")
        H.check(baitOnly.score < 40, "herd L" .. level .. ": baiting without going in scores below C (got " .. baitOnly.score .. ")")
    end

    -- Fairness: no bullet spawns within 150 units of the ship (also for a ship
    -- flying up to the emitters); single aimed shots go at the ship, a burst
    -- or a herd stream keeps the line of its first, aimed bullet.
    local atan2 = math.atan2 or math.atan
    local function climb(g, _, inp) inp.dy = -1 end
    for _, id in ipairs(aimedIds) do
        local def = Drills.get(id)
        for _, driver in ipairs({ def.pilot, climb }) do
            local g = Game.new()
            g:configureDrill(def, 2, Drills.seed(def, 2, 1))
            local spawned, nearest = {}, math.huge
            g.spawnBullet = function(self, x, y, angle, speed, kind)
                local p = self.player
                nearest = math.min(nearest, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2))
                spawned[#spawned + 1] = { x = x, y = y, angle = angle, aim = atan2(p.y - y, p.x - x), tick = self.tick }
                return Game.spawnBullet(self, x, y, angle, speed, kind)
            end
            g:start()
            local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
            while g.phase == "run" do
                inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
                driver(g, g.drill.state, inp)
                g:step(inp)
            end
            local bad = 0
            for i, s in ipairs(spawned) do
                local aimed = math.abs(s.angle - s.aim) < 1e-9
                if id == "stream" or id == "cutback" then
                    if not aimed then bad = bad + 1 end
                elseif id == "tapdodge" then
                    local prev = spawned[i - 1]
                    local follows = prev and prev.x == s.x and prev.angle == s.angle and s.tick - prev.tick == 4
                    if not aimed and not follows then bad = bad + 1 end
                elseif i % 5 == 3 then
                    -- herd: the first fan of a stream is aimed, the others
                    -- keep its line.
                    local prev = spawned[i - 5]
                    local first = not prev or s.tick - prev.tick > 4
                    if (first and not aimed) or (not first and s.angle ~= prev.angle) then bad = bad + 1 end
                end
            end
            local who = driver == climb and "climbing ship" or "pilot"
            H.check(#spawned > 0 or driver == climb, id .. ": bullets fired")
            H.check(nearest >= 150, id .. ", " .. who .. ": no bullet spawned within 150 units (got " .. nearest .. ")")
            H.check(bad == 0, id .. ", " .. who .. ": bullets aimed at the ship (" .. bad .. " not)")
        end
    end

    -- Movement floor: holding "up" all run long leaves the ship at y 320 or
    -- below, so parking next to the emitter no longer switches it off.
    local Floor = require("src.drills.floor")
    H.check(Floor.Y == 320, "movement floor at y 320")
    local floorIds = { "tapdodge", "stream", "cutback", "herd", "lanes", "combo", "rain", "lookahead" }
    for _, id in ipairs(floorIds) do
        local def = Drills.get(id)
        for level = 1, 3 do
            local r, g = run(def, level, Drills.seed(def, level, 1), climb)
            H.check(g.player.y >= Floor.Y, id .. " L" .. level .. ": the ship stays below the floor (y " .. g.player.y .. ")")
            if id == "stream" or id == "cutback" then
                print(string.format("%s L%d: parked under the emitter %d (%d hits)", id, level, r.score, r.hits))
                H.check(r.score < 40, id .. " L" .. level .. ": parking under the emitter scores below C (got " .. r.score .. ")")
            end
        end
    end
    -- Pushing against the floor or a limit adds no travel: the game counts
    -- the attempted move, the clamp takes back what never happened.
    local function pushed(id, inp, ticks)
        local g = Game.new()
        g:configureDrill(Drills.get(id), 1, Drills.seed(Drills.get(id), 1, 1)) g:start()
        for _ = 1, ticks do g:step(inp) end
        return g
    end
    local up = { dx = 0, dy = -1, fire = false, focus = false, bomb = false }
    local g1 = pushed("lanes", up, 60)
    local reached = g1.stats.travel
    for _ = 1, 100 do g1:step(up) end
    H.check(g1.player.y == Floor.Y and math.abs(reached - 230) < 1e-6 and g1.stats.travel == reached,
        "holding up against the floor adds no travel (" .. reached .. " then " .. g1.stats.travel .. ")")
    local upRight = { dx = 1, dy = -1, fire = false, focus = false, bomb = false }
    local x0 = g1.player.x
    for _ = 1, 10 do g1:step(upRight) end
    H.check(math.abs(g1.stats.travel - reached - (g1.player.x - x0)) < 1e-6,
        "sliding along the floor counts only the horizontal move")
    local right = { dx = 1, dy = 0, fire = false, focus = false, bomb = false }
    local g2 = pushed("cutback", right, 60)
    local atLimit = g2.stats.travel
    for _ = 1, 100 do g2:step(right) end
    H.check(g2.player.x == g2.drill.state.maxX and g2.stats.travel == atLimit,
        "cutback: holding right against the limit adds no travel (" .. atLimit .. " then " .. g2.stats.travel .. ")")

    -- Static-shot and reading drills.
    H.check(#Drills.byTheme("static") == 2, "two static drills")
    H.check(#Drills.byTheme("reading") == 2, "two reading drills")
    local newIds = { "lanes", "combo", "rain", "lookahead" }
    local function score5(def, level, driver)
        local list = {}
        for _, n in ipairs(seeds(def, level)) do list[#list + 1] = run(def, level, Drills.seed(def, level, n), driver()) end
        return list
    end
    local function worst(list)
        local w = list[1]
        for _, r in ipairs(list) do if r.score < w.score then w = r end end
        return w
    end
    local function sum(list)
        local s = 0
        for _, r in ipairs(list) do s = s + r.score end
        return s
    end
    local newPilots = {}
    for _, id in ipairs(newIds) do
        local def = Drills.get(id)
        newPilots[id] = {}
        for level = 1, 3 do
            newPilots[id][level] = score5(def, level, function() return def.pilot end)
            local a, idle = worst(newPilots[id][level]), worst(score5(def, level, function() return nil end))
            if id ~= "lookahead" then
                -- Feasibility: the pilot with its inputs held 3 ticks.
                local held = worst(score5(def, level, function() return humanLike(def, 0, 3) end))
                print(string.format("%s L%d (worst seed): pilot %d (%d hits) | held 3 ticks %d (%d hits) | idle %d (%d hits)",
                    id, level, a.score, a.hits, held.score, held.hits, idle.score, idle.hits))
                if level == 1 then H.check(held.score >= 80, id .. " L1 held 3 ticks scores A (got " .. held.score .. ")") end
                if level == 2 then H.check(held.score >= 60, id .. " L2 held 3 ticks scores B (got " .. held.score .. ")") end
            else
                -- A reaction drill: the reaction delay starts when an emitter appears.
                local function emitterOf(st) return st.emitter end
                local fast = worst(score5(def, level, function() return humanLike(def, 15, 3, emitterOf) end))
                local slow = worst(score5(def, level, function() return humanLike(def, 36, 4, emitterOf) end))
                print(string.format("%s L%d (worst seed): pilot %d (%d hits) | fast %d (%d hits, early %d/%d) | slow %d (%d hits, early %d/%d) | idle %d (%d hits)",
                    id, level, a.score, a.hits, fast.score, fast.hits, fast.metrics.early, fast.metrics.walls,
                    slow.score, slow.hits, slow.metrics.early, slow.metrics.walls, idle.score, idle.hits))
                H.check(fast.score >= 95, id .. " L" .. level .. ": fast human-like scores S (got " .. fast.score .. ")")
                if level <= 2 then
                    H.check(slow.score >= 60, id .. " L" .. level .. ": slow human-like scores B or better (got " .. slow.score .. ")")
                end
            end
        end
        local seed1 = Drills.seed(def, 1, 1)
        H.check(def.advice(newPilots[id][1][1].metrics, 1) ~= def.advice(run(def, 1, seed1, nil).metrics, 1),
            id .. ": different advice for the pilot and an idle player")
    end
    local newCases = {
        lanes = { { hits = 0, travel = 100, switches = 4 }, { hits = 1, travel = 100, switches = 4 },
            { hits = 0, travel = 900, switches = 4 } },
        combo = { { hits = 0, travel = 100, shots = 50 }, { hits = 1, travel = 100, shots = 50 },
            { hits = 0, travel = 1500, shots = 50 }, { hits = 2, travel = 1500, shots = 50 } },
        rain = { { hits = 0 }, { hits = 1 }, { hits = 5 } },
        lookahead = { { hits = 0, early = 18, walls = 18 }, { hits = 1, early = 18, walls = 18 },
            { hits = 0, early = 9, walls = 18 } },
    }
    for id, list in pairs(newCases) do
        local seen, n = {}, 0
        for _, m in ipairs(list) do
            local key = Drills.get(id).advice(m, 1)
            hasText(key, id)
            if not seen[key] then seen[key], n = true, n + 1 end
        end
        H.check(n == #list, id .. ": one advice per case (got " .. n .. ")")
    end

    -- Bullets spawned by the drill, with the nearest distance to the ship
    -- and, for each bullet, whether a live invincible emitter stands at its
    -- height and how long that emitter has been flashing.
    local function spawnsOf(def, level, seed, driver)
        local g = Game.new()
        g:configureDrill(def, level, seed)
        local list, nearest, warned = {}, math.huge, setmetatable({}, { __mode = "k" })
        g.spawnBullet = function(self, x, y, angle, speed, kind)
            local p = self.player
            nearest = math.min(nearest, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2))
            local from
            for _, e in ipairs(self.enemies) do
                if e.invincible and not e.dead and math.abs(e.y - y) < 1 then from = e end
            end
            list[#list + 1] = { x = x, tick = self.tick, emitter = from, warned = from and warned[from] or 0 }
            return Game.spawnBullet(self, x, y, angle, speed, kind)
        end
        g:start()
        local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        while g.phase == "run" do
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            if driver then driver(g, g.drill.state, inp) end
            g:step(inp)
            for _, e in ipairs(g.enemies) do warned[e] = e.warn and (warned[e] or 0) + 1 or 0 end
        end
        return list, nearest
    end
    -- Fairness: no bullet within 150 units of the ship (also for a ship
    -- flying up to the emitters), every bullet leaves a visible emitter, and
    -- every wall of lookahead is announced by its emitter's full flash.
    local lookahead = Drills.get("lookahead")
    for _, id in ipairs(newIds) do
        local def = Drills.get(id)
        for _, driver in ipairs({ def.pilot, climb }) do
            local list, nearest = spawnsOf(def, 2, Drills.seed(def, 2, 1), driver)
            local orphans, unannounced = 0, 0
            for i, s in ipairs(list) do
                if not s.emitter then orphans = orphans + 1 end
                local first = i == 1 or list[i - 1].tick ~= s.tick
                if id == "lookahead" and first and s.warned < lookahead.FLASH[2] then unannounced = unannounced + 1 end
            end
            local who = driver == climb and "climbing ship" or "pilot"
            H.check(#list > 0, id .. ": bullets fired")
            H.check(nearest >= 150, id .. ", " .. who .. ": no bullet spawned within 150 units (got " .. nearest .. ")")
            H.check(orphans == 0, id .. ", " .. who .. ": every bullet leaves a visible emitter (" .. orphans .. " not)")
            H.check(unannounced == 0, id .. ", " .. who .. ": every wall announced by a full flash (" .. unannounced .. " not)")
        end
    end
    -- lanes: the fan is re-aimed only after the emitter has flashed for a
    -- whole second without firing, and the new set puts a path through the
    -- ship, wherever it is held (centre, right, left).
    local lanes = Drills.get("lanes")
    for _, x in ipairs({ 240, 300, 170 }) do
        local g = Game.new()
        g:configureDrill(lanes, 2, Drills.seed(lanes, 2, 1)) g:start()
        g.player.x = x
        local streak, set, bad, switches, firedInFlash, aimed = 0, 0, 0, 0, 0, 0
        local still = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        while g.phase == "run" do
            local before = #g.bullets
            g:step(still)
            local st = g.drill.state
            if st.emitter.warn and #g.bullets > before then
                for i = 1, #g.bullets do if g.bullets[i].set == st.set and g.bullets[i].y == 60 then firedInFlash = firedInFlash + 1 end end
            end
            if st.set ~= set then
                switches = switches + 1
                if streak < 60 then bad = bad + 1 end
                set = st.set
                -- The ship sits on a path of the new set: no lane centre within half a step.
                local near = math.huge
                for _, c in ipairs(lanes.centres(2, st.rot, g.player.y)) do near = math.min(near, math.abs(c - g.player.x)) end
                if near > 15 then aimed = aimed + 1 end
            end
            streak = st.emitter.warn and streak + 1 or 0
        end
        local at = " (ship at x " .. x .. ")"
        H.check(g.player.x == x, "lanes: the ship held still" .. at)
        H.check(switches == 5 and bad == 0, "lanes: every switch announced by a 60-tick flash (" .. switches .. " switches, " .. bad .. " not)" .. at)
        H.check(firedInFlash == 0, "lanes: no fire during the flash" .. at)
        H.check(aimed == switches, "lanes: each new set runs a path through the ship (" .. aimed .. " of " .. switches .. ")" .. at)
    end
    -- Different attempts give different seeds and layouts: the x of the
    -- first ten bullets (rain) or of the first bullet of the first ten walls
    -- (lookahead).
    for _, id in ipairs({ "rain", "lookahead" }) do
        local def = Drills.get(id)
        local s1, s2 = Drills.seed(def, 1, 1), Drills.seed(def, 1, 2)
        local function layout(seed)
            local xs = {}
            for i, s in ipairs((spawnsOf(def, 1, seed, nil))) do
                local first = id == "rain" or i == 1 or s.tick ~= xs.lastTick
                if first and #xs < 10 then xs[#xs + 1] = s.x end
                xs.lastTick = s.tick
            end
            return table.concat(xs, ",")
        end
        H.check(s1 ~= s2 and layout(s1) ~= layout(s2), id .. ": two attempts, two seeds, two layouts")
    end

    -- lanes: a camper that never moves gets hit after every switch;
    -- dashing to the farthest new lane at each switch costs travel; a
    -- player who shifts only 5 units after a switch (toward the nearest new
    -- lane centre) and holds still stays too close to the new path.
    for level = 1, 3 do
        local seed = Drills.seed(lanes, level, 1)
        local camper = run(lanes, level, seed, nil)
        local function afterSwitch(pick, move)
            local seen, target = 0, nil
            return function(g, st, inp)
                local p = g.player
                if st.switches ~= seen then
                    seen, target = st.switches, pick(g, st, p)
                end
                if target then move(g, inp, target) end
            end
        end
        local far = run(lanes, level, seed, afterSwitch(function(g, st, p)
            local list = lanes.centres(level, st.rot, p.y)
            local a, b = list[1], list[#list]
            return math.abs(a - p.x) > math.abs(b - p.x) and a or b
        end, dodgeToward))
        local quarter = run(lanes, level, seed, afterSwitch(function(g, st, p)
            local best = p.x
            for _, x in ipairs(lanes.centres(level, st.rot, p.y)) do
                if best == p.x or math.abs(x - p.x) < math.abs(best - p.x) then best = x end
            end
            return p.x + (best > p.x and 5 or -5)
        end, toward))
        local a = newPilots.lanes[level][1]
        print(string.format("lanes L%d: pilot %d (travel %d) | camper %d (%d hits) | far side %d (%d hits, travel %d) | 5-unit shift %d (%d hits)",
            level, a.score, a.metrics.travel, camper.score, camper.hits, far.score, far.hits, far.metrics.travel, quarter.score, quarter.hits))
        H.check(camper.score < 60, "lanes L" .. level .. ": never moving at the switches scores below B (got " .. camper.score .. ")")
        H.check(far.score < a.score, "lanes L" .. level .. ": dashing to the far side scores lower (" .. far.score .. " vs " .. a.score .. ")")
        if level == 3 then
            H.check(quarter.score < a.score, "lanes L3: a 5-unit shift scores lower (" .. quarter.score .. " vs " .. a.score .. ")")
        end
    end

    -- combo: dodging every aimed shot with a 60-unit full-speed dash runs
    -- into the fans and over the travel budget.
    local combo = Drills.get("combo")
    for level = 1, 3 do
        local seen, target, dir = 0, nil, 1
        local dash = run(combo, level, Drills.seed(combo, level, 1), function(g, st, inp)
            local x = g.player.x
            if st.shots ~= seen then
                seen = st.shots
                if math.abs(x - 240) > 120 then dir = x > 240 and -1 or 1 end
                target = x + 60 * dir
            end
            if target then toward(g, inp, target) end
        end)
        local a = newPilots.combo[level][1]
        print(string.format("combo L%d: 60-unit dashes %d (%d hits, travel %d) | pilot travel %d of %d",
            level, dash.score, dash.hits, dash.metrics.travel, a.metrics.travel, 14 * a.metrics.shots))
        H.check(dash.score < a.score and dash.score < 80,
            "combo L" .. level .. ": long dashes score lower and below A (" .. dash.score .. " vs " .. a.score .. ")")
    end

    -- rain: reading ahead pays. Pilot.dodge with a 10-tick horizon (a player
    -- who only looks at the bullets next to the ship) scores lower than the
    -- pilot over the five seeds.
    local rain = Drills.get("rain")
    for level = 1, 3 do
        local short = score5(rain, level, function()
            return function(g, _, inp) Pilot.dodge(g, inp, { horizon = 10 }) end
        end)
        local a = newPilots.rain[level]
        print(string.format("rain L%d, five seeds: pilot %d | 10-tick horizon %d", level, sum(a), sum(short)))
        H.check(sum(short) < sum(a), "rain L" .. level .. ": a 10-tick horizon scores lower (" .. sum(short) .. " vs " .. sum(a) .. ")")
    end

    -- lookahead: a player who reacts to the falling wall, not to the flash
    -- (it holds the centre and only leaves once a wall over it is falling),
    -- is never early and scores lower.
    for level = 1, 3 do
        local late = score5(lookahead, level, function()
            return function(g, _, inp)
                local p, lo, hi = g.player, math.huge, -math.huge
                for _, b in ipairs(g.bullets) do
                    if b.vy > 0 and b.y < p.y then lo, hi = math.min(lo, b.x), math.max(hi, b.x) end
                end
                local x = 240
                if p.x > lo - 12 and p.x < hi + 12 then x = (lo + hi) / 2 < 240 and 360 or 120 end
                toward(g, inp, x)
            end
        end)
        local early, scores = 0, {}
        for i, r in ipairs(late) do
            early = early + r.metrics.early
            scores[i] = r.score .. "/" .. newPilots.lookahead[level][i].score
        end
        print(string.format("lookahead L%d: reacting to the wall, early %d, score / pilot %s", level, early, table.concat(scores, " ")))
        H.check(early == 0 and sum(late) < sum(newPilots.lookahead[level]),
            "lookahead L" .. level .. ": reacting to the falling wall is never early and scores lower")
    end

    -- Attack and bomb drills.
    H.check(#Drills.list() == 13, "thirteen drills")
    for _, theme in ipairs(Drills.THEMES) do
        H.check(#Drills.byTheme(theme) >= 2, "theme " .. theme .. ": two drills or more (got " .. #Drills.byTheme(theme) .. ")")
    end
    local priority, bomb = Drills.get("priority"), Drills.get("bomb")

    -- priority: focused fire from directly below the starting row destroys
    -- a big ship in KILL ticks (the hit points are the most that fit).
    local bare = { id = "bare", duration = { 45, 45, 45 }, bombs = 0, setup = function() return {} end,
        metrics = function() return {} end, score = function() return 0 end }
    for level = 1, 3 do
        local g = Game.new()
        g:configureDrill(bare, level, 1) g:start()
        local e = g:spawn({ shape = "big", x = g.player.x, y = 80, hp = priority.hpFor(priority.KILL[level]),
            move = { kind = "straight", vx = 0, vy = 0 } })
        local fire, ticks = { dx = 0, dy = 0, fire = true, focus = true, bomb = false }, 0
        while not e.killed and ticks < 200 do
            g:step(fire)
            ticks = ticks + 1
        end
        H.check(ticks <= priority.KILL[level] and ticks > priority.KILL[level] - 4,
            "priority L" .. level .. ": focused fire from below destroys a big ship in " .. priority.KILL[level] .. " ticks (got " .. ticks .. ")")
    end
    -- priority, fairness: no bullet within 150 units of the ship (also for a
    -- ship flying up), every bullet leaves a live big ship (the squares
    -- never fire) after its full flash, every big ship appears 60 units or
    -- more from the ship (at most DIST[2]), the squares stay above the
    -- floor, and a level 1 run meets at least eight big ships.
    local function priorityRun(level, seed, driver)
        local g = Game.new()
        g:configureDrill(priority, level, seed)
        local out = { nearest = math.huge, orphans = 0, fromSquares = 0, early = 0, near = 0, far = 0, squareY = -math.huge }
        local warned, fired = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
        g.spawnBullet = function(self, x, y, angle, speed, kind)
            local p = self.player
            out.nearest = math.min(out.nearest, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2))
            local from
            for _, e in ipairs(self.enemies) do
                if not e.dead and e.x == x and e.y == y then from = e end
            end
            if not from then
                out.orphans = out.orphans + 1
            elseif from.shape ~= "big" then
                out.fromSquares = out.fromSquares + 1
            elseif not fired[from] then
                fired[from] = true
                if (warned[from] or 0) < priority.FLASH[level] then out.early = out.early + 1 end
            end
            return Game.spawnBullet(self, x, y, angle, speed, kind)
        end
        g:start()
        local inp, last = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }, nil
        while g.phase == "run" do
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            if driver then driver(g, g.drill.state, inp) end
            g:step(inp)
            local big = g.drill.state.big
            if big ~= last then
                last = big
                local d = math.abs(big.e.x - g.player.x)
                if d < 60 then out.near = out.near + 1 end
                if d > priority.DIST[2] then out.far = out.far + 1 end
            end
            for _, e in ipairs(g.enemies) do
                warned[e] = e.warn and (warned[e] or 0) + 1 or 0
                if e.shape == "square" then out.squareY = math.max(out.squareY, e.y) end
            end
        end
        return out, g.result
    end
    for level = 1, 3 do
        for _, driver in ipairs({ priority.pilot, climb }) do
            local who = (driver == climb and "climbing ship" or "pilot") .. " L" .. level
            local out, r = priorityRun(level, Drills.seed(priority, level, 1), driver)
            H.check(out.nearest >= 150, "priority, " .. who .. ": no bullet spawned within 150 units (got " .. out.nearest .. ")")
            H.check(out.orphans == 0 and out.fromSquares == 0,
                "priority, " .. who .. ": every bullet leaves a big ship (" .. out.orphans .. " orphans, " .. out.fromSquares .. " from squares)")
            H.check(out.early == 0, "priority, " .. who .. ": every stream announced by a full flash (" .. out.early .. " not)")
            H.check(out.near == 0 and out.far == 0,
                "priority, " .. who .. ": big ships 60 to " .. priority.DIST[2] .. " units away (" .. out.near .. " nearer, " .. out.far .. " farther)")
            H.check(out.squareY < Floor.Y, "priority, " .. who .. ": the squares stay above the floor (y " .. out.squareY .. ")")
            if level == 1 then H.check(r.metrics.total >= 8, "priority, " .. who .. ": eight big ships or more (got " .. r.metrics.total .. ")") end
        end
    end
    -- priority: the human anchors (the reaction delay starts when a big
    -- ship appears), then the technique drivers. "Lowest" always shoots the
    -- lowest square and never the big ship; "wide" is the pilot without
    -- focus; "skip" holds its fire during the first big ship's flash (then
    -- plays as the pilot): its stream must be survivable.
    local function bigOf(st) return st.big end
    local function lowestSquare(g)
        local best
        for _, e in ipairs(g.enemies) do
            if not e.dead and e.shape == "square" and (not best or e.y > best.y) then best = e end
        end
        return best
    end
    local function under(g, inp, target)
        local p = g.player
        inp.fire = true
        if target and math.abs(target.x - p.x) > 1.2
            and Pilot.pathClear(g, p.x, p.y, (target.x > p.x and 1 or -1) * Game.SPEED_TICK, 10, 2) then
            Pilot.toward(inp, g, target.x, p.y, 10)
            inp.focus = math.abs(target.x - p.x) < 12
        elseif not Pilot.clear(g, p.x, p.y, 10, 2) then
            Pilot.dodge(g, inp)
        else
            inp.focus = target ~= nil
        end
    end
    local function line(name, r) return string.format("%s %d (%d/%d, %d hits)", name, r.score, r.metrics.timely, r.metrics.total, r.hits) end
    for level = 1, 3 do
        local function all(make) return score5(priority, level, make) end
        local a = worst(all(function() return priority.pilot end))
        local fast = worst(all(function() return humanLike(priority, 15, 3, bigOf) end))
        local slow = worst(all(function() return humanLike(priority, 36, 4, bigOf) end))
        local idle = worst(all(function() return nil end))
        local lowest = worst(all(function() return function(g, _, inp) under(g, inp, lowestSquare(g)) end end))
        local wide = worst(all(function() return function(g, st, inp) priority.pilot(g, st, inp) inp.focus = false end end))
        local skips = all(function()
            local first
            return function(g, st, inp)
                first = first or st.big
                if first and st.big == first and not first.fired then
                    if not Pilot.clear(g, g.player.x, g.player.y, 10, 2) then Pilot.dodge(g, inp) end
                else
                    priority.pilot(g, st, inp)
                end
            end
        end)
        local skip, skipHits = worst(skips), 0
        for _, r in ipairs(skips) do skipHits = math.max(skipHits, r.hits) end
        print(string.format("priority L%d (worst seed, score (timely/total, hits)): %s | %s | %s | %s | %s | %s | %s",
            level, line("pilot", a), line("fast", fast), line("slow", slow), line("idle", idle), line("lowest", lowest),
            line("wide", wide), line("skip first", skip)))
        H.check(fast.score >= 95, "priority L" .. level .. ": fast human-like scores S (got " .. fast.score .. ")")
        if level <= 2 then
            H.check(slow.score >= 60, "priority L" .. level .. ": slow human-like scores B or better (got " .. slow.score .. ")")
        end
        H.check(lowest.score < a.score and lowest.score < 60,
            "priority L" .. level .. ": shooting the lowest ship scores lower and below B (" .. lowest.score .. " vs " .. a.score .. ")")
        H.check(skip.score < a.score and skipHits <= 1,
            "priority L" .. level .. ": a big ship let through costs its point, its stream at most one hit (" .. skip.score .. ", " .. skipHits .. " hits)")
    end

    -- bomb, fairness and layout: no bullet within 150 units of the ship;
    -- aimed shots leave the emitter, aimed at the ship; every wall is
    -- announced by a full warning and is a full row of bullets 9 units
    -- apart, with no gap (closed) or one gap of the level's width whose
    -- centre is 40 to 150 units from the ship and inside the playfield.
    local GAP, WARN = { 70, 60, 50 }, { 48, 40, 32 }
    local function bombRun(level, seed, driver)
        local g = Game.new()
        g:configureDrill(bomb, level, seed)
        local out = { nearest = math.huge, badAimed = 0, badWall = 0, badGap = 0, unannounced = 0, kinds = {} }
        local xs = {}
        g.spawnBullet = function(self, x, y, angle, speed, kind)
            local p = self.player
            out.nearest = math.min(out.nearest, math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2))
            if kind == "aimed" then
                if x ~= 240 or y ~= 60 or math.abs(angle - atan2(p.y - y, p.x - x)) > 1e-9 then out.badAimed = out.badAimed + 1 end
            else
                xs[#xs + 1] = x
            end
            return Game.spawnBullet(self, x, y, angle, speed, kind)
        end
        g:start()
        local inp, last, streak = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }, nil, 0
        while g.phase == "run" do
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            if driver then driver(g, g.drill.state, inp) end
            if inp.bomb then g.bombRequested = true end
            xs = {}
            g:step(inp)
            local st = g.drill.state
            if st.wall ~= last then
                local w = st.wall
                last = w
                out.kinds[#out.kinds + 1] = w.kind
                if streak < WARN[level] then out.unannounced = out.unannounced + 1 end
                table.sort(xs)
                local wide = 0
                for i = 2, #xs do
                    local d = xs[i] - xs[i - 1]
                    if math.abs(d - 9) > 1e-9 then
                        if w.kind == "open" and math.abs(d - GAP[level]) < 1e-9 and math.abs((xs[i] + xs[i - 1]) / 2 - w.gap) < 1e-9 then
                            wide = wide + 1
                        else
                            out.badWall = out.badWall + 1
                        end
                    end
                end
                if xs[1] > 9 or xs[#xs] < Game.W - 9 or wide ~= (w.kind == "open" and 1 or 0) then out.badWall = out.badWall + 1 end
                if w.kind == "open" then
                    local d = math.abs(w.gap - g.player.x)
                    if d < 40 or d > 150 or w.gap - GAP[level] / 2 < 0 or w.gap + GAP[level] / 2 > Game.W then out.badGap = out.badGap + 1 end
                end
            end
            streak = (st.warnUntil and g.tick < st.warnUntil) and streak + 1 or 0
        end
        return out, g.result
    end
    local function hug(dx) return function(_, _, inp) inp.dx = dx end end
    for level = 1, 3 do
        for _, d in ipairs({ { "pilot", bomb.pilot }, { "climbing ship", climb }, { "ship at the left", hug(-1) },
            { "ship at the right", hug(1) } }) do
            local who = d[1] .. " L" .. level
            local out = bombRun(level, Drills.seed(bomb, level, 1), d[2])
            H.check(#out.kinds >= 4, "bomb, " .. who .. ": walls fall (got " .. #out.kinds .. ")")
            H.check(out.nearest >= 150, "bomb, " .. who .. ": no bullet spawned within 150 units (got " .. out.nearest .. ")")
            H.check(out.badAimed == 0, "bomb, " .. who .. ": aimed shots from the emitter, at the ship (" .. out.badAimed .. " not)")
            H.check(out.unannounced == 0, "bomb, " .. who .. ": every wall announced by a full warning (" .. out.unannounced .. " not)")
            H.check(out.badWall == 0, "bomb, " .. who .. ": walls are full rows, 9 units apart, one gap or none (" .. out.badWall .. " not)")
            H.check(out.badGap == 0, "bomb, " .. who .. ": gaps 40 to 150 units from the ship, inside the field (" .. out.badGap .. " not)")
        end
    end
    -- bomb: the kinds of wall come from the seed, never three of a kind in
    -- a row, at least two of each per run.
    local layouts = {}
    for level = 1, 3 do
        for n = 1, 10 do
            local kinds = bombRun(level, Drills.seed(bomb, level, n), nil).kinds
            local count, run3 = { open = 0, closed = 0 }, false
            for i, k in ipairs(kinds) do
                count[k] = count[k] + 1
                if i >= 3 and kinds[i - 1] == k and kinds[i - 2] == k then run3 = true end
            end
            if level == 1 then layouts[table.concat(kinds, ",")] = true end
            H.check(not run3 and count.open >= 2 and count.closed >= 2,
                "bomb L" .. level .. " seed " .. n .. ": kinds mixed (" .. table.concat(kinds, ",") .. ")")
        end
    end
    local variety = 0
    for _ in pairs(layouts) do variety = variety + 1 end
    H.check(variety >= 2, "bomb: different attempts, different sequences of walls (got " .. variety .. ")")
    -- bomb: the human anchors (the reaction delay starts when a wall
    -- appears), then the technique drivers: bombing whenever the cooldown
    -- allows, bombing every wall as soon as it appears, never bombing.
    local function wallOf(st) return st.wall end
    local function bline(name, r)
        return string.format("%s %d (%d/%d, %d wasted, %d hits)", name, r.score, r.metrics.good, r.metrics.walls, r.metrics.wasted, r.hits)
    end
    for level = 1, 3 do
        local function all(make) return score5(bomb, level, make) end
        local a = worst(all(function() return bomb.pilot end))
        local fast = worst(all(function() return humanLike(bomb, 15, 3, wallOf) end))
        local slow = worst(all(function() return humanLike(bomb, 36, 4, wallOf) end))
        local idle = worst(all(function() return nil end))
        local spam = worst(all(function() return function(_, _, inp) inp.bomb = true end end))
        local eager = worst(all(function()
            local seen
            return function(g, st, inp)
                bomb.pilot(g, st, inp)
                inp.bomb = st.wall ~= seen
                seen = st.wall
            end
        end))
        local never = worst(all(function() return function(g, st, inp) bomb.pilot(g, st, inp) inp.bomb = false end end))
        print(string.format("bomb L%d (worst seed, score (good/walls, wasted, hits)): %s | %s | %s | %s | %s | %s | %s",
            level, bline("pilot", a), bline("fast", fast), bline("slow", slow), bline("idle", idle), bline("whenever", spam),
            bline("every wall", eager), bline("never", never)))
        H.check(fast.score >= 95, "bomb L" .. level .. ": fast human-like scores S (got " .. fast.score .. ")")
        if level <= 2 then
            H.check(slow.score >= 60, "bomb L" .. level .. ": slow human-like scores B or better (got " .. slow.score .. ")")
        end
        H.check(spam.score < 60, "bomb L" .. level .. ": bombing whenever possible scores below B (got " .. spam.score .. ")")
        H.check(eager.score < 60, "bomb L" .. level .. ": bombing every wall scores below B (got " .. eager.score .. ")")
        H.check(never.score < 60, "bomb L" .. level .. ": never bombing scores below B (got " .. never.score .. ")")
    end

    -- bomb: a closed wall that has already hit the ship was not bombed in
    -- time, even when a bomb clears it before it leaves the screen: a late
    -- bomb (not a wasted one), and not a wall handled well.
    for level = 1, 3 do
        local st
        local _, r = bombRun(level, Drills.seed(bomb, level, 1), function(g, s, inp)
            st = s
            for _, w in ipairs(s.list) do
                if w.kind == "closed" and w.hit and not w.cleared then inp.bomb = true end
            end
        end)
        local late = 0
        for _, w in ipairs(st.list) do
            if w.kind == "closed" and w.hit and w.cleared then late = late + 1 end
        end
        local m = r.metrics
        H.check(late >= 1, "bomb L" .. level .. ": the driver bombs walls that hit it (got " .. late .. ")")
        H.check(m.bombed == 0 and m.good == m.passed and m.wasted == 0,
            "bomb L" .. level .. ": a wall that hit is not bombed in time (bombed " .. m.bombed .. ", wasted " .. m.wasted .. ")")
        H.check(bomb.advice(m, level) == "advice.bomb.late", "bomb L" .. level .. ": advice for a late bomb")
    end

    -- Advice: different for the pilot and an idle player; one per case.
    for _, def in ipairs({ priority, bomb }) do
        local seed1 = Drills.seed(def, 1, 1)
        H.check(def.advice(run(def, 1, seed1, def.pilot).metrics, 1) ~= def.advice(run(def, 1, seed1, nil).metrics, 1),
            def.id .. ": different advice for the pilot and an idle player")
    end
    local attackCases = {
        priority = { { timely = 13, total = 13, hits = 0 }, { timely = 13, total = 13, hits = 1 },
            { timely = 9, total = 13, hits = 0 } },
        bomb = { { good = 9, walls = 9, wasted = 0, hits = 0, bombed = 5, passed = 4, closed = 5 },
            { good = 8, walls = 9, wasted = 0, hits = 1, bombed = 4, passed = 4, closed = 5 },
            { good = 9, walls = 9, wasted = 2, hits = 0, bombed = 5, passed = 4, closed = 5 },
            { good = 8, walls = 9, wasted = 0, hits = 1, bombed = 5, passed = 3, closed = 5 },
            { good = 9, walls = 9, wasted = 0, hits = 1, bombed = 5, passed = 4, closed = 5 } },
    }
    for id, list in pairs(attackCases) do
        local seen, n = {}, 0
        for _, m in ipairs(list) do
            local key = Drills.get(id).advice(m, 1)
            hasText(key, id)
            if not seen[key] then seen[key], n = true, n + 1 end
        end
        H.check(n == #list, id .. ": one advice per case (got " .. n .. ")")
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
