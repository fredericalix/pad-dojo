-- LÖVE configuration: resizable window, vsync, save directory, modules.
function love.conf(t)
    t.identity = "shmup-training"
    t.version = "11.5"

    t.window.title = "Pad Dojo"
    t.window.width = 900
    t.window.height = 720
    t.window.minwidth = 480
    t.window.minheight = 360
    t.window.resizable = true
    t.window.vsync = 1
    t.window.highdpi = true

    -- Modules not needed here (no physics, no video).
    t.modules.physics = false
    t.modules.video = false
end
