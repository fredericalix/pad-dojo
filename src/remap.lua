-- Mode attribution : demande les dix actions l'une après l'autre et capture
-- la prochaine entrée brute. Rien n'est modifié tant que l'on n'a pas validé.
local Input = require("src.input")

local Remap = {
    stage = "capture",   -- "capture" puis "summary"
    index = 1,           -- action en cours de capture
    pending = {},        -- action → identifiant capturé pendant cette passe
    message = nil,
}

local base = { pad = {}, key = {} }
local lockUntil = 0

local function copy(t)
    local r = {}
    for k, v in pairs(t) do r[k] = v end
    return r
end

function Remap.start(profile)
    base.pad, base.key = copy(profile.pad), copy(profile.key)
    Remap.restart()
end

function Remap.restart()
    Remap.stage = "capture"
    Remap.index = 1
    Remap.pending = {}
    Remap.message = nil
    lockUntil = love.timer.getTime() + 0.15
end

local function advance()
    Remap.index = Remap.index + 1
    Remap.message = nil
    -- Court verrou : évite qu'un rebond ou un second événement du même appui
    -- soit pris pour l'action suivante.
    lockUntil = love.timer.getTime() + 0.12
    if Remap.index > #Input.ACTIONS then
        Remap.stage = "summary"
    end
end

-- Attributions actuelles du profil, avant validation.
function Remap.current()
    return base.pad, base.key
end

-- Attributions telles qu'elles seraient enregistrées. Une entrée clavier
-- remplace l'emplacement clavier de l'action, toute autre l'emplacement manette.
function Remap.effective()
    local pad, key = copy(base.pad), copy(base.key)
    for action, id in pairs(Remap.pending) do
        if id:sub(1, 4) == "key:" then key[action] = id else pad[action] = id end
    end
    return pad, key
end

-- Conflits : entrées attribuées à plusieurs actions. Pendant la capture, seules
-- les actions déjà passées sont comparées (les suivantes vont encore changer).
-- Renvoie la liste { id, actions } et l'ensemble des actions concernées.
function Remap.conflicts()
    local pad, key = Remap.effective()
    local limit = (Remap.stage == "summary") and #Input.ACTIONS or (Remap.index - 1)
    local users, order = {}, {}
    local function note(id, action)
        if not id then return end
        if not users[id] then
            users[id] = {}
            order[#order + 1] = id
        end
        table.insert(users[id], action)
    end
    for i = 1, limit do
        local a = Input.ACTIONS[i]
        note(pad[a], a)
        note(key[a], a)
    end
    local list, involved = {}, {}
    for _, id in ipairs(order) do
        if #users[id] > 1 then
            list[#list + 1] = { id = id, actions = users[id] }
            for _, a in ipairs(users[id]) do involved[a] = true end
        end
    end
    return list, involved
end

-- Entrée brute reçue pendant le mode attribution.
-- Renvoie "save" quand l'utilisateur valide le récapitulatif à la manette.
function Remap.input(id)
    if love.timer.getTime() < lockUntil then return nil end
    if Remap.stage == "capture" then
        Remap.pending[Input.ACTIONS[Remap.index]] = id
        advance()
        return nil
    end
    -- Récapitulatif sans conflit : la nouvelle entrée de Tir valide.
    local pad, key = Remap.effective()
    if #Remap.conflicts() == 0 and (id == pad.fire or id == key.fire) then
        return "save"
    end
    return nil
end

-- Garde l'attribution actuelle de l'action en cours.
function Remap.skip()
    if Remap.stage == "capture" then
        Remap.pending[Input.ACTIONS[Remap.index]] = nil
        advance()
    end
end

function Remap.result()
    return Remap.effective()
end

return Remap
