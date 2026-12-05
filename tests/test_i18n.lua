return function(H)
    local check = H.check
    local I18n = require("src.i18n")
    local Input = require("src.input")
    local en, fr, ja = I18n.keys("en"), I18n.keys("fr"), I18n.keys("ja")

    -- Every key exists in the three languages, with the same %s and %d.
    local function specs(s)
        local out = {}
        for spec in s:gmatch("%%[%a]") do out[#out + 1] = spec end
        return table.concat(out)
    end
    local count = 0
    for k, v in pairs(fr) do
        count = count + 1
        for _, lang in ipairs({ "en", "ja" }) do
            local other = I18n.keys(lang)[k]
            check(other ~= nil, "key missing in " .. lang .. ": " .. k)
            check(other ~= nil and specs(v) == specs(other), "different formats in " .. lang .. ": " .. k)
        end
    end
    for _, lang in ipairs({ "en", "ja" }) do
        for k in pairs(I18n.keys(lang)) do check(fr[k] ~= nil, "extra key in " .. lang .. ": " .. k) end
    end
    for k in pairs(en) do check(fr[k] and ja[k], "key in all languages: " .. k) end

    -- Every literal key used in the code exists. The scan covers main.lua and
    -- every .lua under src/, except the language files and i18n.lua itself.
    local files = {}
    local pipe = io.popen('find main.lua src -name "*.lua" | sort')
    for path in pipe:lines() do
        if not path:find("^src/lang/") and path ~= "src/i18n.lua" then files[#files + 1] = path end
    end
    pipe:close()
    check(#files >= 4, "code files found for the key scan")
    local used = 0
    for _, path in ipairs(files) do
        local f = io.open(path)
        local src = f:read("a")
        f:close()
        for k in src:gmatch('T%("([%w_.]+)"') do
            if k:sub(-1) ~= "." then
                used = used + 1
                check(en[k] ~= nil, "key used but missing: " .. k .. " (" .. path .. ")")
            end
        end
        for k in src:gmatch('I18n%.t%("([%w_.]+)"') do
            used = used + 1
            check(en[k] ~= nil, "key used but missing: " .. k .. " (" .. path .. ")")
        end
        -- Menu items are labelled by their id; a drill's id is not a label.
        if not path:find("^src/drills/") then
            for k in src:gmatch('id = "([%w_.]+)"') do check(en[k] ~= nil, "menu label missing: " .. k) end
        end
        -- No hard-coded accented text left outside comments.
        for line in src:gmatch("[^\n]+") do
            local code = line:gsub("%-%-.*$", "")
            check(not code:find('"[^"]*[\195][^"]*"'), "hard-coded text in " .. path .. ": " .. line)
        end
    end
    for _, a in ipairs(Input.ACTIONS) do check(fr["action." .. a], "action." .. a) end
    for dx = -1, 1 do for dy = -1, 1 do check(fr["dir." .. dx .. "," .. dy], "direction") end end
    print(count .. " strings per language, " .. used .. " uses checked in " .. #files .. " files")
end
