-- Data files: Lua tables written as text and read back.
-- Serial.encode(value, inlineDepth) writes tables, strings, numbers and
-- booleans; keys are sorted (numbers first) and always written as [key].
-- Tables `inlineDepth` levels below the value and deeper (nil: none) fit on
-- one line.
-- Serial.read(name) runs a file of the save directory with an empty
-- environment and returns its value, or nil on any error.
local Serial = {}

local function number(v)
    if v ~= v then return "0/0" end
    if v == math.huge then return "1/0" end
    if v == -math.huge then return "-1/0" end
    if v == math.floor(v) and math.abs(v) < 1e15 then
        return string.format("%d", v)
    end
    return string.format("%.17g", v)
end

local function before(a, b)
    local ta, tb = type(a), type(b)
    if ta == tb then return a < b end
    return ta == "number"
end

-- Keys in writing order: a sequence 1..n as it is, otherwise sorted
-- (numbers first). Keys that are neither numbers nor strings are skipped.
local function orderedKeys(t)
    local keys = {}
    for k in pairs(t) do
        local kt = type(k)
        if kt == "number" or kt == "string" then keys[#keys + 1] = k end
    end
    local n = #t
    if #keys == n then
        local sequence = true
        for i = 1, n do
            if t[i] == nil then sequence = false break end
        end
        if sequence then
            for i = 1, n do keys[i] = i end
            return keys
        end
    end
    table.sort(keys, before)
    return keys
end

-- Appends the text of `v` to `out` (one buffer for the whole value).
-- `cache` holds the text of strings already written: "[key] = " for keys,
-- the quoted string for values (drill ids and sources repeat a lot).
local function encode(out, v, indent, depth, inlineDepth, cache)
    local t = type(v)
    if t == "table" then
        local keys = orderedKeys(v)
        local inline = inlineDepth and depth >= inlineDepth
        local inner = inline and indent or indent .. "  "
        if inline then
            if #keys == 0 then out[#out + 1] = "{}" return end
            out[#out + 1] = "{ "
        else
            out[#out + 1] = "{\n"
        end
        for i, k in ipairs(keys) do
            local ks
            if type(k) == "number" then
                ks = "[" .. number(k) .. "] = "
            else
                ks = cache.keys[k]
                if not ks then
                    ks = "[" .. string.format("%q", k) .. "] = "
                    cache.keys[k] = ks
                end
            end
            if inline then
                if i > 1 then out[#out + 1] = ", " end
            else
                out[#out + 1] = inner
            end
            out[#out + 1] = ks
            encode(out, v[k], inner, depth + 1, inlineDepth, cache)
            if not inline then out[#out + 1] = ",\n" end
        end
        out[#out + 1] = inline and " }" or indent .. "}"
    elseif t == "string" then
        local text = cache.values[v]
        if not text then
            text = string.format("%q", v)
            cache.values[v] = text
        end
        out[#out + 1] = text
    elseif t == "number" then
        out[#out + 1] = number(v)
    elseif t == "boolean" then
        out[#out + 1] = tostring(v)
    else
        out[#out + 1] = "nil"
    end
end

function Serial.encode(value, inlineDepth)
    local out = {}
    encode(out, value, "", 0, inlineDepth, { keys = {}, values = {} })
    return table.concat(out)
end

-- LuaJIT (Lua 5.1): love.filesystem.load, then setfenv. Lua 5.2+ (the
-- tests): the text, loaded with an empty environment.
local function compile(name)
    if setfenv then
        local chunk = love.filesystem.load(name)
        if type(chunk) ~= "function" then return nil end
        setfenv(chunk, {})
        return chunk
    end
    local text = love.filesystem.read(name)
    if type(text) ~= "string" then return nil end
    return load(text, "=" .. name, "t", {})
end

function Serial.read(name)
    if not love.filesystem.getInfo(name) then return nil end
    local ok, chunk = pcall(compile, name)
    if not ok or type(chunk) ~= "function" then return nil end
    local ran, value = pcall(chunk)
    if not ran then return nil end
    return value
end

return Serial
