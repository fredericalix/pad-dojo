# Pad Dojo

A shmup training bench for leverless controllers: LÖVE 11.5, pure Lua, no
dependency. `README.md` is the reference for features, save files and the
role of every source file; this file only holds what a contributor must know
before changing the code.

## Language

- Talk to the owner in French.
- Everything in the repository is in English: code, comments, tests, docs,
  commit messages. Interface strings live in `src/lang/` (en, fr, ja).

## Commands

Run from the project folder.

```
lua tests/run.lua          # full suite, 1 to 4 minutes; prints "N checks passed", exits 1 on the first failure
for f in main.lua conf.lua $(find src tests -name '*.lua'); do luac -p "$f"; done   # syntax
tests/visual.sh <scenario> # real LÖVE on a copy, screenshots in /tmp/paddojo-shots/<scenario>/
tools/package.sh           # Windows, macOS and Linux packages into dist/ (linux needs x86_64 Linux)
(cd site && npm run build) # website: data check, pages into site/dist/, link check
```

The suite is slow because it plays every drill at every level with autopilots
and simulated players; give it a long timeout rather than running a part of it.
There is no way to run a single test file other than editing `FILES` in
`tests/run.lua` locally.

## Rules that are easy to break

- **Never run LÖVE on the project folder, and never read, change or delete
  the owner's save folder** (`.../LOVE/shmup-training/`, and
  `.../shmup-training/` for a package). To see the game, use
  `tests/visual.sh`: it copies the project and switches to the save identity
  `shmup-training-test`. Add a scenario to `tests/visual/driver.lua` when a
  new screen needs a look.
- **Lua 5.1 syntax only.** The game runs on LuaJIT; the tests run on whatever
  `lua` is installed (5.4 on CI). No `goto`, integer division, bit operators
  or `<const>`; nothing from LuaJIT's `ffi` or `bit` either.
- **`t.identity` in `conf.lua` stays `shmup-training`**, and the format of
  `save.lua` does not change: existing saves must keep loading. `progress.lua`
  has a `version` field; a file from a newer version is never overwritten.
- **The simulation is deterministic.** Fixed 60 Hz step, every random draw
  comes from the run's seed, no wall clock inside the game logic. The drill
  tests depend on it: the same seed must give the same score.
- **Sound is cosmetic.** The game asks for an effect with `game:sound(name)`
  and never reads anything back from `src/audio.lua`; a run gives the same
  result with or without a listener, and `tests/test_audio.lua` checks it for
  every drill. Effects are recipes in `src/synth.lua`, not files. Visual
  checks are muted by the driver.
- **Every interface string exists in the three languages.** `tests/test_i18n.lua`
  fails on a missing key and on a string used in code but not defined.
- **Tests use a strict fake `love`** (`tests/mock.lua`): calling a LÖVE
  function it does not define is an error, so add it to the mock with the
  real signature. The mock pins the clock; tests must not depend on the
  date or the time zone.

## Changing a drill

A drill is one file in `src/drills/`, listed in `Drills.ORDER`
(`src/drills/init.lua`): data, hooks run by `src/game.lua`, the score, and an
autopilot used for the ghost demonstration. `tests/test_drills.lua` holds the
tuning contract of each drill and prints the scores of every simulated player:

- the autopilot scores at least 95 at every level, doing nothing scores under 40;
- simulated humans of two speeds (fast and slow inputs) land where the drill
  intends, which the test states drill by drill;
- the degenerate strategies (stay still, mash, bomb everything) score low.

After changing a pattern or a threshold, read those printed lines, not only
the pass count. Random-pattern drills take their seed from the number of
recorded attempts, and the demonstration uses another seed than the attempt.

## Daily session

The pick rules are in `src/daily.lua` and described in the README. A property
test in `tests/test_daily.lua` simulates 33 score profiles over 90 days and
bounds how long a drill can go without being proposed; keep it green when
touching the rules, and keep the README section in step.

## Website

`site/` is an Astro and Starlight website: the README has the commands.

- **A page exists in the three languages**, at the same path: English in
  `site/src/content/docs/`, French in `fr/`, Japanese in `ja/`. The French and
  Japanese pages are the one place in the repository that is not in English.
  Change the three together; the build fails on a missing page.
- **Interface terms quoted in a page are the game's own** (`src/lang/`), in
  the language of the page: its screenshots are taken in that language.
- **Links between pages are relative** (`../controller/`), and a link to a
  heading uses the heading of that language. `npm run build` checks them all.
- **Drill names, badges, belts and themes come from `src/lang/`**, never typed
  into a page; `site/src/data/game.ts` is checked against the Lua sources by
  the build. After changing a drill, a badge or a screen, run the build, and
  `npm run shots` if a screenshot is now wrong.
- Screenshots come from the `site` scenario of `tests/visual/driver.lua`,
  never from a manual capture.

## Git and releases

- Commit and push only when the owner asks.
- A push to `main` runs `.github/workflows/build.yml` (tests, then packages
  as artifacts). A tag starting with `v` also publishes a GitHub release.
- A push to `main` that touches `site/` or the game's strings runs
  `.github/workflows/site.yml`, which publishes the website on GitHub Pages.
- `dist/` and `build/` are build output and are ignored.
