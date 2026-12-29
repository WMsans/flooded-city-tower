# Climbing System Rework Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rework first-person climbing into a smooth, physical *BotW* + *PEAK* movement addon with sticky cling, multi-probe voxel surface solving, directional lunges + clutch saves, physics-integrated mantling, continuous surface slickness, camera feel, and a contextual crosshair grip arc.

**Architecture:** Extract all climbing, mantling, grip/clutch, surface-slip, and camera-feel logic into a dedicated `ClimbController` child node (`game/player/climb.gd`) attached to `Player`, mirroring `Exposure` and `ChemBody`. Replace binary slick rejection in `Surface` (`game/world/surface.gd`) with continuous `slip_factor()`, update `Player` (`game/player/player.gd`) and `Exposure` (`game/player/exposure.gd`) to preserve camera/flood/weather invariants, and render a contextual radial grip arc directly in `Crosshair` (`game/ui/crosshair.gd`) fed by `HUD` (`game/ui/hud.gd`).

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Jolt Physics, `dk_voxel`, `UiTheme`/`UiSpring`/`UiTransitions`.

**Spec:** [docs/superpowers/specs/2026-12-28-climbing-rework-design.md](../specs/2026-12-28-climbing-rework-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify every task via Godot headless script/scene parse & class-cache check (`godot --headless --path . --editor --quit`) with zero `SCRIPT ERROR` or `ERROR:` lines, plus targeted code/contract checks.
- **Zero new input actions or autoloads:** Do not modify `[input]` or `[autoload]` in `project.godot`; reuse `move_*`, `jump`, `sprint`, `dive`, `siphon`, `spray`.
- **Synthetic `intent` support:** Never call `Input.is_action_just_pressed()` inside `ClimbController`; derive edge-triggered presses (`jump`, `sprint`, `dive`) by comparing current `intent` booleans against previous-frame booleans inside the physics step.
- **Preserve external contracts:** Keep `Player.state` enum (`WALK, SWIM, CLIMB, DEAD`), `Player.intent`, `Player.floor_contact()`, `Player.release_climb()` (called by `Blast`, `Geyser`, `StormDebris`), and `$Camera`'s node path, base eye height (`1.65 m`), and base FOV (`80.0`).
- **Strict PEAK HUD minimalism:** Zero new bars or labels in `BarStack`; contextual grip renders solely as a radial arc around `Crosshair` that stays invisible when full and off walls, respecting `UiTransitions.is_enabled(self)`.
- **Respect unrelated working tree files:** Stage only the files listed in each task when committing.

## Review Focus

1. **Latch press accidentally triggering Kick-Off:** Holding `Space` across the latch frame must consume that press (`_jump_armed = false` until `intent.jump == false`) so a player never kicks off the wall they just grabbed (owned by Task 2).
2. **Jump-and-spray (Minecraft pillaring) hijack:** Jumping beside a wall while looking steeply downward (`look_pitch <= -0.85 rad`) or actively holding `siphon` or `spray` must never latch or mantle (owned by Tasks 2 & 3).
3. **Vanishing wall / moving raft safety:** If the held `RigidBody3D` raft is freed or voxels are carved away under the climber's hands so probes return empty with no valid wrap/mantle lip, `ClimbController` must transition cleanly to `WALK` with zero null errors or teleports (owned by Task 2).
4. **Non-destructive camera offset composition:** Hand-over-hand bob, reach roll, lunge FOV, and mantle dip must compose on top of `_look_pitch`, `EYE_HEIGHT = 1.65`, and `BASE_FOV = 80.0`, never drifting across frames, never perturbing `_swim()` equilibrium, and snapping cleanly to zero on `die()` (owned by Tasks 2 & 3).
5. **Waterline climb-out vs. submersion & night water:** Latching onto a wall from `SWIM` (chest depth `~0.30 m > SWIM_DEPTH`) must not immediately bounce back to `SWIM`; detach only when head/neck goes underwater or when moving/sliding downward (`vel.y < -0.2`) into swim-depth water, while Harmful Night Water still deals `14 HP/s` whenever chest-immersed (owned by Tasks 2 & 3).

---

### Task 1: Continuous Surface Slip Factor

**Files:**
- Modify: `game/world/surface.gd:63-65`

**Interfaces:**
- Consumes: `Mat` (`Mat.GLASS`, `Mat.ICE`), `Surface.read()` / `Surface.read_hit()` dict keys (`material`, `wetness`, `frost`, `oil`).
- Produces:
  - `Surface.slip_factor(s: Dictionary) -> float` returning `[0.0, 1.0]`.
  - `Surface.is_slick(s: Dictionary) -> bool` delegating to `slip_factor(s) >= 0.35`.

- [ ] **Step 1: Add `Surface.slip_factor(s: Dictionary) -> float` and update `Surface.is_slick(s)` in `game/world/surface.gd`**

Implement exact spec mapping in `game/world/surface.gd`:
- If `int(s.get("material", -1))` is `Mat.GLASS` or `Mat.ICE`, return `1.0`.
- Otherwise compute the maximum of:
  - `wetness > 0.25`: `lerpf(0.45, 0.70, clampf((wetness - 0.25) / 0.75, 0.0, 1.0))`
  - `frost > 0.35`: `lerpf(0.45, 0.70, clampf((frost - 0.35) / 0.65, 0.0, 1.0))`
  - `oil > 0.25`: `lerpf(0.55, 0.75, clampf((oil - 0.25) / 0.75, 0.0, 1.0))`
- Return `0.0` for dry standard materials.
- Update `is_slick(s: Dictionary) -> bool` to return `slip_factor(s) >= 0.35`.

- [ ] **Step 2: Verify Godot parse cleanly**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK` (no `SCRIPT ERROR` or `ERROR:` lines from `surface.gd`).

- [ ] **Step 3: Commit**

```bash
git add game/world/surface.gd
git commit -m "feat(surface): add continuous slip_factor for climbing"
```

---

### Task 2: Dedicated `ClimbController` Component

**Files:**
- Create: `game/player/climb.gd`

**Interfaces:**
- Consumes:
  - `Player` (`global_position`, `global_basis`, `global_transform`, `velocity`, `state`, `peak_y`, `floor_max_angle`, `city`, `get_rid()`, `get_world_3d()`, `is_on_floor()`, `test_move()`, `move_and_slide()`, `move_and_collide()`).
  - `Surface.read_hit(city: CityWorld, hit: Dictionary, need_material := true) -> Dictionary`, `Surface.slip_factor(s: Dictionary) -> float`.
- Produces (`class_name ClimbController extends Node`):
  - Readable state: `grip: float` (`0.0..1.0`), `slip_factor: float` (`0.0..1.0`), `cam_pos_offset: Vector3`, `cam_roll: float`, `cam_fov_offset: float`.
  - Queries: `is_mantling() -> bool`, `is_climbing() -> bool`, `in_clutch() -> bool`, `is_slipping() -> bool`, `wall_contact() -> Dictionary`.
  - Lifecycle/actions:
    - `setup(p: Player) -> void`
    - `begin_frame(dt: float, intent: Dictionary) -> void`
    - `try_wall(intent: Dictionary, look_pitch: float, from_water: bool) -> bool`
    - `step_mantle(dt: float, intent: Dictionary) -> void`
    - `step_climb(dt: float, intent: Dictionary, wind_accel: Vector3, water_chest: float, water_head: float) -> void`
    - `step_camera_feel(dt: float) -> void`
    - `release(cooldown := RELATCH_CD) -> void`
    - `reset_on_death() -> void`

- [ ] **Step 1: Create `game/player/climb.gd` with constants, state, edge detection, and grip lifecycle**

Define `class_name ClimbController extends Node` with all spec constants:
- Movement & probing: `CLIMB_SPEED := 2.2`, `CLIMB_DOWN_SPEED := 2.6`, `CLIMB_ACCEL := 18.0`, `STANDOFF := 0.45`, `REACH := 0.85`, `CHEST := 1.0`, `UPPER := 1.55`, `LOWER := 0.45`, `WHISKER_X := 0.32`, `NORMAL_SMOOTH := 16.0`, `OVERHANG_MIN_Y := -0.35`.
- Mantle: `MANTLE_MAX := 1.6`, `MANTLE_MIN := 0.3`, `LEDGE_LOOKS: Array[float] = [0.55, 0.95, 1.35]`, `MANTLE_CARRY_SPEED := 2.5`.
- Lunge, kick-off, drop, catch: `LUNGE_DURATION := 0.24`, `LUNGE_COOLDOWN := 0.35`, `LUNGE_SPEED := 12.5`, `LUNGE_COST := 0.25`, `GLASS_LUNGE_UP_SCALE := 0.35`, `GLASS_LUNGE_SIDE_SCALE := 0.85`, `KICK_OUT := 6.5`, `KICK_UP := 8.0`, `KICK_COST := 0.15`, `DROP_NUDGE := 0.6`, `RELATCH_CD := 0.25`, `EXHAUST_RELATCH_CD := 0.35`, `FAIL_CATCH_CD := 0.20`, `MIN_LATCH_GRIP := 0.05`, `MAX_LATCH_DOWN_PITCH := -0.85`, `CATCH_FREE_SPEED := 4.0`, `MAX_CATCH_SPEED := 13.5`, `MAX_CATCH_COST := 0.35`.
- Grip, slip, wind: `CLIMB_DRAIN := 0.11`, `GLASS_DRAIN := 0.38`, `REFILL_RATE := 0.65`, `CLUTCH_DURATION := 0.35`, `GLASS_SLIDE_SPEED := 2.8`, `SLIP_INTERVAL_MIN := 0.9`, `SLIP_INTERVAL_MAX := 1.2`, `SLIP_BURST_TIME := 0.22`, `SLIP_BURST_SPEED := 4.5`, `IDLE_SLIDE_SPEED := 0.5`, `CLUTCH_SLIP_SPEED := 1.2`, `WIND_DRAIN_SCALE := 35.0`, `WIND_STRIP_ACCEL := 18.0`, `SURF_INTERVAL := 0.1`.

Implement `setup(p)`, `begin_frame(dt, intent)`, `release(cooldown)`, `reset_on_death()`, and query helpers (`is_mantling`, `is_climbing`, `in_clutch`, `is_slipping`, `wall_contact`):
- `begin_frame`: compute edge-triggered `_jump_just`, `_lunge_just`, `_drop_just` from `intent` vs `_prev_jump`/`_prev_sprint`/`_prev_dive`; update `_jump_armed` (becomes `true` whenever `not jump_now`, and resets to `false` on latch); tick `_relatch_cd`, `_lunge_cd`, `_surf_cd`; when `player.state == Player.SWIM` or (`player.state == Player.WALK` and `player.is_on_floor()` and not mantling), refill `grip = minf(grip + REFILL_RATE * dt, 1.0)` and reset `_clutch_used = false` once refilling starts. Never refill while airborne.

- [ ] **Step 2: Implement multi-probe wall solver, outer/inner corner wrapping, and `try_wall()`**

In `game/player/climb.gd`:
- `_probe_wall(into: Vector3, right: Vector3, reach: float) -> Dictionary`: casts 5 rays (center at `CHEST` weight `2.0`, upper at `UPPER` weight `1.0`, lower at `LOWER` weight `1.0`, left/right at `CHEST ± right * WHISKER_X` weight `1.0`). Filters hits to climbable normals (`normal.y < cos(player.floor_max_angle)` and `normal.y >= OVERHANG_MIN_Y`). Returns `{valid, normal, point, collider, hit, upper_hit, center_hit, left_hit, right_hit}`.
- Outer corner wrap helper `_try_corner_wrap(into: Vector3, right: Vector3, move_x: float) -> Dictionary`: when `absf(move_x) > 0.2` and the leading whisker misses while center/trailing still hits, casts a wrap ray starting at `chest + lead_dir * (WHISKER_X + 0.13) + into * 0.55` toward `-lead_dir` (length `0.75`) to detect an adjacent climbable face.
- `try_wall(intent, look_pitch, from_water) -> bool`:
  - Reject if `_relatch_cd > 0.0`, `player.city == null`, `bool(intent.get("siphon", false))`, `bool(intent.get("spray", false))`, `look_pitch <= MAX_LATCH_DOWN_PITCH`, or `grip <= MIN_LATCH_GRIP`.
  - Require pushing forward (`(intent.get("move", Vector2.ZERO) as Vector2).y < -0.35`) and (`_jump_just` or (`bool(intent.get("jump", false))` and (`from_water` or not `player.is_on_floor()`))).
  - Try `_try_mantle(MANTLE_MAX, fwd)` first (returns `true` if a smooth mantle begins).
  - Otherwise probe wall ahead along `_forward_flat()`; if valid wall found, enforce the **mid-air fall-catch gate**:
    - `var fall_speed := maxf(-player.velocity.y, 0.0)`
    - If `fall_speed > MAX_CATCH_SPEED`: trigger brief fail-catch camera shudder (`_fail_shudder = 0.18`), set `_relatch_cd = FAIL_CATCH_CD`, return `false`.
    - If `fall_speed > CATCH_FREE_SPEED`: deduct `lerpf(0.0, MAX_CATCH_COST, (fall_speed - CATCH_FREE_SPEED) / (MAX_CATCH_SPEED - CATCH_FREE_SPEED))` from `grip`; if `grip <= 0.0` enter clutch (`_start_clutch()`) unless `_clutch_used` (in which case fail catch with shudder + `FAIL_CATCH_CD`).
  - Enter `player.state = Player.CLIMB`, zero `player.velocity`, reset `player.peak_y`, set `_wall`/`_wall_point`/`_wall_normal`, `_jump_armed = false`, trigger latch camera dip (`_latch_dip = -0.055`), refresh surface slip immediately via `Surface.read_hit`, return `true`.

- [ ] **Step 3: Implement `step_climb()` (4-way tangent climb, lunges, clutch, kick-off, drop, slip, wind, submersion)**

In `game/player/climb.gd`:
- **Submersion detach:** If `water_head > 0.0`, detach to `Player.SWIM` (`release(0.15); player.state = Player.SWIM; return`).
- **Drop (`_drop_just`):** Release to `WALK` with `player.velocity = _wall_normal * DROP_NUDGE` and `RELATCH_CD`.
- **Kick-Off (`_jump_just` and `_jump_armed`):**
  - If `in_clutch()`: allow final escape kick-off with `grip = 0.0`, `_clutch_used = true`; otherwise require `grip > 0.0` and deduct `grip = maxf(grip - KICK_COST, 0.0)`.
  - Compute horizontal bias from `WASD` (or camera forward projected horizontal if looking away from wall `fwd.dot(_wall_normal) > 0.25`), release to `WALK`, set `player.velocity = (_wall_normal * KICK_OUT + Vector3.UP * KICK_UP + steer * 2.5)`, `RELATCH_CD`, reset `peak_y`.
- **Wall probe & normal smoothing:** Probe along `_wall_into()` with `wall_right = Vector3.UP.cross(_wall_normal).normalized()`. If moving laterally and leading whisker misses, try `_try_corner_wrap`. If no valid wall remains (carved away, raft freed, or past top lip): try `_try_mantle(CHEST + MANTLE_MAX, _wall_into())`, else `release(0.15)` cleanly to `WALK` (preserving moderate momentum if mid-lunge).
- **Walkable slope exit:** If averaged probe normal has `y >= cos(player.floor_max_angle)`, release cleanly to `WALK` with a small forward step-up (`_wall_into() * 2.0 + Vector3.UP * 1.5`).
- **Proactive lip mantle:** When pushing up (`move.y < -0.25`) or mid-lunge upward AND `not probe.upper_hit` while `probe.center_hit`, proactively call `_try_mantle(CHEST + MANTLE_MAX, _wall_into())`; if it starts, return.
- **Surface slip sampling (throttled `SURF_INTERVAL`):** Read `Surface.read_hit(player.city, probe.hit)` and update `slip_factor = Surface.slip_factor(s)`.
- **Lunge trigger (`_lunge_just` and `_lunge_cd <= 0.0`):**
  - Allowed when `grip > 0.0` (deduct `grip = maxf(grip - LUNGE_COST, 0.0)`, entering clutch if it hits `0.0`) OR when `in_clutch()` (consumes clutch: `_clutch_timer = 0.0`, `_clutch_used = true`, `_lunge_is_clutch = true`).
  - Lunge direction on wall tangent: `(move.x * wall_right + clampf(-move.y, 0.0, 1.0) * wall_up)`; if length `< 0.1`, default to `wall_up`. Normalize and start `_lunge_timer = LUNGE_DURATION`, `_lunge_cd = LUNGE_COOLDOWN`, reset slip pulse timer, trigger lunge camera FOV/lift kick.
- **Velocity, slip & overhang clamp:**
  - During active lunge (`_lunge_timer > 0.0`): ease-out speed `LUNGE_SPEED * ease_out`; if `slip_factor >= 0.9` (`GLASS`/`ICE`), dampen the `wall_up` component by `GLASS_LUNGE_UP_SCALE` (`0.35`) and `wall_right` by `GLASS_LUNGE_SIDE_SCALE` (`0.85`), AND keep continuous `GLASS_SLIDE_SPEED` downward slide active. When `_lunge_timer` finishes on a clutch lunge, if still in `CLIMB` (didn't mantle), call `release(EXHAUST_RELATCH_CD)`.
  - Normal 4-way movement: `up_input = -move.y`, vertical speed `CLIMB_SPEED` up or `CLIMB_DOWN_SPEED` down, lateral `CLIMB_SPEED`; smoothly accelerate tangent velocity at `CLIMB_ACCEL * dt`.
  - Overhang clamp: if `_wall_normal.y < OVERHANG_MIN_Y + 0.05` and upward velocity `> 0`, clamp upward tangent velocity to `0`.
  - Continuous slip:
    - `slip_factor >= 0.9`: continuous slide `-wall_up * GLASS_SLIDE_SPEED`, grip drain `GLASS_DRAIN * dt` (idle or moving).
    - `0.35 <= slip_factor < 0.9`: if moving, tick `_slip_timer` (`SLIP_INTERVAL_MIN..SLIP_INTERVAL_MAX` scaled inversely by `slip_factor`) to trigger `SLIP_BURST_TIME` downward slip bursts at `SLIP_BURST_SPEED`; if `slip_factor >= 0.65` and idle, apply `-wall_up * IDLE_SLIDE_SPEED`. Drain scales by `1.0 + 1.4 * slip_factor` while moving.
    - Dry (`slip_factor < 0.35`): `0.0 /s` idle drain, `CLIMB_DRAIN * dt` while moving (`tangent_vel.length() > 0.15`).
  - Cyclone wind: if `wind_accel.length() > 0.1`: if `wind_accel.length() >= WIND_STRIP_ACCEL`, call `release(EXHAUST_RELATCH_CD)` and add outward wind fling (`wind_accel * 0.35 + _wall_normal * 3.0`), return; otherwise drain extra grip `(wind_accel.length() / WIND_DRAIN_SCALE) * dt` and add mild tangent drift.
  - Clutch timer: if `grip <= 0.0` and not currently mid-lunge: if not `_clutch_used` and `_clutch_timer <= 0.0`, start `_clutch_timer = CLUTCH_DURATION`; tick `_clutch_timer -= dt`, apply `-wall_up * CLUTCH_SLIP_SPEED`; when `_clutch_timer <= 0.0`, set `_clutch_used = true` and `release(EXHAUST_RELATCH_CD)`.
  - Apply standoff spring (`(dist - STANDOFF) * 10.0 * into`), `_carry(probe.collider, probe.point)`, `player.move_and_slide()`, inner-corner normal blend from slide wall collisions, and accumulate `_step_dist` for hand-over-hand camera rhythm.
  - Floor exit on climb-down: if `move.y > 0.35` and `player.is_on_floor()`, `release(0.15)` cleanly to `WALK`.
  - Downward water exit: if `water_chest > Player.SWIM_DEPTH` and `player.velocity.y < -0.2`, `release(0.15); player.state = Player.SWIM`.

- [ ] **Step 4: Implement physics-integrated smooth mantle (`_try_mantle`, `step_mantle`) and `step_camera_feel()`**

In `game/player/climb.gd`:
- `_try_mantle(limit: float, fwd: Vector3) -> bool`: probes `LEDGE_LOOKS` downward for a walkable ledge (`hit.normal.y >= cos(player.floor_max_angle)` and height delta in `[MANTLE_MIN, limit]`). Verifies capsule clearance using `player.test_move` (up to `top.y + 0.08`, then horizontally onto `top.position`). Starts mantle state (`_mantle_active = true`, stores `_mantle_start`, `_mantle_apex`, `_mantle_end`, `_mantle_duration = clampf(0.24 + rise * 0.06, 0.26, 0.34)`, `_mantle_t = 0.0`, `_mantle_collider = top.collider`, `_mantle_point = top.position`), sets `player.state = Player.WALK`, zeroes `player.velocity`, resets `player.peak_y`.
- `step_mantle(dt, intent)`: advances `_mantle_t += dt / _mantle_duration`, evaluates smooth two-phase curve (first 60% smoothstep up to apex with gentle forward lean; last 40% smoothstep over to end), adds `_carry(_mantle_collider, _mantle_point) * dt` so mantling onto a bobbing raft tracks it, moves via `player.move_and_collide(delta)`. If blocked severely (`collision` stops > 70% of step), aborts cleanly to `WALK`. On `_mantle_t >= 1.0`, clears `_mantle_active`, resets `player.peak_y`, and applies forward carry (`_forward_flat() * MANTLE_CARRY_SPEED` if `move.y < -0.25`).
- `step_camera_feel(dt)`: smoothly drives `cam_pos_offset`, `cam_roll`, `cam_fov_offset`:
  - Hand-over-hand climb rhythm from `_step_dist / 0.55`: vertical bob `±0.032 m`, lateral sway `±0.022 m`, roll `±deg_to_rad(1.5)` while climbing & moving.
  - Latch dip (`_latch_dip` decaying smoothly), lunge surge (`+4.5°` FOV + upward lift decaying over lunge), mantle dip (`-0.08 m` early in vault rising cleanly back to `0`), and slip/clutch/fail-catch high-frequency shudder (`±0.015 m`, `±deg_to_rad(1.2)`).
  - Exponentially decays all offsets cleanly to `0` when not climbing/mantling.

- [ ] **Step 5: Verify Godot parse & class cache registration**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
And confirm `ClimbController` appears in `.godot/global_script_class_cache.cfg`:
Run: `grep -n "ClimbController" .godot/global_script_class_cache.cfg`
Expected: `PARSE_OK` and a matching `ClimbController` entry pointing to `res://game/player/climb.gd`.

- [ ] **Step 6: Commit**

```bash
git add game/player/climb.gd
git commit -m "feat(climb): add ClimbController with multi-probe solver, lunges, grip and slip"
```

---

### Task 3: Wire `ClimbController`, Camera Feel, Night Water & Weather into `Player` & `Exposure`

**Files:**
- Modify: `game/player/player.gd`
- Modify: `game/player/exposure.gd:136-148`

**Interfaces:**
- Consumes: `ClimbController` full public API from Task 2.
- Produces:
  - `Player.climb: ClimbController` (child node `&"Climb"`).
  - `Player.EYE_HEIGHT := 1.65`, `Player.BASE_FOV := 80.0`.
  - Preserves `Player.floor_contact()`, `Player.release_climb()`, `Player.die()`, `Player.look_at_point()`, `Player.state`, `Player.intent`.
  - `Exposure._dry_footing(p)` returns `true` for dry `Player.CLIMB` walls too.

- [ ] **Step 1: Refactor `game/player/player.gd` to delegate climbing, camera feel, wind, and night water**

Make these exact changes in `game/player/player.gd`:
- Add `const EYE_HEIGHT := 1.65` and `const BASE_FOV := 80.0`; remove old climb-only constants (`CLIMB_SPEED`, `RELATCH`, `MANTLE`, `REACH`, `TOUCH`, `LEDGE_LOOKS`) and old private climb state (`_wall`, `_wall_point`, `_wall_normal`, `_relatch_cd`, `_mantle`, `_ray`).
- Add `var climb: ClimbController` and `var _look_pitch := 0.0`.
- In `_ready()`: create `climb = ClimbController.new()`, `climb.name = &"Climb"`, `add_child(climb)`, `climb.setup(self)`, `_look_pitch = camera.rotation.x`.
- In `_unhandled_input()` and `look_at_point()`: update `_look_pitch = clampf(...)` and call `_apply_camera()` instead of mutating `camera.rotation.x` directly without tracking base pitch.
- Add `_apply_camera()` setting `camera.position = Vector3(0.0, EYE_HEIGHT, 0.0) + climb.cam_pos_offset`, `camera.rotation.x = _look_pitch`, `camera.rotation.z = climb.cam_roll`, `camera.fov = BASE_FOV + climb.cam_fov_offset`.
- Update `floor_contact()`: in `CLIMB`, return `climb.wall_contact()`.
- Update `die()`: call `climb.reset_on_death()` and `_apply_camera()`.
- Update `release_climb()`: call `if climb != null: climb.release()`.
- Add `_active_wind() -> Vector3`: returns `_blown` if `Engine.get_physics_frames() <= _blown_until` else `Vector3.ZERO`.
- Update `_physics_process(dt)`:
  - Call `climb.begin_frame(dt, intent)`.
  - Compute `water_chest := city.flood.depth_at(global_position + Vector3.UP * CHEST) if city else -1.0`.
  - Apply Harmful Night Water DPS right after `_suffer(dt)` whenever `city and city.flood and city.flood.harmful and water_chest > SWIM_DEPTH`: `hurt(NIGHT_WATER * dt)` (and return if `state == DEAD`). Remove the duplicate Harmful Night Water block from `_swim()`.
  - Dispatch:
    - If `climb.is_mantling()`: `peak_y = global_position.y; climb.step_mantle(dt, intent)`
    - Else if `state == CLIMB`: `var water_head := city.flood.depth_at(global_position + Vector3.UP * (EYE_HEIGHT - 0.15)) if city else -1.0; climb.step_climb(dt, intent, _active_wind(), water_chest, water_head)`
    - Else: `state = SWIM if water_chest > SWIM_DEPTH else WALK`, run `_swim(dt)` or `_walk(dt)` (passing `climb.try_wall(intent, _look_pitch, state == SWIM)` where `_try_wall()` was called).
  - Call `climb.step_camera_feel(dt)` and `_apply_camera()`.
  - Keep `var free := state != CLIMB and not climb.is_mantling()` for `sprayer.step(...)`.
- In `_swim(dt)`: compute `var under := city.flood.level - (EYE_HEIGHT - 0.35) - global_position.y` (using `EYE_HEIGHT` so camera bob never perturbs buoyancy).
- Delete obsolete climb methods (`_mantling`, `_try_wall`, `_wall_ahead`, `_wall_in_front`, `_wall_into`, `_try_mantle`, `_pull_to`, `_try_climb`, `_set_wall`, `_climb`, `_carry`).

- [ ] **Step 2: Update `game/player/exposure.gd` `_dry_footing(p)` for dry climbing walls**

In `game/player/exposure.gd:138-140`, update:
- `if p.state != Player.WALK and p.state != Player.CLIMB: return false`
(`p.floor_contact()` already returns the held wall collider and hit point when `p.state == Player.CLIMB`.)

- [ ] **Step 3: Verify Godot parse & caller contract check**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Run: `grep -rn "release_climb\|floor_contact\|_try_climb\|_mantling" game/`
Expected: `PARSE_OK`, and `blast.gd`, `geyser.gd`, `storm_debris.gd`, `exposure.gd`, `player.gd` all call clean existing methods with zero stale references.

- [ ] **Step 4: Commit**

```bash
git add game/player/player.gd game/player/exposure.gd
git commit -m "feat(player): wire ClimbController, camera feel, night water and heatwave footing"
```

---

### Task 4: Contextual Radial Grip Arc in `Crosshair` & `HUD`

**Files:**
- Modify: `game/ui/crosshair.gd`
- Modify: `game/ui/hud.gd`

**Interfaces:**
- Consumes: `Player.climb` (`grip`, `is_climbing()`, `in_clutch()`, `is_slipping()`, `slip_factor`), `UiTheme` (`CREAM`, `INK`, `LIME`, `GOLD`, `CYAN`, `HEALTH_LOW_TOP`), `UiSpring`, `UiTransitions.is_enabled(self)`.
- Produces:
  - `Crosshair.set_grip_state(grip: float, climbing: bool, clutch: bool, slipping: bool, slip_factor: float) -> void`.

- [ ] **Step 1: Add contextual radial grip arc to `game/ui/crosshair.gd`**

In `game/ui/crosshair.gd`:
- Constants: `ARC_RADIUS := 18.0`, `ARC_WIDTH := 3.5`, `ARC_POINTS := 36`, `FADE_IN_TIME := 0.12`, `FADE_OUT_TIME := 0.25`, `LOW_GRIP := 0.35`.
- Track `_grip_target := 1.0`, `_grip_spring := UiSpring.new(1.0)` (configure `_grip_spring.stiffness = 520.0; _grip_spring.damping = 42.0` in `_ready()`), `_alpha := 0.0`, `_climbing := false`, `_clutch := false`, `_slipping := false`, `_slip_factor := 0.0`, `_pulse_t := 0.0`.
- `set_grip_state(grip, climbing, clutch, slipping, slip_factor)`: updates targets (`_grip_spring.rest = clampf(grip, 0.0, 1.0)`), snaps spring & alpha immediately when `not UiTransitions.is_enabled(self)`, and queues redraw when visible or changing.
- `_process(dt)`: shows arc (`target_alpha = 1.0`) whenever `_climbing` or `_grip_target < 0.995` or `_clutch`; hides (`target_alpha = 0.0`) otherwise. Smoothly moves `_alpha` at `dt / FADE_IN_TIME` or `dt / FADE_OUT_TIME`, steps `_grip_spring.step(dt)`, advances `_pulse_t` while `_clutch` or `_slipping`, calls `queue_redraw()` only while `_alpha > 0.001` or transitioning.
- `_draw()`: keeps existing center dot + shadow untouched. When `_alpha > 0.001`:
  - Applies tiny shake offset (`Vector2(sin(_pulse_t * 48.0), cos(_pulse_t * 37.0)) * 1.6`) when `_slipping` or `_clutch`.
  - Draws recessed backing ring (`Color(UiTheme.INK, 0.72 * _alpha)`, width `ARC_WIDTH + 2.0`).
  - Chooses fill color: `UiTheme.HEALTH_LOW_TOP` pulsing alpha/brightness when `_clutch`, `UiTheme.GOLD` when displayed grip `< LOW_GRIP`, `UiTheme.LIME` otherwise; blends toward `UiTheme.CYAN` by `0.55` when `_slipping`.
  - Draws clockwise arc from `-PI * 0.5` spanning `TAU * clampf(_grip_spring.value, 0.0, 1.0)` using `draw_arc(..., antialiased = true)`.

- [ ] **Step 2: Feed `player.climb` state from `game/ui/hud.gd` into `Crosshair`**

In `game/ui/hud.gd`:
- Add `@onready var _crosshair: Crosshair = $Crosshair`.
- Add helper `_update_climb_arc()` calling `_crosshair.set_grip_state(c.grip, c.is_climbing(), c.in_clutch(), c.is_slipping(), c.slip_factor)` when `_crosshair != null and player != null and player.climb != null`.
- Call `_update_climb_arc()` in `_ready()` and `_process(dt)`.

- [ ] **Step 3: Verify Godot parse cleanly**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.

- [ ] **Step 4: Commit**

```bash
git add game/ui/crosshair.gd game/ui/hud.gd
git commit -m "feat(ui): add contextual crosshair radial grip arc"
```

---

### Task 5: Sync Design Docs with Reworked Climbing

**Files:**
- Modify: `docs/design-docs/flooded_city_tower_gdd.md` (§2 Anti-Goals, §3.1, §3.4)
- Modify: `docs/design-docs/balancing-and-pacing.md` (§2.1)

**Interfaces:**
- Consumes: Final values and rules from `docs/superpowers/specs/2026-12-28-climbing-rework-design.md`.
- Produces: Up-to-date climbing documentation in the GDD and balancing baseline.

- [ ] **Step 1: Update `docs/design-docs/flooded_city_tower_gdd.md`**

Update the three climbing references so they match the reworked system:
- §2 Anti-Goals ("Free vertical traversal undermining building"): reflect that climbing is bounded by a light contextual grip pool, occupies both hands, slips on wet/frosted/oiled/ice/glass faces, and stays a supporting traversal tool alongside building and launches.
- §3.1 Movement & Vertical Routes: describe sticky cling (`Space` + forward to latch, `WASD` 4-way surface-conforming climb, `Shift` directional lunge + clutch window, `Space` wall kick-off, `Ctrl` drop, smooth lip mantling, speed-capped mid-air catch, continuous slickness instead of binary rejection).
- §3.4 Cohesive Zero-Mode Controls: update Movement line to list sticky cling latch/mantle, `Shift` lunge, `Space` kick-off, and `Ctrl` drop.

- [ ] **Step 2: Update `docs/design-docs/balancing-and-pacing.md` §2.1**

Update the "Climb speed / Mantle" row in §2.1 to record the new baseline values:
- Climb speed `2.2 m/s` up/lateral (`2.6 m/s` down); mantle up to `1.6 m`; light contextual grip (`~9 s` continuous dry climb, `0.0 /s` idle dry hold, `0.25` lunge cost, `0.15` kick-off cost, `0.35 s` clutch-lunge grace, `0.65 /s` ground/swim refill); speed-capped mid-air catch (`4.0–13.5 m/s`, up to `0.35` grip cost); continuous slickness (rhythmic slips on wet/frosted/oiled; continuous slide + dampened vertical lunge on glass/ice).

- [ ] **Step 3: Commit**

```bash
git add docs/design-docs/flooded_city_tower_gdd.md docs/design-docs/balancing-and-pacing.md
git commit -m "docs: sync GDD and balancing with reworked climbing system"
```
