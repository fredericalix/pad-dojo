return function(H, M)
    -- Start from a fresh save and a window: earlier files leave rebound
    -- profiles and fullscreen behind.
    M.files["save.lua"], M.files["sauvegarde.lua"], M.window.fullscreen = nil, nil, false
    H.boot()
    local Scenes, Nav = require("src.scenes"), require("src.nav")
    local log = {}
    Scenes.register("probe", {
        enter = function(_, a) log[#log + 1] = "enter:" .. tostring(a and a.x) end,
        leave = function() log[#log + 1] = "leave" end,
        step = function() log[#log + 1] = "step" end,
    })
    Scenes.switch("probe", { x = 7 })
    H.check(log[1] == "enter:7", "enter receives args")
    H.check(Scenes.fade == 0, "switch starts a fade")
    H.frame(9)
    H.check(Scenes.fade == 1, "fade completes in 9 steps")
    Scenes.switch("freeplay")
    H.check(log[#log] == "leave", "leave called on switch")
    H.check(Nav.fromPress("key:up", {}) == "up", "arrow keys navigate without bindings")
    H.check(Nav.fromPress("pad:a", { "fire" }) == "confirm", "fire confirms")
    H.check(Nav.fromPress("pad:b", { "focus" }) == "back", "focus goes back")
    H.check(Nav.fromKey("escape") == "back" and Nav.fromKey("return") == "confirm", "keys")
    H.check(Nav.fromPress("pad:x", { "bomb" }) == nil, "other actions ignored")

    -- Every boot reloads the modules: always ask the fresh scene manager.
    local function scene() return select(2, require("src.scenes").current()) end

    H.boot()
    Scenes = require("src.scenes")
    local _, name = Scenes.current()
    H.check(name == "home", "boots on the home screen")
    H.tap("down") H.tap("down") H.tap("return")
    H.check(select(2, Scenes.current()) == "freeplay", "third row opens free play")
    H.key("escape") H.frame(2)                      -- pause menu
    local Menu = require("src.menu")
    for _ = 1, 20 do if Menu.selectedId() == "menu.home" then break end H.tap("down") end
    H.tap("return") H.frame(10)
    H.check(select(2, Scenes.current()) == "home", "pause menu returns to the dojo")

    -- Review focus 5: pad useless, keyboard still navigates everything.
    -- Profiles.load() puts back the default for a missing binding, so the
    -- wipe is done again after every boot rather than through the save file.
    local Profiles, Input
    local function bootWiped()
        H.boot()
        Scenes, Profiles, Input = require("src.scenes"), require("src.profiles"), require("src.input")
        local p = Profiles.active()
        p.pad.fire, p.pad.focus, p.key.fire, p.key.focus = nil, nil, nil, nil
        Input.setBindings(p.pad, p.key)
    end
    local Menu2
    local function pauseToHome()
        H.tap("escape") H.frame(2)
        Menu2 = require("src.menu")
        for _ = 1, 20 do if Menu2.selectedId() == "menu.home" then break end H.tap("down") end
        H.tap("return") H.frame(10)
    end
    -- Each row from a fresh boot: where Enter lands, and how the scene is left.
    local walk = {
        { row = 2, enter = "drills", label = "drills" },
        { row = 3, enter = "freeplay", label = "free play", leave = pauseToHome },
        { row = 4, enter = "home", label = "progress (not there yet)" },
        { row = 5, enter = "settings", label = "settings", leave = function() H.tap("escape") H.frame(10) end },
    }
    for _, w in ipairs(walk) do
        bootWiped() for _ = 1, w.row - 1 do H.tap("down") end
        H.tap("return") H.frame(10)
        H.check(scene() == w.enter, "unbound Fire/Focus, Enter on " .. w.label .. ": " .. w.enter)
        if w.leave then w.leave() else H.tap("escape") H.frame(10) end
        H.check(scene() == "home", "unbound Fire/Focus, left " .. w.label .. " back to home")
    end
    H.check(not Profiles.active().pad.fire and not Profiles.active().key.focus, "the bindings stayed wiped")
    -- Still unbound: a free-play session starts with Enter, and the dojo is
    -- reached again from the pause menu with arrows and Enter.
    bootWiped()
    H.tap("escape")
    H.check(scene() == "home", "Esc on the home screen does nothing")
    H.tap("down") H.tap("down") H.tap("return")
    H.tap("return") H.frame(10)
    H.check(scene() == "freeplay" and H.app().game.phase == "run", "unbound: Enter starts a session")
    pauseToHome()
    H.check(scene() == "home", "unbound: back to the dojo mid-session")
    -- Still unbound: remap and rename from the settings, cancelled with Esc.
    H.tap("down") H.tap("down") H.tap("return")
    H.check(scene() == "settings", "unbound: settings")
    H.tap("down") H.tap("return")
    H.check(scene() == "freeplay" and H.app().state == "remap", "unbound: remap opened with Enter")
    H.key("escape") H.frame(2)
    H.check(scene() == "settings", "unbound: Esc cancels remap back to the settings")
    H.tap("down") H.tap("return")
    H.check(scene() == "freeplay" and H.app().state == "rename", "unbound: rename opened with Enter")
    H.key("escape") H.frame(2)
    H.check(scene() == "settings", "unbound: Esc cancels rename back to the settings")
    H.tap("escape")
    H.check(scene() == "home" and not Profiles.active().pad.fire, "unbound: home again, bindings still wiped")

    -- Home rows of scenes that do not exist yet: "soon", and nothing happens.
    H.boot()
    local I18n, Home = require("src.i18n"), require("src.scenes.home")
    Scenes = require("src.scenes")
    H.check(Home.list.items[1].id == "home.daily" and Home.list.items[1].value() == I18n.t("home.soon"),
        "daily session marked as coming soon")
    H.tap("return")
    H.check(scene() == "home", "a row without its scene does nothing")
    H.tap("up")
    H.check(Home.list.items[Home.list.index].id == "home.quit", "the list wraps around")
    H.tap("return")
    H.check(M.quitCalled, "quit row")
    M.quitCalled = false

    -- Settings: every row reachable with the gamepad's bound directions.
    H.boot()
    Scenes, Profiles, Input, I18n = require("src.scenes"), require("src.profiles"), require("src.input"), require("src.i18n")
    local Settings = require("src.scenes.settings")
    local pad = H.pad("Pad", true)
    M.joysticks[1] = pad
    love.joystickadded(pad)
    local function button(b) love.gamepadpressed(pad, b) H.frame(1) love.gamepadreleased(pad, b) H.frame(1) end
    for _ = 1, 4 do button("dpdown") end
    button("a")
    H.check(scene() == "settings", "settings opened with the gamepad")
    local function row(id)
        for _ = 1, 12 do
            if Settings.list.items[Settings.list.index].id == id then return end
            button("dpdown")
        end
        error("row not found: " .. id)
    end
    local s = Profiles.data.settings
    row("settings.difficulty") button("dpright")
    H.check(s.difficulty == 3, "difficulty: right")
    button("dpleft") button("dpleft")
    H.check(s.difficulty == 1, "difficulty: left")
    row("settings.duration") button("a")
    H.check(s.duration == 120, "duration toggled")
    row("settings.seed") button("dpright")
    H.check(s.seed == 2, "seed + 1")
    row("settings.rotation") button("dpright")
    H.check(s.rotation == 1, "rotation")
    button("dpleft")
    H.check(s.rotation == 0, "rotation back")
    row("settings.language") button("dpright")
    H.check(I18n.lang == "fr" and s.lang == "fr" and Scenes.notice() ~= nil, "language from the settings")
    button("dpleft")
    H.check(I18n.lang == "en", "previous language")
    row("settings.fullscreen") button("a")
    H.check(M.window.fullscreen, "fullscreen from the settings")
    H.key("f11") H.frame(1) H.keyup("f11")
    H.check(not M.window.fullscreen, "F11 shares the fullscreen toggle")
    row("settings.profile") button("dpright")
    H.check(Profiles.data.active == 2, "next profile")
    button("dpleft")
    H.check(Profiles.data.active == 1, "previous profile")
    H.check(M.files["save.lua"]:find('%["difficulty"%] = 1') ~= nil, "settings saved")
    -- Records are cleared only after a second confirmation.
    Profiles.active().best.d2_60 = { seed = 1, hits = 0, bombs = 0, graze = 0, kills = 0 }
    row("settings.clear") button("a")
    H.check(Profiles.active().best.d2_60 ~= nil and Settings.list.items[Settings.list.index].value() ~= nil,
        "clear: confirmation requested")
    button("dpdown") button("dpup") button("a")
    H.check(Profiles.active().best.d2_60 ~= nil, "moving away disarms the confirmation")
    button("a")
    H.check(Profiles.active().best.d2_60 == nil, "records cleared")
    button("b")
    H.check(scene() == "home", "Focus leaves the settings")
    love.joystickremoved(pad)
    M.joysticks[1] = nil

    -- Settings opens remap in free play; Esc cancels and lands back on Settings.
    H.tap("return")
    H.check(scene() == "settings", "the home screen kept its selection")
    for _ = 1, 12 do
        if Settings.list.items[Settings.list.index].id == "settings.remap" then break end
        H.tap("down")
    end
    H.tap("return")
    H.check(scene() == "freeplay" and H.app().state == "remap", "remap opened from the settings")
    H.key("f12") H.frame(1) H.keyup("f12")
    H.key("f11") H.frame(1) H.keyup("f11")
    H.check(I18n.lang == "en" and not M.window.fullscreen, "remap owns F11 / F12 (veto)")
    H.key("escape") H.frame(2)
    H.check(scene() == "settings", "Esc in remap returns to the settings")
    H.tap("down") H.tap("return")
    H.check(scene() == "freeplay" and H.app().state == "rename", "rename opened from the settings")
    love.textinput("!") H.key("return") H.frame(2)
    H.check(scene() == "settings" and Profiles.active().name == "Default!", "rename returns to the settings")
    H.tap("f12")
    H.check(I18n.lang == "fr", "F12 works in the settings")
    H.tap("f12") H.tap("f12")
    H.check(I18n.lang == "en", "back to English")

    -- F12 does nothing while the comparison table is open.
    H.tap("escape") H.tap("up") H.tap("up") H.tap("return")
    H.check(scene() == "freeplay", "free play again")
    H.tap("tab")
    H.check(H.app().state == "table", "table open")
    H.tap("f12")
    H.check(I18n.lang == "en", "F12 ignored while the table is open")
    H.tap("tab")
    H.tap("f12")
    H.check(I18n.lang == "fr", "F12 back once the table is closed")
    H.tap("f12") H.tap("f12")

    -- Back to the dojo mid-session: the session is abandoned, not recorded.
    H.tap("return") H.frame(30)
    H.check(H.app().game.phase == "run", "session running")
    H.tap("escape")
    Menu = require("src.menu")
    for _ = 1, 20 do if Menu.selectedId() == "menu.home" then break end H.tap("down") end
    H.tap("return")
    H.check(scene() == "home", "back to the dojo mid-session")
    H.frame(120)
    H.check(next(Profiles.active().best) == nil, "abandoned session not recorded")
    H.tap("return")
    H.check(scene() == "freeplay" and H.app().game.phase == "ready", "free play starts afresh")

    -- Programming errors fail loudly.
    local ok, err = pcall(Scenes.switch, "nowhere")
    H.check(not ok and tostring(err):find("unknown scene: nowhere", 1, true), "unknown scene: clear error")
    ok, err = pcall(Scenes.switch, "freeplay", { open = "bogus" })
    H.check(not ok and tostring(err):find("unknown open value: bogus", 1, true), "unknown args.open: clear error")

    -- Playfield renderer: a running session draws for 10 s without error, and
    -- the background grid is static (same first line 30 ticks apart).
    H.freeplay()
    H.tap("return")
    H.check(H.app().game.phase == "run", "renderer: session running")
    local calls, t0, firstLines = M.drawCalls(), H.app().tick, {}
    for _ = 1, 600 do
        H.frame(1)
        local t = H.app().tick - t0
        if t == 10 or t == 40 then firstLines[t] = M.lastLine() end
    end
    H.check(M.drawCalls() > calls, "renderer: 600 frames of a session draw")
    local a, b = firstLines[10], firstLines[40]
    H.check(a and b and #a == #b, "renderer: first line captured at tick 10 and tick 40")
    local same = true
    for i = 1, #a do same = same and a[i] == b[i] end
    H.check(same, "renderer: the grid does not scroll")
    -- The options used by the drills: ghost player and overlay.
    local overlaid = false
    calls = M.drawCalls()
    require("src.render").drawGame(H.app().game, H.app().tick,
        { ghost = true, overlay = function() overlaid = true end })
    H.check(overlaid and M.drawCalls() > calls, "renderer: ghost player and overlay draw")

    -- Notices: a new one replaces the current one, but not an important one,
    -- which is shown for its full time; notices sent meanwhile wait.
    H.boot()
    local S = require("src.scenes")
    local function text() return (S.notice()) end
    S.notify("a") S.notify("b")
    H.check(text() == "b", "notices: the latest ordinary one shows")
    S.notify("keep", true) S.notify("c") S.notify("keep2", true)
    for i = 1, 5 do S.notify("x" .. i) end
    H.check(text() == "keep", "notices: an important one is not replaced")
    H.frame(149) H.check(text() == "keep", "notices: shown for its full time")
    H.frame(1) H.check(text() == "c", "notices: then the next one in order")
    H.frame(1) S.notify("d") H.check(text() == "d", "notices: an ordinary one still replaces an ordinary one")
    H.frame(150) H.check(text() == "keep2", "notices: the waiting important one")
    H.frame(150) H.check(text() == "x1", "notices: queue in order (1)")
    H.frame(150) H.check(text() == "x2", "notices: queue in order (2)")
    H.frame(150) H.check(text() == nil, "notices: the queue keeps four, the rest is dropped")
    S.notify("e") S.notify("f", true)
    H.check(text() == "f", "notices: an important one replaces an ordinary one")
    H.frame(150)

    -- Leave a fresh save and a windowed mode for the files that follow.
    M.files["save.lua"], M.window.fullscreen = nil, false
end
