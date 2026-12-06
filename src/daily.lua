-- Daily session: four blocks picked for the player once per day, resumable,
-- stored in Progress.data.daily.
--   1 warm-up     a pad-control drill, rotating from day to day
--   2 weak point  among drills under 60 at their level, the lowest grade
--                 (none before C), then the least recently practised; else
--                 the next drill to discover; else the lowest usual score
--   3 review      after a weak drill, the next drill to discover if any;
--                 else the least recently practised drill already at B or
--                 better at its highest level with a usual score
--   4 exam        one 60 s free-play run, patterns one day, waves the next
-- Drill blocks are three attempts each at Daily.level; every attempt
-- advances the plan at once (a player who quits after two attempts resumes
-- at the third). The plan also keeps what the summary shows: the scores of
-- the day, the belts at the start and at the end, the badges earned.
--
-- plan = {
--   date = "YYYY-MM-DD", index = 1..5 (5: finished), hits = 0,
--   blocks = {
--     { kind = "drill", drill, level, attempts = 3, done = 0, scores = {} } x3,
--     { kind = "exam", mode, level, seed, duration = 60, done = false,
--       score, hits, bombs, cleared, waves },     -- the last five once done
--     (the exam lasts `duration` seconds, Daily.examSeconds(block))
--   },
--   belts = { overall = n, [theme] = n },        -- at the start of the session
--   endBelts = { ... },                          -- at its end
--   badges = { id, ... },                        -- earned during the session
-- }
local Drills = require("src.drills")
local Grading = require("src.grading")
local Profiles = require("src.profiles")
local Progress = require("src.progress")
local Badges = require("src.badges")

local Daily = {}

Daily.WARMUPS = { "tap", "reach", "focus" }
Daily.KINDS = { "warmup", "weak", "review", "exam" }
Daily.ATTEMPTS = 3
Daily.EXAM_SECONDS = 60

local EXAM = 4          -- index of the exam block
local FINISHED = 5      -- plan.index once every block is done

----------------------------------------------------------------------------
-- Dates
----------------------------------------------------------------------------

-- Days from 1970-01-01 to a civil date (proleptic Gregorian calendar): the
-- same number whatever the time zone or daylight-saving time.
local function daysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

-- Days since 1970-01-01 of a "YYYY-MM-DD" date (taken at noon).
function Daily.dayNumber(date)
    local y, m, d = tostring(date):match("^(%d+)-(%d+)-(%d+)$")
    assert(y, "Daily.dayNumber: not a date: " .. tostring(date))
    return daysFromCivil(tonumber(y), tonumber(m), tonumber(d))
end

----------------------------------------------------------------------------
-- Plan
----------------------------------------------------------------------------

-- The lowest level whose usual score is missing or under 80 (all layouts).
function Daily.level(drill)
    for level = 1, 3 do
        local usual = Progress.usual(drill, level)
        if usual == nil or usual < 80 then return level end
    end
    return 3
end

-- Usual score of a drill at the level it is practised at (nil: fewer than
-- three attempts there).
local function usualAt(id)
    return Progress.usual(id, Daily.level(id))
end

-- Usual score of a drill at the highest level that has one, or nil.
local function standing(id)
    for level = 3, 1, -1 do
        local usual = Progress.usual(id, level)
        if usual then return usual end
    end
    return nil
end

-- Time of the latest attempt of a drill; never practised counts as the oldest.
local function lastTime(id)
    return Progress.lastTime(id) or -math.huge
end

-- The belts now, overall and per theme.
local function belts()
    local out = { overall = Progress.belt(nil) }
    for _, theme in ipairs(Drills.THEMES) do out[theme] = Progress.belt(theme) end
    return out
end

-- The least recently practised drill of `ids` (in recommended order) that
-- passes `keep`; the first in order on a tie; nil when none passes.
local function leastRecent(ids, keep)
    local pick, pickTime
    for _, id in ipairs(ids) do
        if keep(id) then
            local t = lastTime(id)
            if not pickTime or t < pickTime then pick, pickTime = id, t end
        end
    end
    return pick
end

-- The drill of `ids` with the lowest usual score at its level (the least
-- recently practised on a tie), and that score; nil when none has one.
local function lowest(ids)
    local best, bestScore, bestTime
    for _, id in ipairs(ids) do
        local u = usualAt(id)
        if u then
            local t = lastTime(id)
            if not bestScore or u < bestScore or (u == bestScore and t < bestTime) then
                best, bestScore, bestTime = id, u, t
            end
        end
    end
    return best, bestScore
end

-- A drill is to discover when it has no usual score at its level: never
-- attempted, or promoted to a level it has not played three times yet.
local function toDiscover(id) return usualAt(id) == nil end
local function neverAttempted(id) return Progress.count(id) == 0 end

-- The first drill of `ids` to discover: never-attempted ones first, in
-- order, then the least recently practised; nil when there is none.
local function discovery(ids)
    for _, id in ipairs(ids) do
        if neverAttempted(id) then return id end
    end
    return leastRecent(ids, toDiscover)
end

-- Rank of a usual score under 60 by its grade: 0 without a grade (under
-- 40), 1 for a C.
local function gradeRank(usual)
    return Grading.grade(usual) == nil and 0 or 1
end

-- The weak drill of `ids`: among those whose usual score at their level is
-- under 60, the lowest grade first (no grade before C), then the least
-- recently practised, then the first in order; nil when none is under 60.
-- Several weak drills take turns instead of one keeping the block.
local function weakest(ids)
    local pick, pickRank, pickTime
    for _, id in ipairs(ids) do
        local u = usualAt(id)
        if u and u < 60 then
            local rank, t = gradeRank(u), lastTime(id)
            if not pick or rank < pickRank or (rank == pickRank and t < pickTime) then
                pick, pickRank, pickTime = id, rank, t
            end
        end
    end
    return pick
end

-- Weak point: the weakest drill (see weakest); else the first drill to
-- discover; else the lowest usual score. Returns the drill and true when
-- it is a weak drill.
local function weakPoint(others)
    local weak = weakest(others)
    if weak then return weak, true end
    return discovery(others) or lowest(others) or others[1], false
end

-- Review: the least recently practised drill whose standing is 60 or more;
-- else the most recently practised one; else the next in the recommended
-- order after `after`.
local function review(ids, order, after)
    local pick = leastRecent(ids, function(id)
        local s = standing(id)
        return s ~= nil and s >= 60
    end)
    if pick then return pick end
    local pickTime
    for _, id in ipairs(ids) do
        local t = Progress.lastTime(id)
        if t and (not pickTime or t > pickTime) then pick, pickTime = id, t end
    end
    if pick then return pick end
    local free = {}
    for _, id in ipairs(ids) do free[id] = true end
    local start = 0
    for i, id in ipairs(order) do
        if id == after then start = i end
    end
    for k = 1, #order do
        local id = order[(start + k - 1) % #order + 1]
        if free[id] then return id end
    end
    return ids[1]
end

local function drillBlock(id)
    return { kind = "drill", drill = id, level = Daily.level(id), attempts = Daily.ATTEMPTS, done = 0, scores = {} }
end

-- The plan of `date` from the history as it is: deterministic, three
-- different drills.
function Daily.plan(date)
    local day = Daily.dayNumber(date)
    local order = {}
    for _, def in ipairs(Drills.list()) do order[#order + 1] = def.id end
    local warmup = Daily.WARMUPS[day % #Daily.WARMUPS + 1]
    local function without(used)
        local out = {}
        for _, id in ipairs(order) do
            if not used[id] then out[#out + 1] = id end
        end
        return out
    end
    local weak, isWeak = weakPoint(without({ [warmup] = true }))
    -- After a weak drill, block 3 goes on discovering while there is a
    -- drill to discover: a weak drill never holds discovery back.
    local rest = without({ [warmup] = true, [weak] = true })
    local again = isWeak and discovery(rest) or review(rest, order, weak)
    return {
        date = date, index = 1, hits = 0,
        blocks = {
            drillBlock(warmup), drillBlock(weak), drillBlock(again),
            {
                kind = "exam", mode = (day % 2 == 0) and "session" or "waves",
                level = Profiles.data.settings.difficulty, seed = day % 99999 + 1,
                duration = Daily.EXAM_SECONDS, done = false,
            },
        },
        belts = belts(),
        badges = {},
    }
end

----------------------------------------------------------------------------
-- The stored plan
----------------------------------------------------------------------------

local function isInt(v, low, high)
    return type(v) == "number" and v == math.floor(v) and v >= low and v <= high
end

local function isNumber(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- True when every score of a drill block is a finite number (no list: the
-- repair makes an empty one).
local function validScores(scores)
    if type(scores) ~= "table" then return scores == nil end
    for _, s in pairs(scores) do
        if not isNumber(s) then return false end
    end
    return true
end

-- True when `plan` has every field the session needs, each in its range
-- (it is not changed). A plan edited by hand that fails is replaced.
local function valid(plan)
    if type(plan) ~= "table" or type(plan.date) ~= "string" or not plan.date:match("^%d+-%d+-%d+$") then
        return false
    end
    if not isInt(plan.index, 1, FINISHED) or not isInt(plan.hits, 0, math.huge) then return false end
    local blocks = plan.blocks
    if type(blocks) ~= "table" or #blocks ~= 4 then return false end
    for i = 1, 3 do
        local b = blocks[i]
        if type(b) ~= "table" or b.kind ~= "drill" or not Drills.get(b.drill) or not isInt(b.level, 1, 3)
            or not isInt(b.attempts, 1, Daily.ATTEMPTS) or not isInt(b.done, 0, b.attempts)
            or not validScores(b.scores) then
            return false
        end
    end
    local e = blocks[EXAM]
    if type(e) ~= "table" or e.kind ~= "exam" or (e.mode ~= "session" and e.mode ~= "waves")
        or not isInt(e.level, 1, 3) or not isInt(e.seed, 1, 99999) or type(e.done) ~= "boolean"
        or (e.done and not isNumber(e.score)) then
        return false
    end
    return true
end

-- Fills in what a valid plan may lack and the session can rebuild: the
-- lists of scores and badges, the starting belts.
local function repair(plan)
    for i = 1, 3 do
        local b = plan.blocks[i]
        if type(b.scores) ~= "table" then b.scores = {} end
    end
    if type(plan.badges) ~= "table" then plan.badges = {} end
    if type(plan.belts) ~= "table" then plan.belts = belts() end
end

-- True once the first attempt of the plan is done.
function Daily.started(plan)
    return plan.index > 1 or plan.blocks[1].done > 0
end

-- True once every block of the plan is done.
function Daily.isFinished(plan)
    return plan.index >= FINISHED
end

local started, isFinished = Daily.started, Daily.isFinished

-- Length in seconds of an exam block.
function Daily.examSeconds(block)
    if type(block.duration) == "number" and block.duration > 0 then return block.duration end
    return Daily.EXAM_SECONDS
end

local function stored()
    local plan = Progress.data.daily
    if not valid(plan) then return nil end
    repair(plan)
    return plan
end

-- True when `plan` is still the one to play on `today`: it is today's, or
-- it is yesterday's, started and not finished (a session that crosses
-- midnight). An older started plan is not resumed.
local function playable(plan, today)
    if plan.date == today then return true end
    local age = Daily.dayNumber(today) - Daily.dayNumber(plan.date)
    return age == 1 and started(plan) and not isFinished(plan)
end

-- The plan to play: the stored one when it is playable today; otherwise a
-- new plan for today, stored. Before the first attempt the starting belts
-- follow the history, so that the summary compares with the moment the
-- session began.
function Daily.current()
    local plan = stored()
    local today = Progress.today()
    if plan and playable(plan, today) then
        if not started(plan) then
            local now = belts()
            local changed = false
            for k, v in pairs(now) do
                if plan.belts[k] ~= v then changed = true end
            end
            if changed then
                plan.belts = now
                Progress.save()
            end
        end
        return plan
    end
    plan = Daily.plan(today)
    Progress.data.daily = plan
    Progress.save()
    return plan
end

-- True when the stored plan is finished (whatever its date).
function Daily.finished()
    local plan = stored()
    return plan ~= nil and isFinished(plan)
end

-- True when today's session is finished.
function Daily.doneToday()
    local plan = stored()
    return plan ~= nil and isFinished(plan) and plan.date == Progress.today()
end

local function addBadges(plan, ids)
    if type(ids) ~= "table" then return end
    for _, id in ipairs(ids) do
        local known = false
        for _, have in ipairs(plan.badges) do
            if have == id then known = true break end
        end
        if not known then plan.badges[#plan.badges + 1] = id end
    end
end

-- The last block is over: one more session, Clean sheet without a hit,
-- then the badges that count sessions.
local function finish(plan)
    plan.index = FINISHED
    Progress.data.dailyCount = (Progress.data.dailyCount or 0) + 1
    if plan.hits == 0 and Badges.grant("clean_sheet") then addBadges(plan, { "clean_sheet" }) end
    addBadges(plan, Badges.check())
    plan.endBelts = belts()
    Progress.save()
end

-- One attempt of the current drill block is over (`score` and `badges`,
-- the ids it earned, are kept for the summary). Returns the plan, or nil
-- when there is no drill block to advance.
function Daily.attemptDone(hits, score, badges)
    local plan = stored()
    if not plan or isFinished(plan) then return nil end
    local block = plan.blocks[plan.index]
    if block.kind ~= "drill" then return nil end
    block.done = block.done + 1
    if type(score) == "number" then block.scores[#block.scores + 1] = score end
    plan.hits = plan.hits + (tonumber(hits) or 0)
    addBadges(plan, badges)
    if block.done >= block.attempts then plan.index = plan.index + 1 end
    if plan.index == FINISHED then
        finish(plan)
    else
        Progress.save()
    end
    return plan
end

-- Measures of an exam kept in the history.
local EXAM_MEASURES = { "hits", "bombs", "graze", "kills", "cleared", "waves", "escaped" }

-- The exam is over: it is recorded (source "exam", drill "exam.<mode>",
-- its training time counted here once), the plan ends. `result` is the
-- free-play game result. Returns the recorded attempt, or nil when the
-- exam is not the current block.
function Daily.examDone(result)
    local plan = stored()
    if not plan or plan.index ~= EXAM then return nil end
    local block = plan.blocks[EXAM]
    local score = Grading.exam(result)
    local metrics = {}
    for _, key in ipairs(EXAM_MEASURES) do
        if type(result[key]) == "number" then metrics[key] = result[key] end
    end
    local recorded = Progress.record({
        drill = "exam." .. block.mode, level = block.level, score = score, metrics = metrics,
        hits = result.hits, source = "exam", ticks = (result.duration or Daily.examSeconds(block)) * 60,
    })
    block.done, block.score = true, score
    block.hits, block.bombs, block.cleared, block.waves = result.hits, result.bombs, result.cleared, result.waves
    plan.hits = plan.hits + (tonumber(result.hits) or 0)
    addBadges(plan, recorded.badges)
    finish(plan)
    return recorded
end

-- Median of the day's scores of a drill block (lower middle), or nil.
function Daily.median(scores)
    local list = {}
    for _, s in ipairs(scores or {}) do list[#list + 1] = s end
    if #list == 0 then return nil end
    table.sort(list)
    return list[math.ceil(#list / 2)]
end

return Daily
