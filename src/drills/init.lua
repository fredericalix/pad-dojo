-- Drill registry. Each drill lives in src/drills/<id>.lua and returns:
--   id, theme (one of THEMES), duration = { s, s, s } per level,
--   bombs (stock; math.huge = unlimited), randomSeed (true: a new seed for
--   every attempt), shown (measure keys shown, in order),
--   setup(game, level, rng) -> state      called by Game:start()
--   update(game, state)                   each running tick, before enemies move
--   metrics(game, state) -> { key = number }
--   score(metrics, level) -> number       the caller clamps it to 0..100
--   advice(metrics, level) -> i18n key
--   pilot(game, state, inp)               autopilot: fills dx, dy, fire, focus, bomb
--   draw(game, state, tick)               optional, rendering only
-- Everything but draw is simulation: deterministic, no love.graphics.
local Drills = {}

Drills.THEMES = { "control", "aimed", "static", "reading", "attack" }
Drills.ORDER = { "tap", "reach", "tapdodge", "lanes", "stream", "focus", "priority", "bomb", "cutback", "rain",
    "combo", "lookahead", "herd" }

local loaded = {}   -- id -> def, or false when the file does not exist yet
local known = {}    -- id -> true for the ids of ORDER
for _, id in ipairs(Drills.ORDER) do known[id] = true end

-- The drill `id`, or nil if it is not one of ORDER or its file does not
-- exist yet (other modules of src/drills are never loaded through here).
-- Any other loading error is raised.
function Drills.get(id)
    if not known[id] then return nil end
    if loaded[id] == nil then
        local name = "src.drills." .. id
        local ok, def = pcall(require, name)
        if ok then
            loaded[id] = def
        elseif tostring(def):find("module '" .. name .. "' not found", 1, true) then
            loaded[id] = false
        else
            error(def, 0)
        end
    end
    return loaded[id] or nil
end

-- The existing drills, in the recommended order.
function Drills.list()
    local out = {}
    for _, id in ipairs(Drills.ORDER) do
        local def = Drills.get(id)
        if def then out[#out + 1] = def end
    end
    return out
end

function Drills.byTheme(theme)
    local out = {}
    for _, def in ipairs(Drills.list()) do
        if def.theme == theme then out[#out + 1] = def end
    end
    return out
end

-- Seed of attempt number `attemptNo` (0: the demonstration of a drill with
-- randomSeed): fixed per level, unless the drill wants a new one every
-- attempt. The drill scene numbers a run from the attempts recorded so far.
function Drills.seed(def, level, attemptNo)
    if def.randomSeed then return 1000 + level + 7919 * attemptNo end
    return 1000 + level
end

return Drills
