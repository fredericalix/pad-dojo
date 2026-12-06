-- Home scene: the dojo's main menu, where the program starts. Rows lead to
-- the other scenes; a row whose scene is not registered yet says so and
-- does nothing. Back does nothing here: leaving is the Quit row. The
-- overall belt and today's training time sit beside the title; the panel
-- sums up the player's progress.
local Input = require("src.input")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")
local Gfx = require("src.gfx")
local Grading = require("src.grading")
local Progress = require("src.progress")
local Recap = require("src.recap")
local Daily = require("src.daily")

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

-- The daily session's row also says when today's session is done.
local dailyRow = sceneRow("home.daily", "daily", "home.daily_hint")
dailyRow.value = function()
    if not Scenes.has("daily") then return T("home.soon") end
    if Daily.doneToday() then return T("home.daily_done") end
end

Home.list = Ui.List.new({
    dailyRow,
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

-- The overall belt beside the title, today's training time under it.
local function drawBelt()
    local belt = Progress.belt(nil)
    local name = Gfx.fit(T("belt." .. Grading.BELTS[belt]), 11, 96)
    local right = 448
    local x = right - Gfx.width(name, 11)
    Gfx.color(Ui.beltTint(belt))
    Gfx.text(name, x, 52, 11)
    Ui.belt(belt, x - Ui.BELT_W - 8, 54)
    Gfx.color(C.dim)
    Gfx.text(T("progress.home_today", Recap.minutes(Progress.todaySeconds())), 320, 70, 10, "right", right - 320)
end

function Home:draw()
    local L = Render.begin()
    Ui.page()
    Ui.title("title", 48)
    drawBelt()
    Ui.centered(T("home.tagline"), 100, 12, C.dim)
    local n = #Home.list.items
    Ui.card(32, 140, 416, n * ROW_H + 16)
    Home.list:draw(40, 148, 400, ROW_H)
    Ui.footer({ T("ui.help_home") })
    Render.finish(L, {
        state = T("panel.state_home"),
        lines = Recap.summary(),
        note = T("progress.note_home", Recap.minutes(Progress.weekSeconds())),
    })
end

return Home
