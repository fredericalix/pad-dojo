-- Pause menu: gives access to every setting, from the keyboard or the gamepad.
local Audio = require("src.audio")
local Profiles = require("src.profiles")
local Actions = require("src.actions")
local I18n = require("src.i18n")

local T = I18n.t

local Menu = {
    items = {},
    index = 1,
    armed = false,   -- pending confirmation before clearing the records
}

local function settings() return Profiles.data.settings end

-- The two sound levels, offered in every pause menu.
local function soundRows()
    return {
        id = "settings.sfx",
        value = function() return T("volume." .. settings().sfx) end,
        left = function() Actions.cycleSfx(-1) end,
        right = function() Actions.cycleSfx(1) end,
    }, {
        id = "settings.music",
        value = function() return T("volume." .. settings().music) end,
        left = function() Actions.cycleMusic(-1) end,
        right = function() Actions.cycleMusic(1) end,
    }
end

-- `app` provides the application functions (see src/scenes/freeplay.lua).
-- Each row carries the key of its label (`id`), translated when drawn.
-- During an exam (app.exam) the menu only resumes or abandons it, and sets
-- the sound: nothing that changes the exam.
function Menu.build(app)
    local sfx, music = soundRows()
    if app.exam then
        Menu.items = {
            { id = "menu.resume", confirm = app.resume },
            sfx,
            music,
            { id = "exam.abandon", confirm = app.abandonExam },
        }
        return
    end
    Menu.items = {
        { id = "menu.resume", confirm = app.resume },
        { id = "menu.restart", confirm = app.restart },
        { id = "menu.remap", hint = "F5", confirm = app.openRemap },
        {
            id = "menu.profile", hint = "F1-F4",
            value = function() return "F" .. Profiles.data.active .. " - " .. Profiles.active().name end,
            left = function() app.cycleProfile(-1) end,
            right = function() app.cycleProfile(1) end,
        },
        { id = "menu.rename", hint = "F6", confirm = app.openRename },
        {
            id = "menu.mode", hintId = "key.backspace",
            value = function() return T("mode." .. settings().mode) end,
            left = app.toggleMode, right = app.toggleMode,
        },
        {
            id = "menu.difficulty", hint = "F7",
            value = function() return T("diff." .. settings().difficulty) end,
            left = function() app.cycleDifficulty(-1) end,
            right = function() app.cycleDifficulty(1) end,
        },
        {
            id = "menu.duration", hint = "F8",
            value = function() return T("menu.seconds", settings().duration) end,
            left = app.toggleDuration, right = app.toggleDuration,
        },
        {
            id = "menu.seed", hint = "F9",
            value = function() return tostring(settings().seed) end,
            left = function() app.stepSeed(-1) end,
            right = function() app.stepSeed(1) end,
            confirm = app.newSeed,
        },
        {
            id = "menu.rotation", hint = "F10",
            value = function() return T("rot." .. settings().rotation) end,
            left = function() Actions.cycleRotation(-1) end,
            right = function() Actions.cycleRotation(1) end,
        },
        {
            id = "menu.language", hint = "F12",
            value = function() return I18n.NAMES[I18n.lang] end,
            left = function() Actions.cycleLanguage(-1) end,
            right = function() Actions.cycleLanguage(1) end,
        },
        sfx,
        music,
        { id = "menu.table", hint = "Tab", confirm = app.openTable },
        {
            id = "menu.clear",
            value = function() return Menu.armed and T("menu.confirm") or "" end,
            confirm = function()
                if Menu.armed then
                    Menu.armed = false
                    Actions.clearBest()
                else
                    Menu.armed = true
                end
            end,
            keepArmed = true,
        },
        { id = "menu.home", confirm = app.home },
        { id = "menu.quit", confirm = app.quit },
    }
end

function Menu.open()
    Menu.index = 1
    Menu.armed = false
end

-- Label key of the highlighted row.
function Menu.selectedId()
    return Menu.items[Menu.index].id
end

-- Commands: "up", "down", "left", "right", "confirm", "back".
function Menu.nav(cmd, app)
    Audio.ui(cmd)
    local item = Menu.items[Menu.index]
    if cmd == "up" or cmd == "down" then
        local n = #Menu.items
        Menu.index = (Menu.index - 1 + (cmd == "up" and -1 or 1)) % n + 1
        Menu.armed = false
    elseif cmd == "back" then
        Menu.armed = false
        app.resume()
    else
        -- On a row with a value, confirming means "next".
        local fn = item[cmd] or (cmd == "confirm" and item.right)
        if not item.keepArmed then Menu.armed = false end
        if fn then fn() end
    end
end

return Menu
