-- Daily session: the plan (blocks, levels, rotation), resuming, the change
-- of day, completion and its badges, the exam (recorded apart from the
-- belts and the free-play records), and the whole session driven from the
-- home screen with the keyboard and with the pad.
return function(H, M)
    local function clearProgress()
        M.files["progress.lua"], M.files["progress.bak.lua"], M.files["progress.bad.lua"] = nil, nil, nil
    end
    clearProgress()
    M.files["save.lua"] = nil
    H.boot()
    local P, D = require("src.progress"), require("src.daily")
    local now = M.TIME P.clock = function() return now end P.load()
    local plan = D.plan(P.today())
    H.check(#plan.blocks == 4 and plan.blocks[4].kind == "exam", "four blocks, exam last")
    H.check(plan.blocks[1].drill == ({ "tap", "reach", "focus" })[D.dayNumber(P.today()) % 3 + 1], "warm-up rotates")
    H.check(plan.blocks[1].level == 1 and plan.blocks[1].attempts == 3, "three attempts at level 1 for a beginner")
    local ids = { [plan.blocks[1].drill] = true, [plan.blocks[2].drill] = true, [plan.blocks[3].drill] = true }
    local n = 0 for _ in pairs(ids) do n = n + 1 end
    H.check(n == 3, "three different drills")

    local function rec(drill, level, score, times, hits)
        for _ = 1, times or 3 do
            P.record({ drill = drill, level = level, score = score, metrics = {}, hits = hits or 0, source = "free", ticks = 0 })
        end
    end
    -- Weak point: a drill with a usual score under 60 is picked before untried ones.
    rec("lanes", 1, 30)
    plan = D.plan(P.today())
    H.check(plan.blocks[2].drill == "lanes", "weak point: the drill under 60")
    -- Level promotion: three attempts at 85 on level 1 -> level 2.
    rec("tap", 1, 85)
    H.check(D.level("tap") == 2, "level promotion after a usual score of 85")
    H.check(D.level("reach") == 1, "an untried drill stays at level 1")
    -- Exam alternates.
    local day, nextDay = P.today(), P.dayOf(now + 86400)
    H.check(D.plan(day).blocks[4].mode ~= D.plan(nextDay).blocks[4].mode, "exam alternates patterns and waves")

    ------------------------------------------------------------------------
    -- Plan rules beyond the brief's walk.
    ------------------------------------------------------------------------
    H.check(D.dayNumber("1970-01-01") == 0 and D.dayNumber("1970-01-02") == 1 and D.dayNumber("2000-03-01") == 11017,
        "day numbers since 1970-01-01")
    H.check(D.dayNumber(P.dayOf(now + 86400)) == D.dayNumber(P.today()) + 1, "the next date is the next day number")
    local function same(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then return a == b end
        for k, v in pairs(a) do if not same(v, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    H.check(same(D.plan(day), D.plan(day)), "the plan is deterministic for a date and a history")
    local exam = D.plan(day).blocks[4]
    H.check(exam.seed == D.dayNumber(day) % 99999 + 1 and exam.level == require("src.profiles").data.settings.difficulty
        and exam.done == false and exam.mode == ((D.dayNumber(day) % 2 == 0) and "session" or "waves"),
        "exam: seed from the date, free-play difficulty, mode from the day")
    -- Weak point and review in the order of the rules.
    local function distinct(p, label)
        local a, b, c = p.blocks[1].drill, p.blocks[2].drill, p.blocks[3].drill
        H.check(a and b and c and a ~= b and b ~= c and a ~= c, label)
    end
    clearProgress() H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    for k = 0, 5 do
        local p = D.plan(P.dayOf(now + k * 86400))
        distinct(p, "empty history: three different drills, day +" .. k)
        H.check(p.blocks[2].drill == ((p.blocks[1].drill == "tap") and "reach" or "tap"),
            "empty history: the weak point is the first untried drill")
    end
    -- Every drill at 80 or more at every level.
    for _, id in ipairs(require("src.drills").ORDER) do
        for level = 1, 3 do
            for _ = 1, 3 do
                P.data.attempts[#P.data.attempts + 1] = { t = now - 1000 + #P.data.attempts, d = id, l = level, s = 90,
                    h = 0, p = 1, src = "free", m = {} }
            end
        end
    end
    for k = 0, 2 do
        local p = D.plan(P.dayOf(now + k * 86400))
        distinct(p, "every drill at 80+: three different drills, day +" .. k)
        H.check(p.blocks[1].level == 3 and p.blocks[2].level == 3, "every drill at 80+: level 3")
    end
    -- Review: the least recently practised drill at 60 or more.
    P.data.attempts = {}
    local t = now - 50000
    local function past(drill, score)
        for _ = 1, 3 do
            t = t + 1
            P.data.attempts[#P.data.attempts + 1] = { t = t, d = drill, l = 1, s = score, h = 0, p = 1, src = "free", m = {} }
        end
    end
    past("stream", 70) past("combo", 75) past("herd", 20)
    local p = D.plan(day)
    local untried
    for _, id in ipairs(require("src.drills").ORDER) do
        if not untried and id ~= p.blocks[1].drill and P.count(id) == 0 then untried = id end
    end
    H.check(p.blocks[2].drill == "herd" and p.blocks[3].drill == untried,
        "weak point under 60 first, then the first untried drill while there is one")
    -- Every drill tried: after the weak point, the oldest drill at 60+.
    for _, id in ipairs(require("src.drills").ORDER) do
        if P.count(id) == 0 then past(id, 65) end
    end
    p = D.plan(day)
    H.check(p.blocks[2].drill == "herd" and p.blocks[3].drill == "stream",
        "every drill tried: weak point under 60, then the oldest drill at 60+ for review")
    -- Weak drills (under 60 at their level) take turns: the least recently
    -- practised first, whatever their grade; on a tie, the lower usual score.
    P.data.attempts = {}
    past("lanes", 30) past("stream", 50) past("cutback", 35) past("rain", 45)
    p = D.plan(day)
    H.check(p.blocks[2].drill == "lanes", "weak point: the least recently practised weak drill")
    past("lanes", 30)
    p = D.plan(day)
    H.check(p.blocks[2].drill == "stream", "weak point: then the next one, a C drill included")
    past("stream", 50) past("cutback", 10)
    p = D.plan(day)
    H.check(p.blocks[2].drill == "rain" and P.usual("cutback", 1) < P.usual("rain", 1),
        "weak point: a lower score does not keep the block (least recent first)")
    P.data.attempts = {}
    for k = 1, 3 do
        P.data.attempts[#P.data.attempts + 1] = { t = now - 100 + k, d = "lanes", l = 1, s = 50, h = 0, p = 1, src = "free", m = {} }
        P.data.attempts[#P.data.attempts + 1] = { t = now - 100 + k, d = "herd", l = 1, s = 30, h = 0, p = 1, src = "free", m = {} }
    end
    p = D.plan(day)
    H.check(p.blocks[2].drill == "herd", "weak point: practised at the same time, the lower usual score first")

    ------------------------------------------------------------------------
    -- Resume (review focus 3), the change of day (review focus 4).
    ------------------------------------------------------------------------
    clearProgress() H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    local cur = D.current()
    H.check(P.data.daily == cur and cur.date == P.today() and cur.index == 1, "current: a plan for today, stored")
    H.check(D.current() == cur, "current: the same plan again")
    D.attemptDone(0, 50) D.attemptDone(1, 60)
    H.check(cur.blocks[1].done == 2 and cur.hits == 1, "two attempts advance the first block")
    H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    cur = D.current()
    H.check(cur.blocks[1].done == 2 and cur.hits == 1 and cur.blocks[1].scores[2] == 60, "resumed after a reboot")
    local start = cur.date
    now = now + 86400
    H.check(D.current().date == start, "after midnight the started plan is still the current one")
    D.attemptDone(0, 70)
    H.check(cur.index == 2 and cur.blocks[1].done == 3, "third attempt: next block")
    for _ = 1, 6 do D.attemptDone(0, 80) end
    H.check(cur.index == 4 and not D.finished(), "the exam is left")
    local function result(mode, hits, bombs)
        return { mode = mode, hits = hits or 0, bombs = bombs or 0, graze = 0, kills = 0, cleared = 3, waves = 3,
            escaped = 0, avg = 120, level = 2, duration = 60, seed = 1 }
    end
    D.examDone(result(cur.blocks[4].mode, 0, 0))
    H.check(D.finished() and cur.index == 5, "finished after the exam")
    H.check(D.current().date == P.today() and D.current().date ~= start and D.current().index == 1,
        "then a new plan for the new day")
    -- A plan of an earlier day never started is replaced.
    local fresh = D.current()
    now = now + 86400
    H.check(D.current() ~= fresh and D.current().date == P.today(), "an unstarted plan of an earlier day is replaced")
    -- A finished plan of today stays (no second session the same day).
    cur = D.current()
    for _ = 1, 9 do D.attemptDone(0, 90) end
    D.examDone(result(cur.blocks[4].mode))
    H.check(D.current() == cur and D.finished() and D.doneToday(), "today's finished plan is kept")
    H.check(D.attemptDone(0, 50) == nil and cur.hits == 0, "attempts after the end change nothing")

    ------------------------------------------------------------------------
    -- Completion: count, clean sheet, regular badges; exam recording.
    ------------------------------------------------------------------------
    clearProgress() M.files["save.lua"] = nil H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    local Profiles = require("src.profiles")
    Profiles.save()
    local saveBefore = M.files["save.lua"]
    cur = D.current()
    for _ = 1, 9 do D.attemptDone(0, 90) end
    local beltsBefore = { P.belt(nil) }
    for _, theme in ipairs(require("src.drills").THEMES) do beltsBefore[#beltsBefore + 1] = P.belt(theme) end
    local secondsBefore = P.todaySeconds()
    local recorded = D.examDone(result(cur.blocks[4].mode, 0, 0))
    H.check(P.data.dailyCount == 1 and P.data.badges.clean_sheet ~= nil, "a session without a hit: clean sheet")
    H.check(P.data.badges.regular_1 ~= nil, "the first session earns Regular 1 at once")
    local function hasBadge(list, id)
        for _, b in ipairs(list) do if b == id then return true end end
        return false
    end
    H.check(hasBadge(cur.badges, "clean_sheet") and hasBadge(cur.badges, "regular_1"), "the session's badges are kept for the summary")
    local last = P.data.attempts[#P.data.attempts]
    H.check(last.src == "exam" and last.d == "exam." .. cur.blocks[4].mode and last.s == 100 and last.l == cur.blocks[4].level,
        "the exam is recorded with the source exam")
    H.check(recorded and recorded.s == 100 and cur.blocks[4].score == 100, "exam score 100")
    H.check(P.todaySeconds() - secondsBefore == 60, "the exam adds 60 s of training, once")
    H.check(M.files["save.lua"] == saveBefore, "save.lua holds no new best record after the exam")
    H.check(#P.data.attempts == 1, "only the exam is in the history (the attempts were counted by hand)")
    -- Three more exams at 100: the exam now has a usual score of 100, yet
    -- no belt moves and First S is not earned (exams count for neither).
    local exam = cur.blocks[4]
    for _ = 1, 3 do
        P.record({ drill = "exam." .. exam.mode, level = exam.level, score = 100, metrics = {}, hits = 0,
            source = "exam", ticks = 0 })
    end
    H.check(P.usual("exam." .. exam.mode, exam.level) == 100, "four exams at 100: a usual score of 100")
    local beltsAfter = { P.belt(nil) }
    for _, theme in ipairs(require("src.drills").THEMES) do beltsAfter[#beltsAfter + 1] = P.belt(theme) end
    H.check(same(beltsBefore, beltsAfter), "exams scored 100 change no belt")
    H.check(P.data.badges.first_s == nil, "exams scored 100 never earn First S")
    -- Reloaded: the finished plan and its fields survive the file.
    H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    H.check(D.finished() and D.doneToday() and P.data.daily.blocks[4].score == 100 and P.data.daily.blocks[2].scores[3] == 90,
        "the finished plan survives a reload")
    -- One hit: no clean sheet.
    clearProgress() H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    cur = D.current()
    D.attemptDone(1, 40)
    for _ = 1, 8 do D.attemptDone(0, 90) end
    D.examDone(result(cur.blocks[4].mode, 0, 0))
    H.check(P.data.dailyCount == 1 and P.data.badges.clean_sheet == nil and cur.hits == 1, "one hit: no clean sheet")
    -- An exam hit counts too.
    now = now + 86400
    cur = D.current()
    for _ = 1, 9 do D.attemptDone(0, 90) end
    D.examDone(result(cur.blocks[4].mode, 2, 0))
    H.check(P.data.dailyCount == 2 and P.data.badges.clean_sheet == nil and cur.hits == 2, "hits of the exam count")
    -- Ten sessions: Regular 10.
    P.data.dailyCount = 9
    now = now + 86400
    cur = D.current()
    for _ = 1, 9 do D.attemptDone(0, 90) end
    D.examDone(result(cur.blocks[4].mode, 0, 0))
    H.check(P.data.dailyCount == 10 and P.data.badges.regular_10 ~= nil, "the tenth session earns Regular 10")
    -- Read-only store: everything works in memory.
    clearProgress() H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    P.readOnly = true
    cur = D.current()
    for _ = 1, 9 do D.attemptDone(0, 90) end
    D.examDone(result(cur.blocks[4].mode, 0, 0))
    H.check(D.finished() and P.data.dailyCount == 1 and M.files["progress.lua"] == nil, "read-only: kept in memory")
    -- A malformed stored plan is replaced.
    P.readOnly = false
    P.data.daily = { date = P.today(), index = 2, blocks = "nonsense" }
    cur = D.current()
    H.check(type(cur.blocks) == "table" and #cur.blocks == 4 and cur.index == 1, "a malformed plan is replaced")

    -- A hand-damaged plan, started today (so that a valid one would be
    -- resumed): each value the final review found crashing, and a few more
    -- out of range, gives a new plan; the Daily screen opens and draws.
    local Drills = require("src.drills")
    H.check(Drills.get("floor") == nil and Drills.get("init") == nil and Drills.get("nothing") == nil
        and Drills.get("tap") ~= nil, "Drills.get resolves only the drills of the order")
    local nan = 0 / 0
    local damages = {
        { "index 2.5", function(p) p.index = 2.5 end },
        { "index 0", function(p) p.index = 0 end },
        { "drill level 7", function(p) p.blocks[2].level = 7 end },
        { "drill level 1.5", function(p) p.blocks[1].level = 1.5 end },
        { "drill id floor", function(p) p.blocks[1].drill = "floor" end },
        { "drill id init", function(p) p.blocks[3].drill = "init" end },
        { "scores not numbers", function(p) p.blocks[1].scores = { "x", 3, 4 } end },
        { "score NaN", function(p) p.blocks[1].scores = { nan } end },
        { "done past the attempts", function(p) p.blocks[1].done = 4 end },
        { "done negative", function(p) p.blocks[2].done = -1 end },
        { "done 1.5", function(p) p.blocks[1].done = 1.5 end },
        { "no attempts", function(p) p.blocks[1].attempts = 0 end },
        { "exam level 9", function(p) p.blocks[4].level = 9 end },
        { "exam seed NaN", function(p) p.blocks[4].seed = nan end },
        { "exam seed 2.5", function(p) p.blocks[4].seed = 2.5 end },
        { "exam seed infinite", function(p) p.blocks[4].seed = math.huge end },
        { "exam mode", function(p) p.blocks[4].mode = "boss" end },
        { "exam done, score a text", function(p) p.blocks[4].done, p.blocks[4].score = true, "x" end },
        { "exam done a number", function(p) p.blocks[4].done = 1 end },
        { "hits NaN", function(p) p.hits = nan end },
        { "hits 1.5", function(p) p.hits = 1.5 end },
    }
    local function startedPlan()
        clearProgress() H.boot()
        Scenes, P, D = require("src.scenes"), require("src.progress"), require("src.daily")
        P.clock = function() return now end P.load()
        local p = D.plan(P.today())
        p.blocks[1].done, p.blocks[1].scores = 1, { 50 }
        return p
    end
    local intact = startedPlan()
    P.data.daily = intact
    Scenes.switch("daily") H.frame(2)
    H.check(Scenes.current().plan == intact and intact.blocks[1].done == 1, "an intact started plan is resumed")
    for _, damage in ipairs(damages) do
        local p = startedPlan()
        damage[2](p)
        P.data.daily = p
        Scenes.switch("daily") H.frame(2)
        local shown = Scenes.current().plan
        H.check(shown ~= p and P.data.daily == shown and shown.index == 1 and shown.blocks[1].done == 0
            and shown.date == P.today(), "damaged plan replaced: " .. damage[1])
        H.tap("return")
        H.check(select(2, Scenes.current()) == "drill", "damaged plan replaced, the first block starts: " .. damage[1])
    end

    -- A started plan is resumed the next day only (a session that crosses
    -- midnight): two days later it is replaced by today's plan.
    clearProgress() H.boot()
    P, D = require("src.progress"), require("src.daily")
    P.clock = function() return now end P.load()
    cur = D.current()
    D.attemptDone(0, 50)
    now = now + 86400
    H.check(D.current() == cur and cur.blocks[1].done == 1, "started yesterday: resumed")
    now = now + 86400
    local later = D.current()
    H.check(later ~= cur and later.date == P.today() and later.index == 1 and later.blocks[1].done == 0
        and P.data.daily == later, "started two days ago: replaced by today's plan")

    ------------------------------------------------------------------------
    -- Many days in a row, one whole session a day at local noon, driven
    -- through Daily.current / attemptDone / examDone: the picks keep
    -- rotating, every drill climbs the levels, a weak drill is worked on.
    ------------------------------------------------------------------------
    local ORDER = require("src.drills").ORDER
    -- Plays `days` sessions; scoreOf(drill, day, level) gives every attempt's
    -- score. Returns picks[day] = { { drill, level } x3, usual = { [id] = n } },
    -- `usual` holding, for each id of the list `watch`, its usual score at its
    -- level when the plan was made.
    local function simulate(days, scoreOf, watch, memory)
        clearProgress() H.boot()
        P, D = require("src.progress"), require("src.daily")
        local first = os.date("*t", now)
        local clock = 0
        P.clock = function() return clock end
        P.load()
        -- `memory`: the history stays in memory (no file written), for speed.
        P.readOnly = memory == true
        local picks = {}
        for day = 1, days do
            clock = os.time({ year = first.year, month = first.month, day = first.day + day - 1, hour = 12 })
            local plan = D.current()
            H.check(plan.date == P.today() and plan.index == 1, "simulation: a new plan every day")
            picks[day] = { usual = {} }
            for _, id in ipairs(watch or {}) do picks[day].usual[id] = P.usual(id, D.level(id)) end
            for b = 1, 3 do
                local block = plan.blocks[b]
                picks[day][b] = { drill = block.drill, level = block.level }
                for _ = 1, block.attempts do
                    clock = clock + 60
                    local score = scoreOf(block.drill, day, block.level)
                    P.record({ drill = block.drill, level = block.level, score = score, metrics = {}, hits = 0,
                        source = "daily", ticks = 0 })
                    D.attemptDone(0, score)
                end
            end
            D.examDone(result(plan.blocks[4].mode))
            H.check(D.finished(), "simulation: the session is finished")
        end
        return picks
    end
    -- True when every drill is picked at least once in days from..to.
    local function allPicked(picks, from, to)
        local seen = {}
        for day = from, to do
            for b = 1, 3 do seen[picks[day][b].drill] = true end
        end
        for _, id in ipairs(ORDER) do
            if not seen[id] then return false, id end
        end
        return true
    end
    -- Every drill picked in every window of `width` days from day `from`.
    local function rotates(picks, from, width, label)
        for start = from, #picks - width + 1 do
            local ok, missing = allPicked(picks, start, start + width - 1)
            H.check(ok, label .. ": every drill in days " .. start .. "-" .. (start + width - 1)
                .. " (missing " .. tostring(missing) .. ")")
        end
    end
    local function inPlan(day, id)
        for b = 1, 3 do
            if day[b].drill == id then return true end
        end
        return false
    end
    -- Drills played at level 3 in `picks`.
    local function atThree(picks)
        local out = {}
        for _, day in ipairs(picks) do
            for b = 1, 3 do
                if day[b].level == 3 then out[day[b].drill] = true end
            end
        end
        return out
    end
    -- (a) Always 85: rotation after the first two weeks, level 3 within 60 days.
    local picks = simulate(60, function() return 85 end)
    rotates(picks, 15, 14, "always 85")
    local three = atThree(picks)
    for _, id in ipairs(ORDER) do
        H.check(three[id], "always 85: " .. id .. " played at level 3 within 60 days")
    end
    -- (b) Always 70: every drill in every fortnight, from the first day.
    picks = simulate(60, function() return 70 end)
    rotates(picks, 1, 14, "always 70")
    -- (c) Stuck at 30 on stream, 85 elsewhere: every drill proposed within
    -- three weeks, the others climb to level 3, stream is in every plan
    -- made while its usual score is under 60.
    picks = simulate(60, function(id) return id == "stream" and 30 or 85 end, { "stream" })
    local ok, missing = allPicked(picks, 1, 21)
    H.check(ok, "stuck at 30 on one drill: every drill proposed within 21 days (missing " .. tostring(missing) .. ")")
    three = atThree(picks)
    for _, id in ipairs(ORDER) do
        if id ~= "stream" then
            H.check(three[id], "stuck at 30 on one drill: " .. id .. " played at level 3 within 60 days")
        end
    end
    local weakDays = 0
    for n, day in ipairs(picks) do
        if day.usual.stream and day.usual.stream < 60 then
            H.check(inPlan(day, "stream"), "stuck at 30 on one drill: stream in the plan on day " .. n)
            weakDays = weakDays + 1
        end
    end
    H.check(weakDays >= 50, "stuck at 30 on one drill: stream under 60 on most days (" .. weakDays .. ")")
    -- Stuck at 30 on two drills: they take turns as the weak point.
    picks = simulate(60, function(id) return (id == "stream" or id == "herd") and 30 or 85 end, { "stream", "herd" })
    ok, missing = allPicked(picks, 1, 21)
    H.check(ok, "stuck at 30 on two drills: every drill proposed within 21 days (missing " .. tostring(missing) .. ")")
    local both
    for n, day in ipairs(picks) do
        if not both and day.usual.stream and day.usual.herd then both = n end
    end
    H.check(both and both <= 21, "stuck at 30 on two drills: both have a usual score by day 21 (" .. tostring(both) .. ")")
    for start = both, #picks - 2 do
        for _, id in ipairs({ "stream", "herd" }) do
            local seen = false
            for n = start, start + 2 do
                if picks[n][2].drill == id then seen = true end
            end
            H.check(seen, "stuck at 30 on two drills: " .. id .. " weak point in days " .. start .. "-" .. (start + 2))
        end
    end
    -- A beginner at 45 everywhere: every drill proposed within three weeks,
    -- then none left aside for more than 14 days.
    picks = simulate(60, function() return 45 end)
    ok, missing = allPicked(picks, 1, 21)
    H.check(ok, "beginner at 45: every drill proposed within 21 days (missing " .. tostring(missing) .. ")")
    rotates(picks, 22, 14, "beginner at 45")

    -- Rotation as a property: players whose every drill has a fixed score
    -- (the final review's profile, all 45, all 20, and fuzzed profiles drawing
    -- each drill's score from 20, 45, 70 and 85), 90 days each: every drill
    -- proposed within 21 days, then never more than 21 days in a row without
    -- being proposed; three different drills every day.
    local profiles = {
        { name = "rain 30, lanes / bomb / combo 50, 85 elsewhere",
            scores = { rain = 30, lanes = 50, bomb = 50, combo = 50 }, default = 85 },
        { name = "all 45", scores = {}, default = 45 },
        { name = "all 20", scores = {}, default = 20 },
    }
    local state = 12345     -- Park-Miller generator: exact in doubles and integers
    local function draw(n)
        state = state * 16807 % 2147483647
        return state % n + 1
    end
    local LEVELS = { 20, 45, 70, 85 }
    for k = 1, 30 do
        local scores, names = {}, {}
        for _, id in ipairs(ORDER) do
            scores[id] = LEVELS[draw(4)]
            names[#names + 1] = id .. "=" .. scores[id]
        end
        profiles[#profiles + 1] = { name = "fuzz " .. k .. " (" .. table.concat(names, " ") .. ")", scores = scores }
    end
    local worst, worstName = 0, nil
    for _, prof in ipairs(profiles) do
        picks = simulate(90, function(id) return prof.scores[id] or prof.default end, nil, true)
        ok, missing = allPicked(picks, 1, 21)
        H.check(ok, prof.name .. ": every drill proposed within 21 days (missing " .. tostring(missing) .. ")")
        local absent = {}
        for _, id in ipairs(ORDER) do absent[id] = 0 end
        for n, day in ipairs(picks) do
            local a, b, c = day[1].drill, day[2].drill, day[3].drill
            H.check(a ~= b and b ~= c and a ~= c, prof.name .. ": three different drills on day " .. n)
            for _, id in ipairs(ORDER) do
                if inPlan(day, id) then absent[id] = 0 else absent[id] = absent[id] + 1 end
                if absent[id] > worst then worst, worstName = absent[id], prof.name .. ", " .. id end
            end
        end
    end
    print(string.format("daily picks: worst run without a drill over %d profiles x 90 days: %d days (%s)",
        #profiles, worst, tostring(worstName)))
    H.check(worst <= 21, "no drill goes more than 21 days without being proposed (worst " .. worst .. ")")

    ------------------------------------------------------------------------
    -- Drill scene: the per-call attempt hook.
    ------------------------------------------------------------------------
    clearProgress() H.boot()
    local Scenes = require("src.scenes")
    local seen = {}
    Scenes.switch("drill", { drill = "tap", level = 1, source = "daily", tutorial = false, attempts = 1,
        onAttempt = function(payload, rec2) seen[#seen + 1] = { payload, rec2 } end, onDone = function() end })
    local s = Scenes.current()
    H.frame(125) s.runGame.tick = s.runGame.total - 1 H.frame(3)
    H.check(#seen == 1 and seen[1][1].source == "daily" and seen[1][2] and seen[1][2].src == "daily"
        and type(seen[1][2].badges) == "table", "onAttempt gets the payload and the recorded attempt")

    ------------------------------------------------------------------------
    -- The whole session from the home screen, keyboard alone.
    ------------------------------------------------------------------------
    clearProgress() M.files["save.lua"] = nil H.boot()
    Scenes = require("src.scenes")
    P, D, Profiles = require("src.progress"), require("src.daily"), require("src.profiles")
    local I18n, Home = require("src.i18n"), require("src.scenes.home")
    local T = I18n.t
    local function scene() return select(2, Scenes.current()) end
    H.check(Home.list.items[1].id == "home.daily" and Home.list.items[1].value() == nil
        and Home.list.items[1].enabled(), "home: the daily row is enabled")
    H.tap("return")
    H.check(scene() == "daily", "home row 1 opens the daily session")
    local Daily = Scenes.current()
    cur = P.data.daily
    H.check(cur and cur.date == P.today() and Daily.page == "overview", "the overview of today's plan")
    H.tap("down") H.tap("up") H.tap("left")
    H.check(scene() == "daily", "arrows keep the overview")

    -- Plays the current drill scene to the result card of one attempt.
    local function playAttempt()
        local d = Scenes.current()
        for _ = 1, 3 do
            if d.phase == "tutorial" or d.phase == "demo" then H.tap("return") end
        end
        H.frame(125)
        H.check(d.phase == "run", "attempt running")
        d.runGame.tick = d.runGame.total - 1
        H.frame(3)
        H.check(d.phase == "result", "attempt finished")
        H.frame(40)
        return d
    end
    H.tap("return")
    s = Scenes.current()
    H.check(scene() == "drill" and s.args.source == "daily" and s.args.attempts == 3 and s.args.returnTo == "daily"
        and s.def.id == cur.blocks[1].drill and s.level == cur.blocks[1].level, "block 1: the drill, three attempts")
    H.check(s.phase == "tutorial", "a tutorial never seen comes first")
    playAttempt()
    H.check(cur.blocks[1].done == 1 and cur.blocks[1].scores[1] ~= nil, "each attempt advances the plan")
    H.tap("return")         -- next attempt
    playAttempt()
    H.check(s.resultList.items[3].id == "drill.back_session", "mid-block card: back to the session")
    H.tap("escape")         -- back from the result card of the second attempt
    H.check(scene() == "daily" and cur.blocks[1].done == 2 and cur.index == 1, "back from the card: the overview, two done")
    local G = require("src.gfx")
    local drawn, gtext = {}, G.text
    G.text = function(str, ...) drawn[#drawn + 1] = tostring(str) return gtext(str, ...) end
    H.frame(1)
    G.text = gtext
    H.check(table.concat(drawn, "\n"):find(T("daily.state.attempt", 3, 3), 1, true) ~= nil, "the overview shows attempt 3 of 3")
    H.tap("return")
    s = Scenes.current()
    H.check(scene() == "drill" and s.args.attempts == 1 and s.args.attemptsDone == 2, "confirm resumes with one attempt left")
    -- This time quit from the pause list.
    H.frame(125) H.tap("escape") H.tap("up") H.tap("return") H.frame(5)     -- pause, last row: quit
    H.check(scene() == "daily" and cur.blocks[1].done == 2 and cur.index == 1, "quitting: back to the overview, two done")
    H.tap("escape")
    H.check(scene() == "home" and P.data.daily == cur, "back to home: the plan is kept")
    H.tap("return")
    H.tap("return")
    s = Scenes.current()
    H.check(s.args.attempts == 1 and s.phase == "countdown", "resumed: one attempt left, the tutorial already seen")
    playAttempt()
    H.check(cur.index == 2, "the block ends with its third attempt")
    H.check(#s.resultList.items == 1 and s.resultList.items[1].id == "drill.continue", "continue on the last card")
    H.tap("return")
    H.check(scene() == "daily" and Scenes.current().page == "overview", "continue: back to the overview")
    for b = 2, 3 do
        H.tap("return")
        s = Scenes.current()
        H.check(s.def.id == cur.blocks[b].drill and s.args.attempts == 3, "block " .. b .. ": its drill")
        for k = 1, 3 do
            playAttempt()
            H.tap("return")
            if k < 3 then H.check(scene() == "drill", "next attempt") end
        end
        H.check(scene() == "daily" and cur.index == b + 1, "block " .. b .. " done")
    end

    -- The exam: settings changed meanwhile are not used, nothing leaks.
    local settings = Profiles.data.settings
    settings.duration, settings.seed = 120, 777
    settings.mode = (cur.blocks[4].mode == "waves") and "session" or "waves"
    Profiles.save()
    local before = M.files["save.lua"]
    local attemptsBefore = #P.data.attempts
    H.tap("return")
    local A = H.app()
    H.check(scene() == "freeplay" and A.exam and A.game.mode == cur.blocks[4].mode and A.game.duration == 60
        and A.game.seed == cur.blocks[4].seed and A.game.level == cur.blocks[4].level, "exam: its own mode, level, seed, 60 s")
    H.check(A.game.phase == "ready", "exam: a ready card first")
    H.tap("r") H.tap("tab") H.tap("backspace") H.tap("f7") H.tap("f1") H.tap("f5")
    H.check(A.game.phase == "ready" and A.state == "game" and settings.mode ~= A.game.mode, "exam: restart, table, mode and F keys do nothing")
    -- F12 would change the language and write save.lua: free play keeps it
    -- during an exam, on every card and in the pause menu.
    local I18n = require("src.i18n")
    local lang = I18n.lang
    H.tap("f12")
    H.check(I18n.lang == lang and settings.lang == lang and M.files["save.lua"] == before, "exam ready: F12 does nothing")
    H.tap("return")
    H.check(A.game.phase == "run", "exam: Enter starts")
    H.tap("r")
    H.check(A.game.phase == "run" and A.game.tick > 0, "exam: restart does nothing while running")
    H.tap("f12")
    H.check(I18n.lang == lang and M.files["save.lua"] == before, "exam running: F12 does nothing")
    H.tap("escape")
    local Menu = require("src.menu")
    H.check(A.state == "pause" and #Menu.items == 4 and Menu.items[4].id == "exam.abandon", "exam pause: resume, sound, abandon")
    H.tap("f12")
    H.check(I18n.lang == lang and A.state == "pause" and M.files["save.lua"] == before, "exam pause: F12 does nothing")
    H.frame(3)
    H.tap("up") H.tap("return") H.frame(5)      -- last row: abandon
    H.check(scene() == "daily" and cur.index == 4 and cur.blocks[4].done == false and #P.data.attempts == attemptsBefore,
        "abandoning records nothing, the exam is still to do")
    H.tap("return")
    A = H.app()
    H.tap("return")
    A.game.tick = A.game.total - 1
    local secondsBefore2 = P.todaySeconds()
    H.frame(3)
    H.check(A.game.phase == "done" and A.lastResult and A.lastResult.score ~= nil, "exam over: its result card")
    H.tap("f12")
    H.check(I18n.lang == lang and M.files["save.lua"] == before, "exam result: F12 does nothing")
    H.tap("return")
    H.check(scene() == "freeplay", "the exam card ignores input for a moment")
    H.frame(40)
    H.tap("return")
    H.check(scene() == "daily" and Scenes.current().page == "summary", "confirm: the summary")
    H.check(D.finished() and P.data.dailyCount == 1 and #P.data.attempts == attemptsBefore + 1, "the session is complete")
    H.check(P.todaySeconds() - secondsBefore2 == 60, "the exam counts 60 s once")
    H.check(M.files["save.lua"] == before, "save.lua is byte-identical after the exam")
    H.tap("return")
    H.check(scene() == "home" and Home.list.items[1].value() == T("home.daily_done"), "back home: the row says done")
    H.tap("return")
    H.check(scene() == "daily" and Scenes.current().page == "summary", "reopened: the summary again, no second session")
    H.tap("escape")
    H.check(scene() == "home" and P.data.dailyCount == 1, "back home again")

    -- Free play afterwards: settings, restart and records as before.
    H.tap("down") H.tap("down") H.tap("return")
    A = H.app()
    H.check(scene() == "freeplay" and not A.exam and #Menu.items > 2, "free play: the full pause menu again")
    H.check(A.game.duration == 120 and A.game.seed == 777 and A.game.mode == settings.mode, "free play: its own settings")
    H.tap("return")
    H.check(A.game.phase == "run", "free play: Enter starts")
    H.frame(10) H.tap("r")
    H.check(A.game.phase == "run" and A.game.tick < 10, "free play: restart works")
    A.game.tick = A.game.total - 1 H.frame(3)
    H.check(A.game.phase == "done" and Profiles.best(Profiles.data.active, settings.mode, settings.difficulty, 120) ~= nil
        and M.files["save.lua"] ~= before, "free play: the record is submitted and saved")
    H.tap("escape")
    H.check(A.state == "pause", "free play: pause")
    Menu.index = #Menu.items - 1 H.tap("return")
    H.check(scene() == "home", "free play: back to the dojo")

    ------------------------------------------------------------------------
    -- The pad alone: a block resumed and the overview left with B.
    ------------------------------------------------------------------------
    clearProgress() H.boot()
    Scenes, P = require("src.scenes"), require("src.progress")
    local pad = H.pad("Pad", true)
    M.joysticks[1] = pad
    love.joystickadded(pad)
    local function button(b) love.gamepadpressed(pad, b) H.frame(1) love.gamepadreleased(pad, b) H.frame(1) end
    button("a")
    H.check(scene() == "daily", "pad: A opens the daily session")
    button("a")
    H.check(scene() == "drill", "pad: A starts the block")
    button("a") button("a") H.frame(125)
    button("start") button("dpup") button("a") H.frame(5)       -- last row of the pause list: quit
    H.check(scene() == "daily", "pad: quit from the pause list back to the overview")
    button("b")
    H.check(scene() == "home", "pad: B goes home")
    love.joystickremoved(pad)
    M.joysticks[1] = nil

    ------------------------------------------------------------------------
    -- Overview left open past midnight on a plan never started: confirm
    -- shows the new day's plan instead of starting a block of another plan.
    ------------------------------------------------------------------------
    clearProgress() H.boot()
    Scenes, P, D = require("src.scenes"), require("src.progress"), require("src.daily")
    P.clock = function() return now end
    H.tap("return")
    local shown = Scenes.current().plan
    H.check(scene() == "daily" and shown.date == P.today() and shown.index == 1, "overview: today's plan")
    now = now + 86400
    H.tap("return")
    local refreshed = Scenes.current().plan
    H.check(scene() == "daily" and refreshed ~= shown and refreshed.date == P.today() and refreshed.date ~= shown.date
        and refreshed.blocks[1].done == 0 and Scenes.current().page == "overview",
        "after midnight: the overview shows the new plan, nothing started")
    H.tap("return")
    H.check(scene() == "drill" and require("src.scenes.drill").args.drill == refreshed.blocks[1].drill,
        "confirm again: the new plan's first block starts")

    ------------------------------------------------------------------------
    -- Drawing: overview, exam (ready, running, pause, result), summary,
    -- both layouts, English, French and Japanese.
    ------------------------------------------------------------------------
    for _, size in ipairs({ { 900, 720 }, { 600, 1000 } }) do
        M.window.w, M.window.h = size[1], size[2]
        for _, lang in ipairs({ "en", "fr", "ja" }) do
            clearProgress() H.boot()
            Scenes, P, D = require("src.scenes"), require("src.progress"), require("src.daily")
            require("src.i18n").set(lang)
            local where = " (" .. lang .. ", " .. size[1] .. "x" .. size[2] .. ")"
            Scenes.switch("daily") H.frame(2)
            cur = P.data.daily
            D.attemptDone(0, 72) H.frame(2)
            for _ = 1, 8 do D.attemptDone(0, 96) end
            Scenes.switch("daily") H.frame(2)
            H.tap("return") H.frame(2)
            A = H.app()
            H.tap("return") H.frame(30)
            H.tap("escape") H.frame(2)
            H.tap("escape") H.frame(2)
            A.game.tick = A.game.total - 1 H.frame(45)
            H.tap("return") H.frame(2)
            H.check(scene() == "daily" and Scenes.current().page == "summary", "drawn through to the summary" .. where)
        end
    end
    M.window.w, M.window.h = 900, 720
    require("src.i18n").set("en")
    clearProgress()
    M.files["save.lua"] = nil
end
