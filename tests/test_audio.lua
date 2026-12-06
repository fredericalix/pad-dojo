-- Sound: the effect recipes, the two settings, which effect answers which
-- event, the music of each screen and its fades, running without an audio
-- device or without the music files, and the proof that sound never
-- changes a run.
return function(H, M)
    local TRACK_FILES = { "assets/music/menu.ogg", "assets/music/drill.ogg", "assets/music/freeplay.ogg",
        "assets/music/exam.ogg" }
    local function musicFiles(present)
        for _, path in ipairs(TRACK_FILES) do M.files[path] = present and "ogg" or nil end
    end
    local function reset()
        M.files["save.lua"], M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil, nil
        M.sources, M.audioBroken = {}, false
    end
    local function settings() return require("src.profiles").data.settings end
    -- Modules are reloaded by every H.boot(): always ask for the current one.
    local function scenes() return require("src.scenes") end
    -- Opens a row of the home screen: 3 is free play, 5 the settings.
    local function open(row)
        require("src.scenes.home").list.index = row
        H.tap("return")
    end
    -- Starts recording the names given to Audio.play; returns the list.
    local function spy()
        local Audio = require("src.audio")
        local names, real = {}, Audio.play
        Audio.play = function(name)
            names[#names + 1] = name
            return real(name)
        end
        return names
    end
    local function count(names, name)
        local n = 0
        for _, v in ipairs(names) do
            if v == name then n = n + 1 end
        end
        return n
    end
    local function stream(path)
        for _, src in ipairs(M.sources) do
            if src.kind == "stream" and src.path == path then return src end
        end
    end
    local function effectPlays()
        local n = 0
        for _, src in ipairs(M.sources) do
            if src.kind == "static" then n = n + src.plays end
        end
        return n
    end

    ------------------------------------------------------------------------
    -- Recipes
    ------------------------------------------------------------------------
    reset() musicFiles(false) H.boot()
    local Synth = require("src.synth")
    local wantedNames = { "shot", "explosion", "hit", "bomb", "graze", "goal", "move", "confirm", "back", "count", "go",
        "result", "badge" }
    for _, name in ipairs(wantedNames) do
        local recipe = Synth.RECIPES[name]
        H.check(recipe ~= nil, "recipe exists: " .. name)
        local a, b = Synth.render(recipe), Synth.render(recipe)
        local length = 0
        for _, layer in ipairs(recipe) do length = math.max(length, (layer.at or 0) + layer.dur) end
        H.check(#a == math.floor(length * Synth.RATE), name .. ": as long as its layers")
        local peak, same, inRange = 0, #a == #b, true
        for i = 1, #a do
            local v = a[i]
            if v ~= v or v < -1 or v > 1 then inRange = false end
            if math.abs(v) > peak then peak = math.abs(v) end
            if v ~= b[i] then same = false end
        end
        H.check(inRange, name .. ": samples within -1..1")
        H.check(peak > 0.1, name .. ": audible")
        H.check(same, name .. ": the same samples at every render")
        H.check(a[1] == 0 and math.abs(a[#a]) < 0.05, name .. ": starts and ends near silence (no click)")
    end
    local known = 0
    for _ in pairs(Synth.RECIPES) do known = known + 1 end
    H.check(known == #wantedNames, "no recipe without a test")

    ------------------------------------------------------------------------
    -- Launch, settings and their save
    ------------------------------------------------------------------------
    local Audio = require("src.audio")
    H.check(Audio.available, "effects are built at launch")
    local statics = 0
    for _, src in ipairs(M.sources) do
        if src.kind == "static" then statics = statics + 1 end
    end
    H.check(statics == known + 1 + 3 + 1, "one source per effect, more for those that overlap (shot, explosion, graze)")
    H.check(settings().sfx == 2 and settings().music == 2, "both levels default to medium")

    local Actions = require("src.actions")
    local seen = {}
    for _ = 1, 4 do
        Actions.cycleSfx(1)
        seen[#seen + 1] = settings().sfx
    end
    H.check(table.concat(seen, ",") == "3,0,1,2", "effect level cycles 3, 0, 1, 2")
    Actions.cycleMusic(-1)
    H.check(settings().music == 1, "music level steps down")
    H.check(scenes().notice() == "Music: low", "the notice names the new level")
    H.check(M.files["save.lua"]:find('["sfx"] = 2', 1, true) and M.files["save.lua"]:find('["music"] = 1', 1, true),
        "both levels are saved")
    H.boot()
    H.check(settings().sfx == 2 and settings().music == 1, "and read back at the next launch")

    -- A save from before sound existed, and one with nonsense levels.
    local old = M.files["save.lua"]:gsub('%["sfx"%] = 2,', ""):gsub('%["music"%] = 1,', "")
    H.check(not old:find("sfx", 1, true) and not old:find("music", 1, true), "test save without the sound levels")
    M.files["save.lua"] = old
    H.boot()
    H.check(settings().sfx == 2 and settings().music == 2, "an older save gets the default levels")
    require("src.profiles").data.settings.sfx = 2
    require("src.profiles").save()
    M.files["save.lua"] = M.files["save.lua"]:gsub('%["sfx"%] = 2', '["sfx"] = 9'):gsub('%["music"%] = 2', '["music"] = "loud"')
    H.check(M.files["save.lua"]:find('["sfx"] = 9', 1, true) and M.files["save.lua"]:find('["music"] = "loud"', 1, true),
        "test save with levels out of range")
    H.boot()
    H.check(settings().sfx == 2 and settings().music == 2, "levels out of range fall back to the default")

    -- The settings screen offers both.
    reset() H.boot()
    open(5)
    H.check(select(2, scenes().current()) == "settings", "settings reached from the home screen")
    local SettingsScene = require("src.scenes.settings")
    local rows = {}
    for i, item in ipairs(SettingsScene.list.items) do rows[item.id] = i end
    H.check(rows["settings.sfx"] and rows["settings.music"], "the settings list has both rows")
    SettingsScene.list.index = rows["settings.sfx"]
    H.tap("right")
    H.check(settings().sfx == 3, "right raises the effect level")
    SettingsScene.list.index = rows["settings.music"]
    H.tap("left") H.tap("left") H.tap("left")
    H.check(settings().music == 3, "left from 2 goes through 1 and 0 and wraps to 3")
    H.frame(2)

    ------------------------------------------------------------------------
    -- Effects
    ------------------------------------------------------------------------
    reset() H.boot()
    local names = spy()
    H.tap("down")
    H.check(count(names, "move") == 1, "moving in a menu ticks")
    H.tap("return")
    H.check(count(names, "confirm") == 1, "confirming chimes")
    H.tap("escape")
    H.check(count(names, "back") == 1, "going back answers too")

    -- Level 0: no source is started, at any volume.
    Audio = require("src.audio")
    local before = effectPlays()
    Audio.play("shot")
    H.check(effectPlays() == before + 1, "an effect starts one source")
    local started
    for _, src in ipairs(M.sources) do
        if src.kind == "static" and src.playing then started = src end
    end
    H.check(started and H.near(started.volume, 0.60), "at the medium level's volume")
    settings().sfx = 0
    before = effectPlays()
    Audio.play("shot") Audio.ui("confirm")
    H.check(effectPlays() == before, "effects off: nothing is started")
    settings().sfx = 3
    Audio.play("no such effect")
    H.check(effectPlays() == before, "an unknown name is ignored")
    Audio.ui(nil) Audio.ui("something else")
    H.check(effectPlays() == before, "so is a command that is not a menu command")

    -- A drill: countdown ticks, go, the game's own events, the result.
    reset() H.boot()
    names = spy()
    scenes().switch("drill", { drill = "priority", level = 1, source = "free", returnTo = "drills", tutorial = false })
    H.frame(125)
    H.check(count(names, "count") == 3 and count(names, "go") == 1, "three ticks and a go for the countdown")
    local Drill = require("src.scenes.drill")
    H.check(Drill.phase == "run", "the run started")
    H.key("z") H.frame(60)
    H.check(count(names, "shot") >= 5, "holding fire makes shot sounds")
    H.keyup("z")
    Drill.runGame.tick = Drill.runGame.total - 2 H.frame(4)
    H.check(Drill.phase == "result" and count(names, "result") + count(names, "badge") == 1,
        "the end of the attempt plays the result, or the badge fanfare")

    ------------------------------------------------------------------------
    -- Music
    ------------------------------------------------------------------------
    reset() musicFiles(true) H.boot()
    Audio = require("src.audio")
    H.frame(1)
    local menu = stream("assets/music/menu.ogg")
    H.check(menu and menu.playing and menu.looping, "the menu track starts on the home screen, looping")
    H.check(Audio.state() == "menu", "and is the playing track")
    H.frame(40)
    H.check(H.near(menu.volume, 0.60 * 0.55), "faded in to the medium level, under the effects")
    open(5)                         -- settings: same track, not restarted
    H.frame(5)
    H.check(Audio.state() == "menu" and menu.plays == 1, "another menu screen keeps the track going")
    H.tap("escape")

    open(3)                         -- free play
    H.check(select(2, scenes().current()) == "freeplay", "free play reached")
    H.frame(10)
    H.check(Audio.state() == "menu" and menu.volume < 0.60 * 0.55, "the old track fades out first")
    H.frame(60)
    local free = stream("assets/music/freeplay.ogg")
    H.check(not menu.playing and free and free.playing and Audio.state() == "freeplay",
        "then free play's track takes over")
    H.frame(40)
    local full = free.volume
    H.check(H.near(full, 0.60 * 0.55), "at full level once faded in")
    H.tap("return")                 -- start the session
    H.tap("escape") H.frame(20)     -- pause
    H.check(H.app().state == "pause" and H.near(free.volume, full * 0.35), "the pause menu lowers the music")
    H.tap("escape") H.frame(20)
    H.check(H.near(free.volume, full), "and resuming brings it back")

    -- The pause menu sets both levels without leaving the game.
    H.tap("escape")
    local Menu = require("src.menu")
    local at = {}
    for i, item in ipairs(Menu.items) do at[item.id] = i end
    H.check(at["settings.sfx"] and at["settings.music"], "free play's pause menu has both sound rows")
    Menu.index = at["settings.music"]
    H.tap("right") H.frame(20)
    H.check(settings().music == 3 and H.near(free.volume, 1.00 * 0.55 * 0.35), "right raises the music, heard at once")
    H.tap("left")
    Menu.index = at["settings.sfx"]
    H.tap("left")
    H.check(settings().music == 2 and settings().sfx == 1, "left lowers a level")
    H.tap("right")
    H.tap("escape") H.frame(20)

    -- The exam has its own track.
    scenes().switch("freeplay", { exam = { mode = "session", level = 2, seed = 7, duration = 60,
        onDone = function() end, returnTo = "home" } })
    H.frame(80)
    H.check(Audio.state() == "exam" and stream("assets/music/exam.ogg").playing, "the exam plays the exam track")

    -- A drill, then music off and on again.
    scenes().switch("drill", { drill = "tap", level = 1, source = "free", returnTo = "drills", tutorial = false })
    H.frame(80)
    local drill = stream("assets/music/drill.ogg")
    H.check(Audio.state() == "drill" and drill.playing, "a drill plays the drill track")
    settings().music = 0
    H.frame(1)
    H.check(drill.volume == 0, "music off: silent at once")
    H.frame(40)
    H.check(not drill.playing and Audio.state() == nil, "then the track is stopped")
    settings().music = 3
    H.frame(40)
    H.check(drill.playing and drill.plays == 2 and H.near(drill.volume, 1.00 * 0.55), "music back on: the track restarts")

    -- A drill's pause list has the two rows as well, between retry and quit.
    H.tap("escape")
    local Drill = require("src.scenes.drill")
    local ids = {}
    for i, item in ipairs(Drill.pauseList.items) do ids[i] = item.id end
    H.check(Drill.phase == "paused" and table.concat(ids, ",") == "drill.resume,drill.retry,settings.sfx,settings.music,drill.quit",
        "drill pause list: resume, retry, sound effects, music, quit")
    H.tap("down") H.tap("down") H.tap("left")
    H.check(settings().sfx == 1, "left on the effects row lowers them")
    H.tap("return")
    H.check(settings().sfx == 2 and Drill.phase == "paused", "confirm raises them and stays in the pause list")
    H.tap("down") H.tap("left")
    H.check(settings().music == 2, "the music row changes the music")
    H.tap("escape")
    H.check(Drill.phase ~= "paused", "back resumes the drill")

    -- The exam's pause menu too, between resume and abandon.
    scenes().switch("freeplay", { exam = { mode = "session", level = 2, seed = 7, duration = 60,
        onDone = function() end, returnTo = "home" } })
    H.tap("return") H.frame(5) H.tap("escape")
    Menu = require("src.menu")
    ids = {}
    for i, item in ipairs(Menu.items) do ids[i] = item.id end
    H.check(table.concat(ids, ",") == "menu.resume,settings.sfx,settings.music,exam.abandon",
        "exam pause menu: resume, sound effects, music, abandon")
    H.tap("down") H.tap("right")
    H.check(settings().sfx == 3, "the exam's pause menu changes the effects")
    H.tap("escape")

    -- Missing files: silence, no error; one missing track does not stop the others.
    reset() musicFiles(false) H.boot()
    H.frame(40)
    Audio = require("src.audio")
    H.check(Audio.state() == nil and stream("assets/music/menu.ogg") == nil, "no music file: no music, no error")
    M.files["assets/music/drill.ogg"] = "ogg"
    scenes().switch("drill", { drill = "tap", level = 1, source = "free", returnTo = "drills", tutorial = false })
    H.frame(40)
    H.check(Audio.state() == "drill", "a track that is there plays")
    scenes().switch("home")
    H.frame(80)
    H.check(Audio.state() == nil and not stream("assets/music/drill.ogg").playing, "and stops on a screen whose track is missing")

    ------------------------------------------------------------------------
    -- No audio device
    ------------------------------------------------------------------------
    reset() musicFiles(true)
    M.audioBroken = true
    H.boot()
    Audio = require("src.audio")
    H.check(not Audio.available, "without a device the effects are unavailable")
    Audio.play("shot") Audio.ui("confirm")
    H.tap("down") H.tap("return") H.frame(30)
    H.check(Audio.state() == nil and #M.sources == 0, "and the program runs on, silent")
    M.audioBroken = false

    ------------------------------------------------------------------------
    -- Sound never changes a run
    ------------------------------------------------------------------------
    reset() musicFiles(false) H.boot()
    local Game, Drills = require("src.game"), require("src.drills")
    local function run(def, level, listen)
        local g = Game.new()
        local heard = {}
        if listen then g.onSound = function(name) heard[name] = (heard[name] or 0) + 1 end end
        g:configureDrill(def, level, Drills.seed(def, level, 1)) g:start()
        local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        while g.phase == "run" do
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            def.pilot(g, g.drill.state, inp)
            if inp.bomb then g.bombRequested = true end
            g:step(inp)
        end
        return g.result, heard
    end
    local heardAny = {}
    for _, id in ipairs(Drills.ORDER) do
        local def = Drills.get(id)
        local silent = run(def, 2, false)
        local loud, heard = run(def, 2, true)
        local same = silent.score == loud.score and silent.hits == loud.hits
        for k, v in pairs(silent.metrics) do
            if loud.metrics[k] ~= v then same = false end
        end
        H.check(same, id .. ": the same result with and without a listener")
        for name in pairs(heard) do
            heardAny[name] = true
            H.check(Synth.RECIPES[name] ~= nil, id .. ": every sound asked for has a recipe (" .. name .. ")")
        end
    end
    H.check(heardAny.shot and heardAny.explosion and heardAny.bomb and heardAny.goal,
        "the autopilots make the game ask for shots, explosions, bombs and goals")
    musicFiles(false) reset()
end
