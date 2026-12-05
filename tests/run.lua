-- Banc de test hors LÖVE : faux module `love` strict (toute fonction inconnue
-- ou tout argument invalide lève une erreur), puis scénarios de bout en bout.
-- À lancer depuis le dossier du projet : lua test.lua

local clock = 0
local files = {}
local joysticks = {}
local win = { w = 900, h = 720 }
local quitCalled = false
local fontMissing = false
local FONT = "assets/fonts/NotoSansJP-Regular.otf"
local depth = 0
local drawCalls = 0

local function isnum(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function nums(name, ...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if not isnum(v) then error(name .. ": argument " .. i .. " invalide (" .. tostring(v) .. ")", 3) end
    end
end

local function strict(name, t)
    return setmetatable(t, { __index = function(_, k) error("API inconnue : " .. name .. "." .. tostring(k), 2) end })
end

local Font = {}
Font.__index = Font
function Font:getWidth(s) assert(type(s) == "string", "getWidth: chaîne attendue") return #s * self.px * 0.55 end
function Font:getHeight() return self.px * 1.2 end
function Font:hasGlyphs(s) assert(type(s) == "string") return self.data ~= nil end
function Font:setFallbacks(f) assert(getmetatable(f) == Font and f.px == self.px, "setFallbacks: même taille attendue") self.fallback = f end

local graphics = strict("love.graphics", {
    getDimensions = function() return win.w, win.h end,
    setBackgroundColor = function(c) assert(type(c) == "table" and isnum(c[1])) end,
    setLineStyle = function(s) assert(s == "smooth" or s == "rough") end,
    setLineWidth = function(w) nums("setLineWidth", w) end,
    setColor = function(r, g, b, a)
        nums("setColor", r, g, b, a)
        for _, v in ipairs({ r, g, b, a }) do assert(v >= 0 and v <= 1.0001, "setColor hors 0..1 : " .. v) end
    end,
    rectangle = function(mode, x, y, w, h, rx, ry)
        assert(mode == "fill" or mode == "line", "rectangle: mode")
        nums("rectangle", x, y, w, h)
        assert(w >= 0 and h >= 0, "rectangle: taille négative")
        if rx ~= nil then nums("rectangle", rx, ry) end
        drawCalls = drawCalls + 1
    end,
    circle = function(mode, x, y, r)
        assert(mode == "fill" or mode == "line", "circle: mode")
        nums("circle", x, y, r)
        assert(r >= 0, "circle: rayon négatif")
        drawCalls = drawCalls + 1
    end,
    polygon = function(mode, ...)
        assert(mode == "fill" or mode == "line", "polygon: mode")
        assert(select("#", ...) >= 6 and select("#", ...) % 2 == 0, "polygon: nombre de coordonnées")
        nums("polygon", ...)
        drawCalls = drawCalls + 1
    end,
    line = function(...) assert(select("#", ...) >= 4) nums("line", ...) drawCalls = drawCalls + 1 end,
    print = function(s, x, y, r, sx, sy)
        assert(type(s) == "string" or type(s) == "number", "print: texte invalide " .. tostring(s))
        nums("print", x, y, r, sx, sy)
        drawCalls = drawCalls + 1
    end,
    printf = function(s, x, y, limit, align, r, sx, sy)
        assert(type(s) == "string" or type(s) == "number", "printf: texte invalide " .. tostring(s))
        nums("printf", x, y, limit, r, sx, sy)
        assert(align == "left" or align == "center" or align == "right", "printf: alignement")
        assert(limit > 0, "printf: limite")
        drawCalls = drawCalls + 1
    end,
    push = function() depth = depth + 1 end,
    pop = function() depth = depth - 1 assert(depth >= 0, "pop sans push") end,
    translate = function(x, y) nums("translate", x, y) end,
    rotate = function(a) nums("rotate", a) end,
    scale = function(s) nums("scale", s) assert(s > 0) end,
    setScissor = function(x, y, w, h)
        if x ~= nil then nums("setScissor", x, y, w, h) assert(w >= 0 and h >= 0, "scissor négatif") end
    end,
    transformPoint = function(x, y) nums("transformPoint", x, y) return x, y end,
    newFont = function(a, b)
        local px = b or a
        if b then assert(type(a) == "table" and a.isFileData, "newFont: FileData attendu") end
        nums("newFont", px)
        assert(px == math.floor(px) and px >= 1, "newFont: taille")
        return setmetatable({ px = px, data = b and a or nil }, Font)
    end,
    setFont = function(f) assert(getmetatable(f) == Font, "setFont") end,
})

local RNG = {}
RNG.__index = RNG
function RNG:random(a, b)
    self.s = (self.s * 1103515245 + 12345) % 2147483648
    local u = self.s / 2147483648
    if not a then return u end
    if not b then a, b = 1, a end
    return a + math.floor(u * (b - a + 1))
end

love = strict("love", {
    graphics = graphics,
    timer = strict("love.timer", { getTime = function() return clock end }),
    keyboard = strict("love.keyboard", {
        getKeyFromScancode = function(sc) assert(type(sc) == "string") return sc end,
        setKeyRepeat = function(b) assert(type(b) == "boolean") end,
    }),
    joystick = strict("love.joystick", { getJoysticks = function() return joysticks end }),
    filesystem = strict("love.filesystem", {
        getInfo = function(n)
            if n == FONT then
                local f = not fontMissing and io.open(n, "rb")
                if f then f:close() return { type = "file" } end
                return nil
            end
            return files[n] and { type = "file" } or nil
        end,
        load = function(n) return load(files[n], n) end,
        write = function(n, data) assert(type(data) == "string") files[n] = data return true end,
        newFileData = function(path, extra) assert(path == FONT and extra == nil, "newFileData: chemin inattendu") return { isFileData = true } end,
    }),
    math = strict("love.math", {
        newRandomGenerator = function(seed) nums("rng", seed) return setmetatable({ s = seed % 2147483648 }, RNG) end,
    }),
    window = strict("love.window", {
        getFullscreen = function() return false end,
        setFullscreen = function() return true end,
    }),
    event = strict("love.event", { quit = function() quitCalled = true end }),
})
-- Les callbacks sont des champs absents au départ : on lève la protection pour eux.
setmetatable(love, nil)

local function fakePad(name, gamepad, axes)
    return {
        isGamepad = function() return gamepad end,
        getName = function() return name end,
        getAxisCount = function() return #(axes or {}) end,
        getAxis = function(_, i) return axes[i] end,
        isConnected = function() return true end,
    }
end

----------------------------------------------------------------------------
-- Outils
----------------------------------------------------------------------------

local Input, Profiles, Game, Remap, Menu, Patterns, I18n

local function boot()
    for k in pairs(package.loaded) do
        if k:match("^src%.") then package.loaded[k] = nil end
    end
    dofile("main.lua")
    Input, Profiles, Game = require("src.input"), require("src.profiles"), require("src.game")
    Remap, Menu, Patterns = require("src.remap"), require("src.menu"), require("src.patterns")
    I18n = require("src.i18n")
    love.load()
end

local function frame(n)
    for _ = 1, (n or 1) do
        clock = clock + 1 / 60
        love.update(1 / 60)
        depth = 0
        love.draw()
        assert(depth == 0, "push/pop déséquilibrés")
    end
end

local function key(k, sc) love.keypressed(k, sc or k, false) end
local function keyup(k, sc) love.keyreleased(k, sc or k) end
local function tap(k, sc) key(k, sc) frame(2) keyup(k, sc) frame(2) end

local passed = 0
local function check(cond, label)
    if not cond then error("ÉCHEC : " .. label, 2) end
    passed = passed + 1
end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- Accès à l'état interne de main.lua via la fonction d'affichage.
local Render
local function app()
    Render = require("src.render")
    local captured
    local original = Render.draw
    Render.draw = function(a) captured = a original(a) end
    love.draw()
    Render.draw = original
    return captured
end

----------------------------------------------------------------------------
-- 1. Démarrage sans manette, toutes les mises en page
----------------------------------------------------------------------------
boot()
local A = app()
check(A.state == "game" and A.game.phase == "ready", "démarre en entraînement libre")
check(Input.padInfo() == nil, "aucune manette détectée")
for _, size in ipairs({ { 900, 720 }, { 480, 360 }, { 1080, 1920 }, { 3840, 1080 }, { 700, 700 } }) do
    win.w, win.h = size[1], size[2]
    for _, rot in ipairs({ 0, 1, 3 }) do
        Profiles.data.settings.rotation = rot
        frame(3)
    end
end
Profiles.data.settings.rotation = 0
win.w, win.h = 900, 720
check(drawCalls > 500, "l'affichage dessine quelque chose")

----------------------------------------------------------------------------
check(I18n.lang == "en" and Profiles.data.settings.lang == "en", "première utilisation : anglais")
check(Profiles.active().name == "Default" and Profiles.data.profiles[2].name == "Profile 2", "noms de profil par défaut en anglais")
-- 2. Clavier : déplacement, diagonales, priorité à la dernière entrée
----------------------------------------------------------------------------
local p = A.game.player
local x0, y0 = p.x, p.y
key("right") frame(30) keyup("right")
check(near(p.x - x0, 150), "30 ticks à droite = 150 unités (" .. (p.x - x0) .. ")")
x0, y0 = p.x, p.y
key("left") key("up") frame(30) keyup("left") keyup("up")
local d = 150 * 0.70710678
check(near(x0 - p.x, d) and near(y0 - p.y, d), "diagonale normalisée")
check(near(math.sqrt((x0 - p.x) ^ 2 + (y0 - p.y) ^ 2), 150), "diagonale pas plus rapide qu'un axe")

key("left") frame(1)
check(Input.direction() == -1, "gauche seule")
key("right") frame(1)
check(Input.direction() == 1, "gauche puis droite : droite l'emporte")
keyup("right") frame(1)
check(Input.direction() == -1, "droite relâchée : gauche reprend")
key("right") frame(1) keyup("left") frame(1) key("left") frame(1)
check(Input.direction() == -1, "droite puis gauche : gauche l'emporte")
keyup("left") keyup("right") frame(1)
check(Input.direction() == 0, "neutre")
key("up") key("down") frame(1)
local _, dy = Input.direction()
check(dy == 1, "haut puis bas : bas l'emporte")
keyup("up") keyup("down")

-- Focus : plus lent, zone de collision affichée (dessin sans erreur).
x0 = p.x
key("lshift") key("right") frame(30) keyup("right") keyup("lshift")
check(near(p.x - x0, 62.5), "focus : 125 unités par seconde")

-- Tir maintenu, tir auto, bombe en entraînement libre.
key("z") frame(10)
check(#A.game.shots > 0, "tir maintenu")
keyup("z") frame(80)
check(#A.game.shots == 0, "plus de tirs après relâchement")
tap("c")
check(A.game.autoFire == true, "tir auto activé")
frame(10)
check(#A.game.shots > 0, "tir auto tire sans appui")
tap("c")
check(A.game.autoFire == false, "tir auto désactivé")
tap("x")
check(A.game.bombCd > 0 and A.game.bombStock == 3, "bombe libre hors session, stock intact")

----------------------------------------------------------------------------
-- 3. Gamepad : branchement à chaud, profil par défaut
----------------------------------------------------------------------------
local pad = fakePad("Xbox 360 Controller", true)
joysticks[1] = pad
love.joystickadded(pad)
frame(2)
local name, kind = Input.padInfo()
check(name == "Xbox 360 Controller" and kind == true, "manette reconnue comme gamepad")
love.gamepadpressed(pad, "dpleft") frame(1)
check(Input.isDown("left") and Input.lastRaw == "pad:dpleft", "croix gauche")
-- Un gamepad émet aussi les événements bruts : ils doivent être ignorés.
love.joystickpressed(pad, 14)
love.joystickhat(pad, 1, "l")
love.joystickaxis(pad, 1, -1)
check(Input.lastRaw == "pad:dpleft", "événements bruts d'un gamepad ignorés")
love.gamepadreleased(pad, "dpleft") frame(1)
check(not Input.isDown("left"), "croix relâchée")
love.gamepadpressed(pad, "a") frame(8)
check(Input.isDown("fire") and #A.game.shots > 0, "A = tir")
love.gamepadreleased(pad, "a")
-- Directions sur le stick gauche et gâchette : identifiants d'axe avec hystérésis.
love.gamepadaxis(pad, "leftx", 0.9) frame(1)
check(Input.lastRaw == "pad:leftx+", "axe gauche +")
love.gamepadaxis(pad, "leftx", 0.45) frame(1)
check(Input.lastRaw == "pad:leftx+", "hystérésis : toujours actif à 0,45")
love.gamepadaxis(pad, "leftx", -0.9) frame(1)
check(Input.lastRaw == "pad:leftx-", "axe gauche -")
love.gamepadaxis(pad, "leftx", 0) frame(1)
love.gamepadaxis(pad, "triggerleft", 1) frame(1)
check(Input.lastRaw == "pad:triggerleft+", "gâchette")
love.gamepadaxis(pad, "triggerleft", 0) frame(1)

----------------------------------------------------------------------------
-- 4. Mode attribution
----------------------------------------------------------------------------
-- Disposition « directions à droite, actions à gauche ».
local layout = { "y", "a", "x", "b", "dpleft", "dpdown", "dpright", "dpup", "start", "back" }
local function pressPad(button)
    clock = clock + 0.2
    love.gamepadpressed(pad, button) frame(1) love.gamepadreleased(pad, button) frame(1)
end

-- 4a. Échap annule sans rien modifier.
key("f5") frame(2)
check(A.state == "remap", "F5 ouvre l'attribution")
pressPad("rightshoulder") pressPad("leftshoulder")
check(Remap.pending.up == "pad:rightshoulder" and Remap.index == 3, "captures successives")
key("escape") frame(2)
check(A.state == "game" and Profiles.active().pad.up == "pad:dpup", "Échap : rien n'est modifié")

-- 4b. Rebond : un second appui dans la foulée n'est pas capturé.
key("f5") frame(2)
clock = clock + 0.2
love.gamepadpressed(pad, "y") love.gamepadreleased(pad, "y")
love.gamepadpressed(pad, "y") love.gamepadreleased(pad, "y")
check(Remap.index == 2, "le verrou filtre le double appui")
key("escape") frame(2)

-- 4c. Conflit signalé, puis recommencer.
key("f5") frame(2)
for i = 1, 10 do pressPad(i == 6 and "a" or layout[i]) end   -- focus et bas sur A
check(Remap.stage == "summary", "récapitulatif après dix captures")
local conflicts, involved = Remap.conflicts()
check(#conflicts == 1 and conflicts[1].id == "pad:a" and involved.down and involved.focus, "conflit détecté")
clock = clock + 0.2
love.gamepadpressed(pad, "dpleft") love.gamepadreleased(pad, "dpleft")
check(A.state == "remap", "pas de validation à la manette en cas de conflit")
frame(2)
key("backspace") frame(2)
check(Remap.stage == "capture" and Remap.index == 1 and next(Remap.pending) == nil, "Retour arrière recommence")

-- 4d. Attribution complète, Tab passe une action, validation avec le nouveau Tir.
for i = 1, 8 do pressPad(layout[i]) end
key("tab") frame(1)          -- Pause : garder
pressPad("back")
check(Remap.stage == "summary" and #Remap.conflicts() == 0, "attribution sans conflit")
check(Remap.pending.pause == nil, "action passée")
pressPad("dpleft")           -- nouvelle touche de Tir
check(A.state == "game", "validée par la nouvelle touche de Tir")
local bp = Profiles.active().pad
check(bp.up == "pad:y" and bp.right == "pad:b" and bp.fire == "pad:dpleft" and bp.pause == "pad:start",
    "attributions enregistrées")
check(Profiles.active().key.up == "key:up", "repli clavier conservé")
love.gamepadpressed(pad, "y") frame(1)
local _, dy2 = Input.direction()
check(dy2 == -1, "Y = haut après réattribution")
love.gamepadreleased(pad, "y") frame(1)

-- 4e. Capture d'une touche du clavier : va dans l'emplacement clavier.
key("f5") frame(2)
clock = clock + 0.2
key("i") keyup("i") frame(1)
check(Remap.pending.up == "key:i", "touche clavier capturée")
key("f7") frame(1)
check(Remap.message ~= nil and Remap.index == 2, "touche F réservée refusée")
for _ = 2, 10 do key("tab") frame(1) end
check(Remap.stage == "summary", "récapitulatif")
key("return") frame(2)
check(A.state == "game" and Profiles.active().key.up == "key:i" and Profiles.active().pad.up == "pad:y",
    "clavier réattribué sans toucher à la manette")

----------------------------------------------------------------------------
-- 5. Profils : sélection, renommage, persistance
----------------------------------------------------------------------------
key("f2") frame(2)
check(Profiles.data.active == 2 and Profiles.active().pad.up == "pad:dpup", "F2 : profil 2 par défaut")
love.gamepadpressed(pad, "dpup") frame(1)
local _, dy3 = Input.direction()
check(dy3 == -1, "attributions du profil 2 appliquées")
love.gamepadreleased(pad, "dpup")
key("f6") frame(2)
check(A.state == "rename", "F6 ouvre le renommage")
for _ = 1, 20 do love.keypressed("backspace", "backspace", true) end
for ch in ("Main droite é"):gmatch("[%z\1-\127\194-\244][\128-\191]*") do love.textinput(ch) end
love.keypressed("backspace", "backspace", false)   -- efface « é » (2 octets)
love.textinput("è")
frame(2)
key("return") frame(2)
check(A.state == "game" and Profiles.active().name == "Main droite è", "profil renommé : " .. Profiles.active().name)
for _ = 1, 30 do love.textinput("x") end
key("f6") frame(1)
for _ = 1, 30 do love.textinput("x") end
check(require("utf8").len(A.renameText) == 16, "nom limité à 16 caractères")
key("escape") frame(1)
check(Profiles.active().name == "Main droite è", "Échap annule le renommage")
key("f1") frame(2)

-- Redémarrage complet : tout est relu depuis la sauvegarde.
check(files["save.lua"] ~= nil, "fichier de sauvegarde écrit")
love.quit()
boot()
A = app()
check(Profiles.data.active == 1 and Profiles.active().pad.fire == "pad:dpleft", "attributions conservées")
check(Profiles.active().key.up == "key:i", "clavier conservé")
check(Profiles.data.profiles[2].name == "Main droite è", "nom conservé")

-- Sauvegarde corrompue ou hostile : retour aux valeurs par défaut, sans erreur.
local saved = files["save.lua"]
for _, bad in ipairs({ "ceci n'est pas du lua", "return 42", "return { profiles = { { pad = 3, best = { x = 1 } } }, active = 99 }", "error('boum')" }) do
    files["save.lua"] = bad
    boot()
    frame(2)
    check(Profiles.data.active == 1 and Profiles.active().pad.fire == "pad:a", "sauvegarde invalide tolérée")
end
files["save.lua"] = saved
boot()
A = app()

-- Legacy file name: read when save.lua does not exist, then rewritten as save.lua.
files["sauvegarde.lua"], files["save.lua"] = saved, nil
boot()
A = app()
check(Profiles.active().pad.fire == "pad:dpleft" and Profiles.data.profiles[2].name == "Main droite è", "legacy save file read")
Profiles.save()
check(files["save.lua"] ~= nil and files["save.lua"]:find("Pad Dojo save file", 1, true) ~= nil, "save.lua written with English header")
files["sauvegarde.lua"] = "return 42"
boot()
A = app()
check(Profiles.active().pad.fire == "pad:dpleft", "save.lua takes precedence over the legacy file")
files["sauvegarde.lua"] = nil

----------------------------------------------------------------------------
-- 6. Déterminisme des motifs
----------------------------------------------------------------------------
local function signature(seed, level, duration, script)
    local g = Game.new()
    g:configure(level, duration, seed)
    g:start()
    local log, count, peak = {}, 0, 0
    local spawn = g.spawnBullet
    g.spawnBullet = function(self, x, y, angle, speed, kind)
        count = count + 1
        log[#log + 1] = string.format("%d:%.4f:%.4f:%.5f:%s", self.tick, x, y, angle, kind)
        return spawn(self, x, y, angle, speed, kind)
    end
    local inp = { dx = 0, dy = 0, fire = false, focus = false }
    while g.phase == "run" do
        if script then script(g, inp) end
        g:step(inp)
        if #g.bullets > peak then peak = #g.bullets end
    end
    return table.concat(log, "|"), count, peak, g
end

local s1, n1, peak1, g1 = signature(1, 2, 60)
local s2 = signature(1, 2, 60)
check(s1 == s2 and n1 > 100, "même graine, même difficulté : même séquence (" .. n1 .. " projectiles)")
check(signature(2, 2, 60) ~= s1, "graine différente : séquence différente")
check(signature(1, 3, 60) ~= s1, "difficulté différente : séquence différente")
check(g1.result and g1.tick == 3600, "session de 60 s = 3600 ticks")

-- Le calendrier ne dépend pas du joueur ; 60 s est le début exact de 120 s.
local function describe(list, limit)
    local out = {}
    for _, e in ipairs(list) do
        if not limit or e.tick < limit then
            out[#out + 1] = e.tick .. e.shape .. e.x .. e.kind .. string.format("%.4f", e.phase)
        end
    end
    return table.concat(out, "|"), #out
end
local short = Patterns.schedule(7, 2, 60)
local long = Patterns.schedule(7, 2, 120)
local sa, na = describe(short)
local sb = describe(long, short[#short].tick + 1)
check(sa == sb and na > 10, "le calendrier de 60 s est le début de celui de 120 s")
local kinds = {}
for _, e in ipairs(short) do kinds[e.kind] = (kinds[e.kind] or 0) + 1 end
check(kinds.aimed and kinds.ring and kinds.fan, "les trois familles de motifs sont présentes")

-- Un joueur actif (déplacement, tir, bombes) rejoue à l'identique.
local function player(g, inp)
    local t = g.tick
    inp.dx = (math.floor(t / 40) % 3) - 1
    inp.dy = (math.floor(t / 90) % 3) - 1
    inp.fire = true
    inp.focus = (math.floor(t / 200) % 2) == 1
    if t % 700 == 350 then g.bombRequested = true end
end
local p1, _, _, ga = signature(5, 3, 60, player)
local p2, _, _, gb = signature(5, 3, 60, player)
check(p1 == p2, "mêmes entrées : même partie")
for _, k in ipairs({ "hits", "bombs", "graze", "kills" }) do
    check(ga.result[k] == gb.result[k], "mesure reproductible : " .. k)
end
check(ga.result.bombs == 3 and ga.result.kills > 0, "bombes limitées à 3, ennemis détruits")

print("--- équilibre (joueur immobile / joueur actif) ---")
for level = 1, 3 do
    local _, n, peak, g = signature(1, level, 60)
    local _, _, _, h = signature(1, level, 60, player)
    print(string.format("%-9s projectiles %4d  max à l'écran %3d  immobile: impacts %2d frôl. %3d | actif: impacts %2d frôl. %3d détruits %2d",
        "niveau " .. level, n, peak, g.result.hits, g.result.graze, h.result.hits, h.result.graze, h.result.kills))
end
local n60 = select(2, describe(Patterns.schedule(1, 1, 60)))
local n60h = select(2, describe(Patterns.schedule(1, 3, 60)))
check(n60h > n60, "plus dense en difficile qu'en facile")

----------------------------------------------------------------------------
-- 7. Session complète dans l'application, records, tableau, menu
----------------------------------------------------------------------------
key("return") frame(1)
check(A.game.phase == "run", "Entrée lance la session")
key("return") frame(1)
check(A.game.tick == 2, "Entrée n'interrompt pas une session en cours")
love.gamepadpressed(pad, "x") frame(1) love.gamepadreleased(pad, "x")   -- X = gauche dans ce profil
frame(400)
key("x") frame(1) keyup("x")   -- bombe au clavier
check(A.game.stats.bombs == 1 and A.game.bombStock == 2 and #A.game.bullets == 0, "bombe : projectiles effacés, stock décompté")
key("x") frame(1) keyup("x")
check(A.game.stats.bombs == 1, "délai de recharge respecté")

-- Pause par Échap, navigation, reprise.
key("escape") frame(2)
check(A.state == "pause", "Échap met en pause")
local tickPaused = A.game.tick
frame(30)
check(A.game.tick == tickPaused, "le chronomètre s'arrête en pause")
key("down") frame(1) keyup("down")
check(Menu.index == 2, "flèches dans le menu")
key("up") frame(1) keyup("up")
key("escape") frame(1)
check(A.state == "game", "reprise")

-- Débranchement à chaud pendant la session : pause automatique.
joysticks[1] = nil
love.joystickremoved(pad) frame(2)
check(A.state == "pause" and Input.padInfo() == nil, "débranchement : pause et message")
joysticks[1] = pad
love.joystickadded(pad) frame(2)
check(Input.padInfo() == "Xbox 360 Controller", "rebranchement détecté")
love.gamepadpressed(pad, "start") frame(1) love.gamepadreleased(pad, "start")
check(A.state == "game", "Pause (manette) reprend depuis le menu")

-- Redémarrage rapide.
love.gamepadpressed(pad, "back") frame(1) love.gamepadreleased(pad, "back")
check(A.game.phase == "run" and A.game.tick <= 2 and A.game.stats.bombs == 0, "redémarrage rapide")

-- Jusqu'à la fin.
local guard = 0
while A.game.phase == "run" do frame(20) guard = guard + 1 assert(guard < 400) end
check(A.game.phase == "done" and A.lastResult and A.lastResult.best == true, "fin de session, premier record")
frame(5)
local first = A.lastResult.result
check(Profiles.best(1, "session", 2, 60).hits == first.hits, "record enregistré")

key("tab") frame(3)
check(A.state == "table", "Tab ouvre le tableau")
key("tab") frame(2)
check(A.state == "game" and A.game.phase == "done", "retour aux résultats")

-- Seconde session identique (joueur immobile) : même résultat, pas de nouveau record.
key("return") frame(1)
while A.game.phase == "run" do frame(20) end
check(A.lastResult.result.hits == first.hits and A.lastResult.result.graze == first.graze,
    "même graine, mêmes entrées : mêmes mesures")
check(A.lastResult.best == false, "résultat égal : pas de nouveau record")
frame(3)

-- Menu de pause : chaque ligne, à la manette (profil 1 : Y haut, A bas, X gauche, B droite, croix gauche = tir).
key("escape") frame(2)
local function nav(button) love.gamepadpressed(pad, button) frame(1) love.gamepadreleased(pad, button) frame(1) end
local function goto_(text)
    for _ = 1, 20 do
        if Menu.items[Menu.index].id == text then return end
        nav("a")
    end
    error("ligne introuvable : " .. text)
end
goto_("menu.difficulty") nav("b")
check(Profiles.data.settings.difficulty == 3 and A.game.phase == "ready", "difficulté changée, session réinitialisée")
nav("x") nav("x")
check(Profiles.data.settings.difficulty == 1, "difficulté : gauche")
goto_("menu.duration") nav("dpleft")
check(Profiles.data.settings.duration == 120 and A.game.total == 7200, "durée 120 s")
goto_("menu.seed") nav("b")
check(Profiles.data.settings.seed == 2, "graine + 1")
nav("dpleft")
check(Profiles.data.settings.seed ~= 2, "nouvelle graine aléatoire")
goto_("menu.rotation") nav("b") frame(2)
check(Profiles.data.settings.rotation == 1, "rotation 90° horaire")
nav("b") frame(2)
check(Profiles.data.settings.rotation == 3, "rotation 90° antihoraire")
nav("b")
check(Profiles.data.settings.rotation == 0, "rotation aucune")
goto_("menu.profile") nav("b")
check(Profiles.data.active == 2, "profil suivant")
love.gamepadpressed(pad, "dpleft") frame(1) love.gamepadreleased(pad, "dpleft")   -- profil 2 : croix
check(Profiles.data.active == 1, "profil précédent (attributions du profil 2)")
goto_("menu.table") nav("dpleft") frame(2)
check(A.state == "table", "tableau depuis le menu")
key("escape") frame(1)
check(A.state == "pause", "retour au menu")
goto_("menu.remap") nav("dpleft") frame(2)
check(A.state == "remap", "attribution depuis le menu")
key("escape") frame(1)
check(A.state == "pause", "retour au menu après annulation")
goto_("menu.rename") nav("dpleft") frame(2)
check(A.state == "rename", "renommage depuis le menu")
key("escape") frame(1)
goto_("menu.clear") nav("dpleft") frame(1)
check(Menu.armed and Profiles.best(1, "session", 2, 60) ~= nil, "effacement : confirmation demandée")
nav("dpleft") frame(1)
check(Profiles.best(1, "session", 2, 60) == nil, "records effacés")
goto_("menu.restart") nav("dpleft") frame(2)
check(A.state == "game" and A.game.phase == "run", "redémarrage depuis le menu")
key("escape") frame(1)
goto_("menu.quit") nav("dpleft")
check(quitCalled, "quitter")
key("escape") frame(1)

-- Touches F en jeu.
key("f7") key("f8") key("f9") key("f10") key("f10") key("f10") key("f11") frame(3)
check(A.game.phase == "ready" and Profiles.data.settings.duration == 60, "touches F : réglages")
key("f3") frame(1)
check(Profiles.data.active == 3, "F3")
key("f1") frame(1)

-- Perte de focus pendant une session : pause, touches relâchées.
key("return") key("right") frame(5)
love.focus(false) frame(2)
check(A.state == "pause" and not Input.isDown("right"), "perte de focus : pause et relâchement")
keyup("right") key("escape") frame(1)

----------------------------------------------------------------------------
-- 8. Repli joystick brut (manette non reconnue comme gamepad)
----------------------------------------------------------------------------
joysticks[1] = nil
love.joystickremoved(pad)
local raw = fakePad("Generic USB Joystick", false, { 0, 0, -1 })
joysticks[1] = raw
love.joystickadded(raw) frame(2)
check(select(2, Input.padInfo()) == false, "joystick brut détecté")
love.joystickpressed(raw, 3) frame(1)
check(Input.lastRaw == "joy:b3", "bouton brut")
love.joystickreleased(raw, 3)
love.joystickhat(raw, 1, "lu") frame(1)
love.joystickhat(raw, 1, "u") frame(1)
love.joystickhat(raw, 1, "ru") frame(1)
check(Input.lastRaw == "joy:h1r", "hat : diagonales décomposées (" .. tostring(Input.lastRaw) .. ")")
love.joystickhat(raw, 1, "c")
love.joystickaxis(raw, 2, -1) frame(1)
check(Input.lastRaw == "joy:a2-", "axe brut")
love.joystickaxis(raw, 2, 0)
love.joystickaxis(raw, 3, -0.9) frame(1)
check(Input.lastRaw == "joy:a2-", "gâchette au repos à -1 : pas d'entrée fantôme")
love.joystickaxis(raw, 3, 1) frame(1)
check(Input.lastRaw == "joy:a3+", "gâchette brute enfoncée")
love.joystickaxis(raw, 3, -1)

-- Attribution complète au joystick brut : boutons, hat et axe.
key("f5") frame(2)
local function rawPress(fn) clock = clock + 0.2 fn() frame(1) end
rawPress(function() love.joystickhat(raw, 1, "u") end) love.joystickhat(raw, 1, "c")
rawPress(function() love.joystickhat(raw, 1, "d") end) love.joystickhat(raw, 1, "c")
rawPress(function() love.joystickaxis(raw, 1, -1) end) love.joystickaxis(raw, 1, 0)
rawPress(function() love.joystickaxis(raw, 1, 1) end) love.joystickaxis(raw, 1, 0)
for b = 1, 6 do rawPress(function() love.joystickpressed(raw, b) end) love.joystickreleased(raw, b) end
check(Remap.stage == "summary" and #Remap.conflicts() == 0, "attribution au joystick brut")
key("return") frame(2)
local rp = Profiles.active().pad
check(rp.up == "joy:h1u" and rp.left == "joy:a1-" and rp.fire == "joy:b1" and rp.restart == "joy:b6",
    "hat, axes et boutons bruts attribués")
love.joystickaxis(raw, 1, 1) frame(1)
check(Input.direction() == 1, "axe brut = droite")
love.joystickaxis(raw, 1, 0)

----------------------------------------------------------------------------
-- 9. Langues
----------------------------------------------------------------------------
-- Toutes les clés existent dans les trois langues, avec les mêmes %s et %d.
local function specs(s)
    local out = {}
    for spec in s:gmatch("%%[%a]") do out[#out + 1] = spec end
    return table.concat(out)
end
local count = 0
for k, fr in pairs(I18n.STRINGS.fr) do
    count = count + 1
    for _, lang in ipairs({ "en", "ja" }) do
        local other = I18n.STRINGS[lang][k]
        check(other ~= nil, "clé absente en " .. lang .. " : " .. k)
        check(specs(fr) == specs(other), "formats différents en " .. lang .. " : " .. k)
    end
end
for _, lang in ipairs({ "en", "ja" }) do
    for k in pairs(I18n.STRINGS[lang]) do check(I18n.STRINGS.fr[k] ~= nil, "clé en trop en " .. lang .. " : " .. k) end
end
-- Toutes les clés utilisées dans le code existent.
local used = 0
for _, path in ipairs({ "main.lua", "src/panel.lua", "src/render.lua", "src/menu.lua" }) do
    local src = io.open(path):read("a")
    for k in src:gmatch('T%("([%w_.]+)"') do
        if k:sub(-1) ~= "." then
            used = used + 1
            check(I18n.STRINGS.fr[k] ~= nil, "clé utilisée mais absente : " .. k .. " (" .. path .. ")")
        end
    end
    for k in src:gmatch('id = "([%w_.]+)"') do check(I18n.STRINGS.fr[k] ~= nil, "libellé de menu absent : " .. k) end
    -- Plus aucun texte accentué en dur hors commentaires.
    for line in src:gmatch("[^\n]+") do
        local code = line:gsub("%-%-.*$", "")
        check(not code:find('"[^"]*[\195][^"]*"'), "texte en dur dans " .. path .. " : " .. line)
    end
end
for _, a in ipairs(Input.ACTIONS) do check(I18n.STRINGS.fr["action." .. a], "action." .. a) end
for dx = -1, 1 do for dy = -1, 1 do check(I18n.STRINGS.fr["dir." .. dx .. "," .. dy], "direction") end end
print(count .. " textes par langue, " .. used .. " utilisations vérifiées")

-- F12 fait le tour des langues ; chaque écran se dessine dans chacune.
check(I18n.japaneseAvailable and I18n.lang == "en", "police japonaise trouvée, anglais par défaut")
check(I18n.t("action.fire") == "Fire" and I18n.t("notice.seed", 7) == "Seed: 7", "textes anglais")
local function allScreens()
    frame(2)
    key("escape") frame(2)                    -- menu
    key("tab") frame(2) key("tab") frame(1)   -- tableau
    key("f6") frame(2) key("escape") frame(1) -- renommage
    key("f5") frame(2)
    for i = 1, 10 do rawPress(function() love.joystickpressed(raw, 1) end) love.joystickreleased(raw, 1) end
    frame(2)                                  -- récapitulatif avec conflits
    key("escape") frame(1) key("escape") frame(1)
    win.w, win.h = 1080, 1920 frame(2) win.w, win.h = 900, 720
end
allScreens()
key("f12") frame(2)
check(I18n.lang == "fr" and Profiles.data.settings.lang == "fr", "F12 : français")
check(I18n.t("action.fire") == "Tir" and I18n.t("notice.seed", 7) == "Graine : 7", "textes français")
allScreens()
key("f12") frame(2)
check(I18n.lang == "ja" and I18n.t("action.fire") == "ショット", "F12 : japonais")
allScreens()
-- La langue est conservée après redémarrage.
love.quit()
boot()
A = app()
check(I18n.lang == "ja", "langue conservée")
key("escape") frame(1)
for _ = 1, 20 do if Menu.items[Menu.index].id == "menu.language" then break end key("down") frame(1) keyup("down") end
key("right") frame(1) keyup("right")
check(I18n.lang == "en", "langue depuis le menu")
key("left") frame(1) keyup("left")
check(I18n.lang == "ja", "langue précédente depuis le menu")
key("escape") frame(1)

-- Fichier de police supprimé : le japonais est sauté, la sauvegarde retombe sur le français.
fontMissing = true
love.quit()
boot()
A = app()
check(not I18n.japaneseAvailable and I18n.lang == "en", "sans police : repli sur l'anglais")
key("f12") frame(2)
check(I18n.lang == "fr", "sans police : français")
key("f12") frame(2)
check(I18n.lang == "en" and A.notice:find("\n"), "sans police : japonais sauté, message affiché")

----------------------------------------------------------------------------
-- 10. Mode vagues d'ennemis
----------------------------------------------------------------------------
local Waves = require("src.waves")
local function waveSig(seed)
    local out = {}
    for i, d in ipairs(Waves.schedule(seed, 60)) do
        out[i] = d.kind .. string.format(":%.5f:%.5f:%.5f:%d", d.a, d.b, d.c, d.side)
    end
    return table.concat(out, "|")
end
check(waveSig(3) == waveSig(3) and waveSig(3) ~= waveSig(4), "suite des vagues fixée par la graine")
local defs = Waves.schedule(3, 60)
local seen = {}
for i = 1, 7 do seen[defs[i].kind] = true end
local distinct = 0
for _ in pairs(seen) do distinct = distinct + 1 end
check(distinct == 7, "les sept premières vagues couvrent les sept formations")
for i = 2, 60 do check(defs[i].kind ~= defs[i - 1].kind, "jamais deux fois la même formation d'affilée") end
for _, def in ipairs(defs) do
    for level = 1, 3 do
        for _, index in ipairs({ 1, 15, 80 }) do
            local list = Waves.spawns(def, level, index)
            check(#list >= 1, "vague non vide")
            for i, ev in ipairs(list) do
                check(ev.dt >= 0 and (i == 1 or ev.dt >= list[i - 1].dt), "apparitions dans l'ordre")
                check(ev.x >= -30 and ev.x <= 510 and ev.hp > 0, "apparition valide (" .. def.kind .. ")")
                if level == 1 then check(ev.fire == nil, "aucun tir isolé en Facile") end
            end
        end
    end
end

local function runWaves(seed, level, duration, script)
    local g = Game.new()
    g:configure(level, duration, seed, "waves")
    g:start()
    local inp = { dx = 0, dy = 0, fire = false, focus = false }
    local order = {}
    local last = 0
    while g.phase == "run" do
        if script then script(g, inp) end
        g:step(inp)
        if g.wave.index ~= last then last = g.wave.index order[#order + 1] = g.waveDefs[last].kind end
    end
    return g, table.concat(order, ",")
end
-- Joueur qui vise le vaisseau le plus bas et tire sans arrêt.
local function hunter(g, inp)
    local p, target = g.player, nil
    for _, e in ipairs(g.enemies) do
        if not target or e.y > target.y then target = e end
    end
    inp.fire, inp.dy = true, 0
    inp.focus = target ~= nil and target.shape == "big"
    if target and math.abs(target.x - p.x) > 6 then inp.dx = (target.x > p.x) and 1 or -1 else inp.dx = 0 end
end
print("--- vagues (joueur immobile / chasseur) ---")
for level = 1, 3 do
    local idle = runWaves(1, level, 60).result
    local g, order = runWaves(1, level, 60, hunter)
    local hunt = g.result
    local again = runWaves(1, level, 60, hunter).result
    print(string.format("niveau %d  immobile: %2d/%2d vagues, %3d échappés, %2d impacts | chasseur: %2d/%2d vagues, moy. %.1f s, %3d détruits, %2d échappés, %2d impacts",
        level, idle.cleared, idle.waves, idle.escaped, idle.hits, hunt.cleared, hunt.waves, hunt.avg / 60, hunt.kills, hunt.escaped, hunt.hits))
    check(idle.mode == "waves" and idle.cleared == 0 and idle.escaped > 10 and idle.kills == 0, "sans tirer : rien n'est nettoyé")
    check(hunt.cleared > 5 and hunt.kills > 30 and hunt.avg > 0, "un joueur actif nettoie des vagues")
    check(hunt.waves > idle.waves, "le rythme dépend du joueur : plus de vagues quand on les détruit vite")
    for _, f in ipairs({ "cleared", "waves", "escaped", "kills", "hits", "avg" }) do
        check(hunt[f] == again[f], "vagues reproductibles : " .. f)
    end
    check(#g.enemies == 0 or g.wave.alive >= 0, "compte des vaisseaux cohérent")
    local expected = {}
    for i = 1, hunt.waves do expected[i] = g.waveDefs[i].kind end
    check(order:sub(1, #table.concat(expected, ",")) == table.concat(expected, ","), "les vagues suivent l'ordre de la graine")
end

-- Dans l'application : Retour arrière change de mode, records séparés.
fontMissing = false
love.quit()
boot()
A = app()
I18n.set("fr")
Profiles.data.settings.difficulty, Profiles.data.settings.duration, Profiles.data.settings.seed = 2, 60, 1
key("backspace") frame(2)
check(Profiles.data.settings.mode == "waves" and A.game.mode == "waves" and A.game.phase == "ready", "Retour arrière : mode vagues")
key("return") frame(3)
check(A.game.phase == "run" and A.game.wave ~= nil, "session de vagues lancée")
key("backspace") frame(1)
check(Profiles.data.settings.mode == "waves" and A.game.phase == "run", "Retour arrière sans effet en pleine session")
key("z") key("lshift")
while A.game.phase == "run" do frame(20) end
keyup("z") keyup("lshift")
frame(3)
local wr = A.lastResult.result
check(wr.mode == "waves" and A.lastResult.best and wr.waves > 5, "résultat de vagues enregistré comme record")
check(Profiles.best(Profiles.data.active, "waves", 2, 60).waves == wr.waves, "record du mode vagues")
local other = Profiles.best(Profiles.data.active, "session", 2, 60)
check(other == nil or other.waves == 0, "le record du mode motifs n'est pas touché")
for _ = 1, 3 do
    frame(2)                                  -- résultats
    key("tab") frame(2) key("tab") frame(1)   -- tableau des vagues
    key("escape") frame(2) key("escape") frame(1)
    key("f12") frame(1)
end
key("return") frame(1)
while A.game.phase == "run" do frame(20) end
frame(2)
check(A.lastResult.best == false and A.lastResult.previous ~= nil, "second passage sans tirer : pas de record")
-- Conservé après redémarrage, puis retour au mode motifs depuis le menu.
love.quit()
boot()
A = app()
check(Profiles.data.settings.mode == "waves" and A.game.mode == "waves", "mode conservé")
check(Profiles.best(Profiles.data.active, "waves", 2, 60).cleared == wr.cleared, "record de vagues conservé")
key("escape") frame(1)
for _ = 1, 20 do if Menu.items[Menu.index].id == "menu.mode" then break end key("down") frame(1) keyup("down") end
key("right") frame(2) keyup("right")
check(Profiles.data.settings.mode == "session" and A.game.mode == "session", "mode changé depuis le menu")
key("escape") frame(1)

print(string.format("%d vérifications réussies, %d appels de dessin", passed, drawCalls))
