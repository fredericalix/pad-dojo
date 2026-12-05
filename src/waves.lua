-- Mode « Vagues d'ennemis » : des formations de vaisseaux se succèdent, la
-- suivante partant dès que la précédente est détruite ou sortie de l'écran.
-- Chaque formation fait travailler un geste : s'aligner vite, balayer, changer
-- de côté, esquiver un piqué, tenir le tir resserré.
-- La suite des formations vient de la graine ; seul le rythme dépend du joueur.
local Waves = {}

local W = 480

local KINDS = { "column", "line", "vee", "cross", "dive", "pincer", "armor" }

-- Par difficulté : vitesse des vaisseaux, attente avant un piqué, pause entre
-- deux vagues (en ticks).
local SPEED = { 0.8, 1.0, 1.25 }
local HOVER = { 55, 40, 28 }
Waves.PAUSE = { 45, 30, 20 }

-- Suite de formations tirée de la graine. Les sept premières vagues passent
-- en revue les sept formations ; ensuite jamais deux fois la même d'affilée.
function Waves.schedule(seed, count)
    local rng = love.math.newRandomGenerator(seed)
    local first = {}
    for i = 1, #KINDS do first[i] = i end
    for i = #KINDS, 2, -1 do
        local j = rng:random(1, i)
        first[i], first[j] = first[j], first[i]
    end

    local list, last = {}, nil
    for i = 1, count do
        local k = first[i]
        if not k then
            repeat k = rng:random(1, #KINDS) until k ~= last
        end
        last = k
        local a, b, c = rng:random(), rng:random(), rng:random()
        local side = (rng:random(0, 1) == 0) and -1 or 1
        list[i] = { kind = KINDS[k], a = a, b = b, c = c, side = side }
    end
    return list
end

-- Liste des apparitions d'une vague : { dt, shape, hp, x, y, move, fire, kind }.
-- « index » est le numéro de la vague : la vitesse monte de 2 % par vague,
-- jusqu'à +60 %.
function Waves.spawns(def, level, index)
    local mult = SPEED[level] * (1 + math.min(index - 1, 30) * 0.02)
    local out = {}

    local function add(dt, shape, hp, x, y, move, fire, kind)
        out[#out + 1] = {
            dt = math.floor(dt + 0.5), order = #out + 1,
            shape = shape, hp = hp, x = x, y = y, move = move, fire = fire, kind = kind,
        }
    end

    local function straight(vx, vy)
        return { kind = "straight", vx = vx * mult, vy = vy * mult }
    end

    -- Tir visé isolé : aucun en Facile, un en Normal, deux en Difficile.
    local function shot(delay, count)
        if level < 2 then return nil end
        return { t = delay, n = count or (level - 1) }
    end

    local kind = def.kind
    if kind == "column" then
        -- File indienne sur une colonne : s'aligner vite dessous.
        local x = 50 + def.a * 380
        local n = 4 + math.floor(def.b * 3)
        for i = 1, n do
            add((i - 1) * 18 / mult, "square", 3, x, -24, straight(0, 2.0), (i % 2 == 1) and shot(35 + i * 6) or nil)
        end
    elseif kind == "line" then
        -- Rangée sur toute la largeur : balayer en tirant.
        local n = 5 + math.floor(def.b * 3)
        local shift = (def.a - 0.5) * 40
        for i = 1, n do
            local x = 50 + (i - 1) * 380 / (n - 1) + shift
            add(0, "square", 3, x, -24, straight(0, 1.4), (i == 2 or i == n - 1) and shot(60, 1) or nil)
        end
    elseif kind == "vee" then
        -- Formation en V.
        local cx = 120 + def.a * 240
        for i = -2, 2 do
            add(0, "square", 3, cx + i * 42, -24 - math.abs(i) * 36, straight(0, 1.8), (i == 0) and shot(45) or nil)
        end
    elseif kind == "cross" then
        -- Traversée horizontale depuis un bord : intercepter avant la sortie.
        local n = 4 + math.floor(def.b * 3)
        local y = 70 + def.a * 170
        local x = (def.side > 0) and -24 or (W + 24)
        for i = 1, n do
            add((i - 1) * 12 / mult, "square", 3, x, y, straight(def.side * 3.2, 0.35),
                (level >= 3 and i % 2 == 0) and shot(45, 1) or nil)
        end
    elseif kind == "dive" then
        -- Losanges qui se posent en haut, clignotent, puis piquent sur le joueur.
        local n = 3 + math.floor(def.b * 2)
        local y = 70 + def.a * 50
        for i = 1, n do
            local slot = (def.side > 0) and i or (n + 1 - i)
            add(0, "diamond", 4, 80 + (i - 1) * 320 / (n - 1), -24,
                { kind = "dive", y = y, wait = HOVER[level] + (slot - 1) * 22, speed = 6.5 * mult })
        end
    elseif kind == "pincer" then
        -- Deux colonnes aux deux bords : nettoyer un côté puis traverser l'écran.
        local n = 3 + math.floor(def.b * 2)
        local left, right = 50 + def.a * 40, W - 50 - def.c * 40
        for i = 1, n do
            local dt = (i - 1) * 20 / mult
            add(dt, "square", 3, left, -24, straight(0, 1.7), (i == n) and shot(40, 1) or nil)
            add(dt + 10 / mult, "square", 3, right, -24, straight(0, 1.7), (i == n) and shot(40, 1) or nil)
        end
    else
        -- Gros blindé : il repart au bout de cinq secondes, le tir resserré
        -- (focus) en vient à bout trois fois plus vite.
        add(0, "big", 70, 120 + def.a * 240, -30,
            { kind = "park", y = 110 + def.c * 50, hold = 300 }, nil, "aimed")
    end

    table.sort(out, function(p, q)
        if p.dt ~= q.dt then return p.dt < q.dt end
        return p.order < q.order
    end)
    return out
end

return Waves
