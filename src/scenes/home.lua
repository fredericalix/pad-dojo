-- Home scene: the dojo's main menu, where the program starts. Rows lead to
-- the other scenes; a row whose scene is not registered yet says so and
-- does nothing. Back does nothing here: leaving is the Quit row.
local Input = require("src.input")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")
local Gfx = require("src.gfx")

local T = I18n.t
local C = Gfx.C

local Home = {}

-- Row leading to scene `name`, with the translated description `hintKey`.
local function sceneRow(id, name, hintKey)
    return {
        id = id,
        hint = function() return T(hintKey) end,
        value = function()
            if not Scenes.has(name) then return T("home.soon") end
        end,
        enabled = function() return Scenes.has(name) end,
        action = function() Scenes.switch(name) end,
    }
end

Home.list = Ui.List.new({
    sceneRow("home.daily", "daily", "home.daily_hint"),
    sceneRow("home.drills", "drills", "home.drills_hint"),
    sceneRow("home.freeplay", "freeplay", "home.freeplay_hint"),
    sceneRow("home.progress", "progress", "home.progress_hint"),
    sceneRow("home.settings", "settings", "home.settings_hint"),
    {
        id = "home.quit",
        hint = function() return T("home.quit_hint") end,
        action = function() love.event.quit() end,
    },
})

local ROW_H = 56

local function nav(cmd)
    if cmd and cmd ~= "back" then Home.list:nav(cmd) end
end

function Home:press(id, actions)
    nav(Nav.fromPress(id, actions))
end

function Home:keypressed(key, scancode, isrepeat)
    if isrepeat then return end
    local cmd = Nav.fromKey(key)
    if cmd then nav(cmd) else Input.keypressed(scancode) end
end

function Home:draw()
    local L = Render.begin()
    Ui.page()
    Ui.title("title", 48)
    Ui.centered(T("home.tagline"), 100, 12, C.dim)
    local n = #Home.list.items
    Ui.card(32, 140, 416, n * ROW_H + 16)
    Home.list:draw(40, 148, 400, ROW_H)
    Ui.footer({ T("ui.help_home") })
    Render.finish(L, { state = T("panel.state_home") })
end

return Home
