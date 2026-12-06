-- Pad Dojo: LÖVE callbacks, 60 Hz fixed-step loop, the global keys (F11
-- fullscreen, F12 language), the music of each scene and gamepad notices; everything else goes to the
-- current scene. The program starts on the home screen.
local Input = require("src.input")
local Profiles = require("src.profiles")
local Progress = require("src.progress")
local Gfx = require("src.gfx")
local Glow = require("src.glow")
local I18n = require("src.i18n")
local Scenes = require("src.scenes")
local Home = require("src.scenes.home")
local Settings = require("src.scenes.settings")
local Actions = require("src.actions")
local Audio = require("src.audio")
local Freeplay = require("src.scenes.freeplay")
local Drill = require("src.scenes.drill")
local Library = require("src.scenes.drills")
local ProgressScene = require("src.scenes.progress")
local DailyScene = require("src.scenes.daily")

local T = I18n.t

local STEP = 1 / 60

local acc = 0   -- accumulator of the fixed-step loop

function love.load()
    love.graphics.setBackgroundColor(Gfx.C.bg)
    love.graphics.setLineStyle("smooth")
    love.keyboard.setKeyRepeat(false)

    Profiles.load()
    local profile = Profiles.active()
    Input.setBindings(profile.pad, profile.key)
    -- Bundled Japanese font: if the file is missing, Japanese is not offered.
    I18n.japaneseAvailable = Gfx.loadJapaneseFont()
    -- Glow shaders: if they do not compile, the game runs without glow.
    Glow.init()
    -- Sound effects and music: without an audio device, the game runs silent.
    Audio.load()
    if not I18n.set(Profiles.data.settings.lang) then
        Profiles.data.settings.lang = I18n.lang
    end
    -- After the language: what loading tells is in the player's language.
    Progress.load()

    Scenes.register("home", Home)
    Scenes.register("settings", Settings)
    Scenes.register("freeplay", Freeplay)
    Scenes.register("drills", Library)
    Scenes.register("drill", Drill)
    Scenes.register("progress", ProgressScene)
    Scenes.register("daily", DailyScene)
    Drill.onAttempt = function(a) return Progress.record(a) end
    Scenes.switch("home")

    Input.listener = Scenes.press
    for _, j in ipairs(love.joystick.getJoysticks()) do
        Input.joystickadded(j)
    end
end

function love.update(dt)
    -- With vsync at 60 Hz, one frame = one step: absorb the timer jitter.
    if math.abs(dt - STEP) < 0.002 then dt = STEP end
    acc = acc + math.min(dt, 0.1)
    local steps = 0
    while acc >= STEP and steps < 6 do
        acc = acc - STEP
        steps = steps + 1
        Scenes.step()
        -- The music follows the scene on screen.
        Audio.follow((Scenes.current()))
        Audio.step()
    end
    if acc > STEP then acc = 0 end
end

function love.draw()
    Scenes.draw()
end

----------------------------------------------------------------------------
-- Keyboard
----------------------------------------------------------------------------

function love.keypressed(key, scancode, isrepeat)
    -- A scene can keep F11 / F12 for itself (text entry, remapping...).
    local scene = Scenes.current()
    local owned = scene and scene.ownsKey and scene:ownsKey(key)
    if not owned and not isrepeat then
        if key == "f11" then
            Actions.toggleFullscreen()
            return
        elseif key == "f12" then
            Actions.cycleLanguage(1)
            return
        end
    end
    Scenes.keypressed(key, scancode, isrepeat)
end

function love.keyreleased(key, scancode)
    Input.keyreleased(scancode)
end

function love.textinput(text)
    Scenes.textinput(text)
end

----------------------------------------------------------------------------
-- Gamepads (hot-plugging included) and window
----------------------------------------------------------------------------

function love.joystickadded(j)
    Input.joystickadded(j)
    Scenes.notify(T("notice.pad_on", j:getName()))
    Scenes.padChanged(true, j)
end

function love.joystickremoved(j)
    Input.joystickremoved(j)
    Scenes.notify(T("notice.pad_off"))
    Scenes.padChanged(false, j)
end

function love.gamepadpressed(j, button) Input.gamepadpressed(j, button) end
function love.gamepadreleased(j, button) Input.gamepadreleased(j, button) end
function love.gamepadaxis(j, axis, value) Input.gamepadaxis(j, axis, value) end
function love.joystickpressed(j, button) Input.joystickpressed(j, button) end
function love.joystickreleased(j, button) Input.joystickreleased(j, button) end
function love.joystickhat(j, hat, dir) Input.joystickhat(j, hat, dir) end
function love.joystickaxis(j, axis, value) Input.joystickaxis(j, axis, value) end

function love.focus(focused)
    if focused then return end
    Input.releaseAll()
    Scenes.focusLost()
end

function love.quit()
    Scenes.quit()
    Profiles.save()
end
