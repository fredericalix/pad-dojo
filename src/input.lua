-- Inputs and bindings.
-- Every source (gamepad, raw joystick, hat, axis, keyboard) is reduced to a
-- text identifier: "pad:a", "pad:leftx+", "joy:b3", "joy:h1u", "joy:a2-",
-- "key:space". Bindings map these identifiers to the ten actions.
local Input = {}

Input.ACTIONS = { "up", "down", "left", "right", "fire", "focus", "bomb", "auto", "pause", "restart" }

-- Axis thresholds with hysteresis: active beyond ON, released below OFF.
local AXIS_ON, AXIS_OFF = 0.55, 0.35

local down = {}                      -- raw identifier → true while held
local stamp = {}                     -- action → sequence number of its last activation
local seq = 0
local binds = { pad = {}, key = {} } -- two slots per action: gamepad and keyboard
local pads = {}                      -- joystick → axis and hat state
local current = nil                  -- last gamepad connected or used

Input.lastRaw = nil    -- last raw identifier received
Input.lastRawAt = 0    -- when it was received (to flash it)
Input.listener = nil   -- function(id, actions) called on every press

local function isBound(action, id)
    return binds.pad[action] == id or binds.key[action] == id
end

function Input.isDown(action)
    local p, k = binds.pad[action], binds.key[action]
    return ((p and down[p]) or (k and down[k])) and true or false
end

local function press(id)
    if down[id] then return end
    -- Actions already active through their other slot do not get a new press.
    local acts = {}
    for _, a in ipairs(Input.ACTIONS) do
        if isBound(a, id) and not Input.isDown(a) then
            acts[#acts + 1] = a
        end
    end
    down[id] = true
    seq = seq + 1
    for _, a in ipairs(acts) do stamp[a] = seq end
    Input.lastRaw = id
    Input.lastRawAt = love.timer.getTime()
    if Input.listener then Input.listener(id, acts) end
end

local function release(id)
    down[id] = nil
end

-- Resulting direction. When two opposite directions are held together, the
-- last input wins.
local function resolve(neg, pos)
    local n, p = Input.isDown(neg), Input.isDown(pos)
    if n and p then
        return ((stamp[neg] or 0) > (stamp[pos] or 0)) and -1 or 1
    elseif n then
        return -1
    elseif p then
        return 1
    end
    return 0
end

function Input.direction()
    return resolve("left", "right"), resolve("up", "down")
end

function Input.setBindings(pad, key)
    binds.pad, binds.key = pad, key
end

-- Display label: for the keyboard, show the key of the active layout
-- (keyboard bindings are stored by physical position).
function Input.label(id)
    if not id then return "-" end
    local sc = id:match("^key:(.+)$")
    if sc then
        local ok, key = pcall(love.keyboard.getKeyFromScancode, sc)
        if ok and key and key ~= "unknown" then return "key:" .. key end
    end
    return id
end

----------------------------------------------------------------------------
-- Keyboard
----------------------------------------------------------------------------

function Input.keypressed(scancode)
    press("key:" .. scancode)
end

function Input.keyreleased(scancode)
    release("key:" .. scancode)
end

----------------------------------------------------------------------------
-- Gamepads
----------------------------------------------------------------------------

local function padState(j)
    local p = pads[j]
    if not p then
        p = { gaxes = {}, axes = {}, hats = {}, rest = {} }
        -- Raw joystick: an axis resting at -1 is a trigger, remapped to 0..1.
        if not j:isGamepad() then
            for i = 1, j:getAxisCount() do
                p.rest[i] = (j:getAxis(i) < -0.8) and -1 or 0
            end
        end
        pads[j] = p
    end
    return p
end

local function axisDir(prev, v)
    if v >= AXIS_ON then return 1 end
    if v <= -AXIS_ON then return -1 end
    if prev == 1 and v > AXIS_OFF then return 1 end
    if prev == -1 and v < -AXIS_OFF then return -1 end
    return 0
end

local function axisEvent(states, index, prefix, value)
    local prev = states[index] or 0
    local now = axisDir(prev, value)
    if now == prev then return end
    states[index] = now
    if prev ~= 0 then release(prefix .. (prev > 0 and "+" or "-")) end
    if now ~= 0 then press(prefix .. (now > 0 and "+" or "-")) end
end

function Input.joystickadded(j)
    padState(j)
    current = j
end

function Input.joystickremoved(j)
    pads[j] = nil
    -- Everything that came from a gamepad is released; the keyboard is kept.
    for id in pairs(down) do
        if id:sub(1, 4) ~= "key:" then down[id] = nil end
    end
    if current == j then
        current = nil
        for _, other in ipairs(love.joystick.getJoysticks()) do
            if other ~= j then current = other end
        end
    end
end

-- Device recognised as a gamepad: virtual buttons and axes.
function Input.gamepadpressed(j, button)
    current = j
    press("pad:" .. button)
end

function Input.gamepadreleased(j, button)
    release("pad:" .. button)
end

function Input.gamepadaxis(j, axis, value)
    local p = padState(j)
    current = j
    axisEvent(p.gaxes, axis, "pad:" .. axis, value)
end

-- Raw joystick fallback: only when the device is not a gamepad, otherwise
-- every press would be counted twice.
function Input.joystickpressed(j, button)
    if j:isGamepad() then return end
    current = j
    press("joy:b" .. button)
end

function Input.joystickreleased(j, button)
    if j:isGamepad() then return end
    release("joy:b" .. button)
end

function Input.joystickhat(j, hat, dir)
    if j:isGamepad() then return end
    local p = padState(j)
    current = j
    local old = p.hats[hat] or ""
    p.hats[hat] = dir
    for _, c in ipairs({ "u", "d", "l", "r" }) do
        local was = old:find(c, 1, true) ~= nil
        local is = dir:find(c, 1, true) ~= nil
        local id = "joy:h" .. hat .. c
        if is and not was then
            press(id)
        elseif was and not is then
            release(id)
        end
    end
end

function Input.joystickaxis(j, axis, value)
    if j:isGamepad() then return end
    local p = padState(j)
    current = j
    if p.rest[axis] == -1 then value = (value + 1) / 2 end
    axisEvent(p.axes, axis, "joy:a" .. axis, value)
end

-- Name of the detected device, and true if it is recognised as a gamepad
-- (false: raw joystick). Returns nil when no device is connected.
function Input.padInfo()
    if current and not current:isConnected() then current = nil end
    if not current then
        current = love.joystick.getJoysticks()[1]
    end
    if not current then return nil end
    return current:getName(), current:isGamepad()
end

-- Releases everything (on window focus loss, release events get lost).
function Input.releaseAll()
    for id in pairs(down) do down[id] = nil end
    for _, p in pairs(pads) do
        p.gaxes, p.axes, p.hats = {}, {}, {}
    end
end

return Input
