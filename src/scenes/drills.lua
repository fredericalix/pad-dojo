-- Drill library: the drills of one theme at a time, in the recommended order
-- (Drills.ORDER). The header row picks the theme with Left / Right; on a
-- drill row Left / Right pick the level and confirm starts the drill. Each
-- row shows the active layout's usual grade at the three levels (its best
-- grade, dimmed, before the usual score exists), and the first drill never
-- attempted is marked as the next one. Back returns to the home screen.
local Audio = require("src.audio")
local Drills = require("src.drills")
local Input = require("src.input")
local Profiles = require("src.profiles")
local Progress = require("src.progress")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")
local Gfx = require("src.gfx")
local Recap = require("src.recap")

local T = I18n.t
local C = Gfx.C
local lg = love.graphics

local Library = { music = "menu" }

local themeIndex = nil      -- nil until the first visit
local levels = {}           -- drill id -> chosen level, kept while the program runs

function Library.theme() return Drills.THEMES[themeIndex or 1] end

function Library.level(id) return levels[id] or 1 end

-- Remembers the level of a drill (the drill scene's "Next level" sets it too).
function Library.setLevel(id, level) levels[id] = level end

-- The first existing drill of Drills.ORDER never attempted, or nil.
function Library.nextDrill()
    for _, def in ipairs(Drills.list()) do
        if Progress.count(def.id) == 0 then return def.id end
    end
    return nil
end

Library.list = Ui.List.new({})

local function startDrill(id)
    Scenes.switch("drill", { drill = id, level = Library.level(id), source = "free", returnTo = "drills" })
end

-- Header row, then one row per drill of the current theme.
local function rebuild()
    local items = {
        {
            header = true, adjust = true,
            action = function(dir)
                if dir then
                    local n = #Drills.THEMES
                    themeIndex = (themeIndex - 1 + dir) % n + 1
                    rebuild()
                elseif #Library.list.items > 1 then
                    Library.list.index = 2
                end
            end,
        },
    }
    for _, def in ipairs(Drills.byTheme(Library.theme())) do
        local id = def.id
        items[#items + 1] = {
            drill = id, adjust = true,
            action = function(dir)
                if dir then
                    Library.setLevel(id, math.max(1, math.min(3, Library.level(id) + dir)))
                else
                    startDrill(id)
                end
            end,
        }
    end
    Library.list.items = items
    Library.list.index = math.min(Library.list.index, #items)
end

-- The first visit opens on the recommended drill; later visits come back to
-- where the player left.
function Library:enter()
    if themeIndex then
        rebuild()
        return
    end
    themeIndex = 1
    local nextId = Library.nextDrill()
    if nextId then
        local theme = Drills.get(nextId).theme
        for i, name in ipairs(Drills.THEMES) do
            if name == theme then themeIndex = i end
        end
    end
    rebuild()
    for i, item in ipairs(Library.list.items) do
        if item.drill == nextId then Library.list.index = i end
    end
end

local function nav(cmd)
    if not cmd then return end
    Audio.ui(cmd)
    if cmd == "back" then
        Scenes.switch("home")
    else
        Library.list:nav(cmd)
    end
end

function Library:press(id, actions)
    nav(Nav.fromPress(id, actions))
end

function Library:keypressed(key, scancode, isrepeat)
    if isrepeat then return end
    local cmd = Nav.fromKey(key)
    if cmd then nav(cmd) else Input.keypressed(scancode) end
end

----------------------------------------------------------------------------
-- Drawing
----------------------------------------------------------------------------

local ROW_H = 48                        -- rows with their three level cells
local CELL = 34                         -- width of one level cell
local CELLS_W = 3 * CELL + 2 * 14 + 8   -- the cells, their arrows and a margin
local HEADER_Y, HEADER_H = Ui.TOP, 60
local CARD_Y = HEADER_Y + HEADER_H + 14
local X, W = Ui.CARD_X, Ui.CARD_W

local function drawHeader(selected)
    Ui.card(X, HEADER_Y, W, HEADER_H)
    if selected then Ui.band(X + 8, HEADER_Y + 6, W - 16, HEADER_H - 12) end
    local arrow = selected and C.accent or C.dim
    Gfx.color(arrow)
    Gfx.text("<", 56, HEADER_Y + 14, 18)
    Gfx.text(">", 412, HEADER_Y + 14, 18)
    Ui.centered(Gfx.fit(T("theme." .. Library.theme()), 18, 320), HEADER_Y + 12, 18, selected and C.text or C.dim)
    -- Position among the themes.
    local n = #Drills.THEMES
    local x0 = 240 - (n - 1) * 7
    for i = 1, n do
        if i == themeIndex then
            Gfx.color(C.accent)
            lg.circle("fill", x0 + (i - 1) * 14, HEADER_Y + 44, 3)
        else
            Gfx.color(C.line)
            lg.circle("line", x0 + (i - 1) * 14, HEADER_Y + 44, 2.5)
        end
    end
end

-- Grade badge of a level cell: the usual grade of the active layout once it
-- exists, else its best grade dimmed, else the neutral cell.
local function drawGrade(id, level, x, y)
    local profile = Profiles.data.active
    Ui.levelGrade(Progress.usual(id, level, profile), Progress.best(id, level, profile), x, y, 22)
end

-- The three level cells of a drill row: "L1".."L3" over the grade badge; the
-- chosen level is outlined, with arrows while the row is selected.
local function drawCells(id, x, y, selected)
    local chosen = Library.level(id)
    local cx0 = x + 14
    for level = 1, 3 do
        local cx = cx0 + (level - 1) * CELL
        if level == chosen then
            Gfx.color(selected and C.accent or C.line, selected and 1 or 0.9)
            lg.setLineWidth(1)
            lg.rectangle("line", cx + 1, y + 3, CELL - 2, ROW_H - 6, 4, 4)
        end
        Gfx.color(level == chosen and (selected and C.accent or C.text) or C.dim)
        Gfx.text(T("drill.level", level), cx, y + 6, 9, "center", CELL)
        drawGrade(id, level, cx + 6, y + 20)
    end
    if selected then
        Gfx.color(chosen > 1 and C.accent or C.line)
        Gfx.text("<", x, y + 16, 13)
        Gfx.color(chosen < 3 and C.accent or C.line)
        Gfx.text(">", cx0 + 3 * CELL + 4, y + 16, 13)
    end
end

local function drawDrill(item, x, y, w, selected, isNext)
    local name = T("drill." .. item.drill .. ".name")
    Ui.row(x, y, w, ROW_H, { label = name, selected = selected, reserve = CELLS_W })
    if isNext then
        -- Marker right after the name, if there is room for it.
        local tag = T("drills.next")
        local tw = Gfx.width(tag, 9) + 12
        local tx = x + 16 + Gfx.width(name, 16) + 10
        if tx + tw <= x + w - CELLS_W - 8 then
            Gfx.color(C.good)
            lg.setLineWidth(1)
            lg.rectangle("line", tx, y + ROW_H / 2 - 8, tw, 16, 3, 3)
            Gfx.text(tag, tx, y + ROW_H / 2 - 6, 9, "center", tw)
        end
    end
    drawCells(item.drill, x + w - CELLS_W, y, selected)
end

function Library:draw()
    local L = Render.begin()
    Ui.page()
    Ui.title("drills.title")
    local list = Library.list
    drawHeader(list.index == 1)

    local rows = #list.items - 1
    local selected = list.items[list.index]
    local bottom
    if rows == 0 then
        Ui.card(X, CARD_Y, W, 64)
        Ui.centered(T("drills.soon"), CARD_Y + 24, 13, C.dim)
        bottom = CARD_Y + 64
    else
        Ui.card(X, CARD_Y, W, rows * ROW_H + 16)
        local nextId = Library.nextDrill()
        for i = 2, #list.items do
            local item = list.items[i]
            drawDrill(item, Ui.MARGIN, CARD_Y + 8 + (i - 2) * ROW_H, W - 16, i == list.index, item.drill == nextId)
        end
        bottom = CARD_Y + rows * ROW_H + 16
    end

    -- What the selected drill trains, and how long an attempt lasts.
    if selected.drill then
        local def = Drills.get(selected.drill)
        local level = Library.level(def.id)
        local what = T("drill." .. def.id .. ".what")
        local textW = W - 2 * 16
        local h = Gfx.textHeight(what, 13, textW)
        local y = bottom + 14
        Ui.card(X, y, W, h + 50)
        Gfx.color(C.text)
        Gfx.text(what, X + 16, y + 14, 13, "left", textW)
        Gfx.color(C.dim)
        Gfx.text(T("drill.level_info", level, def.duration[level]), X + 16, y + h + 22, 11)
    end

    Ui.footer({ T("drills.help"), T("ui.help_back") })
    Render.finish(L, { state = T("panel.state_drills"), lines = Recap.summary(), note = Recap.weekNote() })
end

return Library
