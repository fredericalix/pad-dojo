-- Settings scene: what free play's pause menu offers (profiles, bindings,
-- session options, rotation, language, records) plus glow, sound and
-- fullscreen.
-- The setting changes themselves are in src/actions.lua.
local Audio = require("src.audio")
local Actions = require("src.actions")
local Glow = require("src.glow")
local Input = require("src.input")
local Profiles = require("src.profiles")
local I18n = require("src.i18n")
local Nav = require("src.nav")
local Scenes = require("src.scenes")
local Render = require("src.render")
local Ui = require("src.ui")
local Recap = require("src.recap")

local T = I18n.t

local Settings = { music = "menu" }

local function settings() return Profiles.data.settings end

----------------------------------------------------------------------------
-- Scene
----------------------------------------------------------------------------

local armed = false   -- pending confirmation before clearing the records
local CARD_GAP = 24   -- room kept between the list's card and the footer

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
        action = cycle(Actions.cycleProfile),
    },
    { id = "settings.remap", action = openInFreeplay("remap") },
    { id = "settings.rename", action = openInFreeplay("rename") },
    {
        id = "settings.difficulty", adjust = true,
        value = function() return T("diff." .. settings().difficulty) end,
        action = cycle(Actions.cycleDifficulty),
    },
    {
        id = "settings.duration", adjust = true,
        value = function() return T("menu.seconds", settings().duration) end,
        action = function() Actions.toggleDuration() end,
    },
    {
        id = "settings.seed", adjust = true,
        value = function() return tostring(settings().seed) end,
        -- Left / Right step through seeds, confirm draws a random one.
        action = function(dir)
            if dir then Actions.stepSeed(dir) else Actions.newSeed() end
        end,
    },
    {
        id = "settings.rotation", adjust = true,
        value = function() return T("rot." .. settings().rotation) end,
        action = cycle(Actions.cycleRotation),
    },
    {
        id = "settings.glow", adjust = true,
        value = function()
            return Glow.available and T("glow." .. settings().glow) or T("glow.unavailable")
        end,
        action = cycle(Actions.cycleGlow),
    },
    {
        id = "settings.sfx", adjust = true,
        value = function() return T("volume." .. settings().sfx) end,
        action = cycle(Actions.cycleSfx),
    },
    {
        id = "settings.music", adjust = true,
        value = function() return T("volume." .. settings().music) end,
        action = cycle(Actions.cycleMusic),
    },
    {
        id = "settings.language", adjust = true,
        value = function() return I18n.NAMES[I18n.lang] end,
        action = cycle(Actions.cycleLanguage),
    },
    {
        id = "settings.fullscreen", adjust = true,
        value = function() return T(love.window.getFullscreen() and "settings.on" or "settings.off") end,
        action = function() Actions.toggleFullscreen() end,
    },
    {
        id = "settings.clear",
        value = function() return armed and T("menu.confirm") or nil end,
        action = function(dir)
            if dir then return end
            if armed then
                armed = false
                Actions.clearBest()
            else
                armed = true
            end
        end,
    },
})

function Settings:enter()
    armed = false
end

local function nav(cmd)
    if not cmd then return end
    Audio.ui(cmd)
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
    Ui.title("settings.title")
    -- The list is long: its rows shrink so that the card ends above the footer.
    local n = #Settings.list.items
    local rowH = math.min(Ui.ROW_H, math.floor((Ui.FOOTER_Y - CARD_GAP - Ui.TOP - 16) / n))
    Ui.card(Ui.CARD_X, Ui.TOP, Ui.CARD_W, n * rowH + 16)
    Settings.list:draw(Ui.MARGIN, Ui.TOP + 8, Ui.CARD_W - 16, rowH)
    Ui.footer({ T("ui.help_adjust"), T("ui.help_back") })
    Render.finish(L, { state = T("panel.state_settings"), lines = Recap.summary(), note = Recap.weekNote() })
end

return Settings
