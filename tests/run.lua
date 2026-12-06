-- Test runner: plain Lua, run from the project folder (`lua tests/run.lua`).
-- Each test file returns `function(H, M)`; files run in order against the
-- strict fake `love` module. A failing check prints its label and exits 1.

local FILES = {
    "tests/test_i18n.lua",
    "tests/test_freeplay.lua",
    "tests/test_scenes.lua",
    "tests/test_glow.lua",
    "tests/test_audio.lua",
    "tests/test_grading.lua",
    "tests/test_drills.lua",
    "tests/test_drill_scene.lua",
    "tests/test_progress.lua",
    "tests/test_badges.lua",
    "tests/test_daily.lua",
}

local M = dofile("tests/mock.lua")
local H = dofile("tests/helpers.lua")(M)
M.install()

for _, path in ipairs(FILES) do
    local ok, err = xpcall(function() dofile(path)(H, M) end, debug.traceback)
    if not ok then
        io.stderr:write(path .. ": " .. tostring(err) .. "\n")
        os.exit(1)
    end
end

print(string.format("%d checks passed, %d draw calls", H.passed(), M.drawCalls()))
