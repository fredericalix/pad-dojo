-- Sound effects computed from short recipes, in the manner of 8-bit sound
-- chips: no sound file. Pure Lua (no LÖVE call): Synth.render returns the
-- samples, src/audio.lua turns them into sources.
--
-- A recipe is a list of layers, mixed together. A layer:
--   wave    "square", "saw", "tri", "sine" or "noise"
--   f0, f1  frequency in Hz at the start and at the end (slides
--           geometrically; f1 defaults to f0). For noise: how many new
--           random values per second, which sets how bright it sounds
--   dur     length in seconds
--   at      start time in seconds (default 0)
--   vol     peak level, 0..1
--   duty    high part of a square's period (default 0.5)
--   attack  fade-in in seconds (default 0.002: no click)
--   decay   the level falls as (1 - t) ^ decay (default 1.5; 0 holds it
--           until a short release)
local Synth = {}

Synth.RATE = 22050      -- samples per second, mono

local RELEASE = 0.004   -- seconds of fade-out at the end of a held layer

Synth.RECIPES = {
    -- Game
    shot = {
        { wave = "square", f0 = 1250, f1 = 420, dur = 0.07, vol = 0.30, duty = 0.25, decay = 1.2 },
    },
    explosion = {
        { wave = "noise", f0 = 5200, f1 = 500, dur = 0.34, vol = 0.44, decay = 1.6 },
        { wave = "sine", f0 = 170, f1 = 48, dur = 0.26, vol = 0.42, decay = 1.3 },
    },
    hit = {
        { wave = "saw", f0 = 330, f1 = 55, dur = 0.36, vol = 0.36, decay = 1.1 },
        { wave = "noise", f0 = 3000, f1 = 700, dur = 0.22, vol = 0.32, decay = 1.4 },
        { wave = "square", f0 = 110, f1 = 82, dur = 0.30, vol = 0.18, decay = 1.0 },
    },
    bomb = {
        { wave = "noise", f0 = 900, f1 = 9000, dur = 0.16, vol = 0.34, decay = 0, attack = 0.10 },
        { wave = "noise", f0 = 7000, f1 = 260, dur = 0.95, at = 0.14, vol = 0.42, decay = 1.8 },
        { wave = "sine", f0 = 120, f1 = 32, dur = 0.90, at = 0.14, vol = 0.38, decay = 1.3 },
    },
    graze = {
        { wave = "sine", f0 = 2300, f1 = 2900, dur = 0.035, vol = 0.22, decay = 1.0 },
    },
    goal = {
        { wave = "square", f0 = 784, dur = 0.06, vol = 0.26, duty = 0.5, decay = 0.6 },
        { wave = "square", f0 = 1175, dur = 0.11, at = 0.06, vol = 0.26, duty = 0.5, decay = 1.0 },
    },
    -- Interface
    move = {
        { wave = "square", f0 = 620, dur = 0.03, vol = 0.16, duty = 0.5, decay = 0.8 },
    },
    confirm = {
        { wave = "square", f0 = 660, dur = 0.05, vol = 0.22, decay = 0.6 },
        { wave = "square", f0 = 990, dur = 0.09, at = 0.05, vol = 0.22, decay = 1.0 },
    },
    back = {
        { wave = "square", f0 = 520, dur = 0.05, vol = 0.20, decay = 0.6 },
        { wave = "square", f0 = 347, dur = 0.09, at = 0.05, vol = 0.20, decay = 1.0 },
    },
    count = {
        { wave = "tri", f0 = 523, dur = 0.09, vol = 0.40, decay = 0.8 },
    },
    go = {
        { wave = "tri", f0 = 1047, dur = 0.26, vol = 0.40, decay = 1.0 },
        { wave = "square", f0 = 1047, dur = 0.20, vol = 0.10, decay = 1.0 },
    },
    -- End of an attempt: a rising chord; a badge adds a brighter one.
    result = {
        { wave = "tri", f0 = 523, dur = 0.12, vol = 0.34, decay = 0.6 },
        { wave = "tri", f0 = 659, dur = 0.12, at = 0.10, vol = 0.34, decay = 0.6 },
        { wave = "tri", f0 = 784, dur = 0.34, at = 0.20, vol = 0.34, decay = 1.2 },
        { wave = "square", f0 = 1568, dur = 0.30, at = 0.20, vol = 0.07, decay = 1.2 },
    },
    badge = {
        { wave = "square", f0 = 1047, dur = 0.08, vol = 0.20, decay = 0.5 },
        { wave = "square", f0 = 1319, dur = 0.08, at = 0.08, vol = 0.20, decay = 0.5 },
        { wave = "square", f0 = 1568, dur = 0.08, at = 0.16, vol = 0.20, decay = 0.5 },
        { wave = "square", f0 = 2093, dur = 0.40, at = 0.24, vol = 0.20, decay = 1.4 },
        { wave = "tri", f0 = 1047, dur = 0.40, at = 0.24, vol = 0.25, decay = 1.4 },
    },
}

-- Its own generator: the sounds are the same at every launch, and the
-- game's random draws are left alone.
local function newNoise()
    local seed = 12345
    return function()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 1073741824 - 1
    end
end

local function mixLayer(out, total, L, rate, noise)
    local n = math.max(1, math.floor(L.dur * rate))
    local first = math.floor((L.at or 0) * rate)
    local f0 = L.f0
    local ratio = (L.f1 or f0) / f0
    local vol, duty = L.vol or 0.5, L.duty or 0.5
    local attack = math.max(1, math.floor((L.attack or 0.002) * rate))
    local release = math.max(1, math.floor(RELEASE * rate))
    local power = L.decay or 1.5
    local wave = L.wave
    local phase, held, hold = 0, 0, 0
    for i = 0, n - 1 do
        local at = first + i + 1
        if at > total then break end
        local t = i / n
        local f = f0 * ratio ^ t
        local s
        if wave == "noise" then
            hold = hold - f / rate
            if hold <= 0 then
                held, hold = noise(), hold + 1
            end
            s = held
        else
            phase = (phase + f / rate) % 1
            if wave == "square" then s = (phase < duty) and 1 or -1
            elseif wave == "saw" then s = 2 * phase - 1
            elseif wave == "tri" then s = 4 * math.abs(phase - 0.5) - 1
            else s = math.sin(2 * math.pi * phase) end
        end
        local env = (power > 0) and (1 - t) ^ power or 1
        if i < attack then env = env * i / attack end
        if n - i <= release then env = env * (n - i) / release end
        out[at] = out[at] + s * env * vol
    end
end

-- The samples of a recipe: an array of numbers in -1..1, at Synth.RATE.
function Synth.render(recipe)
    local rate = Synth.RATE
    local length = 0
    for _, L in ipairs(recipe) do
        length = math.max(length, (L.at or 0) + L.dur)
    end
    local total = math.max(1, math.floor(length * rate))
    local out = {}
    for i = 1, total do out[i] = 0 end
    local noise = newNoise()
    for _, L in ipairs(recipe) do
        mixLayer(out, total, L, rate, noise)
    end
    for i = 1, total do
        local v = out[i]
        if v > 1 then out[i] = 1 elseif v < -1 then out[i] = -1 end
    end
    return out
end

return Synth
