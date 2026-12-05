-- Settings scene: what free play's pause menu offers (profiles, bindings,
-- session options, rotation, language, records) plus fullscreen.
-- The module also holds the setting changes themselves, shared with free
-- play's pause menu and with the global keys in main.lua (F11, F12): each one
-- changes the setting, saves and shows a notice.
local Input = require("src.input")
local Profiles = require("src.profiles")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")

local T = I18n.t

local Settings = {}

local function settings() return Profiles.data.settings end

local function saved(text)
    Profiles.save()
    if text then Scenes.notify(text) end
end

----------------------------------------------------------------------------
-- Setting changes (shared)
----------------------------------------------------------------------------

-- Returns true if the active profile changed.
function Settings.selectProfile(i)
    if i == Profiles.data.active then return false end
    Profiles.select(i)
    local p = Profiles.active()
    Input.setBindings(p.pad, p.key)
    saved(T("notice.profile", i, p.name))
    return true
end

function Settings.cycleProfile(d)
    return Settings.selectProfile((Profiles.data.active - 1 + d) % Profiles.COUNT + 1)
end

function Settings.cycleDifficulty(d)
    local s = settings()
    s.difficulty = (s.difficulty - 1 + d) % 3 + 1
    saved(T("notice.difficulty", T("diff." .. s.difficulty)))
end

function Settings.toggleDuration()
    local s = settings()
    s.duration = (s.duration == 60) and 120 or 60
    saved(T("notice.duration", s.duration))
end

function Settings.stepSeed(d)
    local s = settings()
    s.seed = (s.seed - 1 + d) % 99999 + 1
    saved(T("notice.seed", s.seed))
end

function Settings.newSeed()
    local s = settings()
    s.seed = Profiles.randomSeed()
    saved(T("notice.new_seed", s.seed))
end

function Settings.cycleRotation(d)
    local order = { 0, 1, 3 }
    local s = settings()
    local at = 1
    for i, v in ipairs(order) do
        if v == s.rotation then at = i end
    end
    s.rotation = order[(at - 1 + (d or 1)) % #order + 1]
    saved()
end

-- Next language; Japanese is skipped when its font is missing.
function Settings.cycleLanguage(d)
    I18n.cycle(d or 1)
    settings().lang = I18n.lang
    local text = T("notice.language", I18n.NAMES[I18n.lang])
    if not I18n.japaneseAvailable then text = text .. "\n" .. T("notice.no_japanese") end
    saved(text)
end

function Settings.toggleFullscreen()
    love.window.setFullscreen(not love.window.getFullscreen(), "desktop")
end

function Settings.clearBest()
    Profiles.clearBest(Profiles.data.active)
    saved(T("notice.cleared"))
end

----------------------------------------------------------------------------
-- Scene
----------------------------------------------------------------------------

local armed = false   -- pending confirmation before clearing the records

local function cycle(fn)
    return function(dir) fn(dir or 1) end
end

local function openInFreeplay(overlay)
    return function(dir)
        if dir then return end
        Scenes.switch("freeplay", { open = overlay, returnTo = "settings" })
    end
end

Settings.list = Ui.List.new({
    {
        id = "settings.profile", adjust = true,
        value = function() return "F" .. Profiles.data.active .. " - " .. Profiles.active().name end,
        action = cycle(Settings.cycleProfile),
    },
    { id = "settings.remap", action = openInFreeplay("remap") },
    { id = "settings.rename", action = openInFreeplay("rename") },
    {
        id = "settings.difficulty", adjust = true,
        value = function() return T("diff." .. settings().difficulty) end,
        action = cycle(Settings.cycleDifficulty),
    },
    {
        id = "settings.duration", adjust = true,
        value = function() return T("menu.seconds", settings().duration) end,
        action = function() Settings.toggleDuration() end,
    },
    {
        id = "settings.seed", adjust = true,
        value = function() return tostring(settings().seed) end,
        -- Left / Right step through seeds, confirm draws a random one.
        action = function(dir)
            if dir then Settings.stepSeed(dir) else Settings.newSeed() end
        end,
    },
    {
        id = "settings.rotation", adjust = true,
        value = function() return T("rot." .. settings().rotation) end,
        action = cycle(Settings.cycleRotation),
    },
    {
        id = "settings.language", adjust = true,
        value = function() return I18n.NAMES[I18n.lang] end,
        action = cycle(Settings.cycleLanguage),
    },
    {
        id = "settings.fullscreen", adjust = true,
        value = function() return T(love.window.getFullscreen() and "settings.on" or "settings.off") end,
        action = function() Settings.toggleFullscreen() end,
    },
    {
        id = "settings.clear",
        value = function() return armed and T("menu.confirm") or nil end,
        action = function(dir)
            if dir then return end
            if armed then
                armed = false
                Settings.clearBest()
            else
                armed = true
            end
        end,
    },
})

local ROW_H = 38

function Settings:enter()
    armed = false
end

local function nav(cmd)
    if not cmd then return end
    if cmd == "back" then
        Scenes.switch("home")
        return
    end
    local list = Settings.list
    local before = list.index
    local wasArmed = armed
    list:nav(cmd)
    -- The confirmation only holds for an immediate second confirm.
    if list.index ~= before or (wasArmed and armed) then armed = false end
end

function Settings:press(id, actions)
    nav(Nav.fromPress(id, actions))
end

function Settings:keypressed(key, scancode, isrepeat)
    if isrepeat then return end
    local cmd = Nav.fromKey(key)
    if cmd then nav(cmd) else Input.keypressed(scancode) end
end

function Settings:draw()
    local L = Render.begin()
    Ui.page()
    Ui.title("settings.title", 40)
    local n = #Settings.list.items
    Ui.card(28, 104, 424, n * ROW_H + 16)
    Settings.list:draw(36, 112, 408, ROW_H)
    Ui.footer({ T("ui.help_adjust"), T("ui.help_back") })
    Render.finish(L, { state = T("panel.state_settings") })
end

return Settings
