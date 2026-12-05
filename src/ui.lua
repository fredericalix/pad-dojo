-- Interface components shared by every screen: the menu list, titles, cards,
-- bars and the page background. Everything is drawn in playfield coordinates
-- (480 x 640 logical units), inside the transform set by Render.begin.
local Gfx = require("src.gfx")
local Game = require("src.game")
local I18n = require("src.i18n")

local Ui = {}
local C = Gfx.C
local lg = love.graphics
local T = I18n.t

local FW, FH = Game.W, Game.H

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

-- Background of a full-page scene: the empty playfield with a faint grid.
function Ui.page()
    Gfx.color(C.field)
    lg.rectangle("fill", 0, 0, FW, FH)
    Gfx.color(C.grid, 0.45)
    lg.setLineWidth(1)
    for gy = 40, FH - 1, 40 do lg.line(0, gy, FW, gy) end
    for gx = 40, FW - 1, 40 do lg.line(gx, 0, gx, FH) end
    Gfx.color(C.line)
    lg.rectangle("line", 0, 0, FW, FH)
end

-- Screen title, centred, with a short accent rule below it.
function Ui.title(textKey, y)
    Ui.centered(T(textKey), y, 26, C.accent)
    lg.rectangle("fill", FW / 2 - 24, y + 40, 48, 2)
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

-- Key help at the bottom of a page, one centred line per entry (texts
-- already translated); kept above the notice area.
function Ui.footer(lines)
    for i, line in ipairs(lines) do
        Ui.centered(line, 540 + (i - 1) * 18, 11, C.dim)
    end
end

return Ui
