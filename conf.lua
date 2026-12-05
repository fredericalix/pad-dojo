-- Configuration LÖVE : fenêtre redimensionnable, vsync, dossier de sauvegarde.
function love.conf(t)
    t.identity = "shmup-training"
    t.version = "11.5"

    t.window.title = "Entraîneur de pad shmup"
    t.window.width = 900
    t.window.height = 720
    t.window.minwidth = 480
    t.window.minheight = 360
    t.window.resizable = true
    t.window.vsync = 1
    t.window.highdpi = true

    -- Modules inutiles ici (aucun son, aucune physique, aucune vidéo).
    t.modules.audio = false
    t.modules.sound = false
    t.modules.physics = false
    t.modules.video = false
end
