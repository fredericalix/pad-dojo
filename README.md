<p align="center">
  <img src="docs/images/logo.png" width="400" alt="Pad Dojo logo: a red torii gate with the player's ship and bullets under it, next to the words PAD DOJO">
</p>

# Pad Dojo

Pad Dojo (パッド道場) is a training bench for shoot 'em up players, built around
the controller. It has two halves:

- **Training**: thirteen short drills, each teaching one technique of the genre
  (tapping, streaming, cutbacks, focus, bombs...), with a tutorial card, a
  demonstration by a ghost ship, a score out of 100 and a grade. A daily
  session picks four blocks for you every day; grades, belts and badges track
  your progress.
- **Free play**: a minimal vertical shoot 'em up for trying out button layouts
  on leverless (all-button) controllers: timed sessions, bullet patterns or
  enemy waves, and a table comparing four layout profiles.

It is written for LÖVE 11.5 in pure Lua, with no images and no sound samples:
everything is drawn with simple shapes, and the sound effects are computed by
the program. The interface is available in English, French and Japanese; the
bundled assets are the Japanese font and the music.

![An attempt in progress at the "Static and aimed" drill, level 2: the ship weaves through two fixed fans of green bullets while pink aimed shots follow it; the panel on the right shows the time left, the hits taken and the state of every button](docs/images/drill.png)

*A drill in progress: "Static and aimed", level 2.*

The [website](https://fredericalix.github.io/pad-dojo/) holds the player's
documentation, with screenshots, in English, French and Japanese. This file is
the reference for running the project from its source and working on it.

## Running it

There are two ways: a ready-made package, which needs nothing else, or the
project folder run with LÖVE.

### Ready-made packages

Download a package from the
[releases page](https://github.com/fredericalix/pad-dojo/releases). The
packages are built by GitHub Actions (see [Packages](#packages)).
They are not signed, so each system asks for a confirmation the first time.

| System | File | First launch |
|---|---|---|
| Windows 64-bit | `pad-dojo-<version>-windows-x64.zip` | unzip, run `PadDojo.exe`; on the SmartScreen warning choose "More info", then "Run anyway" |
| macOS (Intel and Apple silicon) | `pad-dojo-<version>-macos.zip` | unzip, open `Pad Dojo.app`; macOS refuses, then allow it in System Settings > Privacy & Security > "Open Anyway" |
| Linux x86_64 | `pad-dojo-<version>-linux-x86_64.AppImage` | `chmod +x` the file, then run it |
| any, with LÖVE 11.5 installed | `pad-dojo-<version>.love` | `love pad-dojo-<version>.love` |

A package keeps its save files in another folder than the project run with
LÖVE: see [Save files](#save-files).

### From the project folder

You need LÖVE 11.5 (<https://love2d.org>). Start the program with the `love`
command followed by the project folder.

#### Windows

1. Install LÖVE 11.5 with the installer from the website.
2. In a terminal:

   ```
   "C:\Program Files\LOVE\love.exe" C:\path\to\pad-dojo
   ```

   You can also drag the project folder onto `love.exe`.

#### Ubuntu

```
sudo apt install love
love /path/to/pad-dojo
```

Check the version with `love --version`. If the distribution package is older
than 11.5, use the AppImage from the website:

```
chmod +x love-11.5-x86_64.AppImage
./love-11.5-x86_64.AppImage /path/to/pad-dojo
```

#### macOS

Copy `love.app` to `/Applications`, then:

```
/Applications/love.app/Contents/MacOS/love /path/to/pad-dojo
```

## Quick start

The program opens on the home screen:

| Menu | What it does |
|---|---|
| Daily session | four blocks picked for you every day (about ten minutes) |
| Drills | the library: one technique at a time, with a demonstration |
| Free play | the layout bench: bullet patterns or enemy waves |
| Progress | grades, belts and badges |
| Settings | bindings, profiles, language, display |
| Quit | leave (everything is already saved) |

Menus are driven with the directions (or the arrow keys), **Fire** or **Enter**
to confirm, **Focus** or **Esc** to go back. Every screen shows its keys at the
bottom.

1. Open **Settings**, choose **Remap inputs** and bind your controller (see
   [Remap mode](#remap-mode-f5)).
2. Open **Drills** and start with *Precision tap*: read the card, watch the
   demonstration, then play the attempt.
3. Come back every day for the **Daily session**.

The panel beside the playfield (under it in TATE) shows the active profile,
the state of the screen, the ten actions lit up as they are pressed, the
direction held and the identifier of the last raw input.

## Drills

Each drill lasts 40 or 45 seconds, has three levels, and ends with a score
from 0 to 100, a grade, the measures behind the score and one line of advice.
There is no death: a hit costs points. The library shows the drills theme by
theme; the "#" column is the recommended order, and the first drill never
attempted is marked as the next one.

| # | Theme | Drill | Length | What it trains |
|---|---|---|---|---|
| 1 | Pad control | Precision tap | 40 s | one short tap moves the ship a few pixels: stop exactly where you aim |
| 2 | Pad control | Reach the mark | 40 s | cross the screen at full speed, then stop dead on a spot |
| 6 | Pad control | Focus switch | 45 s | focus to thread the narrow gaps, full speed for the long moves |
| 3 | Aimed shots | Tap-dodge | 45 s | a small tap aside makes an aimed burst miss, without leaving your spot |
| 5 | Aimed shots | Streaming | 45 s | drift slowly and steadily so that aimed shots land behind you in one tidy line |
| 9 | Aimed shots | Cutback | 45 s | before running out of room, flick toward the wall to open a gap and cut back through it |
| 13 | Aimed shots | Herding | 45 s | misdirection: be away when the emitter aims, then slip into the spot it left clean |
| 4 | Static shots | Safe lanes | 40 s | sit in the middle of a static pattern's lane, and change lane when it shifts |
| 11 | Static shots | Static and aimed | 45 s | stay in the lane between fixed fans and dodge each aimed shot with a small step |
| 10 | Reading | Bullet rain | 45 s | read random groups of bullets while they are high and drift early into the gap |
| 12 | Reading | Look ahead | 45 s | watch the emitters at the top and cross over before their wall drops |
| 7 | Attack and bombs | Priority target | 45 s | get under the flashing big ship and focus your fire to destroy it before it shoots |
| 8 | Attack and bombs | Reflex bomb | 45 s | when a wall has no gap, bomb at once (a bomb you die with is wasted) |

A drill opened for the first time starts with its **tutorial card** (what the
technique is, when to use it, the usual mistake), followed by a
**demonstration** of up to 15 seconds by a ghost ship (Fire or Enter skips it),
then a 3-2-1 countdown and the attempt. The result card offers Retry, Next
level, Replay the tutorial and Back. Most drills use a fixed seed per level,
so the demonstration shows the very layout you are about to face; Priority
target, Reflex bomb, Bullet rain and Look ahead draw a new one at every attempt
(numbered from the attempts already recorded, so a recorded layout does not
come back, from one visit or launch to the next), and their demonstration plays
a layout of its own.
Only Reflex bomb gives bombs (unlimited); the other drills give none.

## Grades and belts

### Grades

| Grade | Score |
|---|---|
| S | 95 and more |
| A | 80 to 94 |
| B | 60 to 79 |
| C | 40 to 59 |
| none | under 40 |

The **usual score** of a drill level is the median of its last five scores
(the lower middle one when there are four); it exists from the third attempt.
It is what the library, the progress screen and the belts use, so one lucky
run does not change your grade. The progress screen also shows the best score
and the **regularity**: the share of the last ten scores at 60 or more (B or
better).

In the grade cells, a dash means "never tried" and a dim dot means "tried,
but below C". Before the third attempt, the library and the progress screen
show the best grade, dimmed.

### Belts

Each drill earns points at each of its three levels from its usual grade:
C 1, B 2, A 3, S 4, so 12 points per drill at most. A belt is the share of the
points reached, per theme (the drills of the theme) and overall (all thirteen
drills):

| Belt | From |
|---|---|
| White | 0% |
| Yellow | 10% |
| Orange | 25% |
| Green | 40% |
| Blue | 55% |
| Brown | 75% |
| Black | 90% |

Belts and the daily picks count every layout together. The progress screen can
filter the skills, grades and curves by layout profile (all layouts, F1 to F4).

## Badges

Twenty badges, earned once and never lost:

| Badge | How to earn it |
|---|---|
| First Steps | Finish your first training attempt. |
| Dojo Student | Read the tutorial of all 13 drills. |
| Flawless Form | Score 95 or more in a drill (grade S). |
| Pad Whisperer | Usual score of 80 or more at level 1 in every Pad control drill. |
| Sharpshooter | Usual score of 80 or more at level 1 in every Aimed shots drill. |
| Steady Hands | Usual score of 80 or more at level 1 in every Static shots drill. |
| Bullet Reader | Usual score of 80 or more at level 1 in every Reading drill. |
| Demolition Crew | Usual score of 80 or more at level 1 in every Attack and bombs drill. |
| Black Belt | Reach the black belt (90% of the points) in one theme. |
| Grand Master | Reach the black belt in all five themes. |
| Three in a Row | Train three days in a row. |
| Full Week | Train seven days in a row. |
| Iron Habit | Train 30 days in a row. |
| Hundred Runs | Finish 100 attempts. |
| Dojo Veteran | Finish 500 attempts. |
| Clean Sheet | Complete a whole daily session without being hit once. |
| Bomb Sense | Score 95 or more in Reflex bomb at level 3. |
| Both Hands | Score 80 or more on the same drill and level with two different layouts. |
| Daily Starter | Complete the daily session once. |
| Regular | Complete the daily session 10 times. |

A day counts toward a streak when some training time was recorded on it
(drill attempts, daily exams and free-play sessions all count).

## Daily session

Once a day, the program plans four blocks from your history. The plan is kept
for the whole day: every attempt is saved at once, and a session left halfway
resumes where it stopped (a session started late in the evening can be
finished the next day; an older unfinished one is replaced by today's plan).

1. **Warm-up**: a Pad control drill, rotating from day to day (Precision tap,
   Reach the mark, Focus switch).
2. **Weak point**: among the drills whose usual score at their level is under
   60, the least recently practised (on a tie, the lower usual score), so that
   weak drills take turns. With no such drill, the next drill to discover: a
   drill never tried (in the recommended order), then a drill promoted to a
   level it has not played three times yet (the least recently practised
   first). Otherwise the drill with the lowest usual score (ties: the least
   recently practised).
3. **Review**: after a weak drill, the next drill to discover while there is
   one (a weak drill never holds discovery back). Otherwise the least recently
   practised drill whose usual score at its highest level with one is 60 or
   more; failing that, the least recently practised drill; failing that, the
   next drill in the recommended order.
4. **Exam**: one 60-second free-play run at your free-play difficulty, bullet
   patterns one day and enemy waves the next, with a seed that changes every
   day. Its score: 100, minus 12 per hit and 4 per bomb (bullet patterns);
   the share of waves cleared, minus 8 per hit (enemy waves); between 0 and 100.

The three drill blocks are three different drills, three attempts each, at the
lowest level whose usual score is missing or under 80 (level 3 once all three
are at 80 or more). Between two attempts of a block, the result card also
offers Back to the session (or press Focus / Esc): the block resumes at its
next attempt. The exam can be abandoned from its pause menu, which
records nothing; the language key (F12) is inactive during the exam. The
summary at the end shows the grades of the day, the belts before and after,
and the badges earned.

## Free play

Free play is the original layout bench. **Restart** or **Enter** starts a timed
session; **Restart** starts it again at any time.

- There is no death and no game over: a hit increments a counter and gives a
  short invulnerability.
- Three bombs per session, with a 1.5 s cooldown.
- At the end of a session: hits taken, bombs used, grazes and enemies
  destroyed.
- The seed fixes the sequence of waves: the same seed and the same difficulty
  give exactly the same sequence, so two layouts are compared on equal terms.
- The best result of each profile is kept per mode, per difficulty and per
  duration. Ranking: fewer hits, then fewer bombs, then more enemies destroyed,
  then more grazes.

### Enemy waves mode

**Backspace** (outside a session) or the "Mode" row of the pause menu switches
between two kinds of training:

- **Bullet patterns**: the original mode, mostly about dodging.
- **Enemy waves**: ship formations follow one another, and the next wave starts
  as soon as the previous one is destroyed or has left the screen. The faster
  you react, the more waves you face in the allotted time.

Each formation trains one move:

| Formation | What it trains |
|---|---|
| Column | lining up quickly under a file of ships |
| Row | sweeping the full width while firing |
| V | aiming at the tip, then the wings |
| Crossing | intercepting ships that rush from one edge to the other |
| Dive | dodging: the diamonds blink, then charge at the player |
| Pincer | clearing one edge, then crossing the screen to the other |
| Armoured | holding the narrow shot (focus) on a big ship before it leaves |

The first seven waves go through the seven formations; what follows is drawn
from the seed, so it is identical from one layout to the next. Speed goes up by
2% per wave. In Easy, only armoured ships fire; in Normal and Hard, some ships
release one or two aimed shots.

At the end of a session: waves cleared (no ship escaped), average time per
cleared wave, enemies escaped, hits. The records of this mode are separate from
those of the bullet patterns; the comparison table shows those of the current
mode. Ranking: more waves cleared, then fewer hits, then fewer enemies escaped.

## Controller

Any controller seen by the system works. An XInput controller (for example a
Haute42 running GP2040-CE) is recognised as a gamepad; otherwise the program
reads buttons, hat and axes directly. Hot-plugging is supported; unplugging
the controller pauses a drill or a session.

The panel always shows the identifier of the last input received:

| Identifier | Meaning |
|---|---|
| `pad:a`, `pad:dpup`, `pad:leftshoulder` | button of a recognised gamepad |
| `pad:leftx+`, `pad:triggerleft+` | axis or trigger of a recognised gamepad |
| `joy:b3` | button 3 of a raw joystick |
| `joy:h1u` | hat 1 pushed up (`u`, `d`, `l`, `r`) |
| `joy:a2-` | axis 2 pushed in the negative direction |
| `key:space` | keyboard key |

All ten actions can be rebound, directions included: a direction can be placed
on any button. If two opposite directions are held at the same time, the last
input wins.

As long as the directions stay on the D-pad, the controller firmware cleans up
opposite directions itself (SOCD setting) before the program sees them. Once
they are placed on other buttons, the rule above applies.

## Keyboard

### Fixed keys

Everywhere:

| Key | Effect |
|---|---|
| F11 | fullscreen |
| F12 | language: English, French, Japanese (inactive during the daily exam) |

In free play:

| Key | Effect |
|---|---|
| F1 to F4 | select the layout profile |
| F5 | bind the buttons of the active profile |
| F6 | rename the active profile |
| F7 | change difficulty (Easy, Normal, Hard) |
| F8 | session duration: 60 or 120 seconds |
| F9 | new random seed |
| F10 | screen rotation (TATE): none, 90° clockwise, 90° counter-clockwise |
| Backspace | training mode: bullet patterns or enemy waves |
| Tab | comparison table of the four profiles |
| Enter | start or restart the session, confirm in menus |
| Esc | pause menu, or close the current screen |

All these settings are also in the Settings screen and in free play's pause
menu, which can be driven from the controller (handy on a laptop where the F
keys need the Fn key).

### Keyboard fallback (playing without a controller)

These keys are identified by their physical position. The AZERTY column gives
the matching key on a French keyboard.

| Action | QWERTY | AZERTY |
|---|---|---|
| Up, Down, Left, Right | arrow keys | arrow keys |
| Fire | Z | W |
| Focus | Left Shift | Left Shift |
| Bomb | X | X |
| Autofire | C | C |
| Pause | P | P |
| Restart | R | R |

They can be rebound just like the controller inputs.

## Settings

| Row | Values |
|---|---|
| Profile | F1 to F4 |
| Remap inputs | see below |
| Rename profile | up to 16 characters, Japanese included |
| Difficulty | Easy, Normal, Hard (free play and the daily exam) |
| Session length | 60 or 120 s (free play) |
| Seed | free play's seed |
| Screen rotation (TATE) | none, 90° clockwise, 90° counter-clockwise; rotated, the panel moves under the playfield |
| Glow | off, low, high (see below) |
| Sound effects | off, low, medium, high (see below) |
| Music | off, low, medium, high (see below) |
| Language | English, French, Japanese |
| Fullscreen | on, off |
| Clear profile records | clears the free-play records of the active profile (training progress is kept) |

### Glow

The playfield can be post-processed: a vignette, a shockwave when a bomb goes
off, and a bloom around the bright shapes. **Low** uses one soft, wide bloom;
**high** (the default) adds a second, finer one. **Off** draws the playfield
directly. Text is never blurred, and the game plays the same with glow off.
If the graphics card cannot create the shaders or canvases, the setting shows
"unavailable" and the game runs without glow.

### Sound

Sound effects and music each have their own level: off, low, medium (the
default) or high. Both are set in the settings, and in every pause menu
(a drill, free play, the daily exam) without leaving the game.

- **Sound effects** are computed by the program at launch, in the manner of
  8-bit sound chips; there is no sound file. In a game: your shots, an enemy
  destroyed, a hit taken, a bomb, a graze, and a chime when a drill counts a
  success (a gate cleared, a mark held). Around it: the countdown, the end of
  an attempt (a fanfare when it earns a badge) and the menus.
- **Music** changes with the screen: one track for the menus, one for the
  drills, one for free play and one for the daily exam. A track fades out
  before the next one fades in, and the music is lowered while the game is
  paused.

The music is four synthwave tracks by MintoDog, published under CC0: see
[`assets/music/CREDITS.md`](assets/music/CREDITS.md).

Sound never changes a run: the game plays and scores the same with sound on,
off, or without an audio device, in which case it simply runs silent. A
missing music file only makes its screens silent.

## Languages (F12)

The program starts in English on first use. F12, or the "Language" row of the
settings, cycles through English, French and Japanese. The choice is kept in
the save file.

LÖVE's default font has no Japanese glyphs, so the project bundles Noto Sans JP
(`assets/fonts/NotoSansJP-Regular.otf`, 4.5 MB), distributed under the SIL Open
Font License 1.1: the licence text is in `assets/fonts/OFL.txt` and must stay
with the font if the project is redistributed. Rendering is therefore the same
on Windows, Ubuntu and macOS.

Latin text keeps LÖVE's default font; Noto Sans JP is only used for Japanese
characters. Profile names can also be typed in Japanese, whatever the interface
language.

If the font file is removed, the program still works: Japanese is simply no
longer offered.

## Remap mode (F5)

The program asks for the ten actions one after the other and captures the next
input, whatever it is: button, hat direction, axis or keyboard key. A controller
input replaces the action's controller binding, a keyboard key replaces its
keyboard binding.

- **Tab**: skip the action and keep its current binding.
- **Esc**: cancel without changing anything.
- At the end, a summary reports conflicts (the same input for two actions).
  **Backspace** starts over, **Enter** saves.

## Save files

Everything is saved automatically in LÖVE's save directory. A package and the
project run with LÖVE do not share it:

| System | Project folder or `.love` file run with LÖVE | Package |
|---|---|---|
| Windows | `%APPDATA%\LOVE\shmup-training` | `%APPDATA%\shmup-training` |
| Linux | `~/.local/share/love/shmup-training` | `~/.local/share/shmup-training` |
| macOS | `~/Library/Application Support/LOVE/shmup-training` | `~/Library/Application Support/shmup-training` |

To carry your progress from one to the other, copy the files of one folder
into the other while the program is closed.

| File | Content |
|---|---|
| `save.lua` | profiles, bindings, settings, free-play records |
| `progress.lua` | training history: every drill attempt and daily exam (the last 5000 are kept), tutorials read, badges, training time per day, today's daily session |
| `progress.bak.lua` | the previous valid `progress.lua`, copied before each save |
| `progress.bad.lua` | a `progress.lua` that could not be read, set aside before it is replaced |

`progress.lua` is protected against accidents:

- Before each save, the valid file on disk is copied to `progress.bak.lua`. If
  `progress.lua` is missing or unreadable at launch, the backup is loaded, so an
  interrupted write costs at most the last change.
- An unreadable `progress.lua` is copied to `progress.bad.lua` before the first
  save replaces it; when no backup can stand in for it, a notice at launch
  says so and names `progress.bad.lua`.
- A file written by a newer version of Pad Dojo is never overwritten: that
  launch runs read-only (progress is kept in memory until you quit), and a
  notice at launch says so.
- While progress is not being saved (a read-only launch, or a save that
  failed), a red line in the panel says so on every screen, until a save
  succeeds.

Deleting `save.lua` resets the profiles and settings; deleting the `progress`
files resets the training history. A `sauvegarde.lua` file written by an
earlier version is still read when `save.lua` does not exist yet.

## Tests

The automated tests run with plain Lua 5.1, against a strict fake `love`
module, from the project folder:

```
lua tests/run.lua
```

They print `N checks passed` and exit with status 1 on the first failing check.
They cover the drills (scores of a tuned autopilot and of bad players for every
drill and level), grading, progress, badges, the daily session and every scene.

The visual checks run the real LÖVE on a temporary copy of the project, under a
test save identity (`shmup-training-test`), so the real save is never read or
changed:

```
tests/visual.sh <scenario>
```

The screenshots are copied to `/tmp/paddojo-shots/<scenario>/`. The scenarios
are defined in `tests/visual/driver.lua`: `freeplay`, `glow`, `drill`,
`progresscap`, `progress`, `daily`, `audio` (checks that the effects are built
and that the four tracks play), `readme` (the screenshot at the top of this
file, `docs/images/drill.png`), and `all`, which shows every screen in the
three languages, with and without rotation, and `site` (the screenshots of the
website, see below). Set `LOVE_BIN` to use another LÖVE executable. The visual
checks are silent: the driver mutes the output.

## Packages

`tools/package.sh` builds the packages into `dist/`:

```
tools/package.sh                  # the four packages
tools/package.sh love windows     # only some of them
VERSION=v1.2.0 tools/package.sh   # name them (default: git describe)
```

Nothing is compiled. Each package is the official LÖVE 11.5 build of its
platform, downloaded into `build/cache/` and checked against a SHA-256 written
in the script, with the game archive attached: appended to `love.exe` on
Windows, placed in the application bundle on macOS, placed in the AppImage on
Linux. The script needs `zip`, `unzip`, `curl` and `python3`. The `love`,
`windows` and `macos` targets run on Linux and macOS; the `linux` target needs
an x86_64 Linux machine, because it runs the official AppImage and
`appimagetool` to repack it.

`.github/workflows/build.yml` runs the tests, then this script, on GitHub
Actions:

- on every push to `main`, the four packages are artifacts of the run, kept
  14 days (Actions tab, signed in);
- on a tag that starts with `v`, they are also attached to a GitHub release
  named after the tag:

  ```
  git tag v1.0.0
  git push origin v1.0.0
  ```

The packages keep the LÖVE icon, and they are not signed or notarized.

## Website

`site/` is the website: an introduction page and the player's documentation,
in English, French and Japanese, built with [Astro](https://astro.build) and
[Starlight](https://starlight.astro.build) (Node 22 or later). From `site/`:

```
npm install
npm run dev       # local preview, rebuilt as the files change
npm run build     # checks the data, builds into site/dist/, checks every link
npm run shots     # takes the screenshots again (needs LÖVE, about four minutes)
```

- The pages are in `site/src/content/docs/`: English at the root, French in
  `fr/`, Japanese in `ja/`, the same files in each. Links between pages are
  relative, so they hold in every language.
- The names and texts of the drills, badges, belts and themes are not copied:
  the pages read them from `src/lang/`. The few facts the pages need beside
  that (order of the drills, lengths, measures) are in `site/src/data/game.ts`,
  and the build fails if they no longer match the game's sources.
- `npm run shots` runs the visual scenario `site` (`tests/visual.sh site`),
  which plays the game on a copy with a test save and takes every screenshot
  in the three languages, then converts them into `site/src/assets/shots/`.
  The screenshots are committed, so building the website does not need LÖVE.
- `tools/logo.py --mark` draws the square mark used as the website's icon.

`.github/workflows/site.yml` builds the website and publishes it on GitHub
Pages on every push to `main` that touches `site/` or the game's strings. The
repository's Pages source must be set to "GitHub Actions".

## Project structure

| File | Role |
|---|---|
| `conf.lua` | window, vsync, save directory |
| `main.lua` | LÖVE callbacks, 60 Hz fixed-step loop, global keys, scenes |
| `src/scenes.lua` | scene manager, fades and notices |
| `src/scenes/home.lua` | home screen |
| `src/scenes/drills.lua` | drill library |
| `src/scenes/drill.lua` | one drill: tutorial, demonstration, attempt, result |
| `src/scenes/daily.lua` | daily session: overview, blocks, summary |
| `src/scenes/progress.lua` | progress screen: overview, badges, detail |
| `src/scenes/settings.lua` | settings screen |
| `src/scenes/freeplay.lua` | free play: game, pause, remap, rename, comparison table, daily exam |
| `src/drills/` | the thirteen drills (`init.lua` is the registry; `floor.lua` is a helper) |
| `src/pilot.lua` | autopilot helpers for the drills' ghost demonstrations |
| `src/grading.lua` | grades, usual score, belts, exam score |
| `src/progress.lua` | training history and its file |
| `src/badges.lua` | badge rules |
| `src/daily.lua` | daily session plan |
| `src/recap.lua` | the player's standing, for the menu panels |
| `src/game.lua` | game logic and measures |
| `src/patterns.lua` | bullet patterns and schedule of the patterns mode |
| `src/waves.lua` | formations of the enemy waves mode |
| `src/input.lua` | raw inputs, bindings, action state |
| `src/nav.lua` | menu navigation commands |
| `src/actions.lua` | setting changes shared by every screen |
| `src/remap.lua` | remap mode |
| `src/menu.lua` | free play's pause menu |
| `src/profiles.lua` | profiles, settings, records, save file |
| `src/serial.lua` | data files written as Lua tables |
| `src/render.lua` | scaling, rotation, playfield, overlays |
| `src/glow.lua` | glow post-process |
| `src/audio.lua` | sound effects and music: levels, music of each screen, fades |
| `src/synth.lua` | recipes of the sound effects and their synthesis |
| `src/panel.lua` | information panel |
| `src/ui.lua` | shared interface components |
| `src/gfx.lua` | palette, fonts, text and line breaking |
| `src/i18n.lua`, `src/lang/` | interface strings in the three languages |
| `assets/fonts/` | Noto Sans JP Japanese font and its licence |
| `assets/music/` | the four music tracks and their credits |
| `docs/images/` | the logo and the screenshot of this file |
| `tools/logo.py` | draws the pixel-art logo (`docs/images/logo.png`) and the website's icon |
| `tests/` | test runner, fake `love` module, test files, visual checks |
| `tools/package.sh` | builds the Windows, macOS and Linux packages |
| `docs/design.md` | design document of the training part: research, goals, choices |
| `.github/workflows/build.yml` | tests and packages on GitHub Actions |
| `site/` | the website: Astro and Starlight, pages in three languages, screenshots |
| `.github/workflows/site.yml` | builds the website and publishes it on GitHub Pages |

## License

Pad Dojo is released under the BSD 3-Clause License: see [LICENSE](LICENSE).

The Noto Sans JP font in `assets/fonts/` is under the SIL Open Font License
(`assets/fonts/OFL.txt`). The music in `assets/music/` is by MintoDog, under
CC0 (`assets/music/CREDITS.md`). The packages also contain LÖVE, which has its own
licence (zlib, with the licences of its libraries); they carry these texts
and the music credits.
