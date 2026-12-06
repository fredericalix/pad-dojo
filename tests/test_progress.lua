-- Progress store (attempt history, usual grades, belts, training time) and
-- the serialiser shared with the profiles' save file.
return function(H, M)
    -- The main file, its backup and the copy of a bad file.
    local function clear()
        M.files["progress.lua"], M.files["progress.bak.lua"], M.files["progress.bad.lua"] = nil, nil, nil
    end
    clear()
    H.boot()
    local P, G = require("src.progress"), require("src.grading")
    local now = M.TIME   -- fixed clock
    P.clock = function() return now end
    P.load()
    H.check(#P.data.attempts == 0 and P.usual("tap", 1) == nil, "fresh progress")
    local function rec(drill, level, score, profile)
        require("src.profiles").data.active = profile or 1
        P.record({ drill = drill, level = level, score = score, metrics = {}, hits = 0, source = "free", ticks = 2400 })
    end
    rec("tap", 1, 100) rec("tap", 1, 100)
    H.check(P.usual("tap", 1) == nil and P.best("tap", 1) == 100, "two attempts: best only")
    H.check(P.belt("control") == 1, "no belt points before three attempts")
    rec("tap", 1, 50)
    H.check(P.usual("tap", 1) == 100, "median of three")
    H.check(H.near(P.themeRatio("control"), 4 / 36), "S on one of nine drill levels")
    H.check(P.belt("control") == 2, "yellow belt")
    rec("tap", 1, 0) rec("tap", 1, 0) rec("tap", 1, 0)
    H.check(P.usual("tap", 1) == 0 and P.belt("control") == 1, "belts can go down")
    rec("tap", 1, 90, 2) rec("tap", 1, 90, 2) rec("tap", 1, 90, 2)
    H.check(P.usual("tap", 1, 2) == 90 and P.usual("tap", 1, 1) == 0, "filter by layout")
    H.check(P.data.days[P.today()] == 9 * 40, "training time per day in seconds")
    -- Round trip.
    H.boot() P = require("src.progress") P.clock = function() return now end P.load()
    H.check(#P.data.attempts == 9 and P.usual("tap", 1, 2) == 90, "saved and reloaded")
    -- Streak and week (review focus 4).
    H.check(P.streak() == 1, "one day")
    now = now + 86400 H.check(P.streak() == 1, "yesterday still counts")
    now = now + 86400 H.check(P.streak() == 0, "broken after a missed day")
    now = now - 30 * 86400
    H.check(P.streak() == 0 and P.weekSeconds() == 0, "clock moved backwards: no crash, no negative")
    -- Cap.
    for _ = 1, P.MAX + 20 do P.data.attempts[#P.data.attempts + 1] = { t = now, d = "tap", l = 1, s = 1, h = 0, p = 1, src = "free", m = {} } end
    rec("tap", 1, 1) H.check(#P.data.attempts == P.MAX, "history capped")
    -- Review focus 1: bad files.
    local save = M.files["save.lua"]
    M.files["progress.bak.lua"] = nil   -- no backup to restore from
    for _, bad in ipairs({ "not lua", "return 42", "error('boom')", "return { attempts = 3 }" }) do
        M.files["progress.lua"] = bad H.boot()
        P = require("src.progress")
        H.check(#P.data.attempts == 0 and not P.readOnly, "bad file tolerated: " .. bad)
    end
    M.files["progress.lua"] = "return { version = 99, attempts = {} }" H.boot()
    P = require("src.progress") P.clock = function() return now end
    rec("tap", 1, 10)
    H.check(P.readOnly and M.files["progress.lua"] == "return { version = 99, attempts = {} }", "newer file never overwritten")
    H.check(M.files["save.lua"] == save, "save.lua untouched")
    clear()
    -- Serial keys.
    local S = require("src.serial")
    H.check(S.encode({ ["2026-12-05"] = 1 }):find('["2026-12-05"]', 1, true) ~= nil, "date keys quoted")

    ------------------------------------------------------------------------
    -- Beyond the brief's walk.
    ------------------------------------------------------------------------
    local T = require("src.i18n").t
    local function notice() return (require("src.scenes").notice()) end

    -- A bad file is kept aside before the first save overwrites it.
    M.files["progress.lua"] = "return { attempts = 3 }" H.boot()
    P = require("src.progress")
    H.check(M.files["progress.bad.lua"] == nil, "nothing copied while nothing is saved")
    rec("tap", 1, 10)
    H.check(M.files["progress.bad.lua"] == "return { attempts = 3 }", "bad file copied to progress.bad.lua")
    H.check(#P.data.attempts == 1 and M.files["progress.lua"]:find('"tap"', 1, true), "then the new history saved")
    rec("tap", 1, 20)
    H.check(M.files["progress.bad.lua"] == "return { attempts = 3 }", "the copy is made once")
    M.files["progress.bad.lua"] = nil

    -- The newer-version notice comes once.
    M.files["progress.lua"] = "return { version = 2, attempts = {} }" H.boot()
    P = require("src.progress")
    rec("tap", 1, 10)
    H.check(notice() == T("progress.readonly") and #P.data.attempts == 1, "read-only: told, kept in memory")
    H.frame(200) rec("tap", 1, 10) P.addTime(30) P.sawTutorial("reach")
    H.check(notice() == nil and P.hasSeen("reach"), "read-only: told once")
    H.check(M.files["progress.lua"] == "return { version = 2, attempts = {} }", "read-only: still never written")
    clear()

    -- A failed write never crashes and is told once; the data stays.
    H.boot()
    P = require("src.progress")
    local write = love.filesystem.write
    love.filesystem.write = function() return false, "disk full" end
    rec("tap", 1, 70)
    H.check(#P.data.attempts == 1 and notice() == T("progress.write_failed"), "write fails: told, kept")
    H.frame(200)
    love.filesystem.write = function() error("device lost") end
    rec("tap", 1, 70)
    H.check(#P.data.attempts == 2 and notice() == nil, "write raises: no crash, told once")
    love.filesystem.write = write
    rec("tap", 1, 70)
    H.check(M.files["progress.lua"] ~= nil and P.usual("tap", 1) == 70, "next write saves everything")

    -- Unknown fields of a valid file are kept; missing tables are created;
    -- malformed attempts are skipped, not deleted.
    clear()
    M.files["progress.lua"] = [[return { version = 1, future = { x = 1 }, attempts = {
        { t = 1, d = "tap", l = 1, s = 80, p = 1 }, { d = "tap" }, 7, { t = 2, d = "tap", l = 1, s = "x", p = 1 },
        { t = 3, d = "tap", l = 1, s = 90, p = 1 }, { t = 4, d = "tap", l = 1, s = 85, p = 1 } } }]]
    H.boot()
    P = require("src.progress")
    H.check(P.data.future.x == 1 and type(P.data.days) == "table" and type(P.data.tutorials) == "table"
        and type(P.data.badges) == "table" and P.data.dailyCount == 0, "unknown kept, missing created")
    H.check(#P.data.attempts == 6 and P.usual("tap", 1) == 85 and P.best("tap", 1) == 90, "malformed attempts skipped")
    rec("tap", 1, 10)
    H.boot()
    P = require("src.progress")
    H.check(#P.data.attempts == 7 and P.data.future.x == 1, "and still there after a save")
    H.check(P.count("tap") == 6 and P.lastTime("reach") == nil, "count and last time")
    clear()

    -- Exam records never count toward belts; daily attempts do count.
    H.boot()
    P = require("src.progress")
    P.clock = function() return now end
    for _ = 1, 3 do
        P.record({ drill = "exam.session", level = 1, score = 100, metrics = {}, hits = 0, source = "exam", ticks = 0 })
        P.record({ drill = "reach", level = 2, score = 85, metrics = { held = 3.5 }, hits = 1, source = "daily", ticks = 60 })
    end
    H.check(H.near(P.themeRatio("control"), 3 / 36) and H.near(P.themeRatio(nil), 3 / (12 * #require("src.drills").ORDER)),
        "exam records ignored, daily attempts counted")
    H.check(P.count("exam.session") == 3 and P.lastTime("reach") == now, "exam attempts still counted by id")
    H.check(P.data.attempts[2].m.held == 3.5 and P.data.attempts[2].src == "daily" and P.data.attempts[2].h == 1,
        "stored fields")
    H.check(P.data.days[P.today()] == 3, "drill time added from ticks")
    -- Week and streak over several days, around today.
    local day = 86400
    P.data.days = {}
    for i = 0, 9 do P.data.days[P.dayOf(now - i * day)] = 60 end
    P.data.days[P.dayOf(now - 4 * day)] = nil
    P.data.days[P.dayOf(now + day)] = 1000     -- in the future of the clock: ignored
    H.check(P.streak() == 4 and P.weekSeconds() == 6 * 60, "streak stops at the gap, week is seven days")
    P.addTime(-5) P.addTime(0 / 0)
    H.check(P.data.days[P.today()] == 60, "no negative or invalid time")
    H.check(P.todaySeconds() == 60, "training time of today")
    P.data.days[P.today()] = "bogus"
    H.check(P.todaySeconds() == 0, "training time of today: a bad value counts as none")
    P.data.days[P.today()] = 60
    -- Daylight-saving days: 400 consecutive calendar days, built at local
    -- noon as the product walks them (a step of 24 h from any other hour
    -- can skip or repeat a day), all form one streak.
    local today = os.date("*t", now)
    local seen, n = {}, 0
    for i = 0, 399 do
        local d = P.dayOf(os.time({ year = today.year, month = today.month, day = today.day - i, hour = 12 }))
        if not seen[d] then seen[d], n = true, n + 1 end
    end
    P.data.days = {}
    for d in pairs(seen) do P.data.days[d] = 1 end
    H.check(n == 400 and P.streak() == 400, "streak walks every calendar day")
    clear()

    -- An attempt recorded just after local midnight belongs to the new day.
    H.boot()
    P = require("src.progress")
    local eve = os.time({ year = today.year, month = today.month, day = today.day, hour = 23, min = 59, sec = 50 })
    local after = os.time({ year = today.year, month = today.month, day = today.day + 1, hour = 0, min = 0, sec = 10 })
    local clock = eve
    P.clock = function() return clock end
    P.record({ drill = "tap", level = 1, score = 50, metrics = {}, hits = 0, source = "free", ticks = 600 })
    local before = P.today()
    clock = after
    P.record({ drill = "tap", level = 1, score = 60, metrics = {}, hits = 0, source = "free", ticks = 1200 })
    H.check(P.today() ~= before and P.today() == P.dayOf(after), "just after midnight: a new day")
    H.check(P.data.days[before] == 10 and P.data.days[P.today()] == 20 and P.todaySeconds() == 20,
        "just after midnight: the attempt's time goes to the new day")
    H.check(P.data.attempts[2].t == after and P.dayOf(P.data.attempts[2].t) == P.today(),
        "just after midnight: the attempt is dated the new day")
    H.check(P.streak() == 2 and P.weekSeconds() == 30, "just after midnight: two days in a row")
    clear()

    -- Serial: round trip of nested data, numbers of every kind.
    local value = { a = { 1, 2.5, -3, 1e300, "x\n\"y\"" }, [10] = true, b = false, ["k-1"] = { [2] = "z" },
        inf = math.huge, ninf = -math.huge }
    M.files["s.lua"] = "return " .. S.encode(value)
    local back = S.read("s.lua")
    H.check(back.a[2] == 2.5 and back.a[4] == 1e300 and back.a[5] == "x\n\"y\"" and back[10] == true
        and back.b == false and back["k-1"][2] == "z" and back.inf == math.huge and back.ninf == -math.huge,
        "serial round trip")
    M.files["s.lua"] = "return " .. S.encode({ { 1, { 2 } }, x = 1 }, 1)
    back = S.read("s.lua")
    H.check(select(2, M.files["s.lua"]:gsub("\n", "")) == 3 and back[1][2][1] == 2, "tables deeper than the limit on one line")
    M.files["s.lua"] = "return print, os"
    H.check(S.read("s.lua") == nil, "empty environment")
    M.files["s.lua"] = "x = 1 return x"
    H.check(S.read("s.lua") == 1 and x == nil, "globals stay in the file's environment")
    M.files["s.lua"] = nil
    H.check(S.read("s.lua") == nil, "missing file")

    -- Recording from the drill scene; the result card compares with the
    -- usual score and the best from before the attempt (active layout).
    H.boot()
    P = require("src.progress")
    local Scenes, Library, Ui = require("src.scenes"), require("src.scenes.drills"), require("src.ui")
    require("src.profiles").data.active = 1
    for _, score in ipairs({ 70, 75, 78 }) do
        P.record({ drill = "tap", level = 1, score = score, metrics = {}, hits = 0, source = "free", ticks = 0 })
    end
    P.record({ drill = "tap", level = 1, score = 100, metrics = {}, hits = 0, source = "free", ticks = 0 })
    P.data.attempts[4].p = 2    -- another layout's best does not count
    local function play(gates)
        Scenes.switch("drill", { drill = "tap", level = 1, source = "free", tutorial = false })
        local s = Scenes.current()
        H.frame(125 + 40 * 60 - 10)
        s.runGame.drill.state.gates = gates
        H.frame(20)
        H.check(s.phase == "result", "attempt finished")
        return s
    end
    local s = play(40)
    H.check(s.last.usual == 75 and s.last.newBest and s.last.score > 78, "card: usual and best from before")
    H.check(P.count("tap") == 5 and P.data.attempts[5].s == s.last.score and P.data.attempts[5].src == "free"
        and P.data.attempts[5].p == 1, "the attempt is recorded through Drill.onAttempt")
    H.check(T("result.vs_usual", string.format("%+d", s.last.score - 75), 75) == "+" .. (s.last.score - 75) .. " vs your usual 75",
        "vs-usual text")
    H.frame(30)
    s = play(0)
    H.check(s.last.usual == 75 and not s.last.newBest, "an idle attempt: below the usual score, no best")
    H.frame(30)
    -- Library cells: usual grade, else best grade dimmed, else neutral.
    P.record({ drill = "tap", level = 2, score = 85, metrics = {}, hits = 0, source = "free", ticks = 0 })
    P.record({ drill = "tap", level = 2, score = 30, metrics = {}, hits = 0, source = "free", ticks = 0 })
    local cells, grade = {}, Ui.grade
    Ui.grade = function(g, x, y, size, alpha) cells[#cells + 1] = { g, alpha or 1 } return grade(g, x, y, size, alpha) end
    Scenes.switch("drills") H.frame(1)
    Ui.grade = grade
    H.check(Library.theme() == "control" and #cells >= 3, "library drawn")
    H.check(cells[1][1] == G.grade(P.usual("tap", 1, 1)) and cells[1][2] == 1, "L1: usual grade")
    H.check(cells[2][1] == "A" and cells[2][2] == 0.4, "L2: best grade, dimmed")
    H.check(cells[3][1] == nil and cells[3][2] == 1, "L3: neutral cell")
    H.check(Library.nextDrill() == "reach", "next drill: the first never attempted")
    clear()

    -- Free play: a finished session adds its length; one cut short adds nothing.
    H.freeplay()
    P = require("src.progress")
    local A = H.app()
    H.tap("return") H.frame(300)
    H.check(A.game.phase == "run", "session running")
    H.tap("r")
    H.check(P.data.days[P.today()] == nil, "a session cut short adds no time")
    while A.game.phase == "run" do H.frame(20) end
    H.check(P.data.days[P.today()] == A.game.duration and A.game.duration > 0, "a finished session adds its length")
    clear()

    -- Backup against interrupted writes: before each save, the valid file on
    -- disk goes to progress.bak.lua; a missing or bad main file falls back
    -- on it. save.lua is never touched.
    clear()
    local function attempts(name)
        local v = S.read(name)
        return type(v) == "table" and type(v.attempts) == "table" and #v.attempts or nil
    end
    H.boot()
    require("src.profiles").save()
    local saveBefore = M.files["save.lua"]
    H.check(saveBefore ~= nil, "save.lua present")
    P = require("src.progress")
    rec("tap", 1, 50)
    H.check(M.files["progress.bak.lua"] == nil, "first save: nothing to back up")
    local first = M.files["progress.lua"]
    rec("tap", 1, 60)
    H.check(M.files["progress.bak.lua"] == first and attempts("progress.bak.lua") == 1,
        "second save: the backup holds the file with one attempt, byte for byte")
    for i = 3, 9 do rec("tap", 1, 60 + i) end
    H.check(attempts("progress.lua") == 9 and attempts("progress.bak.lua") == 8, "nine saved, eight in the backup")
    -- A write cut in the middle.
    local full = M.files["progress.lua"]
    local cut = full:sub(1, math.floor(#full / 2))
    M.files["progress.lua"] = cut
    H.boot()
    P = require("src.progress")
    H.check(#P.data.attempts == 8 and not P.readOnly and notice() == T("progress.restored"), "truncated file: eight attempts from the backup, told")
    H.check(M.files["progress.lua"] == cut, "nothing written by loading")
    rec("tap", 1, 99)
    H.check(M.files["progress.bad.lua"] == cut, "the truncated file is kept as progress.bad.lua")
    H.check(attempts("progress.bak.lua") == 8, "a bad file never replaces the backup")
    H.check(attempts("progress.lua") == 9, "the next save leaves a valid main file")
    H.boot()
    P = require("src.progress")
    H.check(#P.data.attempts == 9 and P.data.attempts[9].s == 99 and notice() == nil, "and it loads without the backup")
    -- Main file missing: the backup.
    M.files["progress.lua"] = nil
    H.boot()
    P = require("src.progress")
    H.check(#P.data.attempts == 8 and notice() == T("progress.restored"), "missing file: the backup")
    rec("tap", 1, 98)
    H.check(attempts("progress.lua") == 9 and attempts("progress.bak.lua") == 8, "saved again from the backup's state")
    -- A truncated backup next to a valid main file is ignored, then replaced.
    local bak = M.files["progress.bak.lua"]
    M.files["progress.bak.lua"] = bak:sub(1, math.floor(#bak / 2))
    H.boot()
    P = require("src.progress")
    H.check(#P.data.attempts == 9 and notice() == nil, "bad backup ignored")
    rec("tap", 1, 97)
    H.check(attempts("progress.bak.lua") == 9 and attempts("progress.lua") == 10, "the backup is valid again after a save")
    -- Both bad: fresh data, no crash; the bad main file is kept aside.
    M.files["progress.lua"], M.files["progress.bad.lua"] = "return {", nil
    M.files["progress.bak.lua"] = "return 42"
    H.boot()
    P = require("src.progress")
    H.check(#P.data.attempts == 0 and not P.readOnly and notice() == T("progress.lost"), "both bad: fresh data, told")
    rec("tap", 1, 10)
    H.check(M.files["progress.bad.lua"] == "return {" and M.files["progress.bak.lua"] == "return 42"
        and attempts("progress.lua") == 1, "both bad: main copied aside, backup left alone")
    -- Newer main file: read-only, the backup is neither used nor touched.
    rec("tap", 1, 20)
    local valid = M.files["progress.bak.lua"]
    H.check(attempts("progress.bak.lua") == 1, "valid backup")
    M.files["progress.lua"] = "return { version = 3, attempts = {} }"
    H.boot()
    P = require("src.progress")
    rec("tap", 1, 30)
    H.check(P.readOnly and #P.data.attempts == 1 and M.files["progress.bak.lua"] == valid
        and M.files["progress.lua"] == "return { version = 3, attempts = {} }", "newer file: backup unused and untouched")
    -- A failed backup write leaves the main file as it was.
    clear()
    H.boot()
    P = require("src.progress")
    rec("tap", 1, 40)
    local before = M.files["progress.lua"]
    local write = love.filesystem.write
    love.filesystem.write = function(name, text)
        if name == "progress.bak.lua" then return false, "disk full" end
        return write(name, text)
    end
    rec("tap", 1, 41)
    love.filesystem.write = write
    H.check(M.files["progress.lua"] == before and #P.data.attempts == 2 and notice() == T("progress.write_failed"),
        "backup write fails: main file not replaced, told")
    -- A newer backup used because the main file is bad or missing: read-only,
    -- never overwritten.
    for _, main in ipairs({ "return {", false }) do
        clear()
        M.files["progress.lua"] = main or nil
        M.files["progress.bak.lua"] = "return { version = 4, attempts = {} }"
        H.boot()
        P = require("src.progress")
        rec("tap", 1, 10) rec("tap", 1, 20)
        H.check(P.readOnly and M.files["progress.bak.lua"] == "return { version = 4, attempts = {} }"
            and M.files["progress.lua"] == (main or nil) and M.files["progress.bad.lua"] == nil,
            "newer backup, main " .. (main and "bad" or "missing") .. ": read-only, nothing written")
    end
    -- A bad main file whose bytes cannot be read: never overwritten.
    clear()
    M.files["progress.lua"] = "return {"
    local read = love.filesystem.read
    love.filesystem.read = function(name)
        if name == "progress.lua" then return nil, "Could not read file" end
        return read(name)
    end
    H.boot()
    P = require("src.progress")
    rec("tap", 1, 10)
    love.filesystem.read = read
    H.check(P.readOnly and M.files["progress.lua"] == "return {" and M.files["progress.bad.lua"] == nil
        and #P.data.attempts == 1 and notice() == T("progress.unreadable"), "unreadable bad file: read-only, told")
    -- The backup of a file this launch wrote comes from memory (no second
    -- parse), unless the file on disk changed size meanwhile.
    clear()
    H.boot()
    P = require("src.progress")
    rec("tap", 1, 10)
    local written, reads = M.files["progress.lua"], 0
    love.filesystem.read = function(name) reads = reads + 1 return read(name) end
    rec("tap", 1, 20)
    love.filesystem.read = read
    H.check(reads == 0 and M.files["progress.bak.lua"] == written, "backup from the text written last, file not read again")
    local outside = written:gsub('%["s"%] = 20', '["s"] = 2000')
    M.files["progress.lua"] = outside
    rec("tap", 1, 30)
    H.check(M.files["progress.bak.lua"] == outside, "file changed on disk: backed up from disk")
    -- Data-safety notices survive the gamepad notice sent after love.load.
    local function survives(label, key)
        local pad = H.pad("Pad", true)
        love.joystickadded(pad)
        H.check(notice() == T(key), label .. ": still shown after a pad notice")
        H.frame(150)
        H.check(notice() == T("notice.pad_on", "Pad"), label .. ": the pad notice comes after")
        love.joystickremoved(pad) H.frame(150)
    end
    clear()
    M.files["progress.lua"] = "return {"
    M.files["progress.bak.lua"] = "return { version = 1, attempts = {} }"
    H.boot()
    survives("restored", "progress.restored")
    clear()
    M.files["progress.lua"] = "return { version = 2, attempts = {} }"
    H.boot()
    P = require("src.progress")
    rec("tap", 1, 10)
    survives("read-only", "progress.readonly")
    clear()
    H.boot()
    P = require("src.progress")
    love.filesystem.write = function() return false end
    rec("tap", 1, 10)
    love.filesystem.write = write
    survives("write failed", "progress.write_failed")
    clear()
    H.check(M.files["save.lua"] == saveBefore, "save.lua untouched by the backup cases")
    clear()

    -- Data-safety states in plain sight. Told at load: a newer file, an
    -- unreadable one, and a bad file without a usable backup (its bytes go
    -- to progress.bad.lua), in the player's language. While the store is
    -- read-only or its last write failed, the panel says so on every scene,
    -- until a write succeeds.
    local function frameText()
        local G = require("src.gfx")
        local seen, draw = {}, G.text
        G.text = function(str, ...) seen[#seen + 1] = tostring(str) return draw(str, ...) end
        H.frame(1)
        G.text = draw
        return table.concat(seen, " ")
    end
    -- True when the panel of the frame drawn now shows the warning `key`
    -- (wrapped on several lines: every word of it is drawn).
    local function warns(key)
        local text = frameText()
        for word in T(key):gmatch("%S+") do
            if not text:find(word, 1, true) then return false end
        end
        return true
    end
    local SCENES = { "home", "drills", "progress", "daily", "settings", "freeplay" }
    local function everywhere(key, label)
        local Sc = require("src.scenes")
        for _, name in ipairs(SCENES) do
            Sc.switch(name) H.frame(1)
            H.check(warns(key), label .. ": the panel warns on " .. name)
        end
        Sc.switch("drill", { drill = "tap", level = 1, tutorial = false }) H.frame(1)
        H.check(warns(key), label .. ": the panel warns on drill")
        Sc.switch("home") H.frame(1)
    end
    for _, size in ipairs({ { 900, 720 }, { 600, 1000 } }) do
        M.window.w, M.window.h = size[1], size[2]
        local where = " (" .. size[1] .. "x" .. size[2] .. ")"
        -- Newer file: told at load, before anything is saved.
        clear()
        M.files["progress.lua"] = "return { version = 2, attempts = {} }"
        H.boot()
        H.check(notice() == T("progress.readonly"), "newer file: told at load" .. where)
        everywhere("panel.progress_readonly", "newer file" .. where)
        -- Unreadable bad file: told at load.
        clear()
        M.files["progress.lua"] = "return {"
        local read = love.filesystem.read
        love.filesystem.read = function(name)
            if name == "progress.lua" then return nil, "Could not read file" end
            return read(name)
        end
        H.boot()
        love.filesystem.read = read
        H.check(notice() == T("progress.unreadable"), "unreadable file: told at load" .. where)
        everywhere("panel.progress_unreadable", "unreadable file" .. where)
        -- A failed write: the line stays until a write succeeds.
        clear()
        H.boot()
        P = require("src.progress")
        H.check(not warns("panel.progress_write_failed") and not warns("panel.progress_readonly"),
            "no warning while all is well" .. where)
        local write = love.filesystem.write
        love.filesystem.write = function() return false, "disk full" end
        rec("tap", 1, 10)
        everywhere("panel.progress_write_failed", "write failed" .. where)
        love.filesystem.write = write
        rec("tap", 1, 20)
        H.check(not warns("panel.progress_write_failed"), "write failed: the line goes once a write succeeds" .. where)
        -- With the save file's error as well, both are shown.
        require("src.profiles").error = "disk full"
        love.filesystem.write = function() return false, "disk full" end
        rec("tap", 1, 30)
        love.filesystem.write = write
        H.check(warns("panel.save_error") and warns("panel.progress_write_failed"), "both warnings at once" .. where)
        require("src.profiles").error = nil
    end
    M.window.w, M.window.h = 900, 720
    -- Main file bad, backup bad or missing: told at load, naming the copy.
    for _, bak in ipairs({ "return 42", false }) do
        clear()
        M.files["progress.lua"] = "return {"
        M.files["progress.bak.lua"] = bak or nil
        H.boot()
        P = require("src.progress")
        H.check(notice() == T("progress.lost") and T("progress.lost"):find("progress.bad.lua", 1, true)
            and #P.data.attempts == 0 and not P.readOnly,
            "bad file, backup " .. (bak and "bad" or "missing") .. ": fresh data, told at load")
        rec("tap", 1, 10)
        H.check(M.files["progress.bad.lua"] == "return {", "and its bytes are kept in progress.bad.lua")
    end
    -- In the player's language: the language is set before the progress
    -- store is loaded.
    clear()
    H.boot()
    local Profiles = require("src.profiles")
    Profiles.data.settings.lang = "fr"
    Profiles.save()
    for _, case in ipairs({ { "return { version = 2, attempts = {} }", "progress.readonly" }, { "return {", "progress.lost" } }) do
        clear()
        M.files["progress.lua"] = case[1]
        H.boot()
        local I18n = require("src.i18n")
        H.check(I18n.lang == "fr" and notice() == I18n.STRINGS.fr[case[2]] and notice() ~= I18n.STRINGS.en[case[2]],
            "told at load in French: " .. case[2])
    end
    Profiles = require("src.profiles")
    Profiles.data.settings.lang = "en"
    Profiles.save()
    require("src.i18n").set("en")
    M.files["save.lua"] = saveBefore
    clear()

    -- save.lua: same text as the serialiser it came from (legacy copy below).
    local function number(v)
        if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
        return string.format("%.17g", v)
    end
    local function legacy(v, indent)
        local t = type(v)
        if t == "table" then
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = k end
            table.sort(keys, function(a, b)
                if type(a) == type(b) then return a < b end
                return type(a) == "number"
            end)
            local out = { "{\n" }
            for _, k in ipairs(keys) do
                local ks = (type(k) == "number") and number(k) or string.format("%q", k)
                out[#out + 1] = indent .. "  [" .. ks .. "] = " .. legacy(v[k], indent .. "  ") .. ",\n"
            end
            out[#out + 1] = indent .. "}"
            return table.concat(out)
        elseif t == "string" then
            return string.format("%q", v)
        elseif t == "number" then
            return number(v)
        elseif t == "boolean" then
            return tostring(v)
        end
        return "nil"
    end
    -- The score queries are computed once per history generation: a record
    -- made after a query shows in the next one, as does a trimmed or a
    -- loaded history. Each call returns a fresh copy of the scores, so a
    -- caller that sorts or extends it cannot spoil the next queries.
    M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil
    H.boot()
    P = require("src.progress")
    local function rec(score, layout)
        require("src.profiles").data.active = layout or 1
        P.record({ drill = "reach", level = 2, score = score, metrics = {}, hits = 0, source = "free", ticks = 0 })
    end
    rec(50) rec(60)
    H.check(#P.scores("reach", 2) == 2 and P.usual("reach", 2) == nil and P.best("reach", 2) == 60, "two attempts")
    local mine = P.scores("reach", 2)
    H.check(mine ~= P.scores("reach", 2), "every call returns its own list")
    table.sort(mine, function(a, b) return a > b end)
    mine[#mine + 1] = 100
    mine[#mine + 1] = 100
    H.check(table.concat(P.scores("reach", 2), ",") == "50,60" and P.usual("reach", 2) == nil
        and P.best("reach", 2) == 60, "sorting or extending a returned list changes no later query")
    table.remove(P.scores("reach", 2), 1)
    H.check(#P.scores("reach", 2) == 2, "removing from a returned list changes no later query")
    rec(90)
    H.check(#P.scores("reach", 2) == 3 and P.usual("reach", 2) == 60 and P.best("reach", 2) == 90,
        "a record after a query shows in the next query")
    rec(95, 2)
    H.check(P.best("reach", 2, 1) == 90 and P.best("reach", 2, 2) == 95 and P.best("reach", 2) == 95
        and #P.scores("reach", 2, 2) == 1, "per-layout queries follow the new record too")
    local max = P.MAX
    P.MAX = 3
    rec(10)
    H.check(table.concat(P.scores("reach", 2), ",") == "90,95,10", "a trimmed history shows at once")
    P.MAX = max
    P.load()
    H.check(table.concat(P.scores("reach", 2), ",") == "90,95,10" and P.usual("reach", 2) == 90,
        "a loaded history is queried afresh")
    require("src.profiles").data.active = 1
    M.files["progress.lua"], M.files["progress.bak.lua"] = nil, nil

    M.files["save.lua"] = nil
    H.boot()
    local Profiles = require("src.profiles")
    Profiles.data.profiles[2].name = "ゲーム \"q\"\n"
    Profiles.submit({ mode = "session", level = 2, duration = 60, seed = 77, hits = 3, bombs = 1, graze = 12, kills = 40 })
    Profiles.save()
    H.check(M.files["save.lua"] == "-- Pad Dojo save file (generated automatically)\nreturn "
        .. legacy(Profiles.data, "") .. "\n", "save.lua byte-identical to the legacy serialiser")
    H.boot()
    H.check(require("src.profiles").data.profiles[2].name == "ゲーム \"q\"\n", "save.lua read back")
    M.files["save.lua"] = nil
end
