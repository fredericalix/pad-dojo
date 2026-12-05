-- Menu navigation commands shared by every scene: "up", "down", "left",
-- "right", "confirm" or "back", from a press (bound actions) or a fixed key.
local Nav = {}

-- Arrow keys always navigate, whatever the bindings.
local KEY_NAV = { ["key:up"] = "up", ["key:down"] = "down", ["key:left"] = "left", ["key:right"] = "right" }

function Nav.fromPress(id, actions)
    local has = {}
    for _, a in ipairs(actions) do has[a] = true end
    if has.up then return "up"
    elseif has.down then return "down"
    elseif has.left then return "left"
    elseif has.right then return "right"
    elseif has.fire then return "confirm"
    elseif has.focus or has.pause then return "back" end
    return KEY_NAV[id]
end

function Nav.fromKey(key)
    if key == "return" or key == "kpenter" then return "confirm" end
    if key == "escape" then return "back" end
    return nil
end

return Nav
