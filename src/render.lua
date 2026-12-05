-- Affichage : mise à l'échelle et rotation de l'écran, aire de jeu, et écrans
-- superposés (menu de pause, attribution, résultats, tableau comparatif).
local Gfx = require("src.gfx")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Remap = require("src.remap")
local Menu = require("src.menu")
local Panel = require("src.panel")
local Game = require("src.game")
local I18n = require("src.i18n")

local Render = {}
local C = Gfx.C
local lg = love.graphics
local T = I18n.t

local FW, FH = Game.W, Game.H       -- aire de jeu logique, ratio 3:4
local SIDE_W, BOTTOM_H = 300, 250   -- panneau latéral ou panneau bas

----------------------------------------------------------------------------
-- Mise en page
----------------------------------------------------------------------------

-- Choisit la disposition (panneau à droite ou en dessous) qui donne la plus
-- grande aire de jeu. Avec une rotation de 90°, largeur et hauteur s'échangent.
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
-- Aire de jeu
----------------------------------------------------------------------------

local function drawEnemy(e, tick)
    -- Blanc quand il vient d'être touché, ou clignotant juste avant un piqué.
    local c = (e.flash > 0 or (e.warn and tick % 6 < 3)) and C.text or C[e.shape]
    local h = e.half
    if e.shape == "diamond" then
        Gfx.color(c)
        lg.polygon("fill", e.x, e.y - h, e.x + h, e.y, e.x, e.y + h, e.x - h, e.y)
        Gfx.color(C.text, 0.8)
        lg.polygon("line", e.x, e.y - h, e.x + h, e.y, e.x, e.y + h, e.x - h, e.y)
    else
        Gfx.color(c)
        lg.rectangle("fill", e.x - h, e.y - h, h * 2, h * 2)
        Gfx.color(C.text, 0.8)
        lg.rectangle("line", e.x - h, e.y - h, h * 2, h * 2)
        if e.shape == "big" then
            Gfx.color(C.field, 0.6)
            lg.rectangle("fill", e.x - h / 2, e.y - h / 2, h, h)
        end
    end
end

local function drawPlayer(g, tick)
    local p = g.player
    -- Clignotement pendant l'invulnérabilité.
    local alpha = (p.invuln > 0 and tick % 6 < 3) and 0.3 or 1
    Gfx.color(C.player, alpha)
    lg.polygon("fill", p.x, p.y - 15, p.x - 12, p.y + 11, p.x + 12, p.y + 11)
    Gfx.color(C.text, alpha)
    lg.polygon("line", p.x, p.y - 15, p.x - 12, p.y + 11, p.x + 12, p.y + 11)
    if p.focus then
        -- Zone de collision réelle, visible en mode focus.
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

local function drawField(app)
    local g = app.game

    -- Découpe à l'aire de jeu (le rectangle reste droit après une rotation de 90°).
    local x1, y1 = lg.transformPoint(0, 0)
    local x2, y2 = lg.transformPoint(FW, FH)
    lg.setScissor(math.floor(math.min(x1, x2)), math.floor(math.min(y1, y2)),
        math.ceil(math.abs(x2 - x1)), math.ceil(math.abs(y2 - y1)))

    Gfx.color(C.field)
    lg.rectangle("fill", 0, 0, FW, FH)
    -- Grille de fond qui défile.
    Gfx.color(C.grid)
    lg.setLineWidth(1)
    local offset = (app.tick * 1.2) % 64
    for i = -1, 10 do
        lg.line(0, i * 64 + offset, FW, i * 64 + offset)
    end
    for x = 60, FW - 1, 60 do
        lg.line(x, 0, x, FH)
    end

    for _, e in ipairs(g.enemies) do drawEnemy(e, app.tick) end

    -- Tirs du joueur : traits bleus fins, semi-transparents.
    Gfx.color(C.shot, 0.75)
    for _, s in ipairs(g.shots) do
        lg.rectangle("fill", s.x - 1.5, s.y - 8, 3, 16)
    end

    drawPlayer(g, app.tick)

    -- Projectiles ennemis : disques de couleur vive à cœur blanc, au-dessus de tout.
    for _, b in ipairs(g.bullets) do
        Gfx.color(C[b.kind])
        lg.circle("fill", b.x, b.y, b.r)
        Gfx.color(C.text)
        lg.circle("fill", b.x, b.y, b.r * 0.45)
    end

    drawFx(g)

    -- Flash d'impact.
    if g.flash > 0 then
        Gfx.color(C.bad, 0.35 * g.flash / 18)
        lg.rectangle("fill", 0, 0, FW, FH)
    end

    -- Barre de progression de la session.
    if g.phase ~= "ready" then
        Gfx.color(C.line)
        lg.rectangle("fill", 0, 0, FW, 4)
        Gfx.color(C.accent)
        lg.rectangle("fill", 0, 0, FW * math.min(1, g.tick / g.total), 4)
    end

    lg.setScissor()
    Gfx.color(C.line)
    lg.rectangle("line", 0, 0, FW, FH)

    -- Mode vagues : numéro de la vague en cours.
    if g.phase == "run" and g.wave and g.wave.index > 0 then
        Gfx.color(C.dim)
        Gfx.text(T("field.wave", g.wave.index), 10, 12, 12)
    end
end

----------------------------------------------------------------------------
-- Écrans superposés (tous dessinés dans l'aire de jeu)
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

local function drawPause(app)
    backdrop()
    centered(T("pause.title"), 66, 24, C.accent)
    local y0, rowH = 118, 28
    for i, item in ipairs(Menu.items) do
        local y = y0 + (i - 1) * rowH
        local selected = (i == Menu.index)
        if selected then
            Gfx.color(C.accent, 0.16)
            lg.rectangle("fill", 36, y - 5, FW - 72, rowH - 4, 4, 4)
            Gfx.color(C.accent)
            lg.polygon("fill", 42, y + 2, 42, y + 14, 50, y + 8)
        end
        Gfx.color(selected and C.text or C.dim)
        local text = T(item.id)
        Gfx.text(text, 58, y, 13)
        local hint = item.hintId and T(item.hintId) or item.hint
        if hint then
            Gfx.color(C.dim, 0.7)
            Gfx.text(hint, 58 + Gfx.width(text, 13) + 8, y + 2, 10)
        end
        if item.value then
            local value = item.value()
            if value ~= "" then
                if item.left then value = "<  " .. value .. "  >" end
                Gfx.color(selected and C.accent or C.dim)
                Gfx.text(Gfx.fit(value, 12, 190), 240, y, 12, "right", 196)
            end
        end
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

    -- Détail des conflits : même entrée attribuée à plusieurs actions.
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

-- Tableau comparatif : meilleur résultat de chaque profil, par difficulté,
-- pour la durée de session en cours.
local function drawTable(app)
    backdrop(0.92)
    local d = Profiles.data
    local duration, mode = d.settings.duration, d.settings.mode
    local waves = (mode == "waves")
    centered(T("table.title"), 30, 20, C.accent)
    centered(T(waves and "table.subtitle_waves" or "table.subtitle", duration), 58, 12, C.dim)

    local cols = { 190, 240, 290, 345 }   -- bord gauche de colonnes de 60, alignées à droite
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

        -- Meilleur profil de cette difficulté.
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
-- Image complète
----------------------------------------------------------------------------

function Render.draw(app)
    local rotation = Profiles.data.settings.rotation
    local L = layout(rotation)
    Gfx.setScale(L.s)

    lg.push()
    -- Rotation TATE : l'image est tournée de 90° pour un écran posé sur le côté.
    if rotation == 1 then
        lg.translate(L.sw, 0)
        lg.rotate(math.pi / 2)
    elseif rotation == 3 then
        lg.translate(0, L.sh)
        lg.rotate(-math.pi / 2)
    end
    lg.translate(L.ox, L.oy)
    lg.scale(L.s)

    drawField(app)

    if app.state == "game" then
        if app.game.phase == "ready" then
            drawReady(app)
        elseif app.game.phase == "done" then
            drawResults(app)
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

    -- Message bref en bas de l'aire de jeu.
    if app.noticeT > 0 and app.notice then
        local alpha = math.min(1, app.noticeT / 20)
        local _, breaks = app.notice:gsub("\n", "")
        local extra = breaks * 16
        lg.setColor(0, 0, 0, 0.7 * alpha)
        lg.rectangle("fill", 40, FH - 50 - extra, FW - 80, 26 + extra, 5, 5)
        Gfx.color(C.text, alpha)
        Gfx.text(app.notice, 40, FH - 44 - extra, 12, "center", FW - 80)
    end

    if L.mode == "side" then
        Panel.draw(app, FW, 0, SIDE_W, FH, "side")
    else
        Panel.draw(app, 0, FH, FW, BOTTOM_H, "bottom")
    end

    lg.pop()
    lg.setColor(1, 1, 1, 1)
end

return Render
