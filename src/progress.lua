-- Progress store: every finished drill attempt, the tutorials read, training
-- time per day, in its own file (progress.lua) next to save.lua. From the
-- history come the usual score of each drill level, the belts per theme and
-- the streak of training days.
--
-- Progress.data = {
--   version = 1,
--   attempts = { { t = time, d = drill id, l = level, s = score, h = hits,
--                  p = layout (1..4), src = "free" | "daily" | "exam",
--                  m = { measure = number } }, ... },   -- oldest first, at most MAX
--   tutorials = { [drill id] = true },
--   badges = {},                                     -- filled by a later task
--   days = { ["YYYY-MM-DD"] = seconds },             -- local dates
--   daily = nil, dailyCount = 0,                      -- filled by a later task
-- }
-- Fields this version does not know are kept as they are.
--
-- Safety: a file from a newer version is never written (readOnly: this
-- launch keeps its progress in memory only); before each save the valid
-- file on disk is copied to progress.bak.lua, which is loaded when
-- progress.lua is missing or bad (an interrupted write costs at most the
-- last change); a file that cannot be read is copied to progress.bad.lua
-- before the first save replaces it; a failed write keeps the data in
-- memory. Each case is told once per launch by an important notice (the
-- newer, unreadable and lost cases as soon as the file is loaded), and
-- Progress.warning() names what the panel shows while nothing is being
-- saved: the store is read-only or its last write failed.
local Serial = require("src.serial")
local Grading = require("src.grading")
local Drills = require("src.drills")
local Profiles = require("src.profiles")
local Scenes = require("src.scenes")
local I18n = require("src.i18n")

local Progress = {
    FILE = "progress.lua",
    BAK_FILE = "progress.bak.lua",
    BAD_FILE = "progress.bad.lua",
    MAX = 5000,
    VERSION = 1,
    clock = os.time,
    data = nil,
    readOnly = false,
    writeFailed = false,    -- the last save failed (cleared by the next one that succeeds)
}

local DAY = 86400
local HEADER = "-- Pad Dojo progress (generated automatically)\nreturn "

local badText = nil     -- content of an unreadable file, copied aside before the first save
local told = {}         -- notice key -> true once shown in this launch
local readOnlyKey = "progress.readonly"     -- why this launch is read-only
-- Text of progress.lua as this process last wrote it (nil: not written, or
-- the last write failed): the next backup is made from it without parsing
-- the file again, as long as the file on disk still has its size.
local lastText = nil

-- Important notices: an ordinary one (a pad plugged in) cannot hide them.
local function tell(key)
    if told[key] then return end
    told[key] = true
    Scenes.notify(I18n.t(key), true)
end

-- Badges needs Progress: required when first used, not at load time.
local function Badges() return require("src.badges") end

local function fresh()
    return { version = Progress.VERSION, attempts = {}, tutorials = {}, badges = {}, days = {}, daily = nil, dailyCount = 0 }
end

----------------------------------------------------------------------------
-- Dates (local time)
----------------------------------------------------------------------------

function Progress.dayOf(time) return os.date("%Y-%m-%d", time) end

function Progress.today() return Progress.dayOf(Progress.clock()) end

-- Noon of the day of `time`: stepping 24 h back from noon always lands on
-- the previous calendar day, daylight-saving changes included.
local function noonOf(time)
    local t = os.date("*t", time)
    t.hour, t.min, t.sec, t.isdst = 12, 0, 0, nil
    return os.time(t)
end

local function previousNoon(noon) return noonOf(noon - DAY) end

local function secondsOn(day)
    local s = Progress.data.days[day]
    if type(s) ~= "number" or s ~= s or s <= 0 then return 0 end
    return s
end

----------------------------------------------------------------------------
-- File
----------------------------------------------------------------------------

-- What a data file holds: "missing", "newer" (a later version), "bad"
-- (unreadable or malformed) or "valid", with its value when valid.
local function inspect(name)
    if not love.filesystem.getInfo(name) then return "missing" end
    local raw = Serial.read(name)
    if type(raw) == "table" and type(raw.version) == "number" and raw.version > Progress.VERSION then
        return "newer"
    end
    if type(raw) ~= "table" or raw.version ~= Progress.VERSION or type(raw.attempts) ~= "table" then
        return "bad"
    end
    return "valid", raw
end

local function readText(name)
    local ok, text = pcall(love.filesystem.read, name)
    return (ok and type(text) == "string") and text or nil
end

-- Unknown fields are kept; missing tables are created.
local function adopt(raw)
    for _, name in ipairs({ "tutorials", "badges", "days" }) do
        if type(raw[name]) ~= "table" then raw[name] = {} end
    end
    if type(raw.dailyCount) ~= "number" then raw.dailyCount = 0 end
    Progress.data = raw
end

-- Load order: progress.lua; if it is missing or bad, progress.bak.lua (the
-- file as it was before the last save); else fresh data. A newer file
-- (main or, when used, backup) makes this launch read-only, and so does a
-- bad main file whose bytes cannot be read (it could not be copied aside).
function Progress.load()
    Progress.readOnly, Progress.writeFailed, badText, told, lastText = false, false, nil, {}, nil
    readOnlyKey = "progress.readonly"
    Progress.data = fresh()
    local kind, raw = inspect(Progress.FILE)
    if kind == "newer" then
        Progress.readOnly = true
        tell(readOnlyKey)
        return
    elseif kind == "valid" then
        adopt(raw)
        return
    elseif kind == "bad" then
        badText = readText(Progress.FILE)
        if not badText then
            Progress.readOnly, readOnlyKey = true, "progress.unreadable"
            tell(readOnlyKey)
        end
    end
    local bakKind, bak = inspect(Progress.BAK_FILE)
    if bakKind == "valid" then
        adopt(bak)
        tell("progress.restored")
    elseif bakKind == "newer" then
        Progress.readOnly = true
        tell(readOnlyKey)
    elseif badText then
        -- A bad main file and no usable backup: a fresh start, the old
        -- bytes kept in progress.bad.lua at the first save.
        tell("progress.lost")
    end
end

-- I18n key of the line the panel shows while progress is not being saved
-- (read-only store, or the last write failed), or nil.
function Progress.warning()
    if Progress.readOnly then
        return readOnlyKey == "progress.unreadable" and "panel.progress_unreadable" or "panel.progress_readonly"
    end
    if Progress.writeFailed then return "panel.progress_write_failed" end
    return nil
end

local function write(name, text)
    local ok, done = pcall(love.filesystem.write, name, text)
    return ok and done
end

local function failed()
    Progress.writeFailed = true
    tell("progress.write_failed")
    return false
end

-- Returns true when the file was written. An interrupted write can only
-- spoil progress.lua: the previous valid file is in progress.bak.lua.
function Progress.save()
    if Progress.readOnly then
        tell(readOnlyKey)
        return false
    end
    if badText then
        -- Never replace an unreadable file before a copy of it exists.
        if not write(Progress.BAD_FILE, badText) then return failed() end
        badText = nil
    end
    -- The bytes on disk, only when they are a valid progress file: a bad
    -- file never replaces the backup.
    local info = love.filesystem.getInfo(Progress.FILE)
    local backup
    if lastText and info and info.size == #lastText then
        backup = lastText
    elseif info and inspect(Progress.FILE) == "valid" then
        backup = readText(Progress.FILE)
        if not backup then return failed() end
    end
    lastText = nil
    if backup and not write(Progress.BAK_FILE, backup) then return failed() end
    local text = HEADER .. Serial.encode(Progress.data, 2) .. "\n"
    if not write(Progress.FILE, text) then return failed() end
    lastText = text
    Progress.writeFailed = false
    return true
end

----------------------------------------------------------------------------
-- Recording
----------------------------------------------------------------------------

local function addSeconds(seconds)
    if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 or seconds == math.huge then return false end
    local days, today = Progress.data.days, Progress.today()
    days[today] = secondsOn(today) + seconds
    return true
end

-- a = { drill, level, score, metrics, hits, source, ticks }
function Progress.record(a)
    local m = {}
    for k, v in pairs(a.metrics or {}) do m[k] = v end
    local attempt = {
        t = Progress.clock(), d = a.drill, l = a.level, s = a.score, h = a.hits,
        p = Profiles.data.active, src = a.source, m = m,
    }
    local list = Progress.data.attempts
    list[#list + 1] = attempt
    local n = #list
    if n > Progress.MAX then
        local kept = {}
        for i = n - Progress.MAX + 1, n do kept[#kept + 1] = list[i] end
        Progress.data.attempts = kept
    end
    addSeconds((a.ticks or 0) / 60)
    local earned = Badges().check()
    Progress.save()
    -- A copy: the badges are for the result card, not for the history file.
    local result = {}
    for k, v in pairs(attempt) do result[k] = v end
    result.badges = earned
    return result
end

-- Badges earned outside an attempt are announced; one save covers both.
local function saveAndAnnounce()
    local earned = Badges().check()
    Progress.save()
    Badges().announce(earned)
end

function Progress.addTime(seconds)
    if addSeconds(seconds) then saveAndAnnounce() end
end

function Progress.sawTutorial(id)
    if Progress.data.tutorials[id] then return end
    Progress.data.tutorials[id] = true
    saveAndAnnounce()
end

function Progress.hasSeen(id) return Progress.data.tutorials[id] == true end

----------------------------------------------------------------------------
-- Queries
----------------------------------------------------------------------------

local function valid(a)
    return type(a) == "table" and type(a.d) == "string" and type(a.l) == "number"
        and type(a.s) == "number" and a.s == a.s
end

-- Index of the history, rebuilt when the attempts list changes (an attempt
-- added, the list trimmed or another list loaded: a new generation):
-- byLevel["id|level"] = valid attempts in order; count[id]; last[id];
-- memo["id|level|profile"] = { scores, usual, best }, filled by the queries
-- during the generation.
local index = { list = nil, n = -1, tail = nil }

local function indexed()
    local list = Progress.data.attempts
    local n = #list
    if index.list == list and index.n == n and index.tail == list[n] then return index end
    local byLevel, count, last = {}, {}, {}
    for i = 1, n do
        local a = list[i]
        if type(a) == "table" and type(a.d) == "string" then
            count[a.d] = (count[a.d] or 0) + 1
            if type(a.t) == "number" then last[a.d] = a.t end
            if valid(a) then
                local key = a.d .. "|" .. a.l
                local into = byLevel[key]
                if not into then into = {} byLevel[key] = into end
                into[#into + 1] = a
            end
        end
    end
    index = { list = list, n = n, tail = list[n], byLevel = byLevel, count = count, last = last, memo = {} }
    return index
end

-- Figures of a drill level under a layout filter, computed once per
-- generation of the index.
local function figures(drill, level, profile)
    local idx = indexed()
    local key = drill .. "|" .. level .. "|" .. tostring(profile)
    local f = idx.memo[key]
    if f then return f end
    local scores, best = {}, nil
    for _, a in ipairs(idx.byLevel[drill .. "|" .. level] or {}) do
        if profile == nil or a.p == profile then
            scores[#scores + 1] = a.s
            if not best or a.s > best then best = a.s end
        end
    end
    f = { scores = scores, usual = Grading.usual(scores), best = best }
    idx.memo[key] = f
    return f
end

-- Scores of a drill level, oldest first; `profile` nil: every layout. A
-- fresh copy on every call: the memoised list behind usual and best stays
-- out of the callers' reach.
function Progress.scores(drill, level, profile)
    local out = {}
    for i, s in ipairs(figures(drill, level, profile).scores) do out[i] = s end
    return out
end

function Progress.usual(drill, level, profile)
    return figures(drill, level, profile).usual
end

function Progress.best(drill, level, profile)
    return figures(drill, level, profile).best
end

-- Attempts of a drill id, every layout and source.
function Progress.count(drill) return indexed().count[drill] or 0 end

-- Time of the latest attempt recorded for a drill id, or nil.
function Progress.lastTime(drill) return indexed().last[drill] end

-- Points of the usual grades (Grading.POINTS) of the drills of a theme (nil:
-- every drill), over 12 points per drill. Only drills of Drills.ORDER count.
function Progress.themeRatio(theme, profile)
    local defs = theme and Drills.byTheme(theme) or Drills.list()
    if #defs == 0 then return 0 end
    local points = 0
    for _, def in ipairs(defs) do
        for level = 1, 3 do
            local usual = Progress.usual(def.id, level, profile)
            local grade = usual and Grading.grade(usual)
            points = points + (grade and Grading.POINTS[grade] or 0)
        end
    end
    return points / (12 * #defs)
end

function Progress.belt(theme, profile)
    return Grading.belt(Progress.themeRatio(theme, profile))
end

-- Consecutive days with training time, ending today, or yesterday while
-- today has none yet. Days after the clock's date are ignored.
function Progress.streak()
    local noon = noonOf(Progress.clock())
    if secondsOn(Progress.dayOf(noon)) == 0 then noon = previousNoon(noon) end
    local days = 0
    while secondsOn(Progress.dayOf(noon)) > 0 do
        days = days + 1
        noon = previousNoon(noon)
    end
    return days
end

-- Training time of today.
function Progress.todaySeconds() return secondsOn(Progress.today()) end

-- Training time of the last seven days, today included.
function Progress.weekSeconds()
    local noon, total = noonOf(Progress.clock()), 0
    for _ = 1, 7 do
        total = total + secondsOn(Progress.dayOf(noon))
        noon = previousNoon(noon)
    end
    return total
end

return Progress
