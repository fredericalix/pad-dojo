-- Scene manager: one current scene receives the steps, the drawing and the
-- input. A scene is a table whose methods are all optional: enter(self, args),
-- leave(self), step(self), draw(self), press(self, id, actions),
-- keypressed(self, key, scancode, isrepeat), textinput(self, text),
-- padChanged(self, connected, joystick), focusLost(self), quit(self).
-- A switch starts a short fade from black; input is never blocked by it.
local Scenes = {
    fade = 1,   -- 0..1, 1 = fully visible
}

local FADE_STEPS = 9

local registry = {}
local current, currentName
local fadeTicks = FADE_STEPS

-- Calls `scene[method](scene, ...)` on the current scene if it has it.
local function call(method, ...)
    local fn = current and current[method]
    if fn then return fn(current, ...) end
end

function Scenes.register(name, scene)
    registry[name] = scene
end

-- Leaves the current scene (even when it is the target) and enters `name`.
function Scenes.switch(name, args)
    local scene = registry[name]
    assert(scene, "unknown scene: " .. tostring(name))
    call("leave")
    current, currentName = scene, name
    fadeTicks, Scenes.fade = 0, 0
    call("enter", args)
end

function Scenes.current()
    return current, currentName
end

function Scenes.step()
    if fadeTicks < FADE_STEPS then
        fadeTicks = fadeTicks + 1
        Scenes.fade = fadeTicks / FADE_STEPS
    end
    call("step")
end

-- The scene draws itself (and pops its own transform), then the fade covers
-- the whole window.
function Scenes.draw()
    call("draw")
    if Scenes.fade < 1 then
        local w, h = love.graphics.getDimensions()
        love.graphics.setColor(0, 0, 0, 1 - Scenes.fade)
        love.graphics.rectangle("fill", 0, 0, w, h)
        love.graphics.setColor(1, 1, 1, 1)
    end
end

function Scenes.press(id, actions) call("press", id, actions) end
function Scenes.keypressed(key, scancode, isrepeat) call("keypressed", key, scancode, isrepeat) end
function Scenes.textinput(text) call("textinput", text) end
function Scenes.padChanged(connected, joystick) call("padChanged", connected, joystick) end
function Scenes.focusLost() call("focusLost") end
function Scenes.quit() call("quit") end

return Scenes
