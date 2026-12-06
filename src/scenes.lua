-- Scene manager: one current scene receives the steps, the drawing and the
-- input. A scene is a table whose methods are all optional: enter(self, args),
-- leave(self), step(self), draw(self), press(self, id, actions),
-- keypressed(self, key, scancode, isrepeat), textinput(self, text),
-- padChanged(self, connected, joystick), focusLost(self), quit(self), and
-- ownsKey(self, key) -> boolean: true keeps a global key (F11 fullscreen,
-- F12 language, handled in main.lua) away from the shell, so that the key
-- reaches the scene's keypressed instead (text entry, remapping...).
-- A switch starts a short fade from black; input is never blocked by it.
-- The manager also shows short notices at the bottom of the playfield, for
-- every scene (drawn by Render.finish). A new notice replaces the current
-- one, except an important one (data safety): it is shown for its full
-- time, and notices sent meanwhile wait in a short queue.
local Scenes = {
    fade = 1,   -- 0..1, 1 = fully visible
}

local FADE_STEPS = 9
local NOTICE_TICKS = 150
local QUEUE_MAX = 4

local registry = {}
local current, currentName
local fadeTicks = FADE_STEPS
local noticeText, noticeTicks, noticeImportant = nil, 0, false
local waiting = {}      -- { text, important } behind an important notice

-- Calls `scene[method](scene, ...)` on the current scene if it has it.
local function call(method, ...)
    local fn = current and current[method]
    if fn then return fn(current, ...) end
end

function Scenes.register(name, scene)
    registry[name] = scene
end

function Scenes.has(name)
    return registry[name] ~= nil
end

-- Leaves the current scene (even when it is the target) and enters `name`.
function Scenes.switch(name, args)
    local scene = registry[name]
    if not scene then error("Scenes.switch: unknown scene: " .. tostring(name), 2) end
    call("leave")
    current, currentName = scene, name
    fadeTicks, Scenes.fade = 0, 0
    call("enter", args)
end

function Scenes.current()
    return current, currentName
end

local function show(text, important)
    noticeText, noticeTicks, noticeImportant = text, NOTICE_TICKS, important == true
end

-- Shows `text` (may hold one line break) for a couple of seconds.
-- `important`: no later notice replaces it before its time is up.
function Scenes.notify(text, important)
    if noticeTicks > 0 and noticeImportant then
        if #waiting < QUEUE_MAX then waiting[#waiting + 1] = { text, important } end
        return
    end
    show(text, important)
end

-- The notice being shown and its opacity (it fades out at the end), or nil.
function Scenes.notice()
    if noticeTicks <= 0 or not noticeText then return nil end
    return noticeText, math.min(1, noticeTicks / 20)
end

function Scenes.step()
    if fadeTicks < FADE_STEPS then
        fadeTicks = fadeTicks + 1
        Scenes.fade = fadeTicks / FADE_STEPS
    end
    if noticeTicks > 0 then
        noticeTicks = noticeTicks - 1
        if noticeTicks == 0 and #waiting > 0 then
            local nextOne = table.remove(waiting, 1)
            show(nextOne[1], nextOne[2])
        end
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
