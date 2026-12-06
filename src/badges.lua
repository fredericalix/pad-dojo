-- Badges: twenty marks of progress, earned from the history and never
-- removed. Progress.data.badges[id] = time earned.
--
-- Badges.check() runs after every attempt (Progress.record), after a
-- tutorial is read and after training time is added. It stays cheap: the
-- history is scanned once, and only while one of the rules that need it is
-- still open; badges already earned are never evaluated again.
--
-- Rules (a "drill attempt" is an attempt of a drill of Drills.ORDER whose
-- source is not "exam"):
--   first_steps   one attempt whose source is not "exam"
--   student       the tutorial of every drill of Drills.ORDER was read
--   first_s       a drill attempt scoring 95 or more
--   theme_<t>     usual score of 80 or more at level 1 in every drill of the
--                 theme (all layouts together)
--   black_belt    black belt (Progress.belt == 7) in one theme
--   grand_master  black belt in all five themes
--   streak_<n>    a streak of n days or more
--   attempts_<n>  n attempts or more in the history (exams included)
--   clean_sheet   granted (Badges.grant) when a whole daily session ends
--                 without a hit, drills and exam together
--   bomb_sense    a drill attempt of bomb at level 3 scoring 95 or more
--   both_hands    two drill attempts of one drill and level scoring 80 or
--                 more with different layouts
--   regular_<n>   Progress.data.dailyCount of n or more
local Drills = require("src.drills")
local Progress = require("src.progress")
local Scenes = require("src.scenes")
local I18n = require("src.i18n")

local Badges = {}

Badges.LIST = { "first_steps", "student", "first_s", "theme_control", "theme_aimed", "theme_static",
    "theme_reading", "theme_attack", "black_belt", "grand_master", "streak_3", "streak_7", "streak_30",
    "attempts_100", "attempts_500", "clean_sheet", "bomb_sense", "both_hands", "regular_1", "regular_10" }

local KNOWN = {}
for _, id in ipairs(Badges.LIST) do KNOWN[id] = true end

local STREAKS = { streak_3 = 3, streak_7 = 7, streak_30 = 30 }
local ATTEMPTS = { attempts_100 = 100, attempts_500 = 500 }
local REGULAR = { regular_1 = 1, regular_10 = 10 }
local BLACK = 7     -- index of the black belt in Grading.BELTS

local isDrill = {}
for _, id in ipairs(Drills.ORDER) do isDrill[id] = true end

-- One pass over the history for the badges that look at single attempts.
-- `open` = the ids still to earn; returns the set of those found.
local function scan(open)
    local found = {}
    local need = { first_steps = open.first_steps, first_s = open.first_s, bomb_sense = open.bomb_sense,
        both_hands = open.both_hands }
    if not (need.first_steps or need.first_s or need.bomb_sense or need.both_hands) then return found end
    local layouts = {}      -- "drill|level" -> { [layout] = true }, attempts of 80+
    local list = Progress.data.attempts
    for i = 1, #list do
        local a = list[i]
        if type(a) == "table" and a.src ~= "exam" then
            if need.first_steps then found.first_steps, need.first_steps = true, nil end
            if isDrill[a.d] and type(a.s) == "number" then
                if need.first_s and a.s >= 95 then found.first_s, need.first_s = true, nil end
                if need.bomb_sense and a.d == "bomb" and a.l == 3 and a.s >= 95 then
                    found.bomb_sense, need.bomb_sense = true, nil
                end
                if need.both_hands and a.s >= 80 and a.l ~= nil and a.p ~= nil then
                    local key = a.d .. "|" .. tostring(a.l)
                    local seen = layouts[key]
                    if not seen then seen = {} layouts[key] = seen end
                    seen[a.p] = true
                    for layout in pairs(seen) do
                        if layout ~= a.p then found.both_hands, need.both_hands = true, nil break end
                    end
                end
            end
        end
        if not (need.first_steps or need.first_s or need.bomb_sense or need.both_hands) then break end
    end
    return found
end

-- Ids newly earned (stored with the clock's time); nothing is saved here.
function Badges.check()
    local data = Progress.data
    local earned = data.badges
    local open, out = {}, {}
    for _, id in ipairs(Badges.LIST) do
        if not earned[id] and id ~= "clean_sheet" then open[id] = true end
    end
    local now = Progress.clock()
    local function award(id)
        earned[id] = now
        out[#out + 1] = id
    end
    local found = scan(open)
    local count = #data.attempts
    local streak
    local beltsCounted, belts = false, 0
    for _, id in ipairs(Badges.LIST) do
        if open[id] then
            local ok = found[id]
            if id == "student" then
                ok = true
                for _, drill in ipairs(Drills.ORDER) do
                    if not Progress.hasSeen(drill) then ok = false break end
                end
            elseif id:sub(1, 6) == "theme_" then
                local defs = Drills.byTheme(id:sub(7))
                ok = #defs > 0
                for _, def in ipairs(defs) do
                    local usual = Progress.usual(def.id, 1)
                    if not (usual and usual >= 80) then ok = false break end
                end
            elseif id == "black_belt" or id == "grand_master" then
                if not beltsCounted then
                    beltsCounted = true
                    for _, theme in ipairs(Drills.THEMES) do
                        if Progress.belt(theme) == BLACK then belts = belts + 1 end
                    end
                end
                ok = belts >= (id == "black_belt" and 1 or #Drills.THEMES)
            elseif STREAKS[id] then
                streak = streak or Progress.streak()
                ok = streak >= STREAKS[id]
            elseif ATTEMPTS[id] then
                ok = count >= ATTEMPTS[id]
            elseif REGULAR[id] then
                ok = data.dailyCount >= REGULAR[id]
            end
            if ok then award(id) end
        end
    end
    return out
end

-- Earns a badge by hand (clean_sheet, at the end of a daily session without
-- a hit). Returns true when newly earned; an unknown id stores nothing.
-- Saves progress; does not announce (see announce).
function Badges.grant(id)
    if not KNOWN[id] or Progress.data.badges[id] then return false end
    Progress.data.badges[id] = Progress.clock()
    Progress.save()
    return true
end

function Badges.name(id)
    local key = "badge." .. id .. ".name"
    return I18n.t(key)
end

-- Notice for badges earned outside an attempt (ids from check or grant).
function Badges.announce(ids)
    if #ids == 0 then return end
    local names = {}
    for _, id in ipairs(ids) do names[#names + 1] = Badges.name(id) end
    Scenes.notify(I18n.t("badge.earned", table.concat(names, ", ")))
end

return Badges
