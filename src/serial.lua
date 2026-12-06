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

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do
        local kt = type(k)
        if kt == "number" or kt == "string" then keys[#keys + 1] = k end
    end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return type(a) == "number"
    end)
    return keys
end

local function encode(v, indent, depth, inlineDepth)
    local t = type(v)
    if t == "table" then
        local keys = sortedKeys(v)
        local inline = inlineDepth and depth >= inlineDepth
        local out = {}
        for _, k in ipairs(keys) do
            local ks = (type(k) == "number") and number(k) or string.format("%q", k)
            out[#out + 1] = "[" .. ks .. "] = " .. encode(v[k], indent .. "  ", depth + 1, inlineDepth)
        end
        if inline then
            if #out == 0 then return "{}" end
            return "{ " .. table.concat(out, ", ") .. " }"
        end
        local lines = { "{\n" }
        for _, item in ipairs(out) do lines[#lines + 1] = indent .. "  " .. item .. ",\n" end
        lines[#lines + 1] = indent .. "}"
        return table.concat(lines)
    elseif t == "string" then
        return string.format("%q", v)
    elseif t == "number" then
        return number(v)
    elseif t == "boolean" then
        return tostring(v)
    end
    return "nil"
end

function Serial.encode(value, inlineDepth)
    return encode(value, "", 0, inlineDepth)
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
