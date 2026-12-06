# Build Playground Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An AI agent plays the build system through the real player in the real city (rendered, in the
background) and gets back screenshots, a timeline, and auto-flagged anomalies, then writes up findings against TotK.

**Architecture:** `tools/play/play.sh` runs Godot from a symlinked copy of the project that carries its own
`override.cfg` (app-id `FCTPlayground`, no vsync, 1280×720). `PlayLib` (a `SceneTree`, like `TestLib`) boots the
city, a player and the HUD, and gives play scripts awaitable verbs that go through `Interaction.handle_action`.
`PlayWatchdog` flags anomalies each physics frame. Each run writes `report.md` with PNGs.

**Tech Stack:** Godot 4.7.2 (Forward+, Jolt), GDScript, bash, the `tk_build` GDExtension, niri.

**Spec:** `docs/superpowers/specs/2026-12-06-build-playground-design.md`

## Global Constraints

- Nothing in `game/` or `addons/` may reference the harness; all harness code lives in `tools/play/` (+ one test).
- Never capture or read the real mouse or keyboard. The player is `is_local = false` and driven by `intent`, actions go through `Interaction.handle_action(action, pressed)`, and the look goes through `Player.look_at_point`.
- override.cfg values: `application/config/name="FCTPlayground"`, `display/window/vsync/vsync_mode=0`, `application/run/max_fps=120`, `display/window/stretch/mode="viewport"`, `display/window/size/viewport_width=1280`, `viewport_height=720`.
- Godot flags: `--fixed-fps 60`. Default city seed 7 (`TestLib.city()`'s recipe).
- Output: `tools/play/out/<script>/<YYYYmmdd-HHMMSS>/` holding `report.md`, `NNN-<label>.png`, `godot.log`. `tools/play/out/` is gitignored.
- Watchdog thresholds (constants at the top of the file): speed 60 m/s, spin 40 rad/s, kill y -50, weld drift 0.05 m, jitter 6 reversals in 0.5 s, idle device 3 s.
- Commits only when the user asks (their global rule): no commit steps here.

## Review Focus

1. A play script with a parse or runtime error must still end the run and land in `report.md` (not hang the window). Task 1 adds a 600 s alarm in `play.sh` (as `tests/run.sh`) and scans the log.
2. Two runs started at once must not share a scratch folder. `play.sh` uses `mktemp -d`. Task 1 checks it.
3. A verb aimed at a freed or welded-away part (after a bomb, a shake) must log and return false, not error. Task 2's self-check frees a part and then calls `grab` on it.
4. The run must not start the night: no `RunClock`, no `Swarm` in the playground. Task 1 checks that no `swarm` group node exists.
5. Screenshots must be 1280×720 whatever size niri tiles the window. Task 1 checks the PNG size.

---

### Task 1: Runner, boot, shot, report

**Files:**
- Create: `tools/play/play.sh`, `tools/play/play_lib.gd`, `tools/play/scripts/smoke.gd`
- Modify: `.gitignore` (add `tools/play/out/`)

**Interfaces:**
- Produces: `play.sh <script-name-or-path> [-- args]` prints the `report.md` path and exits 0 when the run finished (even if anomalies were found), 1 on a timeout or a script error.
- Produces: `class_name PlayLib extends SceneTree` with `_play()` (to override), `city: CityWorld`, `player: Player`, `hand: GameHand`, `bonds: BondServer`, `out_dir: String`, `shot(label: String) -> String` (the PNG path), `note(text: String)`, `expect(ok: bool, what: String) -> bool`, `wait(s: float)`, `step(n: int)`, `until(s: float, c: Callable) -> bool`, `log_line(kind: String, text: String)`, `finish()`.

- [ ] **Step 1: Write `smoke.gd`**: `extends PlayLib`; `_play()` notes "smoke", calls `shot("start")`, then `expect(get_nodes_in_group(&"swarm").is_empty(), "no night")`, and `expect(Image.load_from_file(path).get_size() == Vector2i(1280, 720), "1280x720")` on the shot's path.
- [ ] **Step 2: Run** `tools/play/play.sh smoke`. Expected: fails (no runner yet).
- [ ] **Step 3: Write `play.sh`**: `S=$(mktemp -d)`; symlink every top-level entry of the repo and `.godot` into `$S`; write override.cfg (values above); rebuild the class cache like `tests/run.sh`; set `OUT=tools/play/out/<name>/<stamp>`; run `perl -e 'alarm 600; exec @ARGV' godot --path "$S" --fixed-fps 60 --script res://tools/play/scripts/<name>.gd -- --out=$OUT --seed=N`, teeing to `$OUT/godot.log`; append the log's `SCRIPT ERROR|^ERROR:` lines to `report.md` under "## Engine errors"; `rm -rf "$S"`; print the report path.
- [ ] **Step 4: Write `PlayLib`**: `_initialize` builds the city as `TestLib.city()` does (seed from `--seed`, default 7), adds `player.tscn` with `is_local = false`, `city` set, at `city.foundation_aabb()` top centre + 1 m; then `player.camera.current = true`, `player._add_vignette()`, `player.active = true`, adds `hud.tscn` with `hud.player = player`, binds `hand = player.hand`, `bonds = city.bonds`, awaits `_play()` then `finish()`. `shot()` awaits `RenderingServer.frame_post_draw`, saves `root.get_texture().get_image()` as `%03d-<label>.png`, and logs it with `state_text()` (Task 2; a stub returning "" for now). `finish()` writes `report.md` (title, seed, timeline lines in order, images as `![label](file.png)`, an "## Expectations" tally) and quits. Wrap `_play()` so that a failed `await` still reaches `finish()`.
- [ ] **Step 5: Run** `tools/play/play.sh smoke`. Expected: it prints a report path, the report shows 2/2 expectations ok and one PNG of the city with the HUD, and `niri msg focused-window` during the run does not show `FCTPlayground`.
- [ ] **Step 6: Run two at once** (`play.sh smoke & play.sh smoke; wait`). Expected: two report folders, both complete.

### Task 2: Verbs and state

**Files:**
- Modify: `tools/play/play_lib.gd`
- Create: `tools/play/scripts/selfcheck.gd`

**Interfaces:**
- Consumes: Task 1's `PlayLib`.
- Produces (all on `PlayLib`; each logs one timeline line with its result; a verb with no real input path for what it does logs `GAP:` and returns false):
  - `spawn(name: StringName, at: Vector3, yaw_deg := 0.0) -> RigidBody3D`: a `DeviceTable` device, `&"bucket"`, or `&"slab"` / `&"plank"` / `&"block"` (timber boxes 2×0.25×2 / 3×0.25×0.5 / 1×1×1, torn by `city.bridge.tear_box` from a box built at `at` with `Mat.TIMBER`). Added to group `kept` under `city.parts`.
  - `look_at(p: Vector3)`, `look_at_part(part: RigidBody3D)` (the part's assembly-space position via `bonds.get_part_transform`).
  - `walk_to(p: Vector3, timeout := 8.0) -> bool`: sets `player.intent.move` toward `p` in the player's frame until within 1.2 m.
  - `press(action: StringName) -> bool` (the result of `handle_action(action, true)`, then `handle_action(action, false)`), `hold(action, s)`, `down(action)`, `up(action)`.
  - `grab(part) -> bool`, `rotate(dir: StringName, steps := 1)` (dir is one of `&"left"`, `&"right"`, `&"forward"`, `&"back"`, done as rotate_hold down + `move_*` presses + up), `pull(steps: int)` (± `scroll_up/down`), `glue() -> bool` (`interact` while holding), `unglue() -> bool` (`detach`), `drop()` (`primary`), `throw()` (`secondary`), `switch(part) -> bool` (look_at_part + `interact` with empty hands).
  - `state() -> Dictionary` and `state_text() -> String`: per build (`bonds.get_parts` groups, lone parts too): part names, `meta device`, each device's `active`, `wear`/`durability`, the body's position, velocity, spin and anchored flag; hand: held part, `immovable`, `get_bond_candidate()` (part, other, anchor), `last_why`; prompts: `player.interaction.prompts()` labels.
- [ ] **Step 1: Write `selfcheck.gd`**: spawn a slab at foundation centre + (0, 1, 3) and a fan at + (2, 1, 3); `expect(await grab(fan), "grabs the fan")`; record the basis, `rotate(&"left")`, `expect(angle_between == 45°±1°, "rotates 45")`; `look_at_part(slab)`, `pull(-2)`, `wait(0.5)`, `expect(not hand.get_bond_candidate().is_empty(), "glue preview")`, `expect(await glue(), "glues")`, `expect(bonds.get_parts(fan).size() == 2, "welded")`; `drop()`; `expect(await switch(fan), "switches on")` and `expect(DeviceTable.device(fan).active, "fan active")`; `shot("glued")`; spawn a block, `queue_free()` it, `expect(not await grab(block), "grab of a freed part is refused, not an error")`.
- [ ] **Step 2: Run** `tools/play/play.sh selfcheck`. Expected: fails (no verbs).
- [ ] **Step 3: Implement the verbs and `state()`.**
- [ ] **Step 4: Run** `tools/play/play.sh selfcheck`. Expected: every expectation ok, no engine errors, and the `glued` PNG shows a fan on a slab. If an expectation fails because the game misbehaves (not the harness), keep it failing, record it as the first finding (Task 5), and move on.

### Task 3: Watchdog

**Files:**
- Create: `tools/play/watchdog.gd`, `tests/test_play_watchdog.gd`
- Modify: `tools/play/play_lib.gd` (add it in `_initialize`; its `flagged` signal → `log_line("ANOMALY", …)` + `shot("anomaly-<kind>")`, with at most 1 shot per kind per second)

**Interfaces:**
- Produces: `class_name PlayWatchdog extends Node`, `bonds: BondServer`, `hand: UltraHand`, `signal flagged(kind: StringName, body: Node, detail: String)`, `flags: Array[Dictionary]`. Kinds: `&"nan"`, `&"speed"`, `&"spin"`, `&"fell"`, `&"drift"`, `&"jitter"`, `&"dropped"` (the hand's `refused` or the hold ending without a verb asking it to: PlayLib sets `watchdog.expect_release = true` around drop/throw/glue-anchor), `&"glue_mismatch"` (on `hand.bonded`: `other` is not the preview's `other` from the previous frame), `&"idle_device"`. Once per (body, kind).

- [ ] **Step 1: Write `tests/test_play_watchdog.gd`** (`extends TestLib`, using `box()` and a `BondServer`): a box at 100 m/s → `speed` flagged once; a box at y -60 → `fell`; two bonded boxes, with one part node moved 0.2 m by hand → `drift`; a box whose `linear_velocity.x` flips sign every frame for 0.5 s → `jitter`; a calm box → no flags. Also `check(w.flags.size() == 4, ...)`.
- [ ] **Step 2: Run** `tests/run.sh play_watchdog`. Expected: FAIL (class missing).
- [ ] **Step 3: Implement `PlayWatchdog`**: scan `bonds` bodies plus every `RigidBody3D` in group `kept` each physics frame. Drift compares a welded part node's `global_transform.origin` with `bonds.get_part_transform(part).origin`. Idle device: active for 3 s while its body moved < 0.2 m.
- [ ] **Step 4: Run** `tests/run.sh play_watchdog`, then `tools/play/play.sh selfcheck`. Expected: `0 failed`, and the selfcheck report has an "Anomalies" section (it may be empty).

### Task 4: Starter scripts

**Files:**
- Create: `tools/play/scripts/{fan_raft,car,snap_planks,hover_flyer,spring_launcher,bomb_cannon,shake_apart}.gd`, `tools/play/README.md`

**Interfaces:**
- Consumes: Task 2's verbs only (setup through `spawn`, every build step by hand).

- [ ] **Step 1: Write each script** as a TotK player would build it. Each one `note()`s what TotK would do at every step, `shot()`s before and after every glue and after switching on, and `expect()`s the outcome a TotK player expects:
  - `fan_raft`: a slab on the water off the foundation edge, a fan glued to its rear edge facing back, switched on; the raft moves > 5 m in 6 s and stays upright.
  - `car`: a slab, 4 wheels glued to its sides, a steering stick on top, the player standing on it, `intent.move = (0, -1)`; it drives > 5 m.
  - `snap_planks`: a plank glued to another at each of 0, 20, 45 and 90° yaw; the welded relative angle is a multiple of 45°.
  - `hover_flyer`: 2 hover plates + a fan + a stick; it holds height for 5 s after switching on.
  - `spring_launcher`: a spring on the foundation with a block dropped on it; the block rises > 3 m.
  - `bomb_cannon`: a cannon glued to a slab and switched on, and a time bomb thrown at a block pile; things move and no NaN.
  - `shake_apart`: 5 blocks glued in a row, the middle one grabbed and shaken (`unglue`); 2 builds remain plus the held block.
- [ ] **Step 2: Run each** with `tools/play/play.sh <name>`. Expected: every run finishes with a report. Failing expectations are findings, not harness bugs, unless the harness caused them (then fix the harness).
- [ ] **Step 3: Write `tools/play/README.md`**: how to run, the list of verbs with one line each, where the output goes, and "copy a starter script to vary it".

### Task 5: TotK reference

**Files:**
- Create: `docs/totk-ultrahand-reference.md`

- [ ] **Step 1: Web research**: the Ultrahand (grab, the hold distance, rotation (snap steps and free), the glue preview look, snap and alignment rules, the shake to unglue, the max parts, attaching to vehicles), Zonai devices (activation by hit or contact, battery and energy drain, each device's behaviour), and the visual feedback (the green goo, highlights, the prompts). One line each, with a source URL.
- [ ] **Step 2: REA where a rule or number matters** and the web is vague: the game's params under `data/` / `exefs/` in `/home/jeremy/Programs/games/The Legend of Zelda Tears of the kingdom` (start from names the README already cites, e.g. `UltraHandAdjustNormalAngle`). Record each with its evidence (address or file + key).

### Task 6: Play and write findings

**Files:**
- Create: `docs/playtests/build-playground-findings.md`, plus any new `tools/play/scripts/*.gd`

- [ ] **Step 1: Run all starters**, read every report and look at every PNG.
- [ ] **Step 2: Vary**: new scripts that push on what looked off (bigger builds, odd angles, gluing while moving, devices on welded hubs, things in water, a build ridden while it is glued to).
- [ ] **Step 3: Write each finding**: the script, the PNG path, the kind (bug / unintuitive / visual / TotK gap), the severity (high / med / low), what happened, what TotK does (a reference line from Task 5), and the suspected cause with `file:line` when found. Sort by severity.
- [ ] **Step 4: Verify** that every finding links an existing PNG or report (`grep -o 'tools/play/out/[^)]*' … | xargs ls`).
