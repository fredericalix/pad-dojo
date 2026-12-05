return function(H)
    H.boot()
    local Scenes, Nav = require("src.scenes"), require("src.nav")
    local log = {}
    Scenes.register("probe", {
        enter = function(_, a) log[#log + 1] = "enter:" .. tostring(a and a.x) end,
        leave = function() log[#log + 1] = "leave" end,
        step = function() log[#log + 1] = "step" end,
    })
    Scenes.switch("probe", { x = 7 })
    H.check(log[1] == "enter:7", "enter receives args")
    H.check(Scenes.fade == 0, "switch starts a fade")
    H.frame(9)
    H.check(Scenes.fade == 1, "fade completes in 9 steps")
    Scenes.switch("freeplay")
    H.check(log[#log] == "leave", "leave called on switch")
    H.check(Nav.fromPress("key:up", {}) == "up", "arrow keys navigate without bindings")
    H.check(Nav.fromPress("pad:a", { "fire" }) == "confirm", "fire confirms")
    H.check(Nav.fromPress("pad:b", { "focus" }) == "back", "focus goes back")
    H.check(Nav.fromKey("escape") == "back" and Nav.fromKey("return") == "confirm", "keys")
    H.check(Nav.fromPress("pad:x", { "bomb" }) == nil, "other actions ignored")
end
