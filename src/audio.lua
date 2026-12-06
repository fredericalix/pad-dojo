-- Sound: effects computed at launch (src/synth.lua) and music streamed from
-- assets/music/. Both follow a setting from 0 (off) to 3 (loud), and both
-- are cosmetic: nothing here is read back by the game, so sound on or off,
-- present or missing, never changes a run or a score.
--
-- Audio.load() once at launch; Audio.play(name) for an effect;
-- Audio.follow(scene) then Audio.step() once per tick for the music. A scene
-- names its music with `music` (a track name, or a function of the scene
-- returning one; nil = silence) and lowers it with `musicQuiet` (a function
-- returning true, for instance while paused).
--
-- If LÖVE has no audio device, a track file is missing or a source cannot
-- be created, the program runs on without that sound.
local Profiles = require("src.profiles")
local Synth = require("src.synth")

local Audio = {
    available = false,  -- true once the effects exist
    LEVELS = 3,         -- settings go from 0 to LEVELS
}

-- One track per kind of screen. Credits and licences: assets/music/CREDITS.md.
Audio.TRACKS = {
    menu = "assets/music/menu.ogg",
    drill = "assets/music/drill.ogg",
    freeplay = "assets/music/freeplay.ogg",
    exam = "assets/music/exam.ogg",
}

local GAIN = { [0] = 0, 0.30, 0.60, 1.00 }  -- setting -> volume
local MUSIC_GAIN = 0.55                     -- music sits under the effects
local QUIET = 0.35                          -- music volume while a scene asks for quiet
local FADE_TICKS = 30                       -- ticks to fade a track out, or in
local QUIET_TICKS = 12

-- How many copies of an effect may sound at once (default 1: a new one
-- cuts the last).
local VOICES = { shot = 2, explosion = 4, graze = 2 }

local UI = { up = "move", down = "move", left = "move", right = "move", confirm = "confirm", back = "back" }

local effects = {}      -- name -> { list of sources, next index }
local tracks = {}       -- track name -> source, or false when it cannot be played
local playing = nil     -- track name whose source is playing
local wanted = nil      -- track name the current scene asks for
local level = 0         -- 0..1 fade of the playing track
local quiet = 1         -- QUIET..1, eased
local quietAsked = false

local function setting(name)
    local v = Profiles.data and Profiles.data.settings[name]
    return GAIN[v] or 0
end

local function build(name, recipe)
    local samples = Synth.render(recipe)
    local data = love.sound.newSoundData(#samples, Synth.RATE, 16, 1)
    for i, v in ipairs(samples) do data:setSample(i - 1, v) end
    local first = love.audio.newSource(data, "static")
    local list = { first }
    for i = 2, VOICES[name] or 1 do list[i] = first:clone() end
    return { list = list, next = 1 }
end

function Audio.load()
    effects, tracks = {}, {}
    playing, wanted, level, quiet, quietAsked = nil, nil, 0, 1, false
    Audio.available = pcall(function()
        for name, recipe in pairs(Synth.RECIPES) do
            effects[name] = build(name, recipe)
        end
    end)
    if not Audio.available then effects = {} end
end

-- Plays the effect `name` (a recipe of src/synth.lua).
function Audio.play(name)
    local e = effects[name]
    local gain = setting("sfx")
    if not e or gain <= 0 then return end
    local source = e.list[e.next]
    e.next = e.next % #e.list + 1
    source:stop()
    source:setVolume(gain)
    source:play()
end

-- The effect of a menu command from src/nav.lua (nil: none).
function Audio.ui(cmd)
    local name = UI[cmd]
    if name then Audio.play(name) end
end

local function track(name)
    local source = tracks[name]
    if source == nil then
        source = false
        local path = Audio.TRACKS[name]
        if Audio.available and path and love.filesystem.getInfo(path) then
            local ok, made = pcall(love.audio.newSource, path, "stream")
            if ok then
                made:setLooping(true)
                source = made
            end
        end
        tracks[name] = source
    end
    return source or nil
end

-- Reads what the current scene asks for: its track and whether to lower it.
function Audio.follow(scene)
    local music = scene and scene.music
    if type(music) == "function" then music = music(scene) end
    wanted = music
    quietAsked = (scene ~= nil and scene.musicQuiet ~= nil and scene.musicQuiet(scene)) or false
end

-- One tick of the music: fades the playing track out when another one is
-- wanted (or the music is switched off), then the wanted one in from its start.
function Audio.step()
    local gain = setting("music") * MUSIC_GAIN
    local target = (gain > 0) and wanted or nil
    if target and not track(target) then target = nil end   -- a missing file: silence

    if playing ~= target then
        level = level - 1 / FADE_TICKS
        if level <= 0 or not playing then
            if playing then tracks[playing]:stop() end
            playing, level = target, 0
            if playing then
                tracks[playing]:setVolume(0)
                tracks[playing]:play()
            end
        end
    elseif playing and level < 1 then
        level = math.min(1, level + 1 / FADE_TICKS)
    end

    local goal = quietAsked and QUIET or 1
    local stride = (1 - QUIET) / QUIET_TICKS
    if quiet < goal then quiet = math.min(goal, quiet + stride)
    elseif quiet > goal then quiet = math.max(goal, quiet - stride) end

    if playing then tracks[playing]:setVolume(level * gain * quiet) end
end

-- What the music is doing, for the tests: track name (or nil) and fade level.
function Audio.state()
    return playing, level, quiet
end

return Audio
