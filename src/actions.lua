-- Setting changes shared by every screen that offers them (the settings
-- scene, free play's pause menu and F keys, the global F11 / F12 in
-- main.lua). Each one changes the setting, saves and shows a notice; no
-- drawing, no scene.
local Audio = require("src.audio")
local Glow = require("src.glow")
local Input = require("src.input")
local Profiles = require("src.profiles")
local I18n = require("src.i18n")
local Scenes = require("src.scenes")

local T = I18n.t

local Actions = {}

local function settings() return Profiles.data.settings end

local function saved(text)
    Profiles.save()
    if text then Scenes.notify(text) end
end

-- Returns true if the active profile changed.
function Actions.selectProfile(i)
    if i == Profiles.data.active then return false end
    Profiles.select(i)
    local p = Profiles.active()
    Input.setBindings(p.pad, p.key)
    saved(T("notice.profile", i, p.name))
    return true
end

function Actions.cycleProfile(d)
    return Actions.selectProfile((Profiles.data.active - 1 + d) % Profiles.COUNT + 1)
end

function Actions.cycleDifficulty(d)
    local s = settings()
    s.difficulty = (s.difficulty - 1 + d) % 3 + 1
    saved(T("notice.difficulty", T("diff." .. s.difficulty)))
end

function Actions.toggleDuration()
    local s = settings()
    s.duration = (s.duration == 60) and 120 or 60
    saved(T("notice.duration", s.duration))
end

function Actions.stepSeed(d)
    local s = settings()
    s.seed = (s.seed - 1 + d) % 99999 + 1
    saved(T("notice.seed", s.seed))
end

function Actions.newSeed()
    local s = settings()
    s.seed = Profiles.randomSeed()
    saved(T("notice.new_seed", s.seed))
end

function Actions.cycleRotation(d)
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
function Actions.cycleLanguage(d)
    I18n.cycle(d or 1)
    settings().lang = I18n.lang
    local text = T("notice.language", I18n.NAMES[I18n.lang])
    if not I18n.japaneseAvailable then text = text .. "\n" .. T("notice.no_japanese") end
    saved(text)
end

-- Glow quality off / low / high; the notice says so when glow is unavailable.
function Actions.cycleGlow(d)
    local order = { "off", "low", "high" }
    local s = settings()
    local at = 3
    for i, v in ipairs(order) do
        if v == s.glow then at = i end
    end
    s.glow = order[(at - 1 + (d or 1)) % #order + 1]
    local text = T("notice.glow", T("glow." .. s.glow))
    if not Glow.available then text = text .. "\n" .. T("notice.no_glow") end
    saved(text)
end

-- Sound levels, 0 (off) to 3. The effect level answers with a sound, so the
-- new volume is heard at once; the music's is heard on the music itself.
local function cycleLevel(name, d)
    local s = settings()
    s[name] = (s[name] + (d or 1)) % (Audio.LEVELS + 1)
    return T("volume." .. s[name])
end

function Actions.cycleSfx(d)
    saved(T("notice.sfx", cycleLevel("sfx", d)))
    Audio.play("confirm")
end

function Actions.cycleMusic(d)
    saved(T("notice.music", cycleLevel("music", d)))
end

function Actions.toggleFullscreen()
    love.window.setFullscreen(not love.window.getFullscreen(), "desktop")
end

function Actions.clearBest()
    Profiles.clearBest(Profiles.data.active)
    saved(T("notice.cleared"))
end

return Actions
