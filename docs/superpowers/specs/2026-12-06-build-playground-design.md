# Build playground: an AI-playable harness for the item/build system

## Intent

The item system (UltraHand + BondServer + the 14 devices) has many bugs, reads poorly on screen, and does not yet feel
like TotK's Ultrahand. Finding bugs one report at a time is too slow. We want a playground where an AI agent plays the
build system **the way the player does** (aim, grab, rotate, glue, switch on, ride), builds TotK-style contraptions,
and records what is broken, unintuitive, or visually unclear, with screenshots and a state log as evidence.

## Goals

- An agent writes a short play script, runs one command, and gets back screenshots, a timeline log, and auto-flagged
  anomalies. It can repeat this loop dozens of times in a session.
- Every hand action goes through the real input path (`Interaction.handle_action`, `GameHand`, `UltraHandFx`, HUD
  prompts), so feel and feedback problems show up, not just physics.
- Real rendering (Forward+, the game's look) so visual problems are visible in the screenshots.
- A TotK reference for the agent to judge "feel" against: web research plus targeted REA on the game in
  `/home/jeremy/Programs/games/The Legend of Zelda Tears of the kingdom`.
- A findings document the agent fills in as it plays.

## Non-goals

- Fixing the bugs. The harness produces findings; fixes are picked from them afterwards.
- Pass/fail regression tests. `tests/` already does that. A finding that deserves a test becomes one later.
- Video capture, multiplayer, or a human-facing tool UI.

## Anti-goals (failure even if it "works")

- Driving the BondServer API directly and skipping the hand, aim, and prompts (that was approach B, which was turned down).
- Harness code leaking into the game: like `CreativeMode`, nothing in `game/` or `addons/` may know it exists.
- Grabbing the user's mouse or keyboard while it runs.

## Approaches

- **A. Through the real player (chosen).** A real `Player` with its `GameHand`, `Interaction`, and HUD in the real
  city. The agent aims with `look_at_point` and presses actions as input events. It is slower and less exact, and it
  catches feel and visual problems.
- B. Direct API in a flat arena: fast and exact, but it skips aiming, snapping, and feedback, where most of the
  TotK gap is. Rejected.
- A hybrid is folded into A: a `spawn()` shortcut places items for setup only, and building is always done by hand.

## Design

### Pieces

1. **`tools/play/play.sh <script.gd> [--seed N]`** runs Godot **with rendering** (a 1280×720 window that is never
   focused or mouse-captured), `--fixed-fps 60` so physics steps are the same each run, and writes output to
   `tools/play/out/<script>/<timestamp>/` (gitignored). It prints the run summary and a path to `report.md`. It also
   tees Godot's stdout and stderr into `godot.log` and counts `SCRIPT ERROR` / `ERROR:` lines as anomalies.

2. **`tools/play/play_lib.gd`** (`class_name PlayLib extends SceneTree`, modelled on `TestLib`) loads the real city
   (`TestLib.city()`'s recipe, seed 7 by default), a **local** `Player` on the foundation, and the HUD as `main.gd`
   adds it. Scripts override `_play()` and use awaitable verbs:

   | verb | what it does, through which real path |
   |---|---|
   | `spawn(name, at, rot)` | setup only: a device from `DeviceTable` or a bucket or a torn voxel slab (`bridge.tear_box`), like creative mode |
   | `look_at(p)` / `look(yaw, pitch)` | `player.look_at_point` / the player's own camera rotation |
   | `walk_to(p)` | injects `move_*` actions until it arrives or times out |
   | `press(action)`, `hold(action, s)`, `down/up(action)` | `Interaction.handle_action(action, pressed)`, which is what `_unhandled_input` dispatches to (that function needs a captured mouse, which a background window must not take); the player is `is_local = false` and moves by `intent` |
   | `grab(target)` | `look_at(target)` then `press(&"primary")`, and reports whether the hand holds it |
   | `rotate(axis, steps)`, `pull(d)` | the hand's rotate and scroll actions (`rotate_hold` + move keys, `scroll_up/down`) |
   | `glue()` / `unglue()` / `switch(part)` / `drop()` / `throw()` | `interact` while holding / `detach` / `interact` with empty hands, aimed at a device / `primary` / `secondary` |
   | `wait(s)`, `until(s, cond)` | physics frames, as `TestLib` |
   | `shot(label)` | PNG of the viewport plus a `state()` dump appended to the timeline |
   | `note(text)` | a free-text line in the timeline (what the agent expected) |
   | `state()` | per build: parts, part names and devices (on/off, wear), position, velocity, spin, anchored, held; the hand's held part, glue candidate, `last_why`; the HUD prompts on screen |

   Each verb logs one timeline line with its result. Where the real path has no action for a verb, the verb says so
   in the log rather than calling around it. That gap is itself a finding.

3. **`tools/play/watchdog.gd`**, a node the lib adds, checks every physics frame and flags (once per body per kind,
   with an automatic `shot`):
   - a NaN or inf transform; speed > 60 m/s or spin > 40 rad/s; a body below y = -50;
   - a welded part's node not following its assembly (drift > 5 cm from `bonds.get_part_transform`);
   - a held build jittering (its velocity reversing direction more than 6 times in 0.5 s) or the hand dropping it
     (`cancel_time`, `let_go` reasons via `refused`);
   - a glue that welded to a different body than the preview showed a frame earlier, or a glue the preview offered
     that `bond()` refused;
   - a device on for 3 s whose build has not moved.
     Thresholds are constants at the top of the file, as the knobs to tune.

4. **`report.md` per run**: the script name, the timeline with inline screenshot links, the anomalies, and the log
   errors. This is what the agent reads after each run.

5. **Starter scripts, `tools/play/scripts/`**, the TotK classics, one per file:
   `fan_raft` (slab + fan on the water, switched on), `car` (slab, 4 wheels, a stick, then drive it),
   `snap_planks` (two slabs glued at 45° offsets: snapping and alignment), `hover_flyer` (hover plates + fan + stick),
   `spring_launcher`, `bomb_cannon` (cannon and time bomb on a frame), `shake_apart` (glue 5 parts, then shake one off).
   The agent copies and varies these.

6. **`docs/totk-ultrahand-reference.md`**: how TotK's Ultrahand and Zonai devices behave and present themselves
   (glue preview, snap rules, rotation, distance, the shake to unglue, device activation and battery, attaching
   things to vehicles, visual feedback), from web sources, each line cited. Where a finding turns on an exact rule
   or number, REA on the game files settles it (the README already cites parameter names such as
   `UltraHandAdjustNormalAngle`). Each REA result is recorded with its evidence.

7. **`docs/playtests/build-playground-findings.md`**: the agent's output. One entry per finding: the script, the
   screenshot path, the kind (bug / unintuitive / visual / TotK gap), severity, what TotK does instead (with a
   reference link), and a suspected cause with `file:line` where known.

### Constraints

- Godot 4.7.2, Jolt, the `tk_build` GDExtension must be built (`native/build.sh`).
- The new `class_name`s need the global class cache rebuilt (`play.sh` does what `tests/run.sh` does).
- The window must not steal input: actions are injected as events, and the mouse is never captured (the look goes through
  `look_at_point`, not mouse motion). The verbs never read real mouse or keyboard state.
- `tools/play/out/` is gitignored.
- **Runs in the background (decided).** Godot takes its Wayland app-id from `application/config/name`. `play.sh` runs
  Godot from a scratch folder that symlinks every top-level entry of the project (`.godot` included) and adds its own
  `override.cfg`: `config/name="FCTPlayground"`, `vsync_mode=0`, `max_fps=120`, stretch `viewport` at 1280×720. The
  game's own name and settings are untouched. `~/.config/niri/window-rules.kdl` has
  `match app-id="FCTPlayground"` + `open-focused false` (as RoguelikeStar). Measured: with vsync on, niri throttles the
  unfocused window to about 14 fps; with vsync off it renders freely and viewport screenshots work. With `--fixed-fps 60`
  the game runs at up to 2× real time.

## Left to the builder

- The exact action names for rotate, throw, and the device switch (read them from `interaction.gd` and the input map).
- How to load the city and HUD without `main.gd`'s run clock (the night must not start during play).
- The format of the `state()` dump, as long as the agent can read it.

## Calls I made (check these)

- Scripts are GDScript, not JSON: a scenario needs loops and conditions, and `TestLib` already works this way.
- It uses the real city at seed 7 rather than a custom arena: real water, real foundation, the real look.
- It takes no video: screenshots at chosen moments plus automatic shots on anomalies are what an agent can read.
