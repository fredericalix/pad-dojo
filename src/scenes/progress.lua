-- Progress screen: where the player reads their advancement. Three pages:
--   overview  the layout filter, the five skills (gauge and belt), the drills
--             with their grade at the three levels, this week's training
--   badges    the twenty badges in a grid; the selected one is described
--             under it (how to earn it, the date it was earned)
--   detail    one drill level: curve of its last thirty scores, attempts,
--             best and usual score, regularity
-- Overview: Up / Down select the filter row or a drill; confirm cycles the
-- filter (all layouts, F1..F4) or opens the drill's detail; Left / Right go
-- to the badges; back returns home. Badges: the arrows move in the grid,
-- leaving it sideways (or back) returns to the overview. Detail: Left /
-- Right change the level, back returns to the overview.
-- The filter feeds the `profile` argument of every query: skills, grades and
-- detail. Training time, streak, belt summary and badges belong to the
-- player and are never filtered (the panel lines come from src/recap.lua).
-- This screen never writes the progress file.
local Audio = require("src.audio")
local Badges = require("src.badges")
local Drills = require("src.drills")
local Grading = require("src.grading")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Progress = require("src.progress")
local Recap = require("src.recap")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")
local Gfx = require("src.gfx")

local T = I18n.t
local C = Gfx.C
local lg = love.graphics

local Prog = {
    music = "menu",
    page = "overview",      -- "overview", "badges" or "detail"
    filter = nil,           -- nil: every layout; else a profile index
    drill = nil,            -- detail: drill id and level shown
    level = 1,
    badge = 1,              -- badges: index into Badges.LIST of the cursor
}

local COLS = 4
local CURVE_SCORES, REGULARITY_SCORES = 30, 10

local minutes = Recap.minutes
local earnedCount = Recap.earnedCount

local function filterName()
    if not Prog.filter then return T("progress.all_layouts") end
    local p = Profiles.data.profiles[Prog.filter]
    return "F" .. Prog.filter .. "  " .. (p and p.name or "")
end

-- Figures of the detail's drill level under the filter: the last thirty
-- scores (oldest first), number of attempts, best score, usual score and
-- regularity (nil when they do not exist).
function Prog.stats()
    local all = Progress.scores(Prog.drill, Prog.level, Prog.filter)
    local last = {}
    for i = math.max(1, #all - CURVE_SCORES + 1), #all do last[#last + 1] = all[i] end
    return {
        scores = last,
        attempts = #all,
        best = Progress.best(Prog.drill, Prog.level, Prog.filter),
        usual = Grading.usual(all),
        regularity = Grading.regularity(all),
    }
end

----------------------------------------------------------------------------
-- Navigation
----------------------------------------------------------------------------

-- Drills grouped by theme, each theme in the recommended order.
local function drillIds()
    local out = {}
    for _, theme in ipairs(Drills.THEMES) do
        for _, def in ipairs(Drills.byTheme(theme)) do out[#out + 1] = def.id end
    end
    return out
end

-- Opens on the highest level with attempts under the filter, else level 1.
local function openDetail(id)
    Prog.drill, Prog.level, Prog.page = id, 1, "detail"
    for level = 3, 1, -1 do
        if #Progress.scores(id, level, Prog.filter) > 0 then
            Prog.level = level
            break
        end
    end
end

local function cycleFilter()
    local n = #Profiles.data.profiles
    local nextFilter = (Prog.filter or 0) + 1
    Prog.filter = (nextFilter <= n) and nextFilter or nil
end

Prog.list = Ui.List.new({})

local function rebuild()
    local items = { { filter = true, action = cycleFilter } }
    for _, id in ipairs(drillIds()) do
        items[#items + 1] = { drill = id, action = function() openDetail(id) end }
    end
    Prog.list.items = items
    Prog.list.index = math.max(1, math.min(Prog.list.index, #items))
end

-- The filter, the selected row and the badge cursor are kept while the
-- program runs; every visit opens on the overview.
function Prog:enter()
    Prog.page = "overview"
    rebuild()
end

local function navBadges(cmd)
    local n = #Badges.LIST
    local rows = math.ceil(n / COLS)
    local i = Prog.badge
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    if cmd == "back" then
        Prog.page = "overview"
    elseif cmd == "left" then
        if col == 0 then Prog.page = "overview" else Prog.badge = i - 1 end
    elseif cmd == "right" then
        if col == COLS - 1 or i == n then Prog.page = "overview" else Prog.badge = i + 1 end
    elseif cmd == "up" or cmd == "down" then
        local step = (cmd == "up") and -1 or 1
        repeat
            row = (row + step) % rows
        until row * COLS + col + 1 <= n
        Prog.badge = row * COLS + col + 1
    end
end

local function nav(cmd)
    if not cmd then return end
    Audio.ui(cmd)
    if Prog.page == "overview" then
        if cmd == "back" then
            Scenes.switch("home")
        elseif cmd == "left" or cmd == "right" then
            Prog.page = "badges"
        else
            Prog.list:nav(cmd)
        end
    elseif Prog.page == "badges" then
        navBadges(cmd)
    elseif Prog.page == "detail" then
        if cmd == "back" then
            Prog.page = "overview"
        elseif cmd == "left" or cmd == "right" then
            Prog.level = math.max(1, math.min(3, Prog.level + (cmd == "left" and -1 or 1)))
        end
    end
end

function Prog:press(id, actions)
    nav(Nav.fromPress(id, actions))
end

function Prog:keypressed(key, scancode, isrepeat)
    if isrepeat then return end
    local cmd = Nav.fromKey(key)
    if cmd then nav(cmd) else Input.keypressed(scancode) end
end

----------------------------------------------------------------------------
-- Drawing
----------------------------------------------------------------------------

-- Wider cards than the other menu scenes: the tables need the room. The
-- content keeps the common margin.
local CARD_X, CARD_W = 24, 432
local INNER_X, INNER_W = Ui.MARGIN, 400

local function caption(str, x, y)
    Gfx.color(C.dim)
    Gfx.text(str, x, y, 10)
end

-- The two pages reached with Left / Right, under the title: the current one
-- lit and underlined.
local function drawTabs(y)
    local tabs = {
        { label = T("progress.tab_overview"), on = Prog.page == "overview" },
        { label = T("progress.tab_badges", earnedCount(), #Badges.LIST), on = Prog.page == "badges" },
    }
    local gap, total = 28, 0
    for _, tab in ipairs(tabs) do
        tab.label = Gfx.fit(tab.label, 11, 190)
        tab.w = Gfx.width(tab.label, 11)
        total = total + tab.w
    end
    total = total + gap
    local x = 240 - total / 2
    for i, tab in ipairs(tabs) do
        Gfx.color(tab.on and C.accent or C.dim)
        Gfx.text(tab.label, x, y, 11)
        if tab.on then lg.rectangle("fill", x, y + 17, tab.w, 2) end
        if i == 1 then
            Gfx.color(C.line)
            lg.rectangle("fill", x + tab.w + gap / 2, y + 2, 1, 12)
        end
        x = x + tab.w + gap
    end
end

-- Gauge of a theme's points with marks at the belt thresholds; the black
-- belt's dark fill gets a light outline.
local BELT_MARKS = { 0.10, 0.25, 0.40, 0.55, 0.75, 0.90 }
local function drawGauge(x, y, w, h, ratio, belt)
    ratio = math.max(0, math.min(1, ratio))
    Ui.bar(x, y, w, h, ratio, Ui.BELT_COLORS[belt])
    if belt == #Ui.BELT_COLORS and ratio > 0 then
        Gfx.color(C.core, 0.8)
        lg.setLineWidth(1)
        lg.rectangle("line", x, y, w * ratio, h)
    end
    Gfx.color(C.field, 0.9)
    for _, m in ipairs(BELT_MARKS) do
        lg.rectangle("fill", x + w * m - 0.5, y, 1, h)
    end
end

local SKILL_Y, SKILL_H = 110, 19         -- dense rows: the whole table fits one page
local DRILL_Y, DRILL_H = 233, 19
local CELL, CELL_SIZE = 34, 17
local CELLS_X = CARD_X + CARD_W - 8 - 3 * CELL

local function drawSkills()
    local n = #Drills.THEMES
    Ui.card(CARD_X, SKILL_Y, CARD_W, 22 + n * SKILL_H)
    caption(T("progress.skills"), INNER_X, SKILL_Y + 6)
    for i, theme in ipairs(Drills.THEMES) do
        local y = SKILL_Y + 20 + (i - 1) * SKILL_H
        local ratio = Progress.themeRatio(theme, Prog.filter)
        local belt = Grading.belt(ratio)
        Gfx.color(C.text)
        Gfx.text(Gfx.fit(T("theme." .. theme), 12, 152), INNER_X, y + 2, 12)
        drawGauge(200, y + 7, 150, 5, ratio, belt)
        Ui.belt(belt, 362, y + 4)
        Gfx.color(Ui.beltTint(belt))
        Gfx.text(Gfx.fit(T("belt." .. Grading.BELTS[belt] .. "_short"), 11, 52), 396, y + 3, 11)
    end
end

local function drawDrills()
    local items = Prog.list.items
    local rows = #items - 1
    Ui.card(CARD_X, DRILL_Y, CARD_W, 24 + rows * DRILL_H)
    caption(T("progress.drills"), INNER_X, DRILL_Y + 6)
    Gfx.color(C.dim)
    for level = 1, 3 do
        Gfx.text(T("drill.level", level), CELLS_X + (level - 1) * CELL, DRILL_Y + 6, 10, "center", CELL)
    end
    local theme
    for i = 2, #items do
        local id = items[i].drill
        local y = DRILL_Y + 20 + (i - 2) * DRILL_H
        local def = Drills.get(id)
        if theme and def.theme ~= theme then
            Gfx.color(C.line, 0.6)
            lg.rectangle("fill", INNER_X, y, INNER_W, 1)
        end
        theme = def.theme
        Ui.row(CARD_X + 4, y, CARD_W - 8, DRILL_H, {
            label = T("drill." .. id .. ".name"), selected = (i == Prog.list.index), reserve = 3 * CELL,
        })
        for level = 1, 3 do
            local cx = CELLS_X + (level - 1) * CELL + (CELL - CELL_SIZE) / 2
            Ui.levelGrade(Progress.usual(id, level, Prog.filter), Progress.best(id, level, Prog.filter),
                cx, y + 1, CELL_SIZE)
        end
    end
    return DRILL_Y + 24 + rows * DRILL_H
end

local function drawOverview()
    Ui.title("progress.title", true)     -- the tabs stand where the rule would
    drawTabs(Ui.RULE_Y)
    Ui.card(CARD_X, 80, CARD_W, 26)
    Ui.row(CARD_X + 4, 82, CARD_W - 8, 22, {
        label = T("progress.layout"), value = filterName(), selected = (Prog.list.index == 1),
    })
    drawSkills()
    local bottom = drawDrills()
    Ui.centered(T("progress.week", minutes(Progress.weekSeconds()), Progress.streak()), bottom + 8, 12, C.text)
    Ui.footer({ T("progress.help_overview"), T("ui.help_back") })
end

-- Badge grid: four columns, the cursor's cell lit, each medal named under it.
local GRID_Y, BADGE_W, BADGE_H = 84, 108, 72

-- `str` cut at spaces into at most `maxLines` lines of `width`; what does
-- not fit is truncated on the last line.
local function wrapLines(str, size, width, maxLines)
    local lines, current = {}, nil
    for word in str:gmatch("%S+") do
        local candidate = current and (current .. " " .. word) or word
        if current and Gfx.width(candidate, size) > width then
            lines[#lines + 1] = current
            current = word
        else
            current = candidate
        end
    end
    if current then lines[#lines + 1] = current end
    if #lines > maxLines then
        lines[maxLines] = table.concat(lines, " ", maxLines)
        for i = #lines, maxLines + 1, -1 do lines[i] = nil end
    end
    for i, line in ipairs(lines) do lines[i] = Gfx.fit(line, size, width) end
    return lines
end


-- The date of a badge's stored time, or nil when that time is not a usable
-- number (a file edited by hand): the badge is then shown without a date.
local function earnedDate(at)
    if type(at) ~= "number" or at ~= at then return nil end
    local ok, date = pcall(Progress.dayOf, at)
    return ok and type(date) == "string" and date or nil
end

local function drawBadges()
    Ui.title("progress.title", true)     -- the tabs stand where the rule would
    drawTabs(Ui.RULE_Y)
    local list = Badges.LIST
    local rows = math.ceil(#list / COLS)
    Ui.card(CARD_X, GRID_Y - 4, CARD_W, rows * BADGE_H + 8)
    for i, id in ipairs(list) do
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        local x, y = CARD_X + col * BADGE_W, GRID_Y + row * BADGE_H
        local earned = Progress.data.badges[id] ~= nil
        local selected = (i == Prog.badge)
        if selected then
            Gfx.color(C.accent, 0.13)
            lg.rectangle("fill", x + 4, y + 1, BADGE_W - 8, BADGE_H - 2, 5, 5)
            Gfx.color(C.accent)
            lg.setLineWidth(1)
            lg.rectangle("line", x + 4, y + 1, BADGE_W - 8, BADGE_H - 2, 5, 5)
        end
        Ui.badge(id, earned, x + BADGE_W / 2, y + 24, 16)
        Gfx.color(selected and C.text or (earned and C.warn or C.dim), (earned or selected) and 1 or 0.8)
        for k, line in ipairs(wrapLines(Badges.name(id), 10, BADGE_W - 12, 2)) do
            Gfx.text(line, x + 6, y + 45 + (k - 1) * 12, 10, "center", BADGE_W - 12)
        end
    end

    -- The selected badge: medal, name, how to earn it and when it was.
    local id = list[Prog.badge]
    local at = Progress.data.badges[id]
    local top = GRID_Y + rows * BADGE_H + 12
    local bottom = 532
    Ui.card(CARD_X, top, CARD_W, bottom - top)
    Ui.badge(id, at ~= nil, 64, top + (bottom - top) / 2, 21)
    local status = T("progress.locked")
    if at ~= nil then
        local date = earnedDate(at)
        status = date and T("progress.earned_on", date) or T("progress.earned")
    end
    local sw = Gfx.width(status, 11)
    Gfx.color(at and C.good or C.line)
    Gfx.text(status, 444 - sw, top + 13, 11)
    Gfx.color(at and C.warn or C.text)
    Gfx.text(Gfx.fit(Badges.name(id), 15, 340 - sw - 12), 102, top + 9, 15)
    Gfx.color(C.dim)
    for k, line in ipairs(wrapLines(T("badge." .. id .. ".how"), 11, 342, 2)) do
        Gfx.text(line, 102, top + 33 + (k - 1) * 15, 11)
    end
    Ui.footer({ T("progress.help_badges") })
end

-- One statistic of the detail: caption, large value, optional grade cell
-- after the value and note under it.
local function stat(x, w, y, label, value, grade, note, color)
    caption(Gfx.fit(label, 10, w - 8), x, y)
    Gfx.color(color or C.text)
    Gfx.text(value, x, y + 14, 24)
    if grade ~= nil then Ui.grade(grade, x + Gfx.width(value, 24) + 8, y + 18, 22) end
    if note then
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(note, 10, w - 8), x, y + 46, 10)
    end
end

-- Level selector of the detail: three pills, the shown level lit, arrows
-- where another level can be reached.
local function drawLevels(y)
    local pw, gap = 92, 10
    local x0 = 240 - (3 * pw + 2 * gap) / 2
    for level = 1, 3 do
        local x = x0 + (level - 1) * (pw + gap)
        local on = (level == Prog.level)
        local n = #Progress.scores(Prog.drill, level, Prog.filter)
        if on then
            Gfx.color(C.accent, 0.14)
            lg.rectangle("fill", x, y, pw, 26, 5, 5)
        end
        lg.setLineWidth(1)
        Gfx.color(on and C.accent or C.line)
        lg.rectangle("line", x, y, pw, 26, 5, 5)
        Gfx.color(on and C.text or (n > 0 and C.dim or C.line))
        Gfx.text(Gfx.fit(T("drill.level_long", level), 12, pw - 8), x, y + 5, 12, "center", pw)
    end
    Gfx.color(Prog.level > 1 and C.accent or C.line)
    Gfx.text("<", x0 - 22, y + 3, 15)
    Gfx.color(Prog.level < 3 and C.accent or C.line)
    Gfx.text(">", x0 + 3 * pw + 2 * gap + 12, y + 3, 15)
end

local CURVE_Y, STATS_Y = 124, 350

local function drawDetail()
    local st = Prog.stats()
    local def = Drills.get(Prog.drill)
    Ui.titleText(T("drill." .. Prog.drill .. ".name"), true)
    Ui.centered(Gfx.fit(T("theme." .. def.theme) .. "   -   " .. T("progress.note", filterName()), 11, INNER_W),
        Ui.RULE_Y - 2, 11, C.dim)
    drawLevels(76)

    Ui.card(CARD_X, CURVE_Y - 14, CARD_W, 216)
    caption(T("progress.curve", CURVE_SCORES), INNER_X, CURVE_Y - 6)
    Ui.curve(st.scores, 64, CURVE_Y + 16, 368, 170)

    -- Attempts, best, usual, regularity; then the last ten attempts as marks.
    Ui.card(CARD_X, STATS_Y - 14, CARD_W, 124)
    local colW = INNER_W / 4
    local x = INNER_X
    stat(x, colW, STATS_Y, T("progress.attempts"), tostring(st.attempts))
    x = x + colW
    stat(x, colW, STATS_Y, T("progress.best"), st.best and tostring(st.best) or "-",
        st.best and Grading.grade(st.best) or nil)
    x = x + colW
    stat(x, colW, STATS_Y, T("progress.usual"), st.usual and tostring(st.usual) or "-",
        st.usual and Grading.grade(st.usual) or nil, not st.usual and T("progress.usual_pending") or nil)
    x = x + colW
    local reg = st.regularity
    stat(x, colW, STATS_Y, T("progress.regularity"), reg and (math.floor(reg * 100 + 0.5) .. "%") or "-", nil,
        T("progress.regularity_note"), reg and (reg >= 0.7 and C.good or (reg >= 0.4 and C.warn or C.bad)) or nil)

    local markY = STATS_Y + 80
    caption(T("progress.last_ten"), INNER_X, markY + 2)
    local all = Progress.scores(Prog.drill, Prog.level, Prog.filter)
    local first = math.max(1, #all - REGULARITY_SCORES + 1)
    local mx = INNER_X + INNER_W - REGULARITY_SCORES * 20 + 6
    for k = 1, REGULARITY_SCORES do
        local s = all[first + k - 1]
        local bx = mx + (k - 1) * 20
        lg.setLineWidth(1)
        if s == nil then
            Gfx.color(C.line, 0.6)
            lg.rectangle("line", bx, markY, 14, 14, 3, 3)
        elseif s >= 60 then
            Gfx.color(C.good, 0.9)
            lg.rectangle("fill", bx, markY, 14, 14, 3, 3)
        else
            Gfx.color(C.bad, 0.18)
            lg.rectangle("fill", bx, markY, 14, 14, 3, 3)
            Gfx.color(C.bad, 0.8)
            lg.rectangle("line", bx, markY, 14, 14, 3, 3)
        end
    end
    Ui.footer({ T("progress.help_detail") })
end

function Prog:draw()
    local L = Render.begin()
    Ui.page()
    if Prog.page == "badges" then drawBadges()
    elseif Prog.page == "detail" then drawDetail()
    else drawOverview() end
    Render.finish(L, {
        state = T("panel.state_progress"),
        lines = Recap.summary(),
        note = T("progress.note", filterName()),
    })
end

return Prog
