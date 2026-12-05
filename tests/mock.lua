-- Strict fake `love` module for running the game outside LÖVE: any unknown
-- function or invalid argument raises an error. State lives on `M` so that
-- tests can inspect and drive it (virtual save directory, clock, window...).

local M = {
    files = {},                 -- virtual save directory: name -> string
    joysticks = {},
    window = { w = 900, h = 720, fullscreen = false },
    fontMissing = false,
    quitCalled = false,
}

local FONT = "assets/fonts/NotoSansJP-Regular.otf"
local clock = 0
local depth = 0
local drawCalls = 0
local firstLine = nil   -- arguments of the first `line` call since the frame began

function M.now() return clock end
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

local RNG = {}
RNG.__index = RNG
function RNG:random(a, b)
    self.s = (self.s * 1103515245 + 12345) % 2147483648
    local u = self.s / 2147483648
    if not a then return u end
    if not b then a, b = 1, a end
    return a + math.floor(u * (b - a + 1))
end

function M.install()
    local graphics = strict("love.graphics", {
        getDimensions = function() return M.window.w, M.window.h end,
        setBackgroundColor = function(c) assert(type(c) == "table" and isnum(c[1])) end,
        setLineStyle = function(s) assert(s == "smooth" or s == "rough") end,
        setLineWidth = function(w) nums("setLineWidth", w) end,
        setColor = function(r, g, b, a)
            nums("setColor", r, g, b, a)
            for _, v in ipairs({ r, g, b, a }) do assert(v >= 0 and v <= 1.0001, "setColor outside 0..1: " .. v) end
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
        push = function() depth = depth + 1 end,
        pop = function() depth = depth - 1 assert(depth >= 0, "pop without push") end,
        translate = function(x, y) nums("translate", x, y) end,
        rotate = function(a) nums("rotate", a) end,
        scale = function(s) nums("scale", s) assert(s > 0) end,
        setScissor = function(x, y, w, h)
            if x ~= nil then nums("setScissor", x, y, w, h) assert(w >= 0 and h >= 0, "negative scissor") end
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
                return M.files[n] and { type = "file" } or nil
            end,
            load = function(n) return load(M.files[n], n) end,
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
    })
    -- Callbacks start out absent, so lift the protection for them.
    setmetatable(love, nil)
end

return M
