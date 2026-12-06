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
    local file = string.format("%02d-%s.png", shots, name)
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
    local function lang(code) at(function() require("src.i18n").set(code) end) end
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
    -- Demonstrations at level 2: reach (frozen while the ghost holds inside
    -- the mark, to see the progress arc), focus (frozen as the ghost threads
    -- a row), then the aimed-shot drills a few seconds in, once the pattern
    -- is established (cutback: frozen half-way through its first cutback;
    -- herd: frozen while a stream lands on the bait side). Then the static
    -- and reading drills: lanes at level 1 (to see the lane ticks) after the
    -- first switch, the ghost in its new lane as the new fan comes down;
    -- combo and rain once the pattern is established; lookahead while an
    -- emitter flashes and the ghost is already crossing.
    local function demoOf(id, cond, level, later)
        level = level or 2
        at(function()
            require("src.scenes").switch("drill", { drill = id, level = level, source = "free", returnTo = "drills" })
        end)
        wait(0.5) tap("return")                     -- tutorial card: watch the demonstration
        wait(1.5 + (later or 0))
        freezeWhen(function()
            local g = require("src.scenes.drill").demoGame
            return g ~= nil and g.drill ~= nil and g.drill.state ~= nil and cond(g)
        end)
        wait(4.0) shot("demo-" .. id .. "-l" .. level)
        unfreeze()
        tap("escape") tap("down") tap("down") tap("return")    -- pause, quit the drill
        wait(0.5)
    end
    demoOf("reach", function(g) return g.drill.state.held >= 6 end)
    demoOf("focus", function(g)
        local p = g.player
        for _, b in ipairs(g.bullets) do
            if math.abs(b.y - p.y) < 4 and math.abs(b.x - p.x) < 24 then return true end
        end
        return false
    end)
    local function established(g) return g.tick >= 280 end
    demoOf("tapdodge", established)
    demoOf("stream", established)
    demoOf("cutback", function(g)
        local ps = g.drill.state.pilot
        return ps.phase == "back" and math.abs(g.player.x - ps.from) >= 25
    end)
    demoOf("herd", function(g)          -- a stream landing on the bait side, the ghost in the zone
        if g.drill.state.phase ~= "stream" or g.player.x < 300 then return false end
        for _, b in ipairs(g.bullets) do
            if b.y > 420 then return true end
        end
        return false
    end)
    demoOf("lanes", function(g)
        local st = g.drill.state
        return st.switches >= 1 and st.pilot.there and g.tick - st.since >= 170
    end, 1, 9.0)                        -- the first switch comes 8.5 s in
    demoOf("combo", established)
    demoOf("rain", established)
    demoOf("lookahead", function(g)
        local e = g.drill.state.emitter
        return e ~= nil and e.warn and math.abs(g.player.x - 240) < 40
    end)
    -- Attack drills at level 2: priority while a big ship flashes with the
    -- ghost under it, firing. Then one bomb demonstration (a second one
    -- would skip the tutorial card, and with it the demonstration): frozen
    -- as an open wall falls with the ghost on its way to the gap, then
    -- just after the ghost bombs a closed wall, the shockwave half-way.
    -- The first two walls are one open, one closed, in either order.
    demoOf("priority", function(g)
        local big = g.drill.state.big
        return big ~= nil and not big.e.dead and big.e.warn and math.abs(g.player.x - big.e.x) < 2 and #g.shots >= 9
    end)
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
        if not g or g.phase ~= "run" then return false end
        for _, f in ipairs(g.fx) do
            if f.kind == "bomb" and f.life <= 24 then return true end
        end
        return false
    end)
    wait(10.0) shot("demo-bomb-l2-bombed")
    unfreeze()
    tap("escape") tap("down") tap("down") tap("return")
    wait(0.5)
    quit()
end

-- A full progress history under LuaJIT: Progress.MAX realistic attempts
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
