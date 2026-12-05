-- Profils de disposition, réglages et meilleurs résultats.
-- Tout est enregistré dans le dossier de sauvegarde de LÖVE sous forme de
-- table Lua sérialisée.
local Input = require("src.input")
local utf8 = require("utf8")

local Profiles = {
    COUNT = 4,
    data = nil,
    error = nil,   -- message si la dernière écriture a échoué
}

local FILE = "sauvegarde.lua"

-- Mesures conservées dans un record (les quatre dernières : mode vagues).
local RECORD_FIELDS = { "hits", "bombs", "graze", "kills", "cleared", "waves", "escaped", "avg" }

-- Profil par défaut : directions sur la croix, actions sur A, B, X, Y.
local DEFAULT_PAD = {
    up = "pad:dpup", down = "pad:dpdown", left = "pad:dpleft", right = "pad:dpright",
    fire = "pad:a", focus = "pad:b", bomb = "pad:x", auto = "pad:y",
    pause = "pad:start", restart = "pad:back",
}

-- Repli clavier (positions physiques, donc indépendantes de la disposition).
local DEFAULT_KEY = {
    up = "key:up", down = "key:down", left = "key:left", right = "key:right",
    fire = "key:z", focus = "key:lshift", bomb = "key:x", auto = "key:c",
    pause = "key:p", restart = "key:r",
}

local function copy(t)
    local r = {}
    for k, v in pairs(t) do r[k] = v end
    return r
end

local function defaults()
    local d = {
        version = 1,
        active = 1,
        settings = { difficulty = 2, duration = 60, seed = 1, rotation = 0, lang = "en", mode = "session" },
        profiles = {},
    }
    for i = 1, Profiles.COUNT do
        d.profiles[i] = {
            name = (i == 1) and "Default" or ("Profile " .. i),
            pad = copy(DEFAULT_PAD),
            key = copy(DEFAULT_KEY),
            best = {},
        }
    end
    return d
end

----------------------------------------------------------------------------
-- Sérialisation
----------------------------------------------------------------------------

local function number(v)
    if v == math.floor(v) and math.abs(v) < 1e15 then
        return string.format("%d", v)
    end
    return string.format("%.17g", v)
end

local function serialize(v, indent)
    local t = type(v)
    if t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == "number"
        end)
        local out = { "{\n" }
        for _, k in ipairs(keys) do
            local ks = (type(k) == "number") and number(k) or string.format("%q", k)
            out[#out + 1] = indent .. "  [" .. ks .. "] = " .. serialize(v[k], indent .. "  ") .. ",\n"
        end
        out[#out + 1] = indent .. "}"
        return table.concat(out)
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "number" then
        return number(v)
    elseif t == "boolean" then
        return tostring(v)
    end
    return "nil"
end

----------------------------------------------------------------------------
-- Chargement
----------------------------------------------------------------------------

local function int(v, lo, hi, def)
    if type(v) ~= "number" or v ~= v then return def end
    v = math.floor(v)
    if v < lo or v > hi then return def end
    return v
end

-- Reconstruit des données valides à partir du fichier lu : tout champ absent
-- ou incohérent reprend sa valeur par défaut.
local function sanitize(raw)
    local d = defaults()
    if type(raw) ~= "table" then return d end

    d.active = int(raw.active, 1, Profiles.COUNT, 1)

    local s = (type(raw.settings) == "table") and raw.settings or {}
    d.settings.difficulty = int(s.difficulty, 1, 3, 2)
    d.settings.duration = (s.duration == 120) and 120 or 60
    d.settings.seed = int(s.seed, 1, 99999, 1)
    d.settings.rotation = (s.rotation == 1 or s.rotation == 3) and s.rotation or 0
    d.settings.lang = (s.lang == "fr" or s.lang == "ja") and s.lang or "en"
    d.settings.mode = (s.mode == "waves") and "waves" or "session"

    local list = (type(raw.profiles) == "table") and raw.profiles or {}
    for i = 1, Profiles.COUNT do
        local src, dst = list[i], d.profiles[i]
        if type(src) == "table" then
            if type(src.name) == "string" and src.name ~= "" and utf8.len(src.name) then
                dst.name = src.name
            end
            for _, a in ipairs(Input.ACTIONS) do
                if type(src.pad) == "table" and type(src.pad[a]) == "string" then dst.pad[a] = src.pad[a] end
                if type(src.key) == "table" and type(src.key[a]) == "string" then dst.key[a] = src.key[a] end
            end
            if type(src.best) == "table" then
                for k, r in pairs(src.best) do
                    if type(k) == "string" and type(r) == "table" then
                        local rec = { seed = int(r.seed, 1, 99999, 1) }
                        for _, f in ipairs(RECORD_FIELDS) do rec[f] = int(r[f], 0, 1e6, 0) end
                        dst.best[k] = rec
                    end
                end
            end
        end
    end
    return d
end

function Profiles.load()
    local raw
    if love.filesystem.getInfo(FILE) then
        local ok, chunk = pcall(love.filesystem.load, FILE)
        if ok and type(chunk) == "function" then
            -- Le fichier ne contient que des données : on l'exécute sans environnement.
            if setfenv then setfenv(chunk, {}) end
            local ran, result = pcall(chunk)
            if ran then raw = result end
        end
    end
    Profiles.data = sanitize(raw)
end

function Profiles.save()
    local text = "-- Sauvegarde de l'entraîneur de pad shmup (générée automatiquement)\nreturn "
        .. serialize(Profiles.data, "") .. "\n"
    local ok, err = love.filesystem.write(FILE, text)
    Profiles.error = (not ok) and tostring(err) or nil
end

----------------------------------------------------------------------------
-- Accès
----------------------------------------------------------------------------

function Profiles.active()
    return Profiles.data.profiles[Profiles.data.active]
end

function Profiles.select(i)
    Profiles.data.active = i
end

function Profiles.randomSeed()
    return (os.time() * 7919 + math.floor(love.timer.getTime() * 1000)) % 99999 + 1
end

-- Un record par mode, par difficulté et par durée.
local function recordKey(mode, level, duration)
    return ((mode == "waves") and "w" or "d") .. level .. "_" .. duration
end

-- Classement. Motifs : moins d'impacts, puis moins de bombes, puis plus
-- d'ennemis détruits, puis plus de frôlements. Vagues : plus de vagues
-- nettoyées, puis moins d'impacts, puis moins d'ennemis échappés.
function Profiles.better(a, b, mode)
    if mode == "waves" then
        if a.cleared ~= b.cleared then return a.cleared > b.cleared end
        if a.hits ~= b.hits then return a.hits < b.hits end
        return a.escaped < b.escaped
    end
    if a.hits ~= b.hits then return a.hits < b.hits end
    if a.bombs ~= b.bombs then return a.bombs < b.bombs end
    if a.kills ~= b.kills then return a.kills > b.kills end
    return a.graze > b.graze
end

function Profiles.best(index, mode, level, duration)
    return Profiles.data.profiles[index].best[recordKey(mode, level, duration)]
end

-- Enregistre le résultat d'une session terminée pour le profil actif.
-- Renvoie vrai si c'est son meilleur résultat, et l'ancien record éventuel.
function Profiles.submit(result)
    local p = Profiles.active()
    local key = recordKey(result.mode, result.level, result.duration)
    local previous = p.best[key]
    if previous and not Profiles.better(result, previous, result.mode) then
        return false, previous
    end
    local rec = { seed = result.seed }
    for _, f in ipairs(RECORD_FIELDS) do rec[f] = result[f] or 0 end
    p.best[key] = rec
    return true, previous
end

function Profiles.clearBest(index)
    Profiles.data.profiles[index].best = {}
end

return Profiles
