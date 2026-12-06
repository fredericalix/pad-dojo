-- Shared drawing helpers: palette, fonts and text.
-- All drawing uses logical coordinates; fonts are created at their real pixel
-- size so they stay sharp at any scale.
local utf8 = require("utf8")

local Gfx = { scale = 1 }

Gfx.C = {
    bg      = { 0.02, 0.02, 0.045 },
    -- Near-white inner line of the neon shapes and core of the bullets.
    core    = { 1, 1, 1 },
    field   = { 0.02, 0.03, 0.07 },
    panel   = { 0.08, 0.09, 0.14 },
    line    = { 0.24, 0.28, 0.42 },
    text    = { 0.93, 0.95, 1.00 },
    dim     = { 0.56, 0.61, 0.74 },
    accent  = { 0.35, 0.85, 1.00 },
    good    = { 0.35, 1.00, 0.50 },
    warn    = { 1.00, 0.78, 0.20 },
    bad     = { 1.00, 0.35, 0.40 },
    -- Player and player shots: light blue.
    player  = { 0.45, 0.95, 1.00 },
    shot    = { 0.55, 0.75, 1.00 },
    -- Enemies.
    square  = { 0.95, 0.30, 0.30 },
    diamond = { 0.72, 0.45, 1.00 },
    big     = { 1.00, 0.55, 0.15 },
    -- Enemy bullets: one vivid colour per pattern family.
    aimed   = { 1.00, 0.20, 0.65 },
    ring    = { 1.00, 0.82, 0.10 },
    fan     = { 0.30, 1.00, 0.35 },
}

local fonts, fontCount = {}, 0

----------------------------------------------------------------------------
-- Japanese font
----------------------------------------------------------------------------
-- LÖVE's default font has no Japanese glyphs, so the project bundles
-- Noto Sans JP (OFL licence, see assets/fonts/OFL.txt). It is used as a
-- fallback for glyphs missing from the default font, so Latin text looks the
-- same in all three languages.

local JAPANESE_FONT = "assets/fonts/NotoSansJP-Regular.otf"
local cjkData = nil      -- font contents, read only once

-- Loads the Japanese font. Returns false if the file is missing or unreadable.
function Gfx.loadJapaneseFont()
    if not love.filesystem.getInfo(JAPANESE_FONT) then return false end
    local ok, usable = pcall(function()
        local data = love.filesystem.newFileData(JAPANESE_FONT)
        if love.graphics.newFont(data, 12):hasGlyphs("あア漢字。") then
            cjkData = data
            return true
        end
        return false
    end)
    if ok and usable then
        fonts, fontCount = {}, 0
        return true
    end
    return false
end

----------------------------------------------------------------------------
-- Text
----------------------------------------------------------------------------

function Gfx.setScale(s)
    Gfx.scale = s
end

function Gfx.font(size)
    local px = math.max(6, math.floor(size * Gfx.scale + 0.5))
    local f = fonts[px]
    if not f then
        -- The cache is flushed now and then (continuous window resizing).
        if fontCount >= 48 then fonts, fontCount = {}, 0 end
        f = love.graphics.newFont(px)
        if cjkData then
            local ok, fallback = pcall(love.graphics.newFont, cjkData, px)
            if ok then f:setFallbacks(fallback) end
        end
        fonts[px] = f
        fontCount = fontCount + 1
    end
    return f
end

function Gfx.color(c, alpha)
    love.graphics.setColor(c[1], c[2], c[3], alpha or 1)
end

----------------------------------------------------------------------------
-- Line breaking
----------------------------------------------------------------------------
-- Lines break at spaces, and between two characters when one of them is
-- Japanese (from U+2E80). A line never starts with closing punctuation or
-- a small kana, nor ends with an opening bracket (the Japanese rule); in
-- French, the space before ":", ";", "?", "!" and "»" never breaks.

local NO_START, NO_END = {}, {}
for c in ("、。，．・：；？！」』）】〕〉》ー々ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮ…:;?!»),."):gmatch(utf8.charpattern) do
    NO_START[c] = true
end
for c in ("「『（【〔〈《«("):gmatch(utf8.charpattern) do NO_END[c] = true end

local function isWide(c) return utf8.codepoint(c) >= 0x2E80 end

-- Unbreakable pieces of one paragraph: { text, gap } where `gap` is the run
-- of spaces between the piece and the next one ("" when there is none).
local function pieces(para)
    local chars = {}
    for _, code in utf8.codes(para) do chars[#chars + 1] = utf8.char(code) end
    local out, current, i = {}, "", 1
    while i <= #chars do
        local c = chars[i]
        if c == " " then
            local j = i
            while chars[j + 1] == " " do j = j + 1 end
            local gap, nextChar = string.rep(" ", j - i + 1), chars[j + 1]
            if current == "" or (nextChar and NO_START[nextChar]) then
                current = current .. gap
            else
                out[#out + 1] = { current, gap }
                current = ""
            end
            i = j + 1
        else
            local prev = chars[i - 1]
            if current ~= "" and prev ~= " " and (isWide(c) or isWide(prev))
                and not NO_START[c] and not NO_END[prev] then
                out[#out + 1] = { current, "" }
                current = ""
            end
            current = current .. c
            i = i + 1
        end
    end
    if current ~= "" then out[#out + 1] = { current, "" } end
    return out
end

local wrapped, wrappedCount = {}, 0

-- `str` broken into lines no wider than `width` at type size `size` (a
-- piece wider than the line stays whole). "\n" starts a new line.
function Gfx.wrap(str, size, width)
    local font = Gfx.font(size)
    local limit = width * Gfx.scale
    local key = str .. "\0" .. font:getHeight() .. "\0" .. limit
    local lines = wrapped[key]
    if lines then return lines end
    lines = {}
    for para in (str .. "\n"):gmatch("(.-)\n") do
        local line, gap = nil, ""
        for _, piece in ipairs(pieces(para)) do
            local candidate = line and (line .. gap .. piece[1]) or piece[1]
            if line and font:getWidth(candidate) > limit then
                lines[#lines + 1] = line
                line = piece[1]
            else
                line = candidate
            end
            gap = piece[2]
        end
        lines[#lines + 1] = line or ""
    end
    if wrappedCount >= 256 then wrapped, wrappedCount = {}, 0 end
    wrapped[key] = lines
    wrappedCount = wrappedCount + 1
    return lines
end

-- Height of one line of text at `size`, in logical units.
function Gfx.lineHeight(size)
    return Gfx.font(size):getHeight() / Gfx.scale
end

-- Height of `str` wrapped into `width` at `size`, in logical units.
function Gfx.textHeight(str, size, width)
    return #Gfx.wrap(str, size, width) * Gfx.lineHeight(size)
end

-- Draws text in logical coordinates. With `align` and `width`, the text is
-- aligned and wrapped within the given width (see Gfx.wrap).
function Gfx.text(str, x, y, size, align, width)
    local s = Gfx.scale
    love.graphics.setFont(Gfx.font(size))
    x = math.floor(x * s + 0.5) / s
    y = math.floor(y * s + 0.5) / s
    if align then
        local h = Gfx.lineHeight(size)
        for i, line in ipairs(Gfx.wrap(tostring(str), size, width)) do
            love.graphics.printf(line, x, y + (i - 1) * h, width * s, align, 0, 1 / s, 1 / s)
        end
    else
        love.graphics.print(str, x, y, 0, 1 / s, 1 / s)
    end
end

function Gfx.width(str, size)
    return Gfx.font(size):getWidth(str) / Gfx.scale
end

-- Truncates text that is too long for the given width.
function Gfx.fit(str, size, maxWidth)
    if Gfx.width(str, size) <= maxWidth then return str end
    local n = utf8.len(str) or #str
    while n > 1 do
        n = n - 1
        local stop = (utf8.offset(str, n + 1) or (#str + 1)) - 1
        local cut = str:sub(1, stop) .. ".."
        if Gfx.width(cut, size) <= maxWidth then return cut end
    end
    return ".."
end

return Gfx
