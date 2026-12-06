-- Interface components shared by every screen: the menu list, titles, cards,
-- bars, grade cells, the marks of progress (belts, badge medals, score
-- curve) and the page background. Everything is drawn in playfield coordinates
-- (480 x 640 logical units), inside the transform set by Render.begin.
local Gfx = require("src.gfx")
local Game = require("src.game")
local I18n = require("src.i18n")
local Grading = require("src.grading")

local Ui = {}
local C = Gfx.C
local lg = love.graphics
local T = I18n.t

local FW, FH = Game.W, Game.H

-- Page layout shared by the menu scenes: the title (size and position), the
-- accent rule under it, the subtitle line, where the first card starts (with
-- and without a subtitle), the outer margin of the content and the cards
-- around it, the height of a one-line menu row and the key-help footer.
Ui.TITLE_Y, Ui.TITLE_SIZE = 24, 22
Ui.RULE_Y = Ui.TITLE_Y + 34
Ui.SUBTITLE_Y = 66
Ui.TOP, Ui.TOP_SUB = 80, 92
Ui.MARGIN = 40
Ui.CARD_X = Ui.MARGIN - 8
Ui.CARD_W = FW - 2 * Ui.CARD_X
Ui.ROW_H = 38
Ui.FOOTER_Y = 540

----------------------------------------------------------------------------
-- Rows
----------------------------------------------------------------------------

-- Type sizes by row height: tall rows put their hint under the label.
local function sizes(h)
    if h >= 40 then return 16, 13, 11 end   -- label, value, hint
    if h >= 30 then return 14, 13, 10 end
    return 13, 12, 10
end

-- Text colour of a row: dimmed when disabled, `highlighted` when selected.
local function tint(o, normal, highlighted)
    if o.enabled == false then Gfx.color(C.dim, 0.4)
    elseif o.selected then Gfx.color(highlighted)
    else Gfx.color(normal) end
end

-- Selection band of a row: a tinted box with an accent edge on the left.
function Ui.band(x, y, w, h)
    Gfx.color(C.accent, 0.13)
    lg.rectangle("fill", x, y + 2, w, h - 4, 4, 4)
    Gfx.color(C.accent)
    lg.rectangle("fill", x, y + 2, 3, h - 4)
end

-- One menu row. `o` = { label, hint, value, adjust, selected, enabled,
-- reserve }, texts already translated. A selected row gets a tinted band with
-- an accent edge; a disabled row is dimmed; an adjustable value sits between
-- arrows. `reserve` keeps that many units free on the right for the caller's
-- own drawing (the texts and the value stay left of it).
function Ui.row(x, y, w, h, o)
    local labelSize, valueSize, hintSize = sizes(h)
    local enabled = (o.enabled ~= false)
    if o.selected then Ui.band(x, y, w, h) end

    -- Value on the right first: the texts on the left get the room it leaves.
    local reserve = o.reserve or 0
    local right = x + w - 14 - reserve
    local room = w - 30 - reserve
    if o.value and o.value ~= "" then
        local value = o.value
        if o.adjust and enabled then value = "<  " .. value .. "  >" end
        value = Gfx.fit(value, valueSize, w * 0.45)
        local vw = Gfx.width(value, valueSize)
        tint(o, C.dim, C.accent)
        Gfx.text(value, right - vw, y + (h - valueSize * 1.2) / 2, valueSize)
        room = room - vw - 16
    end

    local tx = x + 16
    local stacked = (h >= 40 and o.hint)
    local labelY
    if stacked then
        labelY = y + h / 2 - labelSize * 1.2 + 1
    else
        labelY = y + (h - labelSize * 1.2) / 2
    end
    tint(o, C.dim, C.text)
    local label = Gfx.fit(o.label, labelSize, room)
    Gfx.text(label, tx, labelY, labelSize)

    if o.hint then
        Gfx.color(C.dim, enabled and 0.75 or 0.4)
        if stacked then
            Gfx.text(Gfx.fit(o.hint, hintSize, room), tx, y + h / 2 + 2, hintSize)
        else
            local lw = Gfx.width(label, labelSize) + 8
            if room - lw > 0 then
                Gfx.text(Gfx.fit(o.hint, hintSize, room - lw), tx + lw,
                    labelY + (labelSize - hintSize) * 0.6, hintSize)
            end
        end
    end
end

----------------------------------------------------------------------------
-- List: the menu component of every screen
----------------------------------------------------------------------------
-- Item: { id = label key, value = function() -> string|nil,
--         hint = string|nil (or a function returning it, for translated text),
--         action = function(dir), enabled = function() -> boolean,
--         adjust = true when Left / Right change the value }.
-- Confirm calls action(nil); on an adjustable row, Left / Right call
-- action(-1) / action(1). A disabled row can be selected but does nothing.

local List = {}
List.__index = List
Ui.List = List

function List.new(items)
    return setmetatable({ items = items, index = 1 }, List)
end

local function isEnabled(item)
    return not item.enabled or item.enabled()
end

-- Commands from Nav: true when handled ("back" never is: the scene decides).
function List:nav(cmd)
    local n = #self.items
    if n == 0 then return false end
    local item = self.items[self.index]
    if cmd == "up" or cmd == "down" then
        self.index = (self.index - 1 + (cmd == "up" and -1 or 1)) % n + 1
        return true
    elseif cmd == "confirm" then
        if item.action and isEnabled(item) then item.action(nil) end
        return true
    elseif cmd == "left" or cmd == "right" then
        if not item.adjust then return false end
        if item.action and isEnabled(item) then item.action(cmd == "left" and -1 or 1) end
        return true
    end
    return false
end

function List:draw(x, y, w, rowH)
    for i, item in ipairs(self.items) do
        Ui.row(x, y + (i - 1) * rowH, w, rowH, {
            label = T(item.id),
            hint = (type(item.hint) == "function") and item.hint() or item.hint,
            value = item.value and item.value() or nil,
            adjust = item.adjust,
            selected = (i == self.index),
            enabled = isEnabled(item),
        })
    end
end

----------------------------------------------------------------------------
-- Page elements
----------------------------------------------------------------------------

-- The playfield's static grid: faint accent lines every GRID_STEP units.
-- Pages draw it a little brighter (`alpha`) than the playfield does.
Ui.GRID_STEP, Ui.GRID_A = 60, 0.06

function Ui.grid(alpha)
    Gfx.color(C.accent, alpha or Ui.GRID_A)
    lg.setLineWidth(1)
    for x = Ui.GRID_STEP, FW - 1, Ui.GRID_STEP do lg.line(x, 0, x, FH) end
    for y = Ui.GRID_STEP, FH - 1, Ui.GRID_STEP do lg.line(0, y, FW, y) end
end

-- Background of a full-page scene: the empty playfield and its grid.
function Ui.page()
    Gfx.color(C.bg)
    lg.rectangle("fill", 0, 0, FW, FH)
    Ui.grid(0.09)
    Gfx.color(C.line)
    lg.rectangle("line", 0, 0, FW, FH)
end

-- Screen title (already translated), centred at Ui.TITLE_Y, with a short
-- accent rule under it unless `noRule` (a page whose tabs take its place).
function Ui.titleText(str, noRule)
    Ui.centered(Gfx.fit(str, Ui.TITLE_SIZE, FW - 2 * Ui.MARGIN), Ui.TITLE_Y, Ui.TITLE_SIZE, C.accent)
    if not noRule then lg.rectangle("fill", FW / 2 - 24, Ui.RULE_Y, 48, 2) end
end

function Ui.title(textKey, noRule) Ui.titleText(T(textKey), noRule) end

-- One line under the title's rule (already translated), dimmed.
function Ui.subtitle(str)
    Ui.centered(Gfx.fit(str, 12, FW - 2 * Ui.MARGIN), Ui.SUBTITLE_Y, 12, C.dim)
end

-- Text centred across the playfield (already translated).
function Ui.centered(str, y, size, color)
    Gfx.color(color or C.text)
    Gfx.text(str, 0, y, size, "center", FW)
end

-- Panel-coloured rounded box with a thin outline.
function Ui.card(x, y, w, h)
    Gfx.color(C.panel, 0.92)
    lg.rectangle("fill", x, y, w, h, 6, 6)
    Gfx.color(C.line, 0.8)
    lg.rectangle("line", x, y, w, h, 6, 6)
end

-- Horizontal gauge: `ratio` (clamped to 0..1) of the track filled.
function Ui.bar(x, y, w, h, ratio, color)
    ratio = math.max(0, math.min(1, ratio or 0))
    Gfx.color(C.line, 0.5)
    lg.rectangle("fill", x, y, w, h)
    Gfx.color(color or C.accent)
    lg.rectangle("fill", x, y, w * ratio, h)
end

-- Grade badge: a rounded square of side `size`, top-left corner at (x, y).
-- Each grade has its own colour; S, the brightest, is filled. No grade (nil)
-- is a neutral outline with a dash. `alpha` (optional) fades the whole badge.
local GRADE_COLOR = { S = C.warn, A = C.good, B = C.accent, C = C.diamond }

function Ui.grade(grade, x, y, size, alpha)
    alpha = alpha or 1
    local r = size * 0.18
    local c = GRADE_COLOR[grade]
    local letterSize = size * 0.6
    local textColor
    if not c then
        Gfx.color(C.line, 0.25 * alpha)
        lg.rectangle("fill", x, y, size, size, r, r)
        lg.setLineWidth(1)
        Gfx.color(C.line, alpha)
        lg.rectangle("line", x, y, size, size, r, r)
        textColor, grade = C.dim, "-"
    elseif grade == "S" then
        Gfx.color(c, 0.95 * alpha)
        lg.rectangle("fill", x, y, size, size, r, r)
        lg.setLineWidth(math.max(1, size / 24))
        Gfx.color(C.core, 0.8 * alpha)
        lg.rectangle("line", x, y, size, size, r, r)
        textColor = C.bg
    else
        Gfx.color(c, 0.14 * alpha)
        lg.rectangle("fill", x, y, size, size, r, r)
        lg.setLineWidth(math.max(1, size / 20))
        Gfx.color(c, alpha)
        lg.rectangle("line", x, y, size, size, r, r)
        textColor = c
    end
    lg.setLineWidth(1)
    Gfx.color(textColor, alpha)
    local th = Gfx.font(letterSize):getHeight() / Gfx.scale
    Gfx.text(grade, x, y + (size - th) / 2, letterSize, "center", size)
end

-- Grade cell of a score: its grade; a score under C gives the neutral cell
-- with a dim dot (tried, no grade yet); no score (nil) gives the neutral
-- cell with a dash (never tried). `alpha` as for Ui.grade.
function Ui.scoreGrade(score, x, y, size, alpha)
    local grade = score and Grading.grade(score)
    if grade or score == nil then
        Ui.grade(grade, x, y, size, alpha)
        return
    end
    alpha = alpha or 1
    local r = size * 0.18
    Gfx.color(C.line, 0.25 * alpha)
    lg.rectangle("fill", x, y, size, size, r, r)
    lg.setLineWidth(1)
    Gfx.color(C.line, alpha)
    lg.rectangle("line", x, y, size, size, r, r)
    Gfx.color(C.dim, 0.8 * alpha)
    lg.circle("fill", x + size / 2, y + size / 2, math.max(1.5, size * 0.09))
end

-- Grade cell of a drill level: the usual score's grade once it exists, else
-- the best score's grade dimmed (provisional), else the neutral cell (a dot
-- when the level was tried without reaching C, a dash when never tried).
function Ui.levelGrade(usual, best, x, y, size)
    if usual then
        Ui.scoreGrade(usual, x, y, size)
        return
    end
    Ui.scoreGrade(best, x, y, size, (best and Grading.grade(best)) and 0.4 or 1)
end

-- Reveal of a result card: the score counts up over SCORE_COUNT ticks while
-- the grade, centred on its place, shrinks from 1.6 times its size and fades
-- in over GRADE_REVEAL ticks. Cosmetic only: input is never held by it.
Ui.SCORE_COUNT, Ui.GRADE_REVEAL = 30, 18

local function easeOut(t) return 1 - (1 - t) * (1 - t) end

-- The score shown `ticks` after the card appeared.
function Ui.countUp(score, ticks)
    if ticks >= Ui.SCORE_COUNT then return score end
    return math.floor(score * easeOut(math.max(0, ticks) / Ui.SCORE_COUNT))
end

-- The grade of `score` (as Ui.grade: nil is the neutral dash) centred on
-- (cx, cy) at its final `size`, `ticks` after the card appeared.
function Ui.gradeReveal(grade, cx, cy, size, ticks)
    local t = easeOut(math.min(1, math.max(0, ticks) / Ui.GRADE_REVEAL))
    local s = size * (1.6 - 0.6 * t)
    Ui.grade(grade, cx - s / 2, cy - s / 2, s, t)
end

----------------------------------------------------------------------------
-- Progress marks: belts, badges, score curve
----------------------------------------------------------------------------

-- Chip colours of Grading.BELTS, in order.
Ui.BELT_COLORS = {
    { 0.92, 0.92, 0.95 }, { 1, 0.85, 0.25 }, { 1, 0.55, 0.2 }, { 0.3, 0.85, 0.45 },
    { 0.3, 0.6, 1 }, { 0.6, 0.4, 0.25 }, { 0.25, 0.25, 0.3 },
}
Ui.BELT_W, Ui.BELT_H = 26, 10
local BLACK = #Ui.BELT_COLORS

-- A belt index clamped to 1..7 (anything else than a number: white).
function Ui.beltIndex(index)
    if type(index) ~= "number" or index ~= index then return 1 end
    return math.max(1, math.min(BLACK, math.floor(index)))
end

-- Colour for text and gauges of a belt: the black belt's own colour would
-- vanish on the dark page, so it is drawn in the text colour.
function Ui.beltTint(index)
    local i = Ui.beltIndex(index)
    return i == BLACK and C.text or Ui.BELT_COLORS[i]
end

-- Belt chip of Grading.BELTS[index], top-left corner at (x, y), BELT_W x
-- BELT_H: a band with a knot in the middle; the black belt is outlined in
-- white.
function Ui.belt(index, x, y)
    local i = Ui.beltIndex(index)
    local w, h = Ui.BELT_W, Ui.BELT_H
    local kx, kw = x + (w - 6) / 2, 6
    Gfx.color(Ui.BELT_COLORS[i])
    lg.rectangle("fill", x, y + 2, w, h - 4, 2, 2)
    lg.rectangle("fill", kx, y, kw, h, 1.5, 1.5)
    lg.setLineWidth(1)
    if i == BLACK then
        Gfx.color(C.core, 0.9)
        lg.rectangle("line", x, y + 2, w, h - 4, 2, 2)
        lg.rectangle("line", kx, y, kw, h, 1.5, 1.5)
    else
        -- The knot stands out from the band.
        Gfx.color(C.bg, 0.45)
        lg.rectangle("line", kx, y, kw, h, 1.5, 1.5)
    end
end

-- Badge medals: an outline shape per family and a small glyph (or number)
-- per badge, all vector. Earned: a gold ring with a dark core and a soft
-- halo, the glyph in gold; not earned: a dim outline.
local FRAME = {
    first_steps = "diamond", student = "diamond", first_s = "diamond", clean_sheet = "diamond",
    bomb_sense = "diamond", both_hands = "diamond",
    theme_control = "hexagon", theme_aimed = "hexagon", theme_static = "hexagon", theme_reading = "hexagon",
    theme_attack = "hexagon",
    black_belt = "circle", grand_master = "circle",
    streak_3 = "square", streak_7 = "square", streak_30 = "square",
    attempts_100 = "octagon", attempts_500 = "octagon",
    regular_1 = "sun", regular_10 = "sun",
}
local NUMBER = { streak_3 = "3", streak_7 = "7", streak_30 = "30", attempts_100 = "100", attempts_500 = "500",
    regular_1 = "1", regular_10 = "10" }

local unpack = table.unpack or unpack

local function ngon(cx, cy, r, n, phase)
    local p = {}
    for i = 0, n - 1 do
        local a = phase + i * 2 * math.pi / n
        p[#p + 1] = cx + r * math.cos(a)
        p[#p + 1] = cy + r * math.sin(a)
    end
    return p
end

-- The family shape of radius r (about the same visual weight for each).
local function frame(kind, mode, cx, cy, r)
    if kind == "diamond" then
        r = r * 1.15
        lg.polygon(mode, cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
    elseif kind == "hexagon" then
        lg.polygon(mode, unpack(ngon(cx, cy, r * 1.04, 6, -math.pi / 2)))
    elseif kind == "octagon" then
        lg.polygon(mode, unpack(ngon(cx, cy, r, 8, math.pi / 8)))
    elseif kind == "square" then
        local s = r * 0.86
        lg.rectangle(mode, cx - s, cy - s, 2 * s, 2 * s, r * 0.22, r * 0.22)
    else
        lg.circle(mode, cx, cy, r)
    end
end

-- Glyphs, drawn with lines of the current colour and width within radius g.
local GLYPH = {}
function GLYPH.first_steps(cx, cy, g)        -- a staircase
    local s = g * 2 / 3
    lg.line(cx - g, cy + g, cx - g, cy + g - s, cx - g + s, cy + g - s, cx - g + s, cy + g - 2 * s,
        cx - g + 2 * s, cy + g - 2 * s, cx - g + 2 * s, cy - g, cx + g, cy - g)
end
function GLYPH.student(cx, cy, g)            -- an open book
    lg.polygon("line", cx, cy - g * 0.55, cx - g, cy - g * 0.85, cx - g, cy + g * 0.6, cx, cy + g * 0.9)
    lg.polygon("line", cx, cy - g * 0.55, cx + g, cy - g * 0.85, cx + g, cy + g * 0.6, cx, cy + g * 0.9)
end
function GLYPH.first_s(cx, cy, g)            -- a five-point star
    local p = {}
    for i = 0, 9 do
        local a = -math.pi / 2 + i * math.pi / 5
        local r = (i % 2 == 0) and g * 1.1 or g * 0.45
        p[#p + 1] = cx + r * math.cos(a)
        p[#p + 1] = cy + r * math.sin(a)
    end
    lg.polygon("line", unpack(p))
end
function GLYPH.clean_sheet(cx, cy, g)        -- a check mark
    lg.line(cx - g, cy, cx - g * 0.3, cy + g * 0.7, cx + g, cy - g * 0.7)
end
function GLYPH.bomb_sense(cx, cy, g)         -- a bomb and its fuse
    lg.circle("line", cx - g * 0.2, cy + g * 0.25, g * 0.65)
    lg.line(cx + g * 0.25, cy - g * 0.2, cx + g * 0.7, cy - g * 0.75)
    lg.circle("fill", cx + g * 0.8, cy - g * 0.85, g * 0.2)
end
function GLYPH.both_hands(cx, cy, g)         -- two overlapping rings
    lg.circle("line", cx - g * 0.42, cy, g * 0.6)
    lg.circle("line", cx + g * 0.42, cy, g * 0.6)
end
function GLYPH.theme_control(cx, cy, g)      -- a directional cross
    local a, b = g * 0.32, g
    lg.polygon("line", cx - a, cy - b, cx + a, cy - b, cx + a, cy - a, cx + b, cy - a, cx + b, cy + a,
        cx + a, cy + a, cx + a, cy + b, cx - a, cy + b, cx - a, cy + a, cx - b, cy + a, cx - b, cy - a, cx - a, cy - a)
end
function GLYPH.theme_aimed(cx, cy, g)        -- a crosshair
    lg.circle("line", cx, cy, g * 0.62)
    lg.line(cx, cy - g, cx, cy - g * 0.3)
    lg.line(cx, cy + g, cx, cy + g * 0.3)
    lg.line(cx - g, cy, cx - g * 0.3, cy)
    lg.line(cx + g, cy, cx + g * 0.3, cy)
end
function GLYPH.theme_static(cx, cy, g)       -- a fan of three shots
    local oy = cy - g * 0.8
    for _, dx in ipairs({ -0.85, 0, 0.85 }) do
        local ex, ey = cx + dx * g, cy + g * 0.8
        lg.line(cx, oy, ex, ey)
        lg.circle("fill", ex, ey, g * 0.16)
    end
end
function GLYPH.theme_reading(cx, cy, g)      -- an eye
    local p = {}
    for i = 0, 15 do
        local t = i * math.pi / 8
        p[#p + 1] = cx + g * math.cos(t)
        p[#p + 1] = cy + g * 0.55 * math.sin(t)
    end
    lg.polygon("line", unpack(p))
    lg.circle("fill", cx, cy, g * 0.28)
end
function GLYPH.theme_attack(cx, cy, g)       -- a burst
    for i = 0, 7 do
        local a = i * math.pi / 4
        local r1 = (i % 2 == 0) and g or g * 0.65
        lg.line(cx + g * 0.28 * math.cos(a), cy + g * 0.28 * math.sin(a), cx + r1 * math.cos(a), cy + r1 * math.sin(a))
    end
end
function GLYPH.black_belt(cx, cy, g)         -- a belt knot with its two ends
    lg.rectangle("line", cx - g, cy - g * 0.35, 2 * g, g * 0.45)
    lg.rectangle("fill", cx - g * 0.22, cy - g * 0.5, g * 0.44, g * 0.75)
    lg.line(cx - g * 0.1, cy + g * 0.25, cx - g * 0.5, cy + g)
    lg.line(cx + g * 0.1, cy + g * 0.25, cx + g * 0.5, cy + g)
end
function GLYPH.grand_master(cx, cy, g)       -- a crown
    lg.polygon("line", cx - g, cy + g * 0.6, cx - g, cy - g * 0.45, cx - g * 0.5, cy + g * 0.05, cx, cy - g * 0.75,
        cx + g * 0.5, cy + g * 0.05, cx + g, cy - g * 0.45, cx + g, cy + g * 0.6)
end

-- Medal of badge `id` centred on (x, y), radius `r` (default 18). Numbers
-- are written only from radius 14; below, a dot stands for them. An unknown
-- id is drawn as a plain dimmed circle.
function Ui.badge(id, earned, x, y, r)
    r = r or 18
    local kind = FRAME[id]
    if not kind then earned = false end
    local lw = math.max(1, r * 0.09)
    local color = earned and C.warn or C.line
    if earned then
        -- Halo, gold ring, dark core and a thin light line inside the ring.
        lg.setLineWidth(r * 0.45)
        Gfx.color(C.warn, 0.1)
        frame(kind, "line", x, y, r)
        lg.setLineWidth(r * 0.2)
        Gfx.color(C.warn, 0.2)
        frame(kind, "line", x, y, r)
        Gfx.color(C.warn)
        frame(kind, "fill", x, y, r)
        Gfx.color(C.panel)
        frame(kind, "fill", x, y, r * 0.72)
        Gfx.color(C.warn, 0.12)
        frame(kind, "fill", x, y, r * 0.72)
        lg.setLineWidth(1)
        Gfx.color(C.core, 0.7)
        frame(kind, "line", x, y, r * 0.86)
    else
        Gfx.color(C.panel, 0.85)
        frame(kind, "fill", x, y, r)
        lg.setLineWidth(lw)
        Gfx.color(C.line)
        frame(kind, "line", x, y, r)
        lg.setLineWidth(1)
        Gfx.color(C.line, 0.6)
        frame(kind, "line", x, y, r * 0.72)
    end
    if kind == "sun" then
        -- Rays around the daily-session medals.
        lg.setLineWidth(lw)
        Gfx.color(color, earned and 0.9 or 0.8)
        for i = 0, 7 do
            local a = math.pi / 8 + i * math.pi / 4
            local c, s = math.cos(a), math.sin(a)
            lg.line(x + c * r * 1.14, y + s * r * 1.14, x + c * r * 1.36, y + s * r * 1.36)
        end
    elseif kind == "square" then
        -- The rings of a calendar page.
        lg.setLineWidth(lw * 1.4)
        Gfx.color(color)
        lg.line(x - r * 0.4, y - r * 1.04, x - r * 0.4, y - r * 0.68)
        lg.line(x + r * 0.4, y - r * 1.04, x + r * 0.4, y - r * 0.68)
    end
    local glyphColor = earned and C.warn or C.dim
    local glyphAlpha = earned and 1 or 0.45
    local number = NUMBER[id]
    if number then
        Gfx.color(glyphColor, glyphAlpha)
        if r >= 14 then
            local size = r * (#number >= 3 and 0.56 or 0.7)
            local th = Gfx.font(size):getHeight() / Gfx.scale
            Gfx.text(number, x - r, y - th / 2 + (kind == "square" and r * 0.08 or 0), size, "center", 2 * r)
        else
            lg.circle("fill", x, y, r * 0.18)
        end
    elseif GLYPH[id] then
        lg.setLineWidth(math.max(1, r * 0.1))
        Gfx.color(glyphColor, glyphAlpha)
        GLYPH[id](x, y, r * 0.4)
    end
    lg.setLineWidth(1)
end

-- Curve of up to the last thirty scores (oldest first) in the box (x, y, w,
-- h), 0 at the bottom and 100 at the top. Faint guides at the grade
-- thresholds, labelled with their letter just left of the box (the caller
-- leaves 16 units free there); each point in its grade's colour, the latest
-- one emphasised with its score. No score: a "no attempt yet" line instead.
local GUIDES = { { 95, "S" }, { 80, "A" }, { 60, "B" }, { 40, "C" } }
local CURVE_MAX = 30

function Ui.curve(scores, x, y, w, h)
    local list = type(scores) == "table" and scores or {}
    local values = {}
    for i = math.max(1, #list - CURVE_MAX + 1), #list do
        local s = list[i]
        if type(s) == "number" and s == s then values[#values + 1] = math.max(0, math.min(100, s)) end
    end
    local function py(v) return y + h - h * v / 100 end

    lg.setLineWidth(1)
    for _, guide in ipairs(GUIDES) do
        local gy = py(guide[1])
        local c = GRADE_COLOR[guide[2]]
        Gfx.color(c, 0.2)
        lg.line(x, gy, x + w, gy)
        Gfx.color(c, 0.75)
        Gfx.text(guide[2], x - 15, gy - 7, 10, "center", 10)
    end
    Gfx.color(C.line)
    lg.line(x, y + h, x + w, y + h)

    local n = #values
    if n == 0 then
        Gfx.color(C.dim)
        Gfx.text(T("progress.no_attempt"), x, py(20) - 9, 13, "center", w)
        return
    end
    local function px(i)
        if n == 1 then return x + w / 2 end
        return x + (i - 1) * w / (n - 1)
    end
    if n >= 2 then
        -- Faint area under the curve, one quad per segment (each is convex).
        Gfx.color(C.accent, 0.07)
        for i = 1, n - 1 do
            lg.polygon("fill", px(i), py(values[i]), px(i + 1), py(values[i + 1]), px(i + 1), y + h, px(i), y + h)
        end
        local points = {}
        for i, v in ipairs(values) do
            points[#points + 1] = px(i)
            points[#points + 1] = py(v)
        end
        lg.setLineWidth(6)
        Gfx.color(C.accent, 0.12)
        lg.line(unpack(points))
        lg.setLineWidth(2)
        Gfx.color(C.accent, 0.9)
        lg.line(unpack(points))
        lg.setLineWidth(1)
    end
    for i, v in ipairs(values) do
        local c = GRADE_COLOR[Grading.grade(v)] or C.dim
        Gfx.color(c)
        lg.circle("fill", px(i), py(v), 2.5)
    end
    -- The latest score: a haloed point with its value above it (below it
    -- near the top of the box).
    local lx, ly, last = px(n), py(values[n]), values[n]
    local c = GRADE_COLOR[Grading.grade(last)] or C.dim
    Gfx.color(c, 0.25)
    lg.circle("fill", lx, ly, 9)
    Gfx.color(C.core)
    lg.circle("fill", lx, ly, 4.5)
    Gfx.color(c)
    lg.setLineWidth(2)
    lg.circle("line", lx, ly, 6)
    lg.setLineWidth(1)
    local label = tostring(math.floor(last + 0.5))
    local lw = Gfx.width(label, 12)
    local tx = math.max(x, math.min(x + w - lw, lx - lw / 2))
    local ty = (ly - y < 24) and ly + 10 or ly - 26
    Gfx.color(C.text)
    Gfx.text(label, tx, ty, 12)
end

-- Key help at the bottom of a page, one centred line per entry (texts
-- already translated); kept above the notice area.
function Ui.footer(lines)
    for i, line in ipairs(lines) do
        Ui.centered(Gfx.fit(line, 11, FW - 16), Ui.FOOTER_Y + (i - 1) * 18, 11, C.dim)
    end
end

return Ui
