-- Strict fake `love` module for running the game outside LÖVE: any unknown
-- function or invalid argument raises an error. State lives on `M` so that
-- tests can inspect and drive it (virtual save directory, clock, window...).

local M = {
    files = {},                 -- virtual save directory: name -> string
    joysticks = {},
    window = { w = 900, h = 720, fullscreen = false, dpi = 1 },
    fontMissing = false,
    quitCalled = false,
    shadersBroken = false,      -- newShader raises (no shader support)
    canvasesBroken = false,     -- newCanvas raises (no canvas support)
    bindBroken = false,         -- setCanvas raises for a canvas (lost context)
}

local FONT = "assets/fonts/NotoSansJP-Regular.otf"
local clock = 0
local depth = 0
local drawCalls = 0
local firstLine = nil   -- arguments of the first `line` call since the frame began

local canvasCount = 0  -- canvases created since the start
local liveCanvases = 0 -- canvases created and not released

-- Graphics state that push("all") saves and pop restores.
local state = { canvas = nil, shader = nil, blend = "alpha", alpha = "alphamultiply", scissor = nil, color = "1,1,1,1" }
local stack = {}       -- one entry per push: a copy of `state`, or false for push("transform")

function M.now() return clock end
function M.canvasCount() return canvasCount end
function M.liveCanvases() return liveCanvases end
-- Current canvas, shader, blend mode, alpha mode, scissor ({x, y, w, h} or
-- nil) and colour (as the string "r,g,b,a").
function M.graphicsState() return state.canvas, state.shader, state.blend, state.alpha, state.scissor, state.color end
function M.advance(seconds) clock = clock + seconds end
function M.drawCalls() return drawCalls end
-- Called by H.frame before every love.draw: it also marks a frame boundary.
function M.resetDepth() depth = 0 firstLine = nil end
-- Arguments (as a table) of the first `line` call of the last frame drawn.
function M.lastLine() return firstLine end
function M.depth() return depth end

local function isnum(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function nums(name, ...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if not isnum(v) then error(name .. ": invalid argument " .. i .. " (" .. tostring(v) .. ")", 3) end
    end
end

local function strict(name, t)
    return setmetatable(t, { __index = function(_, k) error("unknown API: " .. name .. "." .. tostring(k), 2) end })
end

local Font = {}
Font.__index = Font
function Font:getWidth(s) assert(type(s) == "string", "getWidth: string expected") return #s * self.px * 0.55 end
function Font:getHeight() return self.px * 1.2 end
function Font:hasGlyphs(s) assert(type(s) == "string") return self.data ~= nil end
function Font:setFallbacks(f) assert(getmetatable(f) == Font and f.px == self.px, "setFallbacks: same size expected") self.fallback = f end

-- Sound. Every source made since the last install is in M.sources (static
-- ones are effects, stream ones are music tracks); a source remembers
-- whether it plays, its volume and how many times it was started.
-- M.audioBroken makes newSource fail, as without an audio device.
local SoundData = {}
SoundData.__index = SoundData
function SoundData:setSample(i, v)
    assert(type(i) == "number" and i == math.floor(i) and i >= 0 and i < self.count, "setSample: index out of range")
    assert(isnum(v) and v >= -1 and v <= 1, "setSample: sample out of -1..1")
    self.written = self.written + 1
end

local Source = {}
Source.__index = Source
function Source:play() self.playing, self.plays = true, self.plays + 1 return true end
function Source:stop() self.playing = false end
function Source:isPlaying() return self.playing end
function Source:setVolume(v) assert(isnum(v) and v >= 0 and v <= 1, "setVolume: 0..1 expected") self.volume = v end
function Source:getVolume() return self.volume end
function Source:setLooping(on) assert(type(on) == "boolean", "setLooping") self.looping = on end
local function newSource(fields)
    fields.playing, fields.volume, fields.plays, fields.looping = false, 1, 0, false
    local src = setmetatable(fields, Source)
    M.sources[#M.sources + 1] = src
    return src
end
function Source:clone()
    assert(self.kind == "static", "clone: only effects are cloned")
    return newSource({ kind = self.kind, data = self.data })
end

local Canvas = {}
Canvas.__index = Canvas
local CANVAS_SETTINGS = { type = true, format = true, readable = true, msaa = true, dpiscale = true, mipmaps = true }
local CANVAS_FORMATS = { normal = true, rgba8 = true, srgb = true, rgba16f = true, rgba32f = true, rgb10a2 = true, rg11b10f = true }
local function live(c, name)
    assert(getmetatable(c) == Canvas, name .. ": Canvas expected")
    assert(not c.released, name .. ": released Canvas")
end
function Canvas:getPixelWidth() live(self, "getPixelWidth") return self.pw end
function Canvas:getPixelHeight() live(self, "getPixelHeight") return self.ph end
function Canvas:release()
    live(self, "release")
    self.released = true
    liveCanvases = liveCanvases - 1
    return true
end

-- Uniform types and the number of values `send` expects for each.
local UNIFORM_SIZES = { float = 1, number = 1, vec2 = 2, vec3 = 3, vec4 = 4 }
local Shader = {}
Shader.__index = Shader
function Shader:send(name, ...)
    assert(getmetatable(self) == Shader, "send: Shader expected")
    local kind = self.uniforms[name]
    if not kind then error("Shader uniform '" .. tostring(name) .. "' does not exist", 2) end
    assert(select("#", ...) == 1, "send: one value expected for " .. name)
    local v = ...
    local size = UNIFORM_SIZES[kind]
    if size == 1 then
        nums("send " .. name, v)
    elseif size then
        assert(type(v) == "table" and #v == size, "send: " .. size .. " components expected for " .. name)
        nums("send " .. name, (table.unpack or unpack)(v))
    else
        live(v, "send " .. name)
    end
end

local RNG = {}
RNG.__index = RNG
function RNG:random(a, b)
    self.s = (self.s * 1103515245 + 12345) % 2147483648
    local u = self.s / 2147483648
    if not a then return u end
    if not b then a, b = 1, a end
    return a + math.floor(u * (b - a + 1))
end

-- The moment the tests run at: no test reads the real clock, so that the
-- verdict and the counts do not depend on the day, the hour or the time
-- zone. os.time() and os.date(format) without a time see this moment
-- (Progress.clock defaults to os.time); with a time they convert as usual.
-- 2025-12-06 12:00 UTC: the same local date from UTC-11 to UTC+11, far
-- from midnight and from daylight-saving changes. Tests that pin their own
-- clock start from it.
M.TIME = 1765022400

function M.install()
    M.sources = {}
    local realTime, realDate = os.time, os.date
    os.time = function(t)
        if t == nil then return M.TIME end
        return realTime(t)
    end
    os.date = function(format, t)
        if t == nil then t = M.TIME end
        return realDate(format, t)
    end
    local graphics = strict("love.graphics", {
        getDimensions = function() return M.window.w, M.window.h end,
        setBackgroundColor = function(c) assert(type(c) == "table" and isnum(c[1])) end,
        setLineStyle = function(s) assert(s == "smooth" or s == "rough") end,
        setLineWidth = function(w) nums("setLineWidth", w) end,
        setColor = function(r, g, b, a)
            nums("setColor", r, g, b, a)
            for _, v in ipairs({ r, g, b, a }) do assert(v >= 0 and v <= 1.0001, "setColor outside 0..1: " .. v) end
            state.color = table.concat({ r, g, b, a }, ",")
        end,
        rectangle = function(mode, x, y, w, h, rx, ry)
            assert(mode == "fill" or mode == "line", "rectangle: mode")
            nums("rectangle", x, y, w, h)
            assert(w >= 0 and h >= 0, "rectangle: negative size")
            if rx ~= nil then nums("rectangle", rx, ry) end
            drawCalls = drawCalls + 1
        end,
        circle = function(mode, x, y, r)
            assert(mode == "fill" or mode == "line", "circle: mode")
            nums("circle", x, y, r)
            assert(r >= 0, "circle: negative radius")
            drawCalls = drawCalls + 1
        end,
        polygon = function(mode, ...)
            assert(mode == "fill" or mode == "line", "polygon: mode")
            assert(select("#", ...) >= 6 and select("#", ...) % 2 == 0, "polygon: number of coordinates")
            nums("polygon", ...)
            drawCalls = drawCalls + 1
        end,
        line = function(...)
            assert(select("#", ...) >= 4) nums("line", ...)
            if not firstLine then firstLine = { ... } end
            drawCalls = drawCalls + 1
        end,
        print = function(s, x, y, r, sx, sy)
            assert(type(s) == "string" or type(s) == "number", "print: invalid text " .. tostring(s))
            nums("print", x, y, r, sx, sy)
            drawCalls = drawCalls + 1
        end,
        printf = function(s, x, y, limit, align, r, sx, sy)
            assert(type(s) == "string" or type(s) == "number", "printf: invalid text " .. tostring(s))
            nums("printf", x, y, limit, r, sx, sy)
            assert(align == "left" or align == "center" or align == "right", "printf: alignment")
            assert(limit > 0, "printf: limit")
            drawCalls = drawCalls + 1
        end,
        push = function(kind)
            assert(kind == nil or kind == "transform" or kind == "all", "push: stack type")
            depth = depth + 1
            stack[depth] = (kind == "all") and {
                canvas = state.canvas, shader = state.shader, blend = state.blend,
                alpha = state.alpha, scissor = state.scissor, color = state.color,
            } or false
        end,
        pop = function()
            assert(depth > 0, "pop without push")
            local saved = stack[depth]
            stack[depth] = nil
            depth = depth - 1
            if saved then state = saved end
        end,
        origin = function() end,
        getStackDepth = function() return depth end,
        translate = function(x, y) nums("translate", x, y) end,
        rotate = function(a) nums("rotate", a) end,
        scale = function(s) nums("scale", s) assert(s > 0) end,
        setScissor = function(x, y, w, h)
            if x ~= nil then nums("setScissor", x, y, w, h) assert(w >= 0 and h >= 0, "negative scissor") end
            state.scissor = (x ~= nil) and { x, y, w, h } or nil
        end,
        getDPIScale = function() return M.window.dpi end,
        newCanvas = function(w, h, opts)
            if M.canvasesBroken then error("Cannot create canvas: not supported", 2) end
            nums("newCanvas", w, h)
            assert(w == math.floor(w) and h == math.floor(h) and w >= 1 and h >= 1, "newCanvas: size")
            local dpi = M.window.dpi
            if opts ~= nil then
                assert(type(opts) == "table", "newCanvas: settings table expected")
                for k in pairs(opts) do assert(CANVAS_SETTINGS[k], "newCanvas: unknown setting " .. tostring(k)) end
                assert(opts.format == nil or CANVAS_FORMATS[opts.format], "newCanvas: format")
                if opts.dpiscale ~= nil then nums("newCanvas dpiscale", opts.dpiscale) dpi = opts.dpiscale end
            end
            canvasCount = canvasCount + 1
            liveCanvases = liveCanvases + 1
            return setmetatable({ pw = math.floor(w * dpi + 0.5), ph = math.floor(h * dpi + 0.5) }, Canvas)
        end,
        setCanvas = function(c)
            if c ~= nil then
                live(c, "setCanvas")
                if M.bindBroken then error("Cannot bind canvas: context lost", 2) end
            end
            state.canvas = c
        end,
        getCanvas = function() return state.canvas end,
        clear = function(r, g, b, a)
            nums("clear", r, g, b, a)
            for _, v in ipairs({ r, g, b, a }) do assert(v >= 0 and v <= 1, "clear outside 0..1") end
        end,
        newShader = function(code)
            assert(type(code) == "string", "newShader: code expected")
            if M.shadersBroken then error("Cannot compile shader", 2) end
            assert(code:find("vec4%s+effect%s*%("), "newShader: no effect function")
            local uniforms = {}
            for qualifier, kind, name in code:gmatch("(%f[%w]%a+)%s+(%w+)%s+([%w_]+)%s*;") do
                if qualifier == "extern" or qualifier == "uniform" then uniforms[name] = kind end
            end
            return setmetatable({ uniforms = uniforms }, Shader)
        end,
        setShader = function(s)
            assert(s == nil or getmetatable(s) == Shader, "setShader: Shader expected")
            state.shader = s
        end,
        setBlendMode = function(mode, alphamode)
            local modes = { alpha = true, replace = true, screen = true, add = true, subtract = true,
                multiply = true, lighten = true, darken = true }
            assert(modes[mode], "setBlendMode: mode " .. tostring(mode))
            assert(alphamode == nil or alphamode == "alphamultiply" or alphamode == "premultiplied",
                "setBlendMode: alpha mode " .. tostring(alphamode))
            alphamode = alphamode or "alphamultiply"
            if mode == "multiply" or mode == "lighten" or mode == "darken" then
                assert(alphamode == "premultiplied", "setBlendMode: " .. mode .. " needs premultiplied")
            end
            state.blend, state.alpha = mode, alphamode
        end,
        draw = function(drawable, x, y, r, sx, sy)
            live(drawable, "draw")
            assert(drawable ~= state.canvas, "Cannot render a Canvas to itself!")
            nums("draw", x or 0, y or 0, r or 0, sx or 1, sy or sx or 1)
            drawCalls = drawCalls + 1
        end,
        transformPoint = function(x, y) nums("transformPoint", x, y) return x, y end,
        newFont = function(a, b)
            local px = b or a
            if b then assert(type(a) == "table" and a.isFileData, "newFont: FileData expected") end
            nums("newFont", px)
            assert(px == math.floor(px) and px >= 1, "newFont: size")
            return setmetatable({ px = px, data = b and a or nil }, Font)
        end,
        setFont = function(f) assert(getmetatable(f) == Font, "setFont") end,
    })

    love = strict("love", {
        graphics = graphics,
        timer = strict("love.timer", { getTime = function() return clock end }),
        keyboard = strict("love.keyboard", {
            getKeyFromScancode = function(sc) assert(type(sc) == "string") return sc end,
            setKeyRepeat = function(b) assert(type(b) == "boolean") end,
        }),
        joystick = strict("love.joystick", { getJoysticks = function() return M.joysticks end }),
        filesystem = strict("love.filesystem", {
            getInfo = function(n)
                if n == FONT then
                    local f = not M.fontMissing and io.open(n, "rb")
                    if f then f:close() return { type = "file" } end
                    return nil
                end
                return M.files[n] and { type = "file", size = #M.files[n] } or nil
            end,
            load = function(n) return load(M.files[n], n) end,
            read = function(n)
                assert(type(n) == "string", "read: name expected")
                local s = M.files[n]
                if s then return s, #s end
                return nil, "Could not open file " .. n .. ". Does not exist."
            end,
            write = function(n, data) assert(type(data) == "string") M.files[n] = data return true end,
            newFileData = function(path, extra) assert(path == FONT and extra == nil, "newFileData: unexpected path") return { isFileData = true } end,
        }),
        math = strict("love.math", {
            newRandomGenerator = function(seed) nums("rng", seed) return setmetatable({ s = seed % 2147483648 }, RNG) end,
        }),
        window = strict("love.window", {
            getFullscreen = function() return M.window.fullscreen end,
            setFullscreen = function(on, kind)
                assert(type(on) == "boolean" and (kind == nil or kind == "desktop" or kind == "exclusive"), "setFullscreen")
                M.window.fullscreen = on
                return true
            end,
        }),
        event = strict("love.event", { quit = function() M.quitCalled = true end }),
        sound = strict("love.sound", {
            newSoundData = function(count, rate, bits, channels)
                nums("newSoundData", count, rate, bits, channels)
                assert(count >= 1 and count == math.floor(count) and rate == 22050 and bits == 16 and channels == 1,
                    "newSoundData: unexpected format")
                return setmetatable({ count = count, written = 0 }, SoundData)
            end,
        }),
        audio = strict("love.audio", {
            newSource = function(what, kind)
                if M.audioBroken then error("Could not open device", 2) end
                if getmetatable(what) == SoundData then
                    assert(kind == "static", "newSource: an effect is static")
                    assert(what.written == what.count, "newSource: sound data not filled")
                    return newSource({ kind = "static", data = what })
                end
                assert(type(what) == "string" and kind == "stream", "newSource: a music file is streamed")
                assert(M.files[what], "newSource: no such file: " .. what)
                return newSource({ kind = "stream", path = what })
            end,
        }),
    })
    -- Callbacks start out absent, so lift the protection for them.
    setmetatable(love, nil)
end

return M
