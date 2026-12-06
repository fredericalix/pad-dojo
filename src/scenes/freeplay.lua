-- Free play scene: today's program (game, pause, remap, rename, comparison
-- table) as a state machine inside one scene.
-- enter args: `open` ("remap", "rename" or "table") opens that overlay on
-- entry; `returnTo` (scene name) is switched to when that overlay closes.
-- `exam` = { mode, level, seed, duration, onDone, returnTo } plays the daily
-- session's exam instead: one run of `duration` seconds with those
-- settings, whatever free play's are.
-- The settings, the profiles and the comparison table are out of reach
-- (pause menu: resume or abandon; restart does nothing; F12 does not change
-- the language, which would write save.lua), nothing is submitted to the
-- records nor saved, and the result card's confirm calls onDone(result)
-- once. Abandoning switches to returnTo (default "daily") and reports
-- nothing.
local Audio = require("src.audio")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Progress = require("src.progress")
local Game = require("src.game")
local Remap = require("src.remap")
local Menu = require("src.menu")
local Render = require("src.render")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Actions = require("src.actions")
local Grading = require("src.grading")
local utf8 = require("utf8")

local T = I18n.t

local NAME_MAX = 16

local app = {
    state = "game",    -- "game", "pause", "remap", "rename" or "table"
    back = "game",     -- state to return to when leaving an overlay
    returnTo = nil,    -- scene to switch to when the current overlay closes
    game = nil,
    tick = 0,          -- logical frame counter (animations)
    renameText = "",
    lastResult = nil,  -- result of the last finished session
    exam = nil,        -- the exam's arguments, nil in free play
    examHanded = false,
    doneTick = 0,      -- app.tick when the exam ended
    RESULT_GUARD = 30, -- ticks during which the exam's result card ignores input
}

local Freeplay = { app = app }

-- Music: the exam has its own track; it is lowered outside the game itself
-- (pause menu, remapping, renaming, comparison table).
function Freeplay:music() return app.exam and "exam" or "freeplay" end
function Freeplay:musicQuiet() return app.state ~= "game" end

local stepInput = { dx = 0, dy = 0, fire = false, focus = false }

local notify = Scenes.notify

local function applyProfile()
    local p = Profiles.active()
    Input.setBindings(p.pad, p.key)
end

-- Puts the session back to standby with the current settings.
local function resetSession()
    local e = app.exam
    if e then
        app.game:configure(e.level, e.duration, e.seed, e.mode)
    else
        local s = Profiles.data.settings
        app.game:configure(s.difficulty, s.duration, s.seed, s.mode)
    end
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

-- Back to the state the overlay was opened from, or to the scene that asked
-- for the overlay.
local function closeOverlay()
    app.state = app.back
    if app.returnTo then
        local name = app.returnTo
        app.returnTo = nil
        Scenes.switch(name)
    end
end

----------------------------------------------------------------------------
-- Application commands (keyboard, pause menu)
----------------------------------------------------------------------------

function app.openPause()
    if app.state == "game" then
        Menu.open()
        app.state = "pause"
        Audio.play("back")
    end
end

function app.resume()
    if app.state == "pause" then app.state = "game" end
end

function app.restart()
    if app.exam then return end
    resetSession()
    app.game:start()
    app.state = "game"
end

-- Setting changes live in src/actions.lua; the ones that affect the session
-- also put it back to standby here.

function app.selectProfile(i)
    if Actions.selectProfile(i) then resetSession() end
end

function app.cycleProfile(d)
    if Actions.cycleProfile(d) then resetSession() end
end

function app.cycleDifficulty(d)
    Actions.cycleDifficulty(d)
    resetSession()
end

-- Toggles between bullet patterns and enemy waves (a free play setting).
function app.toggleMode()
    local s = Profiles.data.settings
    s.mode = (s.mode == "waves") and "session" or "waves"
    resetSession()
    Profiles.save()
    notify(T("notice.mode", T("mode." .. s.mode)))
end

function app.toggleDuration()
    Actions.toggleDuration()
    resetSession()
end

function app.stepSeed(d)
    Actions.stepSeed(d)
    resetSession()
end

function app.newSeed()
    Actions.newSeed()
    resetSession()
end

-- Back to the home screen; a running session is abandoned, not recorded.
function app.home()
    Scenes.switch("home")
end

-- Exam: leaves without reporting anything.
function app.abandonExam()
    Scenes.switch(app.exam.returnTo or "daily")
end

-- Exam: confirm on the ready card starts the run; on the result card it
-- hands the result over, once, after a short guard.
local function examConfirm()
    local g = app.game
    if g.phase == "ready" then
        g:start()
    elseif g.phase == "done" and not app.examHanded and app.tick - app.doneTick >= app.RESULT_GUARD then
        app.examHanded = true
        app.exam.onDone(g.result)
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
    closeOverlay()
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
    closeOverlay()
end

function app.openTable()
    openOverlay("table")
end

local function closeTable()
    closeOverlay()
end

----------------------------------------------------------------------------
-- Scene entry: a fresh session in standby, optionally an overlay
----------------------------------------------------------------------------

local OPEN = { remap = app.openRemap, rename = app.openRename, table = app.openTable }

function Freeplay:enter(args)
    args = args or {}
    local open = args.open and OPEN[args.open]
    assert(open or args.open == nil, "freeplay: unknown open value: " .. tostring(args.open))
    local exam = args.exam
    if exam then
        assert(not open, "freeplay: an exam opens no overlay")
        assert((exam.mode == "session" or exam.mode == "waves") and type(exam.level) == "number"
            and type(exam.seed) == "number" and type(exam.duration) == "number"
            and type(exam.onDone) == "function", "freeplay: incomplete exam")
    end
    app.exam, app.examHanded, app.doneTick = exam, false, 0
    app.state, app.back, app.returnTo = "game", "game", nil
    applyProfile()
    Menu.build(app)
    app.game = Game.new()
    app.game.onSound = Audio.play
    resetSession()
    if open then
        open()
        app.returnTo = args.returnTo
    end
end

----------------------------------------------------------------------------
-- Presses: every raw input arrives here with the actions it activates
----------------------------------------------------------------------------

function Freeplay:press(id, actions)
    if app.state == "remap" then
        if Remap.input(id) == "save" then closeRemap(true) end
        return
    end
    if app.state == "rename" then return end

    local has = {}
    for _, a in ipairs(actions) do has[a] = true end

    if app.state == "game" and app.exam and app.game.phase ~= "run" then
        local cmd = Nav.fromPress(id, actions)
        if app.game.phase == "done" then
            if cmd == "confirm" or cmd == "back" then examConfirm() end
        elseif has.pause then
            app.openPause()
        elseif cmd == "confirm" then
            examConfirm()
        end
    elseif app.state == "game" then
        if has.pause then
            app.openPause()
        elseif has.restart then
            app.restart()
        else
            if has.bomb then app.game.bombRequested = true end
            if has.auto then app.game.autoFire = not app.game.autoFire end
        end
    elseif app.state == "pause" then
        local cmd = Nav.fromPress(nil, actions)     -- bound actions first
        if not cmd and has.restart then app.restart() return end
        cmd = cmd or Nav.fromPress(id, {})          -- arrow keys always work in the menu
        if cmd then Menu.nav(cmd, app) end
    elseif app.state == "table" then
        if has.fire or has.focus or has.pause then closeTable() end
    end
end

----------------------------------------------------------------------------
-- Fixed step
----------------------------------------------------------------------------

function Freeplay:step()
    app.tick = app.tick + 1
    if app.state ~= "game" then return end

    local g = app.game
    local was = g.phase
    stepInput.dx, stepInput.dy = Input.direction()
    stepInput.fire = Input.isDown("fire")
    stepInput.focus = Input.isDown("focus")
    g:step(stepInput)
    if was == "run" and g.phase == "done" then Audio.play("result") end

    -- End of session: the result is compared with the active profile's record,
    -- and the session's length is added to today's training time.
    if was == "run" and g.phase == "done" and app.exam then
        -- Exam: scored, not submitted nor saved; the daily session records it.
        app.lastResult = { result = g.result, score = Grading.exam(g.result) }
        app.doneTick = app.tick
    elseif was == "run" and g.phase == "done" then
        local best, previous = Profiles.submit(g.result)
        app.lastResult = { result = g.result, best = best, previous = previous }
        Profiles.save()
        Progress.addTime(g.duration)
    end
end

function Freeplay:draw()
    Render.draw(app)
end

----------------------------------------------------------------------------
-- Keyboard
----------------------------------------------------------------------------

-- Keys the shell must not handle itself (F11, F12): text entry and remapping
-- take every key; the language stays fixed while the table is open, and
-- during an exam (changing it writes save.lua, which an exam never does).
function Freeplay:ownsKey(key)
    return app.state == "rename" or app.state == "remap"
        or (key == "f12" and (app.state == "table" or app.exam ~= nil))
end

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

function Freeplay:keypressed(key, scancode, isrepeat)
    if app.state == "rename" then
        renameKey(key)
        return
    end
    if isrepeat then return end
    if app.state == "remap" then
        remapKey(key, scancode)
        return
    end

    -- Exam: only the menu and confirm keys; the others reach the bindings.
    if app.exam then
        if key == "escape" then
            if app.state == "game" and app.game.phase == "done" then examConfirm()
            elseif app.state == "game" then app.openPause()
            elseif app.state == "pause" then app.resume() end
        elseif key == "return" or key == "kpenter" then
            if app.state == "game" then examConfirm()
            elseif app.state == "pause" then Menu.nav("confirm", app) end
        elseif key ~= "tab" and key ~= "backspace" and not key:match("^f%d+$") then
            Input.keypressed(scancode)
        end
        return
    end

    -- Fixed keys, never bindable (F11 and F12 are handled by the shell).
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
        elseif key == "f10" then Actions.cycleRotation(1) end
    else
        Input.keypressed(scancode)
    end
end

function Freeplay:textinput(text)
    if app.state ~= "rename" then return end
    text = text:gsub("%c", "")
    if text ~= "" and (utf8.len(app.renameText) or 0) + (utf8.len(text) or 0) <= NAME_MAX then
        app.renameText = app.renameText .. text
    end
end

----------------------------------------------------------------------------
-- Gamepads (hot-plugging) and window focus
----------------------------------------------------------------------------

-- Unplugging the gamepad pauses a running session (the notice comes from main.lua).
function Freeplay:padChanged(connected)
    if not connected and app.state == "game" and app.game.phase == "run" then app.openPause() end
end

function Freeplay:focusLost()
    if app.state == "game" and app.game.phase == "run" then app.openPause() end
end

return Freeplay
