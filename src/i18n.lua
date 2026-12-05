-- Interface strings in French, English and Japanese.
-- I18n.t(key, ...) returns the string in the active language; the arguments
-- fill in its %s and %d placeholders.
local I18n = {
    lang = "en",   -- language on first use
    ORDER = { "en", "fr", "ja" },
    NAMES = { fr = "Français", en = "English", ja = "日本語" },
    -- Japanese needs the bundled font (see gfx.lua): false if it is missing.
    japaneseAvailable = false,
}

local STRINGS = {}

for _, code in ipairs(I18n.ORDER) do STRINGS[code] = require("src.lang." .. code) end

-- The string table of a language (used by the tests).
function I18n.keys(lang) return STRINGS[lang] end

I18n.STRINGS = STRINGS

function I18n.t(key, ...)
    local text = STRINGS[I18n.lang][key] or STRINGS.en[key] or key
    if select("#", ...) > 0 then return string.format(text, ...) end
    return text
end

function I18n.available(lang)
    return STRINGS[lang] ~= nil and (lang ~= "ja" or I18n.japaneseAvailable)
end

-- Switches language; returns false if it is not available.
function I18n.set(lang)
    if not I18n.available(lang) then return false end
    I18n.lang = lang
    return true
end

-- Next or previous language among the available ones.
function I18n.cycle(d)
    local at = 1
    for i, lang in ipairs(I18n.ORDER) do
        if lang == I18n.lang then at = i end
    end
    for _ = 1, #I18n.ORDER do
        at = (at - 1 + d) % #I18n.ORDER + 1
        if I18n.available(I18n.ORDER[at]) then
            I18n.lang = I18n.ORDER[at]
            return I18n.lang
        end
    end
    return I18n.lang
end

return I18n
