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
    appUpdate(dt)
    clock = clock + dt
    while queue[nextStep] and queue[nextStep].t <= clock do
        queue[nextStep].fn()
        nextStep = nextStep + 1
    end
end

-- The window may lose focus while the scenario runs (a click elsewhere):
-- that must not pause the session.
function love.focus() end
