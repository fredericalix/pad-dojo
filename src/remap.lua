-- Remap mode: asks for the ten actions one after the other and captures the
-- next raw input. Nothing is changed until the user confirms.
local Input = require("src.input")

local Remap = {
    stage = "capture",   -- "capture", then "summary"
    index = 1,           -- action being captured
    pending = {},        -- action → identifier captured during this pass
    message = nil,
}

local base = { pad = {}, key = {} }
local lockUntil = 0

local function copy(t)
    local r = {}
    for k, v in pairs(t) do r[k] = v end
    return r
end

function Remap.start(profile)
    base.pad, base.key = copy(profile.pad), copy(profile.key)
    Remap.restart()
end

function Remap.restart()
    Remap.stage = "capture"
    Remap.index = 1
    Remap.pending = {}
    Remap.message = nil
    lockUntil = love.timer.getTime() + 0.15
end

local function advance()
    Remap.index = Remap.index + 1
    Remap.message = nil
    -- Short lock: keeps a bounce or a second event from the same press from
    -- being taken for the next action.
    lockUntil = love.timer.getTime() + 0.12
    if Remap.index > #Input.ACTIONS then
        Remap.stage = "summary"
    end
end

-- Current bindings of the profile, before confirmation.
function Remap.current()
    return base.pad, base.key
end

-- Bindings as they would be saved. A keyboard input replaces the action's
-- keyboard slot, any other input replaces its gamepad slot.
function Remap.effective()
    local pad, key = copy(base.pad), copy(base.key)
    for action, id in pairs(Remap.pending) do
        if id:sub(1, 4) == "key:" then key[action] = id else pad[action] = id end
    end
    return pad, key
end

-- Conflicts: inputs bound to several actions. During capture, only the actions
-- already processed are compared (the following ones are about to change).
-- Returns the list of { id, actions } and the set of actions involved.
function Remap.conflicts()
    local pad, key = Remap.effective()
    local limit = (Remap.stage == "summary") and #Input.ACTIONS or (Remap.index - 1)
    local users, order = {}, {}
    local function note(id, action)
        if not id then return end
        if not users[id] then
            users[id] = {}
            order[#order + 1] = id
        end
        table.insert(users[id], action)
    end
    for i = 1, limit do
        local a = Input.ACTIONS[i]
        note(pad[a], a)
        note(key[a], a)
    end
    local list, involved = {}, {}
    for _, id in ipairs(order) do
        if #users[id] > 1 then
            list[#list + 1] = { id = id, actions = users[id] }
            for _, a in ipairs(users[id]) do involved[a] = true end
        end
    end
    return list, involved
end

-- Raw input received during remap mode.
-- Returns "save" when the user confirms the summary from the gamepad.
function Remap.input(id)
    if love.timer.getTime() < lockUntil then return nil end
    if Remap.stage == "capture" then
        Remap.pending[Input.ACTIONS[Remap.index]] = id
        advance()
        return nil
    end
    -- Summary without conflict: the new Fire input confirms.
    local pad, key = Remap.effective()
    if #Remap.conflicts() == 0 and (id == pad.fire or id == key.fire) then
        return "save"
    end
    return nil
end

-- Keeps the current binding of the action being captured.
function Remap.skip()
    if Remap.stage == "capture" then
        Remap.pending[Input.ACTIONS[Remap.index]] = nil
        advance()
    end
end

function Remap.result()
    return Remap.effective()
end

return Remap
