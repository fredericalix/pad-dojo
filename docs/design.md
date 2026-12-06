# Pad Dojo: tutorials, drills and progress tracking

Design document, 2026-12-05. Status: implemented; the README describes the
program as it is.

## Intent

Pad Dojo is today a bench for comparing button layouts on a leverless
controller. The owner wants it to become a small school for getting good at
shmups on that controller: it should teach the fundamental techniques, give
short exercises to practise each one, and show how the player improves over
time. It should also be a pleasure to look at and to use.

The owner currently plays a mix of dense bullet-hell games and more classic
vertical shooters, so the training must cover both tight pattern reading and
positioning / fast kills.

## What the research says (and how it shapes the design)

Sources: Shmups Wiki (Dodging strategy, Glossary, Beginner's Guide to Shooting
Games, Boghog's bullet hell shmup 101) and Prometheus's "Full Extent of the
Jam".

- Bullets come in three families, each with its own answer. **Aimed**: one
  small tap perpendicular to the shot, which gathers shots into a single
  stream (streaming); reverse sharply (cutback) before running out of room;
  lure wide volleys to one side (herding). **Static**: place yourself in a
  safe lane ahead of time. **Random**: read and react, heading for the less
  dense area. Mixed patterns combine the answers.
- Habits: look at the top of the screen rather than at the ship; small, calm
  movements; reposition rather than thread through; avoid corners; bomb
  rather than die (beginners hoard bombs).
- Practice method: repeat short segments (5-10 s for a detail, up to 1 min),
  work on what fails, about 80% drills for 20% full runs, track consistency
  rather than best score.
- Nothing serious exists on shmups with a leverless controller, so tap
  precision drills are this application's own contribution.

Consequences: one theme per bullet family plus pad control and resources;
drills of 30-60 s; skill level computed from recent attempts, not from the
best one; the daily session ends with a short full run.

## Goals

1. A home screen giving access to: Daily session, Drills, Free play (what
   exists today), Progress, Settings.
2. Thirteen drills in five themes, each with three levels, a short tutorial
   and a demonstration played by a ghost ship.
3. A score from 0 to 100 and a grade (C, B, A, S) for every attempt.
4. Every attempt recorded; a Progress screen showing, first, drill
   completion and skill level per theme (belts), then badges.
5. A guided daily session of about 10-12 minutes that picks drills from the
   player's weak points; drills also freely selectable.
6. Neon look: ship, enemies and bullets drawn as glowing outlines, with a real
   glow done by shaders.
7. All training usable from the controller alone (home, daily session,
   drills, progress, settings), and available in English, French and
   Japanese.

## Non-goals

- Horizontal scrolling. Two of the owner's games are horizontal; the skills
  transfer and the playfield stays vertical.
- Sound and music (the audio modules stay disabled).
- Replays, online features, accounts.
- Reproducing patterns, stages or visuals of existing games. Patterns stay
  generic building blocks.
- A CRT / scanline effect and an animated background: the owner explicitly
  does not want them.

## Anti-goals

- A progress screen that rewards one lucky run: levels must reflect
  regularity.
- Drills that can be passed without using the technique they teach.
- Losing the existing save (bindings, records) or the layout comparison.
- A pretty effect that costs frames: the fixed 60 Hz simulation and input
  latency come first.

## Constraints

- LÖVE 11.5, pure Lua (LuaJIT, Lua 5.1 syntax), Windows / Ubuntu / macOS.
- No image or sound files; the only bundled asset stays the Japanese font.
  Canvases generated at run time are fine.
- Simulation stays deterministic and independent from rendering.
- `t.identity` stays `shmup-training`; `save.lua` keeps its format.
- All repository content in English (code comments, docs).
- Shaders must have a fallback: if a shader or canvas cannot be created, the
  game runs without glow.

## Approaches considered

| Topic | Chosen | Rejected, and why |
|---|---|---|
| Drills | Described as data plus small hooks, run by the existing game engine with a fixed seed | One hand-coded mini-game per drill: more code, diverging behaviour |
| Demonstration | A small autopilot per technique, checked by the tests to take no hit | Recorded inputs: cannot be produced without a human playing them |
| Neon | Real glow: playfield rendered to a canvas, blurred by shaders, added on top | Fake glow by redrawing shapes larger: weaker result, and shaders were asked for |
| History | Every attempt appended to a separate `progress.lua` | Everything in `save.lua`: it would grow with every attempt |

The owner speaks in terms of outcomes and left these technical choices to the
builder; they are the builder's calls, not decisions the owner made.

## Application structure

The flat state machine in `main.lua` becomes a small scene manager. The
program boots on the home screen instead of free play.

```
PAD DOJO                                      belt: orange
> Daily session      12 min - 4 drills picked for you
  Drills             13 drills, 5 themes
  Free play          bullet patterns / enemy waves
  Progress
  Settings           bindings, profiles, language, glow
```

| Scene | Content |
|---|---|
| Home | the menu above, overall belt, today's training time |
| Daily session | runs the day's picks one after the other |
| Drills | themes on the left, drills of the theme with best grade per level |
| Drill | tutorial card, demonstration, attempt, result card |
| Free play | today's program unchanged: patterns and waves, pause menu, remap, rename, comparison table |
| Progress | drill completion, belts, badges, per-drill history |
| Settings | what the pause menu offers today, plus glow quality |

Navigation everywhere: Up / Down / Left / Right, Fire confirms, Focus goes
back; on the keyboard, arrows, Enter and Esc. F11 (fullscreen) and F12
(language) work in every scene; the other F keys keep their meaning in free
play. The side / bottom panel and the TATE rotation apply to every scene that
shows the playfield.

Two existing screens keep needing the keyboard, as today (builder's call):
renaming a profile (text entry) and, in remap mode, skipping an action,
cancelling, and leaving a summary that has a conflict. Fullscreen is added to
Settings so it no longer depends on F11.

## Drills

Each drill lasts 30 to 60 s, has three levels, and uses a fixed seed so every
attempt is the same exercise. Four drills are the exception: Bullet rain, Look
ahead, Priority target and Reflex bomb change their seed on every attempt so
they cannot be memorised. Each run's seed comes from the number of attempts
already recorded for the drill (plus one), so a recorded layout never comes
back, across visits and launches; their demonstration uses a seed no run uses.

| Theme | Drill | What happens | What is measured |
|---|---|---|---|
| Pad control | Precision tap | Narrow gates appear at short distances; stop inside and hold 0.3 s | gates cleared, overshoots |
| Pad control | Reach the mark | Circular marks anywhere on the field, reached at full speed with a clean stop | marks reached, settling time |
| Pad control | Focus switch | Descending curtains whose gaps alternate far-and-wide and near-and-narrow | hits, grazes |
| Aimed shots | Tap dodge | Turrets fire single aimed bursts; one small tap per burst | hits, distance travelled |
| Aimed shots | Streaming | A continuous aimed stream, in spells with pauses; drift slowly one way | hits, screen pollution |
| Aimed shots | Cutback | A stream that never pauses; reverse through it before the edge | hits, clean reversals |
| Aimed shots | Herding | Wide aimed volleys from both sides; keep them on one half | hits, screen pollution |
| Static shots | Lanes | Fixed fans and rings; sit in a safe lane ahead of time (guide lines at level 1 only) | hits, distance travelled |
| Static shots | Static + aimed | A static curtain plus aimed shots; move as little as possible | hits, distance travelled |
| Reading | Random rain | Random sprays; find the gaps | hits |
| Reading | Look ahead | An enemy flashes at the top, then fires a fast wall on its side; be on the other side already | hits, early moves |
| Attack and bombs | Priority targets | Mixed waves where one dangerous ship must die before its first shot | timely kills, hits |
| Attack and bombs | Reflex bomb | Dodgeable patterns with occasional telegraphed unavoidable walls; unlimited bombs | walls bombed in time, wasted bombs, hits |

"Screen pollution" is the average number of screen columns (out of eight)
holding enemy bullets in the lower two thirds of the field: it is low when
bullets are gathered, which is exactly what streaming and herding aim for.
"Distance travelled" rewards economy of movement.

### Levels, score and grade

Each drill turns its measures into a score from 0 to 100; hits always cost
the most. Grades: S from 95, A from 80, B from 60, C from 40, no grade below.
Levels 2 and 3 tighten the drill (faster, denser, narrower). All levels are
open from the start: nothing is locked, a recommended order is only shown.

Two anchors fix the tuning and are enforced by the tests: the autopilot
scores S at all three levels of every drill, and a player who does nothing
scores below C.

### Drill flow

1. **Tutorial card**: the name, three short lines (what the technique is,
   when to use it, the usual mistake). Shown the first time; reopenable.
2. **Demonstration**: the ghost ship plays about 15 s of the drill. The panel
   shows the ghost's inputs on the same action list and direction cross as
   the player's, so the rhythm of the taps is visible.
3. **Your turn**: countdown, then the attempt.
4. **Result card**: score, grade, the measures, the difference with the
   player's usual score, and one line of advice chosen from the measure that
   cost the most. Then: retry, next level, back.

## Progress

### What is recorded

Every finished attempt: date and time, drill, level, score, grade, the
measures, the layout profile in use, and where it came from (daily session,
free choice, exam). Also: tutorials seen, badges earned with their date,
training time per day, the state of today's session. All of it lives in
`progress.lua`, next to `save.lua`, written at the end of each attempt. The
file keeps the latest 5,000 attempts.

Progress belongs to the player, not to a layout; the Progress screen can be
filtered by layout so layouts can still be compared.

### Skill levels: belts

The **usual grade** of a drill level is the median score of its last five
attempts, turned into a grade. It exists only from three attempts onwards
(three is also the size of a daily-session block); with four attempts the
lower of the two middle scores is used. Before that, the Progress screen
shows the best grade so far in a dimmed, provisional style, and the level
gives no belt points, no theme badge and no promotion to the next level in
the daily session. Each theme adds up the usual grades of its drills at the three levels (C = 1,
B = 2, A = 3, S = 4) and compares the total with the maximum.

| Belt | Share of the theme's maximum |
|---|---|
| White | start |
| Yellow | 10% |
| Orange | 25% |
| Green | 40% |
| Blue | 55% |
| Brown | 75% |
| Black | 90% |

The overall belt uses the same scale over all drills. Because belts come from
usual grades, they can go down after a run of poor attempts.

### Badges

| Badge | Earned by |
|---|---|
| First steps | finishing a first drill |
| Student | viewing all thirteen tutorials |
| First S | a first S grade |
| Theme badges (five) | usual grade A or better on every drill of the theme at level 1 |
| Black belt | a black belt in one theme |
| Grand master | a black belt in every theme |
| 3, 7 and 30 days | training that many days in a row |
| 100 and 500 attempts | that many recorded attempts |
| Clean sheet | a whole daily session without a hit |
| Bomb sense | S on Reflex bomb at level 3 |
| Both hands | grade A or better on the same drill with two different layouts |
| Regular | 1 and 10 daily sessions completed |

Badges, once earned, are kept. A newly earned badge is announced on the
result card.

### Progress screen

Opens on completion and levels, as the owner asked:

```
PROGRESS                                  Layout: all
Skills
  Pad control      ########..   green belt
  Aimed shots      #####.....   orange belt
  Static shots     ##........   yellow belt
  Reading          #.........   white belt
  Attack & bombs   ###.......   yellow belt
Drills                      L1   L2   L3
  Precision tap             S    A    B
  Streaming                 A    C    -
  ...
Badges   [First S] [7 days] [Pad control] ...
This week: 48 min - 4 days in a row
```

Selecting a drill shows the curve of its last thirty scores and its
regularity (share of the last ten attempts at B or better).

## Daily session

Four blocks, about 10-12 minutes, chosen once per day and resumable: a plan is
resumed on its own day, or the next day if it was started and not finished (a
session across midnight); an older one is replaced by today's plan.

1. **Warm-up**: one pad-control drill, rotating from day to day.
2. **Weak point**: among the drills whose usual score at their level is under
   60, the least recently practised (on a tie, the lower usual score), so that
   weak drills take turns. With no such drill, the next drill to discover: one
   never tried, in the recommended order, then one promoted to a level it has
   not played three times yet, least recently practised first. Failing that,
   the lowest usual score.
3. **Review**: after a weak drill, the next drill to discover while there is
   one, so a weak drill never holds discovery back. Otherwise the least
   recently practised drill already at B or better at its highest level with a
   usual score; failing that, the least recently practised one.
4. **Exam**: one 60 s free-play run. Bullet patterns one day, enemy waves the
   next. It uses the difficulty set for free play and a seed derived from the
   date.

The exam gets a score and a grade from its own formula (patterns: hits, then
bombs; waves: share of waves cleared, then hits). It is recorded with the
source "exam" and counts for the attempt-count badges and for Clean sheet,
but not for belts, First S or theme badges, and it is not submitted to the
per-profile records behind the comparison table: those stay for runs the
player starts on purpose in free play.

Blocks 1 to 3 are three attempts each, at the lowest level whose usual grade
is below A. A tutorial never seen is shown first. The session ends on a
summary: grades of the day, belts that changed, badges earned.

## Look and feel

- **Neon shapes**: the player triangle, enemies and bullets become bright
  outlines with a near-white core, each family in its own colour, on a
  near-black background. The scrolling grid becomes a faint static grid.
- **Glow shader**: the playfield is rendered to a canvas, a blurred copy is
  made at reduced resolution with a two-pass blur shader, and added on top.
  Text stays outside the glow so it remains sharp.
- **Background shader**: a static vignette darkening the corners.
- **Bomb shockwave shader**: a ring that briefly distorts the playfield from
  the ship outwards when a bomb is used.
- **Setting**: glow off / low / high. Automatic fallback to "off" when
  shaders or canvases are unavailable.
- **Interface**: one menu component used everywhere, short fades between
  scenes, the grade revealed with a brief animation, consistent spacing and
  type sizes. Nothing blinks or moves without a reason.

The owner decided: neon rendering for ship, enemies and bullets, glow on
bullets, no CRT effect, no animated background. The vignette, the shockwave
and the interface details are the builder's proposals.

## What stays as it is

Free play (bullet patterns and enemy waves), the four layout profiles, remap
and rename, the per-profile best records and the comparison table, the three
languages, TATE rotation, the fixed 60 Hz step, last-input priority.

## Testing

The mock-LÖVE test harness was kept outside the repository so far. A copy
now sits in `tests/run.lua` (run from the project folder with `lua
tests/run.lua`; it passes against the current code). Stage 1 translates its
comments and labels to English and adapts it to the new boot screen. It will
check: determinism of every drill;
the two tuning anchors (autopilot at S, idle below C); score, grade, belt and
badge rules; daily-session picks; `progress.lua` round trip and tolerance of
a corrupt file; completeness of the three languages. Rendering, shaders and
the no-shader fallback are checked in real LÖVE with scripted screenshots.

## Delivery order

Each stage leaves the application working.

1. Scenes and home screen; tests moved into the repository.
2. Neon rendering and shaders.
3. Drill engine, tutorial and demonstration flow, the three pad-control
   drills.
4. The ten other drills.
5. Recording, grades, belts, badges and the Progress screen.
6. Daily session.
7. Polish: transitions, translations, README.

## Left to the builder

- Exact numbers of each drill (speeds, densities, gate sizes, durations) and
  of each score formula, within the two tuning anchors.
- Module and file layout, the scene manager's shape, the drill description
  format.
- Shader parameters (blur radius, intensity, canvas sizes) and the visual
  design of belts and badges.
- Wording of tutorials and advice in the three languages.
