-- Information panel: active profile, the scene's status and measures, state
-- of the ten actions, directional cross, last raw input and detected device.
-- Two layouts: on the side (landscape screen) or below the playfield (TATE).
-- The scene describes what to show with a model; every field is optional:
--   state      status title (string), stateColor its colour
--   clock      large text under the title (free play: time left)
--   lines      up to four measures { label, value, color, meter } on two
--              columns; `meter` (0..1) draws a thin gauge under the value
--   isDown     function(action) -> boolean, direction() -> dx, dy: inputs
--              shown in the action list and the cross (default: live Input)
--   autoFire   boolean: shows the autofire state (free play)
--   help       one or two help lines (default: the global keys); in the
--              bottom layout a line too long is split at its wide gaps
--   note       line under the profile name (default: free play's
--              difficulty, session length and seed), noteShort its
--              shorter version when it does not fit
-- In the bottom layout the measures are one column of label and value.
local Gfx = require("src.gfx")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Progress = require("src.progress")
local I18n = require("src.i18n")

local Panel = {}
local C = Gfx.C
local lg = love.graphics
local T = I18n.t

local function caption(str, x, y, w)
    Gfx.color(C.dim)
    Gfx.text(w and Gfx.fit(str, 10, w) or str, x, y, 10)
end

local function sectionProfile(model, x, y, w)
    local d = Profiles.data
    caption(T("panel.profile"), x, y, w)
    Gfx.color(C.accent)
    Gfx.text("F" .. d.active, x, y + 14, 17)
    Gfx.color(C.text)
    Gfx.text(Gfx.fit(Profiles.active().name, 17, w - 32), x + 30, y + 14, 17)
    Gfx.color(C.dim)
    if model.note then
        local note = model.note
        if model.noteShort and Gfx.width(note, 11) > w then note = model.noteShort end
        Gfx.text(Gfx.fit(note, 11, w), x, y + 40, 11)
        return
    end
    local s = d.settings
    -- Short version if the full line does not fit (bottom panel).
    local line = T("panel.settings", T("diff." .. s.difficulty), s.duration, s.seed)
    if Gfx.width(line, 11) > w then
        line = Gfx.fit(T("panel.settings_short", T("diff." .. s.difficulty), s.duration, s.seed), 11, w)
    end
    Gfx.text(line, x, y + 40, 11)
end

-- A measure on two lines: caption, then the value (smaller when it would
-- not fit at full size).
local function cell(title, value, color, x, y, w)
    caption(title, x, y, w)
    Gfx.color(color or C.text)
    local str = tostring(value)
    if Gfx.width(str, 16) <= w then
        Gfx.text(str, x, y + 12, 16)
    else
        Gfx.text(Gfx.fit(str, 13, w), x, y + 14, 13)
    end
end

-- A measure on one line: label on the left, value on the right.
local COMPACT_H = 17
local function compactCell(title, value, color, x, y, w)
    local str = tostring(value)
    local vw = math.min(Gfx.width(str, 13), w * 0.45)
    caption(title, x, y + 2, w - vw - 6)
    Gfx.color(color or C.text)
    Gfx.text(Gfx.fit(str, 13, vw), x, y, 13, "right", w)
end

local function sectionStats(model, x, y, w, compact)
    if model.state then
        -- A long state shrinks a little before it gets cut.
        local size = 10
        while size > 8 and Gfx.width(model.state, size) > w do size = size - 1 end
        Gfx.color(model.stateColor or C.accent)
        Gfx.text(Gfx.fit(model.state, size, w), x, y + 10 - size, size)
    end
    local top = y + 18
    if model.clock then
        Gfx.color(C.text)
        Gfx.text(model.clock, x, y + 13, 24)
        top = y + 46
    end
    local half = w / 2
    for i, line in ipairs(model.lines or {}) do
        if i > 4 then break end
        local cx, meterY, meterW
        if compact then
            local cy = top + (i - 1) * COMPACT_H
            compactCell(line[1], line[2], line[3], x, cy, w)
            cx, meterY, meterW = x, cy + 15, w
        else
            local cy = top + math.floor((i - 1) / 2) * 32
            cx = x + ((i - 1) % 2) * half
            cell(line[1], line[2], line[3], cx, cy, half - 8)
            meterY, meterW = cy + 30, half - 12
        end
        if line[4] and line[4] > 0 then
            Gfx.color(C.warn)
            lg.rectangle("fill", cx, meterY, meterW * math.min(1, line[4]), 2)
        end
    end
end

-- List of the ten actions: indicator lit while the action is active, then
-- the raw identifiers bound to it (gamepad, and keyboard if there is room).
local function sectionActions(model, x, y, w, showKey)
    local isDown = model.isDown or Input.isDown
    local p = Profiles.active()
    local padX = x + 98
    local keyX = x + w - 62
    local padW = (showKey and keyX or (x + w)) - padX - 4
    caption(T("panel.actions"), x, y, padX - x - 4)
    caption(T("panel.pad_col"), padX, y, padW)
    if showKey then caption(T("panel.key_col"), keyX, y, x + w - keyX) end
    for i, a in ipairs(Input.ACTIONS) do
        local ry = y + 18 + (i - 1) * 17
        local on = isDown(a)
        if on then
            Gfx.color(C.good)
            lg.circle("fill", x + 5, ry + 7, 4.5)
        else
            Gfx.color(C.line)
            lg.circle("line", x + 5, ry + 7, 4)
        end
        local auto = (a == "auto" and model.autoFire)
        Gfx.color(on and C.good or (auto and C.accent or C.text))
        Gfx.text(Gfx.fit(T("action." .. a) .. (auto and " [ON]" or ""), 11, padX - x - 19), x + 16, ry, 11)
        Gfx.color(on and C.good or C.accent)
        Gfx.text(Gfx.fit(Input.label(p.pad[a]), 10, padW), padX, ry + 1, 10)
        if showKey then
            Gfx.color(C.dim)
            Gfx.text(Gfx.fit(Input.label(p.key[a]), 10, 60), keyX, ry + 1, 10)
        end
    end
end

-- Schematic cross: filled arm = resulting direction; orange outline =
-- direction held but overridden by last-input priority.
local function sectionCross(model, x, y, w)
    local isDown = model.isDown or Input.isDown
    caption(T("panel.direction"), x, y, w)
    local dx, dy = (model.direction or Input.direction)()
    local cx, cy, a = x + 32, y + 50, 18
    local arms = {
        { "up", 0, -1, dy < 0 }, { "down", 0, 1, dy > 0 },
        { "left", -1, 0, dx < 0 }, { "right", 1, 0, dx > 0 },
    }
    Gfx.color(C.line)
    lg.rectangle("fill", cx - a / 2, cy - a / 2, a, a)
    lg.setLineWidth(1.5)
    for _, arm in ipairs(arms) do
        local ax, ay = cx + arm[2] * a - a / 2, cy + arm[3] * a - a / 2
        if arm[4] then
            Gfx.color(C.good)
            lg.rectangle("fill", ax, ay, a, a, 3, 3)
        else
            Gfx.color(isDown(arm[1]) and C.warn or C.line)
            lg.rectangle("line", ax + 1, ay + 1, a - 2, a - 2, 3, 3)
        end
    end
    lg.setLineWidth(1)
    if w >= 200 then
        Gfx.color(C.text)
        Gfx.text(T("dir." .. dx .. "," .. dy), x + 76, y + 30, 13)
        if model.autoFire ~= nil then
            Gfx.color(model.autoFire and C.accent or C.dim)
            Gfx.text(T(model.autoFire and "panel.auto_on" or "panel.auto_off"), x + 76, y + 52, 11)
        end
    end
end

local function sectionLast(x, y, w)
    caption(T("panel.last"), x, y, w)
    if Input.lastRaw then
        local fresh = (love.timer.getTime() - Input.lastRawAt) < 0.25
        Gfx.color(fresh and C.good or C.accent)
        Gfx.text(Gfx.fit(Input.label(Input.lastRaw), 16, w), x, y + 14, 16)
    else
        Gfx.color(C.dim)
        Gfx.text(T("panel.none"), x, y + 14, 16)
    end
end

local function sectionPad(x, y, w)
    caption(T("panel.pad"), x, y, w)
    local name, gamepad = Input.padInfo()
    if name then
        Gfx.color(C.text)
        Gfx.text(Gfx.fit(name, 11, w), x, y + 14, 11)
        Gfx.color(C.dim)
        Gfx.text(Gfx.fit(T(gamepad and "panel.as_gamepad" or "panel.as_joystick"), 10, w), x, y + 29, 10)
    else
        Gfx.color(C.warn)
        Gfx.text(Gfx.fit(T("panel.no_pad"), 11, w), x, y + 14, 11)
        Gfx.color(C.dim)
        Gfx.text(T("panel.keyboard"), x, y + 29, 10)
    end
end

-- Persistent warnings, in place of the help lines: the save file could not
-- be written, the progress store is not being saved (wrapped). At most
-- `maxLines` lines (default two); returns false when there is none.
local function warnings(x, y, w, maxLines)
    local lines = {}
    if Profiles.error then lines[1] = T("panel.save_error") end
    local key = Progress.warning()
    if key then
        for _, line in ipairs(Gfx.wrap(T(key), 10, w)) do lines[#lines + 1] = line end
    end
    if #lines == 0 then return false end
    Gfx.color(C.bad)
    for i, line in ipairs(lines) do
        if i > (maxLines or 2) then break end
        Gfx.text(Gfx.fit(line, 10, w), x, y + (i - 1) * 13, 10)
    end
    return true
end

-- Help lines; with `split`, a line too long for the width is cut at its
-- wide gaps (three spaces) into several lines, up to `maxLines` in all.
local function sectionHelp(model, x, y, w, split, maxLines)
    if warnings(x, y, w, maxLines) then return end
    local lines = {}
    for _, line in ipairs(model.help or { T("panel.help_global") }) do
        if split and Gfx.width(line, 10) > w then
            for part in (line .. "   "):gmatch("(.-)%s%s%s+") do
                if part ~= "" then lines[#lines + 1] = part end
            end
        else
            lines[#lines + 1] = line
        end
    end
    Gfx.color(C.dim)
    for i, line in ipairs(lines) do
        if maxLines and i > maxLines then break end
        Gfx.text(Gfx.fit(line, 10, w), x, y + (i - 1) * 13, 10)
    end
end

local function separator(x, y, w)
    Gfx.color(C.line, 0.6)
    lg.rectangle("fill", x, y, w, 1)
end

function Panel.draw(model, x, y, w, h, mode)
    model = model or {}
    Gfx.color(C.panel)
    lg.rectangle("fill", x, y, w, h)
    if mode == "side" then
        local px, pw = x + 14, w - 28
        Gfx.color(C.accent)
        Gfx.text(T("title"), px, y + 12, 12)
        sectionProfile(model, px, y + 36, pw)
        separator(px, y + 96, pw)
        sectionStats(model, px, y + 104, pw)
        separator(px, y + 220, pw)
        sectionActions(model, px, y + 228, pw, true)
        separator(px, y + 420, pw)
        sectionCross(model, px, y + 428, pw)
        separator(px, y + 512, pw)
        sectionLast(px, y + 520, pw)
        sectionPad(px, y + 562, pw)
        sectionHelp(model, px, y + 610, pw)
    else
        -- Three columns below the playfield.
        sectionProfile(model, x + 10, y + 8, 140)
        sectionStats(model, x + 10, y + 68, 140, true)
        sectionHelp(model, x + 10, y + 190, 140, true, 4)
        sectionActions(model, x + 162, y + 8, 174, false)
        sectionCross(model, x + 348, y + 8, 124)
        sectionLast(x + 348, y + 100, 124)
        sectionPad(x + 348, y + 146, 124)
    end
end

return Panel
