# Pad Dojo

Pad Dojo (パッド道場) is a training bench for leverless (all-button) controllers:
a minimal vertical shoot 'em up for trying out several button layouts, playing a
short timed session, and comparing the layouts with each other.

It is written for LÖVE 11.5 in pure Lua, with no images and no sound: everything
is drawn with simple shapes. The interface is available in English, French and
Japanese; the only bundled asset is the Japanese font.

## Running it

You need LÖVE 11.5 (<https://love2d.org>). Start the program with the `love`
command followed by the project folder.

### Windows

1. Install LÖVE 11.5 with the installer from the website.
2. In a terminal:

   ```
   "C:\Program Files\LOVE\love.exe" C:\path\to\shmup-training
   ```

   You can also drag the project folder onto `love.exe`.

### Ubuntu

```
sudo apt install love
love /path/to/shmup-training
```

Check the version with `love --version`. If the distribution package is older
than 11.5, use the AppImage from the website:

```
chmod +x love-11.5-x86_64.AppImage
./love-11.5-x86_64.AppImage /path/to/shmup-training
```

### macOS

Copy `love.app` to `/Applications`, then:

```
/Applications/love.app/Contents/MacOS/love /path/to/shmup-training
```

## Quick start

1. The program starts in free practice: no enemies, no timer. Move around and
   check that every button lights up its action in the panel.
2. Press **F5** to bind the buttons of the active profile, **F1** to **F4** to
   switch profile.
3. Press **Enter** (or the Restart action) to start a timed session. Enemies
   only appear during a session.
4. Press **Tab** to compare the best results of the four profiles.

## Controller

Any controller seen by the system works. An XInput controller (for example a
Haute42 running GP2040-CE) is recognised as a gamepad; otherwise the program
reads buttons, hat and axes directly. Hot-plugging is supported.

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

| Key | Effect |
|---|---|
| F1 to F4 | select the layout profile |
| F5 | bind the buttons of the active profile |
| F6 | rename the active profile |
| F7 | change difficulty (Easy, Normal, Hard) |
| F8 | session duration: 60 or 120 seconds |
| F9 | new random seed |
| F10 | screen rotation (TATE): none, 90° clockwise, 90° counter-clockwise |
| F11 | fullscreen |
| F12 | language: English, French, Japanese |
| Backspace | training mode: bullet patterns or enemy waves |
| Tab | comparison table of the four profiles |
| Enter | start or restart the session, confirm in menus |
| Esc | pause menu, or close the current screen |

All these settings are also in the pause menu, which can be driven from the
controller (handy on a laptop where the F keys need the Fn key).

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

## Languages (F12)

The program starts in English on first use. F12, or the "Language" row of the
pause menu, cycles through English, French and Japanese. The choice is kept in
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

## Sessions and measures

On launch, the program is in free practice: no enemies, no timer. **Restart**
or **Enter** starts a timed session; **Restart** starts it again at any time.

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

## Enemy waves mode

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

## Save file

Profiles, settings and records are saved automatically to `save.lua`, in LÖVE's
save directory:

- Windows: `%APPDATA%\LOVE\shmup-training`
- Ubuntu: `~/.local/share/love/shmup-training`
- macOS: `~/Library/Application Support/LOVE/shmup-training`

Deleting this file resets everything. A `sauvegarde.lua` file written by an
earlier version is still read when `save.lua` does not exist yet; delete both
to reset.

## Project structure

| File | Role |
|---|---|
| `conf.lua` | window, vsync, save directory |
| `main.lua` | LÖVE callbacks, 60 Hz fixed-step loop, state machine |
| `src/input.lua` | raw inputs, bindings, action state |
| `src/remap.lua` | remap mode |
| `src/profiles.lua` | profiles, settings, records, save file |
| `src/game.lua` | game logic and measures |
| `src/patterns.lua` | bullet patterns and schedule of the patterns mode |
| `src/waves.lua` | formations of the enemy waves mode |
| `src/menu.lua` | pause menu |
| `src/render.lua` | scaling, rotation, playfield, overlays |
| `src/panel.lua` | information panel |
| `src/gfx.lua` | palette, fonts and text |
| `src/i18n.lua` | interface strings in the three languages |
| `assets/fonts/` | Noto Sans JP Japanese font and its licence |
