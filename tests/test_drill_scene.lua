-- Drill scene (tutorial, demonstration, countdown, run, result) and the drill
-- library: the flow, what is reported, and navigation with the pad alone and
-- the keyboard alone.
return function(H, M)
    M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil
    H.boot()
    local Scenes, Drill = require("src.scenes"), require("src.scenes.drill")
    local got = {}
    Drill.onAttempt = function(a) got[#got + 1] = a end
    Scenes.switch("drill", { drill = "tap", level = 1, source = "free" })
    local s = Scenes.current()
    H.check(s.phase == "tutorial", "starts on the tutorial card")
    H.tap("return") H.check(s.phase == "demo", "then the demonstration")
    H.frame(30) H.check(s.game.stats.travel > 0, "the ghost moves by itself")
    H.tap("return") H.check(s.phase == "countdown", "confirm skips the demonstration")
    H.frame(125) H.check(s.phase == "run", "countdown lasts 120 ticks")
    -- Review focus 3: pause paths record nothing.
    love.focus(false) H.frame(2)
    H.check(s.phase == "paused" and #got == 0, "focus loss pauses")
    H.tap("return") H.frame(2) H.check(s.phase == "run", "resume")
    local pad = H.pad("Pad", true) love.joystickadded(pad) love.joystickremoved(pad) H.frame(2)
    H.check(s.phase == "paused", "unplugging pauses")
    H.tap("up") H.tap("return") H.frame(12)     -- last row of the pause list: quit
    H.check(select(2, Scenes.current()) ~= "drill" and #got == 0, "quitting records nothing")
    -- A full attempt.
    Scenes.switch("drill", { drill = "tap", level = 1, source = "free", tutorial = false })
    s = Scenes.current() H.tap("return") H.frame(125 + 40 * 60 + 5)
    H.check(s.phase == "result" and #got == 1, "one attempt reported at the end")
    H.check(got[1].drill == "tap" and got[1].level == 1 and got[1].score == 0, "idle attempt scores 0")
    love.quit()
    H.check(#got == 1, "quitting the app adds nothing")

    ------------------------------------------------------------------------
    -- Beyond the brief's walk: the result card, attempts mode, the library.
    ------------------------------------------------------------------------
    local function scene() return select(2, require("src.scenes").current()) end
    local function rowIds(list)
        local ids = {}
        for i, item in ipairs(list.items) do ids[i] = item.id end
        return table.concat(ids, ",")
    end
    H.check(got[1].source == "free" and got[1].ticks == 2400 and got[1].hits == 0
        and got[1].metrics.gates == 0, "payload: source, run ticks, hits and metrics")
    H.check(rowIds(s.resultList) == "drill.retry,drill.next_level,drill.replay_tutorial,drill.back",
        "result rows at level 1")
    -- The demonstration and the run face the same layout (fixed seed).
    H.check(s.demoGame.seed == s.runGame.seed and s.runGame.seed == 1001, "demo and run share the seed")

    -- Next level: straight to the countdown at level 2.
    H.frame(40)
    H.tap("down") H.tap("return")
    H.check(s.phase == "countdown" and s.level == 2, "next level starts the countdown at level 2")
    H.check(require("src.scenes.drills").level("tap") == 2, "next level: the library remembers level 2")
    H.frame(125) H.check(s.phase == "run", "level 2 running")
    -- Esc pauses; retry from the pause list records nothing and counts down again.
    H.tap("escape") H.check(s.phase == "paused", "Esc pauses the run")
    H.tap("down") H.tap("return")
    H.check(s.phase == "countdown" and #got == 1, "retry from the pause list records nothing")
    H.tap("return") H.check(s.phase == "countdown", "confirm is ignored during the countdown")

    -- Level 3: no next level; replay tutorial goes back to the card.
    Scenes.switch("drill", { drill = "tap", level = 3, source = "free", tutorial = false })
    s = Scenes.current() H.frame(125 + 40 * 60 + 5)
    H.check(s.phase == "result" and #got == 2 and got[2].level == 3, "level 3 attempt reported")
    H.check(rowIds(s.resultList) == "drill.retry,drill.replay_tutorial,drill.back", "no next level at level 3")
    H.frame(40)
    H.tap("down") H.tap("return")
    H.check(s.phase == "tutorial" and s.level == 3, "replay tutorial: the card again, same level")
    H.tap("return") H.check(s.phase == "demo", "then the demonstration")
    H.frame(900) H.check(s.phase == "countdown", "the demonstration ends by itself after 15 s")
    -- Back on the result card returns to the scene named in returnTo.
    Scenes.switch("drill", { drill = "tap", level = 1, tutorial = false, returnTo = "home" })
    s = Scenes.current() H.frame(125 + 40 * 60 + 5)
    H.check(s.phase == "result", "result again")
    H.tap("escape") H.check(s.phase == "result", "the result card ignores input for a moment")
    H.frame(40) H.tap("escape") H.frame(10)
    H.check(scene() == "home", "back returns to returnTo")

    -- Attempts mode: next attempt until n, then continue calls onDone once.
    local done, calls = nil, 0
    Scenes.switch("drill", { drill = "tap", level = 1, source = "daily", tutorial = false, attempts = 2,
        onDone = function(results) done, calls = results, calls + 1 end })
    s = Scenes.current() H.frame(125 + 40 * 60 + 5)
    H.check(rowIds(s.resultList) == "drill.next_attempt,drill.replay_tutorial,drill.back", "attempt 1 of 2")
    H.frame(40) H.tap("return")
    H.check(s.phase == "countdown" and done == nil, "next attempt")
    H.frame(125 + 40 * 60 + 5)
    H.check(rowIds(s.resultList) == "drill.continue", "attempt 2 of 2: only continue")
    H.frame(40) H.tap("return")
    H.check(done and #done == 2 and done[2].source == "daily", "continue hands over both attempts")
    H.tap("return") H.tap("return")
    H.check(calls == 1, "continue hands over only once")
    -- Leaving a series between two attempts: back, or the last row (its text
    -- from the caller), returns to returnTo without onDone.
    for _, how in ipairs({ "escape", "row" }) do
        done, calls = nil, 0
        Scenes.switch("drill", { drill = "tap", level = 1, source = "daily", tutorial = false, attempts = 3,
            backLabel = "drill.back_session", returnTo = "home",
            onDone = function(results) done, calls = results, calls + 1 end })
        s = Scenes.current() H.frame(125 + 40 * 60 + 5)
        H.check(rowIds(s.resultList) == "drill.next_attempt,drill.replay_tutorial,drill.back_session",
            "attempt 1 of 3: the caller's back row (" .. how .. ")")
        H.tap("escape")
        H.check(scene() == "drill" and s.phase == "result", "the card ignores back for a moment (" .. how .. ")")
        H.frame(40)
        if how == "escape" then
            H.tap("escape")
        else
            H.tap("down") H.tap("down") H.tap("return")
        end
        H.frame(10)
        H.check(scene() == "home" and calls == 0 and done == nil, "left between attempts, onDone not called (" .. how .. ")")
    end
    -- On the last card back still does nothing: continue hands over.
    Scenes.switch("drill", { drill = "tap", level = 1, source = "daily", tutorial = false, attempts = 1,
        returnTo = "home", onDone = function(results) done, calls = results, calls + 1 end })
    s = Scenes.current() H.frame(125 + 40 * 60 + 5) H.frame(40)
    H.tap("escape")
    H.check(scene() == "drill" and s.phase == "result" and calls == 0, "last card: back does nothing")
    H.tap("return")
    H.check(calls == 1, "last card: continue hands over")

    -- Without attempts, onDone is never called.
    local called = false
    Scenes.switch("drill", { drill = "tap", level = 1, tutorial = false, onDone = function() called = true end })
    s = Scenes.current() H.frame(125 + 40 * 60 + 5)
    H.frame(40) H.tap("return")
    H.check(s.phase == "countdown" and not called, "free loop: retry, onDone untouched")

    -- The result card counts the score up: the score drawn at the card's
    -- large size reaches the final score 30 ticks after the card appears.
    local Gfx = require("src.gfx")
    local text, drawnScore = Gfx.text, nil
    Gfx.text = function(str, x, y, size, ...)
        if size == 56 then drawnScore = tonumber(str) end
        return text(str, x, y, size, ...)
    end
    Scenes.switch("drill", { drill = "tap", level = 1, source = "free", tutorial = false })
    s = Scenes.current() H.frame(125 + 40 * 60 - 10)
    s.runGame.drill.state.gates = 40
    local guard = 0
    while s.phase ~= "result" and guard < 30 do H.frame(1) guard = guard + 1 end
    H.check(s.phase == "result" and s.phaseTick == 0 and s.last.score > 50, "a scoring attempt reaches its card")
    H.frame(10)
    H.check(drawnScore and drawnScore < s.last.score and Drill.shownScore() == drawnScore, "10 ticks in, the score is counting up")
    H.frame(19)
    H.check(s.phaseTick == 29 and drawnScore < s.last.score, "29 ticks in, still counting")
    H.frame(1)
    H.check(s.phaseTick == 30 and drawnScore == s.last.score, "the final score is shown 30 ticks after the card appears")
    H.frame(20)
    H.check(drawnScore == s.last.score, "and it stays")
    Gfx.text = text

    -- Programming errors fail loudly.
    local ok, err = pcall(Scenes.switch, "drill", { drill = "nosuchdrill", level = 1 })
    H.check(not ok and tostring(err):find("unknown drill: nosuchdrill", 1, true), "unknown drill: clear error")

    -- A tutorial read is remembered by the progress store, across launches.
    H.boot()
    Scenes = require("src.scenes")
    Scenes.switch("drill", { drill = "tap", level = 1 })
    H.check(Scenes.current().phase == "countdown" and require("src.progress").hasSeen("tap"),
        "tutorial read in an earlier launch: straight to the countdown")
    M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil

    -- Seeds, with the attempts recorded by the progress store: a drill with
    -- randomSeed draws a new layout for every attempt, across visits and
    -- launches, and its demonstration never shows a layout about to be
    -- played; a fixed-seed drill keeps its seed per level.
    H.boot()
    local function visit(drill, attempts)
        Scenes = require("src.scenes")
        Scenes.switch("drill", { drill = drill, level = 1, source = "daily", tutorial = false, attempts = attempts,
            returnTo = "home", onDone = function() Scenes.switch("home") end })
        local d = Scenes.current()
        local out = { demo = {} }
        for k = 1, attempts do
            out[k], out.demo[k] = d.runGame.seed, d.demoGame.seed
            H.frame(125) d.runGame.tick = d.runGame.total - 1 H.frame(3)
            H.check(d.phase == "result", "seeds: " .. drill .. " attempt " .. k .. " finished")
            H.frame(40) H.tap("return")
        end
        H.check(scene() == "home", "seeds: " .. drill .. " visit over")
        return out
    end
    local used = {}     -- "drill|seed" -> true
    local function fresh(drill, seeds, label)
        for k = 1, #seeds do
            local key = drill .. "|" .. seeds[k]
            H.check(not used[key], label .. ": attempt " .. k .. " has a seed never used before (" .. seeds[k] .. ")")
            used[key] = true
            for _, demo in ipairs(seeds.demo) do
                H.check(demo ~= seeds[k], label .. ": the demonstration seed differs from attempt " .. k)
            end
        end
    end
    fresh("rain", visit("rain", 3), "rain, first visit (a daily block)")
    fresh("rain", visit("rain", 3), "rain, second visit")
    fresh("rain", visit("rain", 1), "rain, a single attempt")
    H.boot()
    H.check(require("src.progress").count("rain") == 7, "seeds: the attempts were recorded and reloaded")
    fresh("rain", visit("rain", 3), "rain, after a relaunch")
    for _, id in ipairs({ "lookahead", "bomb", "priority" }) do
        fresh(id, visit(id, 2), id)
    end
    for _, id in ipairs({ "tap", "lanes" }) do
        for _ = 1, 2 do
            local seeds = visit(id, 2)
            H.check(seeds[1] == 1001 and seeds[2] == 1001 and seeds.demo[1] == 1001 and seeds.demo[2] == 1001,
                id .. ": the fixed seed of level 1, demonstration included")
        end
    end
    -- The final review's sequence: a run of rain retried from the pause list
    -- records nothing; the attempts recorded after it, then the next visit,
    -- never replay a recorded layout (an abandoned one may come back).
    M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil
    H.boot()
    Scenes = require("src.scenes")
    local recorded = {}
    Scenes.switch("drill", { drill = "rain", level = 1, source = "daily", tutorial = false, attempts = 2,
        returnTo = "home", onDone = function() Scenes.switch("home") end })
    local d = Scenes.current()
    H.frame(125)
    H.check(d.phase == "run", "retried rain: the first run started")
    H.tap("escape") H.tap("down") H.tap("return")
    H.check(d.phase == "countdown" and require("src.progress").count("rain") == 0, "retried rain: nothing recorded")
    for k = 1, 2 do
        H.check(d.demoGame.seed ~= d.runGame.seed, "retried rain: demonstration seed differs from run " .. k)
        local seed = d.runGame.seed
        H.frame(125) d.runGame.tick = d.runGame.total - 1 H.frame(3)
        H.check(d.phase == "result", "retried rain: attempt " .. k .. " recorded")
        H.check(not recorded[seed], "retried rain: attempt " .. k .. " on a layout not recorded before (" .. seed .. ")")
        recorded[seed] = true
        H.frame(40) H.tap("return")
    end
    H.check(scene() == "home" and require("src.progress").count("rain") == 2, "retried rain: two attempts recorded")
    local again = visit("rain", 2)
    H.check(not recorded[again[1]] and not recorded[again[2]] and again[1] ~= again[2],
        "retried rain: the next visit replays no recorded layout (" .. again[1] .. ", " .. again[2] .. ")")
    M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil

    -- Library, keyboard alone with Fire and Focus unbound: home row 2, the
    -- recommended drill selected, level changed, started, tutorial left.
    H.boot()
    local Profiles, Input = require("src.profiles"), require("src.input")
    local p = Profiles.active()
    p.pad.fire, p.pad.focus, p.key.fire, p.key.focus = nil, nil, nil, nil
    Input.setBindings(p.pad, p.key)
    local Library = require("src.scenes.drills")
    H.tap("down") H.tap("return")
    H.check(scene() == "drills", "home row 2 opens the drill library")
    local item = Library.list.items[Library.list.index]
    H.check(item.drill == "tap" and Library.nextDrill() == "tap", "the recommended drill is selected")
    H.tap("right") H.tap("right") H.tap("right")
    H.check(Library.level("tap") == 3, "right raises the level, up to 3")
    H.tap("left")
    H.check(Library.level("tap") == 2, "left lowers it")
    H.tap("return")
    s = require("src.scenes").current()
    H.check(scene() == "drill" and s.phase == "tutorial" and s.level == 2, "Enter starts the drill at that level")
    H.tap("escape") H.frame(10)
    H.check(scene() == "drills" and Library.level("tap") == 2, "Esc on the card: back, level remembered")
    -- Header row: left / right change theme; a theme without drills is empty.
    H.tap("up")
    H.check(Library.list.index == 1, "theme header selected")
    H.tap("right")
    H.check(Library.theme() == "aimed" and #Library.list.items == 1 + #require("src.drills").byTheme("aimed"),
        "right on the header: next theme")
    H.tap("left") H.tap("left")
    H.check(Library.theme() == "attack", "themes wrap around")
    H.tap("right") H.tap("return")
    H.check(Library.theme() == "control" and Library.list.items[Library.list.index].drill == "tap",
        "confirm on the header goes to the first drill")
    H.tap("escape") H.frame(10)
    H.check(scene() == "home", "Esc leaves the library")

    -- Pad alone: A opens, B goes back, Start pauses the run.
    H.boot()
    local pad2 = H.pad("Pad", true)
    M.joysticks[1] = pad2
    love.joystickadded(pad2)
    local function button(b) love.gamepadpressed(pad2, b) H.frame(1) love.gamepadreleased(pad2, b) H.frame(1) end
    button("dpdown") button("a")
    H.check(scene() == "drills", "pad: library")
    button("a")
    s = require("src.scenes").current()
    H.check(scene() == "drill" and s.phase == "tutorial", "pad: tutorial")
    button("a") H.check(s.phase == "demo", "pad: demonstration")
    button("a") H.check(s.phase == "countdown", "pad: skipped")
    H.frame(125) button("start")
    H.check(s.phase == "paused", "pad: Start pauses")
    button("b") H.check(s.phase == "run", "pad: B resumes")
    button("start") button("dpup") button("a") H.frame(10)      -- last row of the pause list: quit
    H.check(scene() == "drills", "pad: quit back to the library")
    button("b") H.frame(10)
    H.check(scene() == "home", "pad: B leaves the library")
    love.joystickremoved(pad2)
    M.joysticks[1] = nil

    -- Drawing every phase in both layouts and in Japanese raises nothing.
    for _, size in ipairs({ { 900, 720 }, { 600, 1000 } }) do
        M.window.w, M.window.h = size[1], size[2]
        for _, lang in ipairs({ "en", "ja" }) do
            require("src.i18n").set(lang)
            Scenes = require("src.scenes")
            Scenes.switch("drills") H.frame(2)
            local where = " (" .. lang .. ", " .. size[1] .. "x" .. size[2] .. ")"
            Scenes.switch("drill", { drill = "tap", level = 2, tutorial = false }) s = Scenes.current()
            H.frame(130)
            H.tap("escape") H.frame(2) H.tap("escape")
            H.frame(40 * 60 + 10)
            H.check(s.phase == "result", "drawn through to the result" .. where)
            H.frame(40) H.tap("down") H.tap("down") H.tap("return")
            H.check(s.phase == "tutorial", "tutorial card drawn" .. where)
            H.tap("return") H.frame(30)
            H.check(s.phase == "demo", "demonstration drawn" .. where)
        end
    end
    M.window.w, M.window.h = 900, 720
    require("src.i18n").set("en")
end
