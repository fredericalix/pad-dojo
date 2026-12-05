# Pad Dojo Training Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn Pad Dojo from a layout bench into a shmup school: home screen, thirteen drills with tutorial and ghost demonstration, recorded progress with belts and badges, a guided daily session, and a neon look with shader glow.

**Architecture:** `main.lua` becomes a thin shell over a scene manager; today's program moves unchanged into a "freeplay" scene. Drills are data plus hooks run by the existing `Game` engine in a new "drill" mode; pure modules (`grading`, `progress`, `badges`, `daily`) hold the rules and are tested without LÖVE. Rendering gets a reusable playfield renderer and a `glow` post-process with a no-shader fallback.

**Tech Stack:** LÖVE 11.5, LuaJIT (Lua 5.1 syntax only), LÖVE shader language (GLSL ES compatible). Tests: plain `lua` with a strict mock of `love` (`tests/`), plus scripted screenshots in real LÖVE.

**Spec:** `docs/superpowers/specs/2026-12-05-dojo-training-design.md`

## Global Constraints

- LÖVE 11.5, pure Lua, Lua 5.1 syntax (no `goto`, integer division, `<const>`, bit operators). Must run on Windows, Ubuntu, macOS.
- No image or sound files; the only bundled asset is the Japanese font. Canvases created at run time are allowed. Audio modules stay disabled.
- The simulation (`src/game.lua`, drills' `setup`/`update`/`metrics`/`score`/`pilot`) is deterministic and never calls `love.graphics`.
- `t.identity` stays `shmup-training`; `save.lua` keeps its format and content.
- All repository content in English: comments, docs, test labels, commit messages.
- Every user-visible string goes through `I18n.t` and exists in `en`, `fr` and `ja`.
- If a shader or canvas cannot be created the game runs without glow; nothing else changes.
- Fixed 60 Hz step and input handling are untouched by rendering work.
- Before writing code against a LÖVE API not already used in the repository (canvases, shaders, blend modes), look it up with the Context7 tools (`/websites/love2d_wiki`).
- Grades: S from 95, A from 80, B from 60, C from 40, none below. Scores are integers clamped to 0..100.
- Work on branch `dojo-training`; one commit per task; never push.
- After every task: `lua tests/run.lua` ends with `checks passed` and exit code 0, and `for f in main.lua conf.lua $(find src tests -name '*.lua'); do luac -p "$f"; done` prints nothing.

## Review Focus

1. `progress.lua` is corrupt, hostile, or written by a newer version: the app starts with empty progress, does not crash, and `save.lua` is untouched. (Task 14)
2. Shaders or canvases are unavailable, or the window is resized / rotated / toggled fullscreen mid-run: glow falls back to off or rebuilds its canvases, no crash. (Task 6)
3. Controller unplugged, window focus lost, or the app quit during a demonstration, an attempt or an exam: the run pauses, nothing is recorded for the unfinished attempt, no input stays stuck, and the daily session resumes at the same block. (Tasks 9, 17)
4. Midnight passes or the system clock jumps backwards during a session: the running daily plan is finished as planned; streak and week totals never crash or go negative. (Tasks 14, 17)
5. Bindings that make the pad useless in menus (Fire or Focus unbound, both on one button, keyboard-only play): every scene stays navigable with arrows, Enter and Esc. (Task 4)

## File Map

| File | Responsibility |
|---|---|
| `main.lua` | LÖVE callbacks, fixed step, global keys (F11, F12), delegation to `Scenes` |
| `src/scenes.lua` | scene registry, switching, fade |
| `src/nav.lua` | turns a press (raw id + actions) or a key into a menu command |
| `src/ui.lua` | shared widgets: list menu, title, card, bar, grade chip, belt chip |
| `src/scenes/freeplay.lua` | today's program (game, pause, remap, rename, table) |
| `src/scenes/home.lua`, `settings.lua`, `drills.lua`, `drill.lua`, `progress.lua`, `daily.lua` | one scene each |
| `src/lang/en.lua`, `fr.lua`, `ja.lua` | strings per language (loaded by `src/i18n.lua`) |
| `src/render.lua` | layout, frame transform, playfield renderer, free-play overlays |
| `src/glow.lua` | canvases and shaders: bloom, vignette, bomb shockwave |
| `src/serial.lua` | Lua-table serialiser and sandboxed loader (extracted from `profiles.lua`) |
| `src/grading.lua` | grade, usual score, belts, exam score (pure) |
| `src/drills/init.lua` | registry, themes, recommended order, seeds |
| `src/drills/<id>.lua` | one drill each (13 files) |
| `src/pilot.lua` | helpers shared by the drills' autopilots |
| `src/progress.lua` | attempt history, tutorials, time, streak, persistence |
| `src/badges.lua` | badge rules |
| `src/daily.lua` | daily-session picks and state |
| `tests/run.lua`, `tests/mock.lua`, `tests/helpers.lua`, `tests/test_*.lua` | test runner, strict `love` mock, helpers, test files |
| `tests/visual/driver.lua`, `tests/visual.sh` | scripted screenshots in real LÖVE |

Drill ids: `tap`, `reach`, `focus` (theme `control`); `tapdodge`, `stream`, `cutback`, `herd` (`aimed`); `lanes`, `combo` (`static`); `rain`, `lookahead` (`reading`); `priority`, `bomb` (`attack`).

---

### Task 1: Test suite in the repository

**Files:**
- Create: `tests/mock.lua`, `tests/helpers.lua`, `tests/test_freeplay.lua`
- Modify: `tests/run.lua` (currently the whole 881-line harness, French labels)

**Interfaces:**
- Produces: `tests/mock.lua` returns `M` with `M.install()` (defines the global `love`), `M.files` (virtual save directory, name → string), `M.clock` accessors `M.now()` / `M.advance(seconds)`, `M.window = { w, h }`, `M.joysticks` (list), `M.fontMissing` (boolean), `M.drawCalls()`, `M.resetDepth()` / `M.depth()`.
- Produces: `tests/helpers.lua` returns `function(M) return H end` with `H.boot()` (clears `package.loaded["src.*"]`, `dofile("main.lua")`, `love.load()`), `H.frame(n)`, `H.key(k, sc)`, `H.keyup(k, sc)`, `H.tap(k, sc)`, `H.check(cond, label)`, `H.near(a, b)`, `H.pad(name, isGamepad, axes)` (fake joystick), `H.passed()`.
- Produces: every test file is `return function(H, M) ... end`; `tests/run.lua` runs the files listed in its `FILES` table in order, prints `<N> checks passed`, exits 1 with the failing label otherwise.

- [ ] **Step 1:** Split the harness: lines 1-146 (mock) into `tests/mock.lua`, 148-196 (tools) into `tests/helpers.lua`, scenarios 1-10 into `tests/test_freeplay.lua`. Translate every comment, label and error message to English. Keep every assertion.
- [ ] **Step 2:** Rewrite `tests/run.lua` as the runner described above with `FILES = { "tests/test_freeplay.lua" }`.
- [ ] **Step 3:** Run `lua tests/run.lua`. Expected: last line `8507 checks passed` (same count as before the split).
- [ ] **Step 4:** Break one assertion on purpose (e.g. expect `Profiles.COUNT == 5`), run, confirm exit code 1 and the label printed; restore.
- [ ] **Step 5:** Commit: `test: move the mock-LÖVE test suite into the repository`.

### Task 2: One file per language

**Files:**
- Create: `src/lang/en.lua`, `src/lang/fr.lua`, `src/lang/ja.lua`, `tests/test_i18n.lua`
- Modify: `src/i18n.lua` (drop the three `STRINGS.*` tables), `tests/test_freeplay.lua` (move scenario 9's key checks out), `tests/run.lua` (`FILES`)

**Interfaces:**
- Produces: each `src/lang/<code>.lua` returns a flat table `key → string`. `I18n.t`, `I18n.set`, `I18n.cycle`, `I18n.available` unchanged. New: `I18n.keys(lang)` returns the table for a language (used by tests).

- [ ] **Step 1: Write `tests/test_i18n.lua`:**

```lua
return function(H)
    local I18n = require("src.i18n")
    local en, fr, ja = I18n.keys("en"), I18n.keys("fr"), I18n.keys("ja")
    local function specs(s) local t = {} for p in s:gmatch("%%[sd]") do t[#t + 1] = p end return table.concat(t) end
    for k, v in pairs(en) do
        H.check(fr[k] and ja[k], "key in all languages: " .. k)
        H.check(specs(v) == specs(fr[k]) and specs(v) == specs(ja[k]), "same placeholders: " .. k)
    end
    for k in pairs(fr) do H.check(en[k], "no extra fr key: " .. k) end
    for k in pairs(ja) do H.check(en[k], "no extra ja key: " .. k) end
    -- Every literal key used in the code exists: scan main.lua and src/**/*.lua
    -- for T("..."), I18n.t("...") and id = "..." rows, as scenario 9 did.
end
```

Implement the scan by listing files with `io.popen('find main.lua src -name "*.lua"')` and reusing scenario 9's patterns.

- [ ] **Step 2:** Run; expected FAIL (`I18n.keys` is nil).
- [ ] **Step 3:** Move the tables to `src/lang/*.lua`; `i18n.lua` does `STRINGS[code] = require("src.lang." .. code)`; add `I18n.keys`.
- [ ] **Step 4:** Run; expected PASS, total count not lower than before.
- [ ] **Step 5:** Commit: `refactor: one file per interface language`.

### Task 3: Scene manager, free play as a scene

**Files:**
- Create: `src/scenes.lua`, `src/nav.lua`, `src/scenes/freeplay.lua`, `tests/test_scenes.lua`
- Modify: `main.lua` (shrinks to the shell), `src/render.lua` (`Render.draw(app)` unchanged in behaviour), `tests/helpers.lua`

**Interfaces:**
- Produces `src/scenes.lua`:
  - `Scenes.register(name, scene)`, `Scenes.switch(name, args)`, `Scenes.current() -> scene, name`
  - `Scenes.step()`, `Scenes.draw()`, `Scenes.press(id, actions)`, `Scenes.keypressed(key, scancode, isrepeat)`, `Scenes.textinput(text)`, `Scenes.padChanged(connected, joystick)`, `Scenes.focusLost()`, `Scenes.quit()`
  - `Scenes.fade` number 0..1 (1 = fully visible); a switch sets it to 0 and it rises by `1/9` per step.
- A scene is a table; every method optional: `enter(self, args)`, `leave(self)`, `step(self)`, `draw(self)`, `press(self, id, actions)`, `keypressed(self, key, scancode, isrepeat)`, `textinput(self, text)`, `padChanged(self, connected, joystick)`, `focusLost(self)`, `quit(self)`.
- Produces `src/nav.lua`: `Nav.fromPress(id, actions) -> cmd|nil` and `Nav.fromKey(key) -> cmd|nil`, `cmd` in `"up" "down" "left" "right" "confirm" "back"`. Mapping: actions up/down/left/right; `fire` → confirm; `focus` or `pause` → back; raw ids `key:up|down|left|right` always map to their direction; keys `return`/`kpenter` → confirm, `escape` → back.
- Produces `src/scenes/freeplay.lua`: today's `app` table and all its functions; `args.open` (`"remap"`, `"rename"`, `"table"`) opens that overlay on enter; `args.returnTo` (scene name) is switched to when that overlay closes. `Freeplay.app` exposes the table for tests.
- `main.lua` keeps: `love.load` (profiles, font, language, scenes registration, `Scenes.switch("freeplay")` for now), the fixed-step loop calling `Scenes.step()`, `love.draw` → `Scenes.draw()`, F11 and F12 handled before delegation, joystick/focus/quit callbacks forwarded.
- `H.app()` in helpers returns `require("src.scenes.freeplay").app`.

- [ ] **Step 1: Write `tests/test_scenes.lua`:**

```lua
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
```

- [ ] **Step 2:** Run; expected FAIL (module `src.scenes` not found).
- [ ] **Step 3:** Implement `src/scenes.lua` and `src/nav.lua`; move the body of `main.lua` into `src/scenes/freeplay.lua` (state, commands, `onPress`, `step`, key handling), adapting only the entry points to the scene methods. `Render.draw` multiplies nothing yet; the fade is drawn by `Scenes.draw` as a black rectangle of alpha `1 - fade` over the window.
- [ ] **Step 4:** Run; expected PASS including all of `test_freeplay.lua`.
- [ ] **Step 5:** Commit: `refactor: scene manager, free play becomes a scene`.

### Task 4: Home and Settings scenes

**Files:**
- Create: `src/ui.lua`, `src/scenes/home.lua`, `src/scenes/settings.lua`
- Modify: `main.lua` (boot on `home`), `src/menu.lua` (pause menu: add `menu.home` row, "Back to dojo"), `src/render.lua` (export `Render.begin(rotation) -> L` and `Render.finish(L, panelModel)`), `src/panel.lua`, `src/lang/*.lua`, `tests/helpers.lua`, `tests/test_scenes.lua`, `tests/test_freeplay.lua`

**Interfaces:**
- Produces `src/ui.lua`:
  - `Ui.List.new(items) -> list`; item `{ id = "home.daily", value = function() -> string|nil, hint = string|nil, action = function(dir), enabled = function() -> boolean }` (`dir` is `nil` on confirm, `-1`/`1` on left/right for rows with a value).
  - `list:nav(cmd) -> boolean` (true when handled; "back" is never handled), `list:draw(x, y, w, rowH)`, `list.index`.
  - `Ui.title(textKey, y)`, `Ui.card(x, y, w, h)`, `Ui.bar(x, y, w, h, ratio, color)`.
- Produces: `Render.begin(rotation)` pushes the frame transform (rotation, offset, scale) and returns the layout; `Render.finish(L, model)` draws the panel and pops. `model = { state = string, lines = { {label, value}, ... }, isDown = function(action) -> boolean, direction = function() -> dx, dy }`; `nil` fields fall back to the live `Input`.
- Full-page scenes draw inside the playfield rectangle (480 x 640 logical units); the panel stays visible.
- Home rows, in order: `home.daily`, `home.drills`, `home.freeplay`, `home.progress`, `home.settings`, `home.quit`. Rows whose scene does not exist yet show `home.soon` as value and do nothing.
- Settings rows: `settings.profile` (1-4), `settings.remap`, `settings.rename`, `settings.difficulty`, `settings.duration`, `settings.seed`, `settings.rotation`, `settings.language`, `settings.fullscreen`, `settings.clear`. Remap and rename do `Scenes.switch("freeplay", { open = ..., returnTo = "settings" })`.
- `Menu.selectedId() -> string`: the `id` of the highlighted pause-menu row (new, for tests).
- `H.freeplay()` helper: boots, then selects Free play from home.

- [ ] **Step 1: Add to `tests/test_scenes.lua`:**

```lua
    H.boot()
    local _, name = Scenes.current()
    H.check(name == "home", "boots on the home screen")
    H.tap("down") H.tap("down") H.tap("return")
    H.check(select(2, Scenes.current()) == "freeplay", "third row opens free play")
    H.key("escape") H.frame(2)                      -- pause menu
    local Menu = require("src.menu")
    for _ = 1, 20 do if Menu.selectedId() == "menu.home" then break end H.tap("down") end
    H.tap("return") H.frame(10)
    H.check(select(2, Scenes.current()) == "home", "pause menu returns to the dojo")
    -- Review focus 5: pad useless, keyboard still navigates everything.
    local Profiles, Input = require("src.profiles"), require("src.input")
    local p = Profiles.active()
    p.pad.fire, p.pad.focus, p.key.fire, p.key.focus = nil, nil, nil, nil
    Input.setBindings(p.pad, p.key)
    for _, row in ipairs({ 2, 3, 4, 5 }) do
        H.boot() for _ = 1, row - 1 do H.tap("down") end
        H.tap("return") H.frame(10)
        H.tap("escape") H.frame(10)
    end
    H.check(select(2, Scenes.current()) ~= nil, "every scene entered and left with arrows, Enter, Esc")
```

Also change `test_freeplay.lua` to start each scenario through `H.freeplay()`.

- [ ] **Step 2:** Run; expected FAIL ("boots on the home screen").
- [ ] **Step 3:** Implement `Ui`, the two scenes, the `Render.begin/finish` split and the menu row. Add the strings in three languages.
- [ ] **Step 4:** Run; expected PASS.
- [ ] **Step 5:** Commit: `feat: home and settings screens`.

### Task 5: Reusable playfield renderer, neon shapes

**Files:**
- Modify: `src/render.lua`, `src/gfx.lua` (palette), `tests/test_scenes.lua`
- Create: `tests/visual/driver.lua`, `tests/visual.sh`

**Interfaces:**
- Produces: `Render.drawGame(game, tick, opts)`: draws grid, shots, enemies, player, bullets, effects in playfield coordinates, with no text and no scissor. `opts = { ghost = boolean, overlay = function() }` (`ghost` draws the player translucent with a dashed outline; `overlay` is called after enemies and before bullets, for drill markers).
- Produces: `Render.field(game, tick, opts)`: clips to the playfield and calls `Render.drawGame`; replaces the body of the old `drawField`. Text (progress bar, wave number) is drawn by the caller afterwards.
- Neon style, all shapes: an outline 2.5 wide in the family colour at alpha 1, a 1-wide inner line in `C.core` (`{1, 1, 1}` at alpha 0.85), and a fill in the family colour at alpha 0.12. Bullets keep a filled disc with a white core of 0.45 radius. Background `C.bg = {0.02, 0.02, 0.045}`; grid static (no scrolling), lines every 60 units at alpha 0.06.
- `tests/visual.sh [scenario]`: copies the project to a temp folder, rewrites `t.identity` to `shmup-training-test`, installs `tests/visual/driver.lua` as `main.lua` (it requires the real one as `app_main`), runs `${LOVE_BIN:-/Applications/love.app/Contents/MacOS/love}`, prints the screenshot paths, and deletes the test save folder after copying screenshots to `/tmp/paddojo-shots/`. The driver schedules steps in real seconds (the display may run at 120 Hz), calls `love.keypressed` and `love.graphics.captureScreenshot`.

- [ ] **Step 1: Add a test:** in `test_scenes.lua`, enter free play, press Enter, run 600 frames and check `M.drawCalls()` grew and no error is raised; then assert the grid does not scroll: capture the arguments of the first `line` call at tick 10 and tick 40 (add `M.lastLine()` to the mock) and check they are equal.
- [ ] **Step 2:** Run; expected FAIL (grid scrolls).
- [ ] **Step 3:** Implement the renderer split and the neon style.
- [ ] **Step 4:** Run tests: PASS. Run `tests/visual.sh freeplay` and look at the screenshot of a running session: outlines readable, bullets brighter than enemies, player distinguishable.
- [ ] **Step 5:** Commit: `feat: neon shapes and a reusable playfield renderer`.

### Task 6: Glow, vignette and shockwave shaders

**Files:**
- Create: `src/glow.lua`, `tests/test_glow.lua`
- Modify: `src/render.lua`, `src/profiles.lua` (setting `glow`, default `"high"`, sanitised to `off|low|high`), `src/scenes/settings.lua` (row `settings.glow`), `src/lang/*.lua`, `tests/mock.lua`

**Interfaces:**
- Produces `src/glow.lua`:
  - `Glow.init()`: compiles shaders inside `pcall`; on failure `Glow.available = false`.
  - `Glow.quality() -> "off"|"low"|"high"` (the setting, forced to `"off"` when unavailable).
  - `Glow.render(w, h, pixelScale, drawFn, fx) -> canvas|nil`: renders `drawFn` (playfield coordinates, `w` x `h` logical units) to an internal canvas at `pixelScale`, applies vignette, shockwave and bloom, returns the composited canvas, or `nil` when quality is off or any canvas call fails (then it sets `Glow.available = false`). `fx = { shock = { x, y, t } }`, `t` in 0..1, or `nil`.
  - Canvases are recreated when `w * pixelScale` or `h * pixelScale` changes.
- `Render.field` draws the returned canvas at the playfield origin scaled by `1 / pixelScale`; when `nil` it draws directly as in Task 5.
- Bloom: `low` = one blur at quarter resolution; `high` = half and quarter resolution, both added. Two-pass separable blur (9 taps), added with blend mode `add`. Vignette: darkens to 55% at the corners. Shockwave: a ring of radius `t * 520` around `shock`, displacing samples by up to 6 pixels, fading with `1 - t`; driven by the existing `"bomb"` effect (`life / max`).
- Mock additions (strict): `newCanvas(w, h, opts)`, `setCanvas(c | nil)`, `getCanvas`, `clear`, `origin`, `newShader(code)` (raises when `M.shadersBroken`), `shader:send(name, ...)` (raises unless `name` is declared `extern`/`uniform` in `code`), `setShader`, `setBlendMode(mode, alphamode)`, `draw(drawable, x, y, r, sx, sy)`, `M.canvasesBroken`, `M.canvasCount()`.

- [ ] **Step 1: Write `tests/test_glow.lua`:**

```lua
return function(H, M)
    H.boot() H.freeplay() H.tap("return")
    H.frame(120)
    local Glow = require("src.glow")
    H.check(Glow.quality() == "high" and M.canvasCount() > 0, "glow active by default")
    local n = M.canvasCount()
    M.window.w, M.window.h = 1280, 800 H.frame(2)
    H.check(M.canvasCount() > n, "canvases rebuilt after a resize")
    for _, rot in ipairs({ 1, 3, 0 }) do H.key("f10") H.frame(3) end
    H.check(true, "rotation with glow draws")
    M.shadersBroken = true H.boot() H.freeplay() H.tap("return") H.frame(60)
    H.check(require("src.glow").quality() == "off", "falls back when shaders fail")
    M.shadersBroken = false M.canvasesBroken = true H.boot() H.freeplay() H.tap("return") H.frame(60)
    H.check(require("src.glow").quality() == "off", "falls back when canvases fail")
    M.canvasesBroken = false
end
```

- [ ] **Step 2:** Run; expected FAIL (module `src.glow` not found).
- [ ] **Step 3:** Implement. Check canvas options, blend modes for drawing a canvas, and the shader entry point in the docs (Global Constraints) before writing.
- [ ] **Step 4:** Run tests: PASS. Run `tests/visual.sh glow`: screenshots at high, low and off; a bomb mid-frame shows the ring; text is sharp in all three.
- [ ] **Step 5:** Commit: `feat: shader glow, vignette and bomb shockwave`.

### Task 7: Grading rules

**Files:**
- Create: `src/grading.lua`, `tests/test_grading.lua`

**Interfaces:**
- Produces:
  - `Grading.grade(score) -> "S"|"A"|"B"|"C"|nil`
  - `Grading.POINTS = { C = 1, B = 2, A = 3, S = 4 }`
  - `Grading.usual(scores) -> number|nil`: `scores` oldest → newest; `nil` under three; median of the last five; with four, the lower middle.
  - `Grading.BELTS = { "white", "yellow", "orange", "green", "blue", "brown", "black" }`, `Grading.belt(ratio) -> index` with thresholds `0, 0.10, 0.25, 0.40, 0.55, 0.75, 0.90`.
  - `Grading.clamp(x) -> integer 0..100` (rounds half up).
  - `Grading.exam(result) -> score`: mode `"session"`: `100 - 12*hits - 4*bombs`; mode `"waves"`: `100*cleared/max(1, waves) - 8*hits`.

- [ ] **Step 1: Write `tests/test_grading.lua`:**

```lua
return function(H)
    local G = require("src.grading")
    H.check(G.grade(95) == "S" and G.grade(94) == "A" and G.grade(80) == "A", "S and A bounds")
    H.check(G.grade(79) == "B" and G.grade(60) == "B" and G.grade(59) == "C", "B bounds")
    H.check(G.grade(40) == "C" and G.grade(39) == nil, "C bound")
    H.check(G.usual({}) == nil and G.usual({ 100, 100 }) == nil, "no usual score under three attempts")
    H.check(G.usual({ 10, 90, 50 }) == 50, "median of three")
    H.check(G.usual({ 10, 90, 50, 70 }) == 50, "lower middle of four")
    H.check(G.usual({ 0, 0, 100, 90, 80, 70, 60 }) == 80, "only the last five count")
    H.check(G.belt(0) == 1 and G.belt(0.0999) == 1 and G.belt(0.10) == 2, "yellow at 10%")
    H.check(G.belt(0.25) == 3 and G.belt(0.40) == 4 and G.belt(0.55) == 5, "middle belts")
    H.check(G.belt(0.75) == 6 and G.belt(0.90) == 7 and G.belt(1) == 7, "brown and black")
    H.check(G.clamp(-3) == 0 and G.clamp(120) == 100 and G.clamp(79.5) == 80, "clamp and round")
    H.check(G.exam({ mode = "session", hits = 2, bombs = 1 }) == 72, "patterns exam")
    H.check(G.exam({ mode = "waves", cleared = 9, waves = 12, hits = 1 }) == 67, "waves exam")
    H.check(G.exam({ mode = "waves", cleared = 0, waves = 0, hits = 0 }) == 0, "no wave faced")
end
```

- [ ] **Step 2:** Run; expected FAIL (module not found).
- [ ] **Step 3:** Implement `src/grading.lua`.
- [ ] **Step 4:** Run; expected PASS.
- [ ] **Step 5:** Commit: `feat: grading rules`.

### Task 8: Drill engine, pilot helpers, first drill (`tap`)

**Files:**
- Create: `src/drills/init.lua`, `src/drills/tap.lua`, `src/pilot.lua`, `tests/test_drills.lua`
- Modify: `src/game.lua`

**Interfaces:**
- A drill module returns:

```lua
{
    id = "tap", theme = "control",
    duration = { 40, 40, 40 },            -- seconds, per level
    bombs = 0,                             -- stock; math.huge = unlimited
    randomSeed = false,                    -- true: a new seed for every attempt
    shown = { "gates", "overshoots" },     -- measure keys shown, in order
    setup = function(game, level, rng) return state end,
    update = function(game, state) end,    -- once per tick while running, before enemies move
    metrics = function(game, state) return { gates = 0, overshoots = 0 } end,
    score = function(m, level) return 0 end,          -- any number; the caller clamps
    advice = function(m, level) return "advice.tap.slow" end,   -- i18n key
    pilot = function(game, state, inp) end,           -- fills inp.dx, dy, fire, focus, bomb
    draw = function(game, state, tick) end,           -- optional, rendering only
}
```

- Produces in `src/game.lua`:
  - `Game:configureDrill(def, level, seed)`: mode `"drill"`; `Game:start()` then calls `def.setup(self, level, love.math.newRandomGenerator(seed))`, sets `total = def.duration[level] * 60` and `bombStock = def.bombs`.
  - Per tick in drill mode: `self.justHit`, `self.justBombed` (true only on the tick it happened), `def.update(self, self.drill.state)`.
  - New stats, all modes: `travel` (units moved by the player), `pollutionSum` and `pollutionTicks` (each tick: number of the eight 60-unit columns holding an enemy bullet with `y > 213`).
  - `Game:spawn(ev)` (public form of `spawnEnemy`), with new flags `ev.invincible`, `ev.hp`.
  - Result in drill mode: `{ mode = "drill", drill = id, level, seed, hits, bombs, graze, kills, metrics = def.metrics(...), score = Grading.clamp(def.score(metrics, level)) }`.
  - Exported constants: `Game.SPEED_TICK = 5`, `Game.FOCUS_TICK = 125 / 60`.
- Produces `src/drills/init.lua`: `Drills.THEMES = { "control", "aimed", "static", "reading", "attack" }`, `Drills.ORDER = { "tap", "reach", "tapdodge", "lanes", "stream", "focus", "priority", "bomb", "cutback", "rain", "combo", "lookahead", "herd" }`, `Drills.get(id) -> def|nil` (nil for ids whose file does not exist yet), `Drills.list() -> defs in ORDER`, `Drills.byTheme(theme)`, `Drills.seed(def, level, attemptNo) -> integer` (fixed `1000 + level` unless `randomSeed`, then `1000 + level + 7919 * attemptNo`).
- Produces `src/pilot.lua`:
  - `Pilot.toward(inp, game, tx, ty, slowWithin)`: sets `dx`, `dy` (−1, 0, 1) toward the target, `focus` when the remaining distance on the moving axis is under `slowWithin` (default 14), zero when within 1.2 units.
  - `Pilot.clear(game, x, y, ticks, margin) -> boolean`: no current bullet, extrapolated linearly, comes within `bullet.r + Game.HIT_R + margin` of `(x, y)` during `ticks`.
  - `Pilot.pathClear(game, x, y, vx, ticks, margin) -> boolean`: same for a ship moving `vx` units per tick.
  - `Pilot.dodge(game, inp, opts) -> choice`: tries, in `opts.prefer` order (default `{ "stay", "slowL", "slowR", "fastL", "fastR" }`), the first choice clear for `opts.horizon` ticks (default 40) with `opts.margin` (default 3) inside `opts.minX..opts.maxX`; falls back to the choice with the latest collision.
- `tap` drill: gate half-width `{14, 9, 5}`; a gate is cleared after the ship's x stays inside for 18 consecutive ticks; next gate 12..60 units away (rng), direction random but centre kept in 40..440; an overshoot is entering then leaving on the far side without clearing. Score `100 * gates / target - 4 * overshoots`, target `{30, 28, 26}`. Advice: overshoots > gates/5 → `advice.tap.overshoot`, else `advice.tap.slow`. Pilot: `Pilot.toward` the gate centre with `slowWithin = 20`.

- [ ] **Step 1: Write `tests/test_drills.lua`** with these helpers and checks; the same loop will cover every later drill:

```lua
return function(H)
    H.boot()
    local Game, Drills, Grading = require("src.game"), require("src.drills"), require("src.grading")
    local function run(def, level, seed, driver)
        local g = Game.new()
        g:configureDrill(def, level, seed) g:start()
        local inp = { dx = 0, dy = 0, fire = false, focus = false, bomb = false }
        while g.phase == "run" do
            inp.dx, inp.dy, inp.fire, inp.focus, inp.bomb = 0, 0, false, false, false
            if driver then driver(g, g.drill.state, inp) end
            if inp.bomb then g.bombRequested = true end
            g:step(inp)
        end
        return g.result
    end
    local function seeds(def, level) return def.randomSeed and { 1, 2, 3, 4, 5 } or { 1 } end
    for _, def in ipairs(Drills.list()) do
        for level = 1, 3 do
            for _, n in ipairs(seeds(def, level)) do
                local seed = Drills.seed(def, level, n)
                local a, b = run(def, level, seed, def.pilot), run(def, level, seed, def.pilot)
                H.check(a.score == b.score and a.hits == b.hits, def.id .. " L" .. level .. " deterministic")
                H.check(a.score >= 95, def.id .. " L" .. level .. " pilot scores S (got " .. a.score .. ")")
                local idle = run(def, level, seed, nil)
                H.check(idle.score < 40, def.id .. " L" .. level .. " idle below C (got " .. idle.score .. ")")
                for _, k in ipairs(def.shown) do H.check(type(a.metrics[k]) == "number", def.id .. " measure " .. k) end
                H.check(type(def.advice(idle.metrics, level)) == "string", def.id .. " advice")
            end
        end
    end
    H.check(#Drills.list() >= 1 and Drills.get("tap").theme == "control", "registry")
    H.check(Drills.seed(Drills.get("tap"), 2, 9) == 1002, "fixed seed ignores the attempt number")
    -- Generic measures.
    local r = run(Drills.get("tap"), 1, 1001, function(_, _, inp) inp.dx = 1 end)
    H.check(r.metrics ~= nil and r.score >= 0 and r.score <= 100, "score clamped")
end
```

Also assert `travel` after a known move: 10 ticks of `dx = 1` without focus gives `g.stats.travel == 50`.

- [ ] **Step 2:** Run; expected FAIL (module `src.drills` not found).
- [ ] **Step 3:** Implement the engine changes, the registry, `Pilot`, and `tap`. The numbers above are starting values: change a drill's numbers only when an anchor check fails, never the checks.
- [ ] **Step 4:** Run; expected PASS; `test_freeplay.lua` still passes (determinism of the existing modes unchanged).
- [ ] **Step 5:** Commit: `feat: drill engine, pilot helpers and the precision tap drill`.

### Task 9: Drill scene and drill library

**Files:**
- Create: `src/scenes/drill.lua`, `src/scenes/drills.lua`, `tests/test_drill_scene.lua`
- Modify: `src/scenes/home.lua` (row enabled), `src/panel.lua`, `src/ui.lua` (`Ui.grade(grade, x, y, size)`), `src/lang/*.lua`

**Interfaces:**
- Consumes: `Drills`, `Grading`, `Game:configureDrill`, `Render.begin/finish/field`, `Ui.List`, `Nav`.
- Produces `src/scenes/drill.lua`, entered with `args = { drill = id, level = 1..3, source = "free"|"daily", attempts = n|nil, onDone = function(results) end }`.
  - Phases: `"tutorial"` → `"demo"` → `"countdown"` → `"run"` → `"result"`; plus `"paused"` over `demo`/`countdown`/`run`.
  - Tutorial card: `drill.<id>.name`, `drill.<id>.what`, `drill.<id>.when`, `drill.<id>.mistake`. Shown when `args.tutorial ~= false` and the tutorial has not been seen; confirm continues, back leaves.
  - Demo: 15 s (900 ticks) of the drill at the chosen level driven by `def.pilot`, player drawn as ghost, panel model fed with the pilot's inputs; confirm skips.
  - Countdown: 3 x 40 ticks. Run: live inputs; `pause` action or Esc opens the pause list (`drill.resume`, `drill.retry`, `drill.quit`).
  - Result card: score, grade, the `shown` measures (`measure.<key>` labels), `advice` line; rows `drill.retry`, `drill.next_level` (hidden at level 3), `drill.replay_tutorial`, `drill.back`.
  - `args.attempts = n`: the result card offers `drill.next_attempt` until `n` attempts are finished, then `drill.continue`, which calls `args.onDone(results)` (`results` = list of the attempt payloads below). Without `attempts`, the scene loops freely and `onDone` is never called.
  - Until Task 14, "tutorial seen" is a table local to the scene module.
  - `Drill.onAttempt` (module field, default `nil`): called with `{ drill, level, score, metrics, hits, source, ticks }` when an attempt reaches `result`. Task 14 sets it.
  - `focusLost` and `padChanged(false)` pause the run; a paused or quit attempt never calls `Drill.onAttempt`.
- Produces `src/scenes/drills.lua`: drills are listed in `Drills.ORDER` within their theme, and the first drill of `Drills.ORDER` never attempted carries a `drills.next` marker (always `tap` until Task 14). Left/right changes theme, up/down selects a drill, left/right on a drill row changes the level (1-3), confirm starts it; each row shows the three level cells (filled by Task 14, `-` for now).
- Panel model for the drill scene: `state` = phase label, `lines` = `{ {drill name, "L2"}, {measure label, live value}... }`.

- [ ] **Step 1: Write `tests/test_drill_scene.lua`:**

```lua
return function(H, M)
    H.boot()
    local Scenes, Drill = require("src.scenes"), require("src.scenes.drill")
    local got = {}
    Drill.onAttempt = function(a) got[#got + 1] = a end
    Scenes.switch("drill", { drill = "tap", level = 1, source = "free" })
    local s = Scenes.current()
    H.check(s.phase == "tutorial", "starts on the tutorial card")
    H.tap("return") H.check(s.phase == "demo", "then the demonstration")
    H.frame(30) H.check(s.game.stats.travel > 0, "the ghost moves by itself")
    H.tap("return") H.check(s.phase == "countdown", "confirm skips the demonstration")
    H.frame(125) H.check(s.phase == "run", "countdown lasts 120 ticks")
    -- Review focus 3: pause paths record nothing.
    love.focus(false) H.frame(2)
    H.check(s.phase == "paused" and #got == 0, "focus loss pauses")
    H.tap("return") H.frame(2) H.check(s.phase == "run", "resume")
    local pad = H.pad("Pad", true) love.joystickadded(pad) love.joystickremoved(pad) H.frame(2)
    H.check(s.phase == "paused", "unplugging pauses")
    H.tap("down") H.tap("down") H.tap("return") H.frame(12)
    H.check(select(2, Scenes.current()) ~= "drill" and #got == 0, "quitting records nothing")
    -- A full attempt.
    Scenes.switch("drill", { drill = "tap", level = 1, source = "free", tutorial = false })
    s = Scenes.current() H.tap("return") H.frame(125 + 40 * 60 + 5)
    H.check(s.phase == "result" and #got == 1, "one attempt reported at the end")
    H.check(got[1].drill == "tap" and got[1].level == 1 and got[1].score == 0, "idle attempt scores 0")
    love.quit()
    H.check(#got == 1, "quitting the app adds nothing")
end
```

- [ ] **Step 2:** Run; expected FAIL (scene `drill` not registered).
- [ ] **Step 3:** Implement both scenes, the panel model and the strings (tutorial copy for `tap` in three languages: what the technique is, when to use it, the usual mistake; one short line each).
- [ ] **Step 4:** Run tests: PASS. Run `tests/visual.sh drill`: screenshots of tutorial, demo, run, result in English and Japanese; nothing overlaps.
- [ ] **Step 5:** Commit: `feat: drill screen with tutorial, demonstration and result card`.

### Task 10: Pad-control drills `reach` and `focus`

**Files:**
- Create: `src/drills/reach.lua`, `src/drills/focus.lua`
- Modify: `src/lang/*.lua` (names, tutorial, advice, measures)

**Interfaces:** drill table of Task 8. The loop in `tests/test_drills.lua` covers them as soon as the files exist.

- `reach`: 40 s. Circular marks, radius `{16, 11, 7}`, centre random in x 40..440, y 120..600, at least 120 units from the previous one; cleared after 12 consecutive ticks inside. Measures `marks`, `settle` (average ticks from first entry to clearing, minus 12). Score `100 * marks / target`, target `{26, 24, 22}`. Pilot: `Pilot.toward(inp, game, mx, my, 12)`.
- `focus`: 45 s. Rows of static bullets (kind `"ring"`, one every 16 units across the width) fall at `{110, 140, 170}` units/s, one row every `{110, 95, 80}` ticks, each with one gap. Gaps alternate: wide (70 units, centre at least 160 from the previous gap) and narrow (`{34, 28, 22}` units, centre within 40 of the previous). Measures `hits`, `graze`. Score `100 - 12 * hits`. Pilot: aim at the centre of the lowest row still above the ship, full speed beyond 30 units, focus within.

- [ ] **Step 1:** Add to `tests/test_drills.lua`: `H.check(Drills.get("reach") and Drills.get("focus"), "control drills registered")` and `H.check(#Drills.byTheme("control") == 3, "three control drills")`.
- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement both drills with tutorial copy.
- [ ] **Step 4:** Run; expected PASS (anchors hold for both at three levels).
- [ ] **Step 5:** Commit: `feat: reach-the-mark and focus-switch drills`.

### Task 11: Aimed-shot drills `tapdodge`, `stream`, `cutback`, `herd`

**Files:**
- Create: `src/drills/tapdodge.lua`, `stream.lua`, `cutback.lua`, `herd.lua`
- Modify: `src/lang/*.lua`

**Interfaces:** drill table of Task 8; emitters are spawned with `Game:spawn{ invincible = true, ... }` or fire directly through `game:spawnBullet(x, y, angle, speed, "aimed")`.

- `tapdodge`: 45 s. Turrets at (140, 80) and (340, 80) alternate; each burst is `{3, 4, 5}` bullets 4 ticks apart on one angle locked at the first bullet, speed `{220, 270, 320}`, a burst every `{70, 55, 42}` ticks. Measures `hits`, `travel`. Score `100 - 15 * hits - 40 * max(0, travel - budget) / budget`, budget `16 * bursts`. Pilot: at each burst, a focused 10-unit step, toward the centre when further than 120 units from it, alternating otherwise.
- `stream`: 45 s. Emitter at (240, 70): one aimed bullet every `{7, 6, 5}` ticks, speed `{200, 240, 280}`, in spells of 240 ticks separated by 120-tick pauses. Measures `hits`, `pollution` (`pollutionSum / pollutionTicks`), `travel`. Score `100 - 15 * hits - 20 * max(0, pollution - P)`, `P = {2.2, 2.2, 2.0}`. Pilot: during a pause go to x = 60 or 420 (alternating); during a spell `Pilot.dodge` with `prefer = { "stay", slow step away from the wall, ... }`.
- `cutback`: 45 s. Same emitter, no pause. Movement room limited to `{80, 100, 120}` .. `480 - same` (the drill clamps `game.player.x` in `update` and draws the two limits). Measures `hits`, `reversals` (direction changes that cross the stream line without a hit). Score `100 - 15 * hits`; advice uses `reversals`. Pilot: stream as above; within 60 units of a limit, dash 40 units toward it at full speed, wait until `Pilot.pathClear` says a 12-tick full-speed return is clear, go back 60 units, then stream the other way.
- `herd`: 45 s. Emitters at (60, 60) and (420, 60) alternate volleys: three aimed 5-way fans 6 ticks apart, total spread `{50, 60, 70}` degrees, speed `{170, 200, 230}`, a volley every `{80, 65, 50}` ticks. Measures `hits`, `pollution`. Score `100 - 15 * hits - 15 * max(0, pollution - P)`; set `P` per level to the pilot's measured pollution plus 0.5, written as a literal. Pilot: stay near x = 90 while a volley is fired, then move to x = 390 once `Pilot.pathClear` allows, and back for the next one.

- [ ] **Step 1:** Add to `tests/test_drills.lua`: `H.check(#Drills.byTheme("aimed") == 4, "four aimed drills")`, and a technique check: a pilot for `stream` that dashes left-right at full speed all the time must score lower than the drill's own pilot (`wild.score < a.score`), which proves pollution is measured.
- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement the four drills with tutorial copy.
- [ ] **Step 4:** Run; expected PASS.
- [ ] **Step 5:** Commit: `feat: aimed-shot drills`.

### Task 12: Static and reading drills `lanes`, `combo`, `rain`, `lookahead`

**Files:**
- Create: `src/drills/lanes.lua`, `combo.lua`, `rain.lua`, `lookahead.lua`
- Modify: `src/lang/*.lua`

- `lanes`: 40 s. Emitters at y = 70, x = 120, 240, 360; each fires a fixed fan of `{7, 9, 11}` bullets over 120 degrees centred straight down, every `{40, 32, 26}` ticks, speed `{150, 180, 210}`. Every `{480, 420, 360}` ticks the fans switch between set A and set B (half a step apart), announced by the emitters flashing for 60 ticks. Level 1 draws faint lines on the safe lanes of the current set. Measures `hits`, `travel`. Score `100 - 15 * hits - 0.1 * max(0, travel - 80 * switches)`. Pilot: during the flash, move to the nearest x (sampled every 4 units at the ship's y) further than 12 units from every threat line of the coming set.
- `combo`: 45 s. Static: emitters at (140, 70) and (340, 70), fixed 5-way fans every 30 ticks, speed `{150, 170, 190}`. Aimed: emitter at (240, 60), one bullet every `{50, 40, 30}` ticks, speed `{230, 260, 290}`. Measures `hits`, `travel`. Score `100 - 15 * hits - 40 * max(0, travel - budget) / budget`, budget `14 * aimedShots`. Pilot: `Pilot.dodge` with `minX`/`maxX` set to the static lane it starts in.
- `rain` (`randomSeed = true`): 45 s. Five emitters at y = 40, x = 60..420; one bullet every `{6, 4, 3}` ticks from a random emitter, angle within `{25, 30, 35}` degrees of straight down, speed uniform in `{120..180, 140..220, 160..260}`. Measure `hits`. Score `100 - 12 * hits`. Pilot: `Pilot.dodge` with `horizon = 50` and `prefer` ordered by distance to x = 240.
- `lookahead` (`randomSeed = true`): 45 s. Every `{150, 120, 95}` ticks an emitter appears at x = 120 or 360 (rng, never more than three times on one side in a row), flashes for `{60, 45, 32}` ticks, then fires a wall covering its half plus 20 units past the centre: bullets every 10 units at the ship's row, speed `{420, 480, 540}`. Measures `hits`, `early` (walls for which the ship was on the safe half at fire time), `walls`. Score `100 - 15 * hits - 3 * (walls - early)`. Pilot: at the flash, go to the centre of the other half.

- [ ] **Step 1:** Add to `tests/test_drills.lua`: counts per theme (`static` 2, `reading` 2); for `rain` and `lookahead`, two different attempt numbers give different seeds and different bullet layouts (compare the x of the first ten bullets).
- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement the four drills with tutorial copy.
- [ ] **Step 4:** Run; expected PASS (five seeds each for the two reading drills).
- [ ] **Step 5:** Commit: `feat: static-shot and reading drills`.

### Task 13: Attack and bomb drills `priority`, `bomb`

**Files:**
- Create: `src/drills/priority.lua`, `src/drills/bomb.lua`
- Modify: `src/lang/*.lua`

- `priority`: 45 s. A wave every `{210, 180, 150}` ticks: four `square` ships drifting down and one `big` ship at a random x that flashes for `{90, 75, 60}` ticks, then fires the level's fan stream for 120 ticks and leaves. The big ship's hp is set so that focused fire from directly below destroys it in `{50, 45, 40}` ticks. Measures `timely` (big ships destroyed before their first shot), `total`, `hits`, `kills`. Score `100 * timely / total - 12 * hits`. Pilot: as soon as a big ship exists, `Pilot.toward` its x and fire with focus; otherwise aim at the lowest ship and fire.
- `bomb`: 45 s, `bombs = math.huge`. Background: one aimed bullet every 50 ticks, speed 220. Walls: every `{300, 240, 190}` ticks (rng jitter of 30), a warning line flashes for `{48, 40, 32}` ticks, then a full-width row of bullets 9 units apart falls at `{300, 340, 380}` units/s. A wall is `bombed` when a bomb is triggered while it is on screen; a bomb with no wall on screen is `wasted`. Measures `bombed`, `walls`, `wasted`, `hits`. Score `100 * bombed / walls - 10 * wasted - 10 * max(0, hits - (walls - bombed))`. Pilot: `Pilot.dodge` for the aimed bullets; `inp.bomb = true` once the wall's y exceeds 250.

- [ ] **Step 1:** Add to `tests/test_drills.lua`: `H.check(#Drills.list() == 13, "thirteen drills")`; every theme in `Drills.THEMES` has at least two drills; for `bomb`, a driver that bombs on every tick the cooldown allows scores below B (wasted bombs cost).
- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement both drills with tutorial copy.
- [ ] **Step 4:** Run; expected PASS: all 13 drills, 3 levels, both anchors.
- [ ] **Step 5:** Commit: `feat: priority-target and reflex-bomb drills`.

### Task 14: Progress store and recording

**Files:**
- Create: `src/serial.lua`, `src/progress.lua`, `tests/test_progress.lua`
- Modify: `src/profiles.lua` (use `Serial`), `main.lua` (`Progress.load()`, `Drill.onAttempt`), `src/scenes/drill.lua` (result card: difference with the usual score), `src/scenes/drills.lua` (level cells), `src/scenes/freeplay.lua` (training time), `src/lang/*.lua`

**Interfaces:**
- Produces `src/serial.lua`: `Serial.encode(value) -> string` (tables, strings, numbers, booleans; keys sorted; non-identifier keys written as `["..."]`), `Serial.read(name) -> value|nil` (`love.filesystem.load` under `pcall`, run with an empty environment, `nil` on any error).
- Produces `src/progress.lua`:
  - `Progress.FILE = "progress.lua"`, `Progress.MAX = 5000`, `Progress.VERSION = 1`
  - `Progress.clock = os.time` (replaceable in tests); `Progress.dayOf(time) -> "YYYY-MM-DD"`; `Progress.today()`
  - `Progress.load()`, `Progress.save()`; `Progress.data = { version, attempts = {}, tutorials = {}, badges = {}, days = {}, daily = nil, dailyCount = 0 }`. A file that is unreadable, not a table, or has `version > 1` yields fresh data, and `Progress.readOnly = true` in the newer-version case (never overwritten).
  - `Progress.record(a) -> attempt`: `a = { drill, level, score, metrics, hits, source, ticks }`; stores `{ t = clock(), d, l, s, h, p = Profiles.data.active, src, m }`, trims to `MAX`, adds `ticks / 60` seconds to today, saves.
  - `Progress.scores(drill, level, profile) -> { scores oldest → newest }` (`profile` nil = all layouts)
  - `Progress.usual(drill, level, profile) -> score|nil`, `Progress.best(drill, level, profile) -> score|nil`, `Progress.count(drill)`, `Progress.lastTime(drill) -> time|nil`
  - `Progress.themeRatio(theme|nil, profile) -> 0..1` (sum of `Grading.POINTS` of usual grades over `12 *` number of drills; `nil` theme = all drills), `Progress.belt(theme|nil, profile) -> index`
  - `Progress.sawTutorial(id)`, `Progress.hasSeen(id) -> boolean`
  - `Progress.addTime(seconds)`, `Progress.streak() -> days` (consecutive days with time > 0 ending today or yesterday), `Progress.weekSeconds() -> seconds` (the last seven days including today)
- `main.lua` sets `Drill.onAttempt = function(a) Progress.record(a) end`. The drill scene now uses `Progress.hasSeen(id)` / `Progress.sawTutorial(id)` instead of its local table, and the drill library uses `Progress.count(id)` for the `drills.next` marker. Free-play sessions call `Progress.addTime(duration)` when they finish.

- [ ] **Step 1: Write `tests/test_progress.lua`:**

```lua
return function(H, M)
    H.boot()
    local P, G = require("src.progress"), require("src.grading")
    local now = 1765000000   -- fixed clock
    P.clock = function() return now end
    P.load()
    H.check(#P.data.attempts == 0 and P.usual("tap", 1) == nil, "fresh progress")
    local function rec(drill, level, score, profile)
        require("src.profiles").data.active = profile or 1
        P.record({ drill = drill, level = level, score = score, metrics = {}, hits = 0, source = "free", ticks = 2400 })
    end
    rec("tap", 1, 100) rec("tap", 1, 100)
    H.check(P.usual("tap", 1) == nil and P.best("tap", 1) == 100, "two attempts: best only")
    H.check(P.belt("control") == 1, "no belt points before three attempts")
    rec("tap", 1, 50)
    H.check(P.usual("tap", 1) == 100, "median of three")
    H.check(H.near(P.themeRatio("control"), 4 / 36), "S on one of nine drill levels")
    H.check(P.belt("control") == 2, "yellow belt")
    rec("tap", 1, 0) rec("tap", 1, 0) rec("tap", 1, 0)
    H.check(P.usual("tap", 1) == 0 and P.belt("control") == 1, "belts can go down")
    rec("tap", 1, 90, 2) rec("tap", 1, 90, 2) rec("tap", 1, 90, 2)
    H.check(P.usual("tap", 1, 2) == 90 and P.usual("tap", 1, 1) == 0, "filter by layout")
    H.check(P.data.days[P.today()] == 9 * 40, "training time per day in seconds")
    -- Round trip.
    H.boot() P = require("src.progress") P.clock = function() return now end P.load()
    H.check(#P.data.attempts == 9 and P.usual("tap", 1, 2) == 90, "saved and reloaded")
    -- Streak and week (review focus 4).
    H.check(P.streak() == 1, "one day")
    now = now + 86400 H.check(P.streak() == 1, "yesterday still counts")
    now = now + 86400 H.check(P.streak() == 0, "broken after a missed day")
    now = now - 30 * 86400
    H.check(P.streak() == 0 and P.weekSeconds() == 0, "clock moved backwards: no crash, no negative")
    -- Cap.
    for _ = 1, P.MAX + 20 do P.data.attempts[#P.data.attempts + 1] = { t = now, d = "tap", l = 1, s = 1, h = 0, p = 1, src = "free", m = {} } end
    rec("tap", 1, 1) H.check(#P.data.attempts == P.MAX, "history capped")
    -- Review focus 1: bad files.
    local save = M.files["save.lua"]
    for _, bad in ipairs({ "not lua", "return 42", "error('boom')", "return { attempts = 3 }" }) do
        M.files["progress.lua"] = bad H.boot()
        P = require("src.progress")
        H.check(#P.data.attempts == 0 and not P.readOnly, "bad file tolerated: " .. bad)
    end
    M.files["progress.lua"] = "return { version = 99, attempts = {} }" H.boot()
    P = require("src.progress") P.clock = function() return now end
    rec("tap", 1, 10)
    H.check(P.readOnly and M.files["progress.lua"] == "return { version = 99, attempts = {} }", "newer file never overwritten")
    H.check(M.files["save.lua"] == save, "save.lua untouched")
    M.files["progress.lua"] = nil
    -- Serial keys.
    local S = require("src.serial")
    H.check(S.encode({ ["2026-12-05"] = 1 }):find('["2026-12-05"]', 1, true) ~= nil, "date keys quoted")
end
```

- [ ] **Step 2:** Run; expected FAIL (module `src.progress` not found).
- [ ] **Step 3:** Implement `Serial` (move the serialiser out of `profiles.lua`, keep `save.lua` byte-identical for the same data: assert it in the test by comparing `M.files["save.lua"]` before and after the refactor on a fresh boot), `Progress`, the recording hook, the usual-score line on the result card (`result.vs_usual` with a signed difference, hidden under three attempts) and the level cells in the drill library (usual grade, or best grade dimmed).
- [ ] **Step 4:** Run; expected PASS.
- [ ] **Step 5:** Commit: `feat: attempt history, usual grades and belts`.

### Task 15: Badges

**Files:**
- Create: `src/badges.lua`, `tests/test_badges.lua`
- Modify: `src/progress.lua` (call `Badges.check` at the end of `record`), `src/scenes/drill.lua` (announce new badges on the result card), `src/lang/*.lua` (`badge.<id>.name`, `badge.<id>.how`)

**Interfaces:**
- Produces: `Badges.LIST = { "first_steps", "student", "first_s", "theme_control", "theme_aimed", "theme_static", "theme_reading", "theme_attack", "black_belt", "grand_master", "streak_3", "streak_7", "streak_30", "attempts_100", "attempts_500", "clean_sheet", "bomb_sense", "both_hands", "regular_1", "regular_10" }`
- `Badges.check() -> { ids newly earned }`: evaluates every rule not yet in `Progress.data.badges`, stores `badges[id] = Progress.clock()`. Earned badges are never removed.
- Rules: `first_steps` one attempt with source other than exam; `student` all 13 tutorials seen; `first_s` a drill attempt with score ≥ 95; `theme_<t>` usual score ≥ 80 at level 1 for every drill of the theme; `black_belt` `Progress.belt(theme) == 7` for one theme; `grand_master` for all five; `streak_n` `Progress.streak() >= n`; `attempts_n` `#attempts >= n`; `clean_sheet` set by Task 17 through `Badges.grant("clean_sheet")`; `bomb_sense` an attempt of `bomb` at level 3 with score ≥ 95; `both_hands` scores ≥ 80 on one drill and level with two different profiles; `regular_n` `Progress.data.dailyCount >= n`.
- `Badges.grant(id) -> boolean` (true when newly earned).
- `Progress.record` returns the attempt with `attempt.badges = { ids }` for the result card.

- [ ] **Step 1: Write `tests/test_badges.lua`:** boot with a fixed clock; for each rule, check the badge is absent just below its condition and present at it. Pinned cases:

```lua
    rec("tap", 1, 94)  H.check(has("first_steps") and not has("first_s"), "first steps, not yet first S")
    rec("tap", 1, 95)  H.check(has("first_s"), "first S at 95")
    rec("bomb", 2, 100) H.check(not has("bomb_sense"), "bomb sense needs level 3")
    rec("bomb", 3, 95)  H.check(has("bomb_sense"), "bomb sense")
    rec("tap", 2, 80, 1) H.check(not has("both_hands"), "one layout is not enough")
    rec("tap", 2, 80, 3) H.check(has("both_hands"), "two layouts, same drill and level")
    -- theme badge needs the usual score: three attempts at 80+ on tap, reach, focus level 1
    -- exam attempts do not count for first_steps / first_s
    -- badges survive a later bad run (rec("tap", 1, 0) x5, has("first_s") still true)
    -- streak_3: three consecutive days through the injected clock
    -- attempts_100: 99 → absent, 100 → present
    -- regular_1 / regular_10: via Progress.data.dailyCount
```

- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run; expected PASS.
- [ ] **Step 5:** Commit: `feat: badges`.

### Task 16: Progress screen

**Files:**
- Create: `src/scenes/progress.lua`
- Modify: `src/scenes/home.lua` (row enabled; overall belt and today's minutes on the home screen), `src/ui.lua` (`Ui.belt(index, x, y)`, `Ui.badge(id, earned, x, y)`, `Ui.curve(scores, x, y, w, h)`), `src/lang/*.lua`, `tests/test_scenes.lua`

**Interfaces:**
- Consumes: `Progress.*`, `Badges.LIST`, `Drills`, `Grading`.
- Pages, switched with left/right: `"overview"` (five skills with bar and belt name, then the 13 drills with L1-L3 cells, then week minutes and streak), `"badges"` (20 badges in a grid, earned ones lit with their date, the others dimmed with how to earn them). Confirm on a drill row opens `"detail"`: curve of the last thirty scores of the selected level, regularity (`share of the last ten attempts at 60 or more`), number of attempts, best and usual. Back returns to overview, then to home.
- Layout filter: a row at the top cycles all / F1 / F2 / F3 / F4 and feeds the `profile` argument of every query.
- Belt chip colours: white `{0.92, 0.92, 0.95}`, yellow `{1, 0.85, 0.25}`, orange `{1, 0.55, 0.2}`, green `{0.3, 0.85, 0.45}`, blue `{0.3, 0.6, 1}`, brown `{0.6, 0.4, 0.25}`, black `{0.25, 0.25, 0.3}` with a white outline.

- [ ] **Step 1:** Add to `tests/test_scenes.lua`: with an empty history, and with a history of 60 mixed attempts over 5 days and two layouts, open Progress, visit both pages and one detail, cycle the five filter values, in the three languages, with rotation 0 and 1; assert no error and `s.page` values; assert the detail's `regularity` equals 0.7 for ten scores `{90, 90, 90, 90, 90, 90, 90, 10, 10, 10}`.
- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run tests: PASS. Run `tests/visual.sh progress` (the driver seeds a history first): overview, badges and detail readable in the side and bottom layouts.
- [ ] **Step 5:** Commit: `feat: progress screen with belts and badges`.

### Task 17: Daily session

**Files:**
- Create: `src/daily.lua`, `src/scenes/daily.lua`, `tests/test_daily.lua`
- Modify: `src/scenes/home.lua` (row enabled, shows `done` when today's session is finished), `src/scenes/freeplay.lua` (exam hook), `src/lang/*.lua`

**Interfaces:**
- Produces `src/daily.lua`:
  - `Daily.dayNumber(date) -> integer` (days since 1970-01-01 of the date at noon)
  - `Daily.level(drill) -> 1..3`: lowest level whose usual score is `nil` or under 80; 3 when all are 80 or more.
  - `Daily.plan(date) -> plan`: `{ date, index = 1, hits = 0, blocks = { {kind="drill", drill, level, attempts = 3, done = 0} x3, {kind="exam", mode, level, seed, done = false} } }`
    - Block 1: `{ "tap", "reach", "focus" }[dayNumber % 3 + 1]`.
    - Block 2: among the other drills: the one with the lowest usual score at `Daily.level` if that score is under 60; else the first never attempted in `Drills.ORDER`; else the lowest usual score.
    - Block 3: among drills not in blocks 1-2 whose usual score at `Daily.level` is 60 or more, the least recently practised; else the most recently practised other drill; else the next in `Drills.ORDER`.
    - Block 4: `mode = (dayNumber % 2 == 0) and "session" or "waves"`, `level = Profiles.data.settings.difficulty`, `seed = dayNumber % 99999 + 1`, 60 s.
  - `Daily.current() -> plan`: returns `Progress.data.daily` when its date is today **or it is started and unfinished**; otherwise builds and stores a new plan.
  - `Daily.attemptDone(hits)`, `Daily.examDone(result)` advance the plan, add hits, save; when the last block ends: `dailyCount + 1`, `Badges.grant("clean_sheet")` if `hits == 0`, and `Daily.finished() -> true`.
- `src/scenes/daily.lua`: an overview (four blocks with their state), confirm starts the current block by switching to `drill` with `source = "daily"`, `attempts = 3` and `onDone`, or to `freeplay` with `args.exam = { mode, level, seed, onDone }`. In exam mode free play locks its settings, hides the pause-menu settings rows, does not call `Profiles.submit`, and reports the result; the exam is recorded with `Progress.record{ drill = "exam." .. mode, level, score = Grading.exam(result), source = "exam", ... }`. The final summary lists the day's grades, belts that changed and badges earned.

- [ ] **Step 1: Write `tests/test_daily.lua`:**

```lua
return function(H, M)
    H.boot()
    local P, D = require("src.progress"), require("src.daily")
    local now = 1765000000 P.clock = function() return now end P.load()
    local plan = D.plan(P.today())
    H.check(#plan.blocks == 4 and plan.blocks[4].kind == "exam", "four blocks, exam last")
    H.check(plan.blocks[1].drill == ({ "tap", "reach", "focus" })[D.dayNumber(P.today()) % 3 + 1], "warm-up rotates")
    H.check(plan.blocks[1].level == 1 and plan.blocks[1].attempts == 3, "three attempts at level 1 for a beginner")
    local ids = { [plan.blocks[1].drill] = true, [plan.blocks[2].drill] = true, [plan.blocks[3].drill] = true }
    local n = 0 for _ in pairs(ids) do n = n + 1 end
    H.check(n == 3, "three different drills")
    -- Weak point: a drill with a usual score under 60 is picked before untried ones.
    -- (record three attempts at 30 on "lanes", rebuild, expect blocks[2].drill == "lanes")
    -- Level promotion: three attempts at 85 on level 1 → Daily.level == 2.
    -- Exam alternates: plan(day).blocks[4].mode ~= plan(day + 1).blocks[4].mode.
    -- Resume (review focus 3): finish two attempts of block 1, reboot, D.current().blocks[1].done == 2.
    -- Midnight (review focus 4): start the plan, move the clock forward by one day,
    --   D.current().date is still the start date until the plan is finished, then a new one.
    -- Completion: run the whole plan through D.attemptDone(0) x9 and D.examDone(result);
    --   P.data.dailyCount == 1, clean_sheet earned; with one hit it is not.
    -- Exam recording: the attempt has src == "exam", is ignored by P.belt(), and
    --   M.files["save.lua"] holds no new best record after the exam.
end
```

Write each commented case as assertions with the values stated.

- [ ] **Step 2:** Run; expected FAIL.
- [ ] **Step 3:** Implement `Daily`, the scene, and the exam hook in free play.
- [ ] **Step 4:** Run tests: PASS. Run `tests/visual.sh daily`: overview and summary screenshots.
- [ ] **Step 5:** Commit: `feat: guided daily session`.

### Task 18: Polish and documentation

**Files:**
- Modify: `src/ui.lua`, `src/scenes/drill.lua`, `src/scenes/*.lua`, `src/lang/*.lua`, `README.md`, `tests/visual/driver.lua`

- [ ] **Step 1:** Grade reveal on the result card: the grade scales from 1.6 to 1 and fades in over 18 ticks; score counts up over 30 ticks. Add a check in `test_drill_scene.lua` that the displayed score equals the final score 30 ticks after `result` starts.
- [ ] **Step 2:** Consistency pass with `tests/visual.sh all` in the three languages and both layouts: one title size (22), one row height (28), one margin (40) across scenes; no text overflows its card in French or Japanese; fix what the screenshots show.
- [ ] **Step 3:** Review the French and Japanese tutorial and advice copy for length and terms (keep the genre's own words: streaming, cutback).
- [ ] **Step 4:** Rewrite `README.md`: what Pad Dojo is, quick start (home screen), drills table, progress (grades, usual grade, belts, badges), daily session, free play (existing sections kept), glow setting, files (`save.lua`, `progress.lua`), running the tests (`lua tests/run.lua`, `tests/visual.sh`), project structure.
- [ ] **Step 5:** Run the full suite and the syntax check from Global Constraints; expected PASS and no output. Commit: `docs: README for the training features, interface polish`.
