-- LÖVE configuration: resizable window, vsync, save directory.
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

    -- Modules not needed here (no sound, no physics, no video).
    t.modules.audio = false
    t.modules.sound = false
    t.modules.physics = false
    t.modules.video = false
end
