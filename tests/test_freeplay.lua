-- End-to-end scenarios of the free-training application: keyboard, gamepads,
-- remapping, profiles, save file, pattern determinism, sessions, languages
-- and enemy waves. Scenarios share the file-local variables below.

return function(H, M)
local frame, key, keyup, tap, check, near = H.frame, H.key, H.keyup, H.tap, H.check, H.near
local files, joysticks, win = M.files, M.joysticks, M.window

local Input, Profiles, Game, Remap, Menu, Patterns, I18n, Render

-- Fresh start, then refresh the module references (they are reloaded by every boot).
local function boot()
    H.boot()
    Input, Profiles, Game = require("src.input"), require("src.profiles"), require("src.game")
    Remap, Menu, Patterns = require("src.remap"), require("src.menu"), require("src.patterns")
    I18n = require("src.i18n")
end

-- Access to main.lua's internal state through the draw function.
local function app()
    Render = require("src.render")
    local captured
    local original = Render.draw
    Render.draw = function(a) captured = a original(a) end
    love.draw()
    Render.draw = original
    return captured
end

----------------------------------------------------------------------------
-- 1. Start without a gamepad, every layout
----------------------------------------------------------------------------
boot()
local A = app()
check(A.state == "game" and A.game.phase == "ready", "starts in free training")
check(Input.padInfo() == nil, "no gamepad detected")
for _, size in ipairs({ { 900, 720 }, { 480, 360 }, { 1080, 1920 }, { 3840, 1080 }, { 700, 700 } }) do
    win.w, win.h = size[1], size[2]
    for _, rot in ipairs({ 0, 1, 3 }) do
        Profiles.data.settings.rotation = rot
        frame(3)
    end
end
Profiles.data.settings.rotation = 0
win.w, win.h = 900, 720
check(M.drawCalls() > 500, "the display draws something")
check(I18n.lang == "en" and Profiles.data.settings.lang == "en", "first run: English")
check(Profiles.active().name == "Default" and Profiles.data.profiles[2].name == "Profile 2", "default profile names are in English")

----------------------------------------------------------------------------
-- 2. Keyboard: movement, diagonals, last input wins
----------------------------------------------------------------------------
local p = A.game.player
local x0, y0 = p.x, p.y
key("right") frame(30) keyup("right")
check(near(p.x - x0, 150), "30 ticks to the right = 150 units (" .. (p.x - x0) .. ")")
x0, y0 = p.x, p.y
key("left") key("up") frame(30) keyup("left") keyup("up")
local d = 150 * 0.70710678
check(near(x0 - p.x, d) and near(y0 - p.y, d), "normalised diagonal")
check(near(math.sqrt((x0 - p.x) ^ 2 + (y0 - p.y) ^ 2), 150), "diagonal no faster than one axis")

key("left") frame(1)
check(Input.direction() == -1, "left alone")
key("right") frame(1)
check(Input.direction() == 1, "left then right: right wins")
keyup("right") frame(1)
check(Input.direction() == -1, "right released: left resumes")
key("right") frame(1) keyup("left") frame(1) key("left") frame(1)
check(Input.direction() == -1, "right then left: left wins")
keyup("left") keyup("right") frame(1)
check(Input.direction() == 0, "neutral")
key("up") key("down") frame(1)
local _, dy = Input.direction()
check(dy == 1, "up then down: down wins")
keyup("up") keyup("down")

-- Focus: slower, hitbox displayed (draws without error).
x0 = p.x
key("lshift") key("right") frame(30) keyup("right") keyup("lshift")
check(near(p.x - x0, 62.5), "focus: 125 units per second")

-- Held fire, auto-fire, bomb in free training.
key("z") frame(10)
check(#A.game.shots > 0, "held fire")
keyup("z") frame(80)
check(#A.game.shots == 0, "no shots after release")
tap("c")
check(A.game.autoFire == true, "auto-fire on")
frame(10)
check(#A.game.shots > 0, "auto-fire shoots without a key press")
tap("c")
check(A.game.autoFire == false, "auto-fire off")
tap("x")
check(A.game.bombCd > 0 and A.game.bombStock == 3, "free bomb outside a session, stock intact")

----------------------------------------------------------------------------
-- 3. Gamepad: hot plug, default profile
----------------------------------------------------------------------------
local pad = H.pad("Xbox 360 Controller", true)
joysticks[1] = pad
love.joystickadded(pad)
frame(2)
local name, kind = Input.padInfo()
check(name == "Xbox 360 Controller" and kind == true, "gamepad recognised")
love.gamepadpressed(pad, "dpleft") frame(1)
check(Input.isDown("left") and Input.lastRaw == "pad:dpleft", "d-pad left")
-- A gamepad also emits raw events: they must be ignored.
love.joystickpressed(pad, 14)
love.joystickhat(pad, 1, "l")
love.joystickaxis(pad, 1, -1)
check(Input.lastRaw == "pad:dpleft", "raw events from a gamepad ignored")
love.gamepadreleased(pad, "dpleft") frame(1)
check(not Input.isDown("left"), "d-pad released")
love.gamepadpressed(pad, "a") frame(8)
check(Input.isDown("fire") and #A.game.shots > 0, "A = fire")
love.gamepadreleased(pad, "a")
-- Directions on the left stick and trigger: axis identifiers with hysteresis.
love.gamepadaxis(pad, "leftx", 0.9) frame(1)
check(Input.lastRaw == "pad:leftx+", "left axis +")
love.gamepadaxis(pad, "leftx", 0.45) frame(1)
check(Input.lastRaw == "pad:leftx+", "hysteresis: still active at 0.45")
love.gamepadaxis(pad, "leftx", -0.9) frame(1)
check(Input.lastRaw == "pad:leftx-", "left axis -")
love.gamepadaxis(pad, "leftx", 0) frame(1)
love.gamepadaxis(pad, "triggerleft", 1) frame(1)
check(Input.lastRaw == "pad:triggerleft+", "trigger")
love.gamepadaxis(pad, "triggerleft", 0) frame(1)

----------------------------------------------------------------------------
-- 4. Remap mode
----------------------------------------------------------------------------
-- Layout "directions on the right, actions on the left".
local layout = { "y", "a", "x", "b", "dpleft", "dpdown", "dpright", "dpup", "start", "back" }
local function pressPad(button)
    M.advance(0.2)
    love.gamepadpressed(pad, button) frame(1) love.gamepadreleased(pad, button) frame(1)
end

-- 4a. Escape cancels without changing anything.
key("f5") frame(2)
check(A.state == "remap", "F5 opens remapping")
pressPad("rightshoulder") pressPad("leftshoulder")
check(Remap.pending.up == "pad:rightshoulder" and Remap.index == 3, "successive captures")
key("escape") frame(2)
check(A.state == "game" and Profiles.active().pad.up == "pad:dpup", "Escape: nothing is changed")

-- 4b. Bounce: a second press right after is not captured.
key("f5") frame(2)
M.advance(0.2)
love.gamepadpressed(pad, "y") love.gamepadreleased(pad, "y")
love.gamepadpressed(pad, "y") love.gamepadreleased(pad, "y")
check(Remap.index == 2, "the lock filters the double press")
key("escape") frame(2)

-- 4c. Conflict reported, then start over.
key("f5") frame(2)
for i = 1, 10 do pressPad(i == 6 and "a" or layout[i]) end   -- focus and down on A
check(Remap.stage == "summary", "summary after ten captures")
local conflicts, involved = Remap.conflicts()
check(#conflicts == 1 and conflicts[1].id == "pad:a" and involved.down and involved.focus, "conflict detected")
M.advance(0.2)
love.gamepadpressed(pad, "dpleft") love.gamepadreleased(pad, "dpleft")
check(A.state == "remap", "no gamepad confirmation when there is a conflict")
frame(2)
key("backspace") frame(2)
check(Remap.stage == "capture" and Remap.index == 1 and next(Remap.pending) == nil, "Backspace starts over")

-- 4d. Full remap, Tab skips an action, confirm with the new Fire button.
for i = 1, 8 do pressPad(layout[i]) end
key("tab") frame(1)          -- Pause: keep
pressPad("back")
check(Remap.stage == "summary" and #Remap.conflicts() == 0, "remap without conflict")
check(Remap.pending.pause == nil, "action skipped")
pressPad("dpleft")           -- new Fire button
check(A.state == "game", "confirmed with the new Fire button")
local bp = Profiles.active().pad
check(bp.up == "pad:y" and bp.right == "pad:b" and bp.fire == "pad:dpleft" and bp.pause == "pad:start",
    "bindings saved")
check(Profiles.active().key.up == "key:up", "keyboard fallback kept")
love.gamepadpressed(pad, "y") frame(1)
local _, dy2 = Input.direction()
check(dy2 == -1, "Y = up after remap")
love.gamepadreleased(pad, "y") frame(1)

-- 4e. Capturing a keyboard key: goes to the keyboard slot.
key("f5") frame(2)
M.advance(0.2)
key("i") keyup("i") frame(1)
check(Remap.pending.up == "key:i", "keyboard key captured")
key("f7") frame(1)
check(Remap.message ~= nil and Remap.index == 2, "reserved F key refused")
for _ = 2, 10 do key("tab") frame(1) end
check(Remap.stage == "summary", "summary")
key("return") frame(2)
check(A.state == "game" and Profiles.active().key.up == "key:i" and Profiles.active().pad.up == "pad:y",
    "keyboard remapped without touching the gamepad")

----------------------------------------------------------------------------
-- 5. Profiles: selection, renaming, persistence
----------------------------------------------------------------------------
key("f2") frame(2)
check(Profiles.data.active == 2 and Profiles.active().pad.up == "pad:dpup", "F2: default profile 2")
love.gamepadpressed(pad, "dpup") frame(1)
local _, dy3 = Input.direction()
check(dy3 == -1, "profile 2 bindings applied")
love.gamepadreleased(pad, "dpup")
key("f6") frame(2)
check(A.state == "rename", "F6 opens renaming")
for _ = 1, 20 do love.keypressed("backspace", "backspace", true) end
for ch in ("Main droite é"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do love.textinput(ch) end
love.keypressed("backspace", "backspace", false)   -- erases "é" (2 bytes)
love.textinput("è")
frame(2)
key("return") frame(2)
check(A.state == "game" and Profiles.active().name == "Main droite è", "profile renamed: " .. Profiles.active().name)
for _ = 1, 30 do love.textinput("x") end
key("f6") frame(1)
for _ = 1, 30 do love.textinput("x") end
check(require("utf8").len(A.renameText) == 16, "name limited to 16 characters")
key("escape") frame(1)
check(Profiles.active().name == "Main droite è", "Escape cancels renaming")
key("f1") frame(2)

-- Full restart: everything is read back from the save file.
check(files["save.lua"] ~= nil, "save file written")
love.quit()
boot()
A = app()
check(Profiles.data.active == 1 and Profiles.active().pad.fire == "pad:dpleft", "bindings kept")
check(Profiles.active().key.up == "key:i", "keyboard kept")
check(Profiles.data.profiles[2].name == "Main droite è", "name kept")

-- Corrupt or hostile save: back to defaults, no error.
local saved = files["save.lua"]
for _, bad in ipairs({ "this is not lua", "return 42", "return { profiles = { { pad = 3, best = { x = 1 } } }, active = 99 }", "error('boom')" }) do
    files["save.lua"] = bad
    boot()
    frame(2)
    check(Profiles.data.active == 1 and Profiles.active().pad.fire == "pad:a", "invalid save tolerated")
end
files["save.lua"] = saved
boot()
A = app()

-- Legacy file name: read when save.lua does not exist, then rewritten as save.lua.
files["sauvegarde.lua"], files["save.lua"] = saved, nil
boot()
A = app()
check(Profiles.active().pad.fire == "pad:dpleft" and Profiles.data.profiles[2].name == "Main droite è", "legacy save file read")
Profiles.save()
check(files["save.lua"] ~= nil and files["save.lua"]:find("Pad Dojo save file", 1, true) ~= nil, "save.lua written with English header")
files["sauvegarde.lua"] = "return 42"
boot()
A = app()
check(Profiles.active().pad.fire == "pad:dpleft", "save.lua takes precedence over the legacy file")
files["sauvegarde.lua"] = nil

----------------------------------------------------------------------------
-- 6. Pattern determinism
----------------------------------------------------------------------------
local function signature(seed, level, duration, script)
    local g = Game.new()
    g:configure(level, duration, seed)
    g:start()
    local log, count, peak = {}, 0, 0
    local spawn = g.spawnBullet
    g.spawnBullet = function(self, x, y, angle, speed, kind)
        count = count + 1
        log[#log + 1] = string.format("%d:%.4f:%.4f:%.5f:%s", self.tick, x, y, angle, kind)
        return spawn(self, x, y, angle, speed, kind)
    end
    local inp = { dx = 0, dy = 0, fire = false, focus = false }
    while g.phase == "run" do
        if script then script(g, inp) end
        g:step(inp)
        if #g.bullets > peak then peak = #g.bullets end
    end
    return table.concat(log, "|"), count, peak, g
end

local s1, n1, peak1, g1 = signature(1, 2, 60)
local s2 = signature(1, 2, 60)
check(s1 == s2 and n1 > 100, "same seed, same difficulty: same sequence (" .. n1 .. " bullets)")
check(signature(2, 2, 60) ~= s1, "different seed: different sequence")
check(signature(1, 3, 60) ~= s1, "different difficulty: different sequence")
check(g1.result and g1.tick == 3600, "60 s session = 3600 ticks")

-- The schedule does not depend on the player; 60 s is the exact start of 120 s.
local function describe(list, limit)
    local out = {}
    for _, e in ipairs(list) do
        if not limit or e.tick < limit then
            out[#out + 1] = e.tick .. e.shape .. e.x .. e.kind .. string.format("%.4f", e.phase)
        end
    end
    return table.concat(out, "|"), #out
end
local short = Patterns.schedule(7, 2, 60)
local long = Patterns.schedule(7, 2, 120)
local sa, na = describe(short)
local sb = describe(long, short[#short].tick + 1)
check(sa == sb and na > 10, "the 60 s schedule is the start of the 120 s one")
local kinds = {}
for _, e in ipairs(short) do kinds[e.kind] = (kinds[e.kind] or 0) + 1 end
check(kinds.aimed and kinds.ring and kinds.fan, "the three pattern families are present")

-- An active player (movement, fire, bombs) replays identically.
local function player(g, inp)
    local t = g.tick
    inp.dx = (math.floor(t / 40) % 3) - 1
    inp.dy = (math.floor(t / 90) % 3) - 1
    inp.fire = true
    inp.focus = (math.floor(t / 200) % 2) == 1
    if t % 700 == 350 then g.bombRequested = true end
end
local p1, _, _, ga = signature(5, 3, 60, player)
local p2, _, _, gb = signature(5, 3, 60, player)
check(p1 == p2, "same inputs: same game")
for _, k in ipairs({ "hits", "bombs", "graze", "kills" }) do
    check(ga.result[k] == gb.result[k], "reproducible measure: " .. k)
end
check(ga.result.bombs == 3 and ga.result.kills > 0, "bombs limited to 3, enemies destroyed")

print("--- balance (idle player / active player) ---")
for level = 1, 3 do
    local _, n, peak, g = signature(1, level, 60)
    local _, _, _, h = signature(1, level, 60, player)
    print(string.format("%-9s bullets %4d  peak on screen %3d  idle: hits %2d graze %3d | active: hits %2d graze %3d kills %2d",
        "level " .. level, n, peak, g.result.hits, g.result.graze, h.result.hits, h.result.graze, h.result.kills))
end
local n60 = select(2, describe(Patterns.schedule(1, 1, 60)))
local n60h = select(2, describe(Patterns.schedule(1, 3, 60)))
check(n60h > n60, "denser on hard than on easy")

----------------------------------------------------------------------------
-- 7. Full session in the application, records, table, menu
----------------------------------------------------------------------------
key("return") frame(1)
check(A.game.phase == "run", "Enter starts the session")
key("return") frame(1)
check(A.game.tick == 2, "Enter does not interrupt a running session")
love.gamepadpressed(pad, "x") frame(1) love.gamepadreleased(pad, "x")   -- X = left in this profile
frame(400)
key("x") frame(1) keyup("x")   -- keyboard bomb
check(A.game.stats.bombs == 1 and A.game.bombStock == 2 and #A.game.bullets == 0, "bomb: bullets cleared, stock decremented")
key("x") frame(1) keyup("x")
check(A.game.stats.bombs == 1, "cooldown respected")

-- Pause with Escape, navigation, resume.
key("escape") frame(2)
check(A.state == "pause", "Escape pauses")
local tickPaused = A.game.tick
frame(30)
check(A.game.tick == tickPaused, "the timer stops while paused")
key("down") frame(1) keyup("down")
check(Menu.index == 2, "arrows in the menu")
key("up") frame(1) keyup("up")
key("escape") frame(1)
check(A.state == "game", "resume")

-- Hot unplug during the session: automatic pause.
joysticks[1] = nil
love.joystickremoved(pad) frame(2)
check(A.state == "pause" and Input.padInfo() == nil, "unplug: pause and message")
joysticks[1] = pad
love.joystickadded(pad) frame(2)
check(Input.padInfo() == "Xbox 360 Controller", "replug detected")
love.gamepadpressed(pad, "start") frame(1) love.gamepadreleased(pad, "start")
check(A.state == "game", "Pause (gamepad) resumes from the menu")

-- Quick restart.
love.gamepadpressed(pad, "back") frame(1) love.gamepadreleased(pad, "back")
check(A.game.phase == "run" and A.game.tick <= 2 and A.game.stats.bombs == 0, "quick restart")

-- Until the end.
local guard = 0
while A.game.phase == "run" do frame(20) guard = guard + 1 assert(guard < 400) end
check(A.game.phase == "done" and A.lastResult and A.lastResult.best == true, "end of session, first record")
frame(5)
local first = A.lastResult.result
check(Profiles.best(1, "session", 2, 60).hits == first.hits, "record saved")

key("tab") frame(3)
check(A.state == "table", "Tab opens the table")
key("tab") frame(2)
check(A.state == "game" and A.game.phase == "done", "back to the results")

-- Second identical session (idle player): same result, no new record.
key("return") frame(1)
while A.game.phase == "run" do frame(20) end
check(A.lastResult.result.hits == first.hits and A.lastResult.result.graze == first.graze,
    "same seed, same inputs: same measures")
check(A.lastResult.best == false, "equal result: no new record")
frame(3)

-- Pause menu: every row, with the gamepad (profile 1: Y up, A down, X left, B right, d-pad left = fire).
key("escape") frame(2)
local function nav(button) love.gamepadpressed(pad, button) frame(1) love.gamepadreleased(pad, button) frame(1) end
local function goto_(text)
    for _ = 1, 20 do
        if Menu.items[Menu.index].id == text then return end
        nav("a")
    end
    error("row not found: " .. text)
end
goto_("menu.difficulty") nav("b")
check(Profiles.data.settings.difficulty == 3 and A.game.phase == "ready", "difficulty changed, session reset")
nav("x") nav("x")
check(Profiles.data.settings.difficulty == 1, "difficulty: left")
goto_("menu.duration") nav("dpleft")
check(Profiles.data.settings.duration == 120 and A.game.total == 7200, "duration 120 s")
goto_("menu.seed") nav("b")
check(Profiles.data.settings.seed == 2, "seed + 1")
nav("dpleft")
check(Profiles.data.settings.seed ~= 2, "new random seed")
goto_("menu.rotation") nav("b") frame(2)
check(Profiles.data.settings.rotation == 1, "rotation 90 degrees clockwise")
nav("b") frame(2)
check(Profiles.data.settings.rotation == 3, "rotation 90 degrees counter-clockwise")
nav("b")
check(Profiles.data.settings.rotation == 0, "no rotation")
goto_("menu.profile") nav("b")
check(Profiles.data.active == 2, "next profile")
love.gamepadpressed(pad, "dpleft") frame(1) love.gamepadreleased(pad, "dpleft")   -- profile 2: d-pad
check(Profiles.data.active == 1, "previous profile (profile 2 bindings)")
goto_("menu.table") nav("dpleft") frame(2)
check(A.state == "table", "table from the menu")
key("escape") frame(1)
check(A.state == "pause", "back to the menu")
goto_("menu.remap") nav("dpleft") frame(2)
check(A.state == "remap", "remap from the menu")
key("escape") frame(1)
check(A.state == "pause", "back to the menu after cancelling")
goto_("menu.rename") nav("dpleft") frame(2)
check(A.state == "rename", "rename from the menu")
key("escape") frame(1)
goto_("menu.clear") nav("dpleft") frame(1)
check(Menu.armed and Profiles.best(1, "session", 2, 60) ~= nil, "clear: confirmation requested")
nav("dpleft") frame(1)
check(Profiles.best(1, "session", 2, 60) == nil, "records cleared")
goto_("menu.restart") nav("dpleft") frame(2)
check(A.state == "game" and A.game.phase == "run", "restart from the menu")
key("escape") frame(1)
goto_("menu.quit") nav("dpleft")
check(M.quitCalled, "quit")
key("escape") frame(1)

-- F keys in game.
key("f7") key("f8") key("f9") key("f10") key("f10") key("f10") key("f11") frame(3)
check(A.game.phase == "ready" and Profiles.data.settings.duration == 60, "F keys: settings")
key("f3") frame(1)
check(Profiles.data.active == 3, "F3")
key("f1") frame(1)

-- Focus loss during a session: pause, keys released.
key("return") key("right") frame(5)
love.focus(false) frame(2)
check(A.state == "pause" and not Input.isDown("right"), "focus loss: pause and release")
keyup("right") key("escape") frame(1)

----------------------------------------------------------------------------
-- 8. Raw joystick fallback (gamepad not recognised as such)
----------------------------------------------------------------------------
joysticks[1] = nil
love.joystickremoved(pad)
local raw = H.pad("Generic USB Joystick", false, { 0, 0, -1 })
joysticks[1] = raw
love.joystickadded(raw) frame(2)
check(select(2, Input.padInfo()) == false, "raw joystick detected")
love.joystickpressed(raw, 3) frame(1)
check(Input.lastRaw == "joy:b3", "raw button")
love.joystickreleased(raw, 3)
love.joystickhat(raw, 1, "lu") frame(1)
love.joystickhat(raw, 1, "u") frame(1)
love.joystickhat(raw, 1, "ru") frame(1)
check(Input.lastRaw == "joy:h1r", "hat: diagonals decomposed (" .. tostring(Input.lastRaw) .. ")")
love.joystickhat(raw, 1, "c")
love.joystickaxis(raw, 2, -1) frame(1)
check(Input.lastRaw == "joy:a2-", "raw axis")
love.joystickaxis(raw, 2, 0)
love.joystickaxis(raw, 3, -0.9) frame(1)
check(Input.lastRaw == "joy:a2-", "trigger resting at -1: no phantom input")
love.joystickaxis(raw, 3, 1) frame(1)
check(Input.lastRaw == "joy:a3+", "raw trigger pressed")
love.joystickaxis(raw, 3, -1)

-- Full remap on the raw joystick: buttons, hat and axis.
key("f5") frame(2)
local function rawPress(fn) M.advance(0.2) fn() frame(1) end
rawPress(function() love.joystickhat(raw, 1, "u") end) love.joystickhat(raw, 1, "c")
rawPress(function() love.joystickhat(raw, 1, "d") end) love.joystickhat(raw, 1, "c")
rawPress(function() love.joystickaxis(raw, 1, -1) end) love.joystickaxis(raw, 1, 0)
rawPress(function() love.joystickaxis(raw, 1, 1) end) love.joystickaxis(raw, 1, 0)
for b = 1, 6 do rawPress(function() love.joystickpressed(raw, b) end) love.joystickreleased(raw, b) end
check(Remap.stage == "summary" and #Remap.conflicts() == 0, "remap on the raw joystick")
key("return") frame(2)
local rp = Profiles.active().pad
check(rp.up == "joy:h1u" and rp.left == "joy:a1-" and rp.fire == "joy:b1" and rp.restart == "joy:b6",
    "raw hat, axes and buttons assigned")
love.joystickaxis(raw, 1, 1) frame(1)
check(Input.direction() == 1, "raw axis = right")
love.joystickaxis(raw, 1, 0)

----------------------------------------------------------------------------
-- 9. Languages
----------------------------------------------------------------------------
-- Every key exists in the three languages, with the same %s and %d.
local function specs(s)
    local out = {}
    for spec in s:gmatch("%%[%a]") do out[#out + 1] = spec end
    return table.concat(out)
end
local count = 0
for k, fr in pairs(I18n.STRINGS.fr) do
    count = count + 1
    for _, lang in ipairs({ "en", "ja" }) do
        local other = I18n.STRINGS[lang][k]
        check(other ~= nil, "key missing in " .. lang .. ": " .. k)
        check(specs(fr) == specs(other), "different formats in " .. lang .. ": " .. k)
    end
end
for _, lang in ipairs({ "en", "ja" }) do
    for k in pairs(I18n.STRINGS[lang]) do check(I18n.STRINGS.fr[k] ~= nil, "extra key in " .. lang .. ": " .. k) end
end
-- Every key used in the code exists.
local used = 0
for _, path in ipairs({ "main.lua", "src/panel.lua", "src/render.lua", "src/menu.lua" }) do
    local src = io.open(path):read("a")
    for k in src:gmatch('T%("([%w_.]+)"') do
        if k:sub(-1) ~= "." then
            used = used + 1
            check(I18n.STRINGS.fr[k] ~= nil, "key used but missing: " .. k .. " (" .. path .. ")")
        end
    end
    for k in src:gmatch('id = "([%w_.]+)"') do check(I18n.STRINGS.fr[k] ~= nil, "menu label missing: " .. k) end
    -- No hard-coded accented text left outside comments.
    for line in src:gmatch("[^\n]+") do
        local code = line:gsub("%-%-.*$", "")
        check(not code:find('"[^"]*[\195][^"]*"'), "hard-coded text in " .. path .. ": " .. line)
    end
end
for _, a in ipairs(Input.ACTIONS) do check(I18n.STRINGS.fr["action." .. a], "action." .. a) end
for dx = -1, 1 do for dy = -1, 1 do check(I18n.STRINGS.fr["dir." .. dx .. "," .. dy], "direction") end end
print(count .. " strings per language, " .. used .. " uses checked")

-- F12 cycles through the languages; every screen draws in each of them.
check(I18n.japaneseAvailable and I18n.lang == "en", "Japanese font found, English by default")
check(I18n.t("action.fire") == "Fire" and I18n.t("notice.seed", 7) == "Seed: 7", "English texts")
local function allScreens()
    frame(2)
    key("escape") frame(2)                    -- menu
    key("tab") frame(2) key("tab") frame(1)   -- table
    key("f6") frame(2) key("escape") frame(1) -- rename
    key("f5") frame(2)
    for i = 1, 10 do rawPress(function() love.joystickpressed(raw, 1) end) love.joystickreleased(raw, 1) end
    frame(2)                                  -- summary with conflicts
    key("escape") frame(1) key("escape") frame(1)
    win.w, win.h = 1080, 1920 frame(2) win.w, win.h = 900, 720
end
allScreens()
key("f12") frame(2)
check(I18n.lang == "fr" and Profiles.data.settings.lang == "fr", "F12: French")
check(I18n.t("action.fire") == "Tir" and I18n.t("notice.seed", 7) == "Graine : 7", "French texts")
allScreens()
key("f12") frame(2)
check(I18n.lang == "ja" and I18n.t("action.fire") == "ショット", "F12: Japanese")
allScreens()
-- The language is kept after a restart.
love.quit()
boot()
A = app()
check(I18n.lang == "ja", "language kept")
key("escape") frame(1)
for _ = 1, 20 do if Menu.items[Menu.index].id == "menu.language" then break end key("down") frame(1) keyup("down") end
key("right") frame(1) keyup("right")
check(I18n.lang == "en", "language from the menu")
key("left") frame(1) keyup("left")
check(I18n.lang == "ja", "previous language from the menu")
key("escape") frame(1)

-- Font file removed: Japanese is skipped, the save falls back to English.
M.fontMissing = true
love.quit()
boot()
A = app()
check(not I18n.japaneseAvailable and I18n.lang == "en", "no font: fall back to English")
key("f12") frame(2)
check(I18n.lang == "fr", "no font: French")
key("f12") frame(2)
check(I18n.lang == "en" and A.notice:find("\n"), "no font: Japanese skipped, message shown")

----------------------------------------------------------------------------
-- 10. Enemy waves mode
----------------------------------------------------------------------------
local Waves = require("src.waves")
local function waveSig(seed)
    local out = {}
    for i, d in ipairs(Waves.schedule(seed, 60)) do
        out[i] = d.kind .. string.format(":%.5f:%.5f:%.5f:%d", d.a, d.b, d.c, d.side)
    end
    return table.concat(out, "|")
end
check(waveSig(3) == waveSig(3) and waveSig(3) ~= waveSig(4), "wave sequence fixed by the seed")
local defs = Waves.schedule(3, 60)
local seen = {}
for i = 1, 7 do seen[defs[i].kind] = true end
local distinct = 0
for _ in pairs(seen) do distinct = distinct + 1 end
check(distinct == 7, "the first seven waves cover the seven formations")
for i = 2, 60 do check(defs[i].kind ~= defs[i - 1].kind, "never the same formation twice in a row") end
for _, def in ipairs(defs) do
    for level = 1, 3 do
        for _, index in ipairs({ 1, 15, 80 }) do
            local list = Waves.spawns(def, level, index)
            check(#list >= 1, "non-empty wave")
            for i, ev in ipairs(list) do
                check(ev.dt >= 0 and (i == 1 or ev.dt >= list[i - 1].dt), "spawns in order")
                check(ev.x >= -30 and ev.x <= 510 and ev.hp > 0, "valid spawn (" .. def.kind .. ")")
                if level == 1 then check(ev.fire == nil, "no lone shot on Easy") end
            end
        end
    end
end

local function runWaves(seed, level, duration, script)
    local g = Game.new()
    g:configure(level, duration, seed, "waves")
    g:start()
    local inp = { dx = 0, dy = 0, fire = false, focus = false }
    local order = {}
    local last = 0
    while g.phase == "run" do
        if script then script(g, inp) end
        g:step(inp)
        if g.wave.index ~= last then last = g.wave.index order[#order + 1] = g.waveDefs[last].kind end
    end
    return g, table.concat(order, ",")
end
-- Player that aims at the lowest ship and fires continuously.
local function hunter(g, inp)
    local p, target = g.player, nil
    for _, e in ipairs(g.enemies) do
        if not target or e.y > target.y then target = e end
    end
    inp.fire, inp.dy = true, 0
    inp.focus = target ~= nil and target.shape == "big"
    if target and math.abs(target.x - p.x) > 6 then inp.dx = (target.x > p.x) and 1 or -1 else inp.dx = 0 end
end
print("--- waves (idle player / hunter) ---")
for level = 1, 3 do
    local idle = runWaves(1, level, 60).result
    local g, order = runWaves(1, level, 60, hunter)
    local hunt = g.result
    local again = runWaves(1, level, 60, hunter).result
    print(string.format("level %d  idle: %2d/%2d waves, %3d escaped, %2d hits | hunter: %2d/%2d waves, avg %.1f s, %3d destroyed, %2d escaped, %2d hits",
        level, idle.cleared, idle.waves, idle.escaped, idle.hits, hunt.cleared, hunt.waves, hunt.avg / 60, hunt.kills, hunt.escaped, hunt.hits))
    check(idle.mode == "waves" and idle.cleared == 0 and idle.escaped > 10 and idle.kills == 0, "without firing: nothing is cleared")
    check(hunt.cleared > 5 and hunt.kills > 30 and hunt.avg > 0, "an active player clears waves")
    check(hunt.waves > idle.waves, "the pace depends on the player: more waves when they are destroyed quickly")
    for _, f in ipairs({ "cleared", "waves", "escaped", "kills", "hits", "avg" }) do
        check(hunt[f] == again[f], "reproducible waves: " .. f)
    end
    check(#g.enemies == 0 or g.wave.alive >= 0, "consistent ship count")
    local expected = {}
    for i = 1, hunt.waves do expected[i] = g.waveDefs[i].kind end
    check(order:sub(1, #table.concat(expected, ",")) == table.concat(expected, ","), "waves follow the seed's order")
end

-- In the application: Backspace changes mode, separate records.
M.fontMissing = false
love.quit()
boot()
A = app()
I18n.set("fr")
Profiles.data.settings.difficulty, Profiles.data.settings.duration, Profiles.data.settings.seed = 2, 60, 1
key("backspace") frame(2)
check(Profiles.data.settings.mode == "waves" and A.game.mode == "waves" and A.game.phase == "ready", "Backspace: waves mode")
key("return") frame(3)
check(A.game.phase == "run" and A.game.wave ~= nil, "waves session started")
key("backspace") frame(1)
check(Profiles.data.settings.mode == "waves" and A.game.phase == "run", "Backspace has no effect mid-session")
key("z") key("lshift")
while A.game.phase == "run" do frame(20) end
keyup("z") keyup("lshift")
frame(3)
local wr = A.lastResult.result
check(wr.mode == "waves" and A.lastResult.best and wr.waves > 5, "waves result saved as a record")
check(Profiles.best(Profiles.data.active, "waves", 2, 60).waves == wr.waves, "waves mode record")
local other = Profiles.best(Profiles.data.active, "session", 2, 60)
check(other == nil or other.waves == 0, "the patterns mode record is untouched")
for _ = 1, 3 do
    frame(2)                                  -- results
    key("tab") frame(2) key("tab") frame(1)   -- waves table
    key("escape") frame(2) key("escape") frame(1)
    key("f12") frame(1)
end
key("return") frame(1)
while A.game.phase == "run" do frame(20) end
frame(2)
check(A.lastResult.best == false and A.lastResult.previous ~= nil, "second run without firing: no record")
-- Kept after a restart, then back to patterns mode from the menu.
love.quit()
boot()
A = app()
check(Profiles.data.settings.mode == "waves" and A.game.mode == "waves", "mode kept")
check(Profiles.best(Profiles.data.active, "waves", 2, 60).cleared == wr.cleared, "waves record kept")
key("escape") frame(1)
for _ = 1, 20 do if Menu.items[Menu.index].id == "menu.mode" then break end key("down") frame(1) keyup("down") end
key("right") frame(2) keyup("right")
check(Profiles.data.settings.mode == "session" and A.game.mode == "session", "mode changed from the menu")
key("escape") frame(1)

end
