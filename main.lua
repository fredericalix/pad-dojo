-- Pad Dojo: LÖVE callbacks, 60 Hz fixed-step loop and state machine
-- (game, pause, remap, rename, comparison table).
local Input = require("src.input")
local Profiles = require("src.profiles")
local Game = require("src.game")
local Remap = require("src.remap")
local Menu = require("src.menu")
local Render = require("src.render")
local Gfx = require("src.gfx")
local I18n = require("src.i18n")
local utf8 = require("utf8")

local T = I18n.t

local STEP = 1 / 60
local NAME_MAX = 16

local app = {
    state = "game",    -- "game", "pause", "remap", "rename" or "table"
    back = "game",     -- state to return to when leaving an overlay
    game = nil,
    tick = 0,          -- logical frame counter (animations)
    acc = 0,           -- accumulator of the fixed-step loop
    notice = nil, noticeT = 0,
    renameText = "",
    lastResult = nil,  -- result of the last finished session
}

local stepInput = { dx = 0, dy = 0, fire = false, focus = false }

local function notify(text)
    app.notice, app.noticeT = text, 150
end

local function applyProfile()
    local p = Profiles.active()
    Input.setBindings(p.pad, p.key)
end

-- Puts the session back to standby with the current settings.
local function resetSession()
    local s = Profiles.data.settings
    app.game:configure(s.difficulty, s.duration, s.seed, s.mode)
    app.lastResult = nil
end

-- An overlay pauses the session if one is running.
local function openOverlay(state)
    if app.state ~= "game" and app.state ~= "pause" then return false end
    if app.state == "game" and app.game.phase == "run" then
        Menu.open()
        app.back = "pause"
    else
        app.back = app.state
    end
    app.state = state
    return true
end

----------------------------------------------------------------------------
-- Application commands (keyboard, pause menu)
----------------------------------------------------------------------------

function app.openPause()
    if app.state == "game" then
        Menu.open()
        app.state = "pause"
    end
end

function app.resume()
    if app.state == "pause" then app.state = "game" end
end

function app.restart()
    resetSession()
    app.game:start()
    app.state = "game"
end

function app.selectProfile(i)
    if i == Profiles.data.active then return end
    Profiles.select(i)
    applyProfile()
    resetSession()
    Profiles.save()
    notify(T("notice.profile", i, Profiles.active().name))
end

function app.cycleProfile(d)
    app.selectProfile((Profiles.data.active - 1 + d) % Profiles.COUNT + 1)
end

local function settingChanged(text)
    resetSession()
    Profiles.save()
    notify(text)
end

function app.cycleDifficulty(d)
    local s = Profiles.data.settings
    s.difficulty = (s.difficulty - 1 + d) % 3 + 1
    settingChanged(T("notice.difficulty", T("diff." .. s.difficulty)))
end

-- Toggles between bullet patterns and enemy waves.
function app.toggleMode()
    local s = Profiles.data.settings
    s.mode = (s.mode == "waves") and "session" or "waves"
    settingChanged(T("notice.mode", T("mode." .. s.mode)))
end

function app.toggleDuration()
    local s = Profiles.data.settings
    s.duration = (s.duration == 60) and 120 or 60
    settingChanged(T("notice.duration", s.duration))
end

function app.stepSeed(d)
    local s = Profiles.data.settings
    s.seed = (s.seed - 1 + d) % 99999 + 1
    settingChanged(T("notice.seed", s.seed))
end

function app.newSeed()
    local s = Profiles.data.settings
    s.seed = Profiles.randomSeed()
    settingChanged(T("notice.new_seed", s.seed))
end

function app.cycleRotation(d)
    local order = { 0, 1, 3 }
    local s = Profiles.data.settings
    local at = 1
    for i, v in ipairs(order) do
        if v == s.rotation then at = i end
    end
    s.rotation = order[(at - 1 + (d or 1)) % #order + 1]
    Profiles.save()
end

function app.clearBest()
    Profiles.clearBest(Profiles.data.active)
    Profiles.save()
    notify(T("notice.cleared"))
end

-- Next language; Japanese is skipped when its font is missing.
function app.cycleLanguage(d)
    I18n.cycle(d or 1)
    Profiles.data.settings.lang = I18n.lang
    Profiles.save()
    if I18n.japaneseAvailable then
        notify(T("notice.language", I18n.NAMES[I18n.lang]))
    else
        notify(T("notice.language", I18n.NAMES[I18n.lang]) .. "\n" .. T("notice.no_japanese"))
    end
end

function app.quit()
    love.event.quit()
end

function app.openRemap()
    if openOverlay("remap") then
        Remap.start(Profiles.active())
    end
end

local function closeRemap(save)
    if save then
        local p = Profiles.active()
        p.pad, p.key = Remap.result()
        applyProfile()
        Profiles.save()
        notify(T("notice.saved"))
    else
        notify(T("notice.cancelled"))
    end
    app.state = app.back
end

function app.openRename()
    if openOverlay("rename") then
        app.renameText = Profiles.active().name
        love.keyboard.setKeyRepeat(true)
    end
end

local function closeRename(save)
    love.keyboard.setKeyRepeat(false)
    if save then
        local name = app.renameText:gsub("^%s+", ""):gsub("%s+$", "")
        if name ~= "" then
            Profiles.active().name = name
            Profiles.save()
        end
    end
    app.state = app.back
end

function app.openTable()
    openOverlay("table")
end

local function closeTable()
    app.state = app.back
end

----------------------------------------------------------------------------
-- Presses: every raw input arrives here with the actions it activates
----------------------------------------------------------------------------

local KEY_NAV = { ["key:up"] = "up", ["key:down"] = "down", ["key:left"] = "left", ["key:right"] = "right" }

local function onPress(id, actions)
    if app.state == "remap" then
        if Remap.input(id) == "save" then closeRemap(true) end
        return
    end
    if app.state == "rename" then return end

    local has = {}
    for _, a in ipairs(actions) do has[a] = true end

    if app.state == "game" then
        if has.pause then
            app.openPause()
        elseif has.restart then
            app.restart()
        else
            if has.bomb then app.game.bombRequested = true end
            if has.auto then app.game.autoFire = not app.game.autoFire end
        end
    elseif app.state == "pause" then
        local cmd
        if has.up then cmd = "up"
        elseif has.down then cmd = "down"
        elseif has.left then cmd = "left"
        elseif has.right then cmd = "right"
        elseif has.fire then cmd = "confirm"
        elseif has.focus or has.pause then cmd = "back"
        elseif has.restart then app.restart() return
        else cmd = KEY_NAV[id] end   -- arrow keys always work in the menu
        if cmd then Menu.nav(cmd, app) end
    elseif app.state == "table" then
        if has.fire or has.focus or has.pause then closeTable() end
    end
end

----------------------------------------------------------------------------
-- Fixed-step loop
----------------------------------------------------------------------------

local function step()
    app.tick = app.tick + 1
    if app.noticeT > 0 then app.noticeT = app.noticeT - 1 end
    if app.state ~= "game" then return end

    local g = app.game
    local was = g.phase
    stepInput.dx, stepInput.dy = Input.direction()
    stepInput.fire = Input.isDown("fire")
    stepInput.focus = Input.isDown("focus")
    g:step(stepInput)

    -- End of session: the result is compared with the active profile's record.
    if was == "run" and g.phase == "done" then
        local best, previous = Profiles.submit(g.result)
        app.lastResult = { result = g.result, best = best, previous = previous }
        Profiles.save()
    end
end

function love.load()
    love.graphics.setBackgroundColor(Gfx.C.bg)
    love.graphics.setLineStyle("smooth")
    love.keyboard.setKeyRepeat(false)

    Profiles.load()
    -- Bundled Japanese font: if the file is missing, Japanese is not offered.
    I18n.japaneseAvailable = Gfx.loadJapaneseFont()
    if not I18n.set(Profiles.data.settings.lang) then
        Profiles.data.settings.lang = I18n.lang
    end
    applyProfile()
    Menu.build(app)

    app.game = Game.new()
    resetSession()

    Input.listener = onPress
    for _, j in ipairs(love.joystick.getJoysticks()) do
        Input.joystickadded(j)
    end
end

function love.update(dt)
    -- With vsync at 60 Hz, one frame = one step: absorb the timer jitter.
    if math.abs(dt - STEP) < 0.002 then dt = STEP end
    app.acc = app.acc + math.min(dt, 0.1)
    local steps = 0
    while app.acc >= STEP and steps < 6 do
        app.acc = app.acc - STEP
        steps = steps + 1
        step()
    end
    if app.acc > STEP then app.acc = 0 end
end

function love.draw()
    Render.draw(app)
end

----------------------------------------------------------------------------
-- Keyboard
----------------------------------------------------------------------------

local function renameKey(key)
    if key == "return" or key == "kpenter" then
        closeRename(true)
    elseif key == "escape" then
        closeRename(false)
    elseif key == "backspace" then
        local offset = utf8.offset(app.renameText, -1)
        if offset then app.renameText = app.renameText:sub(1, offset - 1) end
    end
end

local function remapKey(key, scancode)
    if key == "escape" then
        closeRemap(false)
    elseif key == "tab" then
        Remap.skip()
    elseif Remap.stage == "summary" and (key == "return" or key == "kpenter") then
        closeRemap(true)
    elseif Remap.stage == "summary" and key == "backspace" then
        Remap.restart()
    elseif key == "return" or key == "kpenter" or key == "backspace" or key:match("^f%d+$") then
        Remap.message = T("remap.reserved", key:upper())
    else
        Input.keypressed(scancode)
    end
end

function love.keypressed(key, scancode, isrepeat)
    if app.state == "rename" then
        renameKey(key)
        return
    end
    if isrepeat then return end
    if app.state == "remap" then
        remapKey(key, scancode)
        return
    end

    -- Fixed keys, never bindable.
    if key == "escape" then
        if app.state == "game" then app.openPause()
        elseif app.state == "pause" then app.resume()
        elseif app.state == "table" then closeTable() end
    elseif key == "return" or key == "kpenter" then
        if app.state == "game" then
            if app.game.phase ~= "run" then app.restart() end
        elseif app.state == "pause" then
            Menu.nav("confirm", app)
        elseif app.state == "table" then
            closeTable()
        end
    elseif key == "tab" then
        if app.state == "table" then closeTable() else app.openTable() end
    elseif key == "f11" then
        love.window.setFullscreen(not love.window.getFullscreen(), "desktop")
    elseif key == "f12" then
        if app.state ~= "table" then app.cycleLanguage(1) end
    elseif key == "backspace" then
        -- Switches mode, except mid-session (an accidental press would cancel it).
        local busy = (app.state == "game" and app.game.phase == "run") or app.state == "table"
        if not busy then app.toggleMode() end
    elseif key:match("^f%d+$") then
        if app.state == "table" then return end
        if key == "f1" then app.selectProfile(1)
        elseif key == "f2" then app.selectProfile(2)
        elseif key == "f3" then app.selectProfile(3)
        elseif key == "f4" then app.selectProfile(4)
        elseif key == "f5" then app.openRemap()
        elseif key == "f6" then app.openRename()
        elseif key == "f7" then app.cycleDifficulty(1)
        elseif key == "f8" then app.toggleDuration()
        elseif key == "f9" then app.newSeed()
        elseif key == "f10" then app.cycleRotation(1) end
    else
        Input.keypressed(scancode)
    end
end

function love.keyreleased(key, scancode)
    Input.keyreleased(scancode)
end

function love.textinput(text)
    if app.state ~= "rename" then return end
    text = text:gsub("%c", "")
    if text ~= "" and (utf8.len(app.renameText) or 0) + (utf8.len(text) or 0) <= NAME_MAX then
        app.renameText = app.renameText .. text
    end
end

----------------------------------------------------------------------------
-- Gamepads (hot-plugging included) and window
----------------------------------------------------------------------------

function love.joystickadded(j)
    Input.joystickadded(j)
    notify(T("notice.pad_on", j:getName()))
end

function love.joystickremoved(j)
    Input.joystickremoved(j)
    notify(T("notice.pad_off"))
    if app.state == "game" and app.game.phase == "run" then app.openPause() end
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
    if app.state == "game" and app.game.phase == "run" then app.openPause() end
end

function love.quit()
    Profiles.save()
end
