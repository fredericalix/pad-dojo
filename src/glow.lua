-- Post-process of the playfield: the game is drawn to a canvas, then a pass
-- applies the bomb shockwave and the vignette, and a blurred copy of the
-- bright parts (bloom) is added on top. Text is never drawn here, so it stays
-- sharp. If a shader or a canvas cannot be created, Glow.available becomes
-- false and the caller draws the game directly, as without glow.
local Profiles = require("src.profiles")

local Glow = { available = false }
local lg = love.graphics

-- Bloom tuning (blur passes and resolutions are fixed; see Glow.render).
local BLOOM_HALF, BLOOM_QUARTER = 0.45, 0.8     -- intensity added by each blurred copy
-- Distance between blur taps in playfield units, so the halo has the same
-- size at any window size and DPI; at most MAX_SPREAD texels apart.
local TAP_HALF, TAP_QUARTER = 1.5, 4
local MAX_SPREAD = 3

----------------------------------------------------------------------------
-- Shaders (GLSL ES compatible: float literals, no loops, no int/float mixing)
----------------------------------------------------------------------------

-- Shockwave and vignette, in playfield units. `size` is the canvas size and
-- `field` the playfield size; `shock` is (x, y, t) with t from 0 to 1.
local POST = [[
extern vec2 size;
extern vec2 field;
extern vec3 shock;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc)
{
    vec2 p = tc * size;
    vec2 d = p - shock.xy;
    float dist = length(d);
    // Ring of radius t * 520 and half-width 30, pushing samples outwards by
    // up to 6 units and fading with 1 - t.
    float x = clamp((dist - shock.z * 520.0) / 30.0, -1.0, 1.0);
    float ring = (1.0 - x * x) * (1.0 - x * x);
    float push = 6.0 * ring * (1.0 - shock.z);
    vec2 uv = (p - d / max(dist, 0.001) * push) / size;
    vec3 c = Texel(tex, uv).rgb;
    // Vignette: 1 in the centre, 0.55 in the corners.
    vec2 q = p / field - vec2(0.5, 0.5);
    float v = dot(q, q) * 2.0;
    c *= 1.0 - 0.45 * v * v;
    return vec4(c, 1.0) * color;
}
]]

-- Keeps the bright parts only, so the dark background and the faint grid and
-- fills do not turn into a grey veil.
local BRIGHT = [[
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc)
{
    vec3 c = Texel(tex, tc).rgb;
    float l = max(c.r, max(c.g, c.b));
    return vec4(c * smoothstep(0.2, 0.6, l), 1.0) * color;
}
]]

-- One pass of a 9-tap Gaussian blur along `direction` (one tap step, in
-- texture coordinates).
local BLUR = [[
extern vec2 direction;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc)
{
    vec4 s = Texel(tex, tc) * 0.2270270270;
    s += (Texel(tex, tc + direction) + Texel(tex, tc - direction)) * 0.1945945946;
    s += (Texel(tex, tc + direction * 2.0) + Texel(tex, tc - direction * 2.0)) * 0.1216216216;
    s += (Texel(tex, tc + direction * 3.0) + Texel(tex, tc - direction * 3.0)) * 0.0540540541;
    s += (Texel(tex, tc + direction * 4.0) + Texel(tex, tc - direction * 4.0)) * 0.0162162162;
    return s * color;
}
]]

local shaders = nil
local canvases = nil     -- { key, scene, post, halfA, halfB, quarterA, quarterB }

----------------------------------------------------------------------------
-- Canvases
----------------------------------------------------------------------------

local NAMES = { "scene", "post", "halfA", "halfB", "quarterA", "quarterB" }

local function release()
    if not canvases then return end
    for _, name in ipairs(NAMES) do
        if canvases[name] then canvases[name]:release() end
    end
    canvases = nil
end

-- Canvases for a W x H playfield (window units), created once per size.
local function ensureCanvases(W, H)
    local dpi = lg.getDPIScale()
    local key = W .. "x" .. H .. "@" .. dpi
    if canvases and canvases.key == key then return canvases end
    release()
    local function new(w, h)
        return lg.newCanvas(math.max(1, w), math.max(1, h), { format = "normal", dpiscale = dpi })
    end
    local hw, hh = math.ceil(W / 2), math.ceil(H / 2)
    local qw, qh = math.ceil(hw / 2), math.ceil(hh / 2)
    local c = { key = key, W = W, H = H, hw = hw, hh = hh, qw = qw, qh = qh }
    -- Kept in `canvases` as they come, so a failure halfway releases them.
    canvases = c
    c.scene, c.post = new(W, H), new(W, H)
    c.halfA, c.halfB = new(hw, hh), new(hw, hh)
    c.quarterA, c.quarterB = new(qw, qh), new(qw, qh)
    return c
end

----------------------------------------------------------------------------
-- Setup and quality
----------------------------------------------------------------------------

function Glow.init()
    local ok, result = pcall(function()
        return { post = lg.newShader(POST), bright = lg.newShader(BRIGHT), blur = lg.newShader(BLUR) }
    end)
    shaders = ok and result or nil
    release()
    Glow.available = ok
end

function Glow.quality()
    if not Glow.available then return "off" end
    return Profiles.data.settings.glow
end

----------------------------------------------------------------------------
-- Rendering
----------------------------------------------------------------------------

-- Draws `src` into `dst`, scaled to fill it, with `shader` (or none).
local function pass(src, dst, sx, sy, shader)
    lg.setCanvas(dst)
    lg.setShader(shader)
    lg.draw(src, 0, 0, 0, sx, sy)
end

-- Two-pass blur of `a`, using `b` as scratch; the result ends in `a`.
-- `tap` is in playfield units, `uw` x `uh` the playfield units `a` covers.
local function blur(a, b, tap, uw, uh)
    local s = shaders.blur
    s:send("direction", { math.min(tap / uw, MAX_SPREAD / a:getPixelWidth()), 0 })
    pass(a, b, 1, 1, s)
    s:send("direction", { 0, math.min(tap / uh, MAX_SPREAD / a:getPixelHeight()) })
    pass(b, a, 1, 1, s)
end

local function addBloom(src, dst, sx, sy, k)
    lg.setCanvas(dst)
    lg.setShader()
    lg.setColor(k, k, k, 1)
    lg.draw(src, 0, 0, 0, sx, sy)
end

-- Every pass, from the game to the bloom, into the canvases `c`.
-- `drawGame` draws the game; it never raises (see Glow.render).
local function passes(c, quality, w, h, pixelScale, drawGame, fx)
    local W, H = c.W, c.H
    lg.origin()
    lg.setScissor()
    lg.setShader()
    lg.setBlendMode("alpha", "alphamultiply")
    lg.setColor(1, 1, 1, 1)

    -- 1. The game, at the final resolution.
    lg.setCanvas(c.scene)
    lg.clear(0, 0, 0, 1)
    lg.push()
    lg.scale(pixelScale)
    drawGame()
    lg.pop()

    -- 2. Shockwave and vignette. Passes replace the target's pixels.
    lg.setColor(1, 1, 1, 1)
    lg.setBlendMode("replace", "premultiplied")
    local post = shaders.post
    local shock = fx and fx.shock
    local uw, uh = W / pixelScale, H / pixelScale     -- canvas size in playfield units
    post:send("size", { uw, uh })
    post:send("field", { w, h })
    post:send("shock", shock and { shock.x, shock.y, shock.t } or { 0, 0, 1 })
    pass(c.scene, c.post, 1, 1, post)

    -- 3. Bright parts at half resolution, then quarter resolution (each step
    -- halves the size, so linear filtering averages every texel).
    pass(c.post, c.halfA, c.hw / W, c.hh / H, shaders.bright)
    pass(c.halfA, c.quarterA, c.qw / c.hw, c.qh / c.hh, nil)
    blur(c.quarterA, c.quarterB, TAP_QUARTER, uw, uh)
    if quality == "high" then blur(c.halfA, c.halfB, TAP_HALF, uw, uh) end

    -- 4. Bloom added on top of the post-processed scene.
    lg.setBlendMode("add", "premultiplied")
    addBloom(c.quarterA, c.post, W / c.qw, H / c.qh, BLOOM_QUARTER)
    if quality == "high" then addBloom(c.halfA, c.post, W / c.hw, H / c.hh, BLOOM_HALF) end
end

-- Renders `drawFn` (playfield coordinates, w x h units) at `pixelScale`
-- window units per playfield unit, then shockwave, vignette and bloom.
-- Returns the canvas to draw at the playfield origin scaled by 1 / pixelScale,
-- or nil when glow is off, the window has no area (the caller then draws
-- directly) or a canvas or shader call fails (glow is then switched off).
-- An error raised by `drawFn` itself is a bug in the drawing code: it is
-- passed on to the caller, glow stays on. Either way the graphics state
-- (canvas, shader, blend mode, colour, scissor, transform) is left as found.
-- fx: { shock = { x, y, t } } or nil.
function Glow.render(w, h, pixelScale, drawFn, fx)
    local quality = Glow.quality()
    if quality == "off" or not (pixelScale > 0) then return nil end
    local W, H = math.ceil(w * pixelScale), math.ceil(h * pixelScale)
    local ok, c = pcall(ensureCanvases, W, H)
    if not ok then
        release()
        Glow.available = false
        return nil
    end

    local drawError = nil
    local function drawGame()
        local fine, err = pcall(drawFn)
        if not fine then drawError = err end
    end
    local depth = lg.getStackDepth()
    lg.push("all")
    local done = pcall(passes, c, quality, w, h, pixelScale, drawGame, fx)
    -- Back to the depth found on entry (a failure may leave inner pushes);
    -- the push("all") entry restores the whole state.
    while lg.getStackDepth() > depth do lg.pop() end
    if drawError ~= nil then error(drawError, 0) end
    if not done then
        release()
        Glow.available = false
        return nil
    end
    return c.post
end

return Glow
