-- Visual check driver, run in real LÖVE by tests/visual.sh (never directly).
-- The script installs this file as main.lua of a copy of the project and the
-- real main.lua as app_main.lua. The driver plays a scenario: key presses and
-- screenshots scheduled in real seconds (the display may run at 120 Hz, so
-- frames are not a unit of time), then quits. Screenshots land in the save
-- folder of the test identity; the script copies them out.
--
-- Usage (through the script): tests/visual.sh <scenario>

local TEST_IDENTITY = "shmup-training-test"

-- Any error, in the driver or the program: print it and quit with status 3
-- instead of showing LÖVE's error screen.
function love.errorhandler(msg)
    print("visual driver: error: " .. debug.traceback(tostring(msg), 2))
    return function() return 3 end
end

-- Never run against the owner's save: the script rewrites the identity.
if love.filesystem.getIdentity() ~= TEST_IDENTITY then
    error("identity is '" .. tostring(love.filesystem.getIdentity()) .. "', expected '"
        .. TEST_IDENTITY .. "': run through tests/visual.sh")
end

require("app_main")

----------------------------------------------------------------------------
-- Schedule
----------------------------------------------------------------------------

local queue = {}        -- { t = seconds, fn = function }, in time order
local cursor = 0        -- scheduling time while a scenario is being built
local shots = 0
local frozen = false    -- program updates suspended: the same frame is drawn again

local function wait(seconds) cursor = cursor + seconds end
local function at(fn) queue[#queue + 1] = { t = cursor, fn = fn } end

local function press(key) at(function() love.keypressed(key, key, false) end) end
local function release(key) at(function() love.keyreleased(key, key) end) end
local function tap(key) press(key) wait(0.1) release(key) wait(0.2) end

local function shot(name)
    shots = shots + 1
    local file = string.format("%03d-%s.png", shots, name)
    at(function() love.graphics.captureScreenshot(file) end)
    -- The capture happens at the end of the frame: nothing else in it.
    wait(0.2)
end

-- Suspends / resumes the program's updates, to capture one moment several ways.
-- Freezes at the first frame where cond() is true (checked after each
-- update). unfreeze() also disarms a condition that never came true.
local freezeCond = nil
local function freeze() at(function() frozen = true end) end
local function unfreeze() at(function() frozen, freezeCond = false, nil end) end
local function freezeWhen(cond) at(function() freezeCond = cond end) end

-- The program's settings (the modules are shared with app_main).
local function settings() return require("src.profiles").data.settings end
local function set(name, value) at(function() settings()[name] = value end) end

local function quit()
    wait(1)     -- let the last screenshot be written
    at(function() love.event.quit(0) end)
end

local function lang(code) at(function() require("src.i18n").set(code) end) end

-- One frozen moment in several languages and rotations: { lang, rotation }.
local function views(name, list)
    freeze()
    for _, v in ipairs(list) do
        lang(v[1]) set("rotation", v[2]) wait(0.15)
        shot(name .. "-" .. v[1] .. "-r" .. v[2])
    end
    lang("en") set("rotation", 0) wait(0.1)
    unfreeze()
end

-- A seeded history in memory (nothing is recorded or saved): about 120
-- attempts over twelve days and two layouts, varied belts, one level tried
-- without a grade (herding L2, every score under 40), nine days of training
-- and seven badges.
local function seedHistory()
    local Progress = require("src.progress")
    -- { drill, level, attempts, first score, last score }
    local SERIES = {
        { "tap", 1, 12, 70, 97 }, { "tap", 2, 10, 60, 86 }, { "tap", 3, 34, 38, 86 },
        { "reach", 1, 8, 60, 86 }, { "reach", 2, 5, 58, 70 }, { "focus", 1, 6, 55, 72 },
        { "tapdodge", 1, 7, 65, 88 }, { "tapdodge", 2, 4, 52, 68 }, { "stream", 1, 6, 55, 74 },
        { "stream", 2, 4, 60, 68 }, { "cutback", 1, 5, 58, 72 }, { "herd", 1, 3, 42, 50 },
        { "herd", 2, 2, 22, 31 },
        { "lanes", 1, 5, 58, 72 }, { "combo", 1, 3, 42, 52 }, { "rain", 1, 2, 30, 45 },
        { "lookahead", 1, 1, 52, 52 }, { "priority", 1, 4, 60, 74 }, { "bomb", 1, 3, 40, 55 },
    }
    local now, list, seed = Progress.clock(), {}, 7
    local function noise()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed % 9 - 4
    end
    for _, sr in ipairs(SERIES) do
        local n = sr[3]
        for i = 1, n do
            local base = (n == 1) and sr[4] or sr[4] + (sr[5] - sr[4]) * (i - 1) / (n - 1)
            local score = math.max(0, math.min(100, math.floor(base + noise() + 0.5)))
            list[#list + 1] = { t = now - (n - i) * 7 * 3600 - #list, d = sr[1], l = sr[2], s = score, h = 0,
                p = (i % 4 == 0) and 2 or 1, src = "free", m = {} }
        end
    end
    table.sort(list, function(a, b) return a.t < b.t end)
    Progress.data.attempts = list
    local day = 86400
    for back, seconds in pairs({ [0] = 840, [1] = 1260, [2] = 600, [3] = 900, [5] = 1500, [6] = 720,
        [7] = 480, [9] = 1100, [11] = 300 }) do
        Progress.data.days[Progress.dayOf(now - back * day)] = seconds
    end
    for id, back in pairs({ first_steps = 11, student = 10, first_s = 6, streak_3 = 1, attempts_100 = 0,
        both_hands = 3, regular_1 = 9 }) do
        Progress.data.badges[id] = now - back * day
    end
end

-- Lets the drill's own autopilot stand in for the player's hands during an
-- attempt ("your turn"), so that a picture shows the pattern played well.
-- Outside an attempt the real inputs are read as usual.
local function pilotPlays()
    local Input = require("src.input")
    local Drill = require("src.scenes.drill")
    local direction, isDown = Input.direction, Input.isDown
    local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
    local planned = nil     -- tick the autopilot last planned for: once per tick
    local function plan()
        local g = Drill.runGame
        if Drill.phase ~= "run" or not (g and g.drill and g.drill.state) then return false end
        if planned ~= g.tick then
            planned = g.tick
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            Drill.def.pilot(g, g.drill.state, inp)
        end
        return true
    end
    Input.direction = function()
        if plan() then return inp.dx, inp.dy end
        return direction()
    end
    Input.isDown = function(action)
        if plan() and (action == "fire" or action == "focus") then return inp[action] end
        return isDown(action)
    end
end

-- The moment of each demonstration worth a picture: { drill, level, extra
-- seconds before the condition is armed, condition on the demonstration's
-- game }. Level 2 unless noted. Reach: the ghost holds inside the mark (the
-- progress arc shows). Focus: the ghost threads a row. The aimed-shot
-- drills a few seconds in, once the pattern is established (cutback:
-- half-way through its first cutback; herd: a stream landing on the bait
-- side, the ghost in the zone). Lanes at level 1 (to see the lane ticks)
-- after the first switch, 8.5 s in, the ghost in its new lane as the new fan
-- comes down. Combo and rain once the pattern is established. Lookahead
-- while an emitter flashes and the ghost is already crossing. Priority
-- while a big ship flashes with the ghost under it, firing.
local function established(g) return g.tick >= 280 end
local DEMO_MOMENTS = {
    { "reach", 2, 0, function(g) return g.drill.state.held >= 6 end },
    { "focus", 2, 0, function(g)
        local p = g.player
        for _, b in ipairs(g.bullets) do
            if math.abs(b.y - p.y) < 4 and math.abs(b.x - p.x) < 24 then return true end
        end
        return false
    end },
    { "tapdodge", 2, 0, established },
    { "stream", 2, 0, established },
    { "cutback", 2, 0, function(g)
        local ps = g.drill.state.pilot
        return ps.phase == "back" and math.abs(g.player.x - ps.from) >= 25
    end },
    { "herd", 2, 0, function(g)
        if g.drill.state.phase ~= "stream" or g.player.x < 300 then return false end
        for _, b in ipairs(g.bullets) do
            if b.y > 420 then return true end
        end
        return false
    end },
    { "lanes", 1, 9.0, function(g)
        local st = g.drill.state
        return st.switches >= 1 and st.pilot.there and g.tick - st.since >= 170
    end },
    { "combo", 2, 0, established },
    { "rain", 2, 0, established },
    { "lookahead", 2, 0, function(g)
        local e = g.drill.state.emitter
        return e ~= nil and e.warn and math.abs(g.player.x - 240) < 40
    end },
    { "priority", 2, 0, function(g)
        local big = g.drill.state.big
        return big ~= nil and not big.e.dead and big.e.warn and math.abs(g.player.x - big.e.x) < 2 and #g.shots >= 9
    end },
}

-- The reflex bomb demonstration just after the ghost bombs a wall with no
-- gap, the shockwave half-way.
local function bombed(g)
    if g.phase ~= "run" then return false end
    for _, f in ipairs(g.fx) do
        if f.kind == "bomb" and f.life <= 24 then return true end
    end
    return false
end

-- Opens the drill of `moment` on its tutorial card (never seen yet in the
-- test identity), starts the demonstration, freezes it at the moment's
-- condition, calls capture(name, level) `hold` seconds later (default 4),
-- then leaves the drill from the pause list.
local function demoOf(moment, capture, hold)
    local id, level, later, cond = moment[1], moment[2], moment[3], moment[4]
    at(function()
        require("src.scenes").switch("drill", { drill = id, level = level, source = "free", returnTo = "drills" })
    end)
    wait(0.5) tap("return")                         -- tutorial card: watch the demonstration
    wait(1.5 + later)
    freezeWhen(function()
        local g = require("src.scenes.drill").demoGame
        return g ~= nil and g.drill ~= nil and g.drill.state ~= nil and cond(g)
    end)
    wait(hold or 4.0) capture("demo-" .. id, level)
    unfreeze()
    tap("escape") tap("up") tap("return")           -- pause, quit the drill
    wait(0.5)
end

----------------------------------------------------------------------------
-- Scenarios
----------------------------------------------------------------------------

-- Define each scenario as `function SCENARIOS.<name>()` at the start of a
-- line: tests/visual.sh reads these lines to check the name before running.
local SCENARIOS = {}

-- Home screen, free play standby, a bullet-pattern session, a wave session,
-- the pause menu.
function SCENARIOS.freeplay()
    wait(1.0) shot("home")
    tap("down") tap("down") tap("return")           -- third row: free play
    wait(1.0) shot("freeplay-standby")
    tap("return")                                   -- bullet patterns
    press("z")                                      -- fire held
    wait(1.0) press("left") wait(0.6) release("left")
    wait(1.5) press("right") wait(0.8) release("right")
    wait(2.4) shot("session-patterns")
    release("z")
    tap("escape")                                   -- pause menu
    for _ = 1, 5 do tap("down") end                 -- "Mode" row
    tap("right")                                    -- enemy waves, back to standby
    tap("escape")                                   -- resume
    tap("return")                                   -- wave session
    press("z")
    wait(1.5) press("left") wait(0.5) release("left")
    wait(1.5) press("right") wait(1.0) release("right")
    wait(1.8) shot("session-waves")
    release("z")
    tap("escape")
    wait(0.5) shot("pause")
    quit()
end

-- Settings screen, then the same frozen moment of a dense bullet-pattern
-- session at glow high, low and off, a bomb shockwave mid-ring and a frame
-- rotated by 90°, both at high.
function SCENARIOS.glow()
    set("glow", "high") set("difficulty", 3) set("seed", 1) set("rotation", 0)
    wait(1.0)
    for _ = 1, 4 do tap("down") end tap("return")    -- fifth row: settings
    wait(1.0) shot("settings")
    tap("escape")
    tap("up") tap("up") tap("return")               -- free play
    wait(0.5)
    tap("return")                                   -- bullet patterns
    press("z")
    wait(1.0) press("left") wait(0.6) release("left")
    wait(2.0) press("right") wait(0.8) release("right")
    wait(1.5)
    freeze()
    shot("glow-high")
    set("glow", "low") wait(0.1) shot("glow-low")
    set("glow", "off") wait(0.1) shot("glow-off")
    set("glow", "high") wait(0.1)
    unfreeze()
    press("x") wait(0.3)                            -- bomb: 36 ticks, half-way at 18
    freeze() shot("bomb-high") unfreeze()
    release("x")
    wait(1.0)
    set("rotation", 1) wait(0.5)
    freeze() shot("rotation1-high") unfreeze()
    release("z")
    set("rotation", 0)
    quit()
end

-- Drill library, then every phase of the precision tap drill: tutorial card,
-- demonstration (ghost), countdown, run, pause and result card, in English
-- and in Japanese. The run is cut short (its clock moved to the last second)
-- so that the result card comes without waiting 40 s; three earlier
-- attempts recorded just before give it a usual score to compare with.
-- Then the library with grades from recorded attempts, and the
-- demonstrations of the other drills (level 2 unless noted below).
-- Attempts are recorded through Progress, in the test identity's save folder.
function SCENARIOS.drill()
    local function both(name)
        freeze()
        shot(name)
        lang("ja") wait(0.1) shot(name .. "-ja")
        lang("en") wait(0.1)
        unfreeze()
    end
    set("rotation", 0)
    wait(1.0)
    tap("down") tap("return")                       -- second row: drills
    wait(0.8) both("library")
    tap("return")                                   -- the recommended drill
    wait(0.8) both("tutorial")
    tap("return")
    wait(2.5) both("demo")
    tap("return")
    wait(0.3) both("countdown")
    wait(2.0)
    for _ = 1, 3 do                                 -- a few taps toward the gate
        press("right") wait(0.08) release("right") wait(0.5)
        press("left") wait(0.08) release("left") wait(0.5)
    end
    both("run")
    tap("escape")
    wait(0.3) both("paused")
    tap("escape")                                   -- resume
    local function record(drill, level, scores)
        local Progress = require("src.progress")
        for _, score in ipairs(scores) do
            Progress.record({ drill = drill, level = level, score = score, metrics = {}, hits = 0, source = "free", ticks = 0 })
        end
    end
    at(function()
        -- Usual score 75. Added to the history directly: recording them would
        -- earn "first steps" here, and the real attempt on the card must earn it.
        local Progress = require("src.progress")
        for _, score in ipairs({ 70, 75, 78 }) do
            Progress.data.attempts[#Progress.data.attempts + 1] = { t = Progress.clock(), d = "tap", l = 1, s = score,
                h = 0, p = require("src.profiles").data.active, src = "free", m = {} }
        end
        local g = require("src.scenes.drill").runGame
        g.drill.state.gates = 40                    -- an A (83), to see a grade badge, "+8" and a new best
        g.tick = g.total - 30
    end)
    wait(1.5) both("result")                        -- first steps earned by this attempt: one badge line
    -- Worst case: five new badges (three lines and "+2") on the card.
    at(function()
        require("src.scenes.drill").last.badges = { "first_steps", "first_s", "theme_control", "both_hands", "grand_master" }
    end)
    wait(0.3) both("result-badges")
    -- Back to the library with grades from recorded attempts: tap S, B and
    -- C dimmed (one attempt), reach C and A dimmed (two attempts), tapdodge
    -- none (the next drill). The file is read back first (LuaJIT path).
    at(function()
        record("tap", 1, { 96, 98, 99 })
        record("tap", 2, { 62, 65, 70 })
        record("tap", 3, { 45 })
        record("reach", 1, { 42, 45, 50 })
        record("reach", 2, { 88, 88 })
        local Progress = require("src.progress")
        local n = #Progress.data.attempts
        Progress.load()
        assert(#Progress.data.attempts == n and n == 16, "progress read back: " .. #Progress.data.attempts .. " of " .. n)
    end)
    tap("escape")
    wait(0.8) shot("library-grades")
    -- The demonstrations of the other drills, each at its moment
    -- (DEMO_MOMENTS). Then one bomb demonstration (a second one would skip
    -- the tutorial card, and with it the demonstration): frozen as an open
    -- wall falls with the ghost on its way to the gap, then just after the
    -- ghost bombs a closed wall, the shockwave half-way. The first two
    -- walls are one open, one closed, in either order.
    for _, moment in ipairs(DEMO_MOMENTS) do
        demoOf(moment, function(name, level) shot(name .. "-l" .. level) end)
    end
    local function bombDemo() return require("src.scenes.drill").demoGame end
    at(function()
        require("src.scenes").switch("drill", { drill = "bomb", level = 2, source = "free", returnTo = "drills" })
    end)
    wait(0.5) tap("return")
    freezeWhen(function()
        local g = bombDemo()
        local w = g and g.drill and g.drill.state and g.drill.state.wall
        if not w or w.kind ~= "open" or w.cleared then return false end
        return 12 + w.vy * (g.tick - w.tick) > 60 and math.abs(g.player.x - w.gap) > 25
    end)
    wait(10.0) shot("demo-bomb-l2-open")
    unfreeze()
    freezeWhen(function()
        local g = bombDemo()
        return g ~= nil and bombed(g)
    end)
    wait(10.0) shot("demo-bomb-l2-bombed")
    unfreeze()
    tap("escape") tap("up") tap("return")
    wait(0.5)
    quit()
end

-- The screenshot of the README: an attempt in progress ("your turn") of the
-- static-and-aimed drill at level 2. The drill's own autopilot stands in for
-- the player's hands, so the picture shows the pattern being played well.
function SCENARIOS.readme()
    set("rotation", 0)
    wait(1.0)
    at(function()
        pilotPlays()
        require("src.scenes").switch("drill", { drill = "combo", level = 2, source = "free", returnTo = "drills", tutorial = false })
    end)
    freezeWhen(function()
        local Drill = require("src.scenes.drill")
        local g = Drill.runGame
        return Drill.phase == "run" and g ~= nil and g.tick >= 620
    end)
    wait(16.0) shot("drill")
    unfreeze()
    quit()
end

-- Sound in real LÖVE: the effects are built, and the music files decode and
-- play (home screen, then a drill). The driver mutes the output; this only
-- checks that the sources exist and run.
function SCENARIOS.audio()
    local function playing(name)
        local Audio = require("src.audio")
        local track, level = Audio.state()
        assert(Audio.available, "audio: the effects could not be built")
        assert(track == name and level > 0.9, "audio: expected the '" .. name .. "' track at full level, got "
            .. tostring(track) .. " at " .. tostring(level))
        assert(love.audio.getActiveSourceCount() >= 1, "audio: no source is playing")
        print("visual driver: audio: '" .. name .. "' is playing")
    end
    wait(2.0) at(function() playing("menu") end)
    at(function()
        require("src.scenes").switch("drill", { drill = "combo", level = 2, source = "free", returnTo = "drills", tutorial = false })
    end)
    wait(3.0) at(function() playing("drill") end)
    at(function() require("src.audio").play("explosion") end)
    wait(0.2) shot("drill")
    at(function() require("src.scenes").switch("freeplay") end)
    wait(3.0) at(function() playing("freeplay") end)
    at(function()
        require("src.scenes").switch("freeplay", { exam = { mode = "session", level = 2, seed = 7, duration = 60,
            onDone = function() end, returnTo = "home" } })
    end)
    wait(3.0) at(function() playing("exam") end)
    quit()
end

-- (every drill, level and layout, three measures, distinct times): the
-- encoding and the write timed apart, then saved twice (the second save
-- backs up the first file from memory), loaded back, and saved once more
-- (that backup is validated from disk). Prints the times and the file
-- size; any mismatch raises (exit status 3).
function SCENARIOS.progresscap()
    wait(1.0)
    at(function()
        local Progress, Drills = require("src.progress"), require("src.drills")
        local ids, list, seed = Drills.ORDER, {}, 12345
        local function rand(n)
            seed = (seed * 1103515245 + 12345) % 2147483648
            return seed % n
        end
        local base = os.time() - Progress.MAX * 3600
        for i = 1, Progress.MAX do
            list[i] = {
                t = base + i * 3600 + rand(600), d = ids[rand(#ids) + 1], l = rand(3) + 1, s = rand(101),
                h = rand(6), p = rand(4) + 1, src = (rand(4) == 0) and "daily" or "free",
                m = { good = rand(30), total = 30, rate = rand(1000) / 7 },
            }
        end
        Progress.data.attempts = list
        local usual = Progress.usual("tap", 1, 1)
        -- The parts of a save: encoding, then writing the text.
        local e0 = love.timer.getTime()
        local text = require("src.serial").encode(Progress.data, 2)
        local e1 = love.timer.getTime()
        assert(love.filesystem.write("progresscap-write.lua", text), "scratch write failed")
        local e2 = love.timer.getTime()
        print(string.format("progresscap: encode %.1f ms, write %.1f ms", (e1 - e0) * 1000, (e2 - e1) * 1000))
        local t0 = love.timer.getTime()
        assert(Progress.save(), "first save failed")
        local t1 = love.timer.getTime()
        assert(Progress.save(), "second save failed")
        local t2 = love.timer.getTime()
        Progress.load()
        local t3 = love.timer.getTime()
        local n = #Progress.data.attempts
        assert(not Progress.readOnly and n == Progress.MAX, "reloaded " .. n .. " of " .. Progress.MAX .. " attempts")
        assert(Progress.usual("tap", 1, 1) == usual, "usual score changed: " .. tostring(usual) .. " -> "
            .. tostring(Progress.usual("tap", 1, 1)))
        assert(love.filesystem.getInfo(Progress.BAK_FILE), "no backup written")
        -- First save after a load: the file on disk is parsed to validate it.
        assert(Progress.save(), "save after load failed")
        local t4 = love.timer.getTime()
        print(string.format("progresscap: %d attempts, file %d bytes, first save %.1f ms, second save (backup from memory) %.1f ms, "
            .. "load %.1f ms, save after load (backup validated from disk) %.1f ms",
            n, love.filesystem.getInfo(Progress.FILE).size, (t1 - t0) * 1000, (t2 - t1) * 1000, (t3 - t2) * 1000, (t4 - t3) * 1000))
    end)
    wait(0.5) shot("home")
    quit()
end

-- Progress screen, first with an empty history (home, overview, badges and
-- an empty detail), then with a seeded history of about 120 attempts over
-- twelve days and two layouts, varied belts and seven badges: home, the
-- overview (all layouts and F1), the detail of a level with 30+ scores, of
-- a lower level and of a level with a single attempt, the badges page on an
-- earned and on a locked badge. Each view in English and Japanese, upright
-- (side panel) and rotated (bottom panel); the densest ones also in French.
-- The history is set in memory only: nothing is recorded or saved.
function SCENARIOS.progress()
    local ALL = { { "en", 0 }, { "ja", 0 }, { "en", 1 }, { "ja", 1 } }
    local DENSE = { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "en", 1 }, { "ja", 1 } }
    local PAIR = { { "en", 0 }, { "ja", 1 } }
    set("rotation", 0)

    -- Empty history.
    wait(1.0) views("home-empty", PAIR)
    tap("down") tap("down") tap("down") tap("return")
    wait(0.6) views("overview-empty", ALL)
    tap("right")
    wait(0.3) views("badges-empty", PAIR)
    tap("left") tap("down") tap("return")           -- back to the overview, first drill
    wait(0.3) views("detail-empty", PAIR)
    tap("escape") tap("escape")

    at(seedHistory)
    wait(0.3) views("home", { { "en", 0 }, { "ja", 0 }, { "en", 1 }, { "fr", 1 } })
    tap("return")                                   -- the home screen kept its selection: Progress
    wait(0.6) views("overview", DENSE)
    tap("up") tap("return")                         -- filter: F1
    wait(0.2) views("overview-f1", { { "en", 0 } })
    for _ = 1, 4 do tap("return") end               -- back to every layout
    tap("down") tap("return")                       -- tap: level 3, 34 attempts
    wait(0.3) views("detail", DENSE)
    tap("left")
    wait(0.2) views("detail-l2", { { "en", 0 } })
    tap("escape")
    for _ = 1, 10 do tap("down") end                -- lookahead: a single attempt
    tap("return")
    wait(0.3) views("detail-one", PAIR)
    tap("escape")
    tap("right") tap("right") tap("right")          -- badges, cursor on First S (earned)
    wait(0.3) views("badges", DENSE)
    tap("right")                                    -- a locked theme badge, the longest text
    wait(0.2) views("badges-locked", { { "en", 0 }, { "fr", 0 }, { "ja", 0 } })
    tap("escape") tap("escape")
    wait(0.5) shot("home-after")
    quit()
end

-- Daily session from the home screen: the overview at the start, a daily
-- drill attempt's result card, the overview mid-session (two attempts done,
-- the block left from the pause list) and with the exam next (the other
-- attempts added through Daily), the exam (ready card, running with its
-- marker, pause menu, result card), the summary with belt changes and
-- badges, then without, and the home row saying done. Each view in English
-- and Japanese, upright (side panel) and rotated (bottom panel); the
-- densest ones also in French.
function SCENARIOS.daily()
    local function drillScene() return require("src.scenes.drill") end
    local function endRun()
        at(function()
            local g = drillScene().runGame
            g.tick = g.total - 30
        end)
    end
    set("rotation", 0) set("difficulty", 2)
    wait(1.0) views("home", { { "en", 0 } })
    tap("return")                                   -- first row: daily session
    wait(0.6) views("overview-start", { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "en", 1 }, { "ja", 1 } })
    tap("return")                                   -- block 1: tutorial card
    wait(0.5) tap("return")                         -- demonstration
    wait(0.5) tap("return")                         -- countdown
    wait(2.4) endRun()
    wait(1.5) views("drill-result", { { "en", 0 }, { "ja", 1 } })
    tap("return")                                   -- next attempt
    wait(2.4) endRun()
    wait(1.5) tap("return")                         -- third attempt...
    wait(0.5) tap("escape") tap("up") tap("return")    -- ...left from the pause list
    wait(0.6) views("overview-mid", { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "en", 1 } })
    -- The panel's persistent line while progress is not being saved.
    at(function() require("src.progress").writeFailed = true end)
    wait(0.2) views("progress-warning", { { "en", 0 }, { "fr", 0 }, { "ja", 1 }, { "fr", 1 } })
    at(function() require("src.progress").writeFailed = false end)
    at(function()
        local Daily = require("src.daily")
        for _, score in ipairs({ 84, 45, 52, 61, 90, 96, 97 }) do Daily.attemptDone(0, score) end
        require("src.scenes").switch("daily")
    end)
    wait(0.6) views("overview-exam", { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "en", 1 }, { "ja", 1 } })
    tap("return")                                   -- the exam: ready card
    wait(0.6) views("exam-ready", { { "en", 0 }, { "fr", 0 }, { "ja", 1 } })
    tap("return")                                   -- running
    press("z")
    wait(1.0) press("left") wait(0.5) release("left")
    wait(1.0) press("right") wait(0.7) release("right")
    wait(1.0) views("exam-run", { { "en", 0 }, { "ja", 0 }, { "en", 1 } })
    release("z")
    tap("escape")
    wait(0.3) views("exam-pause", { { "en", 0 }, { "fr", 0 }, { "ja", 1 } })
    tap("escape")                                   -- resume, then cut the run short
    at(function()
        local g = require("src.scenes.freeplay").app.game
        g.tick = g.total - 30
    end)
    wait(1.5) views("exam-result", { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "en", 1 } })
    tap("return")                                   -- the summary
    -- Belt changes and a full row of badges for the worst case.
    at(function()
        local plan = require("src.progress").data.daily
        plan.belts.overall, plan.endBelts.overall = 1, 2
        plan.belts.control, plan.endBelts.control = 2, 4
        plan.belts.reading, plan.endBelts.reading = 3, 2
        for _, id in ipairs({ "first_s", "theme_control", "streak_3", "attempts_100", "both_hands" }) do
            plan.badges[#plan.badges + 1] = id
        end
    end)
    wait(0.6) views("summary", { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "en", 1 }, { "ja", 1 } })
    -- More than three belt changes: two columns of chips.
    at(function()
        local plan = require("src.progress").data.daily
        plan.belts.aimed, plan.endBelts.aimed = 1, 2
        plan.belts.attack, plan.endBelts.attack = 6, 7
    end)
    wait(0.2) views("summary-belts5", { { "en", 0 }, { "fr", 0 }, { "ja", 1 } })
    at(function()
        local plan = require("src.progress").data.daily
        for k, v in pairs(plan.belts) do plan.endBelts[k] = v end
        plan.badges = {}
    end)
    wait(0.2) views("summary-plain", { { "en", 0 }, { "fr", 0 }, { "ja", 1 } })
    tap("return")                                   -- home: the row says done
    wait(0.6) views("home-done", { { "en", 0 }, { "ja", 1 } })
    quit()
end

-- Every screen once per language (English, French, Japanese) with the side
-- panel, and at least once rotated (bottom panel) in French or Japanese:
-- home, settings, the library, the tutorial card of each of the 13 drills,
-- one demonstration, a result card mid-reveal and with badge lines, then
-- with a seeded history (seedHistory, in memory only): home, library,
-- progress overview / badges / detail, the daily overview and summary, the
-- exam (ready, pause, result), free play (ready, pause, results, table) and
-- the remap screen. Scenes are entered directly, not through the menus.
-- Texts measured with the real fonts, in every language, against the room
-- the screens give them; prints one "fit:" line per text that does not fit
-- (nothing printed: everything fits).
local function fitReport()
    local Gfx, I18n, Drills = require("src.gfx"), require("src.i18n"), require("src.drills")
    local Badges = require("src.badges")
    local T = I18n.t
    local count = 0
    local function report(lang, what, detail)
        count = count + 1
        print("fit: " .. lang .. " " .. what .. ": " .. detail)
    end
    local function lines(str, size, width) return #Gfx.wrap(str, size, width) end
    local function wide(lang, key, str, size, width)
        local w = Gfx.width(str, size)
        if w > width then report(lang, key, string.format("%.0f > %d at %d", w, width, size)) end
    end
    for _, lang in ipairs(I18n.ORDER) do
        I18n.set(lang)
        for _, id in ipairs(Drills.ORDER) do
            local total = 0
            for _, part in ipairs({ "what", "when", "mistake" }) do
                local n = lines(T("drill." .. id .. "." .. part), 14, 352)
                total = total + n
                if n > 3 then report(lang, "drill." .. id .. "." .. part, n .. " lines on the tutorial card") end
            end
            if total > 8 then report(lang, "drill." .. id, total .. " tutorial lines in all") end
            local n = lines(T("drill." .. id .. ".what"), 13, 384)
            if n > 3 then report(lang, "drill." .. id .. ".what", n .. " lines in the library card") end
            local name = T("drill." .. id .. ".name")
            wide(lang, "drill." .. id .. ".name", name, 16, 232)
            -- The drill panel's first cell: the name as caption, the level as
            -- value (side panel: half of 272 less 8; bottom panel: the compact
            -- cell's 140 less the level and a 6-unit gap).
            wide(lang, "drill." .. id .. ".name (side panel)", name, 10, 128)
            wide(lang, "drill." .. id .. ".name (bottom panel)", name, 10,
                140 - Gfx.width(T("drill.level", 3), 13) - 6)
        end
        for key in pairs(I18n.keys("en")) do
            if key:match("^advice%.") then
                local n = lines(T(key), 13, 336)
                if n > 2 then report(lang, key, n .. " lines on the result card") end
            elseif key:match("^measure%.") then
                wide(lang, key .. " (side panel)", T(key), 10, 128)
                wide(lang, key .. " (bottom panel)", T(key), 10, 100)
                wide(lang, key .. " (result card)", T(key), 14, 250)
            elseif key:match("^badge%.[%w_]+%.how$") then
                local n = lines(T(key), 11, 342)
                if n > 2 then report(lang, key, n .. " lines on the badges page") end
            elseif key:match("^panel%.help") or key == "drill.panel_help" or key == "exam.panel_help" then
                wide(lang, key .. " (side panel)", T(key), 10, 272)
            elseif key:match("^panel%.state") or key:match("^drill%.state") or key:match("^exam%.state") then
                wide(lang, key .. " (side panel)", T(key), 10, 272)
            elseif key:match("^ui%.help") or key:match("help") and not key:match("^panel") then
                wide(lang, key .. " (footer)", T(key), 11, 464)
            end
        end
        for _, id in ipairs(Badges.LIST) do
            local n = lines(Badges.name(id), 10, 96)
            if n > 2 then report(lang, "badge." .. id .. ".name", n .. " lines in the badge grid") end
        end
    end
    I18n.set("en")
    print("fit: " .. count .. " text(s) do not fit")
end

function SCENARIOS.all()
    local FULL = { { "en", 0 }, { "fr", 0 }, { "ja", 0 }, { "fr", 1 }, { "ja", 1 } }
    local SIDE = { { "en", 0 }, { "fr", 0 }, { "ja", 0 } }
    local function go(name, args)
        at(function() require("src.scenes").switch(name, args) end)
        wait(0.4)
    end
    local function drillScene() return require("src.scenes.drill") end
    set("rotation", 0) set("difficulty", 2) set("glow", "high")

    -- Empty history.
    wait(1.0) at(fitReport) views("home-empty", FULL)
    go("settings") views("settings", FULL)
    go("drills") views("library-empty", FULL)

    -- Tutorial cards (none seen yet in the test identity), level 1.
    local Drills = require("src.drills")
    -- Every card rotated once: fr and ja alternately (the first one in both).
    for i, id in ipairs(Drills.ORDER) do
        go("drill", { drill = id, level = 1, source = "free", returnTo = "drills" })
        local list = FULL
        if i > 1 then
            list = { SIDE[1], SIDE[2], SIDE[3], { i % 2 == 0 and "ja" or "fr", 1 } }
        end
        views(string.format("tutorial-%02d-%s", i, id), list)
    end

    -- One demonstration (streaming, level 2), once its pattern is established.
    go("drill", { drill = "stream", level = 2, source = "free", returnTo = "drills" })
    tap("return")
    freezeWhen(function()
        local g = drillScene().demoGame
        return g ~= nil and g.tick >= 280
    end)
    wait(6.0) views("demo-stream", FULL)

    -- A result card: precision tap level 1, the run cut short with an A
    -- against a usual score of 75 (three earlier attempts in memory).
    go("drill", { drill = "tap", level = 1, source = "free", returnTo = "drills", tutorial = false })
    wait(2.5)
    at(function()
        local Progress = require("src.progress")
        for _, score in ipairs({ 70, 75, 78 }) do
            Progress.data.attempts[#Progress.data.attempts + 1] = { t = Progress.clock(), d = "tap", l = 1, s = score,
                h = 0, p = require("src.profiles").data.active, src = "free", m = {} }
        end
        local g = drillScene().runGame
        g.drill.state.gates = 40
        g.tick = g.total - 30
    end)
    -- Mid-reveal: the score counting up, the grade still large and faint.
    freezeWhen(function()
        local d = drillScene()
        return d.phase == "result" and d.phaseTick >= 8
    end)
    wait(1.5) shot("result-reveal") unfreeze()
    wait(1.0) views("result", SIDE)
    at(function()
        drillScene().last.badges = { "first_steps", "first_s", "theme_control", "both_hands", "grand_master" }
    end)
    wait(0.2) views("result-badges", FULL)
    tap("escape")

    -- Seeded history.
    at(seedHistory)
    go("home") views("home", FULL)
    go("drills") views("library", FULL)
    go("progress") views("progress-overview", FULL)
    tap("right") wait(0.2)
    for _ = 1, 3 do tap("right") end                -- a locked theme badge
    views("progress-badges", FULL)
    tap("escape")
    tap("down") tap("return")                       -- precision tap: level 3
    wait(0.2) views("progress-detail", FULL)
    tap("escape")

    -- Daily session: today's plan, then the overview with the exam next.
    go("daily") views("daily-overview", FULL)
    at(function()
        local Daily = require("src.daily")
        for _, score in ipairs({ 84, 45, 52, 61, 90, 96, 97, 33, 70 }) do Daily.attemptDone(0, score) end
    end)
    go("daily") views("daily-overview-exam", FULL)

    -- The exam: ready card, pause, result card.
    go("freeplay", { exam = { mode = "waves", level = 2, seed = 4242, duration = 60, returnTo = "daily",
        onDone = function() end } })
    views("exam-ready", FULL)
    tap("return")
    press("z") wait(1.5) release("z")
    tap("escape")
    wait(0.3) views("exam-pause", FULL)
    tap("escape")
    at(function()
        local g = require("src.scenes.freeplay").app.game
        g.tick = g.total - 30
    end)
    wait(1.5) views("exam-result", FULL)

    -- The summary: the plan finished in memory, with belt changes and badges.
    at(function()
        local Progress = require("src.progress")
        local plan = Progress.data.daily
        local exam = plan.blocks[4]
        exam.done, exam.score, exam.hits, exam.bombs, exam.cleared, exam.waves = true, 76, 1, 0, 8, 10
        plan.index, plan.hits = 5, 2
        plan.endBelts = {}
        for k, v in pairs(plan.belts) do plan.endBelts[k] = v end
        plan.belts.overall, plan.endBelts.overall = 2, 3
        plan.belts.control, plan.endBelts.control = 3, 4
        plan.badges = { "clean_sheet", "regular_1", "streak_3" }
    end)
    go("daily", { summary = true }) views("daily-summary", FULL)

    -- Free play: ready, pause, a finished session, the comparison table.
    go("freeplay") views("freeplay-ready", FULL)
    tap("escape")
    wait(0.2) views("freeplay-pause", FULL)
    tap("escape")
    tap("return")
    press("z") wait(1.0) release("z")
    at(function()
        local g = require("src.scenes.freeplay").app.game
        g.tick = g.total - 30
    end)
    wait(1.0) views("freeplay-results", FULL)
    tap("tab")
    wait(0.2) views("freeplay-table", FULL)
    tap("tab")
    go("freeplay", { open = "remap", returnTo = "settings" })
    views("remap", FULL)
    tap("escape")
    wait(0.5)
    quit()
end

-- The screenshots of the website (site/): every screen its documentation
-- shows, upright, in English, French and Japanese. `npm run shots` in site/
-- runs this scenario and converts its pictures (site/scripts/shots.mjs
-- names them from "<name>-<lang>-r<rotation>"). First one drill from its
-- tutorial card to its result card, on an empty history; then an attempt in
-- progress and the demonstration of every drill; then, with a seeded
-- history (in memory only), the menus, the progress screen, the daily
-- session and its exam, and free play with records for the four profiles.
function SCENARIOS.site()
    local TRIO = { { "en", 0 }, { "fr", 0 }, { "ja", 0 } }
    local function go(name, args)
        at(function() require("src.scenes").switch(name, args) end)
        wait(0.4)
    end
    local function drillScene() return require("src.scenes.drill") end
    local function trio(name) views(name, TRIO) end
    set("rotation", 0) set("difficulty", 2) set("glow", "high") set("seed", 1) set("mode", "session")
    wait(5.0)                                       -- past the "gamepad connected" notice, if one is plugged in
    at(pilotPlays)

    -- Precision tap, level 1: tutorial card, demonstration, pause, result
    -- card (the run cut short with an A against a usual score of 75, as in
    -- the drill scenario; the attempt earns the first badge).
    go("drill", { drill = "tap", level = 1, source = "free", returnTo = "drills" })
    trio("drill-tutorial")
    tap("return")
    wait(2.5) trio("demo-tap")
    tap("return")
    wait(5.0)                                       -- countdown, then two seconds of the attempt
    tap("escape")
    wait(0.3) trio("drill-pause")
    tap("escape")
    at(function()
        local Progress = require("src.progress")
        for _, score in ipairs({ 70, 75, 78 }) do
            Progress.data.attempts[#Progress.data.attempts + 1] = { t = Progress.clock(), d = "tap", l = 1, s = score,
                h = 0, p = require("src.profiles").data.active, src = "free", m = {} }
        end
        local g = drillScene().runGame
        g.drill.state.gates, g.drill.state.overshoots = 40, 0
        g.tick = g.total - 30
    end)
    wait(2.5) trio("drill-result")
    tap("escape")

    -- An attempt in progress: static and aimed, level 2, as in the README.
    go("drill", { drill = "combo", level = 2, source = "free", returnTo = "drills", tutorial = false })
    freezeWhen(function()
        local d = drillScene()
        return d.phase == "run" and d.runGame ~= nil and d.runGame.tick >= 620
    end)
    wait(16.0) trio("drill-run")
    tap("escape") tap("up") tap("return")           -- pause, quit the drill
    wait(0.5)

    -- The demonstration of every other drill.
    for _, moment in ipairs(DEMO_MOMENTS) do demoOf(moment, trio) end
    demoOf({ "bomb", 2, 0, bombed }, trio, 12.0)

    -- Seeded history; names and free-play records for the four profiles.
    at(seedHistory)
    at(function()
        local profiles = require("src.profiles").data.profiles
        -- { name, patterns: hits, bombs, grazes, kills, waves: cleared, hits, escaped, average }
        local ROWS = {
            { "Standard", 4, 1, 38, 49, 8, 3, 6, 5.4 },
            { "WASD left", 2, 1, 44, 53, 9, 2, 4, 4.9 },
            { "Thumb fire", 6, 2, 29, 41, 7, 4, 9, 6.1 },
            { "Split hands", 3, 0, 51, 47, 9, 1, 5, 5.0 },
        }
        local TICKS = 60    -- a record keeps its average in ticks
        for i, r in ipairs(ROWS) do
            profiles[i].name = r[1]
            profiles[i].best = {
                d2_60 = { seed = 1, hits = r[2], bombs = r[3], graze = r[4], kills = r[5], cleared = 0, waves = 0, escaped = 0, avg = 0 },
                w2_60 = { seed = 1, hits = r[7], bombs = 0, graze = 0, kills = 0, cleared = r[6], waves = r[6] + 2, escaped = r[8], avg = math.floor(r[9] * TICKS + 0.5) },
            }
        end
    end)
    go("home") trio("home")
    go("settings") trio("settings")
    go("drills") trio("library")
    go("progress") trio("progress-overview")
    tap("right") tap("right") tap("right")          -- badges, cursor on an earned one
    wait(0.3) trio("progress-badges")
    tap("escape")
    tap("down") tap("return")                       -- precision tap: level 3, 34 attempts
    wait(0.3) trio("progress-detail")
    tap("escape")

    -- Daily session: today's plan, then the overview with the exam next.
    -- The exam alternates from day to day: enemy waves here, whatever the
    -- day the pictures are taken on. Its run is frozen with a formation on
    -- screen, and ends on the measures of a decent run.
    go("daily")
    at(function() require("src.progress").data.daily.blocks[4].mode = "waves" end)
    go("daily") trio("daily-overview")
    at(function()
        local Daily = require("src.daily")
        for _, score in ipairs({ 84, 45, 52, 61, 90, 96, 97, 33, 70 }) do Daily.attemptDone(0, score) end
    end)
    go("daily") trio("daily-exam-next")
    local examResult = nil
    at(function()
        local block = require("src.progress").data.daily.blocks[4]
        require("src.scenes").switch("freeplay", { exam = { mode = "waves", level = block.level, seed = block.seed,
            duration = require("src.daily").examSeconds(block), returnTo = "daily",
            onDone = function(result) examResult = result end } })
    end)
    wait(0.4) trio("exam-ready")
    tap("return")
    press("z")
    freezeWhen(function()
        local g = require("src.scenes.freeplay").app.game
        local seen = 0
        for _, e in ipairs(g.enemies) do
            if not e.dead and e.y >= 60 then seen = seen + 1 end
        end
        return g.phase == "run" and seen >= 3
    end)
    wait(6.0) trio("exam-run")
    release("z")
    tap("escape")
    wait(0.3) trio("exam-pause")
    tap("escape")
    at(function()
        local g = require("src.scenes.freeplay").app.game
        local st = g.stats
        st.waves, st.cleared, st.escaped, st.hits, st.kills = 9, 8, 2, 1, 54
        g.wave.active, g.wave.nextAt = false, g.total + 1   -- the wave under way is not counted
        g.tick = g.total - 30
    end)
    wait(1.5) trio("exam-result")
    tap("return")                                   -- hands the result over
    at(function()
        local Grading = require("src.grading")
        local plan = require("src.progress").data.daily
        local exam = plan.blocks[4]
        assert(examResult, "site: the exam did not hand its result over")
        exam.done, exam.score = true, Grading.exam(examResult)
        exam.hits, exam.bombs, exam.cleared, exam.waves = examResult.hits, examResult.bombs, examResult.cleared, examResult.waves
        plan.index, plan.hits = 5, examResult.hits + 1
        plan.endBelts = {}
        for k, v in pairs(plan.belts) do plan.endBelts[k] = v end
        plan.belts.overall, plan.endBelts.overall = 2, 3
        plan.belts.control, plan.endBelts.control = 3, 4
        plan.badges = { "regular_1", "streak_3" }
    end)
    go("daily", { summary = true }) trio("daily-summary")

    -- Free play, bullet patterns: ready, a session (the same frozen moment
    -- with glow high, then off, then rotated), the pause menu.
    go("freeplay") trio("freeplay-ready")
    tap("return")
    press("z")
    wait(1.0) press("left") wait(0.6) release("left")
    wait(2.0) press("right") wait(0.8) release("right")
    wait(1.5)
    freeze()
    for _, code in ipairs({ "en", "fr", "ja" }) do
        lang(code) wait(0.15) shot("freeplay-patterns-" .. code .. "-r0")
        set("glow", "off") wait(0.15) shot("freeplay-glow-off-" .. code .. "-r0")
        set("glow", "high") set("rotation", 1) wait(0.15) shot("freeplay-tate-" .. code .. "-r1")
        set("rotation", 0)
    end
    lang("en") wait(0.1)
    unfreeze()
    release("z")
    tap("escape")
    wait(0.3) trio("freeplay-pause")
    tap("escape")

    -- Enemy waves: a session, its results, the comparison table.
    set("mode", "waves")
    go("freeplay")
    tap("return")
    press("z")
    wait(1.5) press("left") wait(0.5) release("left")
    wait(1.5) press("right") wait(1.0) release("right")
    wait(1.8) trio("freeplay-waves")
    release("z")
    at(function()                                   -- ends on the measures of a decent session
        local g = require("src.scenes.freeplay").app.game
        local st = g.stats
        st.waves, st.cleared, st.escaped, st.hits, st.kills, st.clearTicks = 10, 9, 3, 2, 61, 9 * 282
        g.wave.active, g.wave.nextAt = false, g.total + 1
        g.tick = g.total - 30
    end)
    wait(1.0) trio("freeplay-results")
    tap("tab")
    wait(0.2) trio("freeplay-table")
    tap("tab")
    set("mode", "session")

    -- Remap mode.
    go("freeplay", { open = "remap", returnTo = "settings" })
    trio("remap")
    tap("escape")
    wait(0.5)
    quit()
end

local function known()
    local names = {}
    for name in pairs(SCENARIOS) do names[#names + 1] = name end
    table.sort(names)
    return table.concat(names, ", ")
end

----------------------------------------------------------------------------
-- Hooks around the program's callbacks
----------------------------------------------------------------------------

local appLoad, appUpdate = love.load, love.update
local clock, nextStep = 0, 1

function love.load(args, ...)
    local name = args and args[1]
    local build = name and SCENARIOS[name]
    if not build then
        error("unknown scenario '" .. tostring(name) .. "' (known: " .. known() .. ")")
    end
    -- A visual check is silent: the program's sound is on, the output is not.
    if love.audio then love.audio.setVolume(0) end
    appLoad(args, ...)
    build()
    print("visual driver: scenario " .. name .. ", " .. shots .. " screenshots, "
        .. string.format("%.1f s", cursor))
end

function love.update(dt)
    if not frozen then appUpdate(dt) end
    if freezeCond and not frozen and freezeCond() then
        frozen, freezeCond = true, nil
    end
    clock = clock + dt
    while queue[nextStep] and queue[nextStep].t <= clock do
        queue[nextStep].fn()
        nextStep = nextStep + 1
    end
end

-- The window may lose focus while the scenario runs (a click elsewhere):
-- that must not pause the session.
function love.focus() end
