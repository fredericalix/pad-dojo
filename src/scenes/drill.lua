-- Drill scene: one drill at one level, practised in phases:
--   "tutorial"   card: the technique's name and three short lines
--   "demo"       the ghost ship plays the drill (autopilot) for up to 15 s
--   "countdown"  3, 2, 1 over the frozen playfield
--   "run"        the attempt, from live inputs
--   "result"     score, grade, measures, advice and what to do next
--   "paused"     pause list over "demo", "countdown" or "run"
-- enter args: drill (id), level (1..3), source ("free" or "daily"),
-- attempts (n or nil), onDone (function(results), attempts mode only),
-- onAttempt (function(payload, recorded), called after Drill.onAttempt for
-- every finished attempt, with what that hook returned), attemptsDone
-- (attempts of the same series made before this visit: the header counts
-- from there), tutorial (false: never show the card), returnTo (scene to
-- leave to, default "drills"), backLabel (attempts mode: i18n key of the row
-- that leaves between two attempts, default "drill.back").
-- The demonstration and the run are two games with the same drill and level.
-- A fixed-seed drill uses its level's seed for both: the ghost shows the very
-- layout the player is about to face. A drill with randomSeed numbers each
-- run from the attempts recorded for the drill when the run is prepared
-- (count + 1), so a recorded layout never comes back, across visits and
-- launches (a run abandoned without a record may be dealt again); its
-- demonstration uses seed number 0, which no run uses.
local Audio = require("src.audio")
local Drills = require("src.drills")
local Game = require("src.game")
local Grading = require("src.grading")
local Profiles = require("src.profiles")
local Actions = require("src.actions")
local Progress = require("src.progress")
local Library = require("src.scenes.drills")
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

local FW, FH = Game.W, Game.H
local DEMO_TICKS = 900      -- longest demonstration
local COUNT_FROM, COUNT_STEP = 3, 40
local RESULT_GUARD = 30     -- ticks during which the result card ignores input

local Drill = {
    -- function(payload), called when an attempt reaches the result card with
    -- { drill, level, score, metrics, hits, source, ticks }. Set by progress
    -- tracking; a paused-then-quit or retried attempt never calls it. May
    -- return the recorded attempt: its `badges` (ids) go on the result card.
    onAttempt = nil,
    phase = nil,
    game = nil,     -- the game on screen: demoGame during the demo, else runGame
    music = "drill",
}

-- The music is lowered while the drill is paused.
function Drill:musicQuiet() return self.phase == "paused" end

local PAUSABLE = { demo = true, countdown = true, run = true }

local demoInput = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
local runInput = { dx = 0, dy = 0, fire = false, focus = false }
local still = { dx = 0, dy = 0, fire = false, focus = false }

----------------------------------------------------------------------------
-- Phases
----------------------------------------------------------------------------

local function setPhase(phase)
    Drill.phase, Drill.phaseTick = phase, 0
end

-- Fresh demonstration and run games for the next run.
local function prepare()
    local def, level = Drill.def, Drill.level
    Drill.demoGame = Game.new()
    Drill.demoGame:configureDrill(def, level, Drills.seed(def, level, 0))
    Drill.runGame = Game.new()
    Drill.runGame:configureDrill(def, level, Drills.seed(def, level, Progress.count(def.id) + 1))
    Drill.runGame.autoFire = Drill.autoFire
    Drill.demoGame.onSound, Drill.runGame.onSound = Audio.play, Audio.play
    Drill.game = Drill.runGame
end

local function startDemo()
    Progress.sawTutorial(Drill.def.id)
    Drill.demoGame:start()
    Drill.game = Drill.demoGame
    setPhase("demo")
end

-- The run is started at once so that its first layout shows while counting
-- down; it is only stepped once the countdown is over.
local function startCountdown()
    Drill.runGame:start()
    Drill.game = Drill.runGame
    setPhase("countdown")
end

-- A new attempt (a drill with randomSeed gets a new layout once the last
-- one is recorded), from the tutorial card or straight from the countdown.
local function newAttempt(tutorial)
    prepare()
    if tutorial then setPhase("tutorial") else startCountdown() end
end

local function exit()
    Scenes.switch(Drill.args.returnTo or "drills")
end

local function pause()
    if not PAUSABLE[Drill.phase] then return end
    Drill.pausedFrom, Drill.phase = Drill.phase, "paused"
    Audio.play("back")
    Drill.pauseList.index = 1
end

-- Back to the paused phase where it was (the countdown keeps its count).
local function resume()
    Drill.phase = Drill.pausedFrom
end

-- Attempts mode: hands every attempt of this visit to the caller, once.
local function handOver()
    if Drill.handedOver then return end
    Drill.handedOver = true
    if Drill.args.onDone then Drill.args.onDone(Drill.results) else exit() end
end

----------------------------------------------------------------------------
-- Lists: pause and result card
----------------------------------------------------------------------------

-- The pause list also sets the two sound levels, without leaving the drill.
Drill.pauseList = Ui.List.new({
    { id = "drill.resume", action = function() resume() end },
    { id = "drill.retry", action = function() newAttempt(false) end },
    {
        id = "settings.sfx", adjust = true,
        value = function() return T("volume." .. Profiles.data.settings.sfx) end,
        action = function(dir) Actions.cycleSfx(dir or 1) end,
    },
    {
        id = "settings.music", adjust = true,
        value = function() return T("volume." .. Profiles.data.settings.music) end,
        action = function(dir) Actions.cycleMusic(dir or 1) end,
    },
    { id = "drill.quit", action = function() exit() end },
})

local ROWS = {
    retry = { id = "drill.retry", action = function() newAttempt(false) end },
    nextLevel = {
        id = "drill.next_level",
        action = function()
            Drill.level = Drill.level + 1
            Library.setLevel(Drill.def.id, Drill.level)
            newAttempt(false)
        end,
    },
    nextAttempt = { id = "drill.next_attempt", action = function() newAttempt(false) end },
    continue = { id = "drill.continue", action = function() handOver() end },
    tutorial = { id = "drill.replay_tutorial", action = function() newAttempt(true) end },
    back = { id = "drill.back", action = function() exit() end },
}

-- True on the result card of the last attempt of a series (attempts mode).
local function lastOfSeries()
    return Drill.attempts ~= nil and #Drill.results >= Drill.attempts
end

-- Free mode loops (retry, next level, tutorial, back); attempts mode leads
-- through the n attempts (or leaves between two of them, without handing
-- over: the caller has every attempt already), then only hands over.
local function resultList()
    local items
    if Drill.attempts then
        if lastOfSeries() then
            items = { ROWS.continue }
        else
            items = { ROWS.nextAttempt, ROWS.tutorial,
                { id = Drill.args.backLabel or "drill.back", action = function() exit() end } }
        end
    else
        items = { ROWS.retry }
        if Drill.level < 3 then items[#items + 1] = ROWS.nextLevel end
        items[#items + 1] = ROWS.tutorial
        items[#items + 1] = ROWS.back
    end
    return Ui.List.new(items)
end

local function finishAttempt()
    local g = Drill.runGame
    local r = g.result
    local payload = {
        drill = r.drill, level = r.level, score = r.score, metrics = r.metrics, hits = r.hits,
        source = Drill.source, ticks = g.total,
    }
    Drill.results[#Drill.results + 1] = payload
    -- The usual score and the best before this attempt, for the active layout.
    local profile = Profiles.data.active
    local best = Progress.best(r.drill, r.level, profile)
    Drill.last = {
        score = r.score, metrics = r.metrics,
        grade = Grading.grade(r.score),
        advice = Drill.def.advice(r.metrics, r.level),
        usual = Progress.usual(r.drill, r.level, profile),
        newBest = best ~= nil and r.score > best,
    }
    Drill.resultList = resultList()
    setPhase("result")
    local recorded
    if Drill.onAttempt then
        recorded = Drill.onAttempt(payload)
        Drill.last.badges = type(recorded) == "table" and recorded.badges or nil
    end
    local earned = Drill.last.badges
    Audio.play((earned and #earned > 0) and "badge" or "result")
    if Drill.args.onAttempt then Drill.args.onAttempt(payload, recorded) end
end

----------------------------------------------------------------------------
-- Input
----------------------------------------------------------------------------

-- Menu commands from Nav; the running phases only take confirm (skip the
-- demonstration) and are paused by the caller.
local function command(cmd)
    local phase = Drill.phase
    if not cmd then return end
    -- A press meant for the end of the run must not pick a row.
    if phase == "result" and Drill.phaseTick < RESULT_GUARD then return end
    Audio.ui(cmd)
    if phase == "tutorial" then
        if cmd == "confirm" then startDemo()
        elseif cmd == "back" then exit() end
    elseif phase == "demo" then
        if cmd == "confirm" then startCountdown() end
    elseif phase == "paused" then
        if cmd == "back" then resume() else Drill.pauseList:nav(cmd) end
    elseif phase == "result" then
        if cmd == "back" then
            if not lastOfSeries() then exit() end
        else
            Drill.resultList:nav(cmd)
        end
    end
end

function Drill:press(id, actions)
    local has = {}
    for _, a in ipairs(actions) do has[a] = true end
    if PAUSABLE[self.phase] then
        if has.pause then
            pause()
        elseif self.phase == "run" then
            if has.bomb then self.runGame.bombRequested = true end
            if has.auto then
                self.autoFire = not self.autoFire
                self.runGame.autoFire = self.autoFire
            end
        elseif self.phase == "demo" and Nav.fromPress(id, actions) == "confirm" then
            command("confirm")
        end
        return
    end
    command(Nav.fromPress(id, actions))
end

function Drill:keypressed(key, scancode, isrepeat)
    if isrepeat then return end
    local cmd = Nav.fromKey(key)
    if cmd == "back" and PAUSABLE[self.phase] then
        pause()
    elseif cmd then
        command(cmd)
    else
        Input.keypressed(scancode)
    end
end

-- Unplugging the gamepad or leaving the window pauses (main.lua shows the notice).
function Drill:padChanged(connected)
    if not connected then pause() end
end

function Drill:focusLost()
    pause()
end

----------------------------------------------------------------------------
-- Scene entry and fixed step
----------------------------------------------------------------------------

function Drill:enter(args)
    args = args or {}
    local def = args.drill and Drills.get(args.drill)
    assert(def, "drill: unknown drill: " .. tostring(args.drill))
    local level = args.level or 1
    assert(level == 1 or level == 2 or level == 3, "drill: level must be 1, 2 or 3: " .. tostring(level))
    self.args, self.def, self.level = args, def, level
    self.source = args.source or "free"
    self.attempts = args.attempts
    self.results = {}
    self.clock = 0
    self.autoFire = false
    self.pausedFrom, self.last = nil, nil
    self.handedOver = false
    newAttempt(args.tutorial ~= false and not Progress.hasSeen(def.id))
end

function Drill:step()
    self.clock = self.clock + 1
    local phase = self.phase
    if phase == "paused" or phase == "tutorial" then return end
    self.phaseTick = self.phaseTick + 1
    if phase == "demo" then
        local g, inp = self.demoGame, demoInput
        inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
        self.def.pilot(g, g.drill.state, inp)
        if inp.bomb then g.bombRequested = true end
        g:step(inp)
        if self.phaseTick >= DEMO_TICKS or g.phase == "done" then startCountdown() end
    elseif phase == "countdown" then
        if self.phaseTick >= COUNT_FROM * COUNT_STEP then
            setPhase("run")
            Audio.play("go")
        elseif (self.phaseTick - 1) % COUNT_STEP == 0 then
            Audio.play("count")
        end
    elseif phase == "run" then
        local g, inp = self.runGame, runInput
        inp.dx, inp.dy = Input.direction()
        inp.fire = Input.isDown("fire")
        inp.focus = Input.isDown("focus")
        g:step(inp)
        if g.phase == "done" then finishAttempt() end
    elseif phase == "result" then
        self.runGame:step(still)    -- the last effects fade out
    end
end

----------------------------------------------------------------------------
-- Drawing (playfield coordinates)
----------------------------------------------------------------------------

local function dim(alpha)
    lg.setColor(0, 0, 0, alpha)
    lg.rectangle("fill", 0, 0, FW, FH)
end

local function drillName()
    return T("drill." .. Drill.def.id .. ".name")
end

-- Measure value as shown: integers as they are, others with one decimal.
local function format(v)
    if type(v) ~= "number" then return tostring(v) end
    if v == math.floor(v) then return tostring(v) end
    return string.format("%.1f", v)
end

-- Ticks left on the game's clock: the demonstration stops at DEMO_TICKS.
local function ticksLeft(g)
    local total = g.total
    if g == Drill.demoGame then total = math.min(total, DEMO_TICKS) end
    return math.max(0, total - g.tick), total
end

local function drawField(under)
    local g, def = Drill.game, Drill.def
    local opts = { ghost = (g == Drill.demoGame) }
    local state = g.drill.state
    if def.draw and state then
        opts.overlay = function() def.draw(g, state, Drill.clock) end
    end
    Render.field(g, Drill.clock, opts)
    if under == "demo" or under == "run" then
        local left, total = ticksLeft(g)
        Gfx.color(C.line)
        lg.rectangle("fill", 0, 0, FW, 4)
        Gfx.color(under == "demo" and C.diamond or C.accent)
        lg.rectangle("fill", 0, 0, FW * (1 - left / total), 4)
    end
end

-- Tutorial sections: a coloured caption over the text, laid out one under
-- the other with even gaps.
local SECTION_X, SECTION_W, SECTION_GAP = 64, 352, 16
local SECTIONS = {
    { "drill.what_title", "what", C.accent }, { "drill.when_title", "when", C.accent },
    { "drill.mistake_title", "mistake", C.warn },
}

local function sectionHeight(text)
    return 17 + Gfx.textHeight(text, 14, SECTION_W)
end

-- Draws one section from `y`; returns the y after it.
local function section(captionKey, text, y, color)
    Gfx.color(color)
    Gfx.text(T(captionKey), SECTION_X, y, 11)
    Gfx.color(C.text)
    Gfx.text(text, SECTION_X, y + 17, 14, "left", SECTION_W)
    return y + sectionHeight(text)
end

-- Key help at the bottom of a card, under a thin rule: the page footer
-- would sit on the ship.
local function cardHelp(lines, y, x, w)
    Gfx.color(C.line, 0.8)
    lg.rectangle("fill", x + 24, y - 10, w - 48, 1)
    for i, line in ipairs(lines) do
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(line, 11, w - 16), x, y + (i - 1) * 16, 11, "center", w)
    end
end

-- The card keeps clear of the ship (its top is at y 535): a long text moves
-- the card up rather than down.
local TUTORIAL_TOP, TUTORIAL_BOTTOM = 76, 516

local function drawTutorial()
    local id = Drill.def.id
    local texts, body = {}, 0
    for i, sec in ipairs(SECTIONS) do
        texts[i] = T("drill." .. id .. "." .. sec[2])
        body = body + sectionHeight(texts[i])
    end
    body = body + (#SECTIONS - 1) * SECTION_GAP
    local height = 120 + body + 24 + 54
    local top = math.min(TUTORIAL_TOP, TUTORIAL_BOTTOM - height)
    dim(0.62)
    Ui.card(36, top, 408, height)
    Ui.centered(T("theme." .. Drill.def.theme), top + 18, 12, C.accent)
    Ui.centered(Gfx.fit(drillName(), 26, 380), top + 36, 26, C.text)
    Ui.centered(T("drill.level_info", Drill.level, Drill.runGame.duration), top + 74, 12, C.dim)
    Gfx.color(C.accent)
    lg.rectangle("fill", FW / 2 - 24, top + 100, 48, 2)
    local y = top + 120
    for i, sec in ipairs(SECTIONS) do
        y = section(sec[1], texts[i], y, sec[3]) + SECTION_GAP
    end
    cardHelp({ T("drill.help_tutorial"), T("drill.help_back") }, top + height - 46, 36, 408)
end

-- A thin translucent strip along the bottom edge: the cues of the drills
-- (emitters, warning lines) live at the top and must stay visible. The
-- panel shows the phase and the pause key.
local STRIP_H = 20
local function drawDemo()
    local y = FH - STRIP_H
    lg.setColor(0, 0, 0, 0.35)
    lg.rectangle("fill", 0, y, FW, STRIP_H)
    Gfx.color(C.diamond, 0.9)
    Gfx.text(T("drill.demo_title"), 10, y + 4, 11)
    Gfx.color(C.dim, 0.9)
    Gfx.text(T("drill.demo_skip"), 10, y + 4, 11, "right", FW - 20)
end

local function drawCountdown()
    local n = COUNT_FROM - math.floor(Drill.phaseTick / COUNT_STEP)
    local k = (Drill.phaseTick % COUNT_STEP) / COUNT_STEP
    lg.setColor(0, 0, 0, 0.45)
    lg.rectangle("fill", 0, 176, FW, 188)
    Ui.centered(T("drill.your_turn"), 196, 16, C.accent)
    -- Each number stays bright, then fades just before the next one.
    Gfx.color(C.text, 1 - 0.7 * math.max(0, (k - 0.6) / 0.4))
    Gfx.text(tostring(math.max(1, n)), 0, 222, 96, "center", FW)
    Ui.centered(drillName() .. "  -  " .. T("drill.level", Drill.level), 336, 12, C.dim)
end

-- New badges: one line each, with the badge's medal.
local BADGE_LINES, BADGE_H = 3, 22
local ADVICE_W = 336

-- The score shown on the result card: it counts up as the card appears.
function Drill.shownScore()
    if not Drill.last then return nil end
    return Ui.countUp(Drill.last.score, Drill.phase == "result" and Drill.phaseTick or Ui.SCORE_COUNT)
end

local function drawResult()
    local last, def = Drill.last, Drill.def
    dim(0.66)
    local shown = def.shown
    local rows = #Drill.resultList.items
    -- Under the score: the difference with the usual score, once it exists.
    local versus = last.usual and T("result.vs_usual", string.format("%+d", last.score - last.usual), last.usual)
    -- New badges: a line each (three at most, "+N" on the last), under the advice.
    local badges = last.badges or {}
    local badgeLines = math.min(#badges, BADGE_LINES)
    local advice = T(last.advice)
    -- Two lines are kept for the advice (a third one pushes what follows).
    local adviceH = math.max(2, #Gfx.wrap(advice, 13, ADVICE_W)) * Gfx.lineHeight(13) + 10
    local rowH = Ui.ROW_H
    local top = 60
    local measuresY = top + 136 + (versus and 18 or 0)
    -- The last card of a series only continues: one help line.
    local help = lastOfSeries() and { T("ui.help_home") } or { T("drill.help_select"), T("ui.help_back") }
    local height = measuresY - top + #shown * 26 + 12 + adviceH + (badgeLines > 0 and badgeLines * BADGE_H + 6 or 0)
        + rows * rowH + 18 + 16 * #help + 8
    -- A tall card moves up rather than off the screen.
    if top + height > FH - 12 then
        top = FH - 12 - height
        measuresY = top + 136 + (versus and 18 or 0)
    end
    local adviceY = measuresY + #shown * 26 + 12
    local badgesY = adviceY + adviceH
    local rowsY = badgesY + (badgeLines > 0 and badgeLines * BADGE_H + 6 or 0)
    local helpY = rowsY + rows * rowH + 18
    local bottom = helpY + #help * 16 + 8
    Ui.card(36, top, 408, bottom - top)

    -- Header: drill, level and, in attempts mode, the attempt number.
    local header = drillName() .. "  -  " .. T("drill.level_long", Drill.level)
    if Drill.attempts then
        local before = Drill.args.attemptsDone or 0
        header = header .. "  -  " .. T("drill.attempt_of", before + #Drill.results, before + Drill.attempts)
    end
    Ui.centered(Gfx.fit(header, 13, 380), top + 16, 13, C.dim)

    -- Score and grade side by side.
    Gfx.color(C.dim)
    Gfx.text(T("drill.score"), 76, top + 44, 11)
    Gfx.text(T("drill.grade"), 300, top + 44, 11, "center", 96)
    if last.newBest then
        Gfx.color(C.good)
        Gfx.text(Gfx.fit(T("result.best"), 11, 140), 76 + Gfx.width(T("drill.score"), 11) + 12, top + 44, 11)
    end
    Gfx.color(C.text)
    Gfx.text(tostring(Drill.shownScore()), 72, top + 56, 56)
    if versus then
        local diff = last.score - last.usual
        Gfx.color(diff > 0 and C.good or (diff < 0 and C.warn or C.dim))
        Gfx.text(Gfx.fit(versus, 12, 224), 76, top + 126, 12)
    end
    Ui.gradeReveal(last.grade, 348, top + 92, 60, Drill.phaseTick)

    Gfx.color(C.line, 0.8)
    lg.rectangle("fill", 64, measuresY - 10, FW - 128, 1)
    for i, key in ipairs(shown) do
        local y = measuresY + (i - 1) * 26
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(T("measure." .. key), 14, 250), 72, y, 14)
        Gfx.color(C.text)
        Gfx.text(format(last.metrics[key]), 300, y - 1, 16, "right", 108)
    end

    Gfx.color(C.warn)
    Gfx.text(advice, 72, adviceY, 13, "left", ADVICE_W)

    for i = 1, badgeLines do
        local y = badgesY + (i - 1) * BADGE_H
        local id = badges[i]
        Ui.badge(id, true, 84, y + 8, 8)
        local more = (i == BADGE_LINES and #badges > BADGE_LINES) and T("badge.more", #badges - BADGE_LINES) or nil
        Gfx.color(C.text)
        Gfx.text(Gfx.fit(T("badge." .. id .. ".name"), 13, more and 240 or 290), 100, y, 13)
        if more then
            Gfx.color(C.dim)
            Gfx.text(more, 100, y + 1, 12, "right", 308)
        end
    end

    Drill.resultList:draw(44, rowsY, 392, rowH)
    cardHelp(help, helpY, 36, 408)
end

local function drawPause()
    dim(0.72)
    local rows, rowH = #Drill.pauseList.items, Ui.ROW_H
    Ui.card(60, 196, 360, rows * rowH + 116)
    Ui.centered(T("pause.title"), 212, Ui.TITLE_SIZE, C.accent)
    Drill.pauseList:draw(68, 256, 344, rowH)
    cardHelp({ T("pause.help1"), T("pause.help2") }, 256 + rows * rowH + 18, 60, 360)
end

----------------------------------------------------------------------------
-- Panel: phase, drill and level, live measures, the ghost's inputs
----------------------------------------------------------------------------

local PHASE_COLOR = {
    tutorial = C.accent, demo = C.diamond, countdown = C.warn, run = C.good, paused = C.warn, result = C.accent,
}

local function ghostDown(action)
    local i = demoInput
    if action == "left" then return i.dx < 0 end
    if action == "right" then return i.dx > 0 end
    if action == "up" then return i.dy < 0 end
    if action == "down" then return i.dy > 0 end
    return i[action] == true
end

local function ghostDirection() return demoInput.dx, demoInput.dy end

local function panelModel(under)
    local g, def = Drill.game, Drill.def
    local state = g.drill.state
    local metrics = state and def.metrics(g, state)
    local lines = { { drillName(), T("drill.level", Drill.level), C.accent } }
    for _, key in ipairs(def.shown) do
        if #lines >= 4 then break end
        lines[#lines + 1] = { T("measure." .. key), metrics and format(metrics[key]) or "-" }
    end
    local model = {
        state = T("drill.state." .. Drill.phase), stateColor = PHASE_COLOR[Drill.phase],
        note = T("panel.drill_note", g.duration, g.seed),
        noteShort = T("panel.drill_note_short", g.duration, g.seed),
        lines = lines,
    }
    if PAUSABLE[under] then
        local ticks = ticksLeft(g)
        local seconds = math.floor(ticks / 60)
        model.clock = string.format("%d:%02d.%d", math.floor(seconds / 60), seconds % 60, math.floor(ticks % 60 / 6))
        model.help = { T("drill.panel_help"), T("panel.help_global") }
    end
    if under == "demo" then
        model.isDown, model.direction = ghostDown, ghostDirection
    elseif under == "run" or under == "countdown" then
        model.autoFire = Drill.autoFire
    end
    return model
end

function Drill:draw()
    local L = Render.begin()
    local under = (self.phase == "paused") and self.pausedFrom or self.phase
    drawField(under)
    if under == "tutorial" then drawTutorial()
    elseif under == "demo" then drawDemo()
    elseif under == "countdown" then drawCountdown()
    elseif under == "result" then drawResult() end
    if self.phase == "paused" then drawPause() end
    Render.finish(L, panelModel(under))
end

return Drill
