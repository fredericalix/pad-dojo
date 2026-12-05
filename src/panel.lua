-- Panneau d'informations : profil actif, mesures de la session, état des dix
-- actions, croix directionnelle, dernière entrée brute et manette détectée.
-- Deux mises en page : latérale (écran paysage) ou sous l'aire de jeu (TATE).
local Gfx = require("src.gfx")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Game = require("src.game")
local I18n = require("src.i18n")

local Panel = {}
local C = Gfx.C
local lg = love.graphics
local T = I18n.t

local function caption(str, x, y)
    Gfx.color(C.dim)
    Gfx.text(str, x, y, 10)
end

local function sectionProfile(app, x, y, w)
    local d = Profiles.data
    caption(T("panel.profile"), x, y)
    Gfx.color(C.accent)
    Gfx.text("F" .. d.active, x, y + 14, 17)
    Gfx.color(C.text)
    Gfx.text(Gfx.fit(Profiles.active().name, 17, w - 32), x + 30, y + 14, 17)
    local s = d.settings
    Gfx.color(C.dim)
    -- Version courte si la ligne complète ne tient pas (panneau bas).
    local line = T("panel.settings", T("diff." .. s.difficulty), s.duration, s.seed)
    if Gfx.width(line, 11) > w then
        line = Gfx.fit(T("panel.settings_short", T("diff." .. s.difficulty), s.duration, s.seed), 11, w)
    end
    Gfx.text(line, x, y + 40, 11)
end

local function cell(title, value, color, x, y)
    caption(title, x, y)
    Gfx.color(color)
    Gfx.text(tostring(value), x, y + 12, 16)
end

local function sectionStats(app, x, y, w)
    local g = app.game
    local title, color = T("panel.ready"), C.warn
    if g.phase == "run" then
        title, color = T("panel.running"), C.good
        if g.wave and g.wave.index > 0 then title = T("panel.wave", g.wave.index) end
    elseif g.phase == "done" then
        title, color = T("panel.done"), C.accent
    end
    Gfx.color(color)
    Gfx.text(title, x, y, 10)

    local ticks = math.max(0, g.total - g.tick)
    local seconds = math.floor(ticks / 60)
    Gfx.color(C.text)
    Gfx.text(string.format("%d:%02d.%d", math.floor(seconds / 60), seconds % 60, math.floor(ticks % 60 / 6)),
        x, y + 13, 24)

    local half = w / 2
    local st = g.stats
    local bombs = st.bombs .. "/" .. Game.BOMB_STOCK
    if g.mode == "waves" then
        cell(T("panel.waves"), st.cleared .. "/" .. st.waves, C.good, x, y + 46)
        cell(T("panel.hits"), st.hits, st.hits > 0 and C.bad or C.text, x + half, y + 46)
        cell(T("panel.escaped"), st.escaped, st.escaped > 0 and C.warn or C.text, x, y + 78)
    else
        cell(T("panel.hits"), st.hits, st.hits > 0 and C.bad or C.text, x, y + 46)
        cell(T("panel.graze"), st.graze, C.text, x + half, y + 46)
        cell(T("panel.kills"), st.kills, C.text, x, y + 78)
    end
    cell(T("panel.bombs"), bombs, C.text, x + half, y + 78)
    -- Délai de recharge de la bombe.
    if g.bombCd > 0 then
        Gfx.color(C.warn)
        lg.rectangle("fill", x + half, y + 108, (half - 12) * g.bombCd / Game.BOMB_COOLDOWN, 2)
    end
end

-- Liste des dix actions : témoin allumé quand l'action est active, puis
-- identifiants bruts attribués (manette, et clavier si la place le permet).
local function sectionActions(app, x, y, w, showKey)
    local p = Profiles.active()
    local padX = x + 98
    local keyX = x + w - 62
    local padW = (showKey and keyX or (x + w)) - padX - 4
    caption(T("panel.actions"), x, y)
    caption(T("panel.pad_col"), padX, y)
    if showKey then caption(T("panel.key_col"), keyX, y) end
    for i, a in ipairs(Input.ACTIONS) do
        local ry = y + 18 + (i - 1) * 17
        local on = Input.isDown(a)
        if on then
            Gfx.color(C.good)
            lg.circle("fill", x + 5, ry + 7, 4.5)
        else
            Gfx.color(C.line)
            lg.circle("line", x + 5, ry + 7, 4)
        end
        local auto = (a == "auto" and app.game.autoFire)
        Gfx.color(on and C.good or (auto and C.accent or C.text))
        Gfx.text(Gfx.fit(T("action." .. a) .. (auto and " [ON]" or ""), 11, padX - x - 19), x + 16, ry, 11)
        Gfx.color(on and C.good or C.accent)
        Gfx.text(Gfx.fit(Input.label(p.pad[a]), 10, padW), padX, ry + 1, 10)
        if showKey then
            Gfx.color(C.dim)
            Gfx.text(Gfx.fit(Input.label(p.key[a]), 10, 60), keyX, ry + 1, 10)
        end
    end
end

-- Croix schématique : branche pleine = direction résultante ; contour orange
-- = direction tenue mais écartée par la priorité à la dernière entrée.
local function sectionCross(app, x, y, w)
    caption(T("panel.direction"), x, y)
    local dx, dy = Input.direction()
    local cx, cy, a = x + 32, y + 50, 18
    local arms = {
        { "up", 0, -1, dy < 0 }, { "down", 0, 1, dy > 0 },
        { "left", -1, 0, dx < 0 }, { "right", 1, 0, dx > 0 },
    }
    Gfx.color(C.line)
    lg.rectangle("fill", cx - a / 2, cy - a / 2, a, a)
    lg.setLineWidth(1.5)
    for _, arm in ipairs(arms) do
        local ax, ay = cx + arm[2] * a - a / 2, cy + arm[3] * a - a / 2
        if arm[4] then
            Gfx.color(C.good)
            lg.rectangle("fill", ax, ay, a, a, 3, 3)
        else
            Gfx.color(Input.isDown(arm[1]) and C.warn or C.line)
            lg.rectangle("line", ax + 1, ay + 1, a - 2, a - 2, 3, 3)
        end
    end
    lg.setLineWidth(1)
    if w >= 200 then
        Gfx.color(C.text)
        Gfx.text(T("dir." .. dx .. "," .. dy), x + 76, y + 30, 13)
        Gfx.color(app.game.autoFire and C.accent or C.dim)
        Gfx.text(T(app.game.autoFire and "panel.auto_on" or "panel.auto_off"), x + 76, y + 52, 11)
    end
end

local function sectionLast(app, x, y, w)
    caption(T("panel.last"), x, y)
    if Input.lastRaw then
        local fresh = (love.timer.getTime() - Input.lastRawAt) < 0.25
        Gfx.color(fresh and C.good or C.accent)
        Gfx.text(Gfx.fit(Input.label(Input.lastRaw), 16, w), x, y + 14, 16)
    else
        Gfx.color(C.dim)
        Gfx.text(T("panel.none"), x, y + 14, 16)
    end
end

local function sectionPad(app, x, y, w)
    caption(T("panel.pad"), x, y)
    local name, gamepad = Input.padInfo()
    if name then
        Gfx.color(C.text)
        Gfx.text(Gfx.fit(name, 11, w), x, y + 14, 11)
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(T(gamepad and "panel.as_gamepad" or "panel.as_joystick"), 10, w), x, y + 29, 10)
    else
        Gfx.color(C.warn)
        Gfx.text(Gfx.fit(T("panel.no_pad"), 11, w), x, y + 14, 11)
        Gfx.color(C.dim)
        Gfx.text(T("panel.keyboard"), x, y + 29, 10)
    end
end

local function sectionHelp(app, x, y, w)
    if Profiles.error then
        Gfx.color(C.bad)
        Gfx.text(Gfx.fit(T("panel.save_error"), 10, w), x, y, 10)
        return
    end
    Gfx.color(C.dim)
    Gfx.text(Gfx.fit(T("panel.help1"), 10, w), x, y, 10)
    Gfx.text(Gfx.fit(T("panel.help2"), 10, w), x, y + 13, 10)
end

local function separator(x, y, w)
    Gfx.color(C.line, 0.6)
    lg.rectangle("fill", x, y, w, 1)
end

function Panel.draw(app, x, y, w, h, mode)
    Gfx.color(C.panel)
    lg.rectangle("fill", x, y, w, h)
    if mode == "side" then
        local px, pw = x + 14, w - 28
        Gfx.color(C.accent)
        Gfx.text(T("title"), px, y + 12, 12)
        sectionProfile(app, px, y + 36, pw)
        separator(px, y + 96, pw)
        sectionStats(app, px, y + 104, pw)
        separator(px, y + 220, pw)
        sectionActions(app, px, y + 228, pw, true)
        separator(px, y + 420, pw)
        sectionCross(app, px, y + 428, pw)
        separator(px, y + 512, pw)
        sectionLast(app, px, y + 520, pw)
        sectionPad(app, px, y + 562, pw)
        sectionHelp(app, px, y + 610, pw)
    else
        -- Trois colonnes sous l'aire de jeu.
        sectionProfile(app, x + 10, y + 8, 140)
        sectionStats(app, x + 10, y + 68, 140)
        sectionHelp(app, x + 10, y + 190, 140)
        sectionActions(app, x + 162, y + 8, 174, false)
        sectionCross(app, x + 348, y + 8, 124)
        sectionLast(app, x + 348, y + 100, 124)
        sectionPad(app, x + 348, y + 146, 124)
    end
end

return Panel
