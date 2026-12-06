-- Badges: each rule absent just below its condition and present at it, never
-- removed, announced outside an attempt, shown on the result card.
return function(H, M)
    local function clear()
        M.files["progress.lua"], M.files["progress.bak.lua"], M.files["progress.bad.lua"] = nil, nil, nil
    end
    local now0 = 1765000000
    local now, P, B, Drills, I18n, Scenes
    local day = 86400

    -- A new program with empty progress and a fixed clock.
    local function fresh()
        clear()
        H.boot()
        P, B = require("src.progress"), require("src.badges")
        Drills, I18n, Scenes = require("src.drills"), require("src.i18n"), require("src.scenes")
        now = now0
        P.clock = function() return now end
        P.load()
        require("src.profiles").data.active = 1
    end
    local function has(id) return P.data.badges[id] ~= nil end
    local function rec(drill, level, score, profile, source)
        require("src.profiles").data.active = profile or 1
        return P.record({ drill = drill, level = level, score = score, metrics = {}, hits = 0,
            source = source or "free", ticks = 0 })
    end
    -- An attempt added to the history without evaluating the badges.
    local function put(drill, level, score, profile, source)
        local list = P.data.attempts
        list[#list + 1] = { t = now, d = drill, l = level, s = score, h = 0, p = profile or 1, src = source or "free", m = {} }
    end
    local function listed(ids, id)
        for _, v in ipairs(ids) do if v == id then return true end end
        return false
    end
    local function T(key, ...) return I18n.t(key, ...) end

    fresh()
    H.check(#B.LIST == 20, "twenty badges")
    local distinct = {}
    for _, id in ipairs(B.LIST) do distinct[id] = true end
    local count = 0
    for _ in pairs(distinct) do count = count + 1 end
    H.check(count == 20, "twenty distinct ids")
    for _, lang in ipairs({ "en", "fr", "ja" }) do
        local strings = I18n.keys(lang)
        local ok = true
        for _, id in ipairs(B.LIST) do
            if type(strings["badge." .. id .. ".name"]) ~= "string" or type(strings["badge." .. id .. ".how"]) ~= "string" then
                ok = false
            end
        end
        H.check(ok, "names and descriptions in " .. lang)
    end

    ------------------------------------------------------------------------
    -- The pinned walk.
    ------------------------------------------------------------------------
    fresh()
    local r = rec("tap", 1, 94)
    H.check(has("first_steps") and not has("first_s"), "first steps, not yet first S")
    H.check(#r.badges == 1 and r.badges[1] == "first_steps" and P.data.badges.first_steps == now,
        "the attempt reports its new badge; stored with the clock's time")
    H.check(P.data.attempts[1].badges == nil and M.files["progress.lua"]:find("first_steps", 1, true),
        "badges are saved with the progress, not inside the attempt")
    r = rec("tap", 1, 95)
    H.check(has("first_s") and #r.badges == 1 and r.badges[1] == "first_s", "first S at 95")
    r = rec("tap", 1, 95)
    H.check(#r.badges == 0, "nothing new: an empty list")
    rec("bomb", 2, 100)
    H.check(not has("bomb_sense"), "bomb sense needs level 3")
    rec("bomb", 3, 94)
    H.check(not has("bomb_sense"), "bomb sense needs 95")
    rec("bomb", 3, 95)
    H.check(has("bomb_sense"), "bomb sense")
    rec("tap", 2, 80, 1)
    H.check(not has("both_hands"), "one layout is not enough")
    rec("tap", 2, 80, 3)
    H.check(has("both_hands"), "two layouts, same drill and level")
    -- Badges survive bad runs, a restart and a trimmed history.
    for _ = 1, 5 do rec("tap", 1, 0) end
    H.check(has("first_s") and has("first_steps") and has("bomb_sense"), "a later bad run removes nothing")
    local stored = P.data.badges.first_s
    now = now + 10
    H.boot() P, B = require("src.progress"), require("src.badges") P.clock = function() return now end
    H.check(P.data.badges.first_s == stored and P.data.badges.both_hands == stored, "badges saved and reloaded")
    P.data.attempts = {}
    for _ = 1, P.MAX do put("tap", 1, 0) end
    rec("tap", 1, 0)
    H.check(#P.data.attempts == P.MAX and has("first_s") and has("both_hands") and has("bomb_sense"),
        "the history trimmed at its cap removes nothing")
    H.check(P.data.badges.first_s == stored, "an earned badge keeps its time")

    ------------------------------------------------------------------------
    -- first_steps, first_s and exams.
    ------------------------------------------------------------------------
    fresh()
    P.record({ drill = "exam.session", level = 1, score = 100, metrics = {}, hits = 0, source = "exam", ticks = 0 })
    H.check(not has("first_steps") and not has("first_s"), "an exam alone earns neither first steps nor first S")
    P.record({ drill = "tap", level = 1, score = 100, metrics = {}, hits = 0, source = "exam", ticks = 0 })
    H.check(not has("first_steps") and not has("first_s"), "an exam source never counts, whatever the drill id")
    rec("tap", 1, 94, 1, "daily")
    H.check(has("first_steps") and not has("first_s"), "a daily attempt counts for first steps")
    rec("exam.session", 1, 100, 1, "free")
    H.check(not has("first_s"), "a score on an exam id is not a drill attempt")
    rec("tap", 1, 95, 1, "daily")
    H.check(has("first_s"), "a daily drill attempt at 95 earns first S")
    fresh()
    rec("nosuchdrill", 1, 100)
    H.check(has("first_steps") and not has("first_s"), "only the drills of the list count for first S")

    ------------------------------------------------------------------------
    -- student: the tutorials.
    ------------------------------------------------------------------------
    fresh()
    for i = 1, #Drills.ORDER - 1 do P.sawTutorial(Drills.ORDER[i]) end
    H.check(#Drills.ORDER == 13 and not has("student") and Scenes.notice() == nil, "twelve tutorials: not yet")
    P.sawTutorial(Drills.ORDER[13])
    H.check(has("student"), "all thirteen tutorials")
    H.check(Scenes.notice() == T("badge.earned", T("badge.student.name")), "announced outside an attempt")
    H.check(M.files["progress.lua"]:find("student", 1, true) ~= nil, "saved with the tutorial")

    ------------------------------------------------------------------------
    -- theme_<t>: usual score of 80 at level 1 in every drill of the theme.
    ------------------------------------------------------------------------
    for _, theme in ipairs(Drills.THEMES) do
        local defs = Drills.byTheme(theme)
        for _, score in ipairs({ 79, 80 }) do
            fresh()
            for i, def in ipairs(defs) do
                for _ = 1, 3 do
                    -- the last drill gets `score`, the others are far above
                    rec(def.id, 1, i == #defs and score or 100)
                end
                if i < #defs then
                    H.check(not has("theme_" .. theme), theme .. ": missing drills")
                end
            end
            H.check(has("theme_" .. theme) == (score == 80), "theme_" .. theme .. " at usual " .. score)
            for _, other in ipairs(Drills.THEMES) do
                if other ~= theme then H.check(not has("theme_" .. other), "no other theme badge") end
            end
        end
    end
    -- The usual score, not one good attempt; every layout together.
    fresh()
    for _, def in ipairs(Drills.byTheme("control")) do
        rec(def.id, 1, 100) rec(def.id, 1, 100) rec(def.id, 1, 0)
    end
    H.check(has("theme_control"), "usual score: the median of three is what counts (100 100 0 is 100)")
    fresh()
    for _, def in ipairs(Drills.byTheme("control")) do
        rec(def.id, 1, 100) rec(def.id, 1, 0) rec(def.id, 1, 0)
    end
    H.check(not has("theme_control"), "two bad attempts out of three: usual score 0")
    fresh()
    for i, def in ipairs(Drills.byTheme("control")) do
        rec(def.id, 1, 85, 1) rec(def.id, 1, 85, 2) rec(def.id, 1, 85, 3)
    end
    H.check(has("theme_control"), "attempts on several layouts count together")
    fresh()
    for _, def in ipairs(Drills.byTheme("control")) do
        rec(def.id, 2, 100) rec(def.id, 2, 100) rec(def.id, 2, 100)
    end
    H.check(not has("theme_control"), "level 1 only")

    ------------------------------------------------------------------------
    -- black_belt and grand_master.
    ------------------------------------------------------------------------
    -- Fills a theme with three attempts at each drill level; `score(drill, level)`.
    local function fill(theme, score)
        for _, def in ipairs(Drills.byTheme(theme)) do
            for level = 1, 3 do
                for _ = 1, 3 do put(def.id, level, score(def.id, level)) end
            end
        end
    end
    -- Static shots: two drills, 24 points; the black belt starts at 90 %
    -- (21.6 points): 21 points are a brown belt, 22 are black.
    for _, lost in ipairs({ 3, 2 }) do
        fresh()
        local n = 0
        fill("static", function() n = n + 1 return (n <= lost * 3) and 80 or 100 end)
        local ids = B.check()
        H.check(P.belt("static") == (lost == 2 and 7 or 6), "static belt with " .. lost .. " points lost")
        H.check(has("black_belt") == (lost == 2) and listed(ids, "black_belt") == (lost == 2),
            "black belt with " .. lost .. " points lost")
        H.check(not has("grand_master"), "one black theme is not a grand master")
    end
    -- All five themes: four are not enough.
    for _, all in ipairs({ false, true }) do
        fresh()
        for _, theme in ipairs(Drills.THEMES) do
            fill(theme, function() return (theme == "attack" and not all) and 80 or 100 end)
        end
        B.check()
        H.check(has("black_belt") and has("grand_master") == all, "grand master " .. (all and "with five" or "not with four") .. " black themes")
    end
    -- Exam records never count toward a belt.
    fresh()
    for _ = 1, 40 do put("exam.session", 1, 100, 1, "exam") end
    B.check()
    H.check(not has("black_belt"), "exams do not make a black belt")

    ------------------------------------------------------------------------
    -- Streaks, through the clock (training time on three consecutive days).
    ------------------------------------------------------------------------
    for _, n in ipairs({ 3, 7, 30 }) do
        fresh()
        for d = 1, n do
            P.addTime(60)
            if d < n then
                H.check(not has("streak_" .. n), "streak " .. n .. ": day " .. d .. " is not enough")
                now = now + day
            end
        end
        H.check(has("streak_" .. n), "streak_" .. n .. " on day " .. n)
        H.check(n == 30 or not has("streak_30"), "longer streaks stay absent")
    end
    fresh()
    P.addTime(60) now = now + day P.addTime(60) now = now + 2 * day P.addTime(60)
    H.check(not has("streak_3"), "a gap breaks the streak")
    H.check(Scenes.notice() == nil, "no announcement without a badge")
    fresh()
    P.addTime(60) now = now + day P.addTime(60) now = now + day
    P.addTime(60)
    H.check(Scenes.notice() == T("badge.earned", T("badge.streak_3.name")), "streak announced through the notice")

    ------------------------------------------------------------------------
    -- attempts_100 / attempts_500 (exams included).
    ------------------------------------------------------------------------
    fresh()
    for _ = 1, 98 do put("exam.session", 1, 50, 1, "exam") end
    rec("tap", 1, 10)    -- 99
    H.check(#P.data.attempts == 99 and not has("attempts_100"), "99 attempts: absent")
    rec("tap", 1, 10)
    H.check(#P.data.attempts == 100 and has("attempts_100") and not has("attempts_500"), "100 attempts: present")
    for _ = 1, 398 do put("exam.session", 1, 50, 1, "exam") end
    rec("tap", 1, 10)    -- 499
    H.check(#P.data.attempts == 499 and not has("attempts_500"), "499 attempts: absent")
    rec("tap", 1, 10)
    H.check(#P.data.attempts == 500 and has("attempts_500"), "500 attempts: present")

    ------------------------------------------------------------------------
    -- clean_sheet and grant.
    ------------------------------------------------------------------------
    fresh()
    for _ = 1, 3 do rec("tap", 1, 100) end
    H.check(not has("clean_sheet"), "clean sheet is never earned by check")
    local before = M.files["progress.lua"]
    H.check(B.grant("nosuchbadge") == false and P.data.badges.nosuchbadge == nil and M.files["progress.lua"] == before,
        "an unknown id: false, nothing stored, nothing saved")
    H.check(B.grant("clean_sheet") == true and P.data.badges.clean_sheet == now, "grant stores the time")
    H.check(M.files["progress.lua"]:find("clean_sheet", 1, true) ~= nil, "grant saves")
    local saved = M.files["progress.lua"]
    now = now + 5
    H.check(B.grant("clean_sheet") == false and P.data.badges.clean_sheet == now - 5 and M.files["progress.lua"] == saved,
        "granted twice: false, same time, no save")
    H.check(B.grant("first_s") == false, "an already earned badge: false")
    fresh()
    H.check(B.grant("first_s") == true and has("first_s"), "grant also works for the other badges")
    rec("tap", 1, 10)
    H.check(has("first_s") and has("first_steps"), "check leaves a granted badge alone")

    ------------------------------------------------------------------------
    -- both_hands: single attempts.
    ------------------------------------------------------------------------
    fresh()
    rec("tap", 1, 80, 1) rec("tap", 1, 79, 2)
    H.check(not has("both_hands"), "79 on the second layout")
    rec("tap", 2, 90, 2)
    H.check(not has("both_hands"), "another level does not count")
    rec("reach", 1, 90, 3)
    H.check(not has("both_hands"), "another drill does not count")
    rec("tap", 1, 80, 2)
    H.check(has("both_hands"), "80 on the second layout")
    fresh()
    rec("tap", 1, 80, 1) rec("tap", 1, 80, 1) rec("tap", 1, 80, 1)
    H.check(not has("both_hands"), "the same layout three times")
    rec("tap", 1, 80, 4)
    H.check(has("both_hands"), "layouts 1 and 4")
    fresh()
    rec("exam.session", 1, 100, 1, "exam") rec("tap", 1, 100, 2, "exam")
    rec("tap", 1, 100, 1)
    H.check(not has("both_hands"), "an exam attempt is not a drill attempt")

    ------------------------------------------------------------------------
    -- regular_1 / regular_10: the daily session count.
    ------------------------------------------------------------------------
    fresh()
    H.check(P.data.dailyCount == 0, "no daily session yet")
    B.check()
    H.check(not has("regular_1") and not has("regular_10"), "none done: absent")
    P.data.dailyCount = 1
    local ids = B.check()
    H.check(has("regular_1") and not has("regular_10") and #ids == 1 and ids[1] == "regular_1", "one daily session")
    P.data.dailyCount = 9
    B.check()
    H.check(not has("regular_10"), "nine daily sessions: absent")
    P.data.dailyCount = 10
    B.check()
    H.check(has("regular_10"), "ten daily sessions")

    ------------------------------------------------------------------------
    -- Several at once, order, announcement, read-only mode.
    ------------------------------------------------------------------------
    fresh()
    P.data.dailyCount = 10
    r = rec("tap", 1, 96)
    H.check(#r.badges == 4 and r.badges[1] == "first_steps" and r.badges[2] == "first_s"
        and r.badges[3] == "regular_1" and r.badges[4] == "regular_10", "several badges at once, in the list's order")
    P.data.dailyCount = 0
    fresh()
    M.files["progress.lua"] = "return { version = 7, attempts = {} }"
    H.boot() P, B = require("src.progress"), require("src.badges") P.clock = function() return now end
    r = rec("tap", 1, 96)
    H.check(P.readOnly and has("first_steps") and has("first_s") and #r.badges == 2, "read-only: badges still work in memory")
    H.check(M.files["progress.lua"] == "return { version = 7, attempts = {} }", "read-only: nothing written")
    clear()

    ------------------------------------------------------------------------
    -- Cheap: once the badges that look at single attempts are earned,
    -- check does not scan the history (the scan reads each attempt's `src`;
    -- the store's own index does not); before, one pass serves all of them.
    ------------------------------------------------------------------------
    fresh()
    for _ = 1, 4 do rec("tap", 1, 100, 1) end
    rec("bomb", 3, 100) rec("tap", 1, 90, 2)
    H.check(has("first_steps") and has("first_s") and has("bomb_sense") and has("both_hands"), "scan badges earned")
    local reads, proxies = 0, {}
    for i, a in ipairs(P.data.attempts) do
        proxies[i] = setmetatable({}, { __index = function(_, k) if k == "src" then reads = reads + 1 end return a[k] end })
    end
    P.data.attempts = proxies
    P.count("tap")    -- the store's own index, built first
    reads = 0
    B.check()
    H.check(reads == 0, "everything earned: the history is not scanned (" .. reads .. ")")
    -- Open rules: a single pass, at most a few reads per attempt.
    fresh()
    for _ = 1, 400 do put("tap", 1, 50, 1) end
    proxies = {}
    for i, a in ipairs(P.data.attempts) do
        proxies[i] = setmetatable({}, { __index = function(_, k) if k == "src" then reads = reads + 1 end return a[k] end })
    end
    P.data.attempts = proxies
    P.count("tap")
    reads = 0
    B.check()
    H.check(has("first_steps") and reads == 400, "one pass for several rules (" .. reads .. " reads for 400 attempts)")

    ------------------------------------------------------------------------
    -- The result card.
    ------------------------------------------------------------------------
    fresh()
    local Drill = require("src.scenes.drill")
    local function play(drill, level)
        Scenes.switch("drill", { drill = drill, level = level, source = "free", tutorial = false })
        local s = Scenes.current()
        H.frame(125 + s.runGame.duration * 60 + 20)
        H.check(s.phase == "result", "attempt finished: " .. drill)
        return s
    end
    local s = play("tap", 1)
    H.check(s.last.badges and #s.last.badges == 1 and s.last.badges[1] == "first_steps",
        "the first attempt of a new program earns first steps on the card")
    H.frame(30)
    s = play("tap", 1)
    H.check(s.last.badges and #s.last.badges == 0, "nothing new on the second attempt")
    H.frame(30)
    Scenes.switch("drills")

    -- Layout in every language: the card stays inside the screen, the badge
    -- lines sit between the advice and the rows, at most three, then "+N".
    local Ui, Gfx = require("src.ui"), require("src.gfx")
    local ids5 = { "first_steps", "first_s", "streak_3", "both_hands", "grand_master" }
    local cardTop, cardH, texts, listY
    local card, text = Ui.card, Gfx.text
    Ui.card = function(x, y, w, h) cardTop, cardH = y, h return card(x, y, w, h) end
    Gfx.text = function(str, x, y, size, ...) texts[#texts + 1] = { str = str, x = x, y = y, size = size } return text(str, x, y, size, ...) end
    for _, lang in ipairs({ "en", "fr", "ja" }) do
        I18n.set(lang)
        -- priority (four measures) and bomb: the tallest cards, at level 1 (four rows)
        for _, drill in ipairs({ "priority", "bomb", "tap" }) do
            Ui.card, Gfx.text = card, text
            s = play(drill, 1)
            Ui.card = function(x, y, w, h) cardTop, cardH = y, h return card(x, y, w, h) end
            Gfx.text = function(str, x, y, size, ...) texts[#texts + 1] = { str = str, x = x, y = y, size = size } return text(str, x, y, size, ...) end
            for _, n in ipairs({ 0, 1, 3, 5 }) do
                s.last.badges = { table.unpack(ids5, 1, n) }
                s.last.usual = 50       -- adds the "vs usual" line: the tallest case
                local list, draw = s.resultList, s.resultList.draw
                list.draw = function(self, x, y, ...) listY = y return draw(self, x, y, ...) end
                texts = {}
                H.frame(1)
                list.draw = nil
                local label = lang .. " " .. drill .. " with " .. n .. " badge(s)"
                H.check(cardTop >= 0 and cardTop + cardH <= 640, label .. ": the card stays on the screen (" .. cardTop .. " + " .. cardH .. ")")
                local lowest = 0
                local drawn = 0
                for i, id in ipairs(ids5) do
                    local name = T("badge." .. id .. ".name")
                    local found
                    for _, t in ipairs(texts) do if t.str == name then found = t end end
                    if i <= math.min(n, 3) then
                        H.check(found ~= nil, label .. ": badge " .. i .. " listed")
                        if found then
                            drawn = drawn + 1
                            lowest = math.max(lowest, found.y + 22)
                            H.check(found.x >= 96, label .. ": text clear of the mark")
                        end
                    else
                        H.check(found == nil, label .. ": badge " .. i .. " not listed")
                    end
                end
                local more
                for _, t in ipairs(texts) do if t.str == T("badge.more", n - 3) then more = t end end
                H.check((n > 3) == (more ~= nil), label .. ": +N only past three")
                if n > 0 then H.check(listY >= lowest, label .. ": the rows start below the badge lines") end
                local advice = T(s.last.advice)
                for _, t in ipairs(texts) do
                    if t.str == advice and n > 0 then
                        local first = T("badge." .. ids5[1] .. ".name")
                        for _, u in ipairs(texts) do
                            if u.str == first then H.check(u.y >= t.y + 30, label .. ": advice above the badges") end
                        end
                    end
                end
            end
            H.frame(30)
        end
    end
    Ui.card, Gfx.text = card, text
    I18n.set("en")
    Scenes.switch("drills")

    -- A badge whose stored time is not a number (a file edited by hand)
    -- stays earned and is shown without a date on the Progress page.
    -- shownTexts() draws the first badge of the Progress page into `texts`.
    local function shownTexts()
        local Prog, G = require("src.scenes.progress"), require("src.gfx")
        Scenes.switch("progress")
        Prog.page, Prog.badge = "badges", 1
        texts = {}
        local draw = G.text
        G.text = function(str, ...) texts[#texts + 1] = { str = str } return draw(str, ...) end
        H.frame(2)
        G.text = draw
    end
    for _, bogus in ipairs({ "yesterday", true, 0 / 0, 1e300 }) do
        fresh()
        P.data.badges.first_steps = bogus
        rec("tap", 1, 50)
        local kept = P.data.badges.first_steps
        H.check(kept == bogus or (bogus ~= bogus and kept ~= kept), "a badge with a bad time stays earned: " .. tostring(bogus))
        shownTexts()
        local status
        for _, t in ipairs(texts) do
            if t.str == T("progress.earned") then status = "earned" end
            if t.str == T("progress.locked") then status = "locked" end
        end
        H.check(status == "earned", "a badge with a bad time is shown earned, without a date: " .. tostring(bogus))
    end
    fresh()
    P.data.badges.first_steps = now
    shownTexts()
    local dated = false
    for _, t in ipairs(texts) do
        if t.str == T("progress.earned_on", P.dayOf(now)) then dated = true end
    end
    H.check(dated, "a badge with a good time shows its date")
    Scenes.switch("home")
    clear()
end
