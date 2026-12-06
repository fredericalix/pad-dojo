-- Rendering: screen scaling and rotation (Render.begin / Render.finish, used
-- by every scene), the playfield (Render.field / Render.drawGame, reusable by
-- any scene showing a game) and free play's overlays (pause menu, remap,
-- results, comparison table, and the daily exam's marker and cards).
local Gfx = require("src.gfx")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Remap = require("src.remap")
local Menu = require("src.menu")
local Panel = require("src.panel")
local Game = require("src.game")
local Glow = require("src.glow")
local Grading = require("src.grading")
local I18n = require("src.i18n")
local Scenes = require("src.scenes")
local Ui = require("src.ui")

local Render = {}
local C = Gfx.C
local lg = love.graphics
local T = I18n.t

local FW, FH = Game.W, Game.H       -- logical playfield, 3:4 ratio
local SIDE_W, BOTTOM_H = 300, 250   -- side panel or bottom panel

----------------------------------------------------------------------------
-- Layout
----------------------------------------------------------------------------

-- Picks the layout (panel on the right or below) that gives the largest
-- playfield. With a 90° rotation, width and height are swapped.
local function layout(rotation)
    local sw, sh = lg.getDimensions()
    local vw, vh = sw, sh
    if rotation ~= 0 then vw, vh = sh, sw end
    local side = math.min(vw / (FW + SIDE_W), vh / FH)
    local bottom = math.min(vw / FW, vh / (FH + BOTTOM_H))
    local L = { sw = sw, sh = sh }
    if side >= bottom then
        L.mode, L.s, L.w, L.h = "side", side, FW + SIDE_W, FH
    else
        L.mode, L.s, L.w, L.h = "bottom", bottom, FW, FH + BOTTOM_H
    end
    L.ox = math.floor((vw - L.w * L.s) / 2)
    L.oy = math.floor((vh - L.h * L.s) / 2)
    return L
end

----------------------------------------------------------------------------
-- Playfield (reusable: free play and the drills)
----------------------------------------------------------------------------

-- Neon style: a faint fill in the family colour, a bright outline in the same
-- colour and a thin near-white line inside it.
local OUTLINE_W, CORE_W = 2.5, 1
local FILL_A, CORE_A = 0.12, 0.85
local GRID_STEP, GRID_A = 60, 0.06
local GHOST_A = 0.45                -- player drawn as a ghost
local DASH, GAP = 5, 4              -- dashed outline of the ghost
local NO_OPTS = {}

-- Draws a shape the neon way; `shape` is "polygon", "rectangle" or "circle"
-- and the remaining arguments are those of love.graphics.<shape> after the mode.
local function neon(c, alpha, shape, ...)
    local draw = lg[shape]
    Gfx.color(c, FILL_A * alpha)
    draw("fill", ...)
    lg.setLineWidth(OUTLINE_W)
    Gfx.color(c, alpha)
    draw("line", ...)
    lg.setLineWidth(CORE_W)
    Gfx.color(C.core, CORE_A * alpha)
    draw("line", ...)
end

-- Dashed closed outline through the points (x1, y1, x2, y2, ...).
local function dashed(...)
    local p = { ... }
    local n = #p
    for i = 1, n, 2 do
        local x1, y1 = p[i], p[i + 1]
        local x2, y2 = p[(i + 1) % n + 1], p[(i + 2) % n + 1]
        local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
        local d = 0
        while d < len do
            local e = math.min(d + DASH, len)
            lg.line(x1 + (x2 - x1) * d / len, y1 + (y2 - y1) * d / len,
                x1 + (x2 - x1) * e / len, y1 + (y2 - y1) * e / len)
            d = e + GAP
        end
    end
end

local function drawGrid()
    Gfx.color(C.accent, GRID_A)
    lg.setLineWidth(1)
    for x = GRID_STEP, FW - 1, GRID_STEP do lg.line(x, 0, x, FH) end
    for y = GRID_STEP, FH - 1, GRID_STEP do lg.line(0, y, FW, y) end
end

local function drawEnemy(e, tick)
    -- White when it has just been hit, or blinking right before a dive.
    local c = (e.flash > 0 or (e.warn and tick % 6 < 3)) and C.core or C[e.shape]
    local h = e.half
    if e.shape == "diamond" then
        neon(c, 1, "polygon", e.x, e.y - h, e.x + h, e.y, e.x, e.y + h, e.x - h, e.y)
    else
        neon(c, 1, "rectangle", e.x - h, e.y - h, h * 2, h * 2)
        if e.shape == "big" then
            neon(c, 1, "rectangle", e.x - h / 2, e.y - h / 2, h, h)
        end
    end
end

local function drawPlayer(p, tick, ghost)
    local x1, y1, x2, y2, x3, y3 = p.x, p.y - 15, p.x - 12, p.y + 11, p.x + 12, p.y + 11
    if ghost then
        Gfx.color(C.player, FILL_A * GHOST_A)
        lg.polygon("fill", x1, y1, x2, y2, x3, y3)
        Gfx.color(C.player, GHOST_A)
        lg.setLineWidth(CORE_W)
        dashed(x1, y1, x2, y2, x3, y3)
    else
        -- Blinking during invulnerability.
        local alpha = (p.invuln > 0 and tick % 6 < 3) and 0.3 or 1
        neon(C.player, alpha, "polygon", x1, y1, x2, y2, x3, y3)
    end
    lg.setLineWidth(1)
    if p.focus then
        -- Actual hitbox, visible in focus mode.
        Gfx.color(C.text, 0.25)
        lg.circle("line", p.x, p.y, Game.GRAZE_R)
        Gfx.color(C.text)
        lg.circle("fill", p.x, p.y, Game.HIT_R + 2)
        Gfx.color(C.bad)
        lg.circle("fill", p.x, p.y, Game.HIT_R)
    end
end

local function drawFx(g)
    for _, f in ipairs(g.fx) do
        local k = f.life / f.max
        if f.kind == "bomb" then
            Gfx.color(C.accent, k * 0.8)
            lg.setLineWidth(4)
            lg.circle("line", f.x, f.y, f.size * (1 - k))
        elseif f.kind == "hit" then
            Gfx.color(C.bad, k)
            lg.setLineWidth(3)
            lg.circle("line", f.x, f.y, f.size * (1 - k))
        elseif f.kind == "burst" then
            Gfx.color(C.text, k)
            lg.setLineWidth(2)
            lg.circle("line", f.x, f.y, f.size * (1 - k * 0.7))
        else
            Gfx.color(C.text, k)
            lg.circle("fill", f.x, f.y, f.size * k * 0.5)
        end
    end
    lg.setLineWidth(1)
end

-- Draws a game in playfield coordinates: background, static grid, shots,
-- enemies, player, bullets and effects. No text, no scissor.
-- opts.ghost: the player is drawn translucent with a dashed outline.
-- opts.overlay: called after the enemies and before the player and bullets
-- (drill markers).
function Render.drawGame(game, tick, opts)
    opts = opts or NO_OPTS
    Gfx.color(C.bg)
    lg.rectangle("fill", 0, 0, FW, FH)
    drawGrid()

    -- Player shots: thin neon bars, dimmer than the enemy bullets.
    for _, s in ipairs(game.shots) do
        neon(C.shot, 0.6, "rectangle", s.x - 1.5, s.y - 8, 3, 16)
    end

    for _, e in ipairs(game.enemies) do drawEnemy(e, tick) end
    lg.setLineWidth(1)

    if opts.overlay then opts.overlay() end

    drawPlayer(game.player, tick, opts.ghost)

    -- Enemy bullets: solid discs with a white core, the brightest shapes.
    for _, b in ipairs(game.bullets) do
        Gfx.color(C[b.kind])
        lg.circle("fill", b.x, b.y, b.r)
        Gfx.color(C.core)
        lg.circle("fill", b.x, b.y, b.r * 0.45)
    end

    drawFx(game)

    -- Hit flash.
    if game.flash > 0 then
        Gfx.color(C.bad, 0.35 * game.flash / 18)
        lg.rectangle("fill", 0, 0, FW, FH)
    end
end

-- Glow effects: the shockwave of the bomb in progress, if any.
local function glowFx(game)
    for _, f in ipairs(game.fx) do
        if f.kind == "bomb" then
            return { shock = { x = f.x, y = f.y, t = 1 - f.life / f.max } }
        end
    end
    return nil
end

-- Clips to the playfield, draws the game (through the glow post-process when
-- it is on) and the playfield border. Text (progress bar, wave number...) is
-- drawn by the caller afterwards, outside the glow.
function Render.field(game, tick, opts)
    -- The rectangle stays axis-aligned after a 90° rotation.
    local x1, y1 = lg.transformPoint(0, 0)
    local x2, y2 = lg.transformPoint(FW, FH)
    lg.setScissor(math.floor(math.min(x1, x2)), math.floor(math.min(y1, y2)),
        math.ceil(math.abs(x2 - x1)), math.ceil(math.abs(y2 - y1)))
    local canvas = Glow.render(FW, FH, Gfx.scale,
        function() Render.drawGame(game, tick, opts) end, glowFx(game))
    if canvas then
        -- The canvas holds premultiplied colours, one texel per pixel.
        lg.setColor(1, 1, 1, 1)
        lg.setBlendMode("alpha", "premultiplied")
        lg.draw(canvas, 0, 0, 0, 1 / Gfx.scale, 1 / Gfx.scale)
        lg.setBlendMode("alpha", "alphamultiply")
    else
        Render.drawGame(game, tick, opts)
    end
    lg.setScissor()
    Gfx.color(C.line)
    lg.rectangle("line", 0, 0, FW, FH)
end

-- Free play's playfield, with the session progress bar and the wave number.
local function drawField(app)
    local g = app.game
    Render.field(g, app.tick)

    if g.phase ~= "ready" then
        Gfx.color(C.line)
        lg.rectangle("fill", 0, 0, FW, 4)
        Gfx.color(C.accent)
        lg.rectangle("fill", 0, 0, FW * math.min(1, g.tick / g.total), 4)
    end

    -- Wave mode: number of the current wave.
    if g.phase == "run" and g.wave and g.wave.index > 0 then
        Gfx.color(C.dim)
        Gfx.text(T("field.wave", g.wave.index), 10, 12, 12)
    end
end

----------------------------------------------------------------------------
-- Overlays (all drawn inside the playfield)
----------------------------------------------------------------------------

local function backdrop(alpha)
    lg.setColor(0, 0, 0, alpha or 0.88)
    lg.rectangle("fill", 0, 0, FW, FH)
end

local function centered(str, y, size, color)
    Gfx.color(color or C.text)
    Gfx.text(str, 0, y, size, "center", FW)
end

local function drawReady(app)
    local s = Profiles.data.settings
    lg.setColor(0, 0, 0, 0.55)
    lg.rectangle("fill", 0, 150, FW, 154)
    centered(T("ready.title"), 164, 20, C.warn)
    centered(T("ready.hint"), 196, 12)
    centered(T("ready.mode", T("mode." .. s.mode)), 222, 12, C.text)
    centered(T("ready.start", Input.label(Profiles.active().pad.restart), s.duration), 246, 12, C.accent)
    centered(T("ready.keys"), 272, 11, C.dim)
end

local function statLine(label, value, y, color)
    Gfx.color(C.dim)
    Gfx.text(label, 110, y, 15)
    Gfx.color(color or C.text)
    Gfx.text(tostring(value), 110, y - 2, 18, "right", 260)
end

local function drawResults(app)
    local r = app.lastResult and app.lastResult.result or app.game.result
    if not r then return end
    local waves = (r.mode == "waves")
    backdrop(0.82)
    centered(T("results.title"), 84, 24, C.accent)
    centered("F" .. Profiles.data.active .. " - " .. Profiles.active().name, 120, 15)
    centered(T("mode." .. r.mode), 144, 12, C.text)
    centered(T("panel.settings", T("diff." .. r.level), r.duration, r.seed), 162, 12, C.dim)

    local lines
    if waves then
        local avg = (r.cleared > 0) and T("results.seconds", string.format("%.1f", r.avg / 60)) or "-"
        lines = {
            { T("results.waves"), r.cleared .. " / " .. r.waves, C.good },
            { T("results.avg"), avg },
            { T("results.escaped"), r.escaped, r.escaped > 0 and C.warn or C.good },
            { T("results.hits"), r.hits, r.hits > 0 and C.bad or C.good },
            { T("results.kills"), r.kills },
            { T("results.bombs"), r.bombs },
        }
    else
        lines = {
            { T("results.hits"), r.hits, r.hits > 0 and C.bad or C.good },
            { T("results.bombs"), r.bombs },
            { T("results.graze"), r.graze },
            { T("results.kills"), r.kills },
        }
    end
    local y = 204
    for _, line in ipairs(lines) do
        statLine(line[1], line[2], y, line[3])
        y = y + 32
    end

    local info = app.lastResult
    if info and info.best then
        centered(T("results.new_best"), y + 16, 14, C.good)
    elseif info and info.previous then
        local b = info.previous
        if waves then
            centered(T("results.previous_waves", b.cleared, b.hits, b.escaped), y + 18, 12, C.dim)
        else
            centered(T("results.previous", b.hits, b.bombs, b.kills), y + 18, 12, C.dim)
        end
    end

    centered(T("results.again"), y + 62, 13, C.accent)
    centered(T("results.keys"), y + 88, 11, C.dim)
end

----------------------------------------------------------------------------
-- Daily exam (free play with app.exam)
----------------------------------------------------------------------------

local EXAM_GRADE_REVEAL = 18    -- ticks of the grade's reveal animation

local function examFormula(mode)
    return T(mode == "waves" and "exam.formula_waves" or "exam.formula_session")
end

-- The exam's settings in one line: difficulty, length, seed.
local function examSettings(game)
    return T("panel.settings", T("diff." .. game.level), game.duration, game.seed)
end

-- A pill in the top-right corner, on screen for the whole exam.
local function drawExamMarker()
    local label = T("exam.marker")
    local w = Gfx.width(label, 11) + 20
    local x, y = FW - w - 10, 12
    lg.setColor(0, 0, 0, 0.55)
    lg.rectangle("fill", x, y, w, 21, 4, 4)
    Gfx.color(C.warn, 0.16)
    lg.rectangle("fill", x, y, w, 21, 4, 4)
    lg.setLineWidth(1.5)
    Gfx.color(C.warn)
    lg.rectangle("line", x, y, w, 21, 4, 4)
    lg.setLineWidth(1)
    Gfx.text(label, x, y + 4, 11, "center", w)
end

-- Thin rule across a card.
local function rule(y)
    Gfx.color(C.line, 0.8)
    lg.rectangle("fill", 88, y, FW - 176, 1)
end

local function drawExamReady(app)
    local g = app.game
    Ui.card(48, 146, 384, 236)
    centered(T("exam.title"), 162, 22, C.warn)
    centered(Gfx.fit(T("mode." .. g.mode), 15, 356), 198, 15, C.text)
    centered(Gfx.fit(examSettings(g), 12, 356), 222, 12, C.dim)
    rule(250)
    Gfx.color(C.text)
    Gfx.text(examFormula(g.mode), 72, 262, 12, "center", FW - 144)
    centered(Gfx.fit(T("exam.start", g.duration), 13, 356), 324, 13, C.accent)
    centered(Gfx.fit(T("exam.keys"), 11, 356), 348, 11, C.dim)
end

local function ease(t) return 1 - (1 - t) * (1 - t) end

local function drawExamResult(app)
    local info = app.lastResult
    if not info then return end
    local r, score = info.result, info.score
    backdrop(0.7)
    local top = 120
    Ui.card(56, top, 368, 336)
    centered(T("exam.result_title"), top + 16, 22, C.warn)
    centered(Gfx.fit(T("mode." .. r.mode) .. "  -  " .. examSettings(app.game), 12, 340), top + 50, 12, C.dim)

    -- Score and grade side by side, as on a drill's result card.
    Gfx.color(C.dim)
    Gfx.text(T("drill.score"), 92, top + 80, 11)
    Gfx.text(T("drill.grade"), 300, top + 80, 11, "center", 96)
    Gfx.color(C.text)
    Gfx.text(tostring(score), 88, top + 92, 56)
    local t = ease(math.min(1, (app.tick - app.doneTick) / EXAM_GRADE_REVEAL))
    local size = 60 * (1.5 - 0.5 * t)
    Ui.grade(Grading.grade(score), 348 - size / 2, top + 128 - size / 2, size, t)

    -- The numbers behind the score.
    rule(top + 176)
    local lines
    if r.mode == "waves" then
        lines = {
            { T("results.waves"), r.cleared .. " / " .. r.waves, C.good },
            { T("results.hits"), r.hits, r.hits > 0 and C.bad or C.good },
        }
    else
        lines = {
            { T("results.hits"), r.hits, r.hits > 0 and C.bad or C.good },
            { T("results.bombs"), r.bombs },
        }
    end
    for i, line in ipairs(lines) do
        local y = top + 190 + (i - 1) * 28
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(line[1], 14, 220), 92, y, 14)
        Gfx.color(line[3] or C.text)
        Gfx.text(tostring(line[2]), 300, y - 1, 16, "right", 92)
    end
    Gfx.color(C.dim)
    Gfx.text(examFormula(r.mode), 84, top + 252, 11, "center", FW - 168)
    rule(top + 290)
    local ready = app.tick - app.doneTick >= app.RESULT_GUARD
    centered(Gfx.fit(T("exam.continue"), 13, 340), top + 304, 13, ready and C.accent or C.dim)
end

local function drawExamPause()
    backdrop(0.72)
    local rows = #Menu.items
    local top = 196
    Ui.card(36, top, 408, rows * 38 + 146)
    centered(T("pause.title"), top + 16, 22, C.accent)
    centered(Gfx.fit(T("exam.paused"), 12, 380), top + 50, 12, C.warn)
    for i, item in ipairs(Menu.items) do
        Ui.row(44, top + 76 + (i - 1) * 38, 392, 38, { label = T(item.id), selected = (i == Menu.index) })
    end
    local helpY = top + 76 + rows * 38 + 20
    Gfx.color(C.line, 0.8)
    lg.rectangle("fill", 60, helpY - 10, 360, 1)
    centered(Gfx.fit(T("drill.help_select"), 11, 392), helpY, 11, C.dim)
    centered(Gfx.fit(T("pause.help2"), 11, 392), helpY + 16, 11, C.dim)
end

local function drawPause(app)
    if app.exam then
        drawExamPause()
        return
    end
    backdrop()
    centered(T("pause.title"), 66, 24, C.accent)
    local y0, rowH = 112, 26
    for i, item in ipairs(Menu.items) do
        local value = item.value and item.value() or nil
        Ui.row(36, y0 + (i - 1) * rowH, FW - 72, rowH, {
            label = T(item.id),
            hint = item.hintId and T(item.hintId) or item.hint,
            value = value,
            adjust = item.left ~= nil,
            selected = (i == Menu.index),
        })
    end
    centered(T("pause.help1"), 534, 11, C.dim)
    centered(T("pause.help2"), 552, 11, C.dim)
end

local function drawRemap(app)
    backdrop(0.9)
    local summary = (Remap.stage == "summary")
    local conflicts, involved = Remap.conflicts()
    local currentPad, currentKey = Remap.current()

    centered(T("remap.title"), 28, 18, C.accent)
    centered("F" .. Profiles.data.active .. " - " .. Profiles.active().name, 54, 12, C.dim)

    if summary then
        if #conflicts > 0 then
            centered(T("remap.conflicts"), 86, 20, C.bad)
        else
            centered(T("remap.complete"), 86, 20, C.good)
        end
    else
        centered(T("remap.prompt"), 82, 13)
        centered(T("action." .. Input.ACTIONS[Remap.index]), 102, 26, C.warn)
        centered(T("remap.progress", Remap.index, #Input.ACTIONS), 140, 10, C.dim)
    end

    Gfx.color(C.dim)
    Gfx.text(T("remap.col_action"), 44, 170, 10)
    Gfx.text(T("remap.col_current"), 150, 170, 10)
    Gfx.text(T("remap.col_new"), 340, 170, 10)

    for i, a in ipairs(Input.ACTIONS) do
        local y = 190 + (i - 1) * 24
        local active = (not summary and i == Remap.index)
        if active then
            Gfx.color(C.warn, 0.18)
            lg.rectangle("fill", 32, y - 4, FW - 64, 22, 4, 4)
        end
        Gfx.color(involved[a] and C.bad or (active and C.warn or C.text))
        Gfx.text(T("action." .. a), 44, y, 12)
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(Input.label(currentPad[a]) .. " / " .. Input.label(currentKey[a]), 10, 180),
            150, y + 1, 10)
        local new = Remap.pending[a]
        if new then
            Gfx.color(involved[a] and C.bad or C.good)
            Gfx.text(Gfx.fit(Input.label(new), 12, 110), 340, y, 12)
        elseif summary or i < Remap.index then
            Gfx.color(C.dim)
            Gfx.text(T("remap.unchanged"), 340, y, 11)
        elseif active then
            Gfx.color(C.warn)
            Gfx.text("...", 340, y, 12)
        end
    end

    -- Conflict details: same input bound to several actions.
    local y = 442
    for i, c in ipairs(conflicts) do
        if i > 3 then
            centered(T("remap.more", #conflicts - 3), y, 11, C.bad)
            y = y + 16
            break
        end
        local names = {}
        for _, a in ipairs(c.actions) do names[#names + 1] = T("action." .. a) end
        centered(T("remap.conflict", Input.label(c.id), table.concat(names, T("remap.and"))), y, 11, C.bad)
        y = y + 16
    end
    if Remap.message then
        centered(Remap.message, y, 11, C.warn)
    end

    if summary then
        if #conflicts > 0 then
            centered(T("remap.restart"), 520, 14, C.warn)
            centered(T("remap.save_anyway"), 544, 11, C.dim)
        else
            centered(T("remap.save"), 520, 14, C.good)
            centered(T("remap.restart"), 544, 11, C.dim)
        end
        centered(T("remap.cancel"), 566, 11, C.dim)
    else
        centered(T("remap.skip"), 532, 11, C.dim)
        centered(T("remap.cancel"), 550, 11, C.dim)
    end
end

local function drawRename(app)
    backdrop()
    centered(T("rename.title", Profiles.data.active), 220, 18, C.accent)
    Gfx.color(C.panel)
    lg.rectangle("fill", 90, 262, 300, 40, 4, 4)
    Gfx.color(C.accent)
    lg.rectangle("line", 90, 262, 300, 40, 4, 4)
    local cursor = (app.tick % 60 < 30) and "_" or ""
    centered(app.renameText .. cursor, 272, 17)
    centered(T("rename.keys"), 324, 11, C.dim)
end

-- Comparison table: best result of each profile, per difficulty, for the
-- current session duration.
local function drawTable(app)
    backdrop(0.92)
    local d = Profiles.data
    local duration, mode = d.settings.duration, d.settings.mode
    local waves = (mode == "waves")
    centered(T("table.title"), 30, 20, C.accent)
    centered(T(waves and "table.subtitle_waves" or "table.subtitle", duration), 58, 12, C.dim)

    local cols = { 190, 240, 290, 345 }   -- left edge of 60-wide, right-aligned columns
    local heads
    if waves then
        heads = { T("table.waves"), T("table.hits"), T("table.escaped"), T("table.avg") }
    else
        heads = { T("table.hits"), T("table.bombs"), T("table.graze"), T("table.kills") }
    end
    local y = 92
    for level = 1, 3 do
        Gfx.color(level == d.settings.difficulty and C.warn or C.text)
        Gfx.text(T("diff." .. level), 30, y, 14)
        Gfx.color(C.dim)
        for i, head in ipairs(heads) do
            Gfx.text(head, cols[i], y + 3, 10, "right", 60)
        end
        Gfx.text(T("table.seed"), 420, y + 3, 10)
        y = y + 22

        -- Best profile for this difficulty.
        local top
        for i = 1, Profiles.COUNT do
            local b = Profiles.best(i, mode, level, duration)
            if b and (not top or Profiles.better(b, Profiles.best(top, mode, level, duration), mode)) then top = i end
        end

        for i = 1, Profiles.COUNT do
            local b = Profiles.best(i, mode, level, duration)
            local color = (i == top) and C.good or C.text
            if i == d.active then
                Gfx.color(C.accent, 0.14)
                lg.rectangle("fill", 24, y - 3, FW - 48, 20, 3, 3)
            end
            Gfx.color(i == d.active and C.accent or C.dim)
            Gfx.text("F" .. i, 30, y, 12)
            Gfx.color(b and color or C.dim)
            Gfx.text(Gfx.fit(d.profiles[i].name, 12, 140), 56, y, 12)
            if b then
                local values
                if waves then
                    local avg = (b.cleared > 0) and string.format("%.1f", b.avg / 60) or "-"
                    values = { b.cleared, b.hits, b.escaped, avg }
                else
                    values = { b.hits, b.bombs, b.graze, b.kills }
                end
                for c, v in ipairs(values) do
                    Gfx.text(tostring(v), cols[c], y, 12, "right", 60)
                end
                Gfx.color(C.dim)
                Gfx.text(tostring(b.seed), 420, y + 1, 10)
            else
                Gfx.text("-", cols[1], y, 12, "right", 60)
            end
            y = y + 22
        end
        y = y + 20
    end

    centered(T(waves and "table.legend_waves" or "table.legend"), y + 4, 10, C.dim)
    centered(T("table.note"), y + 20, 10, C.dim)
    centered(T("table.close"), y + 48, 12, C.accent)
end

----------------------------------------------------------------------------
-- Frame: transform, notice and panel, shared by every scene
----------------------------------------------------------------------------

-- Pushes the frame transform (TATE rotation, centring, scale) and returns the
-- layout; everything drawn until Render.finish is in playfield coordinates.
function Render.begin(rotation)
    rotation = rotation or Profiles.data.settings.rotation
    local L = layout(rotation)
    Gfx.setScale(L.s)

    lg.push()
    -- TATE rotation: the frame is rotated by 90° for a screen lying on its side.
    if rotation == 1 then
        lg.translate(L.sw, 0)
        lg.rotate(math.pi / 2)
    elseif rotation == 3 then
        lg.translate(0, L.sh)
        lg.rotate(-math.pi / 2)
    end
    lg.translate(L.ox, L.oy)
    lg.scale(L.s)
    return L
end

-- Draws the current notice and the panel (see panel.lua for `model`), then
-- pops the transform pushed by Render.begin.
function Render.finish(L, model)
    -- Short notice at the bottom of the playfield.
    local notice, alpha = Scenes.notice()
    if notice then
        local _, breaks = notice:gsub("\n", "")
        local extra = breaks * 16
        lg.setColor(0, 0, 0, 0.7 * alpha)
        lg.rectangle("fill", 40, FH - 50 - extra, FW - 80, 26 + extra, 5, 5)
        Gfx.color(C.text, alpha)
        Gfx.text(notice, 40, FH - 44 - extra, 12, "center", FW - 80)
    end

    if L.mode == "side" then
        Panel.draw(model, FW, 0, SIDE_W, FH, "side")
    else
        Panel.draw(model, 0, FH, FW, BOTTOM_H, "bottom")
    end

    lg.pop()
    lg.setColor(1, 1, 1, 1)
end

----------------------------------------------------------------------------
-- Free play frame
----------------------------------------------------------------------------

-- Panel content for free play: session status, time left and measures.
-- `noteW`: room for the note line under the profile name.
local function examPanelModel(app, model, noteW)
    local g = app.game
    if g.phase == "run" then
        model.state, model.stateColor = T("exam.state_run"), C.good
    elseif g.phase == "done" then
        model.state, model.stateColor = T("exam.state_done"), C.accent
    else
        model.state, model.stateColor = T("exam.state_ready"), C.warn
    end
    model.note = T("exam.note", examSettings(g))
    if Gfx.width(model.note, 11) > noteW then
        model.note = T("panel.settings_short", T("diff." .. g.level), g.duration, g.seed)
    end
    model.help = { T("exam.panel_help"), T("panel.help_global") }
    return model
end

local function panelModel(app, L)
    local g = app.game
    local state, color = T("panel.ready"), C.warn
    if g.phase == "run" then
        state, color = T("panel.running"), C.good
        if g.wave and g.wave.index > 0 then state = T("panel.wave", g.wave.index) end
    elseif g.phase == "done" then
        state, color = T("panel.done"), C.accent
    end
    local ticks = math.max(0, g.total - g.tick)
    local seconds = math.floor(ticks / 60)
    local st = g.stats
    local bombs = { T("panel.bombs"), st.bombs .. "/" .. Game.BOMB_STOCK, C.text, g.bombCd / Game.BOMB_COOLDOWN }
    local lines
    if g.mode == "waves" then
        lines = {
            { T("panel.waves"), st.cleared .. "/" .. st.waves, C.good },
            { T("panel.hits"), st.hits, st.hits > 0 and C.bad or C.text },
            { T("panel.escaped"), st.escaped, st.escaped > 0 and C.warn or C.text },
            bombs,
        }
    else
        lines = {
            { T("panel.hits"), st.hits, st.hits > 0 and C.bad or C.text },
            { T("panel.graze"), st.graze, C.text },
            { T("panel.kills"), st.kills, C.text },
            bombs,
        }
    end
    local model = {
        state = state, stateColor = color,
        clock = string.format("%d:%02d.%d", math.floor(seconds / 60), seconds % 60, math.floor(ticks % 60 / 6)),
        lines = lines,
        autoFire = g.autoFire,
        help = { T("panel.help1"), T("panel.help2") },
    }
    if app.exam then return examPanelModel(app, model, L.mode == "side" and SIDE_W - 28 or 140) end
    return model
end

function Render.draw(app)
    local L = Render.begin()

    drawField(app)

    if app.state == "game" then
        if app.game.phase == "ready" then
            if app.exam then drawExamReady(app) else drawReady(app) end
        elseif app.game.phase == "done" then
            if app.exam then drawExamResult(app) else drawResults(app) end
        end
    elseif app.state == "pause" then
        drawPause(app)
    elseif app.state == "remap" then
        drawRemap(app)
    elseif app.state == "rename" then
        drawRename(app)
    elseif app.state == "table" then
        drawTable(app)
    end
    if app.exam then drawExamMarker() end

    Render.finish(L, panelModel(app, L))
end

return Render
