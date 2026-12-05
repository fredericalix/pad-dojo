-- Test tools shared by every test file: booting the game, stepping frames,
-- fake input and the check counter.

return function(M)
    local H = {}
    local passed = 0

    -- Fresh start: reload every game module, run main.lua, then love.load().
    function H.boot()
        for k in pairs(package.loaded) do
            if k:match("^src%.") then package.loaded[k] = nil end
        end
        dofile("main.lua")
        love.load()
    end

    -- Boots, then opens Free play from the home screen (third row).
    function H.freeplay()
        H.boot()
        H.tap("down") H.tap("down") H.tap("return")
        assert(select(2, require("src.scenes").current()) == "freeplay", "H.freeplay: free play not reached")
    end

    -- The free-play scene's application state.
    function H.app() return require("src.scenes.freeplay").app end

    function H.frame(n)
        for _ = 1, (n or 1) do
            M.advance(1 / 60)
            love.update(1 / 60)
            M.resetDepth()
            love.draw()
            assert(M.depth() == 0, "unbalanced push/pop")
        end
    end

    function H.key(k, sc) love.keypressed(k, sc or k, false) end
    function H.keyup(k, sc) love.keyreleased(k, sc or k) end
    function H.tap(k, sc) H.key(k, sc) H.frame(2) H.keyup(k, sc) H.frame(2) end

    function H.check(cond, label)
        if not cond then error("FAILED: " .. label, 2) end
        passed = passed + 1
    end

    function H.near(a, b) return math.abs(a - b) < 1e-6 end

    -- Fake joystick; `isGamepad` selects the gamepad or raw-joystick path.
    function H.pad(name, isGamepad, axes)
        axes = axes or {}
        return {
            isGamepad = function() return isGamepad end,
            getName = function() return name end,
            getAxisCount = function() return #axes end,
            getAxis = function(_, i) return axes[i] end,
            isConnected = function() return true end,
        }
    end

    function H.passed() return passed end

    return H
end
