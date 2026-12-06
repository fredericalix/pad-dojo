-- Daily session scene: today's four blocks (warm-up, weak point, review,
-- exam) on an overview, then a summary once the exam is over.
-- Overview: the current block is highlighted; confirm starts it (or resumes
-- it where the player left), back returns home and keeps the plan. If the
-- plan to play is no longer the one on screen (an unstarted plan of an
-- earlier day, confirmed after midnight), confirm shows the new one
-- instead of starting anything. A drill block opens the drill scene for the
-- attempts left, each one advancing the plan as soon as it ends; the exam
-- opens free play in exam mode. Both come back here, so the rhythm is
-- overview, block, overview... summary.
-- Summary: the day's grade per block, the belts that changed, the badges
-- earned and the hits taken; confirm or back returns home. Opening the
-- scene again the same day shows the summary: one session per day.
-- enter args: summary (true: show the plan just finished, even when it
-- began on an earlier day).
local Audio = require("src.audio")
local Daily = require("src.daily")
local Drills = require("src.drills")
local Grading = require("src.grading")
local Badges = require("src.badges")
local Progress = require("src.progress")
local Recap = require("src.recap")
local Input = require("src.input")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")
local Gfx = require("src.gfx")

local T = I18n.t
local C = Gfx.C
local lg = love.graphics

local Scene = {
    music = "menu",
    page = "overview",      -- "overview" or "summary"
    plan = nil,
}

local BLOCKS = 4

local finished = Daily.isFinished

local function show(plan)
    Scene.plan = plan
    Scene.page = finished(plan) and "summary" or "overview"
end

function Scene:enter(args)
    args = args or {}
    if args.summary and Daily.finished() then
        show(Progress.data.daily)
    else
        show(Daily.current())
    end
end

----------------------------------------------------------------------------
-- Starting a block
----------------------------------------------------------------------------

local function startDrill(block)
    Scenes.switch("drill", {
        drill = block.drill, level = block.level, source = "daily",
        attempts = block.attempts - block.done, attemptsDone = block.done, returnTo = "daily",
        backLabel = "drill.back_session",
        onAttempt = function(payload, recorded)
            Daily.attemptDone(payload.hits, payload.score, type(recorded) == "table" and recorded.badges or nil)
        end,
        onDone = function() Scenes.switch("daily") end,
    })
end

local function startExam(block)
    Scenes.switch("freeplay", {
        exam = {
            mode = block.mode, level = block.level, seed = block.seed, duration = Daily.examSeconds(block),
            returnTo = "daily",
            onDone = function(result)
                Daily.examDone(result)
                Scenes.switch("daily", { summary = true })
            end,
        },
    })
end

local function startBlock()
    local plan = Daily.current()
    if plan ~= Scene.plan or finished(plan) then
        show(plan)
        return
    end
    local block = plan.blocks[plan.index]
    if block.kind == "drill" then startDrill(block) else startExam(block) end
end

----------------------------------------------------------------------------
-- Input
----------------------------------------------------------------------------

local function nav(cmd)
    if not cmd then return end
    Audio.ui(cmd)
    if Scene.page == "summary" then
        if cmd == "confirm" or cmd == "back" then Scenes.switch("home") end
    elseif cmd == "confirm" then
        startBlock()
    elseif cmd == "back" then
        Scenes.switch("home")
    end
end

function Scene:press(id, actions)
    nav(Nav.fromPress(id, actions))
end

function Scene:keypressed(key, scancode, isrepeat)
    if isrepeat then return end
    local cmd = Nav.fromKey(key)
    if cmd then nav(cmd) else Input.keypressed(scancode) end
end

----------------------------------------------------------------------------
-- Drawing helpers
----------------------------------------------------------------------------

local function caption(str, x, y, color)
    Gfx.color(color or C.dim)
    Gfx.text(str, x, y, 10)
end

local function kindLabel(i) return T("daily.kind." .. Daily.KINDS[i]) end

local function blockName(block)
    if block.kind == "exam" then return T("mode." .. block.mode) end
    return T("drill." .. block.drill .. ".name")
end

local function blockInfo(block)
    if block.kind == "exam" then
        return T("daily.exam_info", T("diff." .. block.level), Daily.examSeconds(block))
    end
    return T("daily.drill_info", block.level, block.attempts)
end

-- The day's grade of a block: the median of its scores, or the exam's score.
local function blockScore(block)
    if block.kind == "exam" then return block.score end
    return Daily.median(block.scores)
end

local function isDone(plan, i)
    local block = plan.blocks[i]
    if block.kind == "exam" then return block.done == true end
    return block.done >= block.attempts
end

-- A check mark in the current colour and line width, centred on (cx, cy).
local function check(cx, cy, s)
    lg.line(cx - s, cy, cx - s * 0.3, cy + s * 0.7, cx + s, cy - s * 0.7)
end

-- The step marker of a block: a filled disc with a check when done, a lit
-- ring with the block's number when current, a dim ring otherwise.
local function marker(i, state, cx, cy)
    local r = 13
    if state == "done" then
        Gfx.color(C.good, 0.18)
        lg.circle("fill", cx, cy, r + 4)
        Gfx.color(C.good)
        lg.circle("fill", cx, cy, r)
        lg.setLineWidth(2.5)
        Gfx.color(C.bg)
        check(cx, cy, 5.5)
        lg.setLineWidth(1)
        return
    end
    local current = (state == "current")
    Gfx.color(C.panel)
    lg.circle("fill", cx, cy, r)
    lg.setLineWidth(current and 2 or 1)
    Gfx.color(current and C.accent or C.line)
    lg.circle("line", cx, cy, r)
    lg.setLineWidth(1)
    Gfx.color(current and C.text or C.dim)
    local th = Gfx.font(13):getHeight() / Gfx.scale
    Gfx.text(tostring(i), cx - r, cy - th / 2, 13, "center", 2 * r)
end

-- Small discs for the attempts of a drill block: filled when done.
local function pips(block, right, y)
    for k = 1, block.attempts do
        local x = right - (block.attempts - k) * 14 - 5
        if k <= block.done then
            Gfx.color(C.accent)
            lg.circle("fill", x, y, 4.5)
        else
            lg.setLineWidth(1)
            Gfx.color(C.line)
            lg.circle("line", x, y, 4)
        end
    end
end

----------------------------------------------------------------------------
-- Overview
----------------------------------------------------------------------------

local CARD_X, CARD_W = Ui.CARD_X, Ui.CARD_W
local CARD_Y, ROW_H = Ui.TOP_SUB, 64     -- three-line rows: kind, name, details
local MARK_X = 70

local function drawBlock(plan, i, y)
    local block = plan.blocks[i]
    local current = (i == plan.index)
    local done = isDone(plan, i)
    local state = done and "done" or (current and "current" or "todo")
    if current then Ui.band(CARD_X + 8, y, CARD_W - 16, ROW_H) end
    local cy = y + ROW_H / 2
    marker(i, state, MARK_X, cy)

    -- State on the right: grade of the day, attempts, or "to do".
    local right = CARD_X + CARD_W - 22
    local reserve
    if done then
        Ui.scoreGrade(blockScore(block), right - 30, cy - 15, 30)
        Gfx.color(C.good)
        local label = T("daily.state.done")
        Gfx.text(label, right - 40 - Gfx.width(label, 12), cy - 8, 12)
        reserve = 44 + Gfx.width(label, 12)
    elseif current and block.kind == "drill" then
        local label = T("daily.state.attempt", block.done + 1, block.attempts)
        Gfx.color(C.accent)
        Gfx.text(label, right - Gfx.width(label, 12), cy - 15, 12)
        pips(block, right, cy + 9)
        reserve = Gfx.width(label, 12)
    else
        local label = T(current and "daily.state.next" or "daily.state.todo")
        Gfx.color(current and C.accent or C.dim)
        Gfx.text(label, right - Gfx.width(label, 12), cy - 8, 12)
        reserve = Gfx.width(label, 12)
    end

    local tx = MARK_X + 26
    local room = right - reserve - 14 - tx
    caption(Gfx.fit(kindLabel(i), 10, room), tx, y + 9, current and C.accent or (done and C.good or C.dim))
    Gfx.color((current or done) and C.text or C.dim)
    Gfx.text(Gfx.fit(blockName(block), 16, room), tx, y + 22, 16)
    Gfx.color(C.dim, current and 1 or 0.8)
    Gfx.text(Gfx.fit(blockInfo(block), 11, room), tx, y + 43, 11)
end

local function drawOverview(plan)
    Ui.title("daily.title")
    Ui.subtitle(T("daily.progress", math.min(plan.index, BLOCKS), BLOCKS))
    Ui.card(CARD_X, CARD_Y, CARD_W, BLOCKS * ROW_H + 16)
    -- The thread between the step markers.
    Gfx.color(C.line, 0.7)
    lg.rectangle("fill", MARK_X - 0.5, CARD_Y + 8 + ROW_H / 2, 1, (BLOCKS - 1) * ROW_H)
    for i = 1, BLOCKS do
        drawBlock(plan, i, CARD_Y + 8 + (i - 1) * ROW_H)
    end

    -- What the current block is about, in a card as in the drill library.
    local block = plan.blocks[plan.index]
    local what, info
    if block.kind == "drill" then
        local def = Drills.get(block.drill)
        what = T("drill." .. block.drill .. ".what")
        info = T("drill.level_info", block.level, def.duration[block.level])
    else
        what = T("daily.exam_what", T("mode." .. block.mode), Daily.examSeconds(block))
        info = T(block.mode == "waves" and "exam.formula_waves" or "exam.formula_session")
    end
    local textW = CARD_W - 32
    local h = Gfx.textHeight(what, 13, textW)
    local y = CARD_Y + BLOCKS * ROW_H + 16 + 14
    Ui.card(CARD_X, y, CARD_W, h + 50)
    Gfx.color(C.text)
    Gfx.text(what, CARD_X + 16, y + 14, 13, "left", textW)
    Gfx.color(C.dim)
    Gfx.text(Gfx.fit(info, 11, textW), CARD_X + 16, y + h + 22, 11)
    -- Resuming: the current block already has attempts done.
    local resume = block.kind == "drill" and block.done > 0
    Ui.centered(Gfx.fit(T(resume and "daily.go_resume" or "daily.go_start"), 15, 420),
        y + h + 50 + 20, 15, C.accent)
    Ui.footer({ T("daily.help_back") })
end

----------------------------------------------------------------------------
-- Summary
----------------------------------------------------------------------------

local SUM_X, SUM_W = Ui.CARD_X, Ui.CARD_W
local IN_X, IN_W = Ui.MARGIN, Ui.CARD_W - 16

local function drawGrades(plan, top)
    local rowH = 32
    Ui.card(SUM_X, top, SUM_W, 26 + BLOCKS * rowH)
    caption(T("daily.grades"), IN_X, top + 8)
    for i, block in ipairs(plan.blocks) do
        local y = top + 22 + (i - 1) * rowH
        local cy = y + rowH / 2
        if i > 1 then
            Gfx.color(C.line, 0.5)
            lg.rectangle("fill", IN_X, y, IN_W, 1)
        end
        local score = blockScore(block)
        Ui.scoreGrade(score, IN_X + IN_W - 24, cy - 12, 24)
        -- The scores behind the grade.
        local detail
        if block.kind == "exam" then
            detail = score and T("daily.exam_score", score) or "-"
        else
            local parts = {}
            for _, s in ipairs(block.scores) do parts[#parts + 1] = tostring(s) end
            detail = (#parts > 0) and table.concat(parts, "  ") or "-"
        end
        local dw = Gfx.width(detail, 12)
        Gfx.color(C.dim)
        Gfx.text(detail, IN_X + IN_W - 36 - dw, cy - 8, 12)
        caption(Gfx.fit(kindLabel(i), 10, 96), IN_X, cy - 6, C.accent)
        Gfx.color(C.text)
        Gfx.text(Gfx.fit(blockName(block), 13, IN_W - 152 - dw), IN_X + 104, cy - 9, 13)
    end
    return top + 26 + BLOCKS * rowH
end

-- Belts that changed between the start and the end of the session.
local function beltChanges(plan)
    local from, to = plan.belts or {}, plan.endBelts or {}
    local out = {}
    local keys = { "overall" }
    for _, theme in ipairs(Drills.THEMES) do keys[#keys + 1] = theme end
    for _, key in ipairs(keys) do
        local a, b = from[key], to[key]
        if type(a) == "number" and type(b) == "number" and a ~= b then
            out[#out + 1] = { key = key, from = a, to = b }
        end
    end
    return out
end

local function arrow(x, y)
    lg.setLineWidth(1.5)
    lg.line(x, y, x + 12, y)
    lg.line(x + 8, y - 3.5, x + 12, y, x + 8, y + 3.5)
    lg.setLineWidth(1)
end

-- Up to three changes: one per line, with the new belt's name; more: two
-- columns of chips only.
local function drawBelts(plan, top)
    local changes = beltChanges(plan)
    local rowH = 24
    local wide = #changes <= 3
    local rows = math.max(1, wide and #changes or math.ceil(#changes / 2))
    local h = 26 + rows * rowH
    Ui.card(SUM_X, top, SUM_W, h)
    caption(T("daily.belts"), IN_X, top + 8)
    if #changes == 0 then
        Gfx.color(C.dim)
        Gfx.text(T("daily.no_belt"), IN_X, top + 26, 12)
        return top + h
    end
    local colW = wide and IN_W or IN_W / 2
    local labelW = wide and 190 or colW - 92
    for k, change in ipairs(changes) do
        local x = IN_X + (wide and 0 or ((k - 1) % 2) * colW)
        local y = top + 24 + (wide and (k - 1) or math.floor((k - 1) / 2)) * rowH
        local label = (change.key == "overall") and T("daily.overall") or T("theme." .. change.key)
        Gfx.color(C.text)
        Gfx.text(Gfx.fit(label, 12, labelW), x, y + 1, 12)
        local bx = x + labelW + 8
        Ui.belt(change.from, bx, y + 4)
        Gfx.color(change.to > change.from and C.good or C.warn)
        arrow(bx + Ui.BELT_W + 5, y + 9)
        Ui.belt(change.to, bx + Ui.BELT_W + 22, y + 4)
        if wide then
            Gfx.color(Ui.beltTint(change.to))
            Gfx.text(Gfx.fit(T("belt." .. Grading.BELTS[Ui.beltIndex(change.to)]), 12, IN_X + IN_W - bx - 84),
                bx + 2 * Ui.BELT_W + 32, y + 1, 12)
        end
    end
    return top + h
end

local BADGE_ROWS = 3

local function drawBadges(plan, top)
    local ids = plan.badges or {}
    local rowH = 26
    local shown = math.min(#ids, 2 * BADGE_ROWS)
    local rows = math.max(1, math.ceil(shown / 2))
    local h = 26 + rows * rowH
    Ui.card(SUM_X, top, SUM_W, h)
    caption(T("daily.badges"), IN_X, top + 8)
    if #ids == 0 then
        Gfx.color(C.dim)
        Gfx.text(T("daily.no_badge"), IN_X, top + 26, 12)
        return top + h
    end
    local colW = IN_W / 2
    for k = 1, shown do
        local id = ids[k]
        local x = IN_X + ((k - 1) % 2) * colW
        local y = top + 24 + math.floor((k - 1) / 2) * rowH
        Ui.badge(id, true, x + 10, y + 10, 9)
        local more = (k == shown and #ids > shown) and T("badge.more", #ids - shown) or nil
        local nameW = colW - 32 - (more and Gfx.width(more, 11) + 6 or 0)
        Gfx.color(C.warn)
        Gfx.text(Gfx.fit(Badges.name(id), 12, nameW), x + 26, y + 2, 12)
        if more then
            Gfx.color(C.dim)
            Gfx.text(more, x + colW - 6 - Gfx.width(more, 11), y + 3, 11)
        end
    end
    return top + h
end

local function drawSummary(plan)
    Ui.title("daily.summary_title")
    Ui.subtitle(T("daily.summary_date", plan.date))
    local y = drawGrades(plan, Ui.TOP_SUB)
    y = drawBelts(plan, y + 10)
    y = drawBadges(plan, y + 10)
    local hits = plan.hits or 0
    Ui.centered(T("daily.hits", hits), y + 14, 14, hits == 0 and C.good or C.text)
    if plan.date == Progress.today() then
        Ui.centered(T("daily.tomorrow"), y + 36, 11, C.dim)
    end
    Ui.footer({ T("daily.help_summary") })
end

----------------------------------------------------------------------------
-- Frame
----------------------------------------------------------------------------

local function panelLines(plan)
    return {
        { T("daily.panel_block"), math.min(plan.index, BLOCKS) .. " / " .. BLOCKS, finished(plan) and C.good or C.accent },
        { T("daily.panel_hits"), tostring(plan.hits or 0), (plan.hits or 0) > 0 and C.warn or C.good },
        { T("progress.today"), T("progress.minutes", Recap.minutes(Progress.todaySeconds())) },
        { T("progress.streak"), tostring(Progress.streak()) },
    }
end

function Scene:draw()
    local plan = Scene.plan
    local L = Render.begin()
    Ui.page()
    if Scene.page == "summary" then drawSummary(plan) else drawOverview(plan) end
    Render.finish(L, {
        state = T(finished(plan) and "daily.state_done" or "panel.state_daily"),
        stateColor = finished(plan) and C.good or nil,
        lines = panelLines(plan),
        note = T("daily.summary_date", plan.date),
    })
end

return Scene
