-- The player's standing in a few words, for the information panel of the
-- menu scenes (home, library, progress, daily session, settings): overall
-- belt, today's training, days in a row, badges earned, this week's
-- training. Never filtered by layout.
local Badges = require("src.badges")
local Grading = require("src.grading")
local Progress = require("src.progress")
local I18n = require("src.i18n")
local Ui = require("src.ui")

local T = I18n.t

local Recap = {}

-- Whole minutes of training time, rounded (30 s and more count as a minute).
function Recap.minutes(seconds) return math.floor(seconds / 60 + 0.5) end

function Recap.earnedCount()
    local n = 0
    for _, id in ipairs(Badges.LIST) do
        if Progress.data.badges[id] then n = n + 1 end
    end
    return n
end

-- The panel note of the menu scenes: this week's training time.
function Recap.weekNote()
    return T("progress.note_home", Recap.minutes(Progress.weekSeconds()))
end

-- Four panel lines: belt, today, streak, badges.
function Recap.summary()
    local belt = Progress.belt(nil)
    return {
        { T("progress.belt"), T("belt." .. Grading.BELTS[belt] .. "_short"), Ui.beltTint(belt) },
        { T("progress.today"), T("progress.minutes", Recap.minutes(Progress.todaySeconds())) },
        { T("progress.streak"), tostring(Progress.streak()) },
        { T("progress.badges"), Recap.earnedCount() .. " / " .. #Badges.LIST },
    }
end

return Recap
