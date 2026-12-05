return function(H, M)
    H.boot() H.freeplay() H.tap("return")
    H.frame(120)
    local Glow = require("src.glow")
    H.check(Glow.quality() == "high" and M.canvasCount() > 0, "glow active by default")
    local n = M.canvasCount()
    M.window.w, M.window.h = 1280, 800 H.frame(2)
    H.check(M.canvasCount() > n, "canvases rebuilt after a resize")
    -- Rotation: glow stays on, the frame draws, and the canvas matches the
    -- playfield's new pixel size (1280 x 800: 1.25 unrotated, larger rotated).
    local realRender, lastCanvas, lastScale = Glow.render, nil, nil
    Glow.render = function(w, h, s, fn, fx)
        lastCanvas, lastScale = realRender(w, h, s, fn, fx), s
        return lastCanvas
    end
    local scales = {}
    for _, rot in ipairs({ 1, 3, 0 }) do
        local calls = M.drawCalls()
        H.key("f10") H.frame(3)
        local Profiles = require("src.profiles")
        H.check(Profiles.data.settings.rotation == rot and Glow.quality() == "high" and M.drawCalls() > calls,
            "rotation " .. rot .. ": glow on, frame drawn")
        H.check(lastCanvas and lastCanvas:getPixelWidth() == math.ceil(480 * lastScale)
            and lastCanvas:getPixelHeight() == math.ceil(640 * lastScale),
            "rotation " .. rot .. ": canvas at the playfield's pixel size")
        scales[rot] = lastScale
    end
    Glow.render = realRender
    H.check(scales[1] == scales[3] and scales[1] > scales[0], "rotated layouts use the larger scale")
    M.shadersBroken = true H.boot() H.freeplay() H.tap("return") H.frame(60)
    H.check(require("src.glow").quality() == "off", "falls back when shaders fail")
    M.shadersBroken = false M.canvasesBroken = true H.boot() H.freeplay() H.tap("return") H.frame(60)
    H.check(require("src.glow").quality() == "off", "falls back when canvases fail")
    M.canvasesBroken = false

    -- Glow.render leaves canvas, shader, blend mode, scissor and colour as
    -- it found them, and draws the game into its canvas.
    M.window.w, M.window.h = 900, 720
    H.freeplay() H.tap("return") H.frame(30)
    Glow = require("src.glow")
    local Profiles, Actions = require("src.profiles"), require("src.actions")
    local lg = love.graphics
    lg.setScissor(10, 20, 30, 40) lg.setColor(0.5, 0.25, 1, 0.75) lg.setBlendMode("add")
    local before = { M.graphicsState() }
    local drawn = false
    local canvas = Glow.render(480, 640, 1.125, function() drawn = true end, { shock = { x = 240, y = 500, t = 0.5 } })
    local after = { M.graphicsState() }
    H.check(canvas ~= nil and drawn, "render returns a canvas and calls drawFn")
    H.check(after[1] == nil and after[2] == nil and after[3] == "add" and after[4] == "alphamultiply",
        "render restores canvas, shader and blend mode")
    H.check(after[5] and after[5][1] == 10 and after[5][4] == 40 and after[6] == before[6],
        "render restores scissor and colour")
    lg.setScissor() lg.setColor(1, 1, 1, 1) lg.setBlendMode("alpha")
    H.check(Glow.render(480, 640, 1.125, function() end) == canvas, "same size: canvases reused")

    -- The bomb drives the shockwave: t = 1 - life / max.
    local real, shocks = Glow.render, {}
    Glow.render = function(w, h, s, fn, fx)
        if fx then shocks[#shocks + 1] = fx.shock end
        return real(w, h, s, fn, fx)
    end
    H.key("x") H.frame(10) H.keyup("x")
    local bomb
    for _, f in ipairs(H.app().game.fx) do if f.kind == "bomb" then bomb = f end end
    local last = shocks[#shocks]
    H.check(bomb and last and H.near(last.t, 1 - bomb.life / bomb.max) and last.x == bomb.x,
        "bomb shockwave sent to the glow")
    H.check(shocks[1].t > 0 and shocks[1].t < 0.1, "shockwave starts at the ship")
    H.frame(40)
    H.check(#shocks < 40, "no shockwave once the bomb effect is over")
    Glow.render = real

    -- Low quality draws through the same canvases; off draws directly.
    local s = Profiles.data.settings
    n = M.canvasCount()
    s.glow = "low" H.frame(5)
    H.check(Glow.quality() == "low" and M.canvasCount() == n, "low: same canvases")
    s.glow = "off"
    local calls = M.drawCalls()
    H.check(Glow.render(480, 640, 1, function() error("drawn") end) == nil, "off: render returns nil")
    H.frame(5)
    H.check(M.canvasCount() == n and M.drawCalls() > calls, "off: the game draws directly")
    s.glow = "high"

    -- High-DPI screen: canvases at the real pixel size.
    M.window.dpi = 2 H.frame(2)
    H.check(M.canvasCount() > n, "canvases rebuilt when the DPI scale changes")
    M.window.dpi = 1 H.frame(2)

    -- A canvas failure mid-game (resize) turns glow off; the game still draws.
    M.canvasesBroken = true M.window.w, M.window.h = 1280, 900
    calls = M.drawCalls()
    H.frame(3)
    H.check(Glow.quality() == "off" and not Glow.available and M.drawCalls() > calls,
        "canvas failure on resize: glow off, game drawn directly")
    M.canvasesBroken = false M.window.w, M.window.h = 900, 720

    -- A failure once a canvas is bound (lost context): glow falls back, the
    -- graphics state and the stack are restored, the frame is still drawn.
    H.freeplay() H.tap("return") H.frame(10)
    Glow = require("src.glow")
    local Render = require("src.render")
    H.check(Glow.quality() == "high", "glow on before the bind failure")
    lg.setScissor(10, 20, 30, 40) lg.setBlendMode("add")
    before = { M.graphicsState() }
    local depth = M.depth()
    M.bindBroken = true
    H.check(Glow.render(480, 640, 1.125, function() end) == nil, "bind failure: render returns nil")
    after = { M.graphicsState() }
    H.check(not Glow.available and Glow.quality() == "off", "bind failure: glow off")
    H.check(M.depth() == depth and after[1] == nil and after[2] == nil and after[3] == "add"
        and after[5][3] == 30 and after[6] == before[6], "bind failure: state and stack restored")
    lg.setScissor() lg.setBlendMode("alpha")
    M.bindBroken = false
    -- The same failure in a frame: the game is drawn directly in that frame.
    H.freeplay() H.tap("return") H.frame(10)
    Glow, Render = require("src.glow"), require("src.render")
    local realDraw, direct = Render.drawGame, 0
    Render.drawGame = function(...) direct = direct + 1 return realDraw(...) end
    H.frame(1)
    H.check(direct == 1 and Glow.available, "before the failure: drawn once, through the glow")
    direct = 0
    M.bindBroken = true
    H.frame(1)   -- H.frame asserts the push / pop balance
    local cv, sh, blend, alpha, sc = M.graphicsState()
    H.check(direct == 1 and not Glow.available, "bind failure in a frame: game drawn directly")
    H.check(cv == nil and sh == nil and blend == "alpha" and alpha == "alphamultiply" and sc == nil,
        "bind failure in a frame: default state after the frame")
    Render.drawGame = realDraw
    M.bindBroken = false

    -- An error in drawFn (a drawing bug) reaches the caller; glow stays on
    -- and the stack is balanced, even if drawFn left a push behind.
    H.freeplay() H.tap("return") H.frame(10)
    Glow = require("src.glow")
    depth = M.depth()
    local ok, err = pcall(Glow.render, 480, 640, 1.125, function() lg.push() error("drawing bug") end)
    cv, sh, blend = M.graphicsState()
    H.check(not ok and tostring(err):find("drawing bug", 1, true), "drawFn error propagates")
    H.check(Glow.available and Glow.quality() == "high", "drawFn error: glow stays on")
    H.check(M.depth() == depth and cv == nil and sh == nil and blend == "alpha", "drawFn error: stack and state restored")
    H.check(Glow.render(480, 640, 1.125, function() end) ~= nil, "drawFn error: next render works")

    -- A second init releases the canvases it had.
    n = M.canvasCount()
    local alive = M.liveCanvases()
    Glow.init()
    H.check(M.liveCanvases() == alive - 6, "init again: canvases released")
    H.frame(1)
    H.check(M.canvasCount() == n + 6 and M.liveCanvases() == alive, "init again: canvases created afresh")

    -- Setting: off / low / high from the shared action, with a notice.
    H.boot()
    Glow, Profiles, Actions = require("src.glow"), require("src.profiles"), require("src.actions")
    local I18n, Scenes = require("src.i18n"), require("src.scenes")
    s = Profiles.data.settings
    H.check(s.glow == "high", "glow defaults to high")
    Actions.cycleGlow(1)
    H.check(s.glow == "off" and Scenes.notice() == I18n.t("notice.glow", I18n.t("glow.off")), "high -> off, notice")
    Actions.cycleGlow(1)
    H.check(s.glow == "low" and M.files["save.lua"]:find('%["glow"%] = "low"'), "off -> low, saved")
    Actions.cycleGlow(-1) Actions.cycleGlow(-1)
    H.check(s.glow == "high", "back: low -> off -> high")
    -- Settings row.
    local Settings = require("src.scenes.settings")
    local row
    for _, item in ipairs(Settings.list.items) do if item.id == "settings.glow" then row = item end end
    H.check(row and row.value() == I18n.t("glow.high"), "settings row shows the quality")
    row.action(1)
    H.check(s.glow == "off" and row.value() == I18n.t("glow.off"), "settings row cycles")
    row.action(-1)
    Glow.available = false
    H.check(row.value() == I18n.t("glow.unavailable"), "settings row: unavailable")
    Actions.cycleGlow(1)
    H.check(Scenes.notice():find(I18n.t("notice.no_glow"), 1, true), "notice says glow is unavailable")
    Actions.cycleGlow(-1)

    -- Save file: missing or invalid glow loads as high, low and off are kept;
    -- nothing else in the file changes.
    local saved = M.files["save.lua"]
    M.files["save.lua"] = saved:gsub('%s*%["glow"%] = "high",', "")
    H.check(not M.files["save.lua"]:find("glow"), "save without glow")
    H.boot()
    H.check(require("src.profiles").data.settings.glow == "high", "missing glow loads as high")
    require("src.profiles").save()
    H.check(M.files["save.lua"] == saved, "saved again: same file, glow added back")
    for value, expected in pairs({ low = "low", off = "off", ultra = "high" }) do
        M.files["save.lua"] = saved:gsub('%["glow"%] = "high"', '["glow"] = "' .. value .. '"')
        H.boot()
        H.check(require("src.profiles").data.settings.glow == expected, "glow " .. value .. " loads as " .. expected)
    end
    M.files["save.lua"] = nil
end
